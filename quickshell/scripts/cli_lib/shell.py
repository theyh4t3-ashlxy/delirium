from __future__ import annotations

import os
import shutil
import signal
import subprocess
import sys
import time
from typing import List, Optional, Tuple

from _cli_ui import (
    flatpak_block_message,
    in_flatpak,
    in_gnome_session,
)

from .core import (
    S,
    SHELL_PROC_NAMES,
    _reload_gnome_theme,
    clean_stale_runtime_dirs,
    get_brain_shell_dir,
    get_current_shell,
    get_running_pids,
    has_no_new_privs,
    launch_detached,
    latest_runtime_log,
    set_current_shell,
    wrap_uwsm,
)


def normalize_shell_target(target: str, current: Optional[str] = None) -> Optional[str]:
    cur = current or get_current_shell()
    t = target.lower().strip()
    if t in ("toggle", "t"):
        return "quickshell" if cur == "brain_shell" else "brain_shell"
    if t in ("restart", "reload", "r"):
        return cur
    if t in ("quickshell", "qs", "default", "stock"):
        return "quickshell"
    if t in ("brain_shell", "bs", "brain", "brainshell"):
        return "brain_shell"
    return None


def _systemd_qs_active() -> bool:
    if not shutil.which("systemctl"):
        return False
    try:
        r = subprocess.run(
            ["systemctl", "--user", "is-active", "--quiet", "quickshell.service"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
            timeout=2.0,
        )
        return r.returncode == 0
    except Exception:
        return False


def _systemctl_user(verb: str, unit: str = "quickshell.service", timeout: float = 8.0) -> Tuple[bool, str]:
    if not shutil.which("systemctl"):
        return False, "systemctl not found"
    try:
        r = subprocess.run(
            ["systemctl", "--user", verb, unit],
            capture_output=True,
            text=True,
            check=False,
            timeout=timeout,
        )
        return r.returncode == 0, (r.stderr.strip() or r.stdout.strip())
    except subprocess.TimeoutExpired:
        return False, f"systemctl --user {verb} {unit} timed out"
    except Exception as e:
        return False, str(e)


def kill_running_shell(graceful_timeout: float = 1.5, quiet: bool = False) -> int:
    if not quiet:
        print(f"{S.dim}󰚰 terminating running shell instances...{S.reset}")

    before = get_running_pids()
    brain_dir = str(get_brain_shell_dir())
    uid = str(os.getuid())

    # stop systemd-managed quickshell.service first so Restart=always doesn't respawn underneath us
    if _systemd_qs_active():
        _systemctl_user("stop", "quickshell.service", timeout=5.0)

    if shutil.which("qs"):
        for cmd in (["qs", "kill"], ["qs", "-p", brain_dir, "kill"]):
            try:
                subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=1.5)
            except Exception:
                pass

    if shutil.which("pkill"):
        for name in SHELL_PROC_NAMES:
            try:
                subprocess.run(
                    ["pkill", "-u", uid, "-x", name],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=1.0,
                )
            except Exception:
                pass
    else:
        for pid in before:
            try:
                os.kill(pid, signal.SIGTERM)
            except OSError:
                pass

    deadline = time.time() + graceful_timeout
    while time.time() < deadline:
        if not get_running_pids():
            break
        time.sleep(0.05)

    survivors = get_running_pids()
    if survivors:
        if shutil.which("pkill"):
            for name in SHELL_PROC_NAMES:
                try:
                    subprocess.run(
                        ["pkill", "-9", "-u", uid, "-x", name],
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                        timeout=1.0,
                    )
                except Exception:
                    pass
        else:
            for pid in survivors:
                try:
                    os.kill(pid, signal.SIGKILL)
                except OSError:
                    pass
        time.sleep(0.1)

    clean_stale_runtime_dirs()
    return len(before)


def _wait_for_qs_boot(shell_name: str, old_pids: set, quiet: bool = False) -> Tuple[bool, str, List[int]]:
    pids: List[int] = []
    loaded_ok = False
    load_failed = False
    err_lines: List[str] = []
    deadline = time.time() + 4.5
    while time.time() < deadline:
        live = get_running_pids()
        # never inspect an old dying pid's log or we'll cheer for yesterday's boot
        new_pids = [p for p in live if p not in old_pids]
        if new_pids:
            pids = new_pids
            log_file = latest_runtime_log(new_pids)
            if log_file and log_file.exists():
                txt = log_file.read_text(encoding="utf-8", errors="ignore")
                if "Configuration Loaded" in txt:
                    loaded_ok = True
                    break
                if "Failed to load configuration" in txt:
                    load_failed = True
                    err_lines = [
                        ln for ln in txt.splitlines()
                        if " ERROR:" in ln or " FATAL:" in ln or " Fatal:" in ln
                    ]
                    break
        time.sleep(0.1)

    if load_failed:
        last_err = err_lines[-1].strip() if err_lines else "failed to load configuration (check 'cli logs')"
        msg = f"{shell_name} config error: {last_err}"
        if not quiet:
            print(f"{S.red}󰅚 {shell_name} config error:{S.reset}", file=sys.stderr)
            for ln in err_lines[-3:]:
                print(f"  {S.red}{ln}{S.reset}", file=sys.stderr)
        return False, msg, pids

    if loaded_ok:
        pid_txt = ", ".join(map(str, pids))
        msg = f"{shell_name} loaded cleanly (pid {pid_txt})"
        if not quiet:
            print(f"{S.green}󰄲 {S.bold}{shell_name}{S.reset} {S.green}loaded cleanly (pid {pid_txt}).{S.reset}")
        return True, msg, pids

    if pids:
        pid_txt = ", ".join(map(str, pids))
        msg = f"{shell_name} engaged (pid {pid_txt})"
        if not quiet:
            print(f"{S.green}󰄲 {S.bold}{shell_name}{S.reset} {S.green}engaged (pid {pid_txt}).{S.reset}")
        return True, msg, pids

    msg = "launch dispatched, but no daemon appeared (check 'cli logs')"
    if not quiet:
        print(f"{S.yellow}󰀦 {msg}{S.reset}")
    return False, msg, []


def launch_shell(shell_name: str, force: bool = False, quiet: bool = False) -> Tuple[bool, str, List[int]]:
    if in_flatpak():
        msg = flatpak_block_message(f"launch {shell_name}")
        if not quiet:
            print(f"{S.red}󰅚 {msg}{S.reset}", file=sys.stderr)
        return False, msg, []

    if in_gnome_session() and not force:
        msg = (
            "quickshell / brain_shell require a wlr-layer-shell compositor (hyprland); "
            "gnome mutter lacks layer-shell and turns panels into white windows. pass --force to override."
        )
        if not quiet:
            print(f"{S.yellow}󰀦 {msg}{S.reset}", file=sys.stderr)
        return False, msg, []

    if has_no_new_privs() and not force:
        msg = (
            f"refusing to launch {shell_name} under nonewprivs=1: "
            "setuid unix_chkpwd fails inside sandboxed shells and bricks lockscreen unlock "
            "(run from a normal terminal, or pass --force)."
        )
        if not quiet:
            print(f"{S.red}󰅚 {msg}{S.reset}", file=sys.stderr)
        return False, msg, []

    if not shutil.which("qs"):
        msg = "'qs' binary not found in path."
        if not quiet:
            print(f"{S.red}󰅚 {msg}{S.reset}", file=sys.stderr)
        return False, msg, []

    if shell_name == "brain_shell":
        brain_path = get_brain_shell_dir()
        if not brain_path.is_dir():
            msg = f"brain_shell directory not found at {brain_path}"
            if not quiet:
                print(f"{S.red}󰅚 {msg}{S.reset}", file=sys.stderr)
            return False, msg, []
        cmd = wrap_uwsm(["qs", "-d", "-p", str(brain_path)])
    else:
        cmd = wrap_uwsm(["qs", "-d"])

    if not quiet:
        print(f"{S.cyan}󰄛 launching {S.bold}{shell_name}{S.reset}...")

    old_pids = set(get_running_pids())
    ok, err = launch_detached(cmd)
    if not ok:
        msg = f"error launching {shell_name}: {err}"
        if not quiet:
            print(f"{S.red}󰅚 {msg}{S.reset}", file=sys.stderr)
        return False, msg, []

    return _wait_for_qs_boot(shell_name, old_pids, quiet=quiet)


def switch_shell(target_arg: str, force: bool = False, quiet: bool = False) -> Tuple[bool, str]:
    if in_flatpak():
        t = target_arg.strip().lower()
        act_lbl = "reload" if t in ("restart", "reload", "r") else f"switch shell ({target_arg})"
        msg = flatpak_block_message(act_lbl)
        if not quiet:
            print(f"{S.red}󰅚 {msg}{S.reset}", file=sys.stderr)
        return False, msg

    if in_gnome_session():
        t = target_arg.strip().lower()
        if t in ("restart", "reload", "r"):
            ok, msg = _reload_gnome_theme()
            if not quiet:
                stream = sys.stdout if ok else sys.stderr
                col = S.green if ok else S.red
                icon = "󰄲" if ok else "󰅚"
                print(f"{col}{icon} {msg}{S.reset}", file=stream)
            return ok, msg
        msg = "quickshell / brain_shell switch is hyprland-only; use 'cli reload' to refresh gnome matugen themes."
        if not quiet:
            print(f"{S.yellow}󰀦 {msg}{S.reset}", file=sys.stderr)
        return False, msg

    current = get_current_shell()
    target = normalize_shell_target(target_arg, current)
    if not target:
        msg = f"unknown shell target '{target_arg}'. use 'quickshell' or 'brain_shell'."
        if not quiet:
            print(f"{S.red}error:{S.reset} {msg}", file=sys.stderr)
        return False, msg

    if has_no_new_privs() and not force:
        msg = (
            f"refusing to reload into {target} under nonewprivs=1: "
            "keeping host shell alive so lockscreen unix_chkpwd keeps setuid permissions."
        )
        if not quiet:
            print(f"{S.red}󰅚 {msg}{S.reset}", file=sys.stderr)
        return False, msg

    if not shutil.which("qs"):
        msg = "'qs' binary not found; refusing to kill active shell."
        if not quiet:
            print(f"{S.red}󰅚 {msg}{S.reset}", file=sys.stderr)
        return False, msg

    if target == "brain_shell" and not get_brain_shell_dir().is_dir():
        msg = f"brain_shell directory not found at {get_brain_shell_dir()}; keeping {current} alive."
        if not quiet:
            print(f"{S.red}󰅚 {msg}{S.reset}", file=sys.stderr)
        return False, msg

    if not quiet:
        print(f"{S.magenta}󰑐 switching shell:{S.reset} {S.dim}{current}{S.reset} -> {S.bold}{S.cyan}{target}{S.reset}")

    if target == "quickshell" and _systemd_qs_active():
        old_pids = set(get_running_pids())
        if not quiet:
            print(f"{S.cyan}󰄛 restarting {S.bold}quickshell.service{S.reset} via systemd...")
        svc_ok, svc_err = _systemctl_user("restart", "quickshell.service", timeout=10.0)
        if not svc_ok:
            msg = f"quickshell.service restart failed: {svc_err or 'systemctl error'}"
            if not quiet:
                print(f"{S.red}󰅚 {msg}{S.reset}", file=sys.stderr)
            return False, msg
        clean_stale_runtime_dirs()
        ok, msg, _ = _wait_for_qs_boot(target, old_pids, quiet=quiet)
        if ok:
            set_current_shell(target)
        return ok, msg

    kill_running_shell(quiet=quiet)
    ok, msg, _ = launch_shell(target, force=force, quiet=quiet)
    if ok:
        set_current_shell(target)
    return ok, msg
