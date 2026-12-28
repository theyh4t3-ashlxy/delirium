#!/usr/bin/env python3

from __future__ import annotations

import os
import re
import shutil
import struct
import subprocess
import sys
from pathlib import Path
from typing import List, Optional, Sequence, Tuple

_IN_FLATPAK_CACHE: Optional[bool] = None

ANSI_RE = re.compile(
    r"\x1b(?:"
    r"\[[0-9;?]*[ -/]*[@-~]"
    r"|\][^\x07\x1b]*(?:\x07|\x1b\\|(?=\x1b)|$)"
    r"|[PX^_][^\x1b]*(?:\x1b\\|(?=\x1b)|$)"
    r"|[ -/]*[@-~]"
    r"|.?"
    r")"
)
_SGR_RE = re.compile(r"\x1b\[[0-9;?]*m")
IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".avif", ".bmp", ".ico", ".tiff"}
FZF_ANSI_COLORS = (
    "bg:-1,gutter:-1,fg:7,fg+:0:bold,bg+:4,hl:5,hl+:0:underline,"
    "spinner:4,header:6,info:4,pointer:0:bold,marker:2,prompt:4,"
    "border:8,separator:8,scrollbar:8"
)


def _flag_slice(argv: Sequence[str]) -> Sequence[str]:
    if "--" in argv:
        idx = list(argv).index("--")
        return argv[:idx]
    return argv


def _normalize_cell_text(text: str) -> str:
    return str(text).replace("\r\n", " ").replace("\r", "").replace("\n", " ").replace("\t", "  ")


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
    flags = _flag_slice(sys.argv)
    if "--no-color" in flags:
        return False
    if "--color" in flags:
        return True
    if os.environ.get("NO_COLOR", "") != "":
        return False
    if os.environ.get("TERM") == "dumb":
        return False
    return sys.stdout.isatty()


def get_style(force: Optional[bool] = None) -> Style:
    return Style(enabled=should_color(force))


def strip_ansi(text: str) -> str:
    return ANSI_RE.sub("", text)


def _strip_unsafe_ansi(text: str) -> str:
    # keep only complete CSI SGR color/style sequences; drop cursor/OSC/unterminated escapes
    return ANSI_RE.sub(lambda m: m.group(0) if _SGR_RE.fullmatch(m.group(0)) else "", text)


def char_width(ch: str) -> int:
    if not ch:
        return 0
    o = ord(ch)
    if 0x20 <= o < 0x7F:
        return 1
    if o < 32 or (0x7F <= o < 0xA0):
        return 0
    import unicodedata

    if unicodedata.combining(ch) or unicodedata.category(ch) in ("Mn", "Me", "Cf"):
        return 0
    # nerd font icons sit in pua and take 1 terminal cell in kitty/ptyxis
    if 0xE000 <= o <= 0xF8FF or 0xF0000 <= o <= 0x10FFFF:
        return 1
    return 2 if unicodedata.east_asian_width(ch) in ("W", "F") else 1


def vis_len(text: str) -> int:
    clean = strip_ansi(_normalize_cell_text(text))
    if clean.isascii() and clean.isprintable():
        return len(clean)
    return sum(char_width(ch) for ch in clean)


def clip_ansi(text: str, max_width: int, ellipsis: str = "…", style: Optional[Style] = None) -> str:
    st = style or get_style()
    text = _normalize_cell_text(text)
    ell = _normalize_cell_text(ellipsis) if ellipsis else ""
    if not st.enabled:
        text = strip_ansi(text)
        ell = strip_ansi(ell)
    else:
        text = _strip_unsafe_ansi(text)
        ell = _strip_unsafe_ansi(ell)

    if max_width <= 0 or not text:
        return ""
    if vis_len(text) <= max_width:
        if st.enabled and st.reset and _SGR_RE.search(text) and not text.endswith(st.reset):
            return text + st.reset
        return text

    ell_w = vis_len(ell) if ell else 0
    use_ell = ell if (ell and max_width >= ell_w) else ""
    target = max(0, max_width - (ell_w if use_ell else 0))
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

    if use_ell:
        out.append(use_ell)
    if has_ansi and st.enabled and st.reset:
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
    title_align: str = "left",
) -> List[str]:
    st = style or get_style()
    bc = border_color if border_color is not None else st.cyan
    cols, _ = term_size()
    if width is None:
        max_line = max((vis_len(l.replace("\t", "  ")) for l in lines), default=24)
        width = min(cols, max(min(44, cols), max_line + 4, vis_len(title) + 6, vis_len(footer) + 6))
    width = max(12, width)
    inner = width - 2

    if title:
        t_txt = clip_ansi(f" {title} ", max(1, inner - 2), style=st)
        t_w = vis_len(t_txt)
        if title_align == "center":
            rem_total = max(0, inner - t_w)
            rem_l = rem_total // 2
            rem_r = rem_total - rem_l
            top = f"{bc}╭{'─' * rem_l}{st.reset}{t_txt}{st.reset}{bc}{'─' * rem_r}╮{st.reset}"
        else:
            rem = max(0, inner - 1 - t_w)
            top = f"{bc}╭─{st.reset}{t_txt}{st.reset}{bc}{'─' * rem}╮{st.reset}"
    else:
        top = f"{bc}╭{'─' * inner}╮{st.reset}"

    if footer:
        f_txt = clip_ansi(f" {footer} ", max(1, inner - 2), style=st)
        rem = max(0, inner - 1 - vis_len(f_txt))
        bot = f"{bc}╰{'─' * rem}{st.reset}{f_txt}{st.reset}{bc}─╯{st.reset}"
    else:
        bot = f"{bc}╰{'─' * inner}╯{st.reset}"

    thumb_start = thumb_end = -1
    if scroll_info and len(lines) > 0:
        offset, visible, total = scroll_info
        if total > visible and visible > 0:
            h = len(lines)
            thumb_h = max(1, round((visible / total) * h))
            max_off = max(1, total - visible)
            clamped_off = max(0, min(offset, max_off))
            thumb_start = max(0, min(round((clamped_off / max_off) * (h - thumb_h)), h - thumb_h))
            thumb_end = thumb_start + thumb_h

    thumb_col = bc or st.cyan
    body: List[str] = []
    for idx, ln in enumerate(lines):
        if thumb_start <= idx < thumb_end:
            right_edge = f"{thumb_col}┃{st.reset}"
        else:
            right_edge = f"{bc}│{st.reset}"
        body.append(f"{bc}│{st.reset}{pad_ansi(ln, inner, style=st)}{right_edge}")
    return [top, *body, bot]


def render_meter(
    pct: Optional[float],
    width: int = 10,
    style: Optional[Style] = None,
    warn_low: bool = True,
) -> str:
    st = style or get_style()
    w = max(4, width)
    if pct is None:
        return f"{st.dim}{'─' * w}{st.reset} --"
    val = max(0, min(100, round(float(pct))))
    filled = round((val / 100.0) * w)
    if warn_low:
        col = st.green if val >= 50 else (st.yellow if val >= 20 else st.red)
    else:
        col = st.green if val < 70 else (st.yellow if val < 85 else st.red)
    bar = f"{col}{'█' * filled}{st.dim}{'░' * (w - filled)}{st.reset}"
    return f"{bar} {col}{val}%{st.reset}"


def render_kv_tree(
    rows: Sequence[Tuple[str, str]],
    key_width: Optional[int] = None,
    style: Optional[Style] = None,
    indent: int = 1,
) -> List[str]:
    st = style or get_style()
    if not rows:
        return []
    kw = key_width or max((len(k) for k, _ in rows if k), default=10) + 1
    pad = " " * max(0, indent)
    last_key_idx = max((i for i, (k, _) in enumerate(rows) if k), default=len(rows) - 1)
    out: List[str] = []
    for i, (key, val) in enumerate(rows):
        if not key:
            rail = "  " if i > last_key_idx else "│ "
            out.append(f"{pad}{st.dim}{rail}{st.reset} {' ' * kw} {val}")
            continue
        branch = "└─" if i == last_key_idx else "├─"
        lbl = f"{key}:"
        out.append(f"{pad}{st.dim}{branch}{st.reset} {st.bold}{lbl:<{kw}}{st.reset} {val}")
    return out


def render_help_box(
    prog: str,
    tagline: str,
    sections: Sequence[Tuple[str, Sequence[Tuple[str, str]]]],
    icon: str = "",
    footer: str = "",
    header_lines: Sequence[str] = (),
    max_width: int = 96,
    border_color: Optional[str] = None,
    style: Optional[Style] = None,
) -> List[str]:
    st = style or get_style()
    bc = border_color if border_color is not None else st.cyan
    cols, _ = term_size()
    w = max(12, min(cols, max_width))
    inner = max(10, w - 2)
    lines: List[str] = list(header_lines)

    all_cmds = [cmd for _, rows in sections for cmd, _ in rows]
    max_cmd = max((vis_len(c) for c in all_cmds), default=18)
    cmd_col = min(max(12, max_cmd + 2), max(12, inner - 24))
    compact = inner < 56

    for sec_idx, (sec_title, rows) in enumerate(sections):
        if lines:
            lines.append("")
        if sec_title:
            lines.append(f" {st.bold}{st.magenta}{sec_title}{st.reset}")
        for cmd, desc in rows:
            if compact:
                lines.append(f"  {st.cyan}{cmd}{st.reset}")
                if desc:
                    lines.append(f"    {st.dim}{desc}{st.reset}")
            else:
                padded_cmd = pad_ansi(cmd, cmd_col, style=st)
                avail_desc = max(8, inner - cmd_col - 3)
                clipped_desc = clip_ansi(desc, avail_desc, style=st)
                lines.append(f"  {st.cyan}{padded_cmd}{st.reset}{st.dim}{clipped_desc}{st.reset}")

    lead = f"{icon} " if icon else ""
    title = f"{bc}{st.bold}{lead}{prog}{st.reset} {st.dim}· {tagline}{st.reset}"
    return render_box(lines, width=w, title=title, footer=footer, style=st, border_color=bc)


def flatpak_info() -> dict:
    info: dict[str, str] = {}
    fp_file = Path("/.flatpak-info")
    if fp_file.exists():
        section = ""
        try:
            for raw in fp_file.read_text(encoding="utf-8", errors="ignore").splitlines():
                ln = raw.strip()
                if not ln or ln.startswith("#"):
                    continue
                if ln.startswith("[") and ln.endswith("]"):
                    section = ln[1:-1].strip().lower()
                    continue
                if "=" in ln:
                    k, v = ln.split("=", 1)
                    k = k.strip().lower()
                    v = v.strip()
                    if section == "application" and k == "name":
                        info["id"] = v
                    elif section == "application" and k == "runtime":
                        info["runtime"] = v
                    elif section == "instance" and k == "flatpak-version":
                        info["version"] = v
                    elif section == "context" and k == "shared":
                        info["shared"] = v
        except OSError:
            pass
    env_id = os.environ.get("FLATPAK_ID", "").strip()
    if env_id and "id" not in info:
        info["id"] = env_id
    return info


def in_flatpak() -> bool:
    global _IN_FLATPAK_CACHE
    if _IN_FLATPAK_CACHE is None:
        _IN_FLATPAK_CACHE = (
            Path("/.flatpak-info").exists()
            or bool(os.environ.get("FLATPAK_ID", "").strip())
            or os.environ.get("container", "").strip().lower() == "flatpak"
        )
    return _IN_FLATPAK_CACHE


def flatpak_app_id() -> str:
    return flatpak_info().get("id") or "flatpak sandbox"


def flatpak_block_message(action: str, hint: str = "use your native terminal (kitty)") -> str:
    app_id = flatpak_app_id()
    act = (action or "this action").strip()
    ctx = f" ({app_id})" if app_id and app_id != "flatpak sandbox" else ""
    return f"you can't use '{act}' because you're on a flatpak{ctx}. you need to {hint}."


def sanitize_host_dbus() -> None:
    if in_flatpak():
        return
    addr = os.environ.get("DBUS_SESSION_BUS_ADDRESS", "")
    if not addr or "/run/flatpak/bus" in addr:
        rt = os.environ.get("XDG_RUNTIME_DIR", "").strip() or f"/run/user/{os.getuid()}"
        bus = Path(rt) / "bus"
        if bus.is_socket():
            os.environ["DBUS_SESSION_BUS_ADDRESS"] = f"unix:path={bus}"


def in_gnome_session() -> bool:
    return any(
        "gnome" in os.environ.get(k, "").lower()
        for k in ("XDG_CURRENT_DESKTOP", "XDG_SESSION_DESKTOP", "DESKTOP_SESSION")
    )


def in_kitty() -> bool:
    if not shutil.which("kitten"):
        return False
    return bool(os.environ.get("KITTY_WINDOW_ID") or os.environ.get("TERM") == "xterm-kitty")


def is_pretty_cli(argv: Sequence[str], binary_names: Sequence[str], raw_cmds: Sequence[str] = ()) -> bool:
    flags = _flag_slice(argv)
    if "--kv" in flags:
        return False
    if any(f in flags for f in ("--pretty", "--json", "-h", "--help")) or (len(flags) > 1 and flags[1] == "help"):
        return True
    if not sys.stdout.isatty():
        return False
    prog = Path(argv[0]).name if argv else ""
    first_arg = next((a.lower() for a in flags[1:] if not a.startswith("-")), "")
    if raw_cmds and first_arg in raw_cmds and prog.lstrip(".") not in binary_names:
        return False
    if prog.lstrip(".") in binary_names:
        return True
    return first_arg not in raw_cmds


def xdg_dir(env_key: str, default: Path) -> Path:
    raw = os.environ.get(env_key, "").strip()
    return Path(raw).expanduser() if raw else default


def escape_field(raw: object) -> str:
    s = "" if raw is None else str(raw)
    return (
        s.replace("\\", "\\\\")
        .replace("\x00", "\\0")
        .replace("\r", "\\r")
        .replace("\n", "\\n")
        .replace("\u2028", "\\n")
        .replace("\u2029", "\\n")
        .replace("=", "\\e")
        .replace(",", "\\c")
        .replace(";", "\\s")
        .replace("|", "\\p")
    )


def detect_image_magic_bytes(data: bytes, total_size: Optional[int] = None) -> Optional[str]:
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "png"
    if data.startswith(b"\xff\xd8\xff"):
        return "jpeg"
    if data.startswith((b"GIF87a", b"GIF89a")):
        return "gif"
    if len(data) >= 12 and data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "webp"
    if len(data) >= 26 and data.startswith(b"BM") and data[6:10] == b"\x00\x00\x00\x00":
        bmp_size, = struct.unpack_from("<I", data, 2)
        dib_size, = struct.unpack_from("<I", data, 14)
        expected = len(data) if total_size is None else total_size
        if bmp_size == expected and dib_size in (12, 40, 52, 56, 64, 108, 124):
            return "bmp"
    if data.startswith((b"II*\x00", b"MM\x00*")):
        return "tiff"
    if data.startswith(b"\x00\x00\x01\x00"):
        return "ico"
    return None


def _detect_image_magic(path: Path) -> Optional[str]:
    try:
        if not path.is_file():
            return None
        with open(path, "rb") as f:
            st = os.fstat(f.fileno())
            head = f.read(64)
    except OSError:
        return None
    return detect_image_magic_bytes(head, total_size=st.st_size)


def render_kitty_image(img_path: str | Path, max_w: int = 440, max_h: int = 220, align: str = "left") -> bool:
    if not in_kitty() or not sys.stdout.isatty():
        return False
    p = Path(img_path)
    fmt = _detect_image_magic(p)
    if not fmt:
        return False
    resolved = str(p.resolve())

    if shutil.which("magick"):
        try:
            conv = subprocess.run(
                ["magick", f"{fmt}:{resolved}[0]", "-auto-orient", "-thumbnail", f"{max_w}x{max_h}>", "png:-"],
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
            ["kitten", "icat", f"--align={align}", "--fit=height", "--stdin=no", resolved],
            timeout=4,
            check=False,
        )
        return res.returncode == 0
    except Exception:
        return False
