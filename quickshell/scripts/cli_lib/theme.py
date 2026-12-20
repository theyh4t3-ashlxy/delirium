from __future__ import annotations

import json
import os
import re
from pathlib import Path
from typing import Dict, List, Optional

from _cli_ui import (
    in_kitty as _ui_in_kitty,
    render_kitty_image as _ui_render_kitty_image,
    term_size,
)

from .core import (
    CONFIG_DIR,
    HOME,
    S,
    _dconf_read,
    _get_ptyxis_palette,
    _read_settings_conf,
    desktop_env_name,
    render_box,
)


def collect_theme() -> dict:
    cfg = _read_settings_conf()
    mode = cfg.get("matugenMode", "dark")
    scheme = cfg.get("matugenScheme", "scheme-tonal-spot")

    curr_wall = HOME / ".curr_wall"
    wp_broken = curr_wall.is_symlink() and not curr_wall.exists()
    wp_exists = curr_wall.exists()
    if wp_broken:
        wp_target = f"{os.readlink(curr_wall)} (broken symlink)"
    elif wp_exists:
        wp_target = str(curr_wall.resolve())
    else:
        wp_target = cfg.get("currentWallpaper", "unknown")

    tokens: Dict[str, str] = {}
    zsh_matugen = CONFIG_DIR / "zsh" / "matugen.zsh"
    if zsh_matugen.exists():
        for ln in zsh_matugen.read_text(encoding="utf-8", errors="ignore").splitlines():
            m = re.match(r'^typeset -g (MATUGEN_\w+)="([^"]+)"', ln.strip())
            if m:
                tokens[m.group(1)] = m.group(2)

    kitty_ansi: Dict[str, str] = {}
    kitty_colors = CONFIG_DIR / "kitty" / "colors.conf"
    if kitty_colors.exists():
        kc = kitty_colors.read_text(encoding="utf-8", errors="ignore")
        for m in re.finditer(r"^(color\d+|foreground|background)\s+(#[0-9a-fA-F]{6})\b", kc, re.M):
            kitty_ansi[m.group(1)] = m.group(2)

    ptyxis_pal_file = HOME / ".local" / "share" / "org.gnome.Ptyxis" / "palettes" / "matugen.palette"
    return {
        "desktop": desktop_env_name(),
        "mode": mode,
        "scheme": scheme,
        "wallpaper": wp_target,
        "wallpaper_broken": wp_broken,
        "gnome_theme": _dconf_read("/org/gnome/shell/extensions/user-theme/name"),
        "gnome_accent": _dconf_read("/org/gnome/desktop/interface/accent-color"),
        "ptyxis_palette": _get_ptyxis_palette(),
        "ptyxis_palette_exists": ptyxis_pal_file.exists(),
        "tokens": tokens,
        "kitty_ansi": kitty_ansi,
    }


def build_theme_lines(th: dict, compact: bool = False) -> List[str]:
    wp_disp = f"{S.red}{th['wallpaper']}{S.reset}" if th["wallpaper_broken"] else th["wallpaper"]
    lines = [
        f" {S.dim}├─{S.reset} {S.bold}{'mode / scheme:':<15}{S.reset} {S.blue}{th['mode']}{S.reset} {S.dim}·{S.reset} {S.magenta}{th['scheme']}{S.reset}",
        f" {S.dim}├─{S.reset} {S.bold}{'wallpaper:':<15}{S.reset} {wp_disp}",
    ]
    if th.get("ptyxis_palette") or th.get("gnome_theme"):
        gt = th.get("gnome_theme") or "default"
        ga = th.get("gnome_accent") or "default"
        pp = th.get("ptyxis_palette") or "unset"
        lines.append(
            f" {S.dim}├─{S.reset} {S.bold}{'gnome / ptyxis:':<15}{S.reset} "
            f"shell={S.cyan}{gt}{S.reset} · accent={S.magenta}{ga}{S.reset} · ptyxis={S.green if pp == 'matugen' else S.yellow}{pp}{S.reset}"
        )

    tokens = th["tokens"]
    if tokens:
        pairs = [
            ("primary", tokens.get("MATUGEN_PRIMARY", "")),
            ("secondary", tokens.get("MATUGEN_SECONDARY", "")),
            ("tertiary", tokens.get("MATUGEN_TERTIARY", "")),
            ("surface", tokens.get("MATUGEN_SURFACE", "")),
            ("on_surface", tokens.get("MATUGEN_ON_SURFACE", "")),
            ("outline", tokens.get("MATUGEN_OUTLINE", "")),
            ("error", tokens.get("MATUGEN_ERROR", "")),
        ]
        swatches = []
        for lbl, hx in pairs:
            if len(hx) == 7 and hx.startswith("#"):
                swatch = f"{S.bg_hex(hx)}  {S.reset} " if S.enabled else ""
                swatches.append(f"{swatch}{lbl} {S.dim}{hx}{S.reset}")
        per_row = 2 if compact else 4
        for idx in range(0, len(swatches), per_row):
            chunk = "  ".join(swatches[idx:idx + per_row])
            if idx == 0:
                lines.append(f" {S.dim}├─{S.reset} {S.bold}{'tokens:':<15}{S.reset} {chunk}")
            else:
                lines.append(f" {S.dim}│ {S.reset} {'':<15} {chunk}")
    elif th["kitty_ansi"]:
        fg = th["kitty_ansi"].get("foreground", "")
        bg = th["kitty_ansi"].get("background", "")
        if fg or bg:
            sw_fg = f"{S.bg_hex(fg)}  {S.reset} " if (S.enabled and fg) else ""
            sw_bg = f"{S.bg_hex(bg)}  {S.reset} " if (S.enabled and bg) else ""
            lines.append(
                f" {S.dim}├─{S.reset} {S.bold}{'kitty fg/bg:':<15}{S.reset} "
                f"{sw_fg}fg={S.dim}{fg}{S.reset}  {sw_bg}bg={S.dim}{bg}{S.reset}"
            )

    if S.enabled:
        block = "  " if compact else "   "
        row0 = "".join(f"{S.bg_ansi(i)}{block}{S.reset}" for i in range(8))
        row1 = "".join(f"{S.bg_ansi(i)}{block}{S.reset}" for i in range(8, 16))
        lines.append(f" {S.dim}├─{S.reset} {S.bold}{'ansi 0..7:':<15}{S.reset} {row0}")
        lines.append(f" {S.dim}└─{S.reset} {S.bold}{'ansi 8..15:':<15}{S.reset} {row1}")
    else:
        lines.append(f" {S.dim}└─{S.reset} {'ansi palette:':<15} (color output disabled)")
    return lines


def _active_theme_preview(th: dict) -> Optional[Path]:
    static_img = HOME / ".curr_wall_static.jpg"
    if static_img.exists() and static_img.is_file():
        return static_img
    cur_link = HOME / ".curr_wall"
    if cur_link.exists():
        cand = cur_link.resolve()
    elif not th.get("wallpaper_broken"):
        wp = str(th.get("wallpaper", ""))
        cand = Path(wp) if Path(wp).is_absolute() else Path("/nonexistent")
    else:
        return None
    if cand.exists() and cand.is_file() and cand.suffix.lower() in (".png", ".jpg", ".jpeg", ".webp", ".gif", ".avif", ".bmp"):
        return cand
    return None


def show_theme(as_json: bool = False, show_img: bool = True):
    th = collect_theme()
    if as_json:
        print(json.dumps(th, indent=2))
        return
    cols, _ = term_size()
    w = min(cols, 96)
    title = f"{S.magenta}{S.bold}󰏘 active palette & matugen state{S.reset}"
    print("\n".join(render_box(build_theme_lines(th, compact=w < 74), width=w, title=title, border_color=S.magenta)))
    if show_img and _ui_in_kitty():
        p_img = _active_theme_preview(th)
        if p_img:
            print("")
            _ui_render_kitty_image(p_img, max_w=420, max_h=210, align="left")
