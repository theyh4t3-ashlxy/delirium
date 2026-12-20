from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path
from typing import List, Sequence, Tuple

from _cli_ui import (
    flatpak_app_id,
    flatpak_info,
    in_flatpak,
    in_gnome_session,
    render_kv_tree as _ui_render_kv_tree,
    term_size,
)

from .core import (
    CONFIG_DIR,
    HOME,
    S,
    SCRIPT_DIR,
    USER_PREFS_FILE,
    _dconf_read,
    _gdbus_call,
    _get_ptyxis_palette,
    _read_settings_conf,
    _reload_gnome_theme,
    clean_stale_runtime_dirs,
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
    render_box,
    runtime_by_pid_dir,
    summarize_log,
    tail_lines,
)


class CheckResult:
    __slots__ = ("status", "area", "detail", "fixable")

    def __init__(self, status: str, area: str, detail: str, fixable: bool = False):
        self.status = status
        self.area = area
        self.detail = detail
        self.fixable = fixable

    def to_dict(self) -> dict:
        return {
            "status": self.status,
            "area": self.area,
            "detail": self.detail,
            "fixable": self.fixable,
        }


def collect_status() -> dict:
    in_gnome = in_gnome_session()
    configured = "gnome" if in_gnome else get_current_shell()
    pids = [] if in_gnome else get_running_pids()
    detected = "gnome" if in_gnome else detect_running_shell(pids)
    log_path = None if in_gnome else latest_runtime_log(pids if pids else None)
    loaded, err_cnt, warn_cnt, err_lines = (True, 0, 0, []) if in_gnome else summarize_log(log_path)
    cfg = _read_settings_conf()
    curr_wall = HOME / ".curr_wall"
    if curr_wall.is_symlink() and not curr_wall.exists():
        wp_label = f"broken symlink -> {os.readlink(curr_wall)}"
    elif curr_wall.exists():
        wp_label = str(curr_wall.resolve())
    else:
        wp_label = cfg.get("currentWallpaper", "unknown")

    ptyxis_pal = _get_ptyxis_palette() if (in_gnome or shutil.which("ptyxis")) else ""
    gnome_theme = _dconf_read("/org/gnome/shell/extensions/user-theme/name") if in_gnome else ""
    gnome_accent = _dconf_read("/org/gnome/desktop/interface/accent-color") if in_gnome else ""
    fp_active = in_flatpak()
    fp_id = flatpak_app_id() if fp_active else ""

    return {
        "desktop": desktop_env_name(),
        "flatpak": fp_active,
        "flatpak_id": fp_id,
        "gnome": in_gnome,
        "gnome_theme": gnome_theme,
        "gnome_accent": gnome_accent,
        "ptyxis_palette": ptyxis_pal,
        "configured_shell": configured,
        "running_shell": detected,
        "mismatch": bool(not in_gnome and detected and detected != configured),
        "pids": pids,
        "ram_mb": get_proc_ram_mb(pids),
        "uptime": get_proc_uptime(pids),
        "loaded": loaded,
        "log_path": str(log_path) if log_path else None,
        "log_errors": err_cnt,
        "log_warns": warn_cnt,
        "recent_errors": err_lines,
        "mode": cfg.get("matugenMode", "dark"),
        "scheme": cfg.get("matugenScheme", "scheme-tonal-spot"),
        "wallpaper": wp_label,
        "brain_dir": str(get_brain_shell_dir()),
        "brain_exists": get_brain_shell_dir().is_dir(),
        "qs_dir": str(SCRIPT_DIR.parent),
        "uwsm_active": is_uwsm_active(),
        "no_new_privs": has_no_new_privs(),
        "stale_runtime_dirs": len(find_stale_runtime_entries()),
    }


def collect_flatpak() -> dict:
    fp_active = in_flatpak()
    info = flatpak_info() if fp_active else {}
    app_id = info.get("id", "") or ("flatpak sandbox" if fp_active else "")
    fp_bin = shutil.which("flatpak")
    host_apps: List[dict] = []
    fp_ver = info.get("version", "")

    if fp_bin and not fp_active:
        try:
            rv = subprocess.run(["flatpak", "--version"], capture_output=True, text=True, timeout=2)
            if rv.returncode == 0 and rv.stdout.strip():
                fp_ver = rv.stdout.strip()
        except Exception:
            pass
        try:
            rl = subprocess.run(
                ["flatpak", "list", "--app", "--columns=name,application,version"],
                capture_output=True,
                text=True,
                timeout=3,
            )
            if rl.returncode == 0:
                for raw in rl.stdout.splitlines():
                    parts = raw.split("\t")
                    if parts and parts[0].strip():
                        host_apps.append({
                            "name": parts[0].strip(),
                            "id": parts[1].strip() if len(parts) > 1 else "",
                            "version": parts[2].strip() if len(parts) > 2 else "",
                        })
        except Exception:
            pass

    gtk3_sync = (CONFIG_DIR / "gtk-3.0" / "matugen.css").exists()
    gtk4_sync = (CONFIG_DIR / "gtk-4.0" / "matugen.css").exists()
    dbus_addr = os.environ.get("DBUS_SESSION_BUS_ADDRESS", "")
    return {
        "sandboxed": fp_active,
        "app_id": app_id,
        "runtime": info.get("runtime", ""),
        "flatpak_version": fp_ver,
        "no_new_privs": has_no_new_privs(),
        "dbus_bus": dbus_addr,
        "flatpak_cli": bool(fp_bin),
        "gtk3_matugen": gtk3_sync,
        "gtk4_matugen": gtk4_sync,
        "apps": host_apps,
    }


def collect_doctor() -> List[CheckResult]:
    checks: List[CheckResult] = []
    st = collect_status()
    in_gnome = bool(st.get("gnome"))
    fp_active = bool(st.get("flatpak"))

    if fp_active:
        fp_id = st.get("flatpak_id") or "flatpak sandbox"
        checks.append(CheckResult(
            "warn",
            "flatpak",
            f"running inside {fp_id}: inspection works, but host/ipc/shell actions require your native terminal",
        ))
    else:
        fp_installed = bool(shutil.which("flatpak"))
        checks.append(CheckResult(
            "ok",
            "flatpak",
            "native host session (flatpak runtime available)" if fp_installed else "native host session",
        ))

    if in_gnome:
        ok_gs, gs_out, _ = _gdbus_call(
            "org.gnome.Shell",
            "/org/gnome/Shell",
            "org.freedesktop.DBus.Properties.Get",
            "org.gnome.Shell",
            "ShellVersion",
            timeout=2.0,
        )
        ver_m = re.search(r"'([^']+)'", gs_out) if ok_gs else None
        checks.append(CheckResult(
            "ok" if ok_gs else "warn",
            "gnome-shell",
            f"gnome {ver_m.group(1).lower()} session active" if ver_m else "gnome session active (shell dbus unreachable)",
        ))

        shell_theme = st.get("gnome_theme") or "unset"
        gs_css = HOME / ".local" / "share" / "themes" / "Matugen" / "gnome-shell" / "gnome-shell.css"
        if gs_css.exists() and shell_theme == "Matugen":
            checks.append(CheckResult("ok", "shell-theme", f"user-theme={shell_theme.lower()} · accent={st.get('gnome_accent') or 'default'}"))
        elif gs_css.exists():
            checks.append(CheckResult("warn", "shell-theme", f"matugen css exists but user-theme='{shell_theme.lower()}' (run 'cli reload')", fixable=True))
        else:
            checks.append(CheckResult("warn", "shell-theme", "~/.local/share/themes/Matugen/gnome-shell/gnome-shell.css missing"))

        gtk4_ok = (CONFIG_DIR / "gtk-4.0" / "matugen.css").exists()
        gtk3_ok = (CONFIG_DIR / "gtk-3.0" / "matugen.css").exists()
        checks.append(CheckResult(
            "ok" if (gtk4_ok and gtk3_ok) else "warn",
            "gtk-colors",
            "gtk-3.0 & gtk-4.0 matugen.css present" if (gtk4_ok and gtk3_ok) else f"gtk3={gtk3_ok} gtk4={gtk4_ok}",
        ))
    else:
        if fp_active:
            checks.append(CheckResult("warn", "qs-binary", "hidden inside flatpak sandbox (use your native terminal)"))
        elif not shutil.which("qs"):
            checks.append(CheckResult("fail", "qs-binary", "'qs' not found on path"))
        elif st["pids"]:
            pid_str = ", ".join(map(str, st["pids"]))
            shell_lbl = st["running_shell"] or st["configured_shell"]
            detail = f"{shell_lbl} running (pid {pid_str}) · loaded={st['loaded']} · errors={st['log_errors']}"
            if st["mismatch"]:
                detail += f" (cache says {st['configured_shell']})"
                status = "warn"
            elif st["loaded"] and st["log_errors"] == 0:
                status = "ok"
            elif st["loaded"]:
                status = "warn"
            else:
                status = "fail"
            checks.append(CheckResult(status, "shell", detail))
        else:
            checks.append(CheckResult("fail", "shell", f"{st['configured_shell']} is not running (run 'cli reload')"))

        if not fp_active and st["pids"] and shutil.which("qs"):
            prof = str(get_brain_shell_dir()) if (st["running_shell"] == "brain_shell" and st["brain_exists"]) else None
            cmd = ["qs", "ipc"] + (["-p", prof] if prof else []) + ["show"]
            try:
                r = subprocess.run(cmd, capture_output=True, text=True, timeout=1.5)
                if r.returncode == 0:
                    targets = sum(1 for ln in r.stdout.splitlines() if ln.strip().startswith("target "))
                    checks.append(CheckResult("ok", "ipc", f"responsive ({targets} targets exported)" if targets else "responsive"))
                else:
                    raw_err = (r.stderr or "").strip() or (r.stdout or "").strip() or "ipc show failed"
                    first_err = raw_err.splitlines()[0]
                    checks.append(CheckResult("warn", "ipc", first_err))
            except subprocess.TimeoutExpired:
                checks.append(CheckResult("fail", "ipc", "shell ipc timed out (daemon may be wedged)"))
            except Exception as e:
                checks.append(CheckResult("warn", "ipc", str(e)))

        if fp_active:
            checks.append(CheckResult("warn", "privileges", "flatpak sandbox sets nonewprivs=1 (switch/reload blocked here)"))
        elif st["no_new_privs"]:
            checks.append(CheckResult("warn", "privileges", "nonewprivs=1 active (reloads blocked to protect lockscreen auth)"))
        else:
            checks.append(CheckResult("ok", "privileges", "nonewprivs=0 (setuid lockscreen unlock ok)"))

        bdir = get_brain_shell_dir()
        checks.append(CheckResult(
            "ok" if bdir.is_dir() else "warn",
            "brain_shell",
            f"{bdir}" + ("" if bdir.is_dir() else " (missing)"),
        ))

        stale_cnt = st["stale_runtime_dirs"]
        if stale_cnt == 0:
            checks.append(CheckResult("ok", "runtime-dirs", "no stale quickshell pid dirs"))
        else:
            checks.append(CheckResult(
                "warn",
                "runtime-dirs",
                f"{stale_cnt} stale dead pid dir(s) in {runtime_by_pid_dir()} (run 'cli doctor --fix')",
                fixable=True,
            ))

        if fp_active:
            checks.append(CheckResult("warn", "hyprland", "socket & hyprctl unreachable inside flatpak sandbox"))
        else:
            try:
                r = subprocess.run(["hyprctl", "version"], capture_output=True, text=True, timeout=2)
                checks.append(CheckResult("ok" if r.returncode == 0 else "warn", "hyprland", "socket active" if r.returncode == 0 else "hyprctl returned non-zero"))
            except Exception:
                checks.append(CheckResult("warn", "hyprland", "hyprctl unavailable or outside session"))

    ptyxis_bin = shutil.which("ptyxis")
    ptyxis_pal_file = HOME / ".local" / "share" / "org.gnome.Ptyxis" / "palettes" / "matugen.palette"
    ptyxis_pal = st.get("ptyxis_palette") or "unset"
    if ptyxis_bin and ptyxis_pal_file.exists() and ptyxis_pal == "matugen":
        checks.append(CheckResult("ok", "ptyxis", "native binary + matugen.palette active"))
    elif ptyxis_bin:
        checks.append(CheckResult(
            "warn" if in_gnome else "ok",
            "ptyxis",
            f"native binary ok · palette={ptyxis_pal} · file={'yes' if ptyxis_pal_file.exists() else 'no'}",
            fixable=ptyxis_pal_file.exists() and ptyxis_pal != "matugen",
        ))
    elif in_gnome and not fp_active:
        checks.append(CheckResult("warn", "ptyxis", "native ptyxis not on path yet (run 'rebuild')"))

    if fp_active:
        checks.append(CheckResult("warn", "pipewire", "wpctl masked by flatpak container (check from native terminal)"))
    else:
        try:
            r = subprocess.run(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"], capture_output=True, text=True, timeout=2)
            checks.append(CheckResult("ok" if r.returncode == 0 else "warn", "pipewire", r.stdout.strip() if r.returncode == 0 else "no default audio sink"))
        except Exception:
            checks.append(CheckResult("warn", "pipewire", "wpctl missing"))

    curr_wall = HOME / ".curr_wall"
    if curr_wall.is_symlink() and not curr_wall.exists():
        checks.append(CheckResult("warn", "wallpaper", f"~/.curr_wall is a broken symlink -> {os.readlink(curr_wall)}"))
    elif curr_wall.exists():
        checks.append(CheckResult("ok", "wallpaper", curr_wall.resolve().name))
    else:
        checks.append(CheckResult("warn", "wallpaper", "~/.curr_wall missing"))

    kitty_colors = CONFIG_DIR / "kitty" / "colors.conf"
    if kitty_colors.exists():
        kc = kitty_colors.read_text(encoding="utf-8", errors="ignore")
        c0 = re.search(r"^color0\s+(#[0-9a-fA-F]{6})", kc, re.M)
        c15 = re.search(r"^color15\s+(#[0-9a-fA-F]{6})", kc, re.M)
        if c0 and c15 and c0.group(1).lower() != c15.group(1).lower():
            checks.append(CheckResult("ok", "kitty-ansi", f"color0={c0.group(1)} color15={c15.group(1)}"))
        else:
            checks.append(CheckResult("warn", "kitty-ansi", "ansi fg/bg collapsed; run 'cli wp reload'"))
    else:
        checks.append(CheckResult("fail", "kitty-ansi", "~/.config/kitty/colors.conf missing"))

    btop_conf = CONFIG_DIR / "btop" / "btop.conf"
    if btop_conf.exists():
        bc = btop_conf.read_text(encoding="utf-8", errors="ignore")
        tm = re.search(r'^color_theme\s*=\s*"([^"]+)"', bc, re.M)
        ft = re.search(r"^force_tty\s*=\s*(\w+)", bc, re.M)
        theme_val = tm.group(1) if tm else "?"
        ftty_val = ft.group(1) if ft else "?"
        is_link = btop_conf.is_symlink() or btop_conf.parent.is_symlink()
        checks.append(CheckResult(
            "ok" if (is_link and ftty_val == "false") else "warn",
            "btop",
            f"theme={theme_val} force_tty={ftty_val} symlink={is_link}",
        ))
    else:
        checks.append(CheckResult("warn", "btop", "~/.config/btop/btop.conf missing"))

    broken = [m for m in ("zsh", "kitty", "nvim", "yazi", "btop", "fastfetch", "matugen") if not (CONFIG_DIR / m).exists()]
    checks.append(CheckResult(
        "ok" if not broken else "warn",
        "symlinks",
        "all core app configs linked" if not broken else f"missing: {', '.join(broken)}",
    ))

    if USER_PREFS_FILE.exists():
        zwc_cnt = len(list((CONFIG_DIR / "zsh").glob("*.zwc")))
        checks.append(CheckResult("ok", "zsh", f"prefs loaded · {zwc_cnt} .zwc bytecode files"))
    else:
        checks.append(CheckResult("warn", "zsh", f"{USER_PREFS_FILE} missing"))

    return checks


def build_status_lines(st: dict) -> List[str]:
    rows: List[Tuple[str, str]] = []
    if st.get("flatpak"):
        fp_id = st.get("flatpak_id") or "flatpak sandbox"
        rows.append((
            "sandbox",
            f"{S.yellow}󰏖 flatpak ({fp_id}){S.reset} {S.dim}· read-only; host actions need native terminal{S.reset}",
        ))

    if st.get("gnome"):
        shell_theme = st.get("gnome_theme") or "default"
        accent = st.get("gnome_accent") or "default"
        ptyxis_pal = st.get("ptyxis_palette") or "unset"
        rows.extend([
            ("desktop", f"{S.green}{S.bold}gnome{S.reset} {S.dim}(wayland){S.reset}"),
            ("gnome shell", f"user-theme={S.cyan}{shell_theme}{S.reset} {S.dim}·{S.reset} accent={S.magenta}{accent}{S.reset}"),
            ("ptyxis palette", f"{S.green if ptyxis_pal == 'matugen' else S.yellow}{ptyxis_pal}{S.reset}"),
            ("theme", f"{S.blue}{st['mode']}{S.reset} {S.dim}·{S.reset} {S.magenta}{st['scheme']}{S.reset}"),
            ("wallpaper", str(st["wallpaper"])),
        ])
        return _ui_render_kv_tree(rows, key_width=16, style=S)

    pids = st["pids"]
    if pids:
        pid_str = f"{S.green}{', '.join(map(str, pids))}{S.reset}"
        ram = f" · {st['ram_mb']} mb" if st["ram_mb"] is not None else ""
        up = f" · up {st['uptime']}" if st["uptime"] != "-" else ""
        health = f"{S.green}loaded{S.reset}" if st["loaded"] else f"{S.yellow}starting/unverified{S.reset}"
        if st["log_errors"]:
            health += f" · {S.red}{st['log_errors']} err{S.reset}"
        runtime_val = f"{pid_str}{ram}{up} ({health})"
    else:
        runtime_val = f"{S.red}inactive / dead{S.reset}"

    shell_val = f"{S.yellow}{S.bold}{st['configured_shell']}{S.reset}"
    if st["mismatch"]:
        shell_val += f" {S.red}(running: {st['running_shell']}){S.reset}"

    rows.extend([
        ("active shell", shell_val),
        ("runtime", runtime_val),
        ("theme", f"{S.blue}{st['mode']}{S.reset} {S.dim}·{S.reset} {S.magenta}{st['scheme']}{S.reset}"),
        ("wallpaper", str(st["wallpaper"])),
        ("session wrap", "uwsm active" if st["uwsm_active"] else "direct"),
        ("brain path", f"{S.dim}{st['brain_dir']}{S.reset}" + ("" if st["brain_exists"] else f" {S.yellow}(missing){S.reset}")),
        ("quickshell", f"{S.dim}{st['qs_dir']}{S.reset}"),
    ])
    lines = _ui_render_kv_tree(rows, key_width=15, style=S)
    if st["no_new_privs"] and not st.get("flatpak"):
        lines.append(f" {S.yellow}󰀦 nonewprivs=1 detected: reloads guarded to protect lockscreen auth.{S.reset}")
    if st["stale_runtime_dirs"]:
        lines.append(f" {S.yellow}󰀦 {st['stale_runtime_dirs']} stale runtime pid dir(s) — run 'cli clean'.{S.reset}")
    return lines


def build_flatpak_lines(fp: dict) -> List[str]:
    sandbox_badge = (
        f"{S.yellow}󰏖 sandboxed ({fp['app_id']}){S.reset}"
        if fp.get("sandboxed")
        else f"{S.green}● native host environment{S.reset}"
    )
    rows: List[Tuple[str, str]] = [
        ("environment", sandbox_badge),
        ("flatpak ver", fp.get("flatpak_version") or (S.dim + "unknown" + S.reset)),
    ]
    if fp.get("runtime"):
        rows.append(("runtime", fp["runtime"]))
    rows.append(("privileges", f"{S.yellow}nonewprivs=1{S.reset}" if fp.get("no_new_privs") else f"{S.green}nonewprivs=0{S.reset}"))
    bus = fp.get("dbus_bus") or "unset"
    bus_col = S.yellow if "/run/flatpak/bus" in bus else S.dim
    rows.append(("session bus", f"{bus_col}{bus}{S.reset}"))
    gtk3 = f"{S.green}synced{S.reset}" if fp.get("gtk3_matugen") else f"{S.yellow}missing{S.reset}"
    gtk4 = f"{S.green}synced{S.reset}" if fp.get("gtk4_matugen") else f"{S.yellow}missing{S.reset}"
    rows.append(("gtk themes", f"gtk3={gtk3} {S.dim}·{S.reset} gtk4={gtk4}"))
    apps = fp.get("apps") or []
    if fp.get("sandboxed"):
        rows.append(("allowed cmds", "status, theme, doctor, logs, flatpak, wx, ui, help"))
        rows.append(("blocked cmds", f"{S.yellow}shell/ipc/audio/capture/pwr/net (use native terminal){S.reset}"))
    elif fp.get("flatpak_cli"):
        rows.append(("installed apps", f"{len(apps)} app(s)"))
        for idx, app in enumerate(apps[:8]):
            ver = f" {S.dim}({app['version']}){S.reset}" if app.get("version") else ""
            rows.append(("" if idx > 0 else "apps", f"{S.cyan}{app['name']}{S.reset} {S.dim}{app['id']}{S.reset}{ver}"))
        if len(apps) > 8:
            rows.append(("", f"{S.dim}... +{len(apps) - 8} more{S.reset}"))
    else:
        rows.append(("flatpak cli", f"{S.dim}not on path{S.reset}"))
    return _ui_render_kv_tree(rows, key_width=15, style=S)


def show_flatpak(as_json: bool = False):
    fp = collect_flatpak()
    if as_json:
        print(json.dumps(fp, indent=2))
        return
    cols, _ = term_size()
    w = min(cols, 92)
    title = f"{S.cyan}{S.bold}󰏖 flatpak · sandbox & integration{S.reset}"
    border = S.yellow if fp.get("sandboxed") else S.cyan
    print("\n".join(render_box(build_flatpak_lines(fp), width=w, title=title, border_color=border)))


def build_doctor_lines(checks: Sequence[CheckResult]) -> Tuple[List[str], int, int, int]:
    ok_cnt = warn_cnt = fail_cnt = 0
    lines: List[str] = []
    for c in checks:
        if c.status == "ok":
            ok_cnt += 1
            badge = f"{S.green}󰄲 ok  {S.reset}"
        elif c.status == "warn":
            warn_cnt += 1
            badge = f"{S.yellow}󰀦 warn{S.reset}"
        else:
            fail_cnt += 1
            badge = f"{S.red}󰅚 fail{S.reset}"
        lines.append(f" {badge}  {S.bold}{c.area:<14}{S.reset} {c.detail}")
    return lines, ok_cnt, warn_cnt, fail_cnt


def show_status(as_json: bool = False):
    st = collect_status()
    if as_json:
        print(json.dumps(st, indent=2))
        return
    cols, _ = term_size()
    w = min(cols, 92)
    title = f"{S.cyan}{S.bold}󰄛 desktop shell status{S.reset}"
    print("\n".join(render_box(build_status_lines(st), width=w, title=title, border_color=S.cyan)))


def run_doctor(fix: bool = False, as_json: bool = False):
    if fix:
        cleaned = clean_stale_runtime_dirs()
        if not as_json and cleaned:
            print(f"{S.green}󰄲 cleaned {cleaned} stale runtime pid dir(s).{S.reset}")
        if in_gnome_session():
            ok, msg = _reload_gnome_theme()
            if not as_json:
                col = S.green if ok else S.yellow
                print(f"{col}󰄲 {msg}{S.reset}")

    checks = collect_doctor()
    if as_json:
        payload = {
            "checks": [c.to_dict() for c in checks],
            "summary": {
                "ok": sum(1 for c in checks if c.status == "ok"),
                "warn": sum(1 for c in checks if c.status == "warn"),
                "fail": sum(1 for c in checks if c.status == "fail"),
            },
        }
        print(json.dumps(payload, indent=2))
        if payload["summary"]["fail"] > 0:
            sys.exit(1)
        return

    lines, ok_cnt, warn_cnt, fail_cnt = build_doctor_lines(checks)
    cols, _ = term_size()
    w = min(cols, 100)
    title = f"{S.cyan}{S.bold}󰚰 cli doctor · desktop & terminal health{S.reset}"
    footer = f"{S.green}{ok_cnt} ok{S.reset} {S.dim}·{S.reset} {S.yellow}{warn_cnt} warn{S.reset} {S.dim}·{S.reset} {S.red}{fail_cnt} fail{S.reset}"
    border = S.red if fail_cnt else (S.yellow if warn_cnt else S.green)
    print("\n".join(render_box(lines, width=w, title=title, footer=footer, border_color=border)))
    if fail_cnt > 0:
        sys.exit(1)


def follow_log_colored(log_path: Path, errors_only: bool = False):
    print(f"{S.dim}tailing {log_path} (ctrl+c to stop)...{S.reset}")
    cur_path = log_path
    try:
        fh = cur_path.open("r", encoding="utf-8", errors="ignore")
        try:
            for ln in tail_lines(cur_path, 25):
                if errors_only and not (" ERROR:" in ln or " FATAL:" in ln or " Fatal:" in ln or " WARN:" in ln):
                    continue
                print(format_log_line(ln))
            fh.seek(0, os.SEEK_END)
            last_probe = time.monotonic()
            while True:
                line = fh.readline()
                if line:
                    s = line.rstrip("\r\n")
                    if not errors_only or (" ERROR:" in s or " FATAL:" in s or " Fatal:" in s or " WARN:" in s):
                        print(format_log_line(s), flush=True)
                    continue

                # if quickshell restarts underneath us, hop onto the new pid's log seamlessly
                now = time.monotonic()
                if now - last_probe >= 1.2:
                    last_probe = now
                    newer = latest_runtime_log(get_running_pids() or None)
                    if newer and newer != cur_path and newer.exists():
                        fh.close()
                        cur_path = newer
                        fh = cur_path.open("r", encoding="utf-8", errors="ignore")
                        print(f"{S.dim}── switched log -> {cur_path.parent.name} ──{S.reset}", flush=True)
                        continue
                time.sleep(0.12)
        finally:
            fh.close()
    except KeyboardInterrupt:
        pass


def show_logs(args: Sequence[str]):
    pids = get_running_pids()
    log_path = latest_runtime_log(pids if pids else None)
    if not log_path:
        print(f"{S.yellow}󰀦 no runtime quickshell log found.{S.reset}", file=sys.stderr)
        sys.exit(1)

    errors_only = any(a in ("-e", "--errors", "errors") for a in args)
    if any(a in ("-f", "--follow", "follow") for a in args):
        follow_log_colored(log_path, errors_only=errors_only)
        return

    n = 40
    for a in args:
        if a.isdigit():
            n = max(1, int(a))
        elif a.startswith("-") and a[1:].isdigit():
            n = max(1, int(a[1:]))

    raw_lines = tail_lines(log_path, n * 4 if errors_only else n)
    if errors_only:
        raw_lines = [ln for ln in raw_lines if " ERROR:" in ln or " FATAL:" in ln or " Fatal:" in ln or " WARN:" in ln][-n:]

    cols, _ = term_size()
    w = min(cols, 110)
    fmt = [f" {format_log_line(ln)}" for ln in raw_lines] or [f" {S.dim}(no matching log entries){S.reset}"]
    tag = "errors/warns" if errors_only else f"last {len(raw_lines)} lines"
    title = f"{S.cyan}{S.bold}󰍉 quickshell log{S.reset} {S.dim}({log_path.parent.name} · {tag}){S.reset}"
    print("\n".join(render_box(fmt, width=w, title=title, border_color=S.cyan)))
