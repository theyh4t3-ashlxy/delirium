#!/usr/bin/env python3
"""
sddm_sync.py — Sync non-secret Quickshell appearance, Matugen palette,
LockScreen text preferences, custom fonts, and static wallpaper to a
world-readable directory (/var/lib/delirium-sddm) for SDDM without exposing
private files inside $HOME.
"""

from __future__ import annotations

import json
import os
import re
import struct
import sys
import tempfile
from pathlib import Path
from typing import Any, Optional

DEFAULT_SDDM_DIR = Path(os.environ.get("DELIRIUM_SDDM_DIR", "/var/lib/delirium-sddm"))
MAX_WALLPAPER_BYTES = 25 * 1024 * 1024
IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".bmp", ".gif"}


def _xdg(env_key: str, default: Path) -> Path:
    raw = os.environ.get(env_key, "").strip()
    return Path(raw).expanduser() if raw else default


def _parse_kv_file(path: Path) -> dict[str, str]:
    out: dict[str, str] = {}
    try:
        raw = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return out
    for line in raw.splitlines():
        s = line.strip()
        if not s or s.startswith("#") or "=" not in s:
            continue
        k, v = s.split("=", 1)
        k = k.strip()
        v = v.strip()
        if len(v) >= 2 and v[0] == v[-1] and v[0] in ('"', "'"):
            v = v[1:-1]
        v = (
            v.replace("\\c", ",")
            .replace("\\s", ";")
            .replace("\\p", "|")
            .replace("\\e", "=")
            .replace("\\n", "\n")
            .replace("\\\\", "\\")
        )
        out[k] = v
    return out


def _parse_palette_css(path: Path) -> dict[str, str]:
    out: dict[str, str] = {}
    try:
        raw = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return out
    for m in re.finditer(r"--([a-zA-Z0-9_-]+)\s*:\s*(#[0-9a-fA-F]{3,8})\b", raw):
        out[m.group(1)] = m.group(2).lower()
    return out


def _detect_image_magic(path: Path) -> Optional[str]:
    try:
        st = path.stat()
        if not path.is_file() or st.st_size <= 0 or st.st_size > MAX_WALLPAPER_BYTES:
            return None
        with open(path, "rb") as f:
            head = f.read(64)
    except OSError:
        return None
    if head.startswith(b"\x89PNG\r\n\x1a\n"):
        return ".png"
    if head.startswith(b"\xff\xd8\xff"):
        return ".jpg"
    if head.startswith((b"GIF87a", b"GIF89a")):
        return ".gif"
    if len(head) >= 12 and head[:4] == b"RIFF" and head[8:12] == b"WEBP":
        return ".webp"
    if len(head) >= 26 and head.startswith(b"BM") and head[6:10] == b"\x00\x00\x00\x00":
        dib_size, = struct.unpack_from("<I", head, 14)
        if dib_size in (12, 40, 52, 56, 64, 108, 124):
            return ".bmp"
    return None


def _atomic_copy_if_changed(src: Path, dest: Path, mode: int = 0o644) -> bool:
    try:
        st = src.stat()
    except OSError:
        return False
    if dest.exists():
        try:
            dst_st = dest.stat()
            if dst_st.st_size == st.st_size and int(dst_st.st_mtime_ns) == int(st.st_mtime_ns):
                try:
                    os.chmod(dest, mode)
                except OSError:
                    pass
                return True
        except OSError:
            pass
    dest.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{dest.name}.", dir=str(dest.parent))
    try:
        with open(src, "rb") as rf, os.fdopen(fd, "wb") as wf:
            while True:
                chunk = rf.read(262144)
                if not chunk:
                    break
                wf.write(chunk)
        os.chmod(tmp_name, mode)
        os.utime(tmp_name, ns=(st.st_atime_ns, st.st_mtime_ns))
        os.replace(tmp_name, dest)
        return True
    except OSError:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        return False


def _atomic_write_text(dest: Path, text: str, mode: int = 0o644) -> None:
    fd, tmp_name = tempfile.mkstemp(prefix=f".{dest.name}.", dir=str(dest.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as wf:
            wf.write(text)
        os.chmod(tmp_name, mode)
        os.replace(tmp_name, dest)
    except OSError:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def _atomic_write_json(dest: Path, payload: dict[str, Any], mode: int = 0o644) -> None:
    _atomic_write_text(dest, json.dumps(payload, indent=2, sort_keys=True) + "\n", mode=mode)


def _render_theme_override_qml(payload: dict[str, Any]) -> str:
    pal = payload["palette"]
    clk = payload["clock"]
    ui = payload["ui"]
    fonts = payload["fonts"]

    def _qstr(v: Any) -> str:
        return json.dumps(str(v if v is not None else ""))

    def _qbool(v: Any) -> str:
        return "true" if bool(v) else "false"

    def _qnum(v: Any) -> str:
        return str(float(v))

    lines = [
        "import QtQuick",
        "",
        "QtObject {",
        f"    readonly property string wallpaperPath: {_qstr(payload.get('wallpaper', ''))}",
        f"    readonly property string uiFontPath: {_qstr(fonts.get('ui', ''))}",
        f"    readonly property string monoFontPath: {_qstr(fonts.get('mono', ''))}",
        f"    readonly property string iconFontPath: {_qstr(fonts.get('icons', ''))}",
        f"    readonly property string fontFamily: {_qstr(payload.get('fontFamily', 'Noto Sans'))}",
        f"    readonly property string monoFamily: {_qstr(payload.get('monoFamily', 'JetBrainsMono Nerd Font'))}",
        f"    readonly property string primary: {_qstr(pal['primary'])}",
        f"    readonly property string fgPrimary: {_qstr(pal['onPrimary'])}",
        f"    readonly property string surface: {_qstr(pal['surface'])}",
        f"    readonly property string surfaceContainer: {_qstr(pal['surfaceContainer'])}",
        f"    readonly property string surfaceContainerHigh: {_qstr(pal['surfaceContainerHigh'])}",
        f"    readonly property string fgSurface: {_qstr(pal['onSurface'])}",
        f"    readonly property string fgSurfaceVariant: {_qstr(pal['onSurfaceVariant'])}",
        f"    readonly property string outlineVariant: {_qstr(pal['outlineVariant'])}",
        f"    readonly property string errorColor: {_qstr(pal['error'])}",
        f"    readonly property string fgError: {_qstr(pal['onError'])}",
        f"    readonly property string scrimColor: {_qstr(pal['scrim'])}",
        f"    readonly property string warnColor: {_qstr(pal['warn'])}",
        f"    readonly property bool isLight: {_qbool(pal['isLight'])}",
        f"    readonly property bool clock24h: {_qbool(clk['clock24h'])}",
        f"    readonly property bool showSeconds: {_qbool(clk['showSeconds'])}",
        f"    readonly property string dateFormat: {_qstr(clk['dateFormat'])}",
        f"    readonly property bool dateAboveClock: {_qbool(clk['dateAboveClock'])}",
        f"    readonly property string clockStyle: {_qstr(clk['clockStyle'])}",
        f"    readonly property string clockWeight: {_qstr(clk['clockWeight'])}",
        f"    readonly property real clockScale: {_qnum(clk['clockScale'])}",
        f"    readonly property string textCase: {_qstr(ui['textCase'])}",
        f"    readonly property string backdropTexture: {_qstr(ui['backdropTexture'])}",
        f"    readonly property real scrimDim: {_qnum(ui['scrimDim'])}",
        f"    readonly property real cardOpacity: {_qnum(ui['cardOpacity'])}",
        f"    readonly property int popupRadius: {int(ui['popupRadius'])}",
        f"    readonly property bool showUser: {_qbool(ui['showUser'])}",
        f"    readonly property bool showStatusBar: {_qbool(ui['showStatusBar'])}",
        f"    readonly property bool showPowerDock: {_qbool(ui['showPowerDock'])}",
        f"    readonly property bool confirmPowerActions: {_qbool(ui['confirmPowerActions'])}",
        f"    readonly property string greeting: {_qstr(ui['greeting'])}",
        f"    readonly property string passwordPlaceholder: {_qstr(ui['passwordPlaceholder'])}",
        f"    readonly property string wrongPasswordText: {_qstr(ui['wrongPasswordText'])}",
        f"    readonly property string checkingText: {_qstr(ui['checkingText'])}",
        f"    readonly property string unlockedText: {_qstr(ui['unlockedText'])}",
        f"    readonly property string pwMaskChar: {_qstr(ui['pwMaskChar'])}",
        "}",
    ]
    return "\n".join(lines) + "\n"


def _as_bool(raw: Optional[str], default: bool) -> bool:
    if raw is None or raw == "":
        return default
    return raw.strip().lower() in ("1", "true", "yes", "on")


def _as_float(raw: Optional[str], default: float, lo: float, hi: float) -> float:
    if raw is None or raw == "":
        return default
    try:
        return max(lo, min(hi, float(raw)))
    except ValueError:
        return default


def _hex_is_light(hex_color: str) -> bool:
    c = hex_color.strip().lstrip("#")
    if len(c) != 6:
        return False
    try:
        r, g, b = int(c[0:2], 16) / 255.0, int(c[2:4], 16) / 255.0, int(c[4:6], 16) / 255.0
        return (0.2126 * r + 0.7152 * g + 0.0722 * b) > 0.5
    except ValueError:
        return False


def _resolve_static_wallpaper(home: Path, settings: dict[str, str], lock_state: dict[str, str]) -> Optional[Path]:
    cands: list[str] = []
    if lock_state.get("wallpaperSync", "1") == "0" and lock_state.get("customWallpaper"):
        cands.append(lock_state["customWallpaper"])
    if settings.get("currentWallpaper"):
        cands.append(settings["currentWallpaper"])
    cands.append(str(home / ".curr_wall_static.jpg"))
    cands.append(str(home / ".curr_wall"))

    for raw in cands:
        p = Path(raw).expanduser()
        try:
            rp = p.resolve()
        except OSError:
            continue
        if rp.suffix.lower() in IMAGE_EXTS and _detect_image_magic(rp):
            return rp
    static_fb = home / ".curr_wall_static.jpg"
    try:
        rp = static_fb.resolve()
        if _detect_image_magic(rp):
            return rp
    except OSError:
        pass
    return None


def sync_sddm(target_dir: Optional[Path] = None, create_dir: bool = False) -> dict[str, Any]:
    out_dir = target_dir or DEFAULT_SDDM_DIR
    if not out_dir.exists():
        if create_dir:
            try:
                out_dir.mkdir(parents=True, exist_ok=True, mode=0o755)
            except OSError as exc:
                return {"ok": True, "synced": False, "reason": f"cannot create {out_dir}: {exc}"}
        else:
            return {"ok": True, "synced": False, "reason": f"{out_dir} does not exist yet"}
    if not os.access(out_dir, os.W_OK):
        return {"ok": True, "synced": False, "reason": f"{out_dir} not writable"}

    home = Path.home()
    config_home = _xdg("XDG_CONFIG_HOME", home / ".config")
    state_home = _xdg("XDG_STATE_HOME", home / ".local/state")

    settings_path = state_home / "quickshell" / "settings.conf"
    if not settings_path.is_file():
        settings_path = config_home / "quickshell" / "settings.conf"
    settings = _parse_kv_file(settings_path)

    lock_path = config_home / "quickshell" / "lockscreen" / "state"
    if not lock_path.is_file():
        lock_path = Path(__file__).resolve().parent.parent / "lockscreen" / "state"
    lock_state = _parse_kv_file(lock_path)

    palette = _parse_palette_css(config_home / "quickshell" / "palette.css")

    use_custom_lock_pal = lock_state.get("syncPaletteWithDesktop", "1") == "0"
    primary = (lock_state.get("lockPalPrimary") if use_custom_lock_pal else "") or palette.get("primary") or "#e5c0c8"
    on_primary = (lock_state.get("lockPalOnPrimary") if use_custom_lock_pal else "") or palette.get("on-primary") or "#131317"
    surface = (lock_state.get("lockPalSurface") if use_custom_lock_pal else "") or palette.get("surface") or "#111216"
    surface_container = (lock_state.get("lockPalContainer") if use_custom_lock_pal else "") or palette.get("surface-container") or "#191a20"
    surface_high = palette.get("surface-container-high") or "#24252d"
    on_surface = (lock_state.get("lockPalText") if use_custom_lock_pal else "") or palette.get("on-surface") or "#eeedf2"
    on_surface_variant = (lock_state.get("lockPalSubtext") if use_custom_lock_pal else "") or palette.get("on-surface-variant") or "#a9a7b2"
    error_col = palette.get("error") or "#ffb4ab"
    on_error = palette.get("on-error") or "#690005"
    outline_variant = palette.get("outline-variant") or "#383942"
    scrim_col = palette.get("scrim") or "#000000"
    is_light = settings.get("matugenMode", "dark").lower() == "light" or _hex_is_light(surface)

    wp_file = ""
    wp_src = _resolve_static_wallpaper(home, settings, lock_state)
    if wp_src is not None:
        ext = _detect_image_magic(wp_src) or wp_src.suffix.lower() or ".jpg"
        wp_dest = out_dir / f"wallpaper{ext}"
        for old in out_dir.glob("wallpaper.*"):
            if old != wp_dest:
                try:
                    old.unlink()
                except OSError:
                    pass
        if _atomic_copy_if_changed(wp_src, wp_dest):
            wp_file = str(wp_dest)

    fonts_dir = out_dir / "fonts"
    font_files: dict[str, str] = {}
    font_candidates = {
        "ui": home / ".local/share/fonts/windows/SegUIVar.ttf",
        "mono": home / ".local/share/fonts/windows/CascadiaMono-VariableFont_wght.ttf",
        "icons": home / ".local/share/fonts/MaterialSymbolsRounded.ttf",
    }
    for key, fsrc in font_candidates.items():
        if fsrc.is_file():
            fdest = fonts_dir / fsrc.name
            if _atomic_copy_if_changed(fsrc, fdest):
                font_files[key] = str(fdest)

    sync_global_clock = _as_bool(lock_state.get("syncClockGlobal"), True)
    clock_24h = _as_bool(settings.get("clockMilitary") if sync_global_clock else lock_state.get("clock24h"), True)
    show_seconds = _as_bool(settings.get("clockShowSeconds") if sync_global_clock else lock_state.get("showSeconds"), True)
    date_format = (settings.get("dateFormat") if sync_global_clock else lock_state.get("dateFormat")) or lock_state.get("dateFormat") or "dddd, MMMM d"

    quote_mode = lock_state.get("quoteMode", "delirium")
    custom_quote = lock_state.get("customQuoteText", "").strip()
    greeting = custom_quote if custom_quote else ("welcome back" if quote_mode != "off" else "")

    payload: dict[str, Any] = {
        "version": 1,
        "wallpaper": wp_file,
        "fonts": font_files,
        "fontFamily": settings.get("fontDisplay") or settings.get("fontFamily") or "Noto Sans",
        "monoFamily": settings.get("fontMono") or "JetBrainsMono Nerd Font",
        "iconSet": settings.get("iconSet") or "material",
        "palette": {
            "primary": primary,
            "onPrimary": on_primary,
            "surface": surface,
            "surfaceContainer": surface_container,
            "surfaceContainerHigh": surface_high,
            "onSurface": on_surface,
            "onSurfaceVariant": on_surface_variant,
            "outlineVariant": outline_variant,
            "error": error_col,
            "onError": on_error,
            "scrim": scrim_col,
            "warn": "#f9e2af" if not is_light else "#a66400",
            "isLight": is_light,
        },
        "clock": {
            "clock24h": clock_24h,
            "showSeconds": show_seconds,
            "dateFormat": date_format,
            "dateAboveClock": _as_bool(lock_state.get("dateAboveClock"), True),
            "clockStyle": lock_state.get("clockStyle", "inline"),
            "clockWeight": lock_state.get("clockWeight", "bold"),
            "clockScale": _as_float(lock_state.get("clockScale"), 1.05, 0.75, 1.35),
        },
        "ui": {
            "textCase": lock_state.get("textCase", "lower"),
            "backdropTexture": lock_state.get("backdropTexture", "dots"),
            "scrimDim": _as_float(lock_state.get("scrimDim"), 0.58, 0.15, 0.92),
            "cardOpacity": _as_float(settings.get("cardOpacity"), 0.92, 0.35, 1.0),
            "popupRadius": int(_as_float(settings.get("popupRadius"), 16, 6, 32)),
            "showUser": _as_bool(lock_state.get("showUser"), True),
            "showStatusBar": _as_bool(lock_state.get("showStatusBar"), True),
            "showPowerDock": _as_bool(lock_state.get("showPowerDock"), True),
            "confirmPowerActions": _as_bool(lock_state.get("confirmPowerActions"), True),
            "greeting": greeting,
            "passwordPlaceholder": lock_state.get("passwordPlaceholder") or settings.get("polkitPromptPlaceholder") or "password...",
            "wrongPasswordText": lock_state.get("wrongPasswordText") or settings.get("polkitWrongPasswordText") or "incorrect password",
            "checkingText": lock_state.get("checkingText") or "authenticating...",
            "unlockedText": lock_state.get("unlockedText") or "unlocked",
            "pwMaskChar": lock_state.get("pwMaskChar") or "•",
        },
    }

    _atomic_write_json(out_dir / "theme.json", payload)
    _atomic_write_text(out_dir / "ThemeOverride.qml", _render_theme_override_qml(payload))
    return {"ok": True, "synced": True, "dir": str(out_dir), "wallpaper": wp_file}


def main() -> int:
    args = sys.argv[1:]
    target_dir: Optional[Path] = None
    create_dir = False
    as_json = False
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--dir" and i + 1 < len(args):
            target_dir = Path(args[i + 1]).expanduser()
            create_dir = True
            i += 2
        elif a == "--mkdir":
            create_dir = True
            i += 1
        elif a == "--json":
            as_json = True
            i += 1
        else:
            i += 1

    res = sync_sddm(target_dir=target_dir, create_dir=create_dir)
    if as_json:
        print(json.dumps(res))
    else:
        for k, v in res.items():
            if isinstance(v, bool):
                print(f"{k}={'true' if v else 'false'}")
            else:
                print(f"{k}={v}")
    return 0 if res.get("ok") else 1


if __name__ == "__main__":
    raise SystemExit(main())
