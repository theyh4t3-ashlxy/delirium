#!/usr/bin/env python3
"""cliphist-backed clipboard helper for Quickshell (zero-JSON .conf record output)."""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache"))) / "quickshell" / "clip_thumbs"
DATA_DIR = Path(os.environ.get("XDG_DATA_HOME", os.path.expanduser("~/.local/share"))) / "quickshell"
PINS_CONF = DATA_DIR / "clip_pins.conf"
META_CONF = DATA_DIR / "clip_meta.conf"
PIN_BLOBS_DIR = DATA_DIR / "clip_pins"

BINARY_RE = re.compile(r"^\[\[\s*binary data\s+(.+?)\s*\]\]$")
URL_RE = re.compile(r"^https?://\S+", re.IGNORECASE)
IMG_EXT_RE = re.compile(r"\b(png|jpg|jpeg|webp|gif|bmp)\b", re.IGNORECASE)
SENSITIVE_MIME_HINTS = ("x-kde-passwordmanagerhint", "keepass", "bitwarden", "1password", "secret")


def _atomic_write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(text)
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp_name, path)
    except BaseException:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def escape_field(raw: object) -> str:
    s = "" if raw is None else str(raw)
    return (
        s.replace("\\", "\\\\")
        .replace("\r", "\\r")
        .replace("\n", "\\n")
        .replace("=", "\\e")
        .replace(",", "\\c")
        .replace(";", "\\s")
        .replace("|", "\\p")
    )


def unescape_field(raw: str) -> str:
    out: list[str] = []
    i = 0
    n = len(raw)
    while i < n:
        ch = raw[i]
        if ch == "\\" and i + 1 < n:
            nxt = raw[i + 1]
            i += 2
            if nxt == "n":
                out.append("\n")
            elif nxt == "r":
                out.append("\r")
            elif nxt == "e":
                out.append("=")
            elif nxt == "c":
                out.append(",")
            elif nxt == "s":
                out.append(";")
            elif nxt == "p":
                out.append("|")
            else:
                out.append(nxt)
        else:
            out.append(ch)
            i += 1
    return "".join(out)


def parse_records(raw: str, prefix: str) -> list[dict[str, str]]:
    by_idx: dict[int, dict[str, str]] = {}
    head = prefix + "."
    for line in raw.splitlines():
        s = line.strip()
        if not s or s.startswith("#") or "=" not in s:
            continue
        key, val = s.split("=", 1)
        key = key.strip()
        if not key.startswith(head):
            continue
        rest = key[len(head) :]
        if "." not in rest:
            continue
        idx_str, field = rest.split(".", 1)
        if not idx_str.isdigit():
            continue
        idx = int(idx_str)
        by_idx.setdefault(idx, {})[field] = unescape_field(val.strip())
    return [by_idx[i] for i in sorted(by_idx)]


def serialize_records(records: list[dict[str, str]], prefix: str, fields: list[str]) -> str:
    lines = [f"# Quickshell native {prefix} store", f"count={len(records)}"]
    for i, rec in enumerate(records):
        for f in fields:
            lines.append(f"{prefix}.{i}.{f}={escape_field(rec.get(f, ''))}")
    return "\n".join(lines) + "\n"


def emit_records(records: list[dict[str, str]], prefix: str, fields: list[str]) -> None:
    sys.stdout.write(serialize_records(records, prefix, fields))


def cliphist_decode(cid: str) -> bytes:
    res = subprocess.run(["cliphist", "decode", cid], capture_output=True, timeout=5)
    if res.returncode != 0:
        return b""
    return res.stdout


def wl_copy_bytes(data: bytes, mime: str | None = None) -> None:
    cmd = ["wl-copy"]
    if mime:
        cmd.extend(["--type", mime])
    proc = subprocess.Popen(
        cmd,
        stdin=subprocess.PIPE,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    assert proc.stdin is not None
    proc.stdin.write(data)
    proc.stdin.close()
    try:
        proc.wait(timeout=2)
    except subprocess.TimeoutExpired:
        pass


def _watcher_running() -> bool:
    if not shutil.which("pgrep"):
        return False
    return subprocess.run(["pgrep", "-f", r"wl-paste.*clipboard\.py watch-store"], capture_output=True).returncode == 0


def ensure_watch() -> None:
    if not (shutil.which("wl-paste") and shutil.which("cliphist")):
        return
    if _watcher_running():
        return
    # Replace legacy un-filtered `wl-paste --watch cliphist store` if present.
    if shutil.which("pkill"):
        subprocess.run(["pkill", "-f", r"wl-paste.*cliphist store"], capture_output=True)
    subprocess.Popen(
        ["wl-paste", "--watch", sys.executable, str(Path(__file__).resolve()), "watch-store"],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )


def _load_meta() -> tuple[int, dict[str, int]]:
    if not META_CONF.exists():
        return 0, {}
    ttl = 0
    seen: dict[str, int] = {}
    for line in META_CONF.read_text(encoding="utf-8", errors="ignore").splitlines():
        s = line.strip()
        if not s or s.startswith("#") or "=" not in s:
            continue
        k, v = s.split("=", 1)
        k, v = k.strip(), v.strip()
        if k == "ttl_seconds" and v.isdigit():
            ttl = int(v)
        elif k.startswith("ts.") and v.isdigit():
            seen[k[3:]] = int(v)
    return ttl, seen


def _save_meta(ttl_seconds: int, seen: dict[str, int]) -> None:
    lines = ["# Quickshell clipboard metadata & TTL table", f"ttl_seconds={max(0, int(ttl_seconds))}"]
    for cid in sorted(seen.keys(), key=lambda x: int(x) if x.isdigit() else 0, reverse=True)[:400]:
        lines.append(f"ts.{cid}={int(seen[cid])}")
    _atomic_write(META_CONF, "\n".join(lines) + "\n")


def _cliphist_lines() -> list[str]:
    if not shutil.which("cliphist"):
        return []
    res = subprocess.run(["cliphist", "list"], capture_output=True, text=True, timeout=5)
    if res.returncode != 0 or not res.stdout:
        return []
    return res.stdout.splitlines()


def cmd_sweep(ttl_override: int | None = None) -> int:
    ttl, seen = _load_meta()
    if ttl_override is not None:
        ttl = max(0, int(ttl_override))
    now = int(time.time())
    lines = _cliphist_lines()
    active_ids: set[str] = set()
    expired = 0

    for line in lines:
        if "\t" not in line:
            continue
        cid = line.split("\t", 1)[0].strip()
        if not cid:
            continue
        ts = seen.get(cid)
        if ts is None:
            seen[cid] = now
            active_ids.add(cid)
        elif ttl > 0 and (now - ts) >= ttl:
            subprocess.run(["cliphist", "delete"], input=line + "\n", text=True, timeout=5, capture_output=True)
            if CACHE_DIR.exists():
                for p in CACHE_DIR.glob(f"{cid}.*"):
                    p.unlink(missing_ok=True)
            seen.pop(cid, None)
            expired += 1
        else:
            active_ids.add(cid)

    seen = {k: v for k, v in seen.items() if k in active_ids}
    _save_meta(ttl, seen)
    return expired


def cmd_ttl(arg: str = "") -> None:
    ttl, seen = _load_meta()
    s = (arg or "").strip().lower()
    if s in ("", "status", "get"):
        print(f"ttl_seconds={ttl}")
        return
    if s in ("off", "none", "disable", "0"):
        ttl = 0
    elif s.endswith("m") and s[:-1].isdigit():
        ttl = int(s[:-1]) * 60
    elif s.endswith("h") and s[:-1].isdigit():
        ttl = int(s[:-1]) * 3600
    elif s.isdigit():
        ttl = int(s)
    else:
        print(f"error=invalid ttl '{arg}'", file=sys.stderr)
        sys.exit(1)
    _save_meta(ttl, seen)
    expired = cmd_sweep(ttl)
    print(f"ttl_seconds={ttl}\nexpired={expired}")


def _is_sensitive_clipboard() -> bool:
    clip_state = os.environ.get("CLIPBOARD_STATE", "").strip().lower()
    if clip_state in ("clear", "sensitive"):
        return True
    if not shutil.which("wl-paste"):
        return False
    try:
        res = subprocess.run(["wl-paste", "--list-types"], capture_output=True, text=True, timeout=2)
        if res.returncode == 0:
            lowered = res.stdout.lower()
            return any(hint in lowered for hint in SENSITIVE_MIME_HINTS)
    except Exception:
        pass
    return False


def cmd_watch_store() -> None:
    raw = sys.stdin.buffer.read()
    if not raw or _is_sensitive_clipboard():
        return
    if not shutil.which("cliphist"):
        return
    res = subprocess.run(["cliphist", "store"], input=raw, capture_output=True, timeout=5)
    if res.returncode != 0:
        return
    lines = _cliphist_lines()
    ttl, seen = _load_meta()
    now = int(time.time())
    if lines and "\t" in lines[0]:
        newest = lines[0].split("\t", 1)[0].strip()
        if newest:
            seen[newest] = now
            _save_meta(ttl, seen)
    if ttl > 0:
        cmd_sweep(ttl)


def _cached_thumb(cid: str) -> str:
    if CACHE_DIR.exists():
        for ext in ("png", "jpg", "jpeg", "webp"):
            cand = CACHE_DIR / f"{cid}.{ext}"
            if cand.exists() and cand.stat().st_size > 0:
                return str(cand)
    return ""


def ensure_thumb(cid: str, ext: str) -> str:
    existing = _cached_thumb(cid)
    if existing:
        return existing
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    ext_low = ext.lower()
    out_ext = "jpg" if ext_low in ("jpg", "jpeg") else "png"
    thumb = CACHE_DIR / f"{cid}.{out_ext}"
    data = cliphist_decode(cid)
    if not data:
        return ""
    if shutil.which("magick"):
        try:
            subprocess.run(
                ["magick", "-[0]", "-auto-orient", "-thumbnail", "480x280>", str(thumb)],
                input=data,
                capture_output=True,
                check=True,
                timeout=6,
            )
            if thumb.exists() and thumb.stat().st_size > 0:
                return str(thumb)
        except Exception:
            pass
    thumb.write_bytes(data)
    return str(thumb)


def parse_clip_row(cid: str, preview: str, decode_thumb: bool) -> dict[str, str]:
    m = BINARY_RE.match(preview.strip())
    if m:
        meta = m.group(1).strip()
        ext_m = IMG_EXT_RE.search(meta)
        if ext_m:
            ext = ext_m.group(1).lower()
            thumb = ensure_thumb(cid, ext) if decode_thumb else _cached_thumb(cid)
            return {
                "id": cid,
                "kind": "image",
                "preview": f"image ({meta})",
                "meta": meta,
                "thumb": thumb,
            }
        return {
            "id": cid,
            "kind": "binary",
            "preview": f"binary ({meta})",
            "meta": meta,
            "thumb": "",
        }
    if URL_RE.match(preview.strip()):
        return {"id": cid, "kind": "link", "preview": preview, "meta": "url", "thumb": ""}
    return {"id": cid, "kind": "text", "preview": preview, "meta": "text", "thumb": ""}


def cmd_list(limit: int = 80) -> None:
    ttl, _ = _load_meta()
    if ttl > 0:
        cmd_sweep(ttl)
    records: list[dict[str, str]] = []
    img_count = 0
    for line in _cliphist_lines():
        if "\t" not in line:
            continue
        cid, preview = line.split("\t", 1)
        cid = cid.strip()
        if not cid:
            continue
        is_img = bool(BINARY_RE.match(preview.strip()) and IMG_EXT_RE.search(preview))
        rec = parse_clip_row(cid, preview, decode_thumb=(is_img and img_count < 48))
        if rec["kind"] == "image":
            img_count += 1
        records.append(rec)
        if len(records) >= limit:
            break
    emit_records(records, "clip", ["id", "kind", "preview", "meta", "thumb"])


def cmd_thumb(cid: str) -> None:
    ext = "png"
    for line in _cliphist_lines():
        if line.startswith(f"{cid}\t"):
            ext_m = IMG_EXT_RE.search(line)
            if ext_m:
                ext = ext_m.group(1).lower()
            break
    path = ensure_thumb(cid, ext)
    print(f"id={escape_field(cid)}\nthumb={escape_field(path)}")


def load_pins() -> list[dict[str, str]]:
    if not PINS_CONF.exists():
        return []
    return parse_records(PINS_CONF.read_text(encoding="utf-8"), "pin")


def save_pins(pins: list[dict[str, str]]) -> None:
    _atomic_write(
        PINS_CONF,
        serialize_records(pins, "pin", ["id", "kind", "preview", "meta", "thumb", "text", "label"]),
    )


def cmd_copy(cid: str) -> None:
    data = cliphist_decode(cid)
    if data:
        wl_copy_bytes(data)


def cmd_delete(cid: str) -> None:
    res = subprocess.run(["cliphist", "list"], capture_output=True, text=True, timeout=5)
    if res.returncode == 0 and res.stdout:
        prefix = f"{cid}\t"
        for line in res.stdout.splitlines():
            if line.startswith(prefix):
                subprocess.run(["cliphist", "delete"], input=line + "\n", text=True, timeout=5)
                break
    if CACHE_DIR.exists():
        for p in CACHE_DIR.glob(f"{cid}.*"):
            p.unlink(missing_ok=True)


def cmd_wipe() -> None:
    subprocess.run(["cliphist", "wipe"], capture_output=True, timeout=5)
    if CACHE_DIR.exists():
        shutil.rmtree(CACHE_DIR, ignore_errors=True)


def cmd_pin(cid: str, label: str = "") -> None:
    preview = ""
    prefix = f"{cid}\t"
    for line in _cliphist_lines():
        if line.startswith(prefix):
            preview = line.split("\t", 1)[1]
            break
    if not preview:
        return
    rec = parse_clip_row(cid, preview, decode_thumb=False)
    data = cliphist_decode(cid)
    if not data:
        return
    pins = load_pins()
    pin_id = f"{int(time.time() * 1000)}_{cid}"

    if rec["kind"] == "image":
        PIN_BLOBS_DIR.mkdir(parents=True, exist_ok=True)
        ext_m = IMG_EXT_RE.search(rec["meta"])
        ext = ext_m.group(1).lower() if ext_m else "png"
        blob_path = PIN_BLOBS_DIR / f"{pin_id}.{ext}"
        blob_path.write_bytes(data)
        pins.insert(
            0,
            {
                "id": pin_id,
                "kind": "image",
                "preview": rec["preview"],
                "meta": rec["meta"],
                "thumb": str(blob_path),
                "text": "",
                "label": label.strip(),
            },
        )
    else:
        txt = data.decode("utf-8", errors="replace")
        for existing in pins:
            if existing.get("kind") != "image" and existing.get("text", "") == txt:
                if label.strip() and not existing.get("label"):
                    existing["label"] = label.strip()
                    save_pins(pins)
                return
        pins.insert(
            0,
            {
                "id": pin_id,
                "kind": rec["kind"],
                "preview": rec["preview"],
                "meta": rec["meta"],
                "thumb": "",
                "text": txt,
                "label": label.strip(),
            },
        )
    save_pins(pins)


def _snippet_preview(text: str) -> tuple[str, str, str]:
    clean = text.strip()
    kind = "link" if URL_RE.match(clean) else "text"
    meta = "url" if kind == "link" else "snippet"
    one_line = " ".join(text.splitlines()).strip()
    preview = (one_line[:117] + "...") if len(one_line) > 120 else one_line
    return kind, meta, preview


def cmd_add_pin_text(text: str, label: str = "") -> str:
    txt = text
    if not txt.strip():
        return ""
    pins = load_pins()
    lbl = label.strip()
    kind, meta, preview = _snippet_preview(txt)
    for existing in pins:
        if existing.get("kind") != "image" and existing.get("text", "") == txt and existing.get("label", "") == lbl:
            return existing.get("id", "")
    pin_id = f"snip_{int(time.time() * 1000)}"
    pins.insert(
        0,
        {
            "id": pin_id,
            "kind": kind,
            "preview": preview,
            "meta": meta,
            "thumb": "",
            "text": txt,
            "label": lbl,
        },
    )
    save_pins(pins)
    return pin_id


def cmd_edit_pin(pin_id: str, new_text: str, new_label: str | None = None) -> bool:
    pins = load_pins()
    found = False
    for p in pins:
        if p.get("id") == pin_id:
            if new_text is not None and p.get("kind") != "image":
                kind, meta, preview = _snippet_preview(new_text)
                p["text"] = new_text
                p["kind"] = kind
                p["meta"] = meta
                p["preview"] = preview
            if new_label is not None:
                p["label"] = new_label.strip()
            found = True
            break
    if found:
        save_pins(pins)
    return found


def cmd_open_url(cid: str, is_pin: bool = False) -> None:
    text = ""
    if is_pin:
        for p in load_pins():
            if p.get("id") == cid:
                text = p.get("text", "") or p.get("preview", "")
                break
    else:
        data = cliphist_decode(cid)
        if data:
            text = data.decode("utf-8", errors="replace")
    candidate = ""
    for tok in text.split():
        if URL_RE.match(tok):
            candidate = tok
            break
    if not candidate:
        candidate = text.strip()
    if URL_RE.match(candidate) and shutil.which("xdg-open"):
        subprocess.Popen(
            ["xdg-open", candidate],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
    else:
        print(f"error=invalid or missing url for {cid}", file=sys.stderr)
        sys.exit(1)


def cmd_unpin(pin_id: str) -> None:
    pins = load_pins()
    kept: list[dict[str, str]] = []
    for p in pins:
        if p.get("id") == pin_id:
            thumb = p.get("thumb", "")
            if thumb and thumb.startswith(str(PIN_BLOBS_DIR)):
                Path(thumb).unlink(missing_ok=True)
            continue
        kept.append(p)
    save_pins(kept)


def cmd_copy_pin(pin_id: str) -> None:
    for p in load_pins():
        if p.get("id") == pin_id:
            if p.get("kind") == "image":
                thumb = Path(p.get("thumb", ""))
                if thumb.exists():
                    ext = thumb.suffix.lstrip(".").lower() or "png"
                    mime = "image/jpeg" if ext in ("jpg", "jpeg") else f"image/{ext}"
                    wl_copy_bytes(thumb.read_bytes(), mime=mime)
            else:
                wl_copy_bytes(p.get("text", "").encode("utf-8"))
            break


def _build_pretty_rows(limit: int = 80) -> list[dict[str, str]]:
    rows: list[dict[str, str]] = []
    for p in load_pins():
        rows.append({
            "id": p.get("id", ""),
            "pinned": "1",
            "kind": p.get("kind", "text"),
            "preview": p.get("preview", ""),
            "thumb": p.get("thumb", ""),
            "text": p.get("text", ""),
            "label": p.get("label", ""),
        })

    img_count = 0
    for line in _cliphist_lines():
        if "\t" not in line:
            continue
        cid, preview = line.split("\t", 1)
        cid = cid.strip()
        if not cid:
            continue
        is_img = bool(BINARY_RE.match(preview.strip()) and IMG_EXT_RE.search(preview))
        rec = parse_clip_row(cid, preview, decode_thumb=(is_img and img_count < 48))
        if rec["kind"] == "image":
            img_count += 1
        rows.append({
            "id": rec["id"],
            "pinned": "0",
            "kind": rec["kind"],
            "preview": rec["preview"],
            "thumb": rec["thumb"],
            "text": "",
            "label": "",
        })
        if len(rows) >= limit:
            break
    return rows


def _interactive_fzf() -> None:
    from _cli_ui import get_style
    st = get_style()
    if not shutil.which("fzf"):
        print(f"{st.yellow}󰀦 fzf required for interactive clipboard picker{st.reset}", file=sys.stderr)
        sys.exit(1)

    ensure_watch()
    rows = _build_pretty_rows(120)
    if not rows:
        print(f"{st.dim}clipboard history is empty{st.reset}")
        return

    fzf_lines = []
    for r in rows:
        tag = "[pin]" if r["pinned"] == "1" else f"[{r['kind']}]"
        clean_prev = " ".join(r["preview"].split())[:110]
        fzf_lines.append(f"{r['pinned']}\t{r['id']}\t{r['thumb']}\t{tag} {clean_prev}")

    preview_cmd = (
        't={3}; '
        'if [ -n "$t" ] && [ -f "$t" ]; then '
        '  if [ -n "${KITTY_WINDOW_ID:-}" ] && command -v kitten >/dev/null 2>&1; then '
        '    kitten icat --clear --transfer-mode=memory --unicode-placeholder --stdin=no --place="${FZF_PREVIEW_COLUMNS}x${FZF_PREVIEW_LINES}@0x0" "$t"; '
        '  else file -b "$t"; fi; '
        'elif [ {1} = "1" ]; then '
        f'  python3 "{Path(__file__).resolve()}" _show-pin {{2}}; '
        'else cliphist decode {2} 2>/dev/null | head -c 4096; fi'
    )

    proc = subprocess.run(
        [
            "fzf",
            "--delimiter=\t",
            "--with-nth=4",
            "--reverse",
            "--height=65%",
            "--header=[clip · enter=copy · ctrl-p=pin · ctrl-d=delete]",
            "--expect=ctrl-p,ctrl-d",
            "--preview", preview_cmd,
            "--preview-window=right:55%:wrap",
        ],
        input="\n".join(fzf_lines),
        text=True,
        capture_output=True,
    )
    if proc.returncode != 0 or not proc.stdout.strip():
        return

    out_lines = proc.stdout.splitlines()
    key = out_lines[0].strip() if len(out_lines) > 1 else ""
    sel = out_lines[1] if len(out_lines) > 1 else out_lines[0]
    parts = sel.split("\t", 3)
    if len(parts) < 2:
        return
    is_pin, item_id = parts[0] == "1", parts[1]

    if key == "ctrl-p" and not is_pin:
        cmd_pin(item_id)
        print(f"{st.green}󰄲 pinned entry {item_id}{st.reset}")
    elif key == "ctrl-d":
        if is_pin:
            cmd_unpin(item_id)
        else:
            cmd_delete(item_id)
        print(f"{st.yellow}󰆴 deleted entry {item_id}{st.reset}")
    else:
        if is_pin:
            cmd_copy_pin(item_id)
        else:
            cmd_copy(item_id)
        print(f"{st.green}󰄲 copied {item_id} to clipboard{st.reset}")


def _cmd_status(as_json: bool = False) -> None:
    from _cli_ui import get_style, render_box, term_size

    rows = _build_pretty_rows(500)
    pinned = sum(1 for r in rows if r.get("pinned") == "1")
    snippets = sum(1 for r in rows if r.get("pinned") == "1" and r.get("label"))
    history = len(rows) - pinned
    ttl, _ = _load_meta()
    watching = _watcher_running()
    has_cliphist = bool(shutil.which("cliphist"))
    if as_json:
        print(json.dumps({
            "history": history,
            "pinned": pinned,
            "snippets": snippets,
            "total": len(rows),
            "watcher_active": watching,
            "ttl_seconds": ttl,
            "cliphist": has_cliphist,
        }, indent=2))
        return

    st = get_style()
    w_lbl = f"{st.green}active{st.reset}" if watching else f"{st.yellow}stopped{st.reset}"
    ttl_lbl = f"{ttl}s" if ttl > 0 else "off"
    lines = [
        f" {st.dim}├─{st.reset} {st.bold}{'watcher:':<12}{st.reset} {w_lbl} (cliphist={'ok' if has_cliphist else 'missing'} · ttl={ttl_lbl})",
        f" {st.dim}├─{st.reset} {st.bold}{'history:':<12}{st.reset} {history} entries",
        f" {st.dim}└─{st.reset} {st.bold}{'pinned:':<12}{st.reset} {pinned} items ({snippets} labeled snippets)",
    ]
    cols, _ = term_size()
    print("\n".join(render_box(lines, width=min(cols, 76), title=f"{st.cyan}{st.bold}󰅇 clip · status{st.reset}", style=st, border_color=st.cyan)))


def _extract_flag(args: list[str], flag: str) -> tuple[list[str], str | None]:
    rem: list[str] = []
    val: str | None = None
    i = 0
    while i < len(args):
        if args[i] == flag and i + 1 < len(args):
            val = args[i + 1]
            i += 2
            continue
        rem.append(args[i])
        i += 1
    return rem, val


def main() -> None:
    from _cli_ui import get_style, is_pretty_cli

    args = sys.argv[1:]
    if any(a in ("-h", "--help", "help") for a in args):
        st = get_style()
        print(
            f"{st.cyan}{st.bold}󰅇 clip{st.reset} · clipboard history, pins & snippets\n\n"
            "usage:\n"
            "  clip                           interactive fzf picker\n"
            "  clip status [--json]           show history count, pins & watcher state\n"
            "  clip list [N] [--json]         list entries + pins\n"
            "  clip copy <id> | decode <id>   copy or dump full entry text\n"
            "  clip thumb <id>                decode & resize thumbnail to cache\n"
            "  clip open <id> | open-pin <id> decode full url and open in browser\n"
            "  clip pin <id> [--label L]      pin history item\n"
            "  clip add-pin <text> [--label]  save new pin / snippet\n"
            "  clip snippet list|add|edit ... manage labeled snippets\n"
            "  clip ttl [off|15m|1h|24h|sec]  set auto-expire ttl & sweep\n"
            "  clip sweep | wipe              prune expired or wipe history cache"
        )
        return

    as_json = "--json" in args
    clean_args = [a for a in args if a not in ("--json", "--pretty", "--kv", "--no-color")]
    pretty = is_pretty_cli(
        sys.argv,
        ("clip",),
        raw_cmds=(
            "ensure-watch",
            "watch-store",
            "list",
            "copy",
            "decode",
            "thumb",
            "open",
            "open-pin",
            "pin",
            "unpin",
            "copy-pin",
            "add-pin",
            "edit-pin",
            "ttl",
            "sweep",
            "delete",
            "wipe",
            "_show-pin",
        ),
    )

    if not clean_args:
        _interactive_fzf()
        return

    action = clean_args[0].lower()
    if action in ("status", "info"):
        _cmd_status(as_json=as_json)
    elif action == "_show-pin" and len(clean_args) >= 2:
        for p in load_pins():
            if p.get("id") == clean_args[1]:
                sys.stdout.write(p.get("text", "") or p.get("preview", ""))
                break
    elif action == "ensure-watch":
        ensure_watch()
    elif action == "watch-store":
        cmd_watch_store()
    elif action == "sweep":
        expired = cmd_sweep()
        print(f"expired={expired}")
    elif action == "ttl":
        cmd_ttl(clean_args[1] if len(clean_args) > 1 else "status")
    elif action == "thumb" and len(clean_args) > 1:
        cmd_thumb(clean_args[1])
    elif action == "decode" and len(clean_args) > 1:
        data = cliphist_decode(clean_args[1])
        if data:
            sys.stdout.buffer.write(data)
    elif action == "open" and len(clean_args) > 1:
        cmd_open_url(clean_args[1], is_pin=False)
    elif action == "open-pin" and len(clean_args) > 1:
        cmd_open_url(clean_args[1], is_pin=True)
    elif action == "list":
        limit = int(clean_args[1]) if len(clean_args) > 1 and clean_args[1].isdigit() else 80
        if pretty:
            rows = _build_pretty_rows(limit)
            if as_json:
                print(json.dumps(rows, indent=2))
            else:
                for r in rows:
                    lbl = f":{r['label']}" if r.get("label") else ""
                    tag = f"[pin{lbl}]" if r["pinned"] == "1" else f"[{r['kind']}]"
                    print(f"{r['id']:<16} {tag:<12} {' '.join(r['preview'].split())[:68]}")
        else:
            cmd_list(limit)
    elif action == "copy" and len(clean_args) > 1:
        cmd_copy(clean_args[1])
    elif action == "pin" and len(clean_args) > 1:
        pos, lbl = _extract_flag(clean_args[1:], "--label")
        if pos:
            cmd_pin(pos[0], label=lbl or "")
    elif action == "add-pin":
        pos, lbl = _extract_flag(clean_args[1:], "--label")
        txt = pos[0] if pos else (sys.stdin.read() if not sys.stdin.isatty() else "")
        pid = cmd_add_pin_text(txt, label=lbl or "")
        print(f"ok={'true' if pid else 'false'}\nid={pid}")
    elif action == "edit-pin" and len(clean_args) > 1:
        pos, lbl = _extract_flag(clean_args[1:], "--label")
        pid = pos[0]
        new_txt = pos[1] if len(pos) > 1 else None
        ok = cmd_edit_pin(pid, new_txt, lbl)
        print(f"ok={'true' if ok else 'false'}")
    elif action == "snippet":
        sub = clean_args[1].lower() if len(clean_args) > 1 else "list"
        if sub == "list":
            snips = [p for p in load_pins() if p.get("kind") != "image"]
            if as_json:
                print(json.dumps(snips, indent=2))
            else:
                for p in snips:
                    lbl = p.get("label") or "-"
                    print(f"{p.get('id', ''):<18} [{lbl}] {' '.join(p.get('text', '').splitlines())[:64]}")
        elif sub == "add" and len(clean_args) >= 3:
            lbl = clean_args[2]
            if len(clean_args) > 3:
                txt = " ".join(clean_args[3:])
            elif not sys.stdin.isatty():
                txt = sys.stdin.read()
            elif shutil.which("wl-paste"):
                txt = subprocess.run(["wl-paste", "-n"], capture_output=True, text=True, timeout=3).stdout
            else:
                txt = ""
            pid = cmd_add_pin_text(txt, label=lbl)
            print(f"ok={'true' if pid else 'false'}\nid={pid}")
        elif sub == "edit" and len(clean_args) >= 4:
            pos, lbl = _extract_flag(clean_args[2:], "--label")
            ok = cmd_edit_pin(pos[0], pos[1] if len(pos) > 1 else "", lbl)
            print(f"ok={'true' if ok else 'false'}")
        else:
            st = get_style()
            print(f"{st.red}󰅚 usage: clip snippet <list|add <label> [text]|edit <id> <text> [--label L]>{st.reset}", file=sys.stderr)
            sys.exit(1)
    elif action == "unpin" and len(clean_args) > 1:
        cmd_unpin(clean_args[1])
    elif action == "copy-pin" and len(clean_args) > 1:
        cmd_copy_pin(clean_args[1])
    elif action == "delete" and len(clean_args) > 1:
        cmd_delete(clean_args[1])
    elif action == "wipe":
        cmd_wipe()
    else:
        st = get_style()
        print(f"{st.red}󰅚 unknown command or missing arg: {' '.join(clean_args)}{st.reset}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
