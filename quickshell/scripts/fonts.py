#!/usr/bin/env python3
"""Inspect installed variable fonts and extract SFNT `fvar` axes as flat conf records."""
import os
import stat
import struct
import subprocess
import sys

_SFNT_MAGICS = (b"\x00\x01\x00\x00", b"OTTO", b"true", b"typ1")
_HIDDEN_AXIS_FLAG = 0x0001
_MAX_TABLES = 256
_MAX_AXES = 256


def escape_field(raw: str) -> str:
    return (
        str(raw)
        .replace("\\", "\\\\")
        .replace("\x00", "\\0")
        .replace("\r", "\\r")
        .replace("\n", "\\n")
        .replace("\u2028", "\\n")
        .replace("\u2029", "\\n")
        .replace("=", "\\e")
        .replace(",", "\\c")
        .replace(";", "\\s")
        .replace("|", "\\p")
    )


def _fmt_axis_val(fixed_16_16: int) -> str:
    val = round(fixed_16_16 / 65536.0, 4)
    if abs(val) < 1e-9:
        return "0"
    s = f"{val:.4f}".rstrip("0").rstrip(".")
    return "0" if s in ("", "-0") else s


def _read_fvar_axes_uncached(font_path: str, idx: int) -> list[tuple[str, str, str, str]]:
    axes: list[tuple[str, str, str, str]] = []
    fd = -1
    try:
        fd = os.open(font_path, os.O_RDONLY | getattr(os, "O_NONBLOCK", 0))
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            os.close(fd)
            return axes
        f = os.fdopen(fd, "rb")
        fd = -1  # owned by file object now
    except OSError:
        if fd >= 0:
            try:
                os.close(fd)
            except OSError:
                pass
        return axes

    try:
        with f:
            head = f.read(12)
            if len(head) < 12:
                return axes

            sfnt_off = 0
            if head[:4] == b"ttcf":
                num_fonts = struct.unpack_from(">I", head, 8)[0]
                if num_fonts == 0 or idx >= num_fonts:
                    return axes
                f.seek(12 + idx * 4)
                off_bytes = f.read(4)
                if len(off_bytes) < 4:
                    return axes
                sfnt_off = struct.unpack(">I", off_bytes)[0]

            if sfnt_off + 12 > st.st_size:
                return axes
            f.seek(sfnt_off)
            sfnt_hdr = f.read(12)
            if len(sfnt_hdr) < 12 or sfnt_hdr[:4] not in _SFNT_MAGICS:
                return axes

            num_tables = min(_MAX_TABLES, struct.unpack_from(">H", sfnt_hdr, 4)[0])
            dir_bytes = f.read(num_tables * 16)
            fvar_off = fvar_len = None
            for i in range(len(dir_bytes) // 16):
                tag, _, offset, length = struct.unpack_from(">4sIII", dir_bytes, i * 16)
                if tag == b"fvar":
                    fvar_off, fvar_len = offset, length
                    break

            if fvar_off is None or fvar_len < 16 or fvar_off + 16 > st.st_size:
                return axes

            avail_fvar = min(fvar_len, st.st_size - fvar_off)
            f.seek(fvar_off)
            fvar_hdr = f.read(16)
            if len(fvar_hdr) < 16:
                return axes
            maj, min_, arrays_off, _, axis_count, axis_size, _, _ = struct.unpack(">HHHHHHHH", fvar_hdr)
            if maj != 1 or min_ != 0 or arrays_off < 16 or axis_size != 20 or arrays_off > avail_fvar:
                return axes

            max_axes = max(0, (avail_fvar - arrays_off) // axis_size)
            count = min(axis_count, max_axes, _MAX_AXES)
            if count == 0:
                return axes
            f.seek(fvar_off + arrays_off)
            buf = f.read(count * axis_size)
    except OSError:
        return axes

    for i in range(min(count, len(buf) // axis_size)):
        tag_b, min_v, def_v, max_v, flags, _ = struct.unpack_from(">4siiiHH", buf, i * axis_size)
        if flags & _HIDDEN_AXIS_FLAG:
            continue
        tag = tag_b.decode("latin1").replace("\x00", "").replace(":", "").replace(";", "").strip()
        if not tag:
            continue
        axes.append((tag, _fmt_axis_val(min_v), _fmt_axis_val(def_v), _fmt_axis_val(max_v)))
    return axes


def parse_fvar_axes(
    font_path: str,
    face_index: int = 0,
    cache: dict[tuple[str, int], list[tuple[str, str, str, str]]] | None = None,
) -> list[tuple[str, str, str, str]]:
    idx = max(0, int(face_index)) & 0xFFFF  # strip fontconfig named-instance upper bits
    ckey = (font_path, idx)
    if cache is not None and ckey in cache:
        return cache[ckey]
    axes = _read_fvar_axes_uncached(font_path, idx)
    if cache is not None:
        cache[ckey] = axes
    return axes


def format_axes(axes: list[tuple[str, str, str, str]]) -> str:
    return ";".join(f"{tag}:{mn}:{df}:{mx}" for tag, mn, df, mx in axes)


def _split_fc_families(raw_fam: str) -> list[str]:
    out = []
    for part in raw_fam.split("\x1d"):
        cleaned = part.replace("\x00", "").strip()
        if cleaned and cleaned not in out:
            out.append(cleaned)
    return out


def scan_fonts() -> tuple[dict[str, dict], dict[str, dict], dict[str, str]]:
    """Return (primary_by_family, alias_lookup_by_casefold, canonical_case_by_casefold)."""
    try:
        out = subprocess.check_output(
            ["fc-list", "-f", "%{variable}\x1f%{index}\x1f%{[]family{%{family}\x1d}}\x1f%{style[0]}\x1f%{file}\x1e"],
            encoding="utf-8",
            errors="replace",
            stderr=subprocess.DEVNULL,
            timeout=10,
        )
    except (OSError, subprocess.SubprocessError):
        return {}, {}, {}

    info: dict[str, dict] = {}
    aliases: dict[str, dict] = {}
    canon_names: dict[str, str] = {}

    for rec_line in out.split("\x1e"):
        if not rec_line:
            continue
        parts = rec_line.split("\x1f", 4)
        if len(parts) != 5:
            continue
        is_var_str, idx_str, fam_raw, style, path = parts
        fams = _split_fc_families(fam_raw)
        if not fams or not path:
            continue
        primary_fam = fams[0]
        var_low = is_var_str.strip().lower()
        maybe_var = var_low in ("true", "")
        confirmed_var = var_low == "true"
        try:
            face_idx = max(0, int(idx_str.strip() or "0")) & 0xFFFF
        except ValueError:
            face_idx = 0

        style_low = style.lower()
        is_italic = "italic" in style_low or "oblique" in style_low

        cur = info.get(primary_fam)
        if cur is None:
            cur = {
                "family": primary_fam,
                "isVar": confirmed_var,
                "maybeVar": maybe_var,
                "path": path,
                "index": face_idx,
                "isItalic": is_italic,
                "candidates": [(path, face_idx, is_italic)] if maybe_var else [],
            }
            info[primary_fam] = cur
        else:
            cur["maybeVar"] = cur["maybeVar"] or maybe_var
            if maybe_var and not any(c[0] == path and c[1] == face_idx for c in cur["candidates"]):
                cur["candidates"].append((path, face_idx, is_italic))
            prefer_new = (confirmed_var and not cur["isVar"]) or (
                confirmed_var == cur["isVar"] and cur["isItalic"] and not is_italic
            )
            if prefer_new:
                cur["isVar"] = confirmed_var or cur["isVar"]
                cur["path"] = path
                cur["index"] = face_idx
                cur["isItalic"] = is_italic

        for name in fams:
            key_cf = name.casefold()
            existing = aliases.get(key_cf)
            prefer_alias = (
                existing is None
                or (cur["isVar"] and not existing["isVar"])
                or (cur["isVar"] == existing["isVar"] and existing["isItalic"] and not cur["isItalic"])
            )
            if prefer_alias:
                aliases[key_cf] = cur
            if key_cf not in canon_names or name in info:
                canon_names[key_cf] = info[name]["family"] if name in info else name

    # Keep primary map synced if an alias lookup found a variable variant for the same family name
    for fam, cur in list(info.items()):
        al = aliases.get(fam.casefold())
        if al and al["isVar"] and not cur["isVar"]:
            info[fam] = al

    return info, aliases, canon_names


def _entry_axes(entry: dict | None, cache: dict[tuple[str, int], list[tuple[str, str, str, str]]]) -> list[tuple[str, str, str, str]]:
    if not entry or not entry["maybeVar"]:
        return []
    axes = parse_fvar_axes(entry["path"], entry["index"], cache=cache)
    if axes or entry["isVar"]:
        return axes
    # Legacy fontconfig (<2.13.91) fallback: probe non-italic then italic candidates until fvar is found
    for c_path, c_idx, _ in sorted(entry.get("candidates") or [], key=lambda c: c[2]):
        if c_path == entry["path"] and c_idx == entry["index"]:
            continue
        axes = parse_fvar_axes(c_path, c_idx, cache=cache)
        if axes:
            return axes
    return []


def emit_records(items: list[dict], prefix: str) -> None:
    lines = ["# Quickshell variable font metadata", f"count={len(items)}"]
    for idx, rec in enumerate(items):
        for key in ("family", "isVar", "axes"):
            lines.append(f"{prefix}.{idx}.{key}={escape_field(rec[key])}")
    sys.stdout.write("\n".join(lines) + "\n")


def cmd_list() -> int:
    fonts, _, _ = scan_fonts()
    cache: dict[tuple[str, int], list[tuple[str, str, str, str]]] = {}
    rows = []
    for fam in sorted(fonts, key=lambda s: s.casefold()):
        axes = _entry_axes(fonts[fam], cache)
        rows.append(
            {
                "family": fam,
                "isVar": "true" if axes else "false",
                "axes": format_axes(axes),
            }
        )
    emit_records(rows, "font")
    return 0


def cmd_inspect(families: list[str]) -> int:
    fonts, aliases, canon_names = scan_fonts()
    cache: dict[tuple[str, int], list[tuple[str, str, str, str]]] = {}
    rows = []
    for fam in families:
        key = fam.strip()
        if not key:
            continue
        exact = fonts.get(key)
        alias = aliases.get(key.casefold())
        entry = alias if (alias and (not exact or (alias["isVar"] and not exact["isVar"]))) else exact
        axes = _entry_axes(entry, cache)
        out_fam = canon_names.get(key.casefold(), key) if entry else key
        rows.append(
            {
                "family": out_fam,
                "isVar": "true" if axes else "false",
                "axes": format_axes(axes),
            }
        )
    emit_records(rows, "inspect")
    return 0


def main() -> int:
    if len(sys.argv) < 2:
        return 1
    cmd = sys.argv[1]
    if cmd == "list":
        return cmd_list()
    if cmd == "inspect":
        return cmd_inspect(sys.argv[2:])
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
