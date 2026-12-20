from __future__ import annotations

import os
import re
import select
import signal
import sys
import time
from pathlib import Path
from typing import Callable, List, Optional, Tuple

from _cli_ui import (
    flatpak_app_id,
    flatpak_block_message,
    in_flatpak,
    in_gnome_session,
    render_help_box as _ui_render_help_box,
    term_size,
    vis_len,
)

from .core import (
    S,
    clean_stale_runtime_dirs,
    clip_ansi,
    format_log_line,
    get_current_shell,
    pad_ansi,
    render_box,
    tail_lines,
)
from .desktop import dispatch_action
from .doctor import (
    CheckResult,
    build_doctor_lines,
    build_flatpak_lines,
    build_status_lines,
    collect_doctor,
    collect_flatpak,
    collect_status,
    follow_log_colored,
)
from .shell import kill_running_shell, switch_shell
from .specs import ACTIONS, ActionSpec, is_flatpak_action_allowed
from .theme import build_theme_lines, collect_theme


def print_help():
    current = "gnome" if in_gnome_session() else get_current_shell()
    fp_active = in_flatpak()
    header_lines = [
        f" {S.bold}active session:{S.reset} {S.yellow}{current}{S.reset}   {S.dim}usage: cli [flags] [command] [args...]{S.reset}",
        f" {S.dim}global flags: --force  --json  --no-img  --no-color  --color{S.reset}",
    ]
    if fp_active:
        header_lines.append(
            f" {S.yellow}󰏖 flatpak sandbox ({flatpak_app_id()}):{S.reset} "
            f"{S.dim}read-only commands ok · shell/ipc/system need native terminal{S.reset}"
        )

    sections = [
        ("interactive & diagnostics", [
            ("cli | cli ui", "open pure-python tui control hub"),
            ("cli status [--json]", "active shell, pids, ram, uptime & theme"),
            ("cli version [--json]", "active desktop, shell runtime & theme summary"),
            ("cli doctor [--fix] [--json]", "full desktop, ipc, matugen & symlink health check"),
            ("cli flatpak [--json]", "inspect flatpak sandbox, theme sync & installed apps"),
            ("cli theme [--json] [--no-img]", "wallpaper, matugen tokens & ansi 0..15 palette"),
            ("cli logs [n] [-f] [-e]", "inspect or colored-follow active runtime log"),
            ("cli clean", "remove stale dead quickshell runtime pid dirs"),
        ]),
        ("shell lifecycle", [
            ("cli shell [qs|bs|toggle|restart]", "switch or toggle active shell"),
            ("cli qs | cli bs", "jump directly to quickshell or brain_shell"),
            ("cli reload | restart | r", "gracefully restart active shell & verify load"),
            ("cli kill | stop | k", "terminate running shell daemons cleanly"),
        ]),
        ("desktop actions (native ipc)", [
            ("cli launcher | d", "toggle app launcher"),
            ("cli dashboard | quicksettings", "toggle dashboard / quicksettings"),
            ("cli notifs | n | dnd | focus", "notification center or do-not-disturb"),
            ("cli clip | v | notes", "clipboard history or quick notes / kanban"),
            ("cli files | fm | e [dir]", "open preferred file manager (yazi / dolphin)"),
            ("cli wp [subcmd...] | wall", "roll wallpaper or forward args to wallpaper.py"),
            ("cli audio | mixer | mic | media", "volume, mixer, mic, or media popups"),
            ("cli vol [status|up|down|mute|sink|app]", "pipewire volume, default devices & per-app routing"),
            ("cli wifi | bt | vpn | hotspot", "network, bluetooth, vpn, or hotspot toggles"),
            ("cli capture | record [sub]", "screen capture panel or recording controls"),
            ("cli ss | cli pick | cli ocr | cli qr", "screenshot studio, eyedropper, ocr, or qr decode"),
            ("cli clip [sub] | pwr | net | wx", "forward args to clipboard/power/network/weather clis"),
            ("cli studio [tab] | motion", "bar studio tabs or motion sandbox"),
            ("cli lock | power | caffeine", "lock session, power menu, or idle inhibit"),
            ("cli keybinds | welcome | stats", "shortcuts overlay, welcome wizard, or btop"),
            ("cli fan [subcmd...]", "open fan-control gui or forward args to fanctl"),
            ("cli act <name> [args] | ipc ...", "dispatch custom shell action or raw qs ipc"),
        ]),
    ]
    border = S.yellow if fp_active else S.cyan
    print("\n".join(_ui_render_help_box(
        "cli",
        "keyboard-driven desktop controller",
        sections,
        icon="󰄛",
        header_lines=header_lines,
        max_width=96,
        border_color=border,
        style=S,
    )))


class ControlHubTUI:
    CATEGORIES = ("all", "shell", "desktop", "capture", "system")

    def __init__(self, force: bool = False):
        self.force = force
        self.cat_idx = 0
        self.selected = 0
        self.scroll = 0
        self.query = ""
        self.searching = False

        self.modal_kind: Optional[str] = None
        self.modal_scroll = 0
        self.modal_lines: List[str] = []
        self.modal_title = ""

        self.toast_msg = ""
        self.toast_ok = True
        self.toast_until = 0.0

        self.status_data: dict = {}
        self.theme_data: dict = {}
        self.flatpak_data: dict = {}
        self.doctor_data: List[CheckResult] = []
        self.log_preview: List[str] = []
        self.last_refresh = 0.0

        self.running = True
        self.menu_actions: List[ActionSpec] = [a for a in ACTIONS if a.in_menu]

        self._orig_termios = None
        self._wakeup_r: Optional[int] = None
        self._wakeup_w: Optional[int] = None
        self._prev_winch = None

    def set_toast(self, msg: str, ok: bool = True, duration: float = 4.5):
        # strip ansi/control escapes and collapse lines so errors never wrap or corrupt tui layout
        cleaned = re.sub(
            r"\x1b(?:\[[0-9;?]*[ -/]*[@-~]|\][^\x07\x1b]*(?:\x07|\x1b\\)|.)|[\x00-\x1f\x7f]",
            " ",
            str(msg),
        )
        self.toast_msg = " ".join(cleaned.split())
        self.toast_ok = ok
        self.toast_until = time.time() + duration

    def refresh_telemetry(self, include_doctor: bool = False):
        self.status_data = collect_status()
        self.theme_data = collect_theme()
        lp = Path(self.status_data["log_path"]) if self.status_data.get("log_path") else None
        self.log_preview = tail_lines(lp, 40) if lp else []
        if include_doctor or not self.doctor_data:
            self.doctor_data = collect_doctor()
        self.last_refresh = time.time()
        if self.modal_kind:
            self._rebuild_modal()

    def filtered_actions(self) -> List[ActionSpec]:
        cat = self.CATEGORIES[self.cat_idx]
        q = self.query.strip().lower()
        out: List[Tuple[int, ActionSpec]] = []
        for a in self.menu_actions:
            if cat != "all" and a.category != cat:
                continue
            if not q:
                out.append((0, a))
                continue
            hay = f"{a.id} {' '.join(a.aliases)} {a.label} {a.desc} {a.category}".lower()
            if a.id.startswith(q) or a.label.lower().startswith(q):
                out.append((0, a))
            elif q in hay:
                out.append((1, a))
            else:
                it = iter(hay)
                if all(ch in it for ch in q):
                    out.append((2, a))
        out.sort(key=lambda pair: pair[0])
        return [a for _, a in out]

    def current_action(self) -> Optional[ActionSpec]:
        items = self.filtered_actions()
        if not items:
            self.selected = 0
            return None
        self.selected = max(0, min(self.selected, len(items) - 1))
        return items[self.selected]

    def _enter_screen(self):
        import termios
        import tty

        fd = sys.stdin.fileno()
        self._orig_termios = termios.tcgetattr(fd)
        tty.setraw(fd)
        sys.stdout.write("\033[?1049h\033[?25l\033[2J\033[H")
        sys.stdout.flush()

    def _leave_screen(self):
        import termios

        sys.stdout.write("\033[?25h\033[?1049l")
        sys.stdout.flush()
        if self._orig_termios is not None:
            termios.tcsetattr(sys.stdin.fileno(), termios.TCSADRAIN, self._orig_termios)
            self._orig_termios = None

    def _run_foreground(self, fn: Callable[[], None]):
        self._leave_screen()
        try:
            fn()
        finally:
            self._enter_screen()
            self.refresh_telemetry(include_doctor=True)

    def _setup_signals(self):
        import fcntl

        r, w = os.pipe()
        for fd in (r, w):
            fl = fcntl.fcntl(fd, fcntl.F_GETFL)
            fcntl.fcntl(fd, fcntl.F_SETFL, fl | os.O_NONBLOCK)
        self._wakeup_r, self._wakeup_w = r, w

        def _on_winch(_sig, _frame):
            try:
                if self._wakeup_w is not None:
                    os.write(self._wakeup_w, b"R")
            except OSError:
                pass

        self._prev_winch = signal.signal(signal.SIGWINCH, _on_winch)

    def _teardown_signals(self):
        if self._prev_winch is not None:
            signal.signal(signal.SIGWINCH, self._prev_winch)
            self._prev_winch = None
        for fd in (self._wakeup_r, self._wakeup_w):
            if fd is not None:
                try:
                    os.close(fd)
                except OSError:
                    pass
        self._wakeup_r = self._wakeup_w = None

    def _read_key(self, timeout: float = 0.25) -> Optional[str]:
        stdin_fd = sys.stdin.fileno()
        watch = [stdin_fd]
        if self._wakeup_r is not None:
            watch.append(self._wakeup_r)

        try:
            ready, _, _ = select.select(watch, [], [], timeout)
        except InterruptedError:
            return "RESIZE"

        if not ready:
            return None

        if self._wakeup_r is not None and self._wakeup_r in ready:
            try:
                os.read(self._wakeup_r, 64)
            except OSError:
                pass
            return "RESIZE"

        if stdin_fd not in ready:
            return None

        b = os.read(stdin_fd, 1)
        if not b:
            return "EOF"
        if b == b"\x03":
            return "CTRL_C"
        if b == b"\x15":
            return "CTRL_U"
        if b == b"\x0e":
            return "DOWN"
        if b == b"\x10":
            return "UP"
        if b in (b"\r", b"\n"):
            return "ENTER"
        if b == b"\t":
            return "TAB"
        if b in (b"\x7f", b"\x08"):
            return "BACKSPACE"
        if b == b"\x1b":
            seq = b""
            while select.select([stdin_fd], [], [], 0.025)[0]:
                nxt = os.read(stdin_fd, 1)
                if not nxt:
                    break
                seq += nxt
                if len(seq) >= 32 or (len(seq) >= 2 and 0x40 <= seq[-1] <= 0x7E):
                    break
            if not seq:
                return "ESC"
            mapping = {
                b"[A": "UP", b"OA": "UP",
                b"[B": "DOWN", b"OB": "DOWN",
                b"[C": "RIGHT", b"OC": "RIGHT",
                b"[D": "LEFT", b"OD": "LEFT",
                b"[Z": "SHIFT_TAB",
                b"[5~": "PGUP",
                b"[6~": "PGDN",
                b"[3~": "DELETE",
                b"[H": "HOME", b"[1~": "HOME", b"OH": "HOME",
                b"[F": "END", b"[4~": "END", b"OF": "END",
            }
            # ignore unknown sequences (f-keys, focus, ctrl+arrows) instead of rage-quitting
            return mapping.get(seq)

        first = b[0]
        if first >= 0xC0:
            extra = 1 if first < 0xE0 else (2 if first < 0xF0 else 3)
            for _ in range(extra):
                if select.select([stdin_fd], [], [], 0.02)[0]:
                    b += os.read(stdin_fd, 1)
        try:
            ch = b.decode("utf-8", errors="ignore")
        except Exception:
            return None
        return ch if ch else None

    def _open_modal(self, kind: str):
        self.modal_kind = kind
        self.modal_scroll = 0
        if kind == "doctor":
            self.doctor_data = collect_doctor()
        elif kind == "flatpak":
            self.flatpak_data = collect_flatpak()
        else:
            self.refresh_telemetry(include_doctor=False)
        self._rebuild_modal()
        if kind == "logs":
            _, rows = term_size()
            inner_h = max(2, max(4, rows - 6) - 2)
            self.modal_scroll = max(0, len(self.modal_lines) - inner_h)

    def _rebuild_modal(self):
        kind = self.modal_kind
        if kind == "status":
            self.modal_title = f"{S.cyan}{S.bold}󰋼 desktop shell status{S.reset}"
            self.modal_lines = build_status_lines(self.status_data)
        elif kind == "theme":
            self.modal_title = f"{S.magenta}{S.bold}󰏘 active palette & matugen state{S.reset}"
            cols, _ = term_size()
            self.modal_lines = build_theme_lines(self.theme_data, compact=cols < 80)
        elif kind == "flatpak":
            self.modal_title = f"{S.cyan}{S.bold}󰏖 flatpak & sandbox integration{S.reset}"
            self.modal_lines = build_flatpak_lines(self.flatpak_data or collect_flatpak())
        elif kind == "doctor":
            lines, ok_c, warn_c, fail_c = build_doctor_lines(self.doctor_data)
            self.modal_title = (
                f"{S.cyan}{S.bold}󰚰 diagnostics{S.reset}  "
                f"{S.green}{ok_c} ok{S.reset} {S.dim}·{S.reset} "
                f"{S.yellow}{warn_c} warn{S.reset} {S.dim}·{S.reset} "
                f"{S.red}{fail_c} fail{S.reset}"
            )
            self.modal_lines = lines
        elif kind == "logs":
            lp = self.status_data.get("log_path")
            self.modal_title = f"{S.cyan}{S.bold}󰍉 runtime log{S.reset} {S.dim}({lp or 'none'}){S.reset}"
            if lp and Path(lp).exists():
                raw = tail_lines(Path(lp), 120)
                self.modal_lines = [f" {format_log_line(ln)}" for ln in raw] or [f" {S.dim}(log file is empty){S.reset}"]
            else:
                self.modal_lines = [f" {S.yellow}󰀦 no runtime quickshell log found.{S.reset}"]

    def _execute_action(self, spec: ActionSpec):
        if spec.kind == "modal":
            self._open_modal(spec.id)
            return

        if in_flatpak() and not is_flatpak_action_allowed(spec.id):
            self.set_toast(flatpak_block_message(spec.id), ok=False, duration=6.0)
            return

        if spec.id == "switch":
            cur = get_current_shell()
            other = "quickshell" if cur == "brain_shell" else "brain_shell"
            self.set_toast(f"switching {cur} -> {other}...", ok=True, duration=10.0)
            self.render()
            ok, msg = switch_shell(other, force=self.force, quiet=True)
            self.refresh_telemetry(include_doctor=True)
            self.set_toast(msg, ok=ok)
            return

        if spec.id == "reload":
            cur = get_current_shell()
            self.set_toast(f"reloading {cur}...", ok=True, duration=10.0)
            self.render()
            ok, msg = switch_shell("restart", force=self.force, quiet=True)
            self.refresh_telemetry(include_doctor=True)
            self.set_toast(msg, ok=ok)
            return

        if spec.id == "kill":
            if self.status_data.get("gnome"):
                self.set_toast("nothing to kill (running gnome session)", ok=True)
                return
            self.set_toast("terminating shell instances...", ok=True, duration=10.0)
            self.render()
            killed = kill_running_shell(quiet=True)
            self.refresh_telemetry(include_doctor=True)
            self.set_toast(f"terminated {killed} process(es) & cleaned stale pid dirs", ok=True)
            return

        ok, msg = dispatch_action(spec.id, [], interactive_passthrough=False)
        self.set_toast(msg or f"dispatched {spec.id}", ok=ok)

    def _build_preview_lines(self, spec: Optional[ActionSpec], width: int, height: int) -> List[str]:
        st = self.status_data
        th = self.theme_data
        lines: List[str] = []

        if not spec:
            return [f" {S.dim}no matching actions for '{self.query}'{S.reset}"]

        cur = st.get("configured_shell", "quickshell")
        other = "quickshell" if cur == "brain_shell" else "brain_shell"

        lines.append(f" {S.cyan}{S.bold}{spec.icon}  {spec.label}{S.reset}")
        lines.append(f" {S.dim}{spec.desc}{S.reset}")
        lines.append("")

        if spec.cli_hint:
            lines.append(f" {S.bold}cli:{S.reset}      {S.green}{spec.cli_hint}{S.reset}")
        if spec.aliases:
            lines.append(f" {S.bold}aliases:{S.reset}  {S.dim}{', '.join(spec.aliases)}{S.reset}")

        is_bs = cur == "brain_shell" and st.get("brain_exists", False)
        if spec.bs_ipc and spec.qs_ipc:
            tgt, meth = spec.bs_ipc if is_bs else spec.qs_ipc
            prof = " -p Brain_Shell" if is_bs else ""
            lines.append(f" {S.bold}ipc:{S.reset}      {S.magenta}qs ipc{prof} call {tgt} {meth}{S.reset}")

        lines.append(f" {S.dim}{'─' * max(8, width - 2)}{S.reset}")

        if spec.id in ("switch", "reload", "kill", "status"):
            if spec.id == "switch":
                lines.append(f" {S.bold}transition:{S.reset} {S.yellow}{cur}{S.reset} -> {S.cyan}{S.bold}{other}{S.reset}")
                lines.append("")
            lines.extend(build_status_lines(st))
        elif spec.id == "theme":
            lines.extend(build_theme_lines(th, compact=True))
        elif spec.id == "flatpak":
            if not self.flatpak_data:
                self.flatpak_data = collect_flatpak()
            lines.extend(build_flatpak_lines(self.flatpak_data))
        elif spec.id == "doctor":
            ok_c = sum(1 for c in self.doctor_data if c.status == "ok")
            warn_c = sum(1 for c in self.doctor_data if c.status == "warn")
            fail_c = sum(1 for c in self.doctor_data if c.status == "fail")
            lines.append(
                f" {S.bold}health:{S.reset} {S.green}{ok_c} ok{S.reset} · "
                f"{S.yellow}{warn_c} warn{S.reset} · {S.red}{fail_c} fail{S.reset}"
            )
            issues = [c for c in self.doctor_data if c.status != "ok"]
            if issues:
                lines.append("")
                for c in issues[: max(1, height - len(lines) - 1)]:
                    col = S.red if c.status == "fail" else S.yellow
                    icon = "󰅚" if c.status == "fail" else "󰀦"
                    lines.append(f" {col}{icon} {c.area}:{S.reset} {c.detail}")
            else:
                lines.append(f" {S.green}󰄲 all desktop checks green.{S.reset}")
        elif spec.id == "logs":
            lp = st.get("log_path")
            lines.append(f" {S.bold}file:{S.reset} {S.dim}{lp or 'none'}{S.reset}")
            lines.append(
                f" {S.bold}errs:{S.reset} {S.red if st.get('log_errors') else S.green}{st.get('log_errors', 0)}{S.reset}  "
                f"{S.bold}warns:{S.reset} {S.yellow if st.get('log_warns') else S.dim}{st.get('log_warns', 0)}{S.reset}"
            )
            lines.append("")
            avail = max(1, height - len(lines))
            for ln in self.log_preview[-avail:]:
                lines.append(f" {format_log_line(ln)}")
        else:
            lines.append(f" {S.bold}active profile:{S.reset} {S.yellow}{cur}{S.reset}")
            if st.get("flatpak") and not is_flatpak_action_allowed(spec.id):
                lines.append(f" {S.bold}sandbox:{S.reset}        {S.yellow}󰏖 flatpak ({st.get('flatpak_id') or 'container'}){S.reset}")
                lines.append(f" {S.bold}theme:{S.reset}          {S.blue}{th.get('mode', '?')}{S.reset} · {S.magenta}{th.get('scheme', '?')}{S.reset}")
                lines.append("")
                lines.append(f" {S.yellow}󰀦 {flatpak_block_message(spec.id)}{S.reset}")
                return lines[:height]
            if st.get("gnome"):
                lines.append(f" {S.bold}session:{S.reset}        {S.green}gnome wayland{S.reset} ({(st.get('gnome_theme') or 'default').lower()})")
                lines.append(f" {S.bold}ptyxis:{S.reset}         {st.get('ptyxis_palette') or 'unset'}")
            elif st.get("pids"):
                lines.append(f" {S.bold}daemon:{S.reset}         {S.green}live{S.reset} (pid {', '.join(map(str, st['pids']))})")
            else:
                lines.append(f" {S.bold}daemon:{S.reset}         {S.red}not running{S.reset} {S.dim}(ipc may fail){S.reset}")
            lines.append(f" {S.bold}theme:{S.reset}          {S.blue}{th.get('mode', '?')}{S.reset} · {S.magenta}{th.get('scheme', '?')}{S.reset}")
            lines.append("")
            lines.append(f" {S.dim}press enter to dispatch immediately.{S.reset}")

        return lines[:height]

    def build_frame(self, cols: int, rows: int) -> List[str]:
        st = self.status_data
        th = self.theme_data
        frame: List[str] = []

        cur = st.get("configured_shell", "quickshell")
        pids = st.get("pids", [])
        fp_active = bool(st.get("flatpak"))
        if st.get("gnome"):
            pill = f"{S.green}● gnome{S.reset}"
            gt = (st.get("gnome_theme") or "default").lower()
            pp = st.get("ptyxis_palette") or "unset"
            meta = f"theme:{gt} · ptyxis:{pp}"
        elif pids:
            pill = f"{S.green}● {cur}{S.reset}"
            meta = f"pid {pids[0]}"
            if st.get("ram_mb") is not None:
                meta += f" · {st['ram_mb']}mb"
            if st.get("uptime", "-") != "-":
                meta += f" · {st['uptime']}"
        else:
            pill = f"{S.red}○ {cur} (stopped){S.reset}"
            meta = "no daemon"

        fp_badge = f"  {S.yellow}󰏖 flatpak{S.reset}" if fp_active else ""
        err_badge = f"  {S.red}󰅚 {st['log_errors']} err{S.reset}" if st.get("log_errors") else ""
        left_hdr = f" {S.cyan}{S.bold}󰄛 cli{S.reset} {S.dim}control hub{S.reset}   {pill} {S.dim}({meta}){S.reset}{fp_badge}{err_badge}"
        right_hdr = f"{S.blue}{th.get('mode', 'dark')}{S.reset} {S.dim}·{S.reset} {S.magenta}{th.get('scheme', '')}{S.reset} "
        gap = max(1, cols - 2 - vis_len(left_hdr) - vis_len(right_hdr))
        hdr_line = left_hdr + (" " * gap) + right_hdr if cols >= 66 else left_hdr
        frame.extend(render_box([hdr_line], width=cols, border_color=S.cyan))

        if self.modal_kind:
            extra_hint = ""
            if self.modal_kind == "logs":
                extra_hint = f"  {S.cyan}f{S.reset} live follow"
            elif self.modal_kind == "doctor":
                extra_hint = f"  {S.cyan}x{S.reset} clean stale dirs"
            sub = f" {self.modal_title}    {S.dim}↑↓/jk scroll · r refresh{extra_hint} · esc/q back{S.reset}"
            frame.append(pad_ansi(clip_ansi(sub, cols), cols))
        else:
            tabs = []
            for idx, name in enumerate(self.CATEGORIES):
                if idx == self.cat_idx:
                    tabs.append(f"{S.bg_sel}{S.bold} {idx + 1}:{name} {S.reset}")
                else:
                    tabs.append(f"{S.dim} {idx + 1}:{name} {S.reset}")
            tab_str = " ".join(tabs)
            if self.searching:
                srch = f"  {S.cyan}/{S.reset}{S.bold}{self.query}{S.reset}{S.bg_sel} {S.reset}"
            elif self.query:
                srch = f"  {S.cyan}filter:{S.reset} {self.query} {S.dim}(esc clears){S.reset}"
            else:
                srch = f"  {S.dim}/ to search{S.reset}"
            frame.append(pad_ansi(f" {tab_str}{srch}", cols))

        body_h = max(4, rows - 6)
        inner_h = max(2, body_h - 2)

        if self.modal_kind:
            total = len(self.modal_lines)
            max_scroll = max(0, total - inner_h)
            self.modal_scroll = max(0, min(self.modal_scroll, max_scroll))
            visible = self.modal_lines[self.modal_scroll:self.modal_scroll + inner_h]
            while len(visible) < inner_h:
                visible.append("")
            pos_txt = f"{self.modal_scroll + 1}-{min(total, self.modal_scroll + inner_h)}/{total}" if total else "0/0"
            frame.extend(render_box(
                visible,
                width=cols,
                footer=f"{S.dim}{pos_txt}{S.reset}",
                border_color=S.blue,
                scroll_info=(self.modal_scroll, inner_h, total),
            ))
        else:
            items = self.filtered_actions()
            spec = self.current_action()
            if self.selected < self.scroll:
                self.scroll = self.selected
            elif self.selected >= self.scroll + inner_h:
                self.scroll = self.selected - inner_h + 1
            self.scroll = max(0, min(self.scroll, max(0, len(items) - inner_h)))

            split = cols >= 82
            left_w = max(36, int(cols * 0.44)) if split else cols
            right_w = (cols - left_w - 1) if split else 0
            left_inner = max(10, left_w - 2)

            list_lines: List[str] = []
            if not items:
                list_lines.append(f" {S.dim}no actions match '{self.query}'{S.reset}")
            else:
                slice_items = items[self.scroll:self.scroll + inner_h]
                for offset, a in enumerate(slice_items):
                    real_idx = self.scroll + offset
                    is_sel = real_idx == self.selected
                    label = a.label
                    if a.id == "switch":
                        other = "quickshell" if cur == "brain_shell" else "brain_shell"
                        label = "switch shell (hyprland)" if st.get("gnome") else f"switch -> {other}"
                    elif a.id == "reload":
                        label = "reload gnome themes" if st.get("gnome") else f"reload {cur}"

                    blocked = fp_active and not is_flatpak_action_allowed(a.id)
                    if is_sel:
                        tag_plain = "[flatpak] " if blocked else f"[{a.category.lower()}] "
                        max_left = max(4, left_inner - len(tag_plain) - 1)
                        left_clipped = clip_ansi(f" ❯ {a.icon}  {label}", max_left)
                        space = max(1, left_inner - vis_len(left_clipped) - len(tag_plain))
                        line = f"{S.bg_sel}{S.bold}{left_clipped}{' ' * space}{tag_plain}{S.reset}"
                    else:
                        tag_plain = "flatpak " if blocked else f"{a.category.lower()} "
                        max_left = max(4, left_inner - len(tag_plain) - 1)
                        ico_col = S.dim if blocked else S.cyan
                        lbl_txt = f"{S.dim}{label}{S.reset}" if blocked else label
                        left_clipped = clip_ansi(f"   {ico_col}{a.icon}{S.reset}  {lbl_txt}", max_left)
                        space = max(1, left_inner - vis_len(left_clipped) - len(tag_plain))
                        tag_col = S.yellow if blocked else S.dim
                        line = f"{left_clipped}{' ' * space}{tag_col}{tag_plain}{S.reset}"
                    list_lines.append(line)

            while len(list_lines) < inner_h:
                list_lines.append("")

            cnt_footer = f"{S.dim}{self.selected + 1}/{len(items)}{S.reset}" if items else f"{S.dim}0/0{S.reset}"
            left_box = render_box(
                list_lines,
                width=left_w,
                title=f"{S.bold}actions{S.reset}",
                footer=cnt_footer,
                border_color=S.cyan if not self.searching else S.yellow,
                scroll_info=(self.scroll, inner_h, len(items)),
            )

            if split:
                prev_lines = self._build_preview_lines(spec, right_w - 2, inner_h)
                while len(prev_lines) < inner_h:
                    prev_lines.append("")
                right_box = render_box(
                    prev_lines,
                    width=right_w,
                    title=f"{S.bold}inspector{S.reset}",
                    border_color=S.dim,
                )
                for lb, rb in zip(left_box, right_box):
                    frame.append(f"{lb} {rb}")
            else:
                frame.extend(left_box)

        now = time.time()
        if self.toast_msg and now < self.toast_until:
            icon = f"{S.green}󰄲" if self.toast_ok else f"{S.red}󰅚"
            col = S.green if self.toast_ok else S.red
            toast_line = f" {icon} {col}{self.toast_msg}{S.reset}"
        else:
            toast_line = f" {S.dim}ready · active profile: {cur}{S.reset}"

        if self.modal_kind:
            hints = f" {S.dim}↑↓/jk scroll · pgup/pgdn jump · r refresh · esc/q back{S.reset}"
        elif self.searching:
            hints = f" {S.dim}type to filter · ↑↓ move · enter run · ctrl+u clear · esc exit search{S.reset}"
        else:
            hints = f" {S.dim}↑↓/jk move · tab/1-5 category · / search · enter run · r refresh · q quit{S.reset}"

        frame.append(pad_ansi(clip_ansi(toast_line, cols), cols))
        frame.append(pad_ansi(clip_ansi(hints, cols), cols))

        frame = frame[:rows]
        while len(frame) < rows:
            frame.append(" " * cols)
        return frame

    def render(self):
        cols, rows = term_size()
        lines = self.build_frame(cols, rows)
        buf = "\033[H" + "\r\n".join(f"{ln}\033[K" for ln in lines)
        sys.stdout.write(buf)
        sys.stdout.flush()

    def _handle_modal_key(self, key: str):
        _, rows = term_size()
        page = max(4, rows - 10)
        if key in ("ESC", "q", "Q", "LEFT", "h"):
            self.modal_kind = None
            return
        if key in ("DOWN", "j"):
            self.modal_scroll += 1
        elif key in ("UP", "k"):
            self.modal_scroll -= 1
        elif key == "PGDN":
            self.modal_scroll += page
        elif key == "PGUP":
            self.modal_scroll -= page
        elif key in ("HOME", "g"):
            self.modal_scroll = 0
        elif key in ("END", "G"):
            self.modal_scroll = max(0, len(self.modal_lines))
        elif key in ("r", "R"):
            self.refresh_telemetry(include_doctor=(self.modal_kind == "doctor"))
            self.set_toast("refreshed", ok=True, duration=2.0)
        elif key in ("f", "F") and self.modal_kind == "logs":
            lp = self.status_data.get("log_path")
            if lp and Path(lp).exists():
                self._run_foreground(lambda: follow_log_colored(Path(lp)))
        elif key in ("x", "X") and self.modal_kind == "doctor":
            cleaned = clean_stale_runtime_dirs()
            self.refresh_telemetry(include_doctor=True)
            self.set_toast(f"cleaned {cleaned} stale runtime pid dir(s)", ok=True)

    def _handle_key(self, key: str):
        if key in ("CTRL_C", "EOF"):
            self.running = False
            return
        if key == "RESIZE":
            return

        if self.modal_kind:
            self._handle_modal_key(key)
            return

        items = self.filtered_actions()

        if self.searching:
            if key == "ESC":
                self.searching = False
                return
            if key == "CTRL_U":
                self.query = ""
                self.selected = 0
                return
            if key in ("BACKSPACE", "DELETE"):
                self.query = self.query[:-1]
                self.selected = 0
                return
            if key == "UP":
                if items:
                    self.selected = (self.selected - 1) % len(items)
                return
            if key == "DOWN":
                if items:
                    self.selected = (self.selected + 1) % len(items)
                return
            if key == "ENTER":
                self.searching = False
                spec = self.current_action()
                if spec:
                    self._execute_action(spec)
                return
            if len(key) == 1 and key.isprintable():
                self.query += key
                self.selected = 0
                return
            return

        if key in ("q", "Q"):
            self.running = False
        elif key == "ESC":
            if self.query:
                self.query = ""
                self.selected = 0
            else:
                self.running = False
        elif key == "/":
            self.searching = True
        elif key in ("DOWN", "j"):
            if items:
                self.selected = (self.selected + 1) % len(items)
        elif key in ("UP", "k"):
            if items:
                self.selected = (self.selected - 1) % len(items)
        elif key == "PGDN":
            if items:
                self.selected = min(len(items) - 1, self.selected + 8)
        elif key == "PGUP":
            if items:
                self.selected = max(0, self.selected - 8)
        elif key in ("HOME", "g"):
            self.selected = 0
        elif key in ("END", "G"):
            self.selected = max(0, len(items) - 1)
        elif key in ("TAB", "RIGHT", "l"):
            self.cat_idx = (self.cat_idx + 1) % len(self.CATEGORIES)
            self.selected = 0
            self.scroll = 0
        elif key in ("SHIFT_TAB", "LEFT", "h"):
            self.cat_idx = (self.cat_idx - 1) % len(self.CATEGORIES)
            self.selected = 0
            self.scroll = 0
        elif key in ("1", "2", "3", "4", "5"):
            idx = int(key) - 1
            if idx < len(self.CATEGORIES):
                self.cat_idx = idx
                self.selected = 0
                self.scroll = 0
        elif key in ("r", "R"):
            self.refresh_telemetry(include_doctor=True)
            self.set_toast("telemetry refreshed", ok=True, duration=2.0)
        elif key == "ENTER":
            spec = self.current_action()
            if spec:
                self._execute_action(spec)

    def run(self):
        self.refresh_telemetry(include_doctor=True)
        self._setup_signals()
        self._enter_screen()
        try:
            while self.running:
                if time.time() - self.last_refresh >= 4.0:
                    self.refresh_telemetry(include_doctor=False)
                self.render()
                key = self._read_key(timeout=0.25)
                if key is not None:
                    self._handle_key(key)
        finally:
            self._leave_screen()
            self._teardown_signals()


def launch_tui(force: bool = False):
    if not (sys.stdin.isatty() and sys.stdout.isatty()):
        print_help()
        return
    ControlHubTUI(force=force).run()
