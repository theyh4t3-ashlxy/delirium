#!/usr/bin/env zsh
# gnome-theme-reload.zsh - sync gnome wallpaper, accent, extension colors, and user-theme

if [[ ! -f /.flatpak-info ]] && [[ "${DBUS_SESSION_BUS_ADDRESS:-}" == *"/run/flatpak/bus"* || -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
    _host_bus="${XDG_RUNTIME_DIR:-/run/user/$UID}/bus"
    [[ -S "$_host_bus" ]] && export DBUS_SESSION_BUS_ADDRESS="unix:path=$_host_bus"
fi

(( $+commands[python3] && $+commands[dconf] )) || exit 0

python3 - <<'PY'
import colorsys
import fcntl
import os
import pathlib
import re
import subprocess
import sys
import time

home = pathlib.Path.home()
xdg_runtime = pathlib.Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp"))
shell_css = home / ".local/share/themes/Matugen/gnome-shell/gnome-shell.css"
palette_css = home / ".config/quickshell/palette.css"
saved_wp = home / ".local/state/quickshell/saved_wp"
curr_static = home / ".curr_wall_static.jpg"
lock_path = xdg_runtime / "matugen-gnome-sync.lock"

def gv_str(s: str) -> str:
    return "'" + s.replace("\\", "\\\\").replace("'", "\\'") + "'"

def hex_to_rgb(h: str) -> tuple[int, int, int]:
    h = h.lstrip("#")
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)

def rgba_str(h: str, alpha: float = 1.0) -> str:
    r, g, b = hex_to_rgb(h)
    return f"rgba({r},{g},{b},{alpha:.2f})" if alpha < 1.0 else f"rgb({r},{g},{b})"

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

def dconf_write(key: str, val: str) -> None:
    r = subprocess.run(["dconf", "write", key, val], capture_output=True, text=True)
    if r.returncode != 0 and r.stderr.strip():
        print(f"gnome-theme-reload: dconf write {key} failed: {r.stderr.strip()}", file=sys.stderr)

def load_tokens() -> dict[str, str]:
    # prefer tokens embedded directly in gnome-shell.css to avoid racing sibling palette.css
    if shell_css.is_file():
        text = shell_css.read_text(encoding="utf-8", errors="ignore")
        m = re.search(r"/\*\s*tokens:\s*([^*]+)\*/", text)
        if m:
            toks = dict(re.findall(r"([a-z0-9-]+)=(#[0-9a-fA-F]{6})", m.group(1)))
            if toks:
                return toks
    if palette_css.is_file():
        css = palette_css.read_text(encoding="utf-8", errors="ignore")
        return dict(re.findall(r"--([a-z0-9-]+)\s*:\s*(#[0-9a-fA-F]{6})", css))
    return {}

wp_path: pathlib.Path | None = None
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

tokens = load_tokens()

with open(lock_path, "a+") as lf:
    fcntl.flock(lf.fileno(), fcntl.LOCK_EX)
    try:
        if wp_path is not None:
            # as_uri() percent-encodes spaces, '#', '%', etc. and gv_str escapes single quotes
            wp_uri_gv = gv_str(wp_path.as_uri())
            dconf_write("/org/gnome/desktop/background/picture-uri", wp_uri_gv)
            dconf_write("/org/gnome/desktop/background/picture-uri-dark", wp_uri_gv)
            dconf_write("/org/gnome/desktop/screensaver/picture-uri", wp_uri_gv)

        if tokens:
            primary = tokens.get("primary", "#d0bcfe")
            on_primary = tokens.get("on-primary", "#36265d")
            surf_high = tokens.get("surface-container-high", "#2b292f")
            on_surf = tokens.get("on-surface", "#e6e0e9")
            outline = tokens.get("outline", "#948f99")
            outline_var = tokens.get("outline-variant", "#49454e")

            # color-scheme is owned by gtk-themes-reload.zsh to avoid racing concurrent writes
            writes = {
                "/org/gnome/desktop/interface/accent-color": gv_str(closest_accent(primary)),
                "/org/gnome/shell/extensions/space-bar/appearance/active-workspace-background-color": gv_str(rgba_str(primary, 0.95)),
                "/org/gnome/shell/extensions/space-bar/appearance/active-workspace-text-color": gv_str(rgba_str(on_primary, 1.0)),
                "/org/gnome/shell/extensions/space-bar/appearance/active-workspace-border-color": gv_str(rgba_str(primary, 1.0)),
                "/org/gnome/shell/extensions/space-bar/appearance/inactive-workspace-background-color": gv_str(rgba_str(surf_high, 0.70)),
                "/org/gnome/shell/extensions/space-bar/appearance/inactive-workspace-text-color": gv_str(rgba_str(on_surf, 0.92)),
                "/org/gnome/shell/extensions/space-bar/appearance/inactive-workspace-border-color": gv_str(rgba_str(outline_var, 0.45)),
                "/org/gnome/shell/extensions/space-bar/appearance/empty-workspace-background-color": gv_str("rgba(0,0,0,0)"),
                "/org/gnome/shell/extensions/space-bar/appearance/empty-workspace-text-color": gv_str(rgba_str(outline, 0.65)),
                "/org/gnome/shell/extensions/dash-to-dock/custom-theme-running-dots-color": gv_str(primary),
                "/org/gnome/shell/extensions/dash-to-dock/custom-theme-running-dots-border-color": gv_str(on_primary),
            }
            for k, v in writes.items():
                dconf_write(k, v)

            # patch only borderColor in existing rounded-window-corners-reborn dict
            rwc_key = "/org/gnome/shell/extensions/rounded-window-corners-reborn/global-rounded-corner-settings"
            cur_rwc = dconf_read(rwc_key)
            if cur_rwc and "'borderColor':" in cur_rwc:
                r, g, b = (round(c / 255.0, 3) for c in hex_to_rgb(outline_var))
                new_rwc, count = re.subn(
                    r"('borderColor'\s*:\s*<\[)[^\]]*(\]>)",
                    rf"\g<1>{r}, {g}, {b}, 0.85\g<2>",
                    cur_rwc,
                    count=1,
                )
                if count == 1 and new_rwc != cur_rwc:
                    dconf_write(rwc_key, new_rwc)

        if shell_css.is_file():
            dconf_write("/org/gnome/shell/extensions/user-theme/name", "''")
            time.sleep(0.08)
            dconf_write("/org/gnome/shell/extensions/user-theme/name", "'Matugen'")
    finally:
        fcntl.flock(lf.fileno(), fcntl.LOCK_UN)
PY
