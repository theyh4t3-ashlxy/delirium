from __future__ import annotations

import shutil
import subprocess
import sys
import time
from pathlib import Path
from typing import Optional, Sequence, Tuple

from _cli_ui import (
    flatpak_block_message,
    in_flatpak,
    in_gnome_session,
)

from .core import (
    HOME,
    _find_helper_script,
    _find_wp_script,
    _gdbus_call,
    _gsettings_get,
    _gsettings_set,
    _reload_gnome_theme,
    _sync_dnd_conf,
    get_brain_shell_dir,
    get_current_shell,
    launch_detached,
    launch_in_terminal,
    open_file_manager,
    send_ipc,
)
from .specs import ACTION_BY_KEY, is_flatpak_action_allowed


def trigger_wallpaper(args: Optional[Sequence[str]] = None, interactive_passthrough: bool = True) -> Tuple[bool, str]:
    args = list(args or [])
    current = get_current_shell()
    brain_dir = get_brain_shell_dir()
    wp_script = _find_wp_script()

    if args:
        if not wp_script:
            return False, "wallpaper.py not found; cannot forward wallpaper subcommands"
        if interactive_passthrough:
            res = subprocess.run([sys.executable, str(wp_script), *args])
            return res.returncode == 0, "" if res.returncode == 0 else f"wallpaper.py exited {res.returncode}"
        res = subprocess.run([sys.executable, str(wp_script), *args], capture_output=True, text=True)
        out = (res.stdout or res.stderr).strip()
        return res.returncode == 0, out or ("wallpaper updated" if res.returncode == 0 else "wallpaper command failed")

    if current == "brain_shell" and brain_dir.is_dir():
        ok, _, err = send_ipc("wallpaper-toggle", "toggle", profile_dir=str(brain_dir))
        return ok, "toggled brain_shell wallpaper picker" if ok else (err or "ipc failed")

    if wp_script:
        ok, err = launch_detached([sys.executable, str(wp_script), "random", "all"])
        return ok, "rolling random wallpaper..." if ok else err

    ok, _, err = send_ipc("wallpaper", "toggle")
    return ok, "toggled wallpaper picker" if ok else (err or "ipc failed")


def handle_record(args: Sequence[str]) -> Tuple[bool, str]:
    current = get_current_shell()
    brain_dir = get_brain_shell_dir()
    if current == "brain_shell" and brain_dir.is_dir():
        ok, _, err = send_ipc("screenrec-on", "toggle", profile_dir=str(brain_dir))
        return ok, "toggled brain_shell screen recorder" if ok else (err or "ipc failed")

    sub = args[0].lower() if args else "toggle"
    sub_map = {
        "screen": "screen", "display": "screen", "full": "screen",
        "region": "region", "area": "region", "crop": "region",
        "window": "window",
        "stop": "stop", "end": "stop",
        "discard": "discard", "cancel": "discard",
        "toggle": "toggle",
    }
    method = sub_map.get(sub, "toggle")
    ok, _, err = send_ipc("record", method)
    return ok, f"record -> {method}" if ok else (err or "ipc failed")


def _run_helper_passthrough(
    script_name: str,
    args: Sequence[str],
    interactive_passthrough: bool = True,
    terminal_when_no_args: bool = False,
) -> Tuple[bool, str]:
    script = _find_helper_script(script_name)
    if not script:
        return False, f"{script_name} not found"
    if not args and terminal_when_no_args and (not interactive_passthrough or not (sys.stdin.isatty() and sys.stdout.isatty())):
        return launch_in_terminal([sys.executable, str(script)])
    if interactive_passthrough:
        r = subprocess.run([sys.executable, str(script), *args])
        return r.returncode == 0, "" if r.returncode == 0 else f"{script_name} exited {r.returncode}"
    r = subprocess.run([sys.executable, str(script), *args], capture_output=True, text=True)
    msg = r.stdout.strip() or r.stderr.strip() or f"{script_name} {' '.join(args)}"
    return r.returncode == 0, msg


def _dispatch_gnome_action(
    act: str,
    args: Sequence[str],
    interactive_passthrough: bool = True,
) -> Optional[Tuple[bool, str]]:
    if act in ("lock",):
        if shutil.which("loginctl"):
            r = subprocess.run(["loginctl", "lock-session"], capture_output=True, text=True)
            if r.returncode == 0:
                return True, "locked gnome session"
        ok, _, err = _gdbus_call("org.gnome.ScreenSaver", "/org/gnome/ScreenSaver", "org.gnome.ScreenSaver.Lock")
        return ok, "locked gnome session" if ok else (err or "lock failed")

    if act in ("dnd", "focus"):
        sub = args[0].lower() if args else "toggle"
        cur_banners = _gsettings_get("org.gnome.desktop.notifications", "show-banners")
        cur_dnd = cur_banners == "false"
        if sub == "status":
            return True, f"dnd is {'active' if cur_dnd else 'inactive'}"
        if sub in ("on", "enable", "1"):
            next_dnd = True
        elif sub in ("off", "disable", "0"):
            next_dnd = False
        else:
            next_dnd = not cur_dnd
        ok = _gsettings_set("org.gnome.desktop.notifications", "show-banners", "false" if next_dnd else "true")
        _sync_dnd_conf(next_dnd)
        return ok, f"gnome dnd -> {'on' if next_dnd else 'off'}" if ok else "failed to toggle gnome notifications"

    if act in ("launcher", "d"):
        ok, out, _ = _gdbus_call(
            "org.gnome.Shell",
            "/org/gnome/Shell",
            "org.freedesktop.DBus.Properties.Get",
            "org.gnome.Shell",
            "OverviewActive",
        )
        cur_open = "true" in out.lower() if ok else False
        nxt = "false" if cur_open else "true"
        ok2, _, err = _gdbus_call(
            "org.gnome.Shell",
            "/org/gnome/Shell",
            "org.freedesktop.DBus.Properties.Set",
            "org.gnome.Shell",
            "OverviewActive",
            f"<boolean {nxt}>",
        )
        return ok2, f"gnome overview -> {'closed' if cur_open else 'open'}" if ok2 else (err or "failed to toggle overview")

    if act in ("ocr", "qr"):
        return _run_helper_passthrough("screenshot.py", [act, *args], interactive_passthrough=interactive_passthrough)

    if act in ("screenshot", "ss", "shot", "capture", "screencapture"):
        sub = args[0].lower() if args else "interactive"
        if sub in ("-h", "--help", "help", "ocr", "qr", "pick-color", "export", "edit", "copy", "copy-color", "clipboard-load", "post", "notify"):
            return _run_helper_passthrough("screenshot.py", args, interactive_passthrough=interactive_passthrough)
        if sub == "full":
            shot_dir = HOME / "Pictures" / "Screenshots"
            shot_dir.mkdir(parents=True, exist_ok=True)
            out_path = str(shot_dir / f"Screenshot_{time.strftime('%Y%m%d_%H%M%S')}.png")
            ok, _, err = _gdbus_call(
                "org.gnome.Shell.Screenshot",
                "/org/gnome/Shell/Screenshot",
                "org.gnome.Shell.Screenshot.Screenshot",
                "true",
                "true",
                out_path,
                timeout=8.0,
            )
            return ok, f"saved screenshot -> {out_path}" if ok else (err or "gnome shell denied screenshot dbus call")
        ok, _, err = _gdbus_call(
            "org.gnome.Shell.Screenshot",
            "/org/gnome/Shell/Screenshot",
            "org.gnome.Shell.Screenshot.InteractiveScreenshot",
            timeout=15.0,
        )
        if not ok:
            return False, err or "gnome shell restricts programmatic interactive screenshot; press print key"
        return True, "opened gnome interactive screenshot"

    if act in ("powermenu", "power"):
        sub = args[0].lower() if args else "poweroff"
        if sub == "logout":
            return launch_detached(["gnome-session-quit", "--logout"])
        if sub == "suspend":
            r = subprocess.run(["systemctl", "suspend"], capture_output=True, text=True)
            return r.returncode == 0, "suspending..." if r.returncode == 0 else r.stderr.strip()
        if sub in ("reboot", "restart"):
            return launch_detached(["gnome-session-quit", "--reboot"])
        return launch_detached(["gnome-session-quit", "--power-off"])

    if act in ("config", "settings"):
        return launch_detached(["gnome-control-center"])
    if act in ("audio", "volume", "a", "mixer", "audiomix", "mic", "audioin"):
        return launch_detached(["gnome-control-center", "sound"])
    if act in ("wifi", "network"):
        return launch_detached(["gnome-control-center", "wifi"])
    if act in ("bluetooth", "bt"):
        return launch_detached(["gnome-control-center", "bluetooth"])

    if act in ("reload", "restart", "r"):
        return _reload_gnome_theme()

    if act in ("caffeine", "idle"):
        return _run_helper_passthrough("session.py", ["caffeine"], interactive_passthrough=False)

    if act in ("clipboard", "clip", "v"):
        return _run_helper_passthrough("clipboard.py", args, interactive_passthrough=interactive_passthrough, terminal_when_no_args=True)

    if act in ("record", "rec", "notifs", "notifications", "n",
               "notes", "quicknotes", "tasks", "todo", "media", "nowplaying", "vpn", "hotspot",
               "battery", "clock", "calendar", "layout", "layoutswitcher",
               "studio", "barstudio", "sandbox", "motion", "keybinds", "keys", "shortcuts",
               "welcome", "intro", "onboarding", "dashboard", "dash", "quicksettings", "home"):
        return False, f"'{act}' is a hyprland/quickshell widget (not active inside gnome)"

    return None


def dispatch_action(
    action_name: str,
    args: Optional[Sequence[str]] = None,
    interactive_passthrough: bool = True,
) -> Tuple[bool, str]:
    args = list(args or [])
    act = action_name.lower()

    if not act or act.startswith("-"):
        return False, f"invalid action '{action_name}'"

    if act == "wx":
        return _run_helper_passthrough("weather.py", args or ["status"], interactive_passthrough=interactive_passthrough)

    if in_flatpak() and not is_flatpak_action_allowed(act):
        spec = ACTION_BY_KEY.get(act)
        lbl = spec.id if spec else act
        return False, flatpak_block_message(lbl)

    # compute shell flags upfront so `cli net` doesn't explode with unboundlocalerror
    in_gnome = in_gnome_session()
    current = get_current_shell()
    brain_dir = get_brain_shell_dir()
    is_bs = (not in_gnome) and current == "brain_shell" and brain_dir.is_dir()
    b_profile = str(brain_dir) if is_bs else None

    if act in ("files", "filemanager", "fm", "e"):
        return open_file_manager(args[0] if args else None)

    if act in ("wallpaper", "wall", "wp", "w"):
        return trigger_wallpaper(args, interactive_passthrough=interactive_passthrough)

    if act in ("pick", "eyedropper", "colorpicker"):
        pick_script = _find_helper_script("colorpicker.py")
        if not pick_script:
            return False, "colorpicker.py not found"
        if interactive_passthrough and sys.stdout.isatty():
            r = subprocess.run([sys.executable, str(pick_script), "--copy"])
            return r.returncode == 0, "" if r.returncode == 0 else "color pick cancelled"
        r = subprocess.run([sys.executable, str(pick_script), "--copy"], capture_output=True, text=True)
        hx = r.stdout.strip()
        return (r.returncode == 0 and bool(hx)), (f"picked {hx}" if hx else "color pick cancelled")

    if act in ("stats", "system", "btop"):
        if is_bs and act != "btop":
            ok, _, err = send_ipc("dashboard-stats", "toggle", profile_dir=b_profile)
            return ok, "toggled brain_shell stats" if ok else (err or "ipc failed")
        if not shutil.which("btop"):
            return False, "btop not found on path"
        ok, err = launch_in_terminal(["btop"])
        return ok, "launched btop" if ok else err

    if act in ("fan", "fanctl", "thermals"):
        if args:
            if not shutil.which("fanctl"):
                return False, "fanctl binary not found on path"
            if interactive_passthrough:
                r = subprocess.run(["fanctl", *args])
                return r.returncode == 0, "" if r.returncode == 0 else f"fanctl exited {r.returncode}"
            r = subprocess.run(["fanctl", *args], capture_output=True, text=True)
            return r.returncode == 0, (r.stdout.strip() or r.stderr.strip() or f"fanctl {' '.join(args)}")
        if shutil.which("fan-control"):
            return launch_detached(["fan-control"])
        return False, "fan-control binary not found on path"

    if act in ("pwr",):
        return _run_helper_passthrough("battery.py", args or ["status"], interactive_passthrough=interactive_passthrough)

    if act == "net":
        if args or in_gnome or is_bs or not shutil.which("qs"):
            return _run_helper_passthrough("network.py", args or ["status"], interactive_passthrough=interactive_passthrough)
        ok, _, err = send_ipc("network", "toggle")
        return ok, "network -> toggle" if ok else (err or "ipc failed")

    if act == "session":
        return _run_helper_passthrough("session.py", args or ["status"], interactive_passthrough=interactive_passthrough)

    if act in ("clipboard", "clip", "v") and (args or not shutil.which("qs")):
        return _run_helper_passthrough("clipboard.py", args, interactive_passthrough=interactive_passthrough, terminal_when_no_args=True)

    if act in ("ocr", "qr") and (in_gnome or args or not shutil.which("qs")):
        return _run_helper_passthrough("screenshot.py", [act, *args], interactive_passthrough=interactive_passthrough)

    if in_gnome:
        gnome_res = _dispatch_gnome_action(act, args, interactive_passthrough=interactive_passthrough)
        if gnome_res is not None:
            return gnome_res
        return False, f"unknown or hyprland-only action '{act}' inside gnome session"

    if act == "battery":
        if args or is_bs or not shutil.which("qs"):
            return _run_helper_passthrough("battery.py", args or ["status"], interactive_passthrough=interactive_passthrough)
        ok, _, err = send_ipc("battery", "toggle")
        return ok, "battery -> toggle" if ok else (err or "ipc failed")

    if act in ("ocr", "qr"):
        ok, _, err = send_ipc("screenshot", act)
        if not ok:
            return _run_helper_passthrough("screenshot.py", [act, *args], interactive_passthrough=interactive_passthrough)
        return True, f"screenshot -> {act}"

    if act in ("record", "rec"):
        return handle_record(args)

    if act in ("screenshot", "ss", "shot"):
        sub = args[0].lower() if args else "open"
        cli_only_subs = ("-h", "--help", "help", "post", "copy", "copy-color", "clipboard-load", "pick-color", "export", "notify")
        if is_bs or not shutil.which("qs") or sub in cli_only_subs or (sub in ("ocr", "qr") and len(args) > 1):
            return _run_helper_passthrough("screenshot.py", args, interactive_passthrough=interactive_passthrough)
        if sub in ("open", "close", "toggle", "region", "window", "full", "annotate", "picker", "ocr", "qr"):
            ok, _, err = send_ipc("screenshot", sub)
        elif sub in ("pin", "pinlast"):
            ok, _, err = send_ipc("screenshot", "pinLast")
        elif sub in ("clearpins", "unpin"):
            ok, _, err = send_ipc("screenshot", "clearPins")
        elif sub in ("last", "editlast", "edit"):
            if len(args) > 1:
                resolved = str(Path(args[1]).expanduser().resolve())
                ok, _, err = send_ipc("screenshot", "editFile", extra_args=[resolved])
            else:
                ok, _, err = send_ipc("screenshot", "editLast")
        elif sub in ("clip", "clipboard"):
            ok, _, err = send_ipc("screenshot", "editClipboard")
        elif sub == "delay":
            sec = args[1] if len(args) > 1 else "3"
            ok, _, err = send_ipc("screenshot", "delay", extra_args=[sec])
        else:
            ok, _, err = send_ipc("screenshot", "toggle")
        return ok, f"screenshot -> {sub}" if ok else (err or "ipc failed")

    if act in ("studio", "barstudio") and not is_bs:
        sub = args[0].lower() if args else "toggle"
        if sub in ("layout", "style", "widgets", "motion"):
            ok, _, err = send_ipc("studio", "tab", extra_args=[sub])
        elif sub in ("open", "close", "toggle"):
            ok, _, err = send_ipc("studio", sub)
        else:
            ok, _, err = send_ipc("studio", "toggle", extra_args=args)
        return ok, f"studio -> {sub}" if ok else (err or "ipc failed")

    if act in ("sandbox", "motion") and not is_bs:
        sub = args[0].lower() if args else "toggle"
        if sub == "close":
            ok, _, err = send_ipc("studio", "close")
            return ok, "studio -> close" if ok else (err or "ipc failed")
        ok, _, err = send_ipc("studio", "tab", extra_args=["motion"])
        return ok, "studio -> motion" if ok else (err or "ipc failed")

    if act == "idle" and not is_bs:
        ok, _, err = send_ipc("idle", "toggle", extra_args=args)
        return ok, "toggled idle" if ok else (err or "ipc failed")

    spec = ACTION_BY_KEY.get(act)
    if spec and spec.bs_ipc and spec.qs_ipc:
        target, meth = spec.bs_ipc if is_bs else spec.qs_ipc
        ok, _, err = send_ipc(target, meth, profile_dir=b_profile, extra_args=args)
        return ok, f"{spec.id} -> {target}.{meth}" if ok else (err or "ipc failed")

    method = args[0] if args else "toggle"
    extra = args[1:] if len(args) > 1 else []
    ok, _, err = send_ipc(act, method, profile_dir=b_profile, extra_args=extra)
    if ok:
        return True, f"ipc -> {act}.{method}"

    import difflib

    all_keys = sorted(set(ACTION_BY_KEY.keys()) | {"qs", "bs", "ui", "menu", "ipc", "act", "clean", "help", "vol"})
    close = difflib.get_close_matches(act, all_keys, n=3, cutoff=0.6)
    hint = f" (did you mean: {', '.join(close)}?)" if close else ""
    return False, f"{err or f'ipc call failed for {act}.{method}'}{hint}"
