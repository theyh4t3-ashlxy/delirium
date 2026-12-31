#!/usr/bin/env zsh
# gnome-theme-reload.zsh - sync gnome shell css overrides, wallpaper, accent, extensions, and user-theme

if [[ ! -f /.flatpak-info ]] && [[ "${DBUS_SESSION_BUS_ADDRESS:-}" == *"/run/flatpak/bus"* || -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
    _host_bus="${XDG_RUNTIME_DIR:-/run/user/$UID}/bus"
    [[ -S "$_host_bus" ]] && export DBUS_SESSION_BUS_ADDRESS="unix:path=$_host_bus"
fi

(( $+commands[python3] && $+commands[dconf] )) || exit 0

python3 - <<'PY'
import colorsys
import fcntl
import math
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import time

home = pathlib.Path.home()
xdg_config = pathlib.Path(os.environ.get("XDG_CONFIG_HOME") or (home / ".config"))
xdg_data = pathlib.Path(os.environ.get("XDG_DATA_HOME") or (home / ".local/share"))
xdg_state = pathlib.Path(os.environ.get("XDG_STATE_HOME") or (home / ".local/state"))

shell_css = xdg_data / "themes/Matugen/gnome-shell/gnome-shell.css"
palette_css = xdg_config / "quickshell/palette.css"
settings_conf = xdg_state / "quickshell/settings.conf"
saved_wp = xdg_state / "quickshell/saved_wp"
curr_static = home / ".curr_wall_static.jpg"

SYNC_START = "/* quickshell-sync:start */"
SYNC_END = "/* quickshell-sync:end */"

def open_lock() -> int | None:
    rt_env = os.environ.get("XDG_RUNTIME_DIR", "").strip()
    if rt_env:
        rt_dir = pathlib.Path(rt_env)
        if rt_dir.is_dir() and not rt_dir.is_symlink():
            lock_dir = rt_dir
        else:
            lock_dir = xdg_state / "quickshell"
    else:
        lock_dir = xdg_state / "quickshell"

    if lock_dir == xdg_state / "quickshell":
        lock_dir.mkdir(parents=True, exist_ok=True)
        if lock_dir.is_symlink():
            return None
        try:
            os.chmod(lock_dir, 0o700)
        except OSError:
            return None

    lock_path = lock_dir / "matugen-gnome-sync.lock"
    flags = os.O_CREAT | os.O_RDWR | getattr(os, "O_NOFOLLOW", 0)
    try:
        return os.open(str(lock_path), flags, 0o600)
    except OSError:
        return None

def read_quickshell_conf(path: pathlib.Path) -> dict[str, str]:
    values: dict[str, str] = {}
    if not path.is_file():
        return values
    for raw in path.read_text(encoding="utf-8", errors="ignore").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        k = k.strip()
        v = v.strip()
        if len(v) >= 2 and v[0] == v[-1] and v[0] in ('"', "'"):
            v = v[1:-1]
        values[k] = v
    return values

def parse_bool(val: str | None, default: bool = False) -> bool:
    if val is None or val == "":
        return default
    return val.strip().lower() in ("true", "1", "yes", "on")

def parse_int(val: str | None, default: int, lo: int, hi: int) -> int:
    try:
        n = int(round(float(str(val).strip())))
    except (TypeError, ValueError):
        return default
    return max(lo, min(hi, n))

def parse_float(val: str | None, default: float, lo: float, hi: float) -> float:
    try:
        n = float(str(val).strip())
    except (TypeError, ValueError):
        return default
    if math.isnan(n) or math.isinf(n):
        return default
    return max(lo, min(hi, n))

def gv_str(s: str) -> str:
    return "'" + s.replace("\\", "\\\\").replace("'", "\\'") + "'"

def hex_to_rgb(h: str) -> tuple[int, int, int]:
    h = h.lstrip("#")
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)

def rgb_to_hex(rgb: tuple[int, int, int]) -> str:
    r, g, b = (max(0, min(255, int(round(c)))) for c in rgb)
    return f"#{r:02x}{g:02x}{b:02x}"

def blend_hex(c1: str, c2: str, t: float) -> str:
    f = max(0.0, min(1.0, t))
    inv = 1.0 - f
    r1, g1, b1 = (c / 255.0 for c in hex_to_rgb(c1))
    r2, g2, b2 = (c / 255.0 for c in hex_to_rgb(c2))
    r = math.sqrt(r1 * r1 * inv + r2 * r2 * f) * 255.0
    g = math.sqrt(g1 * g1 * inv + g2 * g2 * f) * 255.0
    b = math.sqrt(b1 * b1 * inv + b2 * b2 * f) * 255.0
    return rgb_to_hex((r, g, b))

def rgba_css(h: str, alpha: float = 1.0) -> str:
    r, g, b = hex_to_rgb(h)
    a = max(0.0, min(1.0, alpha))
    return f"rgba({r}, {g}, {b}, {a:.2f})" if a < 0.999 else f"rgb({r}, {g}, {b})"

def rgba_compact(h: str, alpha: float = 1.0) -> str:
    r, g, b = hex_to_rgb(h)
    a = max(0.0, min(1.0, alpha))
    return f"rgba({r},{g},{b},{a:.2f})" if a < 0.999 else f"rgb({r},{g},{b})"

def closest_accent(h_hex: str) -> str:
    r, g, b = (c / 255.0 for c in hex_to_rgb(h_hex))
    h, s, _ = colorsys.rgb_to_hsv(r, g, b)
    if s < 0.16:
        return "slate"
    deg = h * 360.0
    if deg < 18 or deg >= 342:
        return "red"
    if deg < 42:
        return "orange"
    if deg < 68:
        return "yellow"
    if deg < 155:
        return "green"
    if deg < 195:
        return "teal"
    if deg < 252:
        return "blue"
    if deg < 305:
        return "purple"
    return "pink"

def dconf_read(key: str) -> str:
    r = subprocess.run(["dconf", "read", key], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else ""

def dconf_write_if_changed(key: str, val: str) -> None:
    if dconf_read(key) == val:
        return
    r = subprocess.run(["dconf", "write", key, val], capture_output=True, text=True)
    if r.returncode != 0 and r.stderr.strip():
        print(f"gnome-theme-reload: dconf write {key} failed: {r.stderr.strip()}", file=sys.stderr)

def atomic_write(path: pathlib.Path, content: str, mode: int = 0o644) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(content)
        os.chmod(tmp_name, mode)
        os.replace(tmp_name, path)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise

def gnome_shell_running() -> bool:
    uid = os.geteuid()
    proc = pathlib.Path("/proc")
    for entry in proc.iterdir():
        if not entry.name.isdigit():
            continue
        try:
            comm = (entry / "comm").read_text(encoding="utf-8", errors="ignore").strip()
            if comm != "gnome-shell":
                continue
            status = (entry / "status").read_text(encoding="utf-8", errors="ignore")
            for line in status.splitlines():
                if line.startswith("Uid:"):
                    parts = line.split()
                    if len(parts) >= 3 and int(parts[2]) == uid:
                        return True
                    break
        except (OSError, ValueError):
            continue
    return False

def load_tokens(css_text: str) -> dict[str, str]:
    if css_text:
        m = re.search(r"/\*\s*tokens:\s*([^*]+)\*/", css_text)
        if m:
            toks = dict(re.findall(r"([a-z0-9-]+)=(#[0-9a-fA-F]{6})", m.group(1)))
            if toks:
                return toks
    if palette_css.is_file():
        css = palette_css.read_text(encoding="utf-8", errors="ignore")
        return dict(re.findall(r"--([a-z0-9-]+)\s*:\s*(#[0-9a-fA-F]{6})", css))
    return {}

def detect_is_light(css_text: str, qs: dict[str, str]) -> bool:
    head = "\n".join(css_text.splitlines()[:10])
    if "gnome-shell-light.css" in head:
        return True
    if "gnome-shell-dark.css" in head:
        return False
    return qs.get("matugenMode", "dark").strip().lower() == "light"

def resolve_style_palette(tokens: dict[str, str], bar_style: str, is_light: bool, qs: dict[str, str]) -> dict[str, object]:
    surf_lowest = tokens.get("surface-container-lowest", "#f5f5f5" if is_light else "#121014")
    surf_low = tokens.get("surface-container-low", "#efefef" if is_light else "#1a181d")
    surf = tokens.get("surface-container", "#e9e6ec" if is_light else "#211f24")
    surf_high = tokens.get("surface-container-high", "#e0dce4" if is_light else "#2b292f")
    surf_highest = tokens.get("surface-container-highest", "#d5d0da" if is_light else "#36333b")
    primary = tokens.get("primary", "#6750a4" if is_light else "#d0bcfe")
    on_primary = tokens.get("on-primary", "#ffffff" if is_light else "#36265d")
    primary_c = tokens.get("primary-container", "#eaddff" if is_light else "#4f378b")
    on_primary_c = tokens.get("on-primary-container", "#21005d" if is_light else "#eaddff")
    outline = tokens.get("outline", "#79747e" if is_light else "#948f99")
    outline_var = tokens.get("outline-variant", "#cac4d0" if is_light else "#49454e")

    bar_op = parse_float(qs.get("barOpacity"), 1.0, 0.2, 1.0)
    popup_op = parse_float(qs.get("popupOpacity"), 1.0, 0.2, 1.0)
    surf_op = parse_float(qs.get("surfaceOpacity"), 0.90, 0.2, 1.0)
    glass_lvl = parse_float(qs.get("glassmorphismLevel"), 0.85, 0.1, 1.0)

    glass_scale = max(0.45, 1.35 - 0.42 * glass_lvl)
    glass_border_boost = max(0.50, glass_lvl / 0.85)
    surf_scale = surf_op / 0.90

    white_hex = "#ffffff"
    if bar_style == "oled":
        bar_hex = blend_hex(surf_lowest, "#fafafa" if is_light else "#060606", 0.55)
        bar_a = 1.0
        bar_b_hex, bar_b_a = outline_var, (0.55 if is_light else 0.34)
        w_hex, w_a = blend_hex(surf_low, "#f2f2f2" if is_light else "#0e0e0e", 0.50), 1.0
        wh_hex, wh_a = blend_hex(surf, "#e6e6e6" if is_light else "#181818", 0.45), 1.0
        wa_hex, wa_a = primary_c, (0.72 if is_light else 0.68)
        wb_hex, wb_a = outline_var, (0.48 if is_light else 0.30)
        pop_hex, pop_a = blend_hex(surf_lowest, "#fafafa" if is_light else "#080808", 0.50), 1.0
        pop_b_hex, pop_b_a = outline_var, (0.60 if is_light else 0.38)
        card_hex, card_a = blend_hex(surf_low, "#f3f3f3" if is_light else "#101010", 0.50), 1.0
        card_b_hex, card_b_a = outline_var, (0.45 if is_light else 0.28)
        pill_hex, pill_a = blend_hex(surf_low, "#f2f2f2" if is_light else "#121212", 0.50), 1.0
        pill_h_hex, pill_h_a = blend_hex(surf_high, "#e6e6e6" if is_light else "#1c1c1c", 0.45), 1.0
        pill_b_hex, pill_b_a = outline_var, (0.50 if is_light else 0.32)
        lock_hex = blend_hex(surf_lowest, "#f5f5f5" if is_light else "#060606", 0.55)
        dock_hex = blend_hex(surf, "#f2f2f2" if is_light else "#0b0b0b", 0.50)
    else:
        lock_hex = surf_lowest
        dock_hex = surf
        if bar_style == "glass":
            bar_hex, bar_a = surf_lowest, min(1.0, (0.68 if is_light else 0.40) * glass_scale)
            bar_b_hex, bar_b_a = (outline_var, 0.52) if is_light else (white_hex, min(0.45, 0.16 * glass_border_boost))
            w_hex, w_a = surf_high, min(1.0, (0.55 if is_light else 0.28) * glass_scale * surf_scale)
            wh_hex, wh_a = surf_highest, (0.72 if is_light else 0.48)
            wa_hex, wa_a = surf_highest, (0.85 if is_light else 0.65)
            wb_hex, wb_a = (outline_var, 0.52) if is_light else (white_hex, 0.12)
            pop_hex, pop_a = surf_lowest, min(1.0, (0.86 if is_light else 0.60) * glass_scale)
            pop_b_hex, pop_b_a = (outline_var, 0.65) if is_light else (white_hex, min(0.45, 0.18 * glass_border_boost))
            card_hex, card_a = surf_high, min(1.0, (0.65 if is_light else 0.30) * glass_scale * surf_scale)
            card_b_hex, card_b_a = (outline_var, 0.52) if is_light else (white_hex, 0.12)
            pill_hex, pill_a = surf_high, (0.62 if is_light else 0.25)
            pill_h_hex, pill_h_a = surf_highest, (0.78 if is_light else 0.45)
            pill_b_hex, pill_b_a = (outline_var, 0.52) if is_light else (white_hex, 0.14)
        elif bar_style == "frosted":
            bar_hex, bar_a = surf_lowest, min(1.0, (0.78 if is_light else 0.55) * glass_scale)
            bar_b_hex, bar_b_a = (outline_var, 0.65) if is_light else (white_hex, min(0.55, 0.24 * glass_border_boost))
            w_hex, w_a = surf_high, min(1.0, (0.68 if is_light else 0.38) * glass_scale * surf_scale)
            wh_hex, wh_a = surf_highest, (0.82 if is_light else 0.60)
            wa_hex, wa_a = surf_highest, (0.90 if is_light else 0.80)
            wb_hex, wb_a = (outline_var, 0.65) if is_light else (white_hex, 0.20)
            pop_hex, pop_a = surf_lowest, min(1.0, (0.92 if is_light else 0.75) * glass_scale)
            pop_b_hex, pop_b_a = (outline_var, 0.65) if is_light else (white_hex, min(0.55, 0.26 * glass_border_boost))
            card_hex, card_a = surf_high, min(1.0, (0.76 if is_light else 0.45) * glass_scale * surf_scale)
            card_b_hex, card_b_a = (outline_var, 0.65) if is_light else (white_hex, 0.20)
            pill_hex, pill_a = surf_high, (0.74 if is_light else 0.35)
            pill_h_hex, pill_h_a = surf_highest, (0.85 if is_light else 0.55)
            pill_b_hex, pill_b_a = (outline_var, 0.65) if is_light else (white_hex, 0.22)
        elif bar_style == "translucent":
            bar_hex, bar_a = surf_low, min(1.0, (0.80 if is_light else 0.70) * surf_scale)
            bar_b_hex, bar_b_a = outline_var, 0.35
            w_hex, w_a = surf_high, min(1.0, (0.58 if is_light else 0.40) * surf_scale)
            wh_hex, wh_a = surf_highest, 0.65
            wa_hex, wa_a = surf_highest, 0.85
            wb_hex, wb_a = outline_var, 0.35
            pop_hex, pop_a = surf_low, min(1.0, (0.88 if is_light else 0.80) * surf_scale)
            pop_b_hex, pop_b_a = outline_var, 0.40
            card_hex, card_a = surf_high, min(1.0, (0.68 if is_light else 0.50) * surf_scale)
            card_b_hex, card_b_a = outline_var, 0.30
            pill_hex, pill_a = surf_high, (0.62 if is_light else 0.45)
            pill_h_hex, pill_h_a = surf_highest, 0.70
            pill_b_hex, pill_b_a = outline_var, 0.25
        elif bar_style == "islands":
            bar_hex, bar_a = surf_low, 0.88
            bar_b_hex, bar_b_a = outline_var, 0.45
            w_hex, w_a = surf_high, min(1.0, (0.65 if is_light else 0.50) * surf_scale)
            wh_hex, wh_a = surf_highest, 0.70
            wa_hex, wa_a = surf_highest, 0.90
            wb_hex, wb_a = outline_var, 0.40
            pop_hex, pop_a = surf_low, 0.92
            pop_b_hex, pop_b_a = outline_var, 0.50
            card_hex, card_a = surf_high, min(1.0, (0.75 if is_light else 0.60) * surf_scale)
            card_b_hex, card_b_a = outline_var, 0.35
            pill_hex, pill_a = surf_high, (0.68 if is_light else 0.50)
            pill_h_hex, pill_h_a = surf_highest, 0.65
            pill_b_hex, pill_b_a = outline_var, 0.30
        elif bar_style == "outlined":
            bar_hex, bar_a = (surf_lowest if is_light else "#050508"), 0.94
            bar_b_hex, bar_b_a = primary, 1.0
            w_hex, w_a = surf_lowest, min(1.0, 0.85 * surf_scale)
            wh_hex, wh_a = primary_c, 0.50
            wa_hex, wa_a = primary, 0.45
            wb_hex, wb_a = primary, 0.60
            pop_hex, pop_a = (surf_lowest if is_light else "#07070b"), 0.96
            pop_b_hex, pop_b_a = primary, 1.0
            card_hex, card_a = surf_low, min(1.0, 0.75 * surf_scale)
            card_b_hex, card_b_a = primary, 0.50
            pill_hex, pill_a = surf_low, 0.60
            pill_h_hex, pill_h_a = primary_c, 0.40
            pill_b_hex, pill_b_a = primary, 0.75
            dock_hex = surf_lowest if is_light else "#07070b"
        elif bar_style == "tinted":
            bar_hex, bar_a = surf_lowest, 0.90
            bar_b_hex, bar_b_a = primary, 1.0
            w_hex, w_a = primary_c, min(1.0, 0.65 * surf_scale)
            wh_hex, wh_a = primary, 0.35
            wa_hex, wa_a = primary, 0.55
            wb_hex, wb_a = primary, 0.70
            pop_hex, pop_a = surf_lowest, 0.95
            pop_b_hex, pop_b_a = primary, 0.85
            card_hex, card_a = primary_c, min(1.0, 0.45 * surf_scale)
            card_b_hex, card_b_a = primary, 0.60
            pill_hex, pill_a = primary, 0.22
            pill_h_hex, pill_h_a = primary, 0.40
            pill_b_hex, pill_b_a = primary, 0.85
        elif bar_style == "monochrome":
            bar_hex, bar_a = surf_highest, 1.0
            bar_b_hex, bar_b_a = outline_var, 0.50
            w_hex, w_a = surf_high, 1.0
            wh_hex, wh_a = surf_highest, 1.0
            wa_hex, wa_a = tokens.get("on-surface", "#e6e0e9"), 0.20
            wb_hex, wb_a = outline, 0.40
            pop_hex, pop_a = surf_low, 1.0
            pop_b_hex, pop_b_a = outline, 0.45
            card_hex, card_a = surf_high, 1.0
            card_b_hex, card_b_a = outline, 0.35
            pill_hex, pill_a = surf, 1.0
            pill_h_hex, pill_h_a = surf_highest, 1.0
            pill_b_hex, pill_b_a = outline, 0.35
        else:  # solid
            bar_hex, bar_a = surf_low, 0.95
            bar_b_hex, bar_b_a = outline_var, 0.40
            w_hex, w_a = surf_high, min(1.0, (0.75 if is_light else 0.60) * surf_scale)
            wh_hex, wh_a = surf_highest, 0.85
            wa_hex, wa_a = primary_c, 0.90
            wb_hex, wb_a = outline_var, 0.40
            pop_hex, pop_a = surf_low, 0.96
            pop_b_hex, pop_b_a = outline_var, 0.45
            card_hex, card_a = surf_high, min(1.0, (0.85 if is_light else 0.75) * surf_scale)
            card_b_hex, card_b_a = outline_var, 0.35
            pill_hex, pill_a = surf_high, (0.78 if is_light else 0.65)
            pill_h_hex, pill_h_a = surf_highest, 0.85
            pill_b_hex, pill_b_a = outline_var, 0.35

    bar_a = max(0.2, min(1.0, bar_a * bar_op))
    pop_a = max(0.2, min(1.0, pop_a * popup_op))
    card_a = max(0.2, min(1.0, card_a * popup_op))

    active_fg = tokens.get("on-surface", "#e6e0e9") if bar_style in ("glass", "frosted", "translucent", "islands", "monochrome") else on_primary_c
    return {
        "bar_bg": rgba_css(bar_hex, bar_a),
        "bar_alpha": bar_a,
        "bar_border": rgba_css(bar_b_hex, bar_b_a),
        "widget_bg": rgba_css(w_hex, w_a),
        "widget_hover": rgba_css(wh_hex, wh_a),
        "widget_active": rgba_css(wa_hex, wa_a),
        "widget_active_fg": active_fg,
        "widget_border": rgba_css(wb_hex, wb_a),
        "popup_bg": rgba_css(pop_hex, pop_a),
        "popup_border": rgba_css(pop_b_hex, pop_b_a),
        "card_bg": rgba_css(card_hex, card_a),
        "card_border": rgba_css(card_b_hex, card_b_a),
        "pill_bg": rgba_css(pill_hex, pill_a),
        "pill_hover": rgba_css(pill_h_hex, pill_h_a),
        "pill_border": rgba_css(pill_b_hex, pill_b_a),
        "lock_bg": lock_hex,
        "dock_hex": dock_hex,
        "dock_alpha": max(0.35, min(0.96, bar_a if bar_style in ("glass", "frosted", "translucent", "islands") else surf_op)),
        "space_inactive_bg": rgba_compact(w_hex, min(1.0, w_a)),
        "space_inactive_border": rgba_compact(wb_hex, wb_a),
        "primary": primary,
        "on_primary": on_primary,
        "primary_c": primary_c,
        "on_primary_c": on_primary_c,
        "on_surface": tokens.get("on-surface", "#e6e0e9"),
        "outline": outline,
        "outline_var": outline_var,
    }

def build_sync_block(st: dict[str, object], qs: dict[str, str], bar_style: str) -> str:
    bar_h = parse_int(qs.get("barHeight"), 32, 24, 64)
    bar_floating = parse_bool(qs.get("barFloating"), False)
    bar_margin = parse_int(qs.get("barMargin"), 0, 0, 24)
    bar_radius = parse_int(qs.get("barRadius"), 0, 0, 32)
    widget_chrome = qs.get("barWidgetChrome", "ghost").strip().lower()
    if widget_chrome not in ("ghost", "pills", "underline", "grouped"):
        widget_chrome = "ghost"
    widget_radius = parse_int(qs.get("widgetRadius"), 4, 0, 24)
    popup_radius = parse_int(qs.get("popupRadius"), 16, 0, 32)
    font_scale = parse_float(qs.get("fontScale"), 1.0, 0.7, 1.6)
    font_weight = parse_int(qs.get("fontWeightValue"), 400, 300, 800)
    active_weight = min(600, max(500, font_weight + 100)) if font_weight <= 500 else font_weight
    font_pt = round(9.5 * font_scale, 2)

    inner_card_radius = max(4, min(8, popup_radius // 2)) if popup_radius > 0 else 0
    item_radius = max(4, min(10, popup_radius // 2)) if popup_radius > 0 else 0
    submenu_radius = max(4, popup_radius - 2) if popup_radius > 0 else 0
    folder_radius = max(popup_radius, 20)

    if bar_floating:
        panel_geom = (
            f"  margin: {bar_margin}px {bar_margin}px 0 {bar_margin}px;\n"
            f"  border: 1px solid {st['bar_border']};\n"
            f"  border-radius: {bar_radius}px;\n"
        )
    elif bar_radius > 0:
        panel_geom = (
            "  margin: 0;\n"
            "  border-bottom: 1px solid " + str(st["bar_border"]) + ";\n"
            f"  border-radius: 0 0 {bar_radius}px {bar_radius}px;\n"
        )
    else:
        panel_geom = (
            "  margin: 0;\n"
            f"  border-bottom: 1px solid {st['bar_border']};\n"
            "  border-radius: 0;\n"
        )

    btn_radius = "999px" if widget_chrome == "pills" else f"{widget_radius}px"
    if widget_chrome == "pills":
        btn_rest_bg = str(st["pill_bg"])
        btn_rest_border = f"1px solid {st['pill_border']}"
        btn_hover_bg = str(st["pill_hover"])
        btn_hover_border = f"1px solid rgba({hex_to_rgb(str(st['primary']))[0]}, {hex_to_rgb(str(st['primary']))[1]}, {hex_to_rgb(str(st['primary']))[2]}, 0.48)"
        btn_active_bg = str(st["widget_active"])
        btn_active_fg = str(st["widget_active_fg"])
        btn_active_border = f"1px solid {st['primary']}"
    elif widget_chrome == "grouped":
        btn_rest_bg = str(st["widget_bg"])
        btn_rest_border = f"1px solid {st['widget_border']}"
        btn_hover_bg = str(st["widget_hover"])
        btn_hover_border = f"1px solid {st['widget_border']}"
        btn_active_bg = str(st["widget_active"])
        btn_active_fg = str(st["widget_active_fg"])
        btn_active_border = f"1px solid rgba({hex_to_rgb(str(st['primary']))[0]}, {hex_to_rgb(str(st['primary']))[1]}, {hex_to_rgb(str(st['primary']))[2]}, 0.45)"
    elif widget_chrome == "underline":
        btn_rest_bg = "transparent"
        btn_rest_border = "1px solid transparent"
        btn_hover_bg = str(st["widget_hover"])
        btn_hover_border = "1px solid transparent"
        btn_active_bg = str(st["widget_active"])
        btn_active_fg = str(st["widget_active_fg"])
        btn_active_border = "1px solid transparent"
    else:  # ghost
        btn_rest_bg = "transparent"
        btn_rest_border = "1px solid transparent"
        btn_hover_bg = str(st["widget_hover"])
        btn_hover_border = f"1px solid {st['widget_border']}"
        btn_active_bg = str(st["widget_active"])
        btn_active_fg = str(st["widget_active_fg"])
        btn_active_border = f"1px solid rgba({hex_to_rgb(str(st['primary']))[0]}, {hex_to_rgb(str(st['primary']))[1]}, {hex_to_rgb(str(st['primary']))[2]}, 0.45)"

    underline_extra = ""
    if widget_chrome == "underline":
        underline_extra = f"""
#panel .panel-button,
stage #panel .panel-button.clock-display {{
  border-bottom: 2px solid transparent !important;
}}

#panel .panel-button:hover,
#panel .panel-button:focus,
stage #panel .panel-button.clock-display:hover,
stage #panel .panel-button.clock-display:focus {{
  border-bottom: 2px solid {st['outline']} !important;
}}

#panel .panel-button:active,
#panel .panel-button:checked,
stage #panel .panel-button.clock-display:active,
stage #panel .panel-button.clock-display:checked {{
  border-bottom: 2px solid {st['primary']} !important;
}}
"""

    return f"""{SYNC_START}
/* generated from settings.conf: barStyle={bar_style} barHeight={bar_h} barFloating={str(bar_floating).lower()} widgetChrome={widget_chrome} */
#panel {{
  background-color: {st['bar_bg']};
  height: {bar_h}px;
  font-size: {font_pt}pt;
  font-weight: {font_weight};
{panel_geom}}}

#panel:overview,
#panel.unlock-screen,
#panel.login-screen,
#panel.lock-screen {{
  background-color: transparent;
  border: none;
  border-radius: 0;
  margin: 0;
}}

#panel .panel-button {{
  background-color: {btn_rest_bg};
  border: {btn_rest_border};
  border-radius: {btn_radius};
  font-weight: {font_weight};
  box-shadow: none;
}}

#panel .panel-button:hover,
#panel .panel-button:focus {{
  background-color: {btn_hover_bg};
  border: {btn_hover_border};
  box-shadow: none;
}}

#panel .panel-button:active,
#panel .panel-button:checked,
#panel .panel-button:active:hover,
#panel .panel-button:checked:hover {{
  background-color: {btn_active_bg};
  color: {btn_active_fg};
  border: {btn_active_border};
  font-weight: {active_weight};
  box-shadow: none;
}}

stage #panel .panel-button.clock-display,
stage #panel:overview .panel-button.clock-display,
stage #panel.unlock-screen .panel-button.clock-display,
stage #panel.login-screen .panel-button.clock-display,
stage #panel.lock-screen .panel-button.clock-display {{
  background: {btn_rest_bg} !important;
  background-color: {btn_rest_bg} !important;
  border: {btn_rest_border} !important;
  border-radius: {btn_radius};
  font-weight: {active_weight};
  box-shadow: none !important;
}}

stage #panel .panel-button.clock-display:hover,
stage #panel .panel-button.clock-display:focus,
stage #panel:overview .panel-button.clock-display:hover,
stage #panel:overview .panel-button.clock-display:focus,
stage #panel.unlock-screen .panel-button.clock-display:hover,
stage #panel.unlock-screen .panel-button.clock-display:focus,
stage #panel.login-screen .panel-button.clock-display:hover,
stage #panel.login-screen .panel-button.clock-display:focus,
stage #panel.lock-screen .panel-button.clock-display:hover,
stage #panel.lock-screen .panel-button.clock-display:focus {{
  background: {btn_hover_bg} !important;
  background-color: {btn_hover_bg} !important;
  border: {btn_hover_border} !important;
  box-shadow: none !important;
}}

stage #panel .panel-button.clock-display:active,
stage #panel .panel-button.clock-display:checked,
stage #panel .panel-button.clock-display:active:hover,
stage #panel .panel-button.clock-display:checked:hover,
stage #panel:overview .panel-button.clock-display:active,
stage #panel:overview .panel-button.clock-display:checked,
stage #panel.unlock-screen .panel-button.clock-display:active,
stage #panel.unlock-screen .panel-button.clock-display:checked,
stage #panel.login-screen .panel-button.clock-display:active,
stage #panel.login-screen .panel-button.clock-display:checked,
stage #panel.lock-screen .panel-button.clock-display:active,
stage #panel.lock-screen .panel-button.clock-display:checked {{
  background: {btn_active_bg} !important;
  background-color: {btn_active_bg} !important;
  color: {btn_active_fg} !important;
  border: {btn_active_border} !important;
  box-shadow: none !important;
}}
{underline_extra}
.popup-menu-content,
.candidate-popup-content,
.notification-banner,
.search-section-content,
.screenshot-ui-panel,
.switcher-list,
.modal-dialog,
.end-session-dialog,
.run-dialog,
.prompt-dialog,
#dash .dash-background {{
  background-color: {st['popup_bg']};
  border-color: {st['popup_border']};
  border-radius: {popup_radius}px;
}}

.datemenu-popover,
.quick-settings {{
  border-radius: {popup_radius}px;
}}

.popup-menu-item {{
  border-radius: {item_radius}px;
}}

.popup-menu-item:checked {{
  border-radius: {item_radius}px {item_radius}px 0 0 !important;
}}

.popup-sub-menu {{
  border-radius: 0 0 {item_radius}px {item_radius}px;
}}

.quick-toggle-menu {{
  background-color: {st['popup_bg']};
  border-color: {st['popup_border']};
  border-radius: {submenu_radius}px;
}}

.calendar,
.datemenu-today-button,
.events-button,
.world-clocks-button,
.weather-button,
.message {{
  background-color: {st['card_bg']};
  border: 1px solid {st['card_border']} !important;
  border-radius: {inner_card_radius}px;
}}

.osd-window,
.workspace-switcher,
.resize-popup {{
  background-color: {st['popup_bg']};
  border-color: {st['popup_border']};
  border-radius: 999px;
}}

.app-folder-dialog {{
  background-color: {st['popup_bg']};
  border-color: {st['popup_border']};
  border-radius: {folder_radius}px;
}}

#lockDialogGroup {{
  background-color: {st['lock_bg']};
}}
{SYNC_END}
"""

def replace_sync_block(css_text: str, block: str) -> str:
    pattern = re.compile(re.escape(SYNC_START) + r".*?" + re.escape(SYNC_END) + r"\n?", re.DOTALL)
    if pattern.search(css_text):
        return pattern.sub(block, css_text, count=1)
    sep = "" if css_text.endswith("\n\n") else ("\n" if css_text.endswith("\n") else "\n\n")
    return css_text + sep + block

lock_fd = open_lock()
if lock_fd is None:
    print("gnome-theme-reload: unable to open lock file safely", file=sys.stderr)
    sys.exit(0)

try:
    fcntl.flock(lock_fd, fcntl.LOCK_EX)
    try:
        qs = read_quickshell_conf(settings_conf)
        solid_color_active = bool(qs.get("currentColor", "").strip())

        wp_path: pathlib.Path | None = None
        if not solid_color_active:
            if curr_static.exists():
                resolved = curr_static.resolve()
                if resolved.is_file():
                    wp_path = resolved
            if wp_path is None and saved_wp.is_file():
                for line in saved_wp.read_text(encoding="utf-8", errors="ignore").splitlines():
                    if line.startswith("current="):
                        cand = pathlib.Path(line.split("=", 1)[1].strip())
                        if cand.is_file():
                            wp_path = cand.resolve()
                            break

        css_text = shell_css.read_text(encoding="utf-8", errors="ignore") if shell_css.is_file() else ""
        tokens = load_tokens(css_text)
        is_light = detect_is_light(css_text, qs)

        valid_styles = {"solid", "glass", "frosted", "translucent", "tinted", "outlined", "oled", "monochrome", "islands"}
        bar_style = qs.get("barStyle", "solid").strip().lower()
        if bar_style not in valid_styles:
            bar_style = "solid"

        if wp_path is not None:
            wp_uri_gv = gv_str(wp_path.as_uri())
            dconf_write_if_changed("/org/gnome/desktop/background/picture-uri", wp_uri_gv)
            dconf_write_if_changed("/org/gnome/desktop/background/picture-uri-dark", wp_uri_gv)
            dconf_write_if_changed("/org/gnome/desktop/screensaver/picture-uri", wp_uri_gv)

        st = resolve_style_palette(tokens, bar_style, is_light, qs)

        if shell_css.is_file() and tokens:
            block = build_sync_block(st, qs, bar_style)
            new_css = replace_sync_block(css_text, block)
            if new_css != css_text:
                atomic_write(shell_css, new_css, 0o644)

        if tokens:
            bar_h = parse_int(qs.get("barHeight"), 32, 24, 64)
            bar_floating = parse_bool(qs.get("barFloating"), False)
            bar_radius = parse_int(qs.get("barRadius"), 0, 0, 32)
            widget_chrome = qs.get("barWidgetChrome", "ghost").strip().lower()
            widget_radius = parse_int(qs.get("widgetRadius"), 4, 0, 24)
            popup_radius = parse_int(qs.get("popupRadius"), 16, 0, 32)
            screen_corner_radius = parse_int(qs.get("screenCornerRadius"), 16, 0, 32)
            font_scale = parse_float(qs.get("fontScale"), 1.0, 0.7, 1.6)
            font_weight = parse_int(qs.get("fontWeightValue"), 400, 300, 800)

            blur_panel = bar_style in ("glass", "frosted", "translucent", "islands")
            if bar_floating:
                panel_rounded_corners = 0 if bar_radius > 0 else 3
                panel_corner_radius = bar_radius
            else:
                panel_rounded_corners = 2 if bar_radius > 0 else 3
                panel_corner_radius = bar_radius

            submenu_radius = max(4, popup_radius - 2) if popup_radius > 0 else 0
            sb_radius = 12 if widget_chrome == "pills" else widget_radius
            sb_font_size = max(8, min(12, round(9.5 * font_scale)))
            sb_active_weight = str(max(500, font_weight) if font_weight <= 500 else font_weight)
            sb_pad_v = max(1, min(4, (bar_h - 24) // 4))

            primary = str(st["primary"])
            on_primary = str(st["on_primary"])
            on_surf = str(st["on_surface"])
            outline = str(st["outline"])
            outline_var = str(st["outline_var"])

            # color-scheme is owned by gtk-themes-reload.zsh to avoid racing concurrent writes
            writes = {
                "/org/gnome/desktop/interface/accent-color": gv_str(closest_accent(primary)),
                "/org/gnome/shell/extensions/just-perfection/panel-size": str(bar_h),
                "/org/gnome/shell/extensions/blur-my-shell/panel/override-background": "false",
                "/org/gnome/shell/extensions/blur-my-shell/panel/blur": "true" if blur_panel else "false",
                "/org/gnome/shell/extensions/blur-my-shell/panel/corner-radius": str(panel_corner_radius),
                "/org/gnome/shell/extensions/blur-my-shell/panel/rounded-corners": str(panel_rounded_corners),
                "/org/gnome/shell/extensions/blur-my-shell/popup/override-background": "false",
                "/org/gnome/shell/extensions/blur-my-shell/popup/preserve-shell-theme": "true",
                "/org/gnome/shell/extensions/blur-my-shell/popup/corner-radius": str(popup_radius),
                "/org/gnome/shell/extensions/blur-my-shell/popup/menu-corner-radius": str(popup_radius),
                "/org/gnome/shell/extensions/blur-my-shell/popup/candidate-corner-radius": str(popup_radius),
                "/org/gnome/shell/extensions/blur-my-shell/popup/quick-settings-corner-radius": str(popup_radius),
                "/org/gnome/shell/extensions/blur-my-shell/popup/screenshot-corner-radius": str(popup_radius),
                "/org/gnome/shell/extensions/blur-my-shell/popup/calendar-corner-radius": str(popup_radius),
                "/org/gnome/shell/extensions/blur-my-shell/popup/notification-corner-radius": str(popup_radius),
                "/org/gnome/shell/extensions/blur-my-shell/popup/dialog-corner-radius": str(popup_radius),
                "/org/gnome/shell/extensions/blur-my-shell/popup/submenu-corner-radius": str(submenu_radius),
                "/org/gnome/shell/extensions/blur-my-shell/popup/osd-window-corner-radius": "999",
                "/org/gnome/shell/extensions/blur-my-shell/popup/osd-corner-radius": "999",
                "/org/gnome/shell/extensions/blur-my-shell/popup/resize-popup-corner-radius": "999",
                "/org/gnome/shell/extensions/blur-my-shell/dash-to-dock/override-background": "false",
                "/org/gnome/shell/extensions/dash-to-dock/custom-background-color": "true",
                "/org/gnome/shell/extensions/dash-to-dock/background-color": gv_str(str(st["dock_hex"])),
                "/org/gnome/shell/extensions/dash-to-dock/background-opacity": f"{float(st['dock_alpha']):.2f}",
                "/org/gnome/shell/extensions/dash-to-dock/custom-theme-running-dots-color": gv_str(primary),
                "/org/gnome/shell/extensions/dash-to-dock/custom-theme-running-dots-border-color": gv_str(on_primary),
                "/org/gnome/shell/extensions/space-bar/appearance/active-workspace-background-color": gv_str(rgba_compact(primary, 0.95)),
                "/org/gnome/shell/extensions/space-bar/appearance/active-workspace-text-color": gv_str(rgba_compact(on_primary, 1.0)),
                "/org/gnome/shell/extensions/space-bar/appearance/active-workspace-border-color": gv_str(rgba_compact(primary, 1.0)),
                "/org/gnome/shell/extensions/space-bar/appearance/active-workspace-border-radius": str(sb_radius),
                "/org/gnome/shell/extensions/space-bar/appearance/active-workspace-font-size": str(sb_font_size),
                "/org/gnome/shell/extensions/space-bar/appearance/active-workspace-font-size-active": "true",
                "/org/gnome/shell/extensions/space-bar/appearance/active-workspace-font-weight": gv_str(sb_active_weight),
                "/org/gnome/shell/extensions/space-bar/appearance/active-workspace-padding-h": "8",
                "/org/gnome/shell/extensions/space-bar/appearance/active-workspace-padding-v": str(sb_pad_v),
                "/org/gnome/shell/extensions/space-bar/appearance/inactive-workspace-background-color": gv_str(str(st["space_inactive_bg"])),
                "/org/gnome/shell/extensions/space-bar/appearance/inactive-workspace-text-color": gv_str(rgba_compact(on_surf, 0.92)),
                "/org/gnome/shell/extensions/space-bar/appearance/inactive-workspace-border-color": gv_str(str(st["space_inactive_border"])),
                "/org/gnome/shell/extensions/space-bar/appearance/inactive-workspace-border-radius": str(sb_radius),
                "/org/gnome/shell/extensions/space-bar/appearance/inactive-workspace-font-size": str(sb_font_size),
                "/org/gnome/shell/extensions/space-bar/appearance/inactive-workspace-font-size-active": "true",
                "/org/gnome/shell/extensions/space-bar/appearance/inactive-workspace-font-weight": gv_str(str(font_weight)),
                "/org/gnome/shell/extensions/space-bar/appearance/inactive-workspace-font-weight-active": "true",
                "/org/gnome/shell/extensions/space-bar/appearance/inactive-workspace-padding-h": "7",
                "/org/gnome/shell/extensions/space-bar/appearance/inactive-workspace-padding-v": str(sb_pad_v),
                "/org/gnome/shell/extensions/space-bar/appearance/empty-workspace-background-color": gv_str("rgba(0,0,0,0)"),
                "/org/gnome/shell/extensions/space-bar/appearance/empty-workspace-text-color": gv_str(rgba_compact(outline, 0.65)),
                "/org/gnome/shell/extensions/space-bar/appearance/empty-workspace-border-radius": str(sb_radius),
                "/org/gnome/shell/extensions/space-bar/appearance/empty-workspace-font-size": str(sb_font_size),
                "/org/gnome/shell/extensions/space-bar/appearance/empty-workspace-font-size-active": "true",
                "/org/gnome/shell/extensions/space-bar/appearance/empty-workspace-font-weight": gv_str(str(font_weight)),
                "/org/gnome/shell/extensions/space-bar/appearance/empty-workspace-font-weight-active": "true",
                "/org/gnome/shell/extensions/space-bar/appearance/empty-workspace-padding-h": "7",
                "/org/gnome/shell/extensions/space-bar/appearance/empty-workspace-padding-v": str(sb_pad_v),
                "/org/gnome/shell/extensions/space-bar/appearance/workspace-margin": "2",
                "/org/gnome/shell/extensions/space-bar/appearance/workspaces-bar-padding": "4",
            }
            for k, v in writes.items():
                dconf_write_if_changed(k, v)

            rwc_key = "/org/gnome/shell/extensions/rounded-window-corners-reborn/global-rounded-corner-settings"
            cur_rwc = dconf_read(rwc_key)
            if cur_rwc:
                new_rwc = cur_rwc
                if "'borderRadius'" in new_rwc:
                    new_rwc = re.sub(
                        r"('borderRadius'\s*:\s*<uint32\s+)\d+(>)",
                        rf"\g<1>{screen_corner_radius}\g<2>",
                        new_rwc,
                        count=1,
                    )
                if "'borderColor'" in new_rwc:
                    r, g, b = (round(c / 255.0, 3) for c in hex_to_rgb(outline_var))
                    new_rwc = re.sub(
                        r"('borderColor'\s*:\s*<\[)[^\]]*(\]>)",
                        rf"\g<1>{r}, {g}, {b}, 0.85\g<2>",
                        new_rwc,
                        count=1,
                    )
                if new_rwc != cur_rwc:
                    dconf_write_if_changed(rwc_key, new_rwc)

        if shell_css.is_file() and gnome_shell_running():
            subprocess.run(["dconf", "write", "/org/gnome/shell/extensions/user-theme/name", "''"], capture_output=True)
            time.sleep(0.08)
            subprocess.run(["dconf", "write", "/org/gnome/shell/extensions/user-theme/name", "'Matugen'"], capture_output=True)
    finally:
        fcntl.flock(lock_fd, fcntl.LOCK_UN)
finally:
    os.close(lock_fd)
PY
