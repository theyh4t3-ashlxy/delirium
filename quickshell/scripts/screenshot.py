#!/usr/bin/env python3
"""
screenshot.py — ImageMagick-backed post-processor, pixel redactor, prettifier,
clipboard helper, and notification dispatcher for quickshell's screenshot studio.
"""
import fcntl
import json
import os
import re
import select
import shutil
import stat
import struct
import subprocess
import sys
import tempfile
import time
from contextlib import contextmanager
from pathlib import Path

def _default_cache_dir() -> Path:
    rt = (os.environ.get("XDG_RUNTIME_DIR") or "").strip()
    if rt:
        return Path(rt) / "quickshell_captures"
    return Path.home() / ".local" / "state" / "quickshell" / "captures"


CACHE_DIR = _default_cache_dir()
PINS_DIR = CACHE_DIR / "pins"
MAX_CACHE_FILES = 18
MAX_PIN_FILES = 24
MAX_CLIPBOARD_BYTES = 50 * 1024 * 1024
MAX_CANVAS_SIDE = 12000
MAX_CANVAS_PIXELS = 64_000_000
HEX_COLOR_RE = re.compile(r"^#[0-9a-fA-F]{3,8}$")


@contextmanager
def _file_lock(lock_path: Path):
    lock_path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    if lock_path.parent.is_symlink():
        raise OSError(f"refusing symlinked lock directory: {lock_path.parent}")
    fd = os.open(str(lock_path), os.O_CREAT | os.O_RDWR | getattr(os, "O_NOFOLLOW", 0), 0o600)
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            raise OSError("lock file is not a regular file")
        fcntl.flock(fd, fcntl.LOCK_EX)
        try:
            yield
        finally:
            fcntl.flock(fd, fcntl.LOCK_UN)
    finally:
        os.close(fd)


def _atomic_copy_file(src: str | Path, dst: str | Path, mode: int = 0o600) -> None:
    dst_p = Path(dst)
    if dst_p.is_symlink():
        raise OSError(f"refusing to write through symlink: {dst_p}")
    dst_p.parent.mkdir(parents=True, exist_ok=True)
    src_fd = os.open(str(src), os.O_RDONLY)
    tmp_name = ""
    try:
        st = os.fstat(src_fd)
        if not stat.S_ISREG(st.st_mode):
            raise OSError("source is not a regular file")
        fd, tmp_name = tempfile.mkstemp(prefix=f".{dst_p.name}.", dir=str(dst_p.parent))
        os.fchmod(fd, mode)
        with os.fdopen(src_fd, "rb") as src_fh, os.fdopen(fd, "wb") as dst_fh:
            src_fd = -1
            fd = -1
            shutil.copyfileobj(src_fh, dst_fh)
            dst_fh.flush()
            os.fsync(dst_fh.fileno())
        os.replace(tmp_name, dst_p)
        tmp_name = ""
    finally:
        if src_fd >= 0:
            os.close(src_fd)
        if tmp_name:
            try:
                os.unlink(tmp_name)
            except OSError:
                pass


def _prune_cache_entries(directory: Path, prefixes: tuple[str, ...], keep: int) -> None:
    try:
        items: list[tuple[float, str]] = []
        with os.scandir(directory) as it:
            for entry in it:
                if entry.name.startswith(prefixes) and entry.is_file(follow_symlinks=False):
                    try:
                        items.append((entry.stat(follow_symlinks=False).st_mtime, entry.path))
                    except OSError:
                        pass
        items.sort(reverse=True)
        for _, old_path in items[keep:]:
            try:
                os.unlink(old_path)
            except OSError:
                pass
    except OSError:
        pass


def ensure_cache_dir() -> Path:
    CACHE_DIR.mkdir(parents=True, exist_ok=True, mode=0o700)
    try:
        os.chmod(CACHE_DIR, 0o700)
    except OSError:
        pass
    with _file_lock(CACHE_DIR / ".cache.lock"):
        _prune_cache_entries(CACHE_DIR, ("shot_", "clip_"), MAX_CACHE_FILES)
    return CACHE_DIR


def ensure_pins_dir() -> Path:
    CACHE_DIR.mkdir(parents=True, exist_ok=True, mode=0o700)
    PINS_DIR.mkdir(parents=True, exist_ok=True, mode=0o700)
    try:
        os.chmod(PINS_DIR, 0o700)
    except OSError:
        pass
    with _file_lock(CACHE_DIR / ".cache.lock"):
        _prune_cache_entries(PINS_DIR, ("pin_",), MAX_PIN_FILES)
    return PINS_DIR


def _kv_escape(val: str) -> str:
    return (
        str(val)
        .replace("\\", "\\\\")
        .replace("\x00", "\\0")
        .replace("\r", "\\r")
        .replace("\n", "\\n")
        .replace("=", "\\e")
        .replace(",", "\\c")
        .replace(";", "\\s")
        .replace("|", "\\p")
    )


def emit_kv(data: dict) -> None:
    for k, v in data.items():
        if isinstance(v, bool):
            print(f"{k}={'true' if v else 'false'}")
        else:
            print(f"{k}={_kv_escape('' if v is None else str(v))}")


def _human_size(n: int) -> str:
    if n < 1024:
        return f"{n} B"
    if n < 1024 * 1024:
        return f"{n / 1024:.1f} KB"
    return f"{n / (1024 * 1024):.2f} MB"


def _detect_image_magic_bytes(data: bytes, total_size: int | None = None) -> str | None:
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "png"
    if data.startswith(b"\xff\xd8\xff"):
        return "jpeg"
    if data.startswith((b"GIF87a", b"GIF89a")):
        return "gif"
    if len(data) >= 12 and data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "webp"
    if len(data) >= 26 and data.startswith(b"BM") and data[6:10] == b"\x00\x00\x00\x00":
        bmp_size, = struct.unpack_from("<I", data, 2)
        dib_size, = struct.unpack_from("<I", data, 14)
        expected = len(data) if total_size is None else total_size
        if bmp_size == expected and dib_size in (12, 40, 52, 56, 64, 108, 124):
            return "bmp"
    return None


def _detect_image_file(file_path: str | Path) -> str | None:
    try:
        p = Path(file_path)
        if not p.is_file():
            return None
        with open(p, "rb") as f:
            st = os.fstat(f.fileno())
            head = f.read(64)
        return _detect_image_magic_bytes(head, st.st_size)
    except OSError:
        return None


def _safe_magick_input(file_path: str | Path, frame: str = "[0]") -> str | None:
    fmt = _detect_image_file(file_path)
    if not fmt:
        return None
    resolved = str(Path(file_path).resolve())
    return f"{fmt}:{resolved}{frame}"


def _identify_size(path: str) -> tuple[int, int]:
    try:
        with open(path, "rb") as f:
            head = f.read(32)
            if len(head) >= 24 and head.startswith(b"\x89PNG\r\n\x1a\n") and head[12:16] == b"IHDR":
                w, h = struct.unpack_from(">II", head, 16)
                if w > 0 and h > 0:
                    return w, h
            if len(head) >= 10 and head[:6] in (b"GIF87a", b"GIF89a"):
                w, h = struct.unpack_from("<HH", head, 6)
                if w > 0 and h > 0:
                    return w, h
            if head.startswith(b"\xff\xd8\xff"):
                f.seek(2)
                while True:
                    b = f.read(1)
                    if not b:
                        break
                    if b != b"\xff":
                        continue
                    while b == b"\xff":
                        b = f.read(1)
                    if not b:
                        break
                    marker = b[0]
                    if marker in (0xD8, 0xD9, 0x01) or (0xD0 <= marker <= 0xD7):
                        continue
                    seg_len_b = f.read(2)
                    if len(seg_len_b) < 2:
                        break
                    seg_len = struct.unpack_from(">H", seg_len_b)[0]
                    if seg_len < 2:
                        break
                    if 0xC0 <= marker <= 0xCF and marker not in (0xC4, 0xC8, 0xCC):
                        sof = f.read(5)
                        if len(sof) == 5:
                            h, w = struct.unpack_from(">HH", sof, 1)
                            if w > 0 and h > 0:
                                return w, h
                        break
                    f.seek(seg_len - 2, os.SEEK_CUR)
    except OSError:
        return 0, 0

    safe_in = _safe_magick_input(path, "[0]")
    if not safe_in:
        return 0, 0
    try:
        out = subprocess.check_output(
            ["magick", "identify", "-format", "%w %h", safe_in],
            text=True,
            timeout=5,
        ).strip()
        w_s, h_s = out.split()[:2]
        return max(1, int(w_s)), max(1, int(h_s))
    except Exception:
        return 0, 0


def _wl_copy(data: bytes, mime: str | None = None) -> bool:
    if not shutil.which("wl-copy"):
        return False
    cmd = ["wl-copy", "--type", mime] if mime else ["wl-copy"]
    try:
        proc = subprocess.Popen(
            cmd,
            stdin=subprocess.PIPE,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        assert proc.stdin is not None
        try:
            proc.stdin.write(data)
        except BrokenPipeError:
            pass
        proc.stdin.close()
        try:
            return proc.wait(timeout=2) == 0
        except subprocess.TimeoutExpired:
            # wl-copy forks into the background to serve the selection
            return True
    except Exception:
        return False


def copy_image_to_clipboard(file_path: str) -> bool:
    if not file_path or not os.path.exists(file_path):
        return False
    fmt = _detect_image_file(file_path)
    if not fmt:
        return False
    try:
        if fmt == "png":
            png_bytes = Path(file_path).read_bytes()
        else:
            safe_in = _safe_magick_input(file_path, "[0]")
            if not safe_in:
                return False
            png_bytes = subprocess.check_output(
                ["magick", safe_in, "png:-"],
                timeout=8,
            )
        return _wl_copy(png_bytes, "image/png")
    except Exception:
        return False


def copy_text_to_clipboard(text: str) -> bool:
    if text is None:
        return False
    return _wl_copy(text.encode("utf-8"))


def notify_capture(preview_path: str, dest_path: str, action: str) -> None:
    file_name = Path(dest_path or preview_path).name
    if action == "copy":
        body = "copied capture to clipboard"
    elif action == "pin":
        body = "pinned capture on screen"
    elif action == "edit":
        body = f"opened {file_name} in studio"
    elif action == "save":
        body = f"saved to {file_name}"
    else:
        body = f"saved {file_name} and copied to clipboard"

    icon = preview_path if (preview_path and os.path.exists(preview_path)) else "camera-photo"
    if icon.startswith("-"):
        icon = str(Path(icon).resolve()) if os.path.exists(icon) else "camera-photo"
    try:
        subprocess.run(
            ["notify-send", "-a", "quickshell", "-i", icon, "--", "screenshot captured", body],
            check=False,
            timeout=3,
        )
    except Exception:
        pass


def apply_redactions(src_png: str, out_png: str, rects: list, logical_w: float, logical_h: float) -> bool:
    src_fmt = _detect_image_file(src_png)
    if not src_fmt:
        # Fail closed: never copy an unverified or non-image file
        return False

    if not rects:
        if src_fmt == "png":
            _atomic_copy_file(src_png, out_png, 0o600)
        else:
            safe_in = _safe_magick_input(src_png, "[0]")
            if not safe_in:
                return False
            try:
                subprocess.run(["magick", safe_in, f"png:{out_png}"], check=True, timeout=10)
            except Exception:
                return False
        return True

    img_w, img_h = _identify_size(src_png)
    if img_w <= 0 or img_h <= 0:
        # Fail closed: never copy an unredacted image when redactions were requested
        return False

    sx = (img_w / logical_w) if logical_w > 1 else 1.0
    sy = (img_h / logical_h) if logical_h > 1 else 1.0

    cur = src_png
    cur_fmt = src_fmt
    with tempfile.TemporaryDirectory(prefix="qs_redact_") as tmpdir:
        for idx, r in enumerate(rects):
            if not isinstance(r, dict):
                continue
            try:
                fx = float(r.get("x", 0)) * sx
                fy = float(r.get("y", 0)) * sy
                fw = float(r.get("w", 0)) * sx
                fh = float(r.get("h", 0)) * sy
            except Exception:
                continue

            if fw < 0:
                fx += fw
                fw = -fw
            if fh < 0:
                fy += fh
                fh = -fh

            x0 = max(0, int(round(fx)))
            y0 = max(0, int(round(fy)))
            x1 = min(img_w, int(round(fx + fw)))
            y1 = min(img_h, int(round(fy + fh)))
            rx, ry = x0, y0
            rw, rh = x1 - x0, y1 - y0
            if rw <= 0 or rh <= 0:
                continue

            cur_in = f"{cur_fmt}:{Path(cur).resolve()}[0]"
            mode = str(r.get("mode", "mosaic")).lower()
            step_out = os.path.join(tmpdir, f"step_{idx}.png")
            geom = f"{rw}x{rh}+{rx}+{ry}"

            if mode == "solid":
                color = _sanitize_hex(str(r.get("color", "#0f1016")), "#0f1016")
                cmd = [
                    "magick", cur_in,
                    "-fill", color,
                    "-draw", f"rectangle {rx},{ry} {rx + rw - 1},{ry + rh - 1}",
                    f"png:{step_out}",
                ]
            elif mode == "blur":
                cmd = [
                    "magick", cur_in,
                    "-region", geom,
                    "-blur", "0x14",
                    "+region",
                    f"png:{step_out}",
                ]
            else:
                # Irreversible pixel mosaic
                mosaic_w = max(1, rw // 14)
                mosaic_h = max(1, rh // 14)
                patch = os.path.join(tmpdir, f"patch_{idx}.png")
                subprocess.run(
                    [
                        "magick", cur_in,
                        "-crop", geom, "+repage",
                        "-filter", "box",
                        "-resize", f"{mosaic_w}x{mosaic_h}!",
                        "-filter", "point",
                        "-resize", f"{rw}x{rh}!",
                        f"png:{patch}",
                    ],
                    check=True,
                    timeout=10,
                )
                cmd = [
                    "magick", cur_in, f"png:{patch}",
                    "-geometry", f"+{rx}+{ry}",
                    "-compose", "copy", "-composite",
                    f"png:{step_out}",
                ]

            subprocess.run(cmd, check=True, timeout=10)
            cur = step_out
            cur_fmt = "png"

        if cur_fmt == "png":
            _atomic_copy_file(cur, out_png, 0o600)
        else:
            subprocess.run(["magick", f"{cur_fmt}:{Path(cur).resolve()}[0]", f"png:{out_png}"], check=True, timeout=10)
    return True


def _sanitize_hex(col: str, fallback: str) -> str:
    s = str(col or "").strip()
    if re.fullmatch(r"#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})", s):
        return s
    return fallback


def apply_prettify(src_png: str, out_png: str, cfg: dict) -> bool:
    safe_src = _safe_magick_input(src_png, "[0]")
    img_w, img_h = _identify_size(src_png)
    if not safe_src or img_w <= 0 or img_h <= 0:
        return False

    pad = max(16, min(140, int(cfg.get("padding", 48))))
    radius = max(0, min(40, int(cfg.get("radius", 14))))
    shadow = bool(cfg.get("shadow", True))
    style = str(cfg.get("style", "matugen")).lower()

    # Keep enough margin for -shadow 58x18+0+10 (36px sides, 46px bottom) when padding is small
    eff_pad = max(pad, 46) if shadow else pad

    c1 = _sanitize_hex(cfg.get("c1", "#3b82f6"), "#3b82f6")
    c2 = _sanitize_hex(cfg.get("c2", "#a855f7"), "#a855f7")
    bg_hex = _sanitize_hex(cfg.get("bg", "#10121a"), "#10121a")
    wallpaper = os.path.expanduser(str(cfg.get("wallpaper", "") or ""))

    canvas_w = img_w + eff_pad * 2
    canvas_h = img_h + eff_pad * 2
    if canvas_w > MAX_CANVAS_SIDE or canvas_h > MAX_CANVAS_SIDE or (canvas_w * canvas_h) > MAX_CANVAS_PIXELS:
        return False

    try:
        with tempfile.TemporaryDirectory(prefix="qs_pretty_") as tmpdir:
            fg_path = os.path.join(tmpdir, "fg.png")
            bg_path = os.path.join(tmpdir, "bg.png")

            # 1) Prepare rounded inner screenshot
            if radius > 0:
                mask_path = os.path.join(tmpdir, "mask.png")
                r = min(radius, img_w // 2, img_h // 2)
                subprocess.run(
                    [
                        "magick",
                        "-size", f"{img_w}x{img_h}",
                        "xc:none",
                        "-fill", "white",
                        "-draw", f"roundrectangle 0,0 {img_w - 1},{img_h - 1} {r},{r}",
                        f"png:{mask_path}",
                    ],
                    check=True,
                    timeout=8,
                )
                subprocess.run(
                    [
                        "magick", safe_src, "-alpha", "set",
                        f"png:{mask_path}", "-compose", "DstIn", "-composite",
                        f"png:{fg_path}",
                    ],
                    check=True,
                    timeout=10,
                )
            elif _detect_image_file(src_png) == "png":
                _atomic_copy_file(src_png, fg_path, 0o600)
            else:
                subprocess.run(["magick", safe_src, f"png:{fg_path}"], check=True, timeout=10)

            # Add subtle shadow onto fg layer while keeping transparent margin cleanly
            if shadow:
                fg_shadow = os.path.join(tmpdir, "fg_shadow.png")
                subprocess.run(
                    [
                        "magick", f"png:{fg_path}",
                        "(", "+clone", "-background", "black", "-shadow", "58x18+0+10", ")",
                        "+swap", "-background", "none", "-layers", "merge", "+repage",
                        f"png:{fg_shadow}",
                    ],
                    check=True,
                    timeout=10,
                )
                fg_layer = fg_shadow
            else:
                fg_layer = fg_path

            # 2) Build backdrop canvas
            safe_wp = _safe_magick_input(wallpaper, "[0]") if (style == "wallpaper" and wallpaper) else None

            if safe_wp:
                subprocess.run(
                    [
                        "magick", safe_wp,
                        "-resize", f"{canvas_w}x{canvas_h}^",
                        "-gravity", "center",
                        "-extent", f"{canvas_w}x{canvas_h}",
                        "-blur", "0x20",
                        "-modulate", "82,115,100",
                        f"png:{bg_path}",
                    ],
                    check=True,
                    timeout=12,
                )
            elif style == "oled":
                subprocess.run(
                    [
                        "magick",
                        "-size", f"{canvas_w}x{canvas_h}",
                        "radial-gradient:#181a24-#050508",
                        f"png:{bg_path}",
                    ],
                    check=True,
                    timeout=8,
                )
            elif style == "glass":
                subprocess.run(
                    [
                        "magick",
                        "-size", f"{canvas_w}x{canvas_h}",
                        f"gradient:{c1}-{bg_hex}",
                        "-blur", "0x18",
                        "-modulate", "95,90,100",
                        f"png:{bg_path}",
                    ],
                    check=True,
                    timeout=8,
                )
            else:
                # Default: smooth matugen diagonal gradient
                subprocess.run(
                    [
                        "magick",
                        "-size", f"{canvas_w}x{canvas_h}",
                        "-define", "gradient:angle=135",
                        f"gradient:{c1}-{c2}",
                        "-modulate", "92,108,100",
                        f"png:{bg_path}",
                    ],
                    check=True,
                    timeout=8,
                )

            # 3) Composite framed foreground onto backdrop
            subprocess.run(
                [
                    "magick", f"png:{bg_path}", f"png:{fg_layer}",
                    "-gravity", "center",
                    "-compose", "over", "-composite",
                    f"png:{out_png}",
                ],
                check=True,
                timeout=12,
            )
    except Exception:
        return False
    return True


def encode_final(src_png: str, dest_path: str, fmt: str, quality: int) -> str:
    safe_in = _safe_magick_input(src_png, "[0]")
    if not safe_in:
        raise ValueError("invalid source image for export")

    fmt = fmt.lower()
    if fmt == "jpeg":
        fmt = "jpg"
    if fmt not in ("png", "jpg", "webp"):
        fmt = "png"

    q = max(50, min(100, int(quality)))
    dest_p = Path(dest_path)
    if dest_p.is_symlink():
        raise ValueError(f"refusing to write through symlink: {dest_p}")
    dest_p.parent.mkdir(parents=True, exist_ok=True)
    dest_resolved = str(dest_p.resolve())

    if fmt == "png":
        if _detect_image_file(src_png) == "png":
            _atomic_copy_file(src_png, dest_p, 0o644)
        else:
            subprocess.run(["magick", safe_in, f"png:{dest_resolved}"], check=True, timeout=10)
    elif fmt == "jpg":
        subprocess.run(
            [
                "magick", safe_in,
                "-background", "#000000", "-alpha", "remove", "-alpha", "off",
                "-quality", str(q),
                f"jpeg:{dest_resolved}",
            ],
            check=True,
            timeout=10,
        )
    else:
        subprocess.run(
            [
                "magick", safe_in,
                "-quality", str(q),
                f"webp:{dest_resolved}",
            ],
            check=True,
            timeout=10,
        )
    return str(dest_p)


def run_export(spec_arg: str) -> None:
    try:
        if spec_arg.lstrip().startswith("{"):
            spec = json.loads(spec_arg)
        else:
            with open(spec_arg, "r", encoding="utf-8") as f:
                spec = json.load(f)
        if not isinstance(spec, dict):
            raise ValueError("export spec must be a json object")
    except Exception as exc:
        emit_kv({"ok": False, "error": str(exc)})
        return

    raw_path = str(spec.get("rawPath", ""))
    dest_path = str(spec.get("destPath", ""))
    action = str(spec.get("action", "both")).lower()
    fmt = str(spec.get("format", "png")).lower()
    raw_quality = spec.get("quality")
    quality = int(92 if raw_quality is None else raw_quality)
    notify_flag = bool(spec.get("notify", True))
    logical_w = float(spec.get("logicalWidth", 0) or 0)
    logical_h = float(spec.get("logicalHeight", 0) or 0)
    rects = spec.get("redactRects") or []
    prettify = spec.get("prettify") or {}
    remove_raw = bool(spec.get("removeRaw", True))

    if not raw_path or not os.path.exists(raw_path):
        emit_kv({"ok": False, "error": "missing raw capture file"})
        return

    if action == "pin":
        target_dir = ensure_pins_dir()
        fd, preview_png = tempfile.mkstemp(prefix="pin_", suffix=".png", dir=str(target_dir))
    else:
        target_dir = ensure_cache_dir()
        fd, preview_png = tempfile.mkstemp(prefix="shot_", suffix=".png", dir=str(target_dir))
    os.close(fd)

    try:
        with tempfile.TemporaryDirectory(prefix="qs_export_") as tmpdir:
            stage1 = os.path.join(tmpdir, "redacted.png")
            if not apply_redactions(raw_path, stage1, rects, logical_w, logical_h):
                try:
                    os.remove(preview_png)
                except OSError:
                    pass
                emit_kv({"ok": False, "error": "redaction failed (cannot verify imagemagick geometry)"})
                return

            stage2 = os.path.join(tmpdir, "final.png")
            prettified = False
            if isinstance(prettify, dict) and prettify.get("enabled"):
                prettified = apply_prettify(stage1, stage2, prettify)
                if not prettified:
                    try:
                        os.remove(preview_png)
                    except OSError:
                        pass
                    emit_kv({"ok": False, "error": "prettify failed (imagemagick error)"})
                    return
            else:
                _atomic_copy_file(stage1, stage2, 0o600)

            _atomic_copy_file(stage2, preview_png, 0o600)

            saved_path = ""
            saved = False
            if action in ("save", "both", "prettify") and dest_path:
                saved_path = encode_final(stage2, dest_path, fmt, quality)
                saved = os.path.exists(saved_path)

            copied = False
            if action in ("copy", "both", "pin", "prettify"):
                copied = copy_image_to_clipboard(preview_png)

            if remove_raw:
                try:
                    raw_res = Path(raw_path).resolve()
                    saved_res = Path(saved_path).resolve() if saved_path else None
                    prev_res = Path(preview_png).resolve()
                    allowed_rm_roots = (
                        CACHE_DIR.resolve(),
                        PINS_DIR.resolve(),
                        Path(tempfile.gettempdir()).resolve(),
                    )
                    in_allowed = any(raw_res.is_relative_to(root) for root in allowed_rm_roots)
                    if in_allowed and raw_res != prev_res and (saved_res is None or raw_res != saved_res):
                        os.remove(raw_res)
                except OSError:
                    pass
    except Exception as exc:
        try:
            os.remove(preview_png)
        except OSError:
            pass
        emit_kv({"ok": False, "error": str(exc)})
        return

    if not spec_arg.lstrip().startswith("{"):
        try:
            sp = Path(spec_arg)
            if sp.is_file() and "qs_spec_" in sp.name:
                allowed_parents = {CACHE_DIR.resolve(), Path(tempfile.gettempdir()).resolve()}
                if sp.resolve().parent in allowed_parents:
                    os.remove(sp)
        except OSError:
            pass

    ref_file = saved_path if saved else preview_png
    w, h = _identify_size(ref_file)
    size_bytes = os.path.getsize(ref_file) if os.path.exists(ref_file) else 0

    if notify_flag and action != "pin":
        notify_capture(preview_png, saved_path or preview_png, action)

    emit_kv({
        "ok": True,
        "dest": saved_path,
        "preview": preview_png,
        "width": w,
        "height": h,
        "bytes": size_bytes,
        "sizeText": _human_size(size_bytes),
        "format": fmt if saved else "png",
        "action": action,
        "copied": copied,
        "saved": saved,
        "prettified": prettified,
    })


def handle_post_legacy(action: str, file_path: str, send_notification: bool) -> None:
    if not file_path or not _detect_image_file(file_path):
        emit_kv({"ok": False, "error": "missing or invalid image file"})
        return

    ensure_cache_dir()
    fd, preview_png = tempfile.mkstemp(prefix="shot_", suffix=".png", dir=str(CACHE_DIR))
    os.close(fd)
    try:
        if _detect_image_file(file_path) == "png":
            _atomic_copy_file(file_path, preview_png, 0o600)
        else:
            safe_in = _safe_magick_input(file_path, "[0]")
            if not safe_in:
                os.remove(preview_png)
                emit_kv({"ok": False, "error": "invalid image file"})
                return
            subprocess.run(["magick", safe_in, f"png:{preview_png}"], check=True, timeout=8)
    except Exception as exc:
        try:
            os.remove(preview_png)
        except OSError:
            pass
        emit_kv({"ok": False, "error": str(exc)})
        return

    copied = False
    if action in ("copy", "both"):
        copied = copy_image_to_clipboard(file_path)

    if action == "edit":
        open_editor(file_path)

    if send_notification:
        notify_capture(preview_png, file_path, action)

    if action == "copy":
        try:
            if Path(file_path).resolve() != Path(preview_png).resolve():
                os.remove(file_path)
        except OSError:
            pass

    w, h = _identify_size(preview_png)
    emit_kv({
        "ok": True,
        "dest": file_path if action != "copy" else "",
        "preview": preview_png,
        "width": w,
        "height": h,
        "copied": copied,
        "saved": action != "copy",
    })


def clipboard_load() -> None:
    ensure_cache_dir()
    fd, out_png = tempfile.mkstemp(prefix="clip_", suffix=".png", dir=str(CACHE_DIR))
    os.close(fd)
    try:
        types = subprocess.check_output(["wl-paste", "--list-types"], text=True, timeout=3).splitlines()
    except Exception:
        try:
            os.remove(out_png)
        except OSError:
            pass
        emit_kv({"ok": False, "error": "nothing in clipboard"})
        return

    mime = next((t for t in types if t.strip() in ("image/png", "image/jpeg", "image/webp", "image/bmp")), None)
    if not mime:
        try:
            os.remove(out_png)
        except OSError:
            pass
        emit_kv({"ok": False, "error": "clipboard does not contain an image"})
        return

    proc = None
    try:
        proc = subprocess.Popen(
            ["wl-paste", "--type", mime.strip()],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        )
        assert proc.stdout is not None
        fd_p = proc.stdout.fileno()
        os.set_blocking(fd_p, False)
        deadline = time.monotonic() + 5.0
        buf = bytearray()
        while True:
            rem = deadline - time.monotonic()
            if rem <= 0:
                proc.kill()
                proc.wait(timeout=1)
                raise TimeoutError("wl-paste timed out")
            ready, _, _ = select.select([fd_p], [], [], rem)
            if not ready:
                proc.kill()
                proc.wait(timeout=1)
                raise TimeoutError("wl-paste timed out")
            chunk = os.read(fd_p, 65536)
            if not chunk:
                break
            buf.extend(chunk)
            if len(buf) > MAX_CLIPBOARD_BYTES:
                proc.kill()
                proc.wait(timeout=1)
                raise ValueError(f"clipboard image exceeds {MAX_CLIPBOARD_BYTES // (1024 * 1024)} MiB limit")
        if proc.wait(timeout=max(0.1, deadline - time.monotonic())) != 0:
            raise RuntimeError("wl-paste failed")
        raw = bytes(buf)
        detected = _detect_image_magic_bytes(raw, len(raw))
        if not detected:
            raise ValueError("clipboard payload failed image magic check")
        if detected == "png":
            with open(out_png, "wb") as f:
                f.write(raw)
        else:
            subprocess.run(["magick", f"{detected}:-", f"png:{out_png}"], input=raw, check=True, timeout=8)
        w, h = _identify_size(out_png)
        if w <= 0 or h <= 0:
            raise ValueError("loaded clipboard image is unreadable")
        emit_kv({"ok": True, "path": out_png, "width": w, "height": h})
    except Exception as exc:
        if proc is not None and proc.poll() is None:
            proc.kill()
            try:
                proc.wait(timeout=1)
            except Exception:
                pass
        try:
            os.remove(out_png)
        except OSError:
            pass
        emit_kv({"ok": False, "error": str(exc)})


def open_editor(file_path: str) -> bool:
    if not file_path or not os.path.exists(file_path):
        return False
    # Try quickshell built-in studio first
    try:
        res = subprocess.run(
            ["qs", "ipc", "call", "screenshot", "editFile", file_path],
            capture_output=True,
            timeout=3,
        )
        if res.returncode == 0:
            return True
    except Exception:
        pass
    for app in ["swappy", "satty"]:
        if shutil.which(app):
            try:
                subprocess.Popen([app, "-f", file_path])
                return True
            except Exception:
                pass
    try:
        subprocess.Popen(["xdg-open", "--", str(Path(file_path).resolve())])
        return True
    except Exception:
        pass
    return False


def _parse_ppm_pixel(raw: bytes) -> tuple[int, int, int] | None:
    n = len(raw)
    pos = 0
    tokens: list[bytes] = []
    while len(tokens) < 4 and pos < n:
        while pos < n:
            b = raw[pos]
            if b in b" \t\r\n":
                pos += 1
            elif b == ord("#"):
                nl = raw.find(b"\n", pos)
                pos = n if nl == -1 else nl + 1
            else:
                break
        start = pos
        while pos < n and raw[pos] not in b" \t\r\n#":
            pos += 1
        if pos > start:
            tokens.append(raw[start:pos])

    if len(tokens) < 4 or tokens[0] != b"P6":
        return None
    try:
        w = int(tokens[1])
        h = int(tokens[2])
        maxval = int(tokens[3])
    except ValueError:
        return None
    if w <= 0 or h <= 0 or not (1 <= maxval <= 65535):
        return None
    if pos >= n or raw[pos] not in b" \t\r\n":
        return None
    pos += 1

    bpp = 1 if maxval < 256 else 2
    if n < pos + w * h * 3 * bpp:
        return None

    if bpp == 1:
        vals = (raw[pos], raw[pos + 1], raw[pos + 2])
    else:
        vals = struct.unpack_from(">HHH", raw, pos)
    if maxval == 255:
        return int(vals[0]), int(vals[1]), int(vals[2])
    return tuple(max(0, min(255, round(v * 255 / maxval))) for v in vals)


def pick_color_fallback() -> None:
    try:
        if "gnome" in os.environ.get("XDG_CURRENT_DESKTOP", "").lower():
            res = subprocess.run(
                [
                    "gdbus", "call", "--session",
                    "--dest", "org.gnome.Shell.Screenshot",
                    "--object-path", "/org/gnome/Shell/Screenshot",
                    "--method", "org.gnome.Shell.Screenshot.PickColor",
                ],
                capture_output=True,
                text=True,
                check=False,
                timeout=15,
            )
            m = re.search(r"\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)\s*\)", res.stdout) if res.returncode == 0 else None
            if m:
                r, g, b = (max(0, min(255, round(float(x) * 255))) for x in m.groups())
                hex_col = f"#{r:02x}{g:02x}{b:02x}"
                copy_text_to_clipboard(hex_col)
                emit_kv({"ok": True, "hex": hex_col})
            else:
                emit_kv({"ok": False, "error": "color pick cancelled or failed"})
            return

        slurp = subprocess.run(
            ["slurp", "-p", "-b", "00000000", "-c", "00000000"],
            capture_output=True,
            text=True,
            check=False,
            timeout=15,
        )
        geom = slurp.stdout.strip()
        if slurp.returncode != 0 or not geom:
            emit_kv({"ok": False, "error": "color pick cancelled"})
            return
        grim = subprocess.run(["grim", "-g", geom, "-t", "ppm", "-"], capture_output=True, check=False, timeout=5)
        if grim.returncode != 0:
            emit_kv({"ok": False, "error": "grim failed to capture pixel"})
            return
        rgb = _parse_ppm_pixel(grim.stdout)
        if rgb is None:
            emit_kv({"ok": False, "error": "invalid ppm output from grim"})
            return
        r, g, b = rgb
        hex_col = f"#{r:02x}{g:02x}{b:02x}"
        copy_text_to_clipboard(hex_col)
        emit_kv({"ok": True, "hex": hex_col})
    except subprocess.TimeoutExpired:
        emit_kv({"ok": False, "error": "color picker timed out"})
    except Exception as exc:
        emit_kv({"ok": False, "error": str(exc)})


def trigger_native_capture(mode: str = "region") -> None:
    if "gnome" in os.environ.get("XDG_CURRENT_DESKTOP", "").lower():
        if mode == "eyedropper":
            pick_color_fallback()
            return
        if mode in ("fullscreen", "full"):
            shot_dir = Path.home() / "Pictures" / "Screenshots"
            shot_dir.mkdir(parents=True, exist_ok=True)
            out_path = str(shot_dir / f"Screenshot_{time.strftime('%Y%m%d_%H%M%S')}.png")
            subprocess.run(
                [
                    "gdbus", "call", "--session",
                    "--dest", "org.gnome.Shell.Screenshot",
                    "--object-path", "/org/gnome/Shell/Screenshot",
                    "--method", "org.gnome.Shell.Screenshot.Screenshot",
                    "true", "true", out_path,
                ],
                check=False,
                timeout=15,
            )
            return
        subprocess.run(
            [
                "gdbus", "call", "--session",
                "--dest", "org.gnome.Shell.Screenshot",
                "--object-path", "/org/gnome/Shell/Screenshot",
                "--method", "org.gnome.Shell.Screenshot.InteractiveScreenshot",
            ],
            check=False,
            timeout=15,
        )
        return

    cmd = ["qs", "ipc", "call", "screenshot"]
    if mode in ("fullscreen", "full"):
        cmd.append("full")
    elif mode in ("window", "annotate", "eyedropper"):
        cmd.append(mode if mode != "eyedropper" else "picker")
    else:
        cmd.append("open")
    try:
        subprocess.run(cmd, check=False, timeout=5)
    except Exception:
        pass


def _notify_text(title: str, body: str) -> None:
    try:
        subprocess.run(["notify-send", "-a", "quickshell", "--", title, body], check=False, timeout=3)
    except Exception:
        pass


def _emit_scan_err(kind: str, err: str, as_json: bool, send_notify: bool = False, title: str = "") -> None:
    if send_notify and title:
        _notify_text(title, err)
    if as_json:
        print(json.dumps({"ok": False, "kind": kind, "error": err}))
    else:
        emit_kv({"ok": False, "kind": kind, "error": err})


def run_ocr(file_path: str, lang: str = "eng", send_notify: bool = False, as_json: bool = False) -> bool:
    if not file_path or not os.path.exists(file_path):
        _emit_scan_err("ocr", f"file not found: {file_path}", as_json)
        return False

    if not shutil.which("tesseract"):
        _emit_scan_err("ocr", "tesseract not installed (run sudo nixos-rebuild switch)", as_json, send_notify, "ocr unavailable")
        return False

    prep_path = file_path
    with tempfile.TemporaryDirectory(prefix="qs_ocr_") as tmpdir:
        safe_in = _safe_magick_input(file_path, "[0]")
        if shutil.which("magick") and safe_in:
            scaled = os.path.join(tmpdir, "ocr_prep.png")
            try:
                res_prep = subprocess.run(
                    ["magick", safe_in, "-colorspace", "Gray", "-resize", "200%", "-sharpen", "0x1.0", f"png:{scaled}"],
                    capture_output=True,
                    check=False,
                    timeout=8,
                )
                if res_prep.returncode == 0 and os.path.exists(scaled):
                    prep_path = scaled
            except (subprocess.TimeoutExpired, OSError):
                pass

        prep_abs = str(Path(prep_path).resolve())
        if prep_abs.startswith("-"):
            _emit_scan_err("ocr", "refusing unsafe image path", as_json)
            return False
        try:
            # tesseract does not support '--'; prep_abs is resolved to an absolute path
            proc = subprocess.run(
                ["tesseract", prep_abs, "stdout", "-l", lang, "--psm", "6"],
                capture_output=True,
                text=True,
                check=False,
                timeout=15,
            )
            text = (proc.stdout or "").strip()
        except subprocess.TimeoutExpired:
            _emit_scan_err("ocr", "tesseract timed out", as_json, send_notify, "ocr timeout")
            return False
        except OSError as exc:
            _emit_scan_err("ocr", f"tesseract failed: {exc}", as_json)
            return False

    if not text:
        _emit_scan_err("ocr", "no text recognized", as_json, send_notify, "ocr")
        return False

    copied = copy_text_to_clipboard(text)
    one_line = " ".join(text.splitlines()).strip()
    preview = (one_line[:137] + "...") if len(one_line) > 140 else one_line
    lines = len(text.splitlines())
    if send_notify:
        _notify_text("ocr copied to clipboard", preview)
    if as_json:
        print(json.dumps({"ok": True, "kind": "ocr", "text": text, "preview": preview, "lines": lines, "chars": len(text), "copied": copied}, indent=2))
    else:
        emit_kv({"ok": True, "kind": "ocr", "text": text, "preview": preview, "lines": lines, "chars": len(text), "copied": copied})
    return True


def run_qr(file_path: str, send_notify: bool = False, as_json: bool = False) -> bool:
    if not file_path or not os.path.exists(file_path):
        _emit_scan_err("qr", f"file not found: {file_path}", as_json)
        return False

    if not shutil.which("zbarimg"):
        _emit_scan_err("qr", "zbarimg not installed (run sudo nixos-rebuild switch)", as_json, send_notify, "qr scanner unavailable")
        return False

    target_abs = str(Path(file_path).resolve())
    try:
        proc = subprocess.run(
            ["zbarimg", "--raw", "--quiet", "--", target_abs],
            capture_output=True,
            text=True,
            check=False,
            timeout=8,
        )
    except subprocess.TimeoutExpired:
        _emit_scan_err("qr", "zbarimg timed out", as_json, send_notify, "qr timeout")
        return False
    except OSError as exc:
        _emit_scan_err("qr", f"zbarimg failed: {exc}", as_json)
        return False

    payload = (proc.stdout or "").strip()
    if proc.returncode != 0 or not payload:
        _emit_scan_err("qr", "no qr code or barcode found", as_json, send_notify, "qr scan")
        return False

    copied = copy_text_to_clipboard(payload)
    first_line = payload.splitlines()[0].strip()
    is_url = bool(re.match(r"^https?://\S+$", first_line, re.IGNORECASE))
    url = first_line if is_url else ""
    if send_notify:
        _notify_text("qr decoded & copied", first_line[:120])
    if as_json:
        print(json.dumps({"ok": True, "kind": "qr", "text": payload, "is_url": is_url, "url": url, "copied": copied}, indent=2))
    else:
        emit_kv({"ok": True, "kind": "qr", "text": payload, "is_url": is_url, "url": url, "copied": copied})
    return True


def cli_scan_interactive(kind: str, target: str = "", send_notify: bool = True, as_json: bool = False) -> int:
    if target and os.path.exists(target):
        ok = run_ocr(target, send_notify=send_notify, as_json=as_json) if kind == "ocr" else run_qr(target, send_notify=send_notify, as_json=as_json)
        return 0 if ok else 1

    # Interactive fallback: overlay if full/none specified cleanly, or slurp + grim directly
    mode = (target or "region").lower()
    if not shutil.which("grim"):
        print("grim not found on path", file=sys.stderr)
        return 1

    with tempfile.TemporaryDirectory(prefix="qs_scan_") as tmpdir:
        cap_png = os.path.join(tmpdir, "scan.png")
        try:
            if mode in ("full", "fullscreen"):
                subprocess.run(["grim", cap_png], check=False, timeout=5)
            else:
                if not shutil.which("slurp"):
                    print("slurp required for region scan", file=sys.stderr)
                    return 1
                sl = subprocess.run(["slurp"], capture_output=True, text=True, check=False, timeout=15)
                geom = sl.stdout.strip()
                if sl.returncode != 0 or not geom:
                    return 1
                subprocess.run(["grim", "-g", geom, cap_png], check=False, timeout=5)
        except (subprocess.TimeoutExpired, OSError):
            return 1

        if not os.path.exists(cap_png):
            return 1
        ok = run_ocr(cap_png, send_notify=send_notify, as_json=as_json) if kind == "ocr" else run_qr(cap_png, send_notify=send_notify, as_json=as_json)
        return 0 if ok else 1


def _print_help() -> None:
    sections = [
        ("usage", [
            ("shot [region|window|full|annotate|ocr|qr]", "capture screen or launch studio workflow"),
            ("shot ocr [file|region|full] [--json|--kv]", "extract text via tesseract -> clipboard"),
            ("shot qr [file|region|full] [--json|--kv]", "decode qr / barcode via zbarimg"),
            ("shot pick-color", "sample pixel hex and copy"),
            ("shot export <file> | edit <file>", "composite or open in image editor"),
        ]),
    ]
    try:
        from _cli_ui import get_style, render_help_box
        st = get_style()
        print("\n".join(render_help_box("shot", "screenshot, ocr & qr studio cli (hyprland + gnome)", sections, icon="󰄀", max_width=86, border_color=st.cyan, style=st)))
    except ImportError:
        print("shot - screenshot, ocr & qr studio cli (hyprland + gnome)")
        for _title, rows in sections:
            for cmd, desc in rows:
                print(f"  {cmd:<44} {desc}")


def main():
    args = sys.argv[1:]
    if "--" in args:
        dash_idx = args.index("--")
        flag_args, tail_args = args[:dash_idx], args[dash_idx + 1:]
    else:
        flag_args, tail_args = args, []

    if any(a in ("-h", "--help") for a in flag_args) or (flag_args and flag_args[0] == "help"):
        _print_help()
        return

    as_json = "--json" in flag_args
    as_kv = "--kv" in flag_args
    clean = [a for a in flag_args if a not in ("--json", "--kv", "--pretty", "--no-color")] + tail_args

    if not clean:
        trigger_native_capture("region")
        return

    cmd = clean[0].lower()
    if cmd in ("region", "window", "full", "fullscreen", "annotate", "eyedropper"):
        trigger_native_capture(cmd)
    elif cmd in ("ocr", "qr"):
        target = clean[1] if len(clean) > 1 else ""
        if target and target not in ("region", "full", "fullscreen", "overlay") and not os.path.exists(target):
            err = f"file not found: {target}"
            if as_json:
                print(json.dumps({"ok": False, "kind": cmd, "error": err}))
            elif as_kv:
                emit_kv({"ok": False, "kind": cmd, "error": err})
            else:
                print(f"error: {err}", file=sys.stderr)
            sys.exit(1)
        if target and os.path.exists(target):
            rc = cli_scan_interactive(cmd, target, send_notify=(not as_kv and not as_json), as_json=as_json)
            if rc != 0:
                sys.exit(rc)
        elif not as_kv and not as_json and shutil.which("qs") and "hyprland" in os.environ.get("XDG_CURRENT_DESKTOP", "").lower() and target in ("", "overlay"):
            try:
                res = subprocess.run(["qs", "ipc", "call", "screenshot", cmd], capture_output=True, check=False, timeout=5)
            except (subprocess.TimeoutExpired, OSError):
                res = None
            if res is None or res.returncode != 0:
                rc = cli_scan_interactive(cmd, target, send_notify=True, as_json=as_json)
                if rc != 0:
                    sys.exit(rc)
        else:
            rc = cli_scan_interactive(cmd, target or "region", send_notify=(not as_kv and not as_json), as_json=as_json)
            if rc != 0:
                sys.exit(rc)
    elif cmd == "export" and len(clean) >= 2:
        run_export(clean[1])
    elif cmd == "capture":
        mode = clean[1].lower() if len(clean) > 1 else "region"
        trigger_native_capture(mode)
    elif cmd == "post":
        action = clean[1].lower() if len(clean) > 1 else "both"
        file_path = clean[2] if len(clean) > 2 else ""
        send_note = clean[3] == "1" if len(clean) > 3 else True
        handle_post_legacy(action, file_path, send_note)
    elif cmd == "copy":
        file_path = clean[1] if len(clean) > 1 else ""
        ok = copy_image_to_clipboard(file_path)
        emit_kv({"ok": ok})
        if not ok:
            sys.exit(1)
    elif cmd == "copy-color" and len(clean) >= 2:
        hex_col = clean[1].strip()
        if not HEX_COLOR_RE.fullmatch(hex_col):
            emit_kv({"ok": False, "error": "invalid hex color"})
            sys.exit(1)
        ok = copy_text_to_clipboard(hex_col)
        if ok:
            _notify_text("color copied", f"{hex_col} copied to clipboard")
        emit_kv({"ok": ok, "hex": hex_col})
        if not ok:
            sys.exit(1)
    elif cmd == "clipboard-load":
        clipboard_load()
    elif cmd == "pick-color":
        pick_color_fallback()
    elif cmd == "edit":
        file_path = clean[1] if len(clean) > 1 else ""
        if not open_editor(file_path):
            sys.exit(1)
    elif cmd == "notify":
        file_path = clean[1] if len(clean) > 1 else ""
        action = clean[2].lower() if len(clean) > 2 else "save"
        notify_capture(file_path, file_path, action)
    else:
        print(f"error: unknown shot command '{' '.join(clean)}'. run 'shot --help'", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
