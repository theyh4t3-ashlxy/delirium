from __future__ import annotations

import fcntl
import os
import re
import shlex
import shutil
import stat
import subprocess
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

from _cli_ui import (
    Style,
    clip_ansi as _ui_clip_ansi,
    in_gnome_session,
    pad_ansi as _ui_pad_ansi,
    render_box as _ui_render_box,
    should_color as _ui_should_color,
)


def _xdg_dir(env_name: str, default_path: Path) -> Path:
    val = os.environ.get(env_name, "").strip()
    return Path(os.path.expanduser(val)) if val else default_path


HOME = Path.home()
CACHE_DIR = _xdg_dir("XDG_CACHE_HOME", HOME / ".cache")
CONFIG_DIR = _xdg_dir("XDG_CONFIG_HOME", HOME / ".config")
STATE_DIR = _xdg_dir("XDG_STATE_HOME", HOME / ".local" / "state")
CACHE_FILE = CACHE_DIR / "current_shell"
SCRIPT_DIR = Path(__file__).resolve().parent.parent
DOTFILES_DIR = HOME / ".local" / "share" / "dotfiles"
USER_PREFS_FILE = CONFIG_DIR / "zsh" / "user_prefs.conf"

BRAIN_CANDIDATES = [
    HOME / ".local" / "src" / "Brain_Shell",
    HOME / ".config" / "Brain_Shell",
]

SHELL_PROC_NAMES = ("quickshell", ".quickshell-wra", "qs")

S = Style(enabled=True)


def configure_color(force_color: Optional[bool] = None):
    S.enabled = _ui_should_color(force_color)


def clip_ansi(text: str, max_width: int, ellipsis: str = "…") -> str:
    return _ui_clip_ansi(text, max_width, ellipsis=ellipsis, style=S)


def pad_ansi(text: str, width: int, align: str = "left") -> str:
    return _ui_pad_ansi(text, width, align=align, style=S)


def render_box(
    lines: Sequence[str],
    width: int,
    title: str = "",
    footer: str = "",
    border_color: Optional[str] = None,
    scroll_info: Optional[Tuple[int, int, int]] = None,
    title_align: str = "left",
) -> List[str]:
    return _ui_render_box(
        lines,
        width=width,
        title=title,
        footer=footer,
        style=S,
        border_color=border_color if border_color is not None else S.dim,
        scroll_info=scroll_info,
        title_align=title_align,
    )


def _atomic_write_text(path: Path, text: str):
    import tempfile

    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(text)
        os.replace(tmp_name, path)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def get_brain_shell_dir() -> Path:
    env_dir = os.environ.get("BRAIN_SHELL_DIR")
    if env_dir:
        p = Path(env_dir).expanduser()
        if p.is_dir():
            return p
    for p in BRAIN_CANDIDATES:
        if p.is_dir():
            return p
    return BRAIN_CANDIDATES[0]


def get_current_shell() -> str:
    if CACHE_FILE.exists():
        try:
            val = CACHE_FILE.read_text(encoding="utf-8").strip()
            if val in ("quickshell", "brain_shell"):
                return val
        except OSError:
            pass
    return "quickshell"


def set_current_shell(target: str):
    _atomic_write_text(CACHE_FILE, target + "\n")


def _strip_inline_comment(val: str) -> str:
    quote: Optional[str] = None
    escaped = False
    for i, ch in enumerate(val):
        if escaped:
            escaped = False
            continue
        if ch == "\\" and quote != "'":
            escaped = True
            continue
        if ch in ('"', "'"):
            if quote is None:
                quote = ch
            elif quote == ch:
                quote = None
            continue
        if ch == "#" and quote is None and i > 0 and val[i - 1].isspace():
            return val[:i].rstrip()
    return val


def _read_kv_file(path: Path) -> Dict[str, str]:
    data: Dict[str, str] = {}
    if not path.is_file():
        return data
    try:
        for raw in path.read_text(encoding="utf-8", errors="ignore").splitlines():
            s = raw.strip()
            if not s or s.startswith("#") or "=" not in s:
                continue
            k, v = s.split("=", 1)
            k = k.strip()
            if k.startswith("export "):
                k = k[7:].strip()
            v = _strip_inline_comment(v).strip()
            # only strip matching outer quotes so values like "don't" keep their inner apostrophe
            if len(v) >= 2 and v[0] == v[-1] and v[0] in ('"', "'"):
                v = v[1:-1]
            data[k] = v
    except OSError:
        pass
    return data


def _read_settings_conf() -> Dict[str, str]:
    for p in (STATE_DIR / "quickshell" / "settings.conf", CONFIG_DIR / "quickshell" / "settings.conf"):
        if p.exists():
            return _read_kv_file(p)
    return {}


def _read_user_prefs() -> Dict[str, str]:
    return _read_kv_file(USER_PREFS_FILE)


def desktop_env_name() -> str:
    if in_gnome_session():
        return "gnome"
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") or "hyprland" in os.environ.get("XDG_CURRENT_DESKTOP", "").lower():
        return "hyprland"
    raw = os.environ.get("XDG_CURRENT_DESKTOP", "").strip().lower()
    return raw or "unknown"


def _dconf_read(path: str) -> str:
    if not shutil.which("dconf"):
        return ""
    try:
        r = subprocess.run(["dconf", "read", path], capture_output=True, text=True, timeout=1.5)
        if r.returncode == 0:
            v = r.stdout.strip()
            if len(v) >= 2 and v[0] == v[-1] and v[0] in ('"', "'"):
                v = v[1:-1]
            return v
    except Exception:
        pass
    return ""


def _gsettings_get(schema: str, key: str) -> str:
    if not shutil.which("gsettings"):
        return ""
    try:
        r = subprocess.run(["gsettings", "get", schema, key], capture_output=True, text=True, timeout=1.5)
        if r.returncode == 0:
            v = r.stdout.strip()
            if len(v) >= 2 and v[0] == v[-1] and v[0] in ('"', "'"):
                v = v[1:-1]
            return v
    except Exception:
        pass
    return ""


def _gsettings_set(schema: str, key: str, value: str) -> bool:
    if not shutil.which("gsettings"):
        return False
    try:
        r = subprocess.run(["gsettings", "set", schema, key, value], capture_output=True, text=True, timeout=2.0)
        return r.returncode == 0
    except Exception:
        return False


def _gdbus_call(dest: str, path: str, method: str, *args: str, timeout: float = 3.0) -> Tuple[bool, str, str]:
    if not shutil.which("gdbus"):
        return False, "", "'gdbus' not found on path"
    cmd = ["gdbus", "call", "--session", "--dest", dest, "--object-path", path, "--method", method, *args]
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return r.returncode == 0, r.stdout.strip(), r.stderr.strip()
    except Exception as e:
        return False, "", str(e)


def _sync_dnd_conf(enabled: bool):
    state_qs = STATE_DIR / "quickshell"
    state_qs.mkdir(parents=True, exist_ok=True, mode=0o700)
    if state_qs.is_symlink():
        raise OSError(f"refusing symlinked state directory: {state_qs}")
    os.chmod(state_qs, 0o700)
    lock_file = state_qs / ".wp_state.lock"
    conf_file = state_qs / "settings.conf"
    lock_fd = os.open(str(lock_file), os.O_CREAT | os.O_RDWR | getattr(os, "O_NOFOLLOW", 0), 0o600)
    try:
        lst = os.fstat(lock_fd)
        if not stat.S_ISREG(lst.st_mode):
            raise OSError("state lock is not a regular file")
        fcntl.flock(lock_fd, fcntl.LOCK_EX)
        try:
            if conf_file.is_symlink():
                raise OSError(f"refusing symlinked settings.conf: {conf_file}")
            # open with O_NOFOLLOW and write in-place to preserve FileView's watched inode
            cf_fd = os.open(str(conf_file), os.O_CREAT | os.O_RDWR | getattr(os, "O_NOFOLLOW", 0), 0o600)
            try:
                cst = os.fstat(cf_fd)
                if not stat.S_ISREG(cst.st_mode):
                    raise OSError("settings.conf is not a regular file")
                os.fchmod(cf_fd, 0o600)
                existing = b""
                while True:
                    chunk = os.read(cf_fd, 65536)
                    if not chunk:
                        break
                    existing += chunk
                lines = existing.decode("utf-8", errors="ignore").splitlines()
                target_val = "true" if enabled else "false"
                out = []
                updated = False
                for ln in lines:
                    if ln.startswith("dnd="):
                        if not updated:
                            out.append(f"dnd={target_val}")
                            updated = True
                    else:
                        out.append(ln)
                if not updated:
                    out.append(f"dnd={target_val}")
                payload = ("\n".join(out) + "\n").encode("utf-8")
                os.lseek(cf_fd, 0, os.SEEK_SET)
                os.ftruncate(cf_fd, 0)
                view = memoryview(payload)
                written = 0
                while written < len(view):
                    written += os.write(cf_fd, view[written:])
                os.fsync(cf_fd)
            finally:
                os.close(cf_fd)
        finally:
            fcntl.flock(lock_fd, fcntl.LOCK_UN)
    finally:
        os.close(lock_fd)


def _reload_gnome_theme() -> Tuple[bool, str]:
    hooks_dir = CONFIG_DIR / "matugen" / "post-hook-scripts"
    ran = []
    for name in ("gnome-theme-reload.zsh", "gtk-themes-reload.zsh", "ptyxis-theme-reload.zsh"):
        script = hooks_dir / name
        if script.exists():
            try:
                subprocess.run(["zsh", str(script)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5.0)
                ran.append(name.replace("-reload.zsh", ""))
            except Exception:
                pass
    if not ran:
        return False, f"no gnome reload hooks found in {hooks_dir}"
    return True, f"reloaded gnome hooks: {', '.join(ran)}"


def _get_ptyxis_palette() -> str:
    uuid = _dconf_read("/org/gnome/Ptyxis/default-profile-uuid")
    if not uuid:
        raw_list = _dconf_read("/org/gnome/Ptyxis/profile-uuids")
        m = re.search(r"'([0-9a-fA-F-]+)'", raw_list)
        uuid = m.group(1) if m else ""
    return _dconf_read(f"/org/gnome/Ptyxis/Profiles/{uuid}/palette") if uuid else ""



_UWSM_CACHE: Optional[bool] = None


def is_uwsm_active() -> bool:
    global _UWSM_CACHE
    if _UWSM_CACHE is not None:
        return _UWSM_CACHE
    if not shutil.which("uwsm"):
        _UWSM_CACHE = False
        return False
    if os.environ.get("UWSM_FINALIZE_VARNAMES"):
        _UWSM_CACHE = True
        return True
    try:
        r = subprocess.run(
            ["uwsm", "check", "is-active"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=1.0,
        )
        _UWSM_CACHE = r.returncode == 0
    except Exception:
        _UWSM_CACHE = False
    return _UWSM_CACHE


def wrap_uwsm(cmd: List[str]) -> List[str]:
    return ["uwsm", "app", "--", *cmd] if is_uwsm_active() else cmd


def launch_detached(cmd: List[str]) -> Tuple[bool, str]:
    if not cmd:
        return False, "empty command"
    if not shutil.which(cmd[0]):
        return False, f"binary not found: {cmd[0]}"
    try:
        # disconnect stdin too so detached apps don't fight a raw tui for terminal input
        subprocess.Popen(
            cmd,
            start_new_session=True,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            close_fds=True,
        )
        return True, ""
    except Exception as e:
        return False, str(e)


def runtime_base_dir() -> Path:
    rt = os.environ.get("XDG_RUNTIME_DIR", "").strip() or f"/run/user/{os.getuid()}"
    return Path(rt) / "quickshell"


def runtime_by_pid_dir() -> Path:
    return runtime_base_dir() / "by-pid"


def get_running_pids() -> List[int]:
    pids = set()
    my_uid = os.getuid()
    try:
        with os.scandir("/proc") as it:
            for entry in it:
                name = entry.name
                if not name.isdigit():
                    continue
                try:
                    if entry.stat(follow_symlinks=False).st_uid != my_uid:
                        continue
                    with open(f"/proc/{name}/comm", "r", encoding="utf-8", errors="ignore") as fh:
                        if fh.read().strip() in SHELL_PROC_NAMES:
                            pids.add(int(name))
                except OSError:
                    continue
        return sorted(pids)
    except OSError:
        pass

    uid = str(my_uid)
    if shutil.which("pgrep"):
        for name in SHELL_PROC_NAMES:
            try:
                out = subprocess.check_output(
                    ["pgrep", "-u", uid, "-x", name],
                    stderr=subprocess.DEVNULL,
                    text=True,
                    timeout=1.5,
                )
                for line in out.splitlines():
                    s = line.strip()
                    if s.isdigit():
                        pids.add(int(s))
            except Exception:
                pass
    return sorted(pids)


def detect_running_shell(pids: Sequence[int]) -> Optional[str]:
    brain_path = str(get_brain_shell_dir()).lower()
    for pid in pids:
        try:
            raw = Path(f"/proc/{pid}/cmdline").read_bytes()
            args = [a.decode("utf-8", errors="ignore") for a in raw.split(b"\x00") if a]
            joined = " ".join(args).lower()
            if brain_path in joined or "brain_shell" in joined:
                return "brain_shell"
        except OSError:
            continue
    return "quickshell" if pids else None


def get_proc_ram_mb(pids: Sequence[int]) -> Optional[int]:
    if not pids:
        return None
    total_kb = 0
    found = False
    for pid in pids:
        try:
            status = Path(f"/proc/{pid}/status").read_text(encoding="utf-8", errors="ignore")
            m = re.search(r"(?m)^VmRSS:\s*(\d+)\s*kB", status)
            if m:
                total_kb += int(m.group(1))
                found = True
        except OSError:
            continue
    if found:
        return total_kb // 1024
    try:
        out = subprocess.check_output(
            ["ps", "-o", "rss=", "-p", ",".join(map(str, pids))],
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=1.5,
        )
        vals = [int(x.strip()) for x in out.splitlines() if x.strip().isdigit()]
        return sum(vals) // 1024 if vals else None
    except Exception:
        return None


def _fmt_duration(secs: int) -> str:
    if secs < 60:
        return f"{secs}s"
    mins, s = divmod(secs, 60)
    if mins < 60:
        return f"{mins}m {s}s"
    hrs, m = divmod(mins, 60)
    if hrs < 24:
        return f"{hrs}h {m}m"
    days, h = divmod(hrs, 24)
    return f"{days}d {h}h"


def get_proc_uptime(pids: Sequence[int]) -> str:
    if not pids:
        return "-"
    try:
        stat = Path(f"/proc/{pids[0]}/stat").read_text(encoding="utf-8", errors="ignore")
        rp = stat.rfind(")")
        if rp != -1:
            fields = stat[rp + 2:].split()
            if len(fields) > 19:
                start_ticks = int(fields[19])
                clk = os.sysconf("SC_CLK_TCK")
                up_sec = float(Path("/proc/uptime").read_text(encoding="utf-8").split()[0])
                secs = max(0, int(up_sec - (start_ticks / clk)))
                return _fmt_duration(secs)
    except Exception:
        pass
    try:
        out = subprocess.check_output(
            ["ps", "-o", "etimes=", "-p", str(pids[0])],
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=1.5,
        ).strip()
        return _fmt_duration(int(out))
    except Exception:
        return "-"


def find_stale_runtime_entries() -> List[Path]:
    stale: List[Path] = []
    by_pid = runtime_by_pid_dir()
    if by_pid.is_dir():
        try:
            for item in by_pid.iterdir():
                name = item.name
                if name.isdigit():
                    if not Path(f"/proc/{name}").exists():
                        stale.append(item)
                elif item.is_symlink() and not item.exists():
                    stale.append(item)
        except OSError:
            pass

    by_id = runtime_base_dir() / "by-id"
    if by_id.is_dir():
        try:
            for item in by_id.iterdir():
                if item.is_symlink() and not item.exists():
                    stale.append(item)
        except OSError:
            pass
    return stale


def clean_stale_runtime_dirs() -> int:
    removed = 0
    for item in find_stale_runtime_entries():
        try:
            if item.is_symlink() or item.is_file():
                item.unlink()
            elif item.is_dir():
                shutil.rmtree(item)
            removed += 1
        except OSError:
            pass
    return removed


def latest_runtime_log(pids: Optional[Sequence[int]] = None) -> Optional[Path]:
    by_pid = runtime_by_pid_dir()
    if not by_pid.is_dir():
        return None
    if pids:
        live_logs: List[Path] = []
        for pid in pids:
            cand = by_pid / str(pid) / "log.log"
            try:
                if cand.exists():
                    live_logs.append(cand)
            except OSError:
                continue
        if live_logs:
            live_logs.sort(key=lambda p: p.stat().st_mtime, reverse=True)
            return live_logs[0]

    try:
        cands = [d / "log.log" for d in by_pid.iterdir() if d.is_dir() and (d / "log.log").exists()]
    except OSError:
        return None
    if not cands:
        return None
    cands.sort(key=lambda p: p.stat().st_mtime, reverse=True)
    return cands[0]


def tail_lines(path: Path, count: int) -> List[str]:
    if count <= 0 or not path.exists():
        return []
    from collections import deque

    try:
        with path.open("r", encoding="utf-8", errors="ignore") as fh:
            return list(deque((ln.rstrip("\r\n") for ln in fh), maxlen=count))
    except OSError:
        return []


def summarize_log(path: Optional[Path]) -> Tuple[bool, int, int, List[str]]:
    if not path or not path.exists():
        return False, 0, 0, []
    loaded = False
    err_cnt = 0
    warn_cnt = 0
    err_lines: List[str] = []
    try:
        with path.open("r", encoding="utf-8", errors="ignore") as fh:
            for raw in fh:
                ln = raw.rstrip("\r\n")
                if "Configuration Loaded" in ln:
                    loaded = True
                if " ERROR:" in ln or " FATAL:" in ln or " Fatal:" in ln:
                    err_cnt += 1
                    err_lines.append(ln)
                elif " WARN:" in ln:
                    warn_cnt += 1
    except OSError:
        pass
    return loaded, err_cnt, warn_cnt, err_lines[-5:]


def has_no_new_privs() -> bool:
    try:
        status = Path("/proc/self/status").read_text(encoding="utf-8", errors="ignore")
        return re.search(r"(?m)^NoNewPrivs:\s*1\b", status) is not None
    except OSError:
        return False



def send_ipc(
    target_object: str,
    method: str = "toggle",
    profile_dir: Optional[str] = None,
    extra_args: Optional[Sequence[str]] = None,
    timeout: float = 3.0,
) -> Tuple[bool, str, str]:
    if not shutil.which("qs"):
        return False, "", "'qs' binary not found in path"
    cmd = ["qs", "ipc"]
    if profile_dir:
        cmd.extend(["-p", str(profile_dir)])
    cmd.extend(["call", target_object, method])
    if extra_args:
        cmd.extend(extra_args)
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return res.returncode == 0, res.stdout.strip(), res.stderr.strip()
    except subprocess.TimeoutExpired:
        return False, "", f"ipc call timed out ({target_object}.{method})"
    except Exception as e:
        return False, "", str(e)


def resolve_terminal() -> Optional[str]:
    prefs = _read_user_prefs()
    order = (
        ["ptyxis", "kitty", "ghostty", "foot", "alacritty", "wezterm"]
        if in_gnome_session()
        else ["kitty", "ptyxis", "ghostty", "foot", "alacritty", "wezterm"]
    )
    candidates = [
        prefs.get("PREFERRED_TERMINAL", ""),
        os.environ.get("TERMINAL", ""),
        *order,
    ]
    for cand in candidates:
        if not cand:
            continue
        try:
            parts = shlex.split(cand)
        except ValueError:
            parts = cand.split()
        if not parts:
            continue
        exe = parts[0]
        if shutil.which(exe):
            return exe
    return None


def launch_in_terminal(inner_cmd: List[str]) -> Tuple[bool, str]:
    term = resolve_terminal()
    if not term:
        return False, "no supported terminal emulator found (kitty/ptyxis/ghostty/foot/alacritty/wezterm)"
    name = Path(term).name.lower()
    if name == "wezterm":
        cmd = [term, "start", "--", *inner_cmd]
    elif name in ("ptyxis", "gnome-terminal", "kgx"):
        cmd = [term, "--", *inner_cmd]
    elif name == "foot":
        cmd = [term, "--", *inner_cmd]
    else:
        cmd = [term, "-e", *inner_cmd]
    return launch_detached(wrap_uwsm(cmd))


def open_file_manager(target_dir: Optional[str] = None) -> Tuple[bool, str]:
    target_path = Path(target_dir).expanduser().resolve() if target_dir else HOME
    if target_path.exists() and target_path.is_file():
        target_path = target_path.parent
    target = str(target_path)

    prefs = _read_user_prefs()
    pref_fm = prefs.get("PREFERRED_FILE_MANAGER", "yazi") or "yazi"

    if pref_fm == "yazi" and shutil.which("yazi"):
        ok, err = launch_in_terminal(["yazi", "--", target])
        if ok:
            return True, f"opened yazi at {target}"

    if pref_fm in ("dolphin", "nautilus", "thunar") and shutil.which(pref_fm):
        ok, err = launch_detached(wrap_uwsm([pref_fm, "--", target]))
        return ok, f"opened {pref_fm} at {target}" if ok else err

    if pref_fm not in ("yazi", "dolphin", "nautilus", "thunar") and shutil.which(pref_fm):
        ok, err = launch_detached(wrap_uwsm([pref_fm, "--", target]))
        return ok, f"opened {pref_fm} at {target}" if ok else err

    if shutil.which("yazi"):
        ok, err = launch_in_terminal(["yazi", "--", target])
        if ok:
            return True, f"opened yazi at {target}"
    fallback_fms = ("nautilus", "dolphin", "thunar", "xdg-open") if in_gnome_session() else ("dolphin", "nautilus", "thunar", "xdg-open")
    for fm in fallback_fms:
        if shutil.which(fm):
            ok, err = launch_detached(wrap_uwsm([fm, "--", target]))
            return ok, f"opened {fm} at {target}" if ok else err
    return False, "no file manager found on path"


def _find_helper_script(filename: str) -> Optional[Path]:
    for cand in (
        SCRIPT_DIR / filename,
        CONFIG_DIR / "quickshell" / "scripts" / filename,
        DOTFILES_DIR / "quickshell" / "scripts" / filename,
    ):
        if cand.exists():
            return cand
    return None


def _find_wp_script() -> Optional[Path]:
    return _find_helper_script("wallpaper.py")



def format_log_line(ln: str) -> str:
    if " ERROR:" in ln or " FATAL:" in ln or " Fatal:" in ln:
        return f"{S.red}{ln}{S.reset}"
    if " WARN:" in ln:
        return f"{S.yellow}{ln}{S.reset}"
    if "Configuration Loaded" in ln:
        return f"{S.green}{ln}{S.reset}"
    return ln
