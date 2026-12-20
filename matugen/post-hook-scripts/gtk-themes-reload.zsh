#!/usr/bin/env zsh
# gtk-themes-reload.zsh - sync gtk3/4 settings, fonts, icons, cursors, and dconf color-scheme

if [[ ! -f /.flatpak-info ]] && [[ "${DBUS_SESSION_BUS_ADDRESS:-}" == *"/run/flatpak/bus"* || -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
    _host_bus="${XDG_RUNTIME_DIR:-/run/user/$UID}/bus"
    [[ -S "$_host_bus" ]] && export DBUS_SESSION_BUS_ADDRESS="unix:path=$_host_bus"
fi

(( $+commands[python3] )) || { print -u2 "gtk-themes-reload: python3 not found"; exit 0 }

python3 - <<'PY'
import configparser
import fcntl
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import time

home = pathlib.Path.home()
xdg_state = pathlib.Path(os.environ.get("XDG_STATE_HOME", home / ".local/state"))
xdg_runtime = pathlib.Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp"))
settings_conf = xdg_state / "quickshell/settings.conf"
gtk3_dir = home / ".config/gtk-3.0"
gtk4_dir = home / ".config/gtk-4.0"
gtk3_matugen = gtk3_dir / "matugen.css"
lock_path = xdg_runtime / "matugen-gnome-sync.lock"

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

def ensure_import_css(path: pathlib.Path) -> None:
    expected = '@import url("matugen.css");\n'
    if path.exists():
        try:
            text = path.read_text(encoding="utf-8", errors="ignore")
            if '@import url("matugen.css");' in text or "@import url('matugen.css');" in text:
                return
        except OSError:
            pass
    atomic_write(path, expected, 0o644)

def update_ini(path: pathlib.Path, updates: dict[str, str], drop_keys: set[str], drop_pairs: set[tuple[str, str]]) -> None:
    cp = configparser.ConfigParser(interpolation=None)
    cp.optionxform = str
    if path.is_file():
        try:
            cp.read(path, encoding="utf-8")
        except configparser.Error:
            cp = configparser.ConfigParser(interpolation=None)
            cp.optionxform = str
    if not cp.has_section("Settings"):
        cp.add_section("Settings")
    for k in drop_keys:
        cp.remove_option("Settings", k)
    for k, bad_val in drop_pairs:
        if cp.get("Settings", k, fallback=None) == bad_val:
            cp.remove_option("Settings", k)
    for k, v in updates.items():
        cp.set("Settings", k, v)
    lines = []
    for sec in cp.sections():
        lines.append(f"[{sec}]")
        for k, v in cp.items(sec):
            lines.append(f"{k}={v}")
        lines.append("")
    atomic_write(path, "\n".join(lines).rstrip() + "\n", 0o644)

def gv_str(s: str) -> str:
    return "'" + s.replace("\\", "\\\\").replace("'", "\\'") + "'"

qs = read_quickshell_conf(settings_conf)

# start from matugenMode in quickshell state, then trust freshly written gtk3 matugen.css if present
mode = qs.get("matugenMode", "dark").lower()
if mode not in ("light", "dark"):
    mode = "dark"

if gtk3_matugen.is_file():
    css = gtk3_matugen.read_text(encoding="utf-8", errors="ignore")
    m = re.search(r"^\s*@define-color\s+window_bg_color\s+#([0-9a-fA-F]{6})", css, re.MULTILINE)
    if m:
        hx = m.group(1)
        r, g, b = int(hx[0:2], 16), int(hx[2:4], 16), int(hx[4:6], 16)
        lum = (r * 299 + g * 587 + b * 114) / 1000.0
        mode = "light" if lum > 128.0 else "dark"

if mode == "light":
    target_scheme, pulse_scheme = "prefer-light", "prefer-dark"
    target_theme, dark_bool = "adw-gtk3", "false"
else:
    target_scheme, pulse_scheme = "prefer-dark", "prefer-light"
    target_theme, dark_bool = "adw-gtk3-dark", "true"

font_family = qs.get("fontFamily", "").strip() or "Google Sans Flex"
font_name = f"{font_family} 10"
cursor_theme = qs.get("cursorTheme", "").strip() or "Windows-Aero"

icon_theme = "MoreWaita" if (
    pathlib.Path("/run/current-system/sw/share/icons/MoreWaita").exists()
    or (home / ".local/share/icons/MoreWaita").exists()
) else "Adwaita"

gtk3_dir.mkdir(parents=True, exist_ok=True)
gtk4_dir.mkdir(parents=True, exist_ok=True)
ensure_import_css(gtk3_dir / "gtk.css")
ensure_import_css(gtk4_dir / "gtk.css")
ensure_import_css(gtk4_dir / "gtk-dark.css")

deprecated_gtk3 = {
    "gtk-toolbar-style",
    "gtk-toolbar-icon-size",
    "gtk-button-images",
    "gtk-menu-images",
}
update_ini(
    gtk3_dir / "settings.ini",
    {
        "gtk-theme-name": target_theme,
        "gtk-application-prefer-dark-theme": dark_bool,
        "gtk-icon-theme-name": icon_theme,
        "gtk-font-name": font_name,
        "gtk-cursor-theme-name": cursor_theme,
    },
    deprecated_gtk3,
    {("gtk-modules", "colorreload-gtk-module")},
)
update_ini(
    gtk4_dir / "settings.ini",
    {
        "gtk-icon-theme-name": icon_theme,
        "gtk-font-name": font_name,
        "gtk-cursor-theme-name": cursor_theme,
    },
    {"gtk-application-prefer-dark-theme", "gtk-theme-name"},
    {("gtk-modules", "colorreload-gtk-module")},
)

dconf = shutil.which("dconf")
gsettings = shutil.which("gsettings")
if not dconf and not gsettings:
    sys.exit(0)

def dconf_read(key: str) -> str:
    r = subprocess.run([dconf, "read", key], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else ""

def dconf_write(key: str, val: str) -> None:
    r = subprocess.run([dconf, "write", key, val], capture_output=True, text=True)
    if r.returncode != 0 and r.stderr.strip():
        print(f"gtk-themes-reload: dconf write {key} failed: {r.stderr.strip()}", file=sys.stderr)

def gsettings_set(schema: str, key: str, val: str) -> None:
    r = subprocess.run([gsettings, "set", schema, key, val], capture_output=True, text=True)
    if r.returncode != 0 and r.stderr.strip():
        print(f"gtk-themes-reload: gsettings set {key} failed: {r.stderr.strip()}", file=sys.stderr)

with open(lock_path, "a+") as lf:
    fcntl.flock(lf.fileno(), fcntl.LOCK_EX)
    try:
        if dconf:
            dconf_write("/org/gnome/desktop/interface/icon-theme", gv_str(icon_theme))
            dconf_write("/org/gnome/desktop/interface/cursor-theme", gv_str(cursor_theme))
            dconf_write("/org/gnome/desktop/interface/font-name", gv_str(font_name))
            if dconf_read("/org/gnome/desktop/interface/gtk-theme") != gv_str(target_theme):
                dconf_write("/org/gnome/desktop/interface/gtk-theme", gv_str(target_theme))
            # pulse color-scheme so gtk/libadwaita reload live without flashing gtk-theme empty
            dconf_write("/org/gnome/desktop/interface/color-scheme", gv_str(pulse_scheme))
            time.sleep(0.08)
            dconf_write("/org/gnome/desktop/interface/color-scheme", gv_str(target_scheme))
        else:
            gsettings_set("org.gnome.desktop.interface", "icon-theme", icon_theme)
            gsettings_set("org.gnome.desktop.interface", "cursor-theme", cursor_theme)
            gsettings_set("org.gnome.desktop.interface", "font-name", font_name)
            gsettings_set("org.gnome.desktop.interface", "gtk-theme", target_theme)
            gsettings_set("org.gnome.desktop.interface", "color-scheme", pulse_scheme)
            time.sleep(0.08)
            gsettings_set("org.gnome.desktop.interface", "color-scheme", target_scheme)
    finally:
        fcntl.flock(lf.fileno(), fcntl.LOCK_UN)
PY
