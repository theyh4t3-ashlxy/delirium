#!/usr/bin/env python3

from __future__ import annotations

import json
import shutil
import subprocess
import sys
from pathlib import Path
from typing import List, Tuple

_SCRIPT_DIR = str(Path(__file__).resolve().parent)
if _SCRIPT_DIR not in sys.path:
    sys.path.insert(0, _SCRIPT_DIR)

from _cli_ui import (
    flatpak_app_id,
    flatpak_block_message,
    in_flatpak,
    in_gnome_session,
    sanitize_host_dbus,
)
from cli_lib.audio import (
    _handle_audio_cli,
    _parse_vol_step,
    _print_audio_status,
    _pw_audio_snapshot,
    _read_max_volume_ratio,
    _resolve_pw_node,
    _run_wpctl,
    _wpctl_volume_info,
)
from cli_lib.core import (
    BRAIN_CANDIDATES,
    CACHE_DIR,
    CACHE_FILE,
    CONFIG_DIR,
    DOTFILES_DIR,
    HOME,
    S,
    SCRIPT_DIR,
    SHELL_PROC_NAMES,
    STATE_DIR,
    USER_PREFS_FILE,
    _atomic_write_text,
    _dconf_read,
    _find_helper_script,
    _find_wp_script,
    _fmt_duration,
    _gdbus_call,
    _get_ptyxis_palette,
    _gsettings_get,
    _gsettings_set,
    _read_kv_file,
    _read_settings_conf,
    _read_user_prefs,
    _reload_gnome_theme,
    _strip_inline_comment,
    _sync_dnd_conf,
    _xdg_dir,
    clean_stale_runtime_dirs,
    clip_ansi,
    configure_color,
    desktop_env_name,
    detect_running_shell,
    find_stale_runtime_entries,
    format_log_line,
    get_brain_shell_dir,
    get_current_shell,
    get_proc_ram_mb,
    get_proc_uptime,
    get_running_pids,
    has_no_new_privs,
    is_uwsm_active,
    latest_runtime_log,
    launch_detached,
    launch_in_terminal,
    open_file_manager,
    pad_ansi,
    render_box,
    resolve_terminal,
    runtime_base_dir,
    runtime_by_pid_dir,
    send_ipc,
    set_current_shell,
    summarize_log,
    tail_lines,
    wrap_uwsm,
)
from cli_lib.desktop import (
    _dispatch_gnome_action,
    _run_helper_passthrough,
    dispatch_action,
    handle_record,
    trigger_wallpaper,
)
from cli_lib.doctor import (
    CheckResult,
    build_doctor_lines,
    build_flatpak_lines,
    build_status_lines,
    collect_doctor,
    collect_flatpak,
    collect_status,
    follow_log_colored,
    run_doctor,
    show_flatpak,
    show_logs,
    show_status,
)
from cli_lib.menus import ControlHubTUI, launch_tui, print_help
from cli_lib.shell import (
    _systemctl_user,
    _systemd_qs_active,
    _wait_for_qs_boot,
    kill_running_shell,
    launch_shell,
    normalize_shell_target,
    switch_shell,
)
from cli_lib.specs import (
    ACTION_BY_KEY,
    ACTIONS,
    FLATPAK_SAFE_ACTIONS,
    ActionSpec,
    is_flatpak_action_allowed,
)
from cli_lib.theme import (
    _active_theme_preview,
    build_theme_lines,
    collect_theme,
    show_theme,
)


def _extract_global_flags(argv: List[str]) -> Tuple[List[str], dict]:
    flags = {
        "force": False,
        "json": False,
        "color": None,
        "fix": False,
        "img": True,
    }
    passthrough_cmds = {
        "ipc", "wp", "wall", "wallpaper", "w",
        "clip", "clipboard", "v",
        "shot", "ss", "screenshot", "ocr", "qr",
        "fan", "fanctl", "thermals",
        "pwr", "battery", "net", "wx", "session",
        "logs", "log", "act", "action",
    }
    out: List[str] = []
    stop_parsing = False
    for tok in argv:
        if stop_parsing:
            out.append(tok)
            continue
        if tok == "--":
            stop_parsing = True
            continue
        if tok == "--force":
            flags["force"] = True
        elif tok == "--json":
            flags["json"] = True
        elif tok == "--no-img":
            flags["img"] = False
        elif tok == "--no-color":
            flags["color"] = False
        elif tok == "--color":
            flags["color"] = True
        elif tok == "--fix":
            flags["fix"] = True
        else:
            out.append(tok)
            if len(out) == 1 and tok.lower() in passthrough_cmds:
                stop_parsing = True
    return out, flags


def main():
    sanitize_host_dbus()
    args, flags = _extract_global_flags(sys.argv[1:])
    configure_color(flags["color"])

    if not args:
        launch_tui(force=flags["force"])
        return

    cmd = args[0].lower()
    rest = args[1:]

    if cmd in ("ui", "tui", "menu", "hub"):
        launch_tui(force=flags["force"])
        return

    if cmd in ("-h", "--help", "help"):
        print_help()
        return

    if cmd in ("-v", "--version", "version"):
        in_gnome = in_gnome_session()
        configured = "gnome" if in_gnome else get_current_shell()
        pids = [] if in_gnome else get_running_pids()
        running_sh = "gnome" if in_gnome else detect_running_shell(pids)
        cfg = _read_settings_conf()
        fp_active = in_flatpak()
        payload = {
            "cli": "dotfiles-cli",
            "desktop": desktop_env_name(),
            "flatpak": fp_active,
            "flatpak_id": flatpak_app_id() if fp_active else None,
            "shell": running_sh or configured,
            "mode": cfg.get("matugenMode", "dark"),
            "scheme": cfg.get("matugenScheme", "scheme-tonal-spot"),
        }
        if flags["json"]:
            print(json.dumps(payload, indent=2))
        else:
            fp_tag = f" · flatpak={payload['flatpak_id']}" if payload["flatpak"] else ""
            print(f"{S.cyan}{S.bold}cli{S.reset} · desktop={payload['desktop']}{fp_tag} · shell={payload['shell']} · {payload['mode']} ({payload['scheme']})")
        return

    if cmd in ("flatpak", "fp"):
        show_flatpak(as_json=flags["json"])
        return

    if cmd in ("doctor", "health", "check"):
        run_doctor(fix=flags["fix"], as_json=flags["json"])
        return

    if cmd in ("sddm-sync", "sync-sddm"):
        if in_flatpak():
            print(f"{S.red}󰅚 {flatpak_block_message('sddm-sync')}{S.reset}", file=sys.stderr)
            sys.exit(1)
        import sddm_sync

        res = sddm_sync.sync_sddm()
        if flags["json"]:
            print(json.dumps(res, indent=2))
        elif res.get("synced"):
            print(f"{S.green}󰄲 synced delirium-sddm theme & wallpaper -> {res.get('dir')}{S.reset}")
        else:
            print(f"{S.yellow}󰀦 {res.get('reason', 'sddm sync skipped')}{S.reset}")
        return

    if cmd in ("clean", "prune"):
        if in_flatpak():
            print(f"{S.red}󰅚 {flatpak_block_message('clean')}{S.reset}", file=sys.stderr)
            sys.exit(1)
        removed = clean_stale_runtime_dirs()
        print(f"{S.green}󰄲 cleaned {removed} stale runtime pid dir(s).{S.reset}")
        return

    if cmd in ("theme", "palette", "colors"):
        show_theme(as_json=flags["json"], show_img=flags["img"])
        return

    if cmd in ("log", "logs"):
        show_logs(rest)
        return

    if cmd in ("status", "info", "current"):
        show_status(as_json=flags["json"])
        return

    if cmd == "vol" or (cmd in ("audio", "volume") and rest and rest[0].lower() not in ("toggle", "open", "close")):
        if in_flatpak():
            print(f"{S.red}󰅚 {flatpak_block_message(cmd)}{S.reset}", file=sys.stderr)
            sys.exit(1)
        if not _handle_audio_cli(rest, as_json=flags["json"]):
            sys.exit(1)
        return

    if cmd in ("shell", "switch", "toggle", "t"):
        target = rest[0] if rest else "toggle"
        ok, _ = switch_shell(target, force=flags["force"])
        if not ok:
            sys.exit(1)
        return

    if cmd in ("qs", "quickshell"):
        ok, _ = switch_shell("quickshell", force=flags["force"])
        if not ok:
            sys.exit(1)
        return

    if cmd in ("bs", "brain", "brain_shell", "brainshell"):
        ok, _ = switch_shell("brain_shell", force=flags["force"])
        if not ok:
            sys.exit(1)
        return

    if cmd in ("reload", "restart", "r"):
        ok, _ = switch_shell("restart", force=flags["force"])
        if not ok:
            sys.exit(1)
        return

    if cmd in ("kill", "stop", "k"):
        if in_flatpak():
            print(f"{S.red}󰅚 {flatpak_block_message('kill')}{S.reset}", file=sys.stderr)
            sys.exit(1)
        if in_gnome_session():
            print(f"{S.dim}nothing to kill (gnome session active).{S.reset}")
            return
        killed = kill_running_shell()
        print(f"{S.yellow}󰅚 terminated {killed} shell process(es) and cleaned stale runtime dirs.{S.reset}")
        return

    if cmd == "ipc":
        if in_flatpak():
            print(f"{S.red}󰅚 {flatpak_block_message('ipc')}{S.reset}", file=sys.stderr)
            sys.exit(1)
        if not shutil.which("qs"):
            print(f"{S.red}󰅚 'qs' binary not found in path.{S.reset}", file=sys.stderr)
            sys.exit(1)
        ipc_args = list(rest)
        if "-p" not in ipc_args and get_current_shell() == "brain_shell" and get_brain_shell_dir().is_dir():
            ipc_args = ["-p", str(get_brain_shell_dir()), *ipc_args]
        try:
            res = subprocess.run(["qs", "ipc", *ipc_args])
            sys.exit(res.returncode)
        except Exception as e:
            print(f"{S.red}error executing qs ipc: {e}{S.reset}", file=sys.stderr)
            sys.exit(1)

    if cmd in ("act", "action"):
        if not rest:
            print(f"{S.red}error:{S.reset} missing action name. e.g. cli act launcher", file=sys.stderr)
            sys.exit(1)
        if rest[0].startswith("-"):
            print(f"{S.red}error:{S.reset} unknown flag '{rest[0]}' (run 'cli --help').", file=sys.stderr)
            sys.exit(2)
        ok, msg = dispatch_action(rest[0], rest[1:])
        if not ok:
            print(f"{S.red}󰅚 {msg}{S.reset}", file=sys.stderr)
            sys.exit(1)
        return

    # reject bogus flags before sending "--wat" to qs ipc!
    if cmd.startswith("-"):
        print(f"{S.red}error:{S.reset} unknown flag '{args[0]}' (run 'cli --help').", file=sys.stderr)
        sys.exit(2)

    ok, msg = dispatch_action(cmd, rest)
    if not ok:
        print(f"{S.red}󰅚 {msg}{S.reset}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
