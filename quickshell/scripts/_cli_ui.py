#!/usr/bin/env python3

from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
import unicodedata
from pathlib import Path
from typing import List, Optional, Sequence, Tuple

ANSI_RE = re.compile(r"\x1b(?:\[[0-9;?]*[ -/]*[@-~]|\][^\x07\x1b]*(?:\x07|\x1b\\))")
IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".avif", ".bmp", ".ico", ".tiff"}


class Style:
    def __init__(self, enabled: bool = True):
        self.enabled = enabled

    def _c(self, code: str) -> str:
        return code if self.enabled else ""

    @property
    def reset(self) -> str:
        return self._c("\033[0m")

    @property
    def bold(self) -> str:
        return self._c("\033[1m")

    @property
    def dim(self) -> str:
        return self._c("\033[2m")

    @property
    def italic(self) -> str:
        return self._c("\033[3m")

    @property
    def reverse(self) -> str:
        return self._c("\033[7m")

    @property
    def black(self) -> str:
        return self._c("\033[30m")

    @property
    def red(self) -> str:
        return self._c("\033[31m")

    @property
    def green(self) -> str:
        return self._c("\033[32m")

    @property
    def yellow(self) -> str:
        return self._c("\033[33m")

    @property
    def blue(self) -> str:
        return self._c("\033[34m")

    @property
    def magenta(self) -> str:
        return self._c("\033[35m")

    @property
    def cyan(self) -> str:
        return self._c("\033[36m")

    @property
    def white(self) -> str:
        return self._c("\033[37m")

    @property
    def bg_sel(self) -> str:
        return self._c("\033[7m")

    def bg_ansi(self, idx: int) -> str:
        return self._c(f"\033[48;5;{idx}m")

    def bg_hex(self, hex_str: str) -> str:
        if not self.enabled:
            return ""
        hx = hex_str.lstrip("#")
        if len(hx) != 6:
            return ""
        try:
            r, g, b = int(hx[0:2], 16), int(hx[2:4], 16), int(hx[4:6], 16)
            return f"\033[48;2;{r};{g};{b}m"
        except ValueError:
            return ""

    def fg_hex(self, hex_str: str) -> str:
        if not self.enabled:
            return ""
        hx = hex_str.lstrip("#")
        if len(hx) != 6:
            return ""
        try:
            r, g, b = int(hx[0:2], 16), int(hx[2:4], 16), int(hx[4:6], 16)
            return f"\033[38;2;{r};{g};{b}m"
        except ValueError:
            return ""


def should_color(force: Optional[bool] = None) -> bool:
    if force is not None:
        return force
    if "--no-color" in sys.argv:
        return False
    if "--color" in sys.argv:
        return True
    if os.environ.get("NO_COLOR") is not None:
        return False
    if os.environ.get("TERM") == "dumb":
        return False
    return sys.stdout.isatty()


def get_style(force: Optional[bool] = None) -> Style:
    return Style(enabled=should_color(force))


def strip_ansi(text: str) -> str:
    return ANSI_RE.sub("", text)


def char_width(ch: str) -> int:
    if not ch:
        return 0
    o = ord(ch)
    if o < 32 or (0x7F <= o < 0xA0) or unicodedata.combining(ch):
        return 0
    if unicodedata.category(ch) in ("Mn", "Me", "Cf"):
        return 0
    # nerd font icons sit in pua and take 1 terminal cell in kitty/ptyxis
    if 0xE000 <= o <= 0xF8FF or 0xF0000 <= o <= 0x10FFFF:
        return 1
    return 2 if unicodedata.east_asian_width(ch) in ("W", "F") else 1


def vis_len(text: str) -> int:
    return sum(char_width(ch) for ch in strip_ansi(text))


def clip_ansi(text: str, max_width: int, ellipsis: str = "…", style: Optional[Style] = None) -> str:
    if max_width <= 0 or not text:
        return ""
    if vis_len(text) <= max_width:
        return text

    st = style or get_style()
    ell_w = vis_len(ellipsis) if ellipsis else 0
    target = max(0, max_width - ell_w)
    out: List[str] = []
    width = 0
    has_ansi = False
    i = 0
    n = len(text)
    while i < n:
        m = ANSI_RE.match(text, i)
        if m:
            out.append(m.group(0))
            has_ansi = True
            i = m.end()
            continue
        ch = text[i]
        cw = char_width(ch)
        if cw == 0 and width == 0 and target == 0:
            break
        if width + cw > target:
            break
        out.append(ch)
        width += cw
        i += 1

    if ellipsis and max_width >= ell_w:
        out.append(ellipsis)
    if has_ansi and st.enabled:
        out.append(st.reset)
    return "".join(out)


def pad_ansi(text: str, width: int, align: str = "left", style: Optional[Style] = None) -> str:
    if width <= 0:
        return ""
    clipped = clip_ansi(text, width, style=style)
    gap = max(0, width - vis_len(clipped))
    if align == "right":
        return (" " * gap) + clipped
    if align == "center":
        left = gap // 2
        return (" " * left) + clipped + (" " * (gap - left))
    return clipped + (" " * gap)


def term_size() -> Tuple[int, int]:
    sz = shutil.get_terminal_size((96, 28))
    # never lie and claim 40 cols when the user shrunk the window to 28 cols
    return max(20, sz.columns), max(10, sz.lines)


def render_box(
    lines: Sequence[str],
    width: Optional[int] = None,
    title: str = "",
    footer: str = "",
    style: Optional[Style] = None,
    border_color: Optional[str] = None,
    scroll_info: Optional[Tuple[int, int, int]] = None,
) -> List[str]:
    st = style or get_style()
    bc = border_color if border_color is not None else st.cyan
    cols, _ = term_size()
    if width is None:
        max_line = max((vis_len(l) for l in lines), default=24)
        width = min(cols, max(min(44, cols), max_line + 4, vis_len(title) + 6))
    width = max(12, width)
    inner = width - 2

    if title:
        t_txt = clip_ansi(f" {title} ", max(1, inner - 2), style=st)
        rem = max(0, inner - 1 - vis_len(t_txt))
        top = f"{bc}╭─{st.reset}{t_txt}{bc}{'─' * rem}╮{st.reset}"
    else:
        top = f"{bc}╭{'─' * inner}╮{st.reset}"

    if footer:
        f_txt = clip_ansi(f" {footer} ", max(1, inner - 2), style=st)
        rem = max(0, inner - 1 - vis_len(f_txt))
        bot = f"{bc}╰{'─' * rem}{st.reset}{f_txt}{bc}─╯{st.reset}"
    else:
        bot = f"{bc}╰{'─' * inner}╯{st.reset}"

    thumb_start = thumb_end = -1
    if scroll_info and len(lines) > 0:
        offset, visible, total = scroll_info
        if total > visible and visible > 0:
            h = len(lines)
            thumb_h = max(1, round((visible / total) * h))
            max_off = max(1, total - visible)
            thumb_start = round((offset / max_off) * (h - thumb_h))
            thumb_end = thumb_start + thumb_h

    body: List[str] = []
    for idx, ln in enumerate(lines):
        if thumb_start <= idx < thumb_end:
            right_edge = f"{st.cyan}┃{st.reset}"
        else:
            right_edge = f"{bc}│{st.reset}"
        body.append(f"{bc}│{st.reset}{pad_ansi(ln, inner, style=st)}{right_edge}")
    return [top, *body, bot]


def sanitize_host_dbus() -> None:
    if Path("/.flatpak-info").exists():
        return
    addr = os.environ.get("DBUS_SESSION_BUS_ADDRESS", "")
    if not addr or "/run/flatpak/bus" in addr:
        rt = os.environ.get("XDG_RUNTIME_DIR", "").strip() or f"/run/user/{os.getuid()}"
        bus = Path(rt) / "bus"
        if bus.is_socket():
            os.environ["DBUS_SESSION_BUS_ADDRESS"] = f"unix:path={bus}"


def in_gnome_session() -> bool:
    return "gnome" in os.environ.get("XDG_CURRENT_DESKTOP", "").lower()


def in_kitty() -> bool:
    if not shutil.which("kitten"):
        return False
    return bool(os.environ.get("KITTY_WINDOW_ID") or os.environ.get("TERM") == "xterm-kitty")


def is_pretty_cli(argv: Sequence[str], binary_names: Sequence[str], raw_cmds: Sequence[str] = ()) -> bool:
    if "--kv" in argv:
        return False
    if "--pretty" in argv or "--json" in argv or "-h" in argv or "--help" in argv or "help" in argv[:2]:
        return True
    prog = Path(argv[0]).name if argv else ""
    first_arg = argv[1].lower() if len(argv) > 1 else ""
    if raw_cmds and first_arg in raw_cmds and prog.lstrip(".") not in binary_names:
        return False
    if prog in binary_names:
        return True
    return sys.stdout.isatty() and first_arg not in raw_cmds


def render_kitty_image(img_path: str | Path, max_w: int = 440, max_h: int = 220, align: str = "left") -> bool:
    if not in_kitty() or not sys.stdout.isatty():
        return False
    p = Path(img_path)
    if not p.is_file():
        return False

    if shutil.which("magick"):
        try:
            conv = subprocess.run(
                ["magick", f"{p}[0]", "-auto-orient", "-thumbnail", f"{max_w}x{max_h}>", "png:-"],
                capture_output=True,
                timeout=4,
                check=False,
            )
            if conv.returncode == 0 and conv.stdout:
                res = subprocess.run(
                    ["kitten", "icat", f"--align={align}", "--fit=none", "--stdin=yes"],
                    input=conv.stdout,
                    timeout=4,
                    check=False,
                )
                if res.returncode == 0:
                    return True
        except Exception:
            pass

    try:
        res = subprocess.run(
            ["kitten", "icat", f"--align={align}", "--fit=height", "--stdin=no", str(p)],
            timeout=4,
            check=False,
        )
        return res.returncode == 0
    except Exception:
        return False
