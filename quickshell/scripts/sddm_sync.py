#!/usr/bin/env python3
"""
sddm_sync.py — Sync non-secret Quickshell appearance, Matugen palette,
LockScreen layout/typography/quotes preferences, custom fonts, and static wallpaper
to a world-readable directory (/var/lib/delirium-sddm) for SDDM without exposing
private files inside $HOME.
"""

from __future__ import annotations

import datetime
import json
import math
import os
import random
import re
import shutil
import struct
import subprocess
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


def _parse_hex_rgb(hex_color: str) -> tuple[float, float, float]:
    c = hex_color.strip().lstrip("#")
    if len(c) == 3:
        c = "".join(ch * 2 for ch in c)
    if len(c) < 6:
        return (0.1, 0.1, 0.12)
    try:
        return (
            int(c[0:2], 16) / 255.0,
            int(c[2:4], 16) / 255.0,
            int(c[4:6], 16) / 255.0,
        )
    except ValueError:
        return (0.1, 0.1, 0.12)


def _is_valid_hex(raw: str) -> bool:
    return bool(re.match(r"^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$", (raw or "").strip()))


def _valid_hex_or_empty(raw: str) -> str:
    s = (raw or "").strip()
    return s.lower() if _is_valid_hex(s) else ""


def _rgb_to_hex(r: float, g: float, b: float) -> str:
    ri = max(0, min(255, int(round(r * 255.0))))
    gi = max(0, min(255, int(round(g * 255.0))))
    bi = max(0, min(255, int(round(b * 255.0))))
    return f"#{ri:02x}{gi:02x}{bi:02x}"


def _rel_lum(hex_color: str) -> float:
    r, g, b = _parse_hex_rgb(hex_color)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def _hex_is_light(hex_color: str) -> bool:
    return _rel_lum(hex_color) > 0.5


def _blend_hex(c1: str, c2: str, t: float) -> str:
    r1, g1, b1 = _parse_hex_rgb(c1)
    r2, g2, b2 = _parse_hex_rgb(c2)
    f = max(0.0, min(1.0, t))
    inv = 1.0 - f
    return _rgb_to_hex(
        math.sqrt(r1 * r1 * inv + r2 * r2 * f),
        math.sqrt(g1 * g1 * inv + g2 * g2 * f),
        math.sqrt(b1 * b1 * inv + b2 * b2 * f),
    )


def _darken_for_light(hex_color: str, target_lum: float = 0.14) -> str:
    cur = _rel_lum(hex_color)
    if cur <= target_lum:
        return hex_color
    r, g, b = _parse_hex_rgb(hex_color)
    scale = max(0.28, min(0.88, math.sqrt(target_lum / max(0.01, cur))))
    return _rgb_to_hex(r * scale, g * scale, b * scale)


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


def _resolve_font_path(family: str, fallbacks: list[Path]) -> Optional[Path]:
    fc = shutil.which("fc-match")
    if fc and family.strip():
        try:
            res = subprocess.run(
                [fc, "-f", "%{file}", family.strip()],
                capture_output=True, text=True, timeout=2.0
            )
            p_str = res.stdout.strip()
            if p_str:
                p = Path(p_str)
                if p.is_file() and p.suffix.lower() in {".ttf", ".otf", ".ttc"}:
                    return p
        except Exception:
            pass
    for fb in fallbacks:
        if fb.is_file():
            return fb
    return None


def _extract_js_string_array(raw_js: str, start_idx: int) -> list[str]:
    """Parse quoted JS string literals from an array slice inside quotes.mjs."""
    out: list[str] = []
    i = start_idx
    n = len(raw_js)
    depth = 0
    in_line_comment = False
    while i < n:
        ch = raw_js[i]
        if in_line_comment:
            if ch == "\n":
                in_line_comment = False
            i += 1
            continue
        if ch == "/" and i + 1 < n and raw_js[i + 1] == "/":
            in_line_comment = True
            i += 2
            continue
        if ch == "[":
            depth += 1
            i += 1
            continue
        if ch == "]":
            depth -= 1
            i += 1
            if depth <= 0:
                break
            continue
        if ch in ('"', "'"):
            q = ch
            i += 1
            buf: list[str] = []
            while i < n:
                c = raw_js[i]
                if c == "\\" and i + 1 < n:
                    nxt = raw_js[i + 1]
                    if nxt == "n":
                        buf.append("\n")
                    elif nxt == "t":
                        buf.append("\t")
                    else:
                        buf.append(nxt)
                    i += 2
                elif c == q:
                    i += 1
                    break
                else:
                    buf.append(c)
                    i += 1
            s = "".join(buf).strip()
            if s:
                out.append(s)
            continue
        i += 1
    return out


def _load_quotes_pool(quote_mode: str, custom_quote: str) -> list[str]:
    mode = (quote_mode or "smart").strip().lower()
    if mode == "off":
        return []
    if mode == "custom":
        return [custom_quote] if custom_quote else []

    quotes_mjs = Path(__file__).resolve().parent.parent / "theme" / "quotes.mjs"
    if not quotes_mjs.is_file():
        return [custom_quote] if custom_quote else ["welcome back"]

    try:
        raw = quotes_mjs.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return [custom_quote] if custom_quote else ["welcome back"]

    pool: list[str] = []
    if mode == "delirium":
        idx = raw.find("export const DELIRIUM_SPLASHES")
        if idx >= 0:
            arr_start = raw.find("[", idx)
            if arr_start >= 0:
                pool = _extract_js_string_array(raw, arr_start)
    elif mode == "hyprland":
        idx = raw.find("export const HYPRLAND_SPLASHES")
        if idx >= 0:
            arr_start = raw.find("[", idx)
            if arr_start >= 0:
                pool = _extract_js_string_array(raw, arr_start)
    elif mode == "quotes":
        idx = raw.find("export const QUOTES")
        sys_idx = raw.find("system:", idx) if idx >= 0 else -1
        if sys_idx >= 0:
            arr_start = raw.find("[", sys_idx)
            if arr_start >= 0:
                pool = _extract_js_string_array(raw, arr_start)
    else:  # "smart" or "actions"
        idx = raw.find("export const ACTIONS")
        sys_idx = raw.find("system:", idx) if idx >= 0 else -1
        if sys_idx >= 0:
            arr_start = raw.find("[", sys_idx)
            if arr_start >= 0:
                pool = _extract_js_string_array(raw, arr_start)

    now = datetime.datetime.now()
    yr = now.year
    next_yr = yr if now.month < 9 else yr + 1
    cleaned: list[str] = []
    for item in pool:
        s = item.replace("[insert year]", str(next_yr)).replace("[new year]", str(next_yr))
        if len(s) >= 2:
            cleaned.append(s)

    if not cleaned:
        return [custom_quote] if custom_quote else ["welcome back"]
    if len(cleaned) > 48:
        cleaned = random.sample(cleaned, 48)
    return cleaned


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

    def _qlist(v: Any) -> str:
        return json.dumps(list(v or []))

    lines = [
        "import QtQuick",
        "",
        "QtObject {",
        f"    readonly property string wallpaperPath: {_qstr(payload.get('wallpaper', ''))}",
        f"    readonly property string uiFontPath: {_qstr(fonts.get('ui', ''))}",
        f"    readonly property string displayFontPath: {_qstr(fonts.get('display', ''))}",
        f"    readonly property string monoFontPath: {_qstr(fonts.get('mono', ''))}",
        f"    readonly property string serifFontPath: {_qstr(fonts.get('serif', ''))}",
        f"    readonly property string customClockFontPath: {_qstr(fonts.get('customClock', ''))}",
        f"    readonly property string iconFontPath: {_qstr(fonts.get('icons', ''))}",
        f"    readonly property string fontFamily: {_qstr(payload.get('fontFamily', 'Noto Sans'))}",
        f"    readonly property string displayFamily: {_qstr(payload.get('displayFamily', 'Noto Sans'))}",
        f"    readonly property string monoFamily: {_qstr(payload.get('monoFamily', 'JetBrainsMono Nerd Font'))}",
        f"    readonly property string serifFamily: {_qstr(payload.get('serifFamily', 'Georgia'))}",
        f"    readonly property string customClockFontFamily: {_qstr(payload.get('customClockFontFamily', ''))}",
        f"    readonly property real fontScale: {_qnum(payload.get('fontScale', 1.0))}",
        f"    readonly property string primary: {_qstr(pal['primary'])}",
        f"    readonly property string fgPrimary: {_qstr(pal['onPrimary'])}",
        f"    readonly property string tertiary: {_qstr(pal['tertiary'])}",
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
        f"    readonly property string clockColorOverride: {_qstr(pal.get('clockColorOverride', ''))}",
        f"    readonly property string dateColorOverride: {_qstr(pal.get('dateColorOverride', ''))}",
        f"    readonly property string quoteColorOverride: {_qstr(pal.get('quoteColorOverride', ''))}",
        f"    readonly property bool isLight: {_qbool(pal['isLight'])}",
        f"    readonly property bool showClock: {_qbool(clk['showClock'])}",
        f"    readonly property bool showDate: {_qbool(clk['showDate'])}",
        f"    readonly property bool clock24h: {_qbool(clk['clock24h'])}",
        f"    readonly property bool showSeconds: {_qbool(clk['showSeconds'])}",
        f"    readonly property string dateFormat: {_qstr(clk['dateFormat'])}",
        f"    readonly property bool dateAboveClock: {_qbool(clk['dateAboveClock'])}",
        f"    readonly property string clockStyle: {_qstr(clk['clockStyle'])}",
        f"    readonly property string secondsStyle: {_qstr(clk['secondsStyle'])}",
        f"    readonly property string clockFont: {_qstr(clk['clockFont'])}",
        f"    readonly property string clockWeight: {_qstr(clk['clockWeight'])}",
        f"    readonly property int clockWeightValue: {int(clk.get('clockWeightValue', 0))}",
        f"    readonly property real clockLetterSpacing: {_qnum(clk.get('clockLetterSpacing', 0.0))}",
        f"    readonly property real clockScale: {_qnum(clk['clockScale'])}",
        f"    readonly property real dateScale: {_qnum(clk.get('dateScale', 1.0))}",
        f"    readonly property real quoteScale: {_qnum(clk.get('quoteScale', 1.0))}",
        f"    readonly property string textCase: {_qstr(ui['textCase'])}",
        f"    readonly property string layoutPosition: {_qstr(ui['layoutPosition'])}",
        f"    readonly property real customNormX: {_qnum(ui.get('customNormX', 0.5))}",
        f"    readonly property real customNormY: {_qnum(ui.get('customNormY', 0.48))}",
        f"    readonly property int stageWidth: {int(ui['stageWidth'])}",
        f"    readonly property int stageBlockGap: {int(ui.get('stageBlockGap', 20))}",
        f"    readonly property string stageAlign: {_qstr(ui.get('stageAlign', 'center'))}",
        f"    readonly property string shapePreset: {_qstr(ui['shapePreset'])}",
        f"    readonly property int customCornerRadius: {int(ui.get('customCornerRadius', 18))}",
        f"    readonly property int cardBorderWidth: {int(ui.get('cardBorderWidth', 1))}",
        f"    readonly property string backdropTexture: {_qstr(ui['backdropTexture'])}",
        f"    readonly property real backdropTexOpacity: {_qnum(ui.get('backdropTexOpacity', 0.09))}",
        f"    readonly property int backdropTexSpacing: {int(ui.get('backdropTexSpacing', 28))}",
        f"    readonly property bool ambientOrbs: {_qbool(ui.get('ambientOrbs', True))}",
        f"    readonly property real orbOpacity: {_qnum(ui.get('orbOpacity', 0.85))}",
        f"    readonly property real orbScale: {_qnum(ui.get('orbScale', 1.0))}",
        f"    readonly property real scrimDim: {_qnum(ui['scrimDim'])}",
        f"    readonly property real vignetteStrength: {_qnum(ui['vignetteStrength'])}",
        f"    readonly property real cardOpacity: {_qnum(ui['cardOpacity'])}",
        f"    readonly property real cardOpacityBoost: {_qnum(ui['cardOpacityBoost'])}",
        f"    readonly property int popupRadius: {int(ui['popupRadius'])}",
        f"    readonly property bool showUser: {_qbool(ui['showUser'])}",
        f"    readonly property bool showStatusBar: {_qbool(ui['showStatusBar'])}",
        f"    readonly property bool showPowerDock: {_qbool(ui['showPowerDock'])}",
        f"    readonly property bool confirmPowerActions: {_qbool(ui['confirmPowerActions'])}",
        f"    readonly property bool showAttemptBadge: {_qbool(ui['showAttemptBadge'])}",
        f"    readonly property bool autoSubmitLength: {_qbool(ui.get('autoSubmitLength', False))}",
        f"    readonly property int autoSubmitTargetLen: {int(ui.get('autoSubmitTargetLen', 8))}",
        f"    readonly property string greeting: {_qstr(ui['greeting'])}",
        f"    readonly property var quotesPool: {_qlist(ui['quotesPool'])}",
        f"    readonly property string passwordPlaceholder: {_qstr(ui['passwordPlaceholder'])}",
        f"    readonly property string wrongPasswordText: {_qstr(ui['wrongPasswordText'])}",
        f"    readonly property string checkingText: {_qstr(ui['checkingText'])}",
        f"    readonly property string unlockedText: {_qstr(ui['unlockedText'])}",
        f"    readonly property string pwMaskChar: {_qstr(ui['pwMaskChar'])}",
        f"    readonly property string sddmIdentityLabel: {_qstr(ui.get('sddmIdentityLabel', ''))}",
        f"    readonly property bool sddmShowDateBadge: {_qbool(ui.get('sddmShowDateBadge', True))}",
        f"    readonly property string sddmGreetingOverride: {_qstr(ui.get('sddmGreetingOverride', ''))}",
        "}",
    ]
    return "\n".join(lines) + "\n"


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

    use_custom_lock_pal = (
        lock_state.get("syncPaletteWithDesktop", "1") == "0"
        and _is_valid_hex(lock_state.get("lockPalPrimary", ""))
    )

    raw_primary = (_valid_hex_or_empty(lock_state.get("lockPalPrimary", "")) if use_custom_lock_pal else "") or palette.get("primary") or "#e5c0c8"
    raw_on_primary = (_valid_hex_or_empty(lock_state.get("lockPalOnPrimary", "")) if use_custom_lock_pal else "") or palette.get("on-primary") or "#131317"
    raw_tertiary = (_valid_hex_or_empty(lock_state.get("lockPalTertiary", "")) if use_custom_lock_pal else "") or palette.get("tertiary") or raw_primary
    raw_surface = (_valid_hex_or_empty(lock_state.get("lockPalSurface", "")) if use_custom_lock_pal else "") or palette.get("surface") or "#111216"
    raw_container = (_valid_hex_or_empty(lock_state.get("lockPalContainer", "")) if use_custom_lock_pal else "") or palette.get("surface-container") or "#191a20"
    raw_on_surface = (_valid_hex_or_empty(lock_state.get("lockPalText", "")) if use_custom_lock_pal else "") or palette.get("on-surface") or "#eeedf2"
    raw_on_surface_variant = (_valid_hex_or_empty(lock_state.get("lockPalSubtext", "")) if use_custom_lock_pal else "") or palette.get("on-surface-variant") or "#a9a7b2"

    if use_custom_lock_pal:
        raw_surface_high = _blend_hex(raw_container, raw_on_surface, 0.08)
        raw_outline_variant = _blend_hex(raw_container, raw_on_surface_variant, 0.32)
    else:
        raw_surface_high = palette.get("surface-container-high") or _blend_hex(raw_container, raw_on_surface, 0.08)
        raw_outline_variant = palette.get("outline-variant") or "#383942"

    custom_err = _valid_hex_or_empty(lock_state.get("lockPalError", "")) if use_custom_lock_pal else ""
    raw_error = custom_err or palette.get("error") or "#ffb4ab"
    raw_on_error = ("#ffffff" if (custom_err and _rel_lum(custom_err) < 0.35) else "#131317") if custom_err else (palette.get("on-error") or "#690005")
    scrim_override = _valid_hex_or_empty(lock_state.get("lockScrimColor", ""))
    scrim_col = scrim_override or palette.get("scrim") or "#000000"

    matugen_is_light = _hex_is_light(raw_surface)
    backdrop_mode = lock_state.get("backdropMode", "auto").strip().lower()
    if backdrop_mode not in ("auto", "dark", "light"):
        backdrop_mode = "auto"
    global_is_light = settings.get("matugenMode", "dark").strip().lower() == "light"
    is_light = (backdrop_mode == "light") or (backdrop_mode == "auto" and (matugen_is_light or global_is_light))

    if is_light and not matugen_is_light:
        inv_p = palette.get("inverse-primary")
        if inv_p and not use_custom_lock_pal and _rel_lum(inv_p) <= 0.22:
            primary = inv_p
        else:
            primary = _darken_for_light(raw_primary, 0.14)
        on_primary = "#ffffff"
        tertiary = _darken_for_light(raw_tertiary, 0.16)
        surface = _blend_hex("#f7f4fb", primary, 0.05)
        surface_container = _blend_hex("#faf8fd", primary, 0.05)
        surface_high = _blend_hex("#eeeaf5", primary, 0.09)
        on_surface = _blend_hex("#1c1a22", primary, 0.08)
        on_surface_variant = _blend_hex("#4b4653", primary, 0.10)
        outline_variant = _blend_hex("#c8c1d0", primary, 0.14)
        error_col = "#a61e17"
        on_error = "#ffffff"
        warn_col = "#7d4900"
    elif (not is_light) and matugen_is_light:
        inv_p = palette.get("inverse-primary")
        primary = inv_p if (inv_p and not use_custom_lock_pal and _rel_lum(inv_p) > 0.25) else "#ffb4a8"
        on_primary = palette.get("on-primary-container") or "#1a1110"
        tertiary = raw_tertiary
        surface = "#131318"
        surface_container = "#1e1f26"
        surface_high = "#282a33"
        on_surface = palette.get("inverse-on-surface") or "#eeedf2"
        on_surface_variant = _blend_hex(on_surface, surface, 0.28)
        outline_variant = "#383942"
        error_col = "#ffb4ab"
        on_error = "#690005"
        warn_col = "#f9e2af"
    else:
        primary = raw_primary
        on_primary = raw_on_primary
        tertiary = raw_tertiary
        surface = raw_surface
        surface_container = raw_container
        surface_high = raw_surface_high
        on_surface = raw_on_surface
        on_surface_variant = raw_on_surface_variant
        outline_variant = raw_outline_variant
        error_col = raw_error
        on_error = raw_on_error
        warn_col = "#f9e2af" if not is_light else "#7d4900"

    if scrim_override:
        scrim_col = scrim_override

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

    font_family = settings.get("fontSans") or settings.get("fontFamily") or "Noto Sans"
    display_family = settings.get("fontDisplay") or font_family
    mono_family = settings.get("fontMono") or "JetBrainsMono Nerd Font"
    serif_family = "Georgia"
    material_family = settings.get("fontMaterial") or "Material Symbols Rounded"
    custom_clock_font_family = lock_state.get("customClockFontFamily", "").strip()

    fonts_dir = out_dir / "fonts"
    font_files: dict[str, str] = {}
    font_candidates = {
        "ui": _resolve_font_path(font_family, [
            home / ".local/share/fonts/windows/SegUIVar.ttf",
            home / ".local/share/fonts/GoogleSansFlex-VariableFont_ROND,opsz,slnt,wdth,wght.ttf",
        ]),
        "display": _resolve_font_path(display_family, [
            home / ".local/share/fonts/windows/SegUIVar.ttf",
            home / ".local/share/fonts/GoogleSansFlex-VariableFont_ROND,opsz,slnt,wdth,wght.ttf",
        ]),
        "mono": _resolve_font_path(mono_family, [
            home / ".local/share/fonts/windows/CascadiaMono-VariableFont_wght.ttf",
        ]),
        "serif": _resolve_font_path(serif_family, [
            home / ".local/share/fonts/windows/georgia.ttf",
        ]),
        "icons": _resolve_font_path(material_family, [
            home / ".local/share/fonts/MaterialSymbolsRounded.ttf",
        ]),
    }
    if custom_clock_font_family:
        font_candidates["customClock"] = _resolve_font_path(custom_clock_font_family, [])

    copied_names: set[str] = set()
    for key, fsrc in font_candidates.items():
        if fsrc is not None and fsrc.is_file():
            fdest = fonts_dir / fsrc.name
            if _atomic_copy_if_changed(fsrc, fdest):
                font_files[key] = str(fdest)
                copied_names.add(fsrc.name)

    if fonts_dir.is_dir():
        for existing in fonts_dir.iterdir():
            if existing.is_file() and existing.name not in copied_names:
                try:
                    existing.unlink()
                except OSError:
                    pass

    sync_global_clock = _as_bool(lock_state.get("syncClockGlobal"), True)
    clock_24h = _as_bool(settings.get("clockMilitary") if sync_global_clock else lock_state.get("clock24h"), False)
    show_seconds = _as_bool(settings.get("clockShowSeconds") if sync_global_clock else lock_state.get("showSeconds"), False)
    date_format = lock_state.get("dateFormat") or "dddd, MMMM d"

    clock_style = lock_state.get("clockStyle", "inline").strip()
    if clock_style not in ("inline", "stacked", "split", "typo", "digital", "editorial", "minimal"):
        clock_style = "inline"
    seconds_style = lock_state.get("secondsStyle", "badge").strip()
    if seconds_style not in ("badge", "supersub", "tower", "inline"):
        seconds_style = "badge"
    clock_font = lock_state.get("clockFont", "display").strip()
    if clock_font not in ("display", "sans", "mono", "serif", "custom"):
        clock_font = "display"
    clock_weight = lock_state.get("clockWeight", "bold").strip()
    if clock_weight not in ("light", "bold", "black"):
        clock_weight = "bold"
    clock_weight_val = int(_as_float(lock_state.get("clockWeightValue"), 0, 0, 900))
    clock_letter_spacing = _as_float(lock_state.get("clockLetterSpacing"), 0.0, -4.0, 12.0)
    date_scale = _as_float(lock_state.get("dateScale"), 1.0, 0.70, 1.60)
    quote_scale = _as_float(lock_state.get("quoteScale"), 1.0, 0.80, 1.60)

    layout_pos = lock_state.get("layoutPosition", "center").strip()
    if layout_pos not in ("center", "top", "bottom", "left", "right", "custom"):
        layout_pos = "center"
    custom_norm_x = _as_float(lock_state.get("customNormX"), 0.50, 0.02, 0.98)
    custom_norm_y = _as_float(lock_state.get("customNormY"), 0.48, 0.05, 0.95)
    stage_block_gap = int(_as_float(lock_state.get("stageBlockGap"), 20, 4, 48))
    stage_align = lock_state.get("stageAlign", "center").strip()
    if stage_align not in ("left", "center", "right"):
        stage_align = "center"
    shape_preset = lock_state.get("shapePreset", "theme").strip()
    if shape_preset not in ("theme", "pill", "squircle", "sharp", "custom"):
        shape_preset = "theme"
    custom_corner_radius = int(_as_float(lock_state.get("customCornerRadius"), 18, 0, 44))
    card_border_width = int(_as_float(lock_state.get("cardBorderWidth"), 1, 0, 3))
    backdrop_tex = lock_state.get("backdropTexture", "none").strip()
    if backdrop_tex not in ("none", "dots", "grid"):
        backdrop_tex = "none"
    backdrop_tex_opacity = _as_float(lock_state.get("backdropTexOpacity"), 0.09, 0.02, 0.40)
    backdrop_tex_spacing = int(_as_float(lock_state.get("backdropTexSpacing"), 28, 12, 72))
    ambient_orbs = _as_bool(lock_state.get("ambientOrbs"), True)
    orb_opacity = _as_float(lock_state.get("orbOpacity"), 0.85, 0.0, 1.0)
    orb_scale = _as_float(lock_state.get("orbScale"), 1.0, 0.50, 1.80)

    quote_mode = lock_state.get("quoteMode", "delirium").strip().lower()
    custom_quote = lock_state.get("customQuoteText", "").strip()
    quotes_pool = _load_quotes_pool(quote_mode, custom_quote)
    greeting = quotes_pool[0] if quotes_pool else ""

    sddm_identity_label = lock_state.get("sddmIdentityLabel", "").strip()
    sddm_show_date_badge = _as_bool(lock_state.get("sddmShowDateBadge"), True)
    sddm_greeting_override = lock_state.get("sddmGreetingOverride", "").strip()
    if sddm_greeting_override:
        greeting = sddm_greeting_override
        quotes_pool = [sddm_greeting_override]

    payload: dict[str, Any] = {
        "version": 3,
        "wallpaper": wp_file,
        "fonts": font_files,
        "fontFamily": font_family,
        "displayFamily": display_family,
        "monoFamily": mono_family,
        "serifFamily": serif_family,
        "customClockFontFamily": custom_clock_font_family,
        "fontScale": _as_float(settings.get("fontScale"), 1.0, 0.75, 1.5),
        "iconSet": settings.get("iconSet") or "material",
        "palette": {
            "primary": primary,
            "onPrimary": on_primary,
            "tertiary": tertiary,
            "surface": surface,
            "surfaceContainer": surface_container,
            "surfaceContainerHigh": surface_high,
            "onSurface": on_surface,
            "onSurfaceVariant": on_surface_variant,
            "outlineVariant": outline_variant,
            "error": error_col,
            "onError": on_error,
            "scrim": scrim_col,
            "warn": warn_col,
            "clockColorOverride": _valid_hex_or_empty(lock_state.get("clockColorOverride", "")),
            "dateColorOverride": _valid_hex_or_empty(lock_state.get("dateColorOverride", "")),
            "quoteColorOverride": _valid_hex_or_empty(lock_state.get("quoteColorOverride", "")),
            "isLight": is_light,
        },
        "clock": {
            "showClock": _as_bool(lock_state.get("showClock"), True),
            "showDate": _as_bool(lock_state.get("showDate"), True),
            "clock24h": clock_24h,
            "showSeconds": show_seconds,
            "dateFormat": date_format,
            "dateAboveClock": _as_bool(lock_state.get("dateAboveClock"), True),
            "clockStyle": clock_style,
            "secondsStyle": seconds_style,
            "clockFont": clock_font,
            "clockWeight": clock_weight,
            "clockWeightValue": clock_weight_val,
            "clockLetterSpacing": clock_letter_spacing,
            "clockScale": _as_float(lock_state.get("clockScale"), 1.05, 0.65, 1.65),
            "dateScale": date_scale,
            "quoteScale": quote_scale,
        },
        "ui": {
            "textCase": lock_state.get("textCase", "lower"),
            "layoutPosition": layout_pos,
            "customNormX": custom_norm_x,
            "customNormY": custom_norm_y,
            "stageWidth": int(_as_float(lock_state.get("stageWidth"), 448, 340, 620)),
            "stageBlockGap": stage_block_gap,
            "stageAlign": stage_align,
            "shapePreset": shape_preset,
            "customCornerRadius": custom_corner_radius,
            "cardBorderWidth": card_border_width,
            "backdropTexture": backdrop_tex,
            "backdropTexOpacity": backdrop_tex_opacity,
            "backdropTexSpacing": backdrop_tex_spacing,
            "ambientOrbs": ambient_orbs,
            "orbOpacity": orb_opacity,
            "orbScale": orb_scale,
            "scrimDim": _as_float(lock_state.get("scrimDim"), 0.58, 0.05, 0.96),
            "vignetteStrength": _as_float(lock_state.get("vignetteStrength"), 0.35, 0.0, 0.95),
            "cardOpacity": _as_float(settings.get("cardOpacity"), 0.95, 0.35, 1.0),
            "cardOpacityBoost": _as_float(lock_state.get("cardOpacityBoost"), 0.0, -0.35, 0.35),
            "popupRadius": int(_as_float(settings.get("popupRadius"), 16, 6, 32)),
            "showUser": _as_bool(lock_state.get("showUser"), True),
            "showStatusBar": _as_bool(lock_state.get("showStatusBar"), True),
            "showPowerDock": _as_bool(lock_state.get("showPowerDock"), True),
            "confirmPowerActions": _as_bool(lock_state.get("confirmPowerActions"), True),
            "showAttemptBadge": _as_bool(lock_state.get("showAttemptBadge"), False),
            "autoSubmitLength": _as_bool(lock_state.get("autoSubmitLength"), False),
            "autoSubmitTargetLen": int(_as_float(lock_state.get("autoSubmitTargetLen"), 8, 4, 32)),
            "greeting": greeting,
            "quotesPool": quotes_pool,
            "passwordPlaceholder": lock_state.get("passwordPlaceholder") or settings.get("polkitPromptPlaceholder") or "password...",
            "wrongPasswordText": lock_state.get("wrongPasswordText") or settings.get("polkitWrongPasswordText") or "incorrect password",
            "checkingText": lock_state.get("checkingText") or "authenticating...",
            "unlockedText": lock_state.get("unlockedText") or "unlocked",
            "pwMaskChar": lock_state.get("pwMaskChar") or "•",
            "sddmIdentityLabel": sddm_identity_label,
            "sddmShowDateBadge": sddm_show_date_badge,
            "sddmGreetingOverride": sddm_greeting_override,
        },
    }

    _atomic_write_json(out_dir / "theme.json", payload)
    _atomic_write_text(out_dir / "ThemeOverride.qml", _render_theme_override_qml(payload))
    return {"ok": True, "synced": True, "dir": str(out_dir), "wallpaper": wp_file}


def _print_help() -> None:
    print("usage: sddm_sync.py [--dir PATH] [--mkdir] [--json] [-h|--help]")
    print("syncs lockscreen palette & wallpaper overrides into /var/lib/delirium-sddm")


def main() -> int:
    args = sys.argv[1:]
    if any(a in ("-h", "--help", "help") for a in args):
        _print_help()
        return 0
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
