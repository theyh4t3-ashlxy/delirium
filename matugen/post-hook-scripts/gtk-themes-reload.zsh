#!/usr/bin/env zsh
# gtk-themes-reload.zsh - sync gtk3/4 settings, fonts, icons, cursors, clock, and dconf color-scheme

if [[ ! -f /.flatpak-info ]] && [[ "${DBUS_SESSION_BUS_ADDRESS:-}" == *"/run/flatpak/bus"* || -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
    _host_bus="${XDG_RUNTIME_DIR:-/run/user/$UID}/bus"
    [[ -S "$_host_bus" ]] && export DBUS_SESSION_BUS_ADDRESS="unix:path=$_host_bus"
fi

(( $+commands[python3] )) || { print -u2 "gtk-themes-reload: python3 not found"; exit 0 }

python3 - <<'PY'
import configparser
import fcntl
import hashlib
import math
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import time

home = pathlib.Path.home()
xdg_config = pathlib.Path(os.environ.get("XDG_CONFIG_HOME") or (home / ".config"))
xdg_data = pathlib.Path(os.environ.get("XDG_DATA_HOME") or (home / ".local/share"))
xdg_state = pathlib.Path(os.environ.get("XDG_STATE_HOME") or (home / ".local/state"))

settings_conf = xdg_state / "quickshell/settings.conf"
stamp_file = xdg_state / "quickshell/.gtk-matugen-sha256"
gtk3_dir = xdg_config / "gtk-3.0"
gtk4_dir = xdg_config / "gtk-4.0"
gtk3_matugen = gtk3_dir / "matugen.css"
gtk4_matugen = gtk4_dir / "matugen.css"

def open_lock() -> int | None:
    rt_env = os.environ.get("XDG_RUNTIME_DIR", "").strip()
    if rt_env:
        rt_dir = pathlib.Path(rt_env)
        lock_dir = rt_dir if (rt_dir.is_dir() and not rt_dir.is_symlink()) else (xdg_state / "quickshell")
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

def parse_float(val: str | None, default: float, lo: float, hi: float) -> float:
    try:
        n = float(str(val).strip())
    except (TypeError, ValueError):
        return default
    if math.isnan(n) or math.isinf(n):
        return default
    return max(lo, min(hi, n))

def parse_int(val: str | None, default: int, lo: int, hi: int) -> int:
    try:
        n = int(round(float(str(val).strip())))
    except (TypeError, ValueError):
        return default
    return max(lo, min(hi, n))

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
    new_text = "\n".join(lines).rstrip() + "\n"
    if path.is_file():
        try:
            if path.read_text(encoding="utf-8", errors="ignore") == new_text:
                return
        except OSError:
            pass
    atomic_write(path, new_text, 0o644)

def gv_str(s: str) -> str:
    return "'" + s.replace("\\", "\\\\").replace("'", "\\'") + "'"

def icon_theme_exists(name: str) -> bool:
    if not name:
        return False
    for root in (pathlib.Path("/run/current-system/sw/share/icons"), xdg_data / "icons", home / ".icons"):
        if (root / name).is_dir():
            return True
    return False

def gnome_shell_running() -> bool:
    uid = os.geteuid()
    for entry in pathlib.Path("/proc").iterdir():
        if not entry.name.isdigit():
            continue
        try:
            if (entry / "comm").read_text(encoding="utf-8", errors="ignore").strip() != "gnome-shell":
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

def wait_for_gtk4_css() -> None:
    prev_size = -1
    for _ in range(6):
        if gtk4_matugen.is_file():
            try:
                sz = gtk4_matugen.stat().st_size
                if sz > 0 and sz == prev_size:
                    return
                prev_size = sz
            except OSError:
                pass
        time.sleep(0.05)

def palette_digest() -> str:
    h = hashlib.sha256()
    for p in (gtk3_matugen, gtk4_matugen):
        if p.is_file():
            try:
                h.update(p.read_bytes())
            except OSError:
                pass
        h.update(b"\0")
    return h.hexdigest()

wait_for_gtk4_css()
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

font_scale = parse_float(qs.get("fontScale"), 1.0, 0.7, 1.6)
font_size = max(7, min(18, round(10 * font_scale)))
font_weight = parse_int(qs.get("fontWeightValue"), 400, 300, 800)
if font_weight >= 700:
    title_weight = "Bold"
elif font_weight >= 500:
    title_weight = "SemiBold"
else:
    title_weight = "SemiBold"

font_family = qs.get("fontFamily", "").strip() or "Google Sans Flex"
font_mono = qs.get("fontMono", "").strip() or "JetBrainsMono Nerd Font"
font_name = f"{font_family} {font_size}"
mono_font_name = f"{font_mono} {font_size}"
titlebar_font = f"{font_family} {title_weight} {font_size}"
cursor_theme = qs.get("cursorTheme", "").strip() or "Windows-Aero"

req_icon = qs.get("iconTheme", "").strip()
if icon_theme_exists(req_icon):
    icon_theme = req_icon
elif icon_theme_exists("MoreWaita"):
    icon_theme = "MoreWaita"
else:
    icon_theme = "Adwaita"

clock_military = parse_bool(qs.get("clockMilitary"), False)
clock_fmt_raw = qs.get("clockFormat", "")
if clock_military or ("H" in clock_fmt_raw and "ap" not in clock_fmt_raw.lower()):
    clock_format = "24h"
else:
    clock_format = "12h"
show_bar_date = parse_bool(qs.get("showBarDate"), False)
show_seconds = parse_bool(qs.get("clockShowSeconds"), False)
date_fmt_raw = qs.get("dateFormat", "")
show_weekday = show_bar_date and ("ddd" in date_fmt_raw.lower())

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

def dconf_write_if_changed(key: str, val: str) -> None:
    if dconf_read(key) == val:
        return
    r = subprocess.run([dconf, "write", key, val], capture_output=True, text=True)
    if r.returncode != 0 and r.stderr.strip():
        print(f"gtk-themes-reload: dconf write {key} failed: {r.stderr.strip()}", file=sys.stderr)

def gsettings_get(schema: str, key: str) -> str:
    r = subprocess.run([gsettings, "get", schema, key], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else ""

def gsettings_set_if_changed(schema: str, key: str, val: str) -> None:
    cur = gsettings_get(schema, key)
    if cur in (val, gv_str(val)):
        return
    r = subprocess.run([gsettings, "set", schema, key, val], capture_output=True, text=True)
    if r.returncode != 0 and r.stderr.strip():
        print(f"gtk-themes-reload: gsettings set {key} failed: {r.stderr.strip()}", file=sys.stderr)

lock_fd = open_lock()
if lock_fd is None:
    print("gtk-themes-reload: unable to open lock file safely", file=sys.stderr)
    sys.exit(0)

try:
    fcntl.flock(lock_fd, fcntl.LOCK_EX)
    try:
        cur_digest = palette_digest()
        prev_digest = ""
        if stamp_file.is_file():
            try:
                prev_digest = stamp_file.read_text(encoding="utf-8", errors="ignore").strip()
            except OSError:
                prev_digest = ""
        palette_changed = cur_digest != prev_digest
        shell_active = gnome_shell_running()

        if dconf:
            kv = {
                "/org/gnome/desktop/interface/icon-theme": gv_str(icon_theme),
                "/org/gnome/desktop/interface/cursor-theme": gv_str(cursor_theme),
                "/org/gnome/desktop/interface/font-name": gv_str(font_name),
                "/org/gnome/desktop/interface/document-font-name": gv_str(font_name),
                "/org/gnome/desktop/interface/monospace-font-name": gv_str(mono_font_name),
                "/org/gnome/desktop/interface/gtk-theme": gv_str(target_theme),
                "/org/gnome/desktop/interface/clock-format": gv_str(clock_format),
                "/org/gnome/desktop/interface/clock-show-date": "true" if show_bar_date else "false",
                "/org/gnome/desktop/interface/clock-show-seconds": "true" if show_seconds else "false",
                "/org/gnome/desktop/interface/clock-show-weekday": "true" if show_weekday else "false",
                "/org/gnome/desktop/wm/preferences/titlebar-font": gv_str(titlebar_font),
            }
            for k, v in kv.items():
                dconf_write_if_changed(k, v)

            cur_scheme = dconf_read("/org/gnome/desktop/interface/color-scheme")
            mode_changed = cur_scheme != gv_str(target_scheme)
            if mode_changed or (shell_active and palette_changed):
                subprocess.run([dconf, "write", "/org/gnome/desktop/interface/color-scheme", gv_str(pulse_scheme)], capture_output=True)
                time.sleep(0.08)
                subprocess.run([dconf, "write", "/org/gnome/desktop/interface/color-scheme", gv_str(target_scheme)], capture_output=True)
        else:
            settings_pairs = [
                ("org.gnome.desktop.interface", "icon-theme", icon_theme),
                ("org.gnome.desktop.interface", "cursor-theme", cursor_theme),
                ("org.gnome.desktop.interface", "font-name", font_name),
                ("org.gnome.desktop.interface", "document-font-name", font_name),
                ("org.gnome.desktop.interface", "monospace-font-name", mono_font_name),
                ("org.gnome.desktop.interface", "gtk-theme", target_theme),
                ("org.gnome.desktop.interface", "clock-format", clock_format),
                ("org.gnome.desktop.interface", "clock-show-date", "true" if show_bar_date else "false"),
                ("org.gnome.desktop.interface", "clock-show-seconds", "true" if show_seconds else "false"),
                ("org.gnome.desktop.interface", "clock-show-weekday", "true" if show_weekday else "false"),
                ("org.gnome.desktop.wm.preferences", "titlebar-font", titlebar_font),
            ]
            for schema, key, val in settings_pairs:
                gsettings_set_if_changed(schema, key, val)

            cur_scheme = gsettings_get("org.gnome.desktop.interface", "color-scheme")
            mode_changed = cur_scheme != gv_str(target_scheme)
            if mode_changed or (shell_active and palette_changed):
                subprocess.run([gsettings, "set", "org.gnome.desktop.interface", "color-scheme", pulse_scheme], capture_output=True)
                time.sleep(0.08)
                subprocess.run([gsettings, "set", "org.gnome.desktop.interface", "color-scheme", target_scheme], capture_output=True)

        if palette_changed:
            atomic_write(stamp_file, cur_digest + "\n", 0o600)
    finally:
        fcntl.flock(lock_fd, fcntl.LOCK_UN)
finally:
    os.close(lock_fd)
PY
