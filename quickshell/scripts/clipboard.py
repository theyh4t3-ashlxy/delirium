#!/usr/bin/env python3
from __future__ import annotations

from contextlib import contextmanager
import fcntl
import json
import os
from pathlib import Path
import re
import select
import shlex
import shutil
import stat
import subprocess
import sys
import tempfile
import time
from typing import Optional

from _cli_ui import (
    FZF_ANSI_COLORS,
    detect_image_magic_bytes as _detect_image_magic,
    escape_field,
    xdg_dir as _xdg_dir,
)


CACHE_DIR = _xdg_dir("XDG_CACHE_HOME", Path.home() / ".cache") / "quickshell" / "clip_thumbs"
DATA_DIR = _xdg_dir("XDG_DATA_HOME", Path.home() / ".local" / "share") / "quickshell"
RUNTIME_DIR = _xdg_dir("XDG_RUNTIME_DIR", Path(f"/run/user/{os.getuid()}"))
PINS_CONF = DATA_DIR / "clip_pins.conf"
META_CONF = DATA_DIR / "clip_meta.conf"
PIN_BLOBS_DIR = DATA_DIR / "clip_pins"
META_LOCK_FILE = DATA_DIR / ".clip_meta.lock"
PINS_LOCK_FILE = DATA_DIR / ".clip_pins.lock"
WATCH_PID_FILE = RUNTIME_DIR / "quickshell-clip-watch.pid"

MAX_STORE_BYTES = 25 * 1024 * 1024
SAFE_PIN_ID_RE = re.compile(r"^[A-Za-z0-9_.-]+$")
BINARY_RE = re.compile(r"^\[\[\s*binary data\s+(.+?)\s*\]\]$")
URL_RE = re.compile(r"^https?://\S+", re.IGNORECASE)
IMG_EXT_RE = re.compile(r"\b(png|jpg|jpeg|webp|gif|bmp)\b", re.IGNORECASE)
SENSITIVE_MIME_HINTS = (
    "x-kde-passwordmanagerhint", "x-gnome-privacy-hint",
    "keepass", "bitwarden", "1password", "secret",
)
ANSI_ESCAPE_RE = re.compile(r"\x1b(?:\][^\x07\x1b]*(?:\x07|\x1b\\)|\[[0-?]*[ -/]*[@-~]|[@-Z\\-_])")
RISKY_DL_EXTS = (
    ".sh", ".bash", ".zsh", ".fish", ".py", ".pl", ".run",
    ".bin", ".exe", ".msi", ".appimage", ".deb", ".rpm", ".dmg",
)


def _ensure_private_dir(path: Path) -> None:
    path.mkdir(parents=True, exist_ok=True, mode=0o700)
    if path.is_symlink():
        raise OSError(f"refusing symlinked directory: {path}")
    os.chmod(path, 0o700)


@contextmanager
def _file_lock(lock_path: Path):
    fd: Optional[int] = None
    try:
        _ensure_private_dir(lock_path.parent)
        fd = os.open(str(lock_path), os.O_CREAT | os.O_RDWR | getattr(os, "O_NOFOLLOW", 0), 0o600)
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            raise OSError("lock file is not a regular file")
        fcntl.flock(fd, fcntl.LOCK_EX)
    except OSError:
        if fd is not None:
            try:
                os.close(fd)
            except OSError:
                pass
        raise
    try:
        yield
    finally:
        for op in (lambda: fcntl.flock(fd, fcntl.LOCK_UN), lambda: os.close(fd)):
            try:
                op()
            except OSError:
                pass


def _atomic_write_bytes(path: Path, data: bytes) -> None:
    if path.parent in (DATA_DIR, PIN_BLOBS_DIR, CACHE_DIR):
        _ensure_private_dir(path.parent)
    else:
        path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=str(path.parent))
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "wb") as fh:
            fd = -1
            fh.write(data)
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp_name, path)
    except BaseException:
        if fd >= 0:
            os.close(fd)
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def _atomic_write(path: Path, text: str) -> None:
    _atomic_write_bytes(path, text.encode("utf-8"))


def _is_valid_clip_id(cid: str) -> bool:
    return bool(cid) and cid.isdigit()


def _is_valid_pin_id(pid: str) -> bool:
    return bool(pid) and not pid.startswith("-") and ".." not in pid and bool(SAFE_PIN_ID_RE.fullmatch(pid))


def _sanitize_display(text: str, keep_newlines: bool = False) -> str:
    # strip ansi/osc escapes and invisible control chars before printing untrusted clipboard text
    cleaned = ANSI_ESCAPE_RE.sub("", text or "")
    out: list[str] = []
    for ch in cleaned:
        code = ord(ch)
        if ch == "\n":
            out.append("\n" if keep_newlines else " ")
        elif ch == "\t":
            out.append(" ")
        elif code < 32 or code == 127 or (0x80 <= code <= 0x9F):
            continue
        else:
            out.append(ch)
    return "".join(out)


def _has_terminal_escapes(data: bytes | str) -> bool:
    # ignore benign crlf, flag lone cr overwrite tricks, esc/osc, nul, and weird control bytes
    if isinstance(data, bytes):
        sample = data.replace(b"\r\n", b"\n")
        return any((b < 32 and b not in (9, 10)) or b == 127 for b in sample)
    sample_s = data.replace("\r\n", "\n")
    return any((ord(c) < 32 and c not in ("\t", "\n")) or ord(c) == 127 for c in sample_s)


def unescape_field(raw: str) -> str:
    esc_map = {"0": "\x00", "n": "\n", "r": "\r", "e": "=", "c": ",", "s": ";", "p": "|"}
    out: list[str] = []
    i, n = 0, len(raw)
    while i < n:
        ch = raw[i]
        if ch == "\\" and i + 1 < n:
            out.append(esc_map.get(raw[i + 1], raw[i + 1]))
            i += 2
        else:
            out.append(ch)
            i += 1
    return "".join(out)


def parse_records(raw: str, prefix: str) -> list[dict[str, str]]:
    by_idx: dict[int, dict[str, str]] = {}
    head = prefix + "."
    for line in raw.split("\n"):
        s = line.rstrip("\r\n")
        if not s.strip() or s.lstrip().startswith("#") or "=" not in s:
            continue
        key, val = s.split("=", 1)
        key = key.strip()
        if not key.startswith(head):
            continue
        rest = key[len(head):]
        if "." not in rest:
            continue
        idx_str, field = rest.split(".", 1)
        if idx_str.isdigit():
            by_idx.setdefault(int(idx_str), {})[field] = unescape_field(val)
    return [by_idx[i] for i in sorted(by_idx)]


def serialize_records(records: list[dict[str, str]], prefix: str, fields: list[str]) -> str:
    lines = [f"# quickshell native {prefix} store", f"count={len(records)}"]
    for i, rec in enumerate(records):
        for f in fields:
            lines.append(f"{prefix}.{i}.{f}={escape_field(rec.get(f, ''))}")
    return "\n".join(lines) + "\n"


def emit_records(records: list[dict[str, str]], prefix: str, fields: list[str]) -> None:
    sys.stdout.write(serialize_records(records, prefix, fields))


class _FallbackStyle:
    def __init__(self, use_color: bool):
        self.enabled = use_color
        self.reset = "\033[0m" if use_color else ""
        self.bold = "\033[1m" if use_color else ""
        self.dim = "\033[2m" if use_color else ""
        self.cyan = "\033[38;5;81m" if use_color else ""
        self.green = "\033[38;5;120m" if use_color else ""
        self.yellow = "\033[38;5;221m" if use_color else ""
        self.red = "\033[38;5;203m" if use_color else ""
        self.magenta = "\033[38;5;141m" if use_color else ""
        self.blue = "\033[38;5;75m" if use_color else ""
        self.white = "\033[37m" if use_color else ""


def _get_ui(no_color: bool = False):
    use_color = (not no_color) and (os.environ.get("NO_COLOR") is None) and sys.stdout.isatty()
    try:
        from _cli_ui import get_style, render_box, term_size
        return get_style(force=use_color), render_box, term_size
    except Exception:
        st = _FallbackStyle(use_color)

        def _term_size() -> tuple[int, int]:
            sz = shutil.get_terminal_size((80, 24))
            return sz.columns, sz.lines

        def _render_box(lines: list[str], width: int = 76, title: str = "", style: object = st, border_color: str = "") -> list[str]:
            vis = lambda s: len(ANSI_ESCAPE_RE.sub("", s))
            bc = border_color or st.cyan
            inner = max(width - 2, max((vis(l) for l in lines), default=20) + 2, vis(title) + 4)
            top = f"{bc}╭─{st.reset} {title} {bc}{'─' * max(0, inner - vis(title) - 3)}╮{st.reset}" if title else f"{bc}╭{'─' * inner}╮{st.reset}"
            body = [f"{bc}│{st.reset}{ln}{' ' * max(0, inner - vis(ln))}{bc}│{st.reset}" for ln in lines]
            return [top, *body, f"{bc}╰{'─' * inner}╯{st.reset}"]

        return st, _render_box, _term_size


def _load_meta_unlocked() -> tuple[int, dict[str, int]]:
    if not META_CONF.exists():
        return 0, {}
    ttl, seen = 0, {}
    for line in META_CONF.read_text(encoding="utf-8", errors="ignore").splitlines():
        s = line.strip()
        if not s or s.startswith("#") or "=" not in s:
            continue
        k, v = (p.strip() for p in s.split("=", 1))
        if k == "ttl_seconds" and v.isdigit():
            ttl = int(v)
        elif k.startswith("ts.") and v.isdigit():
            seen[k[3:]] = int(v)
    return ttl, seen


def _load_meta() -> tuple[int, dict[str, int]]:
    with _file_lock(META_LOCK_FILE):
        return _load_meta_unlocked()


def _save_meta_unlocked(ttl_seconds: int, seen: dict[str, int]) -> None:
    lines = [
        "# quickshell clipboard metadata & ttl table",
        f"ttl_seconds={max(0, int(ttl_seconds))}",
    ]
    for cid in sorted(seen.keys(), key=lambda x: int(x) if x.isdigit() else 0, reverse=True)[:2000]:
        lines.append(f"ts.{cid}={int(seen[cid])}")
    _atomic_write(META_CONF, "\n".join(lines) + "\n")


def confirm_action(
    action: str, reason: str, details: list[str] | None = None,
    force_yes: bool = False, require_word: str = "yes",
) -> bool:
    if force_yes:
        return True

    st, _, _ = _get_ui()
    if not (sys.stdin.isatty() and sys.stderr.isatty()):
        sys.stderr.write(f"{st.red}confirmation required [{action}]: {reason}{st.reset}\n")
        for line in (details or []):
            sys.stderr.write(f"  {st.dim}{line}{st.reset}\n")
        sys.stderr.write(f"  {st.dim}re-run with --yes to proceed{st.reset}\n")
        return False

    sys.stderr.write(f"{st.yellow}confirmation required [{action}]:{st.reset} {reason}\n")
    for line in (details or []):
        sys.stderr.write(f"  {st.cyan}{line}{st.reset}\n")
    prompt = f"  type '{require_word}' to continue (default=NO): "
    try:
        ans = input(prompt).strip().lower()
    except (EOFError, KeyboardInterrupt):
        sys.stderr.write("\naborted.\n")
        return False

    ok = ans == require_word
    if not ok:
        sys.stderr.write(f"{st.dim}cancelled — nothing executed.{st.reset}\n")
    return ok


def cliphist_decode(cid: str) -> bytes:
    if not _is_valid_clip_id(cid) or not shutil.which("cliphist"):
        return b""
    proc = None
    try:
        proc = subprocess.Popen(
            ["cliphist", "decode", cid],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        )
        assert proc.stdout is not None
        fd = proc.stdout.fileno()
        os.set_blocking(fd, False)
        deadline = time.monotonic() + 5.0
        buf = bytearray()
        while True:
            rem = deadline - time.monotonic()
            if rem <= 0:
                proc.kill()
                proc.wait(timeout=1)
                return b""
            ready, _, _ = select.select([fd], [], [], rem)
            if not ready:
                proc.kill()
                proc.wait(timeout=1)
                return b""
            chunk = os.read(fd, 65536)
            if not chunk:
                break
            buf.extend(chunk)
            if len(buf) > MAX_STORE_BYTES:
                proc.kill()
                proc.wait(timeout=1)
                return b""
        rc = proc.wait(timeout=max(0.1, deadline - time.monotonic()))
        return bytes(buf) if rc == 0 else b""
    except Exception:
        if proc is not None and proc.poll() is None:
            proc.kill()
            try:
                proc.wait(timeout=1)
            except Exception:
                pass
        return b""


def wl_copy_bytes(data: bytes, mime: str | None = None) -> bool:
    if not shutil.which("wl-copy"):
        sys.stderr.write("error=wl-copy not found in PATH\n")
        return False
    if len(data) > MAX_STORE_BYTES:
        sys.stderr.write("error=clipboard payload exceeds size limit\n")
        return False
    cmd = ["wl-copy", "--type", mime] if mime else ["wl-copy"]
    proc = None
    try:
        proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        assert proc.stdin is not None
        fd = proc.stdin.fileno()
        os.set_blocking(fd, False)
        view = memoryview(data)
        sent = 0
        deadline = time.monotonic() + 2.0
        while sent < len(view):
            rem = deadline - time.monotonic()
            if rem <= 0:
                proc.kill()
                return False
            _, writable, _ = select.select([], [fd], [], rem)
            if not writable:
                proc.kill()
                return False
            try:
                n = os.write(fd, view[sent : sent + 65536])
                if n <= 0:
                    break
                sent += n
            except BlockingIOError:
                continue
            except BrokenPipeError:
                break
        try:
            proc.stdin.close()
        except OSError:
            pass
        try:
            rc = proc.wait(timeout=max(0.2, deadline - time.monotonic()))
            return rc == 0
        except subprocess.TimeoutExpired:
            # wl-copy forks into background to serve the selection; timeout means still serving
            return True
    except Exception:
        if proc is not None and proc.poll() is None:
            proc.kill()
        return False


def _watcher_running() -> bool:
    if WATCH_PID_FILE.exists():
        try:
            pid = int(WATCH_PID_FILE.read_text(encoding="utf-8").strip())
            os.kill(pid, 0)
            cmdline = Path(f"/proc/{pid}/cmdline").read_bytes().replace(b"\x00", b" ").decode("utf-8", errors="ignore")
            if "wl-paste" in cmdline and "watch-store" in cmdline:
                return True
        except Exception:
            pass
    if not shutil.which("pgrep"):
        return False
    return subprocess.run(["pgrep", "-u", str(os.getuid()), "-f", r"wl-paste.*clipboard\.py watch-store"], capture_output=True).returncode == 0


def ensure_watch() -> None:
    if not (shutil.which("wl-paste") and shutil.which("cliphist")) or _watcher_running():
        return
    if shutil.which("pkill"):
        subprocess.run(["pkill", "-u", str(os.getuid()), "-f", r"wl-paste.*cliphist store"], capture_output=True)
    proc = subprocess.Popen(
        ["wl-paste", "--watch", sys.executable, str(Path(__file__).resolve()), "watch-store"],
        stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True,
    )
    try:
        _atomic_write(WATCH_PID_FILE, f"{proc.pid}\n")
    except OSError:
        pass


def _cliphist_lines() -> list[str]:
    if not shutil.which("cliphist"):
        return []
    try:
        res = subprocess.run(["cliphist", "list"], capture_output=True, text=True, timeout=5)
        return res.stdout.splitlines() if (res.returncode == 0 and res.stdout) else []
    except Exception:
        return []


def _sweep_locked(
    lines: Optional[list[str]] = None,
    ttl_override: int | None = None,
    dry_run: bool = False,
    add_ids: Sequence[str] = (),
) -> tuple[int, list[str]]:
    with _file_lock(META_LOCK_FILE):
        raw_lines = _cliphist_lines() if lines is None else lines
        ttl, seen = _load_meta_unlocked()
        orig_seen = dict(seen)
        if ttl_override is not None:
            ttl = max(0, int(ttl_override))
        now = int(time.time())
        for cid in add_ids:
            if _is_valid_clip_id(cid) and cid not in seen:
                seen[cid] = now

        active_ids: set[str] = set()
        expired_lines: list[tuple[str, str]] = []
        kept_lines: list[str] = []

        for line in raw_lines:
            if "\t" not in line:
                continue
            cid = line.split("\t", 1)[0].strip()
            if not _is_valid_clip_id(cid):
                kept_lines.append(line)
                continue
            ts = seen.get(cid)
            if ts is None:
                seen[cid] = now
                active_ids.add(cid)
                kept_lines.append(line)
            elif ttl > 0 and (now - ts) >= ttl:
                expired_lines.append((cid, line))
            else:
                active_ids.add(cid)
                kept_lines.append(line)

        if dry_run:
            return len(expired_lines), raw_lines

        for cid, line in expired_lines:
            subprocess.run(["cliphist", "delete"], input=line + "\n", text=True, timeout=5, capture_output=True)
            if CACHE_DIR.exists():
                for p in CACHE_DIR.glob(f"{cid}.*"):
                    p.unlink(missing_ok=True)
            seen.pop(cid, None)

        new_seen = {k: v for k, v in seen.items() if k in active_ids}
        if new_seen != orig_seen or expired_lines:
            _save_meta_unlocked(ttl, new_seen)
        return len(expired_lines), kept_lines


def cmd_sweep(ttl_override: int | None = None, dry_run: bool = False) -> int:
    count, _ = _sweep_locked(ttl_override=ttl_override, dry_run=dry_run)
    return count


def cmd_ttl(arg: str = "", force_yes: bool = False) -> None:
    ttl, _ = _load_meta()
    s = (arg or "").strip().lower()
    if s in ("", "status", "get"):
        print(f"ttl_seconds={ttl}")
        return
    if s in ("off", "none", "disable", "0"):
        new_ttl = 0
    elif s.endswith("m") and s[:-1].isdigit():
        new_ttl = int(s[:-1]) * 60
    elif s.endswith("h") and s[:-1].isdigit():
        new_ttl = int(s[:-1]) * 3600
    elif s.isdigit():
        new_ttl = int(s)
    else:
        print(f"error=invalid ttl '{arg}'", file=sys.stderr)
        sys.exit(1)

    if new_ttl > 0:
        would_expire = cmd_sweep(new_ttl, dry_run=True)
        if would_expire > 0:
            if not confirm_action("ttl", f"setting ttl={new_ttl}s would immediately expire {would_expire} items", force_yes=force_yes):
                sys.exit(1)

    with _file_lock(META_LOCK_FILE):
        _, cur_seen = _load_meta_unlocked()
        _save_meta_unlocked(new_ttl, cur_seen)
    print(f"ttl_seconds={new_ttl}\nexpired={cmd_sweep(new_ttl)}")


def _is_sensitive_clipboard() -> bool:
    clip_state = os.environ.get("CLIPBOARD_STATE", "").strip().lower()
    if clip_state in ("clear", "sensitive", "nil"):
        return True
    if not shutil.which("wl-paste"):
        return True
    try:
        res = subprocess.run(["wl-paste", "--list-types"], capture_output=True, text=True, timeout=2)
        if res.returncode != 0:
            return True
        lowered = res.stdout.lower()
        return any(hint in lowered for hint in SENSITIVE_MIME_HINTS)
    except Exception:
        return True


def cmd_watch_store() -> None:
    if _is_sensitive_clipboard() or not shutil.which("cliphist"):
        return
    raw = sys.stdin.buffer.read(MAX_STORE_BYTES + 1)
    if not raw or len(raw) > MAX_STORE_BYTES:
        return
    if subprocess.run(["cliphist", "store"], input=raw, capture_output=True, timeout=5).returncode != 0:
        return
    lines = _cliphist_lines()
    newest_ids: list[str] = []
    if lines and "\t" in lines[0]:
        newest = lines[0].split("\t", 1)[0].strip()
        if _is_valid_clip_id(newest):
            newest_ids.append(newest)
    _sweep_locked(lines=lines, add_ids=newest_ids)


def _cached_thumb(cid: str) -> str:
    if not _is_valid_clip_id(cid) or not CACHE_DIR.exists():
        return ""
    cache_root = CACHE_DIR.resolve()
    for ext in ("png", "jpg", "jpeg", "webp"):
        cand = (CACHE_DIR / f"{cid}.{ext}").resolve()
        if cand.is_relative_to(cache_root) and cand.is_file() and cand.stat().st_size > 0:
            return str(cand)
    return ""


def ensure_thumb(cid: str, ext: str) -> str:
    if not _is_valid_clip_id(cid):
        return ""
    existing = _cached_thumb(cid)
    if existing:
        return existing

    data = cliphist_decode(cid)
    if not data:
        return ""
    magic_fmt = _detect_image_magic(data)
    if not magic_fmt:
        return ""

    _ensure_private_dir(CACHE_DIR)
    out_ext = "jpg" if (ext.lower() in ("jpg", "jpeg") or magic_fmt == "jpeg") else "png"
    thumb = CACHE_DIR / f"{cid}.{out_ext}"
    if shutil.which("magick"):
        fd, tmp_name = tempfile.mkstemp(prefix=f".{cid}.", suffix=f".{out_ext}", dir=str(CACHE_DIR))
        os.close(fd)
        try:
            subprocess.run(
                ["magick", f"{magic_fmt}:-[0]", "-auto-orient", "-thumbnail", "480x280>", tmp_name],
                input=data, capture_output=True, check=True, timeout=6,
            )
            tmp_p = Path(tmp_name)
            if tmp_p.exists() and tmp_p.stat().st_size > 0:
                os.replace(tmp_name, thumb)
                return str(thumb)
        except Exception:
            pass
        try:
            os.unlink(tmp_name)
        except OSError:
            pass

    if magic_fmt in ("png", "jpeg", "webp") and len(data) <= 4 * 1024 * 1024:
        fb_ext = "jpg" if magic_fmt == "jpeg" else magic_fmt
        fb_thumb = CACHE_DIR / f"{cid}.{fb_ext}"
        _atomic_write_bytes(fb_thumb, data)
        return str(fb_thumb)
    return ""


def parse_clip_row(cid: str, preview: str, decode_thumb: bool) -> dict[str, str]:
    clean_prev = _sanitize_display(preview)
    m = BINARY_RE.match(clean_prev.strip())
    if m:
        meta = m.group(1).strip()
        ext_m = IMG_EXT_RE.search(meta)
        if ext_m:
            thumb = ensure_thumb(cid, ext_m.group(1).lower()) if decode_thumb else _cached_thumb(cid)
            return {"id": cid, "kind": "image", "preview": f"image ({meta})", "meta": meta, "thumb": thumb}
        return {"id": cid, "kind": "binary", "preview": f"binary ({meta})", "meta": meta, "thumb": ""}
    if URL_RE.match(clean_prev.strip()):
        return {"id": cid, "kind": "link", "preview": clean_prev, "meta": "url", "thumb": ""}
    return {"id": cid, "kind": "text", "preview": clean_prev, "meta": "text", "thumb": ""}


def _scan_thumb_cache() -> dict[str, str]:
    cache_map: dict[str, str] = {}
    if not CACHE_DIR.is_dir():
        return cache_map
    try:
        with os.scandir(CACHE_DIR) as it:
            for entry in it:
                name = entry.name
                if name.startswith("."):
                    continue
                dot = name.rfind(".")
                if dot <= 0:
                    continue
                stem, ext = name[:dot], name[dot + 1 :].lower()
                if ext not in ("png", "jpg", "jpeg", "webp"):
                    continue
                try:
                    if entry.is_file() and entry.stat().st_size > 0 and stem not in cache_map:
                        cache_map[stem] = entry.path
                except OSError:
                    continue
    except OSError:
        pass
    return cache_map


def cmd_list(limit: int = 80) -> None:
    ttl, _ = _load_meta()
    lines = _sweep_locked(ttl_override=ttl)[1] if ttl > 0 else _cliphist_lines()
    thumb_cache = _scan_thumb_cache()
    records: list[dict[str, str]] = []
    uncached_imgs: list[tuple[int, str, str]] = []
    img_count = 0
    if limit > 0:
        for line in lines:
            if "\t" not in line:
                continue
            cid, preview = line.split("\t", 1)
            cid = cid.strip()
            if not _is_valid_clip_id(cid):
                continue
            clean_prev = _sanitize_display(preview)
            m = BINARY_RE.match(clean_prev.strip())
            if m:
                meta = m.group(1).strip()
                ext_m = IMG_EXT_RE.search(meta)
                if ext_m:
                    cached = thumb_cache.get(cid, "")
                    idx = len(records)
                    records.append({"id": cid, "kind": "image", "preview": f"image ({meta})", "meta": meta, "thumb": cached})
                    if not cached and img_count < 48:
                        uncached_imgs.append((idx, cid, ext_m.group(1).lower()))
                    img_count += 1
                else:
                    records.append({"id": cid, "kind": "binary", "preview": f"binary ({meta})", "meta": meta, "thumb": ""})
            elif URL_RE.match(clean_prev.strip()):
                records.append({"id": cid, "kind": "link", "preview": clean_prev, "meta": "url", "thumb": ""})
            else:
                records.append({"id": cid, "kind": "text", "preview": clean_prev, "meta": "text", "thumb": ""})
            if len(records) >= limit:
                break

    if len(uncached_imgs) == 1:
        idx, cid, ext = uncached_imgs[0]
        records[idx]["thumb"] = ensure_thumb(cid, ext)
    elif len(uncached_imgs) > 1:
        from concurrent.futures import ThreadPoolExecutor

        with ThreadPoolExecutor(max_workers=min(4, len(uncached_imgs))) as pool:
            thumbs = list(pool.map(lambda item: ensure_thumb(item[1], item[2]), uncached_imgs))
        for (idx, _, _), thumb in zip(uncached_imgs, thumbs):
            records[idx]["thumb"] = thumb

    emit_records(records, "clip", ["id", "kind", "preview", "meta", "thumb"])


def cmd_thumb(cid: str) -> None:
    if not _is_valid_clip_id(cid):
        print(f"id={escape_field(cid)}\nthumb=")
        return
    ext = "png"
    for line in _cliphist_lines():
        if line.startswith(f"{cid}\t"):
            ext_m = IMG_EXT_RE.search(line)
            if ext_m:
                ext = ext_m.group(1).lower()
            break
    print(f"id={escape_field(cid)}\nthumb={escape_field(ensure_thumb(cid, ext))}")


def _load_pins_unlocked() -> list[dict[str, str]]:
    if not PINS_CONF.exists():
        return []
    return parse_records(PINS_CONF.read_text(encoding="utf-8", errors="ignore"), "pin")


def _save_pins_unlocked(pins: list[dict[str, str]]) -> None:
    _atomic_write(PINS_CONF, serialize_records(pins, "pin", ["id", "kind", "preview", "meta", "thumb", "text", "label"]))


def load_pins() -> list[dict[str, str]]:
    with _file_lock(PINS_LOCK_FILE):
        return _load_pins_unlocked()


def save_pins(pins: list[dict[str, str]]) -> None:
    with _file_lock(PINS_LOCK_FILE):
        _save_pins_unlocked(pins)


def cmd_copy(cid: str, force_yes: bool = False) -> bool:
    data = cliphist_decode(cid)
    if not data:
        return False
    if _detect_image_magic(data) is None and _has_terminal_escapes(data):
        if not confirm_action(
            "copy", f"clip entry {cid} contains raw terminal control/escape bytes",
            details=[f"sanitized preview: {_sanitize_display(data.decode('utf-8', errors='replace'))[:100]}"],
            force_yes=force_yes,
        ):
            return False
    return wl_copy_bytes(data)


def cmd_delete(cid: str) -> bool:
    if not _is_valid_clip_id(cid):
        return False
    for line in _cliphist_lines():
        if line.startswith(f"{cid}\t"):
            subprocess.run(["cliphist", "delete"], input=line + "\n", text=True, timeout=5, capture_output=True)
            break
    if CACHE_DIR.exists():
        for p in CACHE_DIR.glob(f"{cid}.*"):
            p.unlink(missing_ok=True)
    with _file_lock(META_LOCK_FILE):
        ttl, seen = _load_meta_unlocked()
        if cid in seen:
            seen.pop(cid, None)
            _save_meta_unlocked(ttl, seen)
    return True


def cmd_wipe(force_yes: bool = False) -> bool:
    count = len(_cliphist_lines())
    if not confirm_action(
        "wipe", f"permanently wipe all {count} clipboard history entries and cached thumbnails",
        details=["pinned items & snippets will be kept, everything else is gone"],
        force_yes=force_yes,
    ):
        return False
    if shutil.which("cliphist"):
        subprocess.run(["cliphist", "wipe"], capture_output=True, timeout=5)
    if CACHE_DIR.exists():
        shutil.rmtree(CACHE_DIR, ignore_errors=True)
    with _file_lock(META_LOCK_FILE):
        ttl, _ = _load_meta_unlocked()
        _save_meta_unlocked(ttl, {})
    return True


def cmd_pin(cid: str, label: str = "") -> None:
    if not _is_valid_clip_id(cid):
        return
    preview = ""
    for line in _cliphist_lines():
        if line.startswith(f"{cid}\t"):
            preview = line.split("\t", 1)[1]
            break
    if not preview:
        return
    rec = parse_clip_row(cid, preview, decode_thumb=False)
    data = cliphist_decode(cid)
    if not data:
        return
    with _file_lock(PINS_LOCK_FILE):
        pins = _load_pins_unlocked()
        pin_id = f"{int(time.time() * 1000)}_{cid}"

        if rec["kind"] == "image":
            _ensure_private_dir(PIN_BLOBS_DIR)
            magic_fmt = _detect_image_magic(data)
            ext_m = IMG_EXT_RE.search(rec["meta"])
            ext = magic_fmt or (ext_m.group(1).lower() if ext_m else "png")
            blob_path = PIN_BLOBS_DIR / f"{pin_id}.{ext}"
            _atomic_write_bytes(blob_path, data)
            pins.insert(0, {
                "id": pin_id, "kind": "image", "preview": rec["preview"],
                "meta": rec["meta"], "thumb": str(blob_path), "text": "", "label": label.strip(),
            })
        else:
            txt = data.decode("utf-8", errors="replace")
            for existing in pins:
                if existing.get("kind") != "image" and existing.get("text", "") == txt:
                    if label.strip() and not existing.get("label"):
                        existing["label"] = label.strip()
                        _save_pins_unlocked(pins)
                    return
            pins.insert(0, {
                "id": pin_id, "kind": rec["kind"], "preview": rec["preview"],
                "meta": rec["meta"], "thumb": "", "text": txt, "label": label.strip(),
            })
        _save_pins_unlocked(pins)


def _snippet_preview(text: str) -> tuple[str, str, str]:
    clean = _sanitize_display(text).strip()
    kind = "link" if URL_RE.match(clean) else "text"
    meta = "url" if kind == "link" else "snippet"
    one_line = " ".join(clean.split())
    return kind, meta, ((one_line[:117] + "...") if len(one_line) > 120 else one_line)


def cmd_add_pin_text(text: str, label: str = "") -> str:
    if not text.strip():
        return ""
    lbl = label.strip()
    kind, meta, preview = _snippet_preview(text)
    with _file_lock(PINS_LOCK_FILE):
        pins = _load_pins_unlocked()
        for existing in pins:
            if existing.get("kind") != "image" and existing.get("text", "") == text and existing.get("label", "") == lbl:
                return existing.get("id", "")
        pin_id = f"snip_{int(time.time() * 1000)}_{os.urandom(2).hex()}"
        pins.insert(0, {"id": pin_id, "kind": kind, "preview": preview, "meta": meta, "thumb": "", "text": text, "label": lbl})
        _save_pins_unlocked(pins)
    return pin_id


def cmd_edit_pin(pin_id: str, new_text: str | None, new_label: str | None = None) -> bool:
    if not _is_valid_pin_id(pin_id):
        return False
    with _file_lock(PINS_LOCK_FILE):
        pins = _load_pins_unlocked()
        found = False
        for p in pins:
            if p.get("id") == pin_id:
                if new_text is not None and p.get("kind") != "image":
                    p["kind"], p["meta"], p["preview"] = _snippet_preview(new_text)
                    p["text"] = new_text
                if new_label is not None:
                    p["label"] = new_label.strip()
                found = True
                break
        if found:
            _save_pins_unlocked(pins)
    return found


_BIDI_RE = re.compile(r"[\u200e\u200f\u061c\u202a-\u202e\u2066-\u2069]")


def _inspect_untrusted_url(raw_text: str) -> tuple[Optional[str], list[str]]:
    import urllib.parse

    candidate = ""
    for tok in raw_text.split():
        stripped = tok.strip("<>{}\"'")
        if URL_RE.match(stripped):
            candidate = stripped
            break
    if not candidate:
        candidate = raw_text.strip().strip("<>{}\"'")

    if not candidate or any(ord(c) < 32 or ord(c) == 127 for c in candidate):
        return None, ["url is empty or contains control characters"]
    try:
        parsed = urllib.parse.urlsplit(candidate)
    except Exception:
        return None, ["could not parse url"]

    scheme = parsed.scheme.lower()
    if scheme not in ("http", "https") or not parsed.hostname:
        return None, [f"unsupported or missing scheme/host ({scheme or 'none'})"]

    warnings: list[str] = []
    host = parsed.hostname
    if scheme == "http":
        warnings.append("unencrypted http://")
    if parsed.username or parsed.password:
        warnings.append("contains embedded user@host credentials (possible phishing redirect)")
    if _BIDI_RE.search(candidate):
        warnings.append("contains unicode bidi override/invisible chars (spoofing risk)")
    if "xn--" in host.lower() or any(ord(c) > 127 for c in host):
        warnings.append(f"internationalized / punycode host ({host})")
    if parsed.port and parsed.port not in (80, 443):
        warnings.append(f"non-standard port :{parsed.port}")

    import ipaddress
    import socket

    ip_obj: Optional[ipaddress.IPv4Address | ipaddress.IPv6Address] = None
    try:
        ip_obj = ipaddress.ip_address(host)
    except ValueError:
        try:
            # catch hex (0x7f000001), integer (2130706433), octal (0177.0.0.1), and shorthand (127.1) IPv4
            ip_obj = ipaddress.IPv4Address(socket.inet_aton(host))
        except OSError:
            pass

    if ip_obj is not None:
        if ip_obj.is_private or ip_obj.is_loopback or ip_obj.is_link_local or ip_obj.is_reserved or ip_obj.is_unspecified:
            warnings.append(f"targets local/private ip ({ip_obj})")
    elif host.lower() in ("localhost", "localhost.localdomain") or host.lower().endswith(".local"):
        warnings.append(f"targets local hostname ({host})")

    if parsed.path.lower().endswith(RISKY_DL_EXTS):
        warnings.append(f"points to executable/script path ({Path(parsed.path).suffix})")
    return candidate, warnings


def cmd_open_url(cid: str, is_pin: bool = False, force_yes: bool = False) -> None:
    import urllib.parse

    text = ""
    if is_pin:
        if not _is_valid_pin_id(cid):
            print(f"error=invalid pin id {cid}", file=sys.stderr)
            sys.exit(1)
        for p in load_pins():
            if p.get("id") == cid:
                text = p.get("text", "") or p.get("preview", "")
                break
    else:
        data = cliphist_decode(cid)
        if data:
            text = data.decode("utf-8", errors="replace")

    candidate, warnings = _inspect_untrusted_url(text)
    if not candidate:
        print(f"error=invalid or missing url for {cid} ({'; '.join(warnings)})", file=sys.stderr)
        sys.exit(1)

    parsed = urllib.parse.urlsplit(candidate)
    details = [f"host: {parsed.netloc}", f"url:  {_sanitize_display(candidate)[:160]}"]
    if warnings:
        details.append(f"flags: {', '.join(warnings)}")

    reason = "launch untrusted clipboard url in browser" if not warnings else f"suspicious clipboard url ({', '.join(warnings)})"
    if not confirm_action("open-url", reason, details=details, force_yes=force_yes):
        sys.exit(1)
    if not shutil.which("xdg-open"):
        print("error=xdg-open not found in PATH", file=sys.stderr)
        sys.exit(1)

    subprocess.Popen(["xdg-open", "--", candidate], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


def cmd_unpin(pin_id: str) -> bool:
    if not _is_valid_pin_id(pin_id):
        return False
    blobs_root = PIN_BLOBS_DIR.resolve()
    with _file_lock(PINS_LOCK_FILE):
        pins = _load_pins_unlocked()
        kept: list[dict[str, str]] = []
        for p in pins:
            if p.get("id") == pin_id:
                thumb = p.get("thumb", "")
                if thumb:
                    try:
                        tp = Path(thumb).resolve()
                        if tp.is_relative_to(blobs_root):
                            tp.unlink(missing_ok=True)
                    except OSError:
                        pass
                continue
            kept.append(p)
        _save_pins_unlocked(kept)
    return True


def cmd_copy_pin(pin_id: str, force_yes: bool = False) -> bool:
    if not _is_valid_pin_id(pin_id):
        return False
    for p in load_pins():
        if p.get("id") == pin_id:
            if p.get("kind") == "image":
                raw_thumb = p.get("thumb", "")
                if not raw_thumb:
                    sys.stderr.write(f"error=pinned image blob missing for {pin_id}\n")
                    return False
                try:
                    blobs_root = PIN_BLOBS_DIR.resolve()
                    thumb = Path(raw_thumb).resolve()
                    if not thumb.is_relative_to(blobs_root):
                        sys.stderr.write(f"error=pinned image blob path outside {blobs_root}\n")
                        return False
                    fd = os.open(str(thumb), os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0))
                except OSError:
                    sys.stderr.write(f"error=pinned image blob unreadable for {pin_id}\n")
                    return False
                try:
                    st = os.fstat(fd)
                    if not stat.S_ISREG(st.st_mode) or st.st_size > MAX_STORE_BYTES:
                        sys.stderr.write(f"error=pinned image blob invalid or oversized for {pin_id}\n")
                        return False
                    with os.fdopen(fd, "rb") as fh:
                        fd = -1
                        blob = fh.read(MAX_STORE_BYTES + 1)
                    if len(blob) > MAX_STORE_BYTES:
                        return False
                finally:
                    if fd >= 0:
                        os.close(fd)
                ext = thumb.suffix.lstrip(".").lower() or "png"
                mime = "image/jpeg" if ext in ("jpg", "jpeg") else f"image/{ext}"
                return wl_copy_bytes(blob, mime=mime)
            txt = p.get("text", "")
            if _has_terminal_escapes(txt):
                if not confirm_action(
                    "copy-pin", f"pinned item {pin_id} contains raw terminal control/escape bytes",
                    details=[f"sanitized preview: {_sanitize_display(txt)[:100]}"],
                    force_yes=force_yes,
                ):
                    return False
            return wl_copy_bytes(txt.encode("utf-8"))
    return False


def _build_pretty_rows(limit: int = 80) -> list[dict[str, str]]:
    rows: list[dict[str, str]] = [{
        "id": p.get("id", ""), "pinned": "1", "kind": p.get("kind", "text"),
        "preview": _sanitize_display(p.get("preview", "")), "thumb": p.get("thumb", ""),
        "text": p.get("text", ""), "label": _sanitize_display(p.get("label", "")),
    } for p in load_pins()]

    if limit <= 0:
        return []
    img_count = 0
    for line in _cliphist_lines():
        if len(rows) >= limit:
            break
        if "\t" not in line:
            continue
        cid, preview = line.split("\t", 1)
        cid = cid.strip()
        if not _is_valid_clip_id(cid):
            continue
        is_img = bool(BINARY_RE.match(preview.strip()) and IMG_EXT_RE.search(preview))
        rec = parse_clip_row(cid, preview, decode_thumb=(is_img and img_count < 48))
        if rec["kind"] == "image":
            img_count += 1
        rows.append({"id": rec["id"], "pinned": "0", "kind": rec["kind"], "preview": rec["preview"], "thumb": rec["thumb"], "text": "", "label": ""})
    return rows[:limit]


def _render_fzf_preview(is_pin_flag: str, item_id: str, thumb_arg: str) -> None:
    if thumb_arg:
        try:
            tp = Path(thumb_arg).resolve()
            allowed_roots = [CACHE_DIR.resolve()]
            if is_pin_flag == "1":
                allowed_roots.append(PIN_BLOBS_DIR.resolve())
            in_allowed = any(tp.is_relative_to(root) for root in allowed_roots)
        except OSError:
            tp = None
            in_allowed = False
        if tp is not None and in_allowed and tp.is_file():
            cols = os.environ.get("FZF_PREVIEW_COLUMNS", "50")
            rows = os.environ.get("FZF_PREVIEW_LINES", "20")
            if os.environ.get("KITTY_WINDOW_ID") and shutil.which("kitten"):
                subprocess.run([
                    "kitten", "icat", "--clear", "--transfer-mode=memory", "--unicode-placeholder",
                    "--stdin=no", f"--place={cols}x{rows}@0x0", "--", str(tp),
                ])
                return
            if shutil.which("chafa"):
                subprocess.run(["chafa", f"--size={cols}x{rows}", "--animate=off", "--", str(tp)])
                return
            if shutil.which("file"):
                subprocess.run(["file", "-b", "--", str(tp)])
                return
            print(f"image file: {tp.name} ({tp.stat().st_size} bytes)")
            return

    if is_pin_flag == "1":
        if _is_valid_pin_id(item_id):
            for p in load_pins():
                if p.get("id") == item_id:
                    sys.stdout.write(_sanitize_display(p.get("text", "") or p.get("preview", ""), keep_newlines=True)[:4096])
                    return
        return

    data = cliphist_decode(item_id)
    if data:
        sys.stdout.write(_sanitize_display(data[:4096].decode("utf-8", errors="replace"), keep_newlines=True))


def _interactive_fzf() -> None:
    st, _, _ = _get_ui()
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
        badge = f"pin:{r['label']}" if (r["pinned"] == "1" and r.get("label")) else ("pin" if r["pinned"] == "1" else r["kind"])
        clean_prev = " ".join(r["preview"].split())[:110]
        fzf_lines.append(f"{r['pinned']}\t{r['id']}\t{(r['thumb'] or '').replace(chr(9), ' ')}\t[{badge:<7}] {clean_prev}")

    preview_cmd = f"{shlex.quote(sys.executable)} {shlex.quote(str(Path(__file__).resolve()))} _preview {{1}} {{2}} {{3}}"
    env = dict(os.environ)
    env["SHELL"] = "/bin/sh"
    proc = subprocess.run(
        [
            "fzf", f"--color={'bw' if os.environ.get('NO_COLOR') is not None else FZF_ANSI_COLORS}",
            "--border=rounded", "--prompt=❯ ", "--pointer=▶",
            "--info=inline-right", "--delimiter=\t", "--with-nth=4", "--reverse", "--height=65%",
            "--header=( ✧_✧ ) clip • enter=copy • ctrl-p=pin • ctrl-d=delete • ctrl-o=open url",
            "--expect=ctrl-p,ctrl-d,ctrl-o", "--preview", preview_cmd, "--preview-window=right:55%:wrap",
        ],
        input="\n".join(fzf_lines), text=True, capture_output=True, env=env,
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
        if cmd_unpin(item_id) if is_pin else cmd_delete(item_id):
            print(f"{st.yellow}󰆴 deleted entry {item_id}{st.reset}")
    elif key == "ctrl-o":
        cmd_open_url(item_id, is_pin=is_pin)
    else:
        if cmd_copy_pin(item_id) if is_pin else cmd_copy(item_id):
            print(f"{st.green}󰄲 copied {item_id} to clipboard{st.reset}")


def _cmd_status(as_json: bool = False, no_color: bool = False) -> None:
    st, render_box, term_size = _get_ui(no_color=no_color)
    rows = _build_pretty_rows(500)
    pinned = sum(1 for r in rows if r.get("pinned") == "1")
    snippets = sum(1 for r in rows if r.get("pinned") == "1" and r.get("label"))
    history = len(rows) - pinned
    with _file_lock(META_LOCK_FILE):
        ttl, _ = _load_meta_unlocked()
    watching = _watcher_running()
    has_cliphist = bool(shutil.which("cliphist"))
    if as_json:
        print(json.dumps({
            "history": history, "pinned": pinned, "snippets": snippets, "total": len(rows),
            "watcher_active": watching, "ttl_seconds": ttl, "cliphist": has_cliphist,
        }, indent=2))
        return

    w_lbl = f"{st.green}● active{st.reset}" if watching else f"{st.yellow}○ stopped{st.reset}"
    ttl_lbl = f"{ttl}s" if ttl > 0 else "off"
    rows = [
        ("watcher", f"{w_lbl} {st.dim}(cliphist={'ok' if has_cliphist else 'missing'} · ttl={ttl_lbl}){st.reset}"),
        ("history", f"{st.cyan}{history}{st.reset} entries"),
        ("pinned", f"{st.magenta}{pinned}{st.reset} items {st.dim}({snippets} labeled snippets){st.reset}"),
    ]
    try:
        from _cli_ui import render_kv_tree
        lines = render_kv_tree(rows, key_width=12, style=st)
    except Exception:
        lines = [f" {st.bold}{k + ':':<12}{st.reset} {v}" for k, v in rows]
    cols, _ = term_size()
    print("\n".join(render_box(lines, width=min(cols, 78), title=f"{st.cyan}{st.bold}󰅇 clip · status{st.reset}", style=st, border_color=st.cyan)))


def _extract_flag(args: list[str], flag: str) -> tuple[list[str], Optional[str]]:
    rem: list[str] = []
    val: Optional[str] = None
    i, literal = 0, False
    while i < len(args):
        a = args[i]
        if not literal and a == "--":
            literal = True
            i += 1
            continue
        if not literal and a == flag and i + 1 < len(args):
            val = args[i + 1]
            i += 2
            continue
        if not literal and a.startswith(f"{flag}="):
            val = a.split("=", 1)[1]
            i += 1
            continue
        rem.append(a)
        i += 1
    return rem, val


def _detect_pretty(argv: list[str], as_json: bool) -> bool:
    if "--kv" in argv:
        return False
    if "--pretty" in argv or as_json:
        return True
    try:
        from _cli_ui import is_pretty_cli
        return is_pretty_cli(
            argv, ("clip",),
            raw_cmds=(
                "ensure-watch", "watch-store", "list", "copy", "decode", "thumb",
                "open", "open-pin", "pin", "unpin", "copy-pin", "add-pin",
                "edit-pin", "ttl", "sweep", "delete", "wipe", "_show-pin", "_preview",
            ),
        )
    except Exception:
        return sys.stdout.isatty()


def _print_help(no_color: bool = False) -> None:
    st, _, _ = _get_ui(no_color=no_color)
    try:
        from _cli_ui import render_help_box
        sections = [
            ("usage", [
                ("clip", "interactive fzf picker"),
                ("clip status [--json]", "show history count, pins & watcher state"),
                ("clip list [N] [--json]", "list entries + pins"),
                ("clip copy <id> | decode <id>", "copy or dump entry (--yes skips escape prompt)"),
                ("clip thumb <id>", "decode & resize thumbnail to cache"),
                ("clip open <id> | open-pin <id>", "inspect url & launch browser (prompts first)"),
                ("clip pin <id> [--label L]", "pin history item"),
                ("clip add-pin <text> [--label]", "save new pin / snippet"),
                ("clip snippet list|add|edit ...", "manage labeled snippets"),
                ("clip ttl [off|15m|1h|24h|sec]", "set auto-expire ttl & sweep"),
                ("clip sweep | wipe", "prune expired or wipe history cache"),
            ]),
            ("flags", [
                ("-y, --yes, --force", "skip confirmation prompts in scripts/quickshell"),
            ]),
        ]
        print("\n".join(render_help_box("clip", "clipboard history, pins & snippets", sections, icon="󰅇", max_width=88, border_color=st.cyan, style=st)))
    except Exception:
        print(
            f"{st.cyan}{st.bold}󰅇 clip{st.reset} {st.dim}· clipboard history, pins & snippets{st.reset}\n\n"
            f"{st.bold}usage:{st.reset}\n"
            "  clip                           interactive fzf picker\n"
            "  clip status [--json]           show history count, pins & watcher state\n"
            "  clip list [N] [--json]         list entries + pins\n"
            "  clip copy <id> | decode <id>   copy or dump entry (--yes skips escape prompt)\n"
            "  clip thumb <id>                decode & resize thumbnail to cache\n"
            "  clip open <id> | open-pin <id> inspect url & launch browser (prompts first)\n"
            "  clip pin <id> [--label L]      pin history item\n"
            "  clip add-pin <text> [--label]  save new pin / snippet\n"
            "  clip snippet list|add|edit ... manage labeled snippets\n"
            "  clip ttl [off|15m|1h|24h|sec]  set auto-expire ttl & sweep\n"
            "  clip sweep | wipe              prune expired or wipe history cache"
        )


def main() -> None:
    args = sys.argv[1:]
    before_ddash = args[:args.index("--")] if "--" in args else args
    no_color = "--no-color" in before_ddash
    if any(a in ("-h", "--help", "help") for a in before_ddash):
        _print_help(no_color=no_color)
        return

    as_json = "--json" in before_ddash
    force_yes = any(a in ("-y", "--yes", "--force") for a in before_ddash)
    meta_flags = {"--json", "--pretty", "--kv", "--no-color", "-y", "--yes", "--force"}
    clean_args: list[str] = []
    after_ddash = False
    expect_flag_val = False
    for a in args:
        if after_ddash:
            clean_args.append(a)
        elif expect_flag_val:
            clean_args.append(a)
            expect_flag_val = False
        elif a == "--":
            after_ddash = True
            clean_args.append(a)
        elif a == "--label":
            clean_args.append(a)
            expect_flag_val = True
        elif a not in meta_flags:
            clean_args.append(a)
        else:
            pass
    # Fix force_yes/as_json if they appeared as `--label` value
    # Re-scan clean_args? Only flags NOT consumed by `--label` count as meta_flags:
    force_yes = False
    as_json = False
    skip_next = False
    for a in before_ddash:
        if skip_next:
            skip_next = False
            continue
        if a == "--label":
            skip_next = True
        elif a in ("-y", "--yes", "--force"):
            force_yes = True
        elif a == "--json":
            as_json = True

    pretty = _detect_pretty(sys.argv, as_json=as_json)
    if not clean_args:
        _interactive_fzf()
        return

    action = clean_args[0].lower()
    st, _, _ = _get_ui(no_color=no_color)

    if action in ("status", "info"):
        _cmd_status(as_json=as_json, no_color=no_color)
    elif action == "_preview" and len(clean_args) >= 4:
        _render_fzf_preview(clean_args[1], clean_args[2], clean_args[3])
    elif action == "_show-pin" and len(clean_args) >= 2:
        if _is_valid_pin_id(clean_args[1]):
            for p in load_pins():
                if p.get("id") == clean_args[1]:
                    sys.stdout.write(_sanitize_display(p.get("text", "") or p.get("preview", ""), keep_newlines=True))
                    break
    elif action == "ensure-watch":
        ensure_watch()
    elif action == "watch-store":
        cmd_watch_store()
    elif action == "sweep":
        print(f"expired={cmd_sweep()}")
    elif action == "ttl":
        cmd_ttl(clean_args[1] if len(clean_args) > 1 else "status", force_yes=force_yes)
    elif action == "thumb" and len(clean_args) > 1:
        cmd_thumb(clean_args[1])
    elif action == "decode" and len(clean_args) > 1:
        data = cliphist_decode(clean_args[1])
        if data:
            if sys.stdout.isatty() and _detect_image_magic(data) is None and _has_terminal_escapes(data):
                if not confirm_action("decode", f"entry {clean_args[1]} contains raw terminal escape bytes", force_yes=force_yes):
                    sys.exit(1)
            sys.stdout.buffer.write(data)
    elif action == "open" and len(clean_args) > 1:
        cmd_open_url(clean_args[1], is_pin=False, force_yes=force_yes)
    elif action == "open-pin" and len(clean_args) > 1:
        cmd_open_url(clean_args[1], is_pin=True, force_yes=force_yes)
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
                    print(f"{r['id']:<16} {tag:<14} {' '.join(r['preview'].split())[:68]}")
        else:
            cmd_list(limit)
    elif action == "copy" and len(clean_args) > 1:
        if not cmd_copy(clean_args[1], force_yes=force_yes):
            sys.exit(1)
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
        if not pos:
            sys.exit(1)
        ok = cmd_edit_pin(pos[0], pos[1] if len(pos) > 1 else None, lbl)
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
                    print(f"{p.get('id', ''):<18} [{lbl}] {_sanitize_display(' '.join(p.get('text', '').splitlines()))[:64]}")
        elif sub == "add" and len(clean_args) >= 3:
            lbl = clean_args[2]
            toks = clean_args[3:]
            if toks and toks[0] == "--":
                toks = toks[1:]
            if toks:
                txt = " ".join(toks)
            elif not sys.stdin.isatty():
                txt = sys.stdin.read()
            elif shutil.which("wl-paste"):
                try:
                    res = subprocess.run(["wl-paste", "-n"], capture_output=True, text=True, timeout=3)
                    txt = res.stdout if res.returncode == 0 else ""
                except (subprocess.SubprocessError, OSError):
                    txt = ""
            else:
                txt = ""
            pid = cmd_add_pin_text(txt, label=lbl)
            print(f"ok={'true' if pid else 'false'}\nid={pid}")
        elif sub == "edit" and len(clean_args) >= 4:
            pos, lbl = _extract_flag(clean_args[2:], "--label")
            if not pos:
                sys.exit(1)
            ok = cmd_edit_pin(pos[0], pos[1] if len(pos) > 1 else None, lbl)
            print(f"ok={'true' if ok else 'false'}")
        else:
            print(f"{st.red}󰅚 usage: clip snippet <list|add <label> [text]|edit <id> [text] [--label L]>{st.reset}", file=sys.stderr)
            sys.exit(1)
    elif action == "unpin" and len(clean_args) > 1:
        if not cmd_unpin(clean_args[1]):
            sys.exit(1)
    elif action == "copy-pin" and len(clean_args) > 1:
        if not cmd_copy_pin(clean_args[1], force_yes=force_yes):
            sys.exit(1)
    elif action == "delete" and len(clean_args) > 1:
        if not cmd_delete(clean_args[1]):
            sys.exit(1)
    elif action == "wipe":
        if not cmd_wipe(force_yes=force_yes):
            sys.exit(1)
    else:
        print(f"{st.red}󰅚 unknown command or missing arg: {' '.join(clean_args)}{st.reset}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
