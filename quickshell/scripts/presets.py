#!/usr/bin/env python3
"""Scan, list, and delete Bar Studio .conf presets cleanly without JSON."""
import os
import re
import stat
import sys
from pathlib import Path

MAX_CONF_BYTES = 256 * 1024

BUILTIN_ORDER = [
    "solid",
    "glass",
    "frosted",
    "translucent",
    "tinted",
    "outlined",
    "oled",
    "monochrome",
    "islands",
]


def escape_field(raw: str) -> str:
    return (
        str(raw)
        .replace("\\", "\\\\")
        .replace("\x00", "\\0")
        .replace("\r", "\\r")
        .replace("\n", "\\n")
        .replace("=", "\\e")
        .replace(",", "\\c")
        .replace(";", "\\s")
        .replace("|", "\\p")
    )


def _read_conf_safe(path: Path) -> str | None:
    if path.name.startswith(".") or path.is_symlink():
        return None
    try:
        fd = os.open(str(path), os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0))
    except OSError:
        return None
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode) or st.st_size > MAX_CONF_BYTES:
            return None
        with os.fdopen(fd, "r", encoding="utf-8", errors="replace") as fh:
            fd = -1
            return fh.read(MAX_CONF_BYTES + 1)[:MAX_CONF_BYTES]
    except OSError:
        return None
    finally:
        if fd >= 0:
            os.close(fd)


def parse_conf_text(text: str) -> dict[str, str]:
    data: dict[str, str] = {}
    for raw_line in text.splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, val = line.split("=", 1)
        key = key.strip()
        val = val.strip()
        if len(val) >= 2 and ((val.startswith('"') and val.endswith('"')) or (
            val.startswith("'") and val.endswith("'")
        )):
            val = val[1:-1]
        data[key] = val
    return data


def parse_conf(path: Path) -> dict[str, str]:
    raw = _read_conf_safe(path)
    return parse_conf_text(raw) if raw is not None else {}


def _emit_records(records: list[dict[str, str]], fields: list[str], prefix: str) -> None:
    lines = ["# Quickshell native preset store", f"count={len(records)}"]
    for idx, rec in enumerate(records):
        for field in fields:
            lines.append(f"{prefix}.{idx}.{field}={escape_field(rec.get(field, ''))}")
    sys.stdout.write("\n".join(lines) + "\n")


def cmd_list(builtin_dir: Path, user_dir: Path) -> int:
    records: list[dict[str, str]] = []
    seen: set[str] = set()

    if builtin_dir.is_dir():
        all_builtin = {
            p.stem: p
            for p in builtin_dir.glob("*.conf")
            if p.name != "catalog.conf" and not p.name.startswith(".")
        }
        ordered_keys = [k for k in BUILTIN_ORDER if k in all_builtin] + sorted(
            k for k in all_builtin if k not in BUILTIN_ORDER
        )
        for pid in ordered_keys:
            path = all_builtin[pid]
            raw_text = _read_conf_safe(path)
            if raw_text is None:
                continue
            data = parse_conf_text(raw_text)
            seen.add(pid)
            records.append(
                {
                    "id": pid,
                    "name": data.get("name", pid),
                    "desc": data.get("desc", ""),
                    "barStyle": data.get("barStyle", "solid"),
                    "barFloating": data.get("barFloating", "false"),
                    "barGrouping": data.get("barGrouping", "clusters"),
                    "barWidgetChrome": data.get("barWidgetChrome", "grouped"),
                    "cornerStyle": data.get("cornerStyle", "continuous-bezier"),
                    "isBuiltin": "true",
                    "raw": raw_text,
                }
            )

    if user_dir.is_dir():
        for path in sorted(user_dir.glob("*.conf"), key=lambda p: p.name.lower()):
            pid = path.stem
            if pid in seen:
                continue
            raw_text = _read_conf_safe(path)
            if raw_text is None:
                continue
            data = parse_conf_text(raw_text)
            records.append(
                {
                    "id": pid,
                    "name": data.get("name", pid),
                    "desc": data.get("desc", "saved custom preset"),
                    "barStyle": data.get("barStyle", "solid"),
                    "barFloating": data.get("barFloating", "false"),
                    "barGrouping": data.get("barGrouping", "clusters"),
                    "barWidgetChrome": data.get("barWidgetChrome", "grouped"),
                    "cornerStyle": data.get("cornerStyle", "continuous-bezier"),
                    "isBuiltin": "false",
                    "raw": raw_text,
                }
            )

    fields = [
        "id",
        "name",
        "desc",
        "barStyle",
        "barFloating",
        "barGrouping",
        "barWidgetChrome",
        "cornerStyle",
        "isBuiltin",
        "raw",
    ]
    _emit_records(records, fields, "preset")
    return 0


def cmd_list_dir(user_dir: Path, prefix: str, default_desc: str) -> int:
    records: list[dict[str, str]] = []
    if user_dir.is_dir():
        for path in sorted(user_dir.glob("*.conf"), key=lambda p: p.name.lower()):
            raw_text = _read_conf_safe(path)
            if raw_text is None:
                continue
            pid = path.stem
            data = parse_conf_text(raw_text)
            records.append(
                {
                    "id": pid,
                    "name": data.get("name", pid),
                    "desc": data.get("desc", default_desc),
                    "summary": data.get("summary", ""),
                    "isBuiltin": "false",
                    "raw": raw_text,
                }
            )
    _emit_records(records, ["id", "name", "desc", "summary", "isBuiltin", "raw"], prefix)
    return 0


def cmd_delete(user_dir: Path, pid: str) -> int:
    clean = pid.strip()
    if not clean or clean.startswith(".") or ".." in clean or not re.fullmatch(r"[A-Za-z0-9_.-]+", clean):
        return 1
    if not user_dir.is_dir():
        return 1
    base = user_dir.resolve()
    cand = user_dir / f"{clean}.conf"
    if cand.is_symlink():
        return 1
    target = cand.resolve()
    if target.parent != base or not target.is_file():
        return 1
    cand.unlink()
    return 0


def main() -> int:
    if len(sys.argv) < 2:
        return 1
    action = sys.argv[1]
    if action == "list" and len(sys.argv) >= 4:
        return cmd_list(Path(sys.argv[2]), Path(sys.argv[3]))
    if action == "list-dir" and len(sys.argv) >= 4:
        desc = sys.argv[4] if len(sys.argv) >= 5 else "saved custom preset"
        return cmd_list_dir(Path(sys.argv[2]), sys.argv[3], desc)
    if action == "delete" and len(sys.argv) >= 4:
        return cmd_delete(Path(sys.argv[2]), sys.argv[3])
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
