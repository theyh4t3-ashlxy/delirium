#!/usr/bin/env zsh
# qt-kde-theme-reload.zsh - sync Matugen color-scheme into kdeglobals & notify Qt/KDE apps

if [[ ! -f /.flatpak-info ]] && [[ "${DBUS_SESSION_BUS_ADDRESS:-}" == *"/run/flatpak/bus"* || -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
    _host_bus="${XDG_RUNTIME_DIR:-/run/user/$UID}/bus"
    [[ -S "$_host_bus" ]] && export DBUS_SESSION_BUS_ADDRESS="unix:path=$_host_bus"
fi

COLORS_FILE="$HOME/.local/share/color-schemes/Matugen.colors"
KDEGLOBALS="$HOME/.config/kdeglobals"

if [[ -f "$COLORS_FILE" ]] && (( $+commands[python3] )); then
    python3 - "$COLORS_FILE" "$KDEGLOBALS" <<'PY'
import configparser
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

colors_path = pathlib.Path(sys.argv[1])
kde_path = pathlib.Path(sys.argv[2])
home = pathlib.Path.home()
xdg_state = pathlib.Path(os.environ.get("XDG_STATE_HOME", home / ".local/state"))
settings_conf = xdg_state / "quickshell/settings.conf"
kde_path.parent.mkdir(parents=True, exist_ok=True)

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

def icon_exists(name: str) -> bool:
    return (
        pathlib.Path("/run/current-system/sw/share/icons", name).exists()
        or (home / ".local/share/icons" / name).exists()
    )

src = configparser.ConfigParser(interpolation=None)
src.optionxform = str
src.read(colors_path, encoding="utf-8")

dst = configparser.ConfigParser(interpolation=None)
dst.optionxform = str
if kde_path.exists():
    try:
        dst.read(kde_path, encoding="utf-8")
    except configparser.Error as exc:
        print(f"qt-kde-theme-reload: resetting unreadable kdeglobals: {exc}", file=sys.stderr)
        dst = configparser.ConfigParser(interpolation=None)
        dst.optionxform = str

for sec in src.sections():
    if not dst.has_section(sec):
        dst.add_section(sec)
    for k, v in src.items(sec):
        dst.set(sec, k, v)

qs = read_quickshell_conf(settings_conf)
ui_family = qs.get("fontFamily", "").strip() or "Google Sans Flex"
mono_family = qs.get("fontMono", "").strip() or "JetBrainsMono Nerd Font"

# weight=50 keeps Qt5/Qt6 KConfig mapping cleanly to regular (400), never black (900)
ui_font = f"{ui_family},10,-1,5,50,0,0,0,0,0"
sm_font = f"{ui_family},8,-1,5,50,0,0,0,0,0"
mono_font = f"{mono_family},10,-1,5,50,0,0,0,0,0"

if not dst.has_section("General"):
    dst.add_section("General")
dst.set("General", "ColorScheme", "Matugen")
dst.set("General", "Name", "Matugen")
dst.set("General", "font", ui_font)
dst.set("General", "menuFont", ui_font)
dst.set("General", "toolBarFont", ui_font)
dst.set("General", "smallestReadableFont", sm_font)
dst.set("General", "fixed", mono_font)

if not dst.has_section("KDE"):
    dst.add_section("KDE")
dst.set("KDE", "widgetStyle", "Breeze")
dst.set("KDE", "contrast", src.get("KDE", "contrast", fallback="4"))

bg_raw = dst.get("Colors:Window", "BackgroundNormal", fallback="20,20,24")
is_light = False
try:
    rgb = [int(x.strip()) for x in bg_raw.split(",")[:3]]
    if len(rgb) == 3:
        is_light = ((rgb[0] * 299 + rgb[1] * 587 + rgb[2] * 114) / 1000.0) > 128.0
except ValueError:
    pass

preferred_icon = "breeze" if is_light else "breeze-dark"
icon_theme = preferred_icon if icon_exists(preferred_icon) else "MoreWaita"

if not dst.has_section("Icons"):
    dst.add_section("Icons")
dst.set("Icons", "Theme", icon_theme)

fd, tmp_name = tempfile.mkstemp(prefix=".kdeglobals.", dir=str(kde_path.parent))
try:
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        dst.write(fh, space_around_delimiters=False)
    os.chmod(tmp_name, 0o644)
    os.replace(tmp_name, kde_path)
except Exception:
    try:
        os.unlink(tmp_name)
    except OSError:
        pass
    raise

# copy Matugen.colors and kdeglobals only into Qt/KDE-runtime flatpaks
flatpak = shutil.which("flatpak")
if flatpak:
    r = subprocess.run(
        [flatpak, "list", "--app", "--columns=application,runtime"],
        capture_output=True,
        text=True,
    )
    if r.returncode == 0:
        for line in r.stdout.splitlines():
            parts = line.split()
            if len(parts) < 2:
                continue
            app_id, runtime = parts[0], parts[1]
            if not runtime.startswith("org.kde.Platform"):
                continue
            app_root = home / ".var/app" / app_id
            if not app_root.is_dir():
                continue
            cs_dir = app_root / "data/color-schemes"
            cfg_dir = app_root / "config"
            cs_dir.mkdir(parents=True, exist_ok=True)
            cfg_dir.mkdir(parents=True, exist_ok=True)
            dst_colors = cs_dir / "Matugen.colors"
            dst_kde = cfg_dir / "kdeglobals"
            shutil.copyfile(colors_path, dst_colors)
            os.chmod(dst_colors, 0o644)
            shutil.copyfile(kde_path, dst_kde)
            os.chmod(dst_kde, 0o644)
PY
fi

# broadcast global settings signal so running Qt/KDE apps reload live
if (( $+commands[dbus-send] )); then
    dbus-send --type=signal /KGlobalSettings org.kde.KGlobalSettings.notifyChange int32:0 int32:0 2>/dev/null || true
fi
