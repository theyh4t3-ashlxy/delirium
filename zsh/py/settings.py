#!/usr/bin/env python3
"""settings: interactive zsh, prompt, and terminal customizer."""

from __future__ import annotations

import argparse
import dataclasses
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
from collections.abc import Iterable, Sequence
from pathlib import Path

ZSH_DIR = Path(__file__).resolve().parent.parent

DEFAULT_PREFS: list[tuple[str, str]] = [
    ("SHOW_FASTFETCH", "false"),
    ("SHOW_SESSION_CHECKIN", "false"),
    ("SHOW_GIT_PROMPT", "true"),
    ("SHOW_CMD_TIMER", "true"),
    ("ENABLE_SYNTAX_CRITIC", "true"),
    ("PROMPT_STYLE", "two-line"),
    ("PROMPT_SYMBOL", "❯"),
    ("PROMPT_ACCENT", "primary"),
    ("PROMPT_BLANK_LINE", "true"),
    ("SHOW_PWD_ONLY", "false"),
    ("SHOW_SHLVL", "true"),
    ("SHOW_NIX_SHELL", "true"),
    ("PROMPT_HIDE_IDENTITY", "false"),
    ("PROMPT_ASCII", "auto"),
    ("PROMPT_GIT_BRANCH_MAX", "36"),
    ("PROMPT_SLOW_MIN", "5"),
    ("PROMPT_BANTER_MIN_COLS", "110"),
    ("CMD_TIMER_MIN", "1"),
    ("VI_CURSOR_SHAPE", "true"),
    ("KEY_BIND_MODE", "vi"),
    ("AUTO_LS", "false"),
    ("KAOMOJI_SET", "cute"),
    ("PREFERRED_EDITOR", "micro"),
    ("PREFERRED_FILE_MANAGER", "yazi"),
    ("SHOW_PROMPT_BANTER", "true"),
    ("SHOW_TIMESTAMP", "true"),
    ("TRANSIENT_PROMPT", "false"),
    ("SYNC_SUDO_PROMPT", "true"),
    ("CLEANUP_DAYS", "7"),
    ("PROMPT_CUSTOM_LEFT", "{nl}{id} {out}in {dir}{context} {face}{nl}{sym} "),
    ("PROMPT_CUSTOM_RIGHT", ""),
    ("PROMPT_CUSTOM_NAME", ""),
]

DEFAULT_PREFS_MAP: dict[str, str] = dict(DEFAULT_PREFS)

ALLOWED_KEYS: tuple[str, ...] = (
    "SHOW_FASTFETCH", "SHOW_SESSION_CHECKIN", "SHOW_GIT_PROMPT", "SHOW_CMD_TIMER",
    "ENABLE_SYNTAX_CRITIC", "PROMPT_STYLE", "PROMPT_SYMBOL", "PROMPT_ACCENT",
    "PROMPT_BLANK_LINE", "SHOW_PWD_ONLY", "SHOW_SHLVL", "SHOW_NIX_SHELL",
    "PROMPT_HIDE_IDENTITY", "PROMPT_ASCII", "PROMPT_GIT_BRANCH_MAX", "PROMPT_GIT_UNTRACKED",
    "PROMPT_SLOW_MIN", "PROMPT_BANTER_MIN_COLS", "PROMPT_SHLVL_MIN", "CMD_TIMER_MIN",
    "VI_CURSOR_SHAPE", "KEY_BIND_MODE", "AUTO_LS", "KAOMOJI_SET", "PREFERRED_EDITOR",
    "PREFERRED_FILE_MANAGER", "SHOW_PROMPT_BANTER", "SHOW_TIMESTAMP", "TRANSIENT_PROMPT",
    "SYNC_SUDO_PROMPT", "CLEANUP_DAYS",
    "PROMPT_CUSTOM_LEFT", "PROMPT_CUSTOM_RIGHT", "PROMPT_CUSTOM_NAME",
)

PRESET_KEYS: tuple[str, ...] = (
    "PROMPT_STYLE", "PROMPT_SYMBOL", "PROMPT_ACCENT", "PROMPT_BLANK_LINE",
    "SHOW_PWD_ONLY", "SHOW_NIX_SHELL", "PROMPT_HIDE_IDENTITY", "PROMPT_ASCII",
    "PROMPT_GIT_BRANCH_MAX", "PROMPT_SLOW_MIN", "PROMPT_BANTER_MIN_COLS",
    "KAOMOJI_SET", "TRANSIENT_PROMPT",
    "PROMPT_CUSTOM_LEFT", "PROMPT_CUSTOM_RIGHT", "PROMPT_CUSTOM_NAME",
)

PROMPT_STYLES: tuple[str, ...] = (
    "two-line", "open-line", "bash", "pure", "robby", "lambda",
    "face-prompt", "kaomoji-speech", "schematic", "capsule",
    "single-line", "minimal", "custom",
)

BOOL_SPECS: dict[str, tuple[str, str]] = {
    "blankline": ("PROMPT_BLANK_LINE", "prompt blank spacer line"),
    "newline": ("PROMPT_BLANK_LINE", "prompt blank spacer line"),
    "shortpath": ("SHOW_PWD_ONLY", "short folder-only path"),
    "pwdonly": ("SHOW_PWD_ONLY", "short folder-only path"),
    "pwd-only": ("SHOW_PWD_ONLY", "short folder-only path"),
    "shlvl": ("SHOW_SHLVL", "nested shell badge ([lvl:N])"),
    "nixshell": ("SHOW_NIX_SHELL", "nix shell badge ([nix])"),
    "nix-shell": ("SHOW_NIX_SHELL", "nix shell badge ([nix])"),
    "hideid": ("PROMPT_HIDE_IDENTITY", "hide user@host in prompt"),
    "hide-identity": ("PROMPT_HIDE_IDENTITY", "hide user@host in prompt"),
    "vicursor": ("VI_CURSOR_SHAPE", "vi cursor shape (bar/block)"),
    "vi-cursor": ("VI_CURSOR_SHAPE", "vi cursor shape (bar/block)"),
    "git": ("SHOW_GIT_PROMPT", "git prompt details"),
    "timer": ("SHOW_CMD_TIMER", "execution timer"),
    "critic": ("ENABLE_SYNTAX_CRITIC", "syntax critic & banter"),
    "checkin": ("SHOW_SESSION_CHECKIN", "session check-in on open"),
    "transient": ("TRANSIENT_PROMPT", "transient prompt collapse"),
    "sudoprompt": ("SYNC_SUDO_PROMPT", "sync sudo prompt with zsh"),
    "sudo-prompt": ("SYNC_SUDO_PROMPT", "sync sudo prompt with zsh"),
    "fastfetch": ("SHOW_FASTFETCH", "fastfetch on open"),
    "autols": ("AUTO_LS", "auto-ls on cd"),
    "auto-ls": ("AUTO_LS", "auto-ls on cd"),
    "banter": ("SHOW_PROMPT_BANTER", "prompt banter"),
    "clock": ("SHOW_TIMESTAMP", "right prompt clock"),
    "time": ("SHOW_TIMESTAMP", "right prompt clock"),
}

INT_SPECS: dict[str, tuple[str, str, int, int, str]] = {
    "timermin": ("CMD_TIMER_MIN", "command timer threshold", 0, 3600, "s"),
    "timer-min": ("CMD_TIMER_MIN", "command timer threshold", 0, 3600, "s"),
    "slowmin": ("PROMPT_SLOW_MIN", "slow command threshold", 1, 3600, "s"),
    "slow-min": ("PROMPT_SLOW_MIN", "slow command threshold", 1, 3600, "s"),
    "branchmax": ("PROMPT_GIT_BRANCH_MAX", "max git branch length (0 = unlimited)", 0, 256, ""),
    "branch-max": ("PROMPT_GIT_BRANCH_MAX", "max git branch length (0 = unlimited)", 0, 256, ""),
    "bantermin": ("PROMPT_BANTER_MIN_COLS", "banter min terminal columns", 0, 500, " cols"),
    "banter-min": ("PROMPT_BANTER_MIN_COLS", "banter min terminal columns", 0, 500, " cols"),
    "cleanup": ("CLEANUP_DAYS", "nix cleanup retention", 0, 365, "d"),
    "cleanup-days": ("CLEANUP_DAYS", "nix cleanup retention", 0, 365, "d"),
}

FOCUS_PRESET: dict[str, str] = {
    "KAOMOJI_SET": "none",
    "SHOW_PROMPT_BANTER": "false",
    "SHOW_SESSION_CHECKIN": "false",
    "ENABLE_SYNTAX_CRITIC": "false",
    "SHOW_FASTFETCH": "false",
    "SHOW_CMD_TIMER": "false",
    "SHOW_TIMESTAMP": "false",
    "TRANSIENT_PROMPT": "true",
}

EXPRESSIVE_PRESET: dict[str, str] = {
    "KAOMOJI_SET": "reactive",
    "SHOW_PROMPT_BANTER": "true",
    "SHOW_SESSION_CHECKIN": "true",
    "ENABLE_SYNTAX_CRITIC": "true",
    "SHOW_CMD_TIMER": "true",
    "SHOW_TIMESTAMP": "true",
    "TRANSIENT_PROMPT": "false",
}

KEY_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
UNSAFE_CHAR_RE = re.compile(r"""[\s'"\\$`{}\(\)\[\]|&;<>?*#%~]""")


def dotfiles_dir() -> Path:
    env_dir = os.environ.get("DOTFILES_DIR")
    if env_dir:
        return Path(env_dir).expanduser()
    candidate = ZSH_DIR.parent
    if (candidate / "flake.nix").exists() or (candidate / ".git").exists():
        return candidate
    return Path.home() / ".local" / "share" / "dotfiles"


def prefs_file_path() -> Path:
    env_p = os.environ.get("PREFS_FILE")
    if env_p:
        return Path(env_p).expanduser()
    cfg_root = Path(os.environ.get("XDG_CONFIG_HOME") or (Path.home() / ".config")).expanduser()
    return cfg_root / "zsh" / "user_prefs.conf"


def prompt_presets_dir() -> Path:
    state_home = Path(os.environ.get("XDG_STATE_HOME") or (Path.home() / ".local" / "state")).expanduser()
    return state_home / "zsh" / "prompts"


def writable_dest(dest: Path) -> Path:
    if dest.is_symlink():
        try:
            resolved = dest.resolve()
            if os.access(resolved.parent, os.W_OK):
                return resolved
        except OSError:
            pass
    return dest


def quote_pref_val(val: str) -> str:
    if val == "" or UNSAFE_CHAR_RE.search(val):
        out: list[str] = ["$'"]
        for ch in val:
            if ch == "\\":
                out.append("\\\\")
            elif ch == "'":
                out.append("\\'")
            elif ch == "\n":
                out.append("\\n")
            elif ch == "\r":
                out.append("\\r")
            elif ch == "\t":
                out.append("\\t")
            elif ord(ch) < 32 or ord(ch) == 127:
                out.append(f"\\x{ord(ch):02x}")
            else:
                out.append(ch)
        out.append("'")
        return "".join(out)
    return val


def _decode_ansi_c_escapes(inner: str) -> str:
    out: list[str] = []
    i = 0
    n = len(inner)
    simple = {"a": "\a", "b": "\b", "e": "\x1b", "E": "\x1b", "f": "\f", "n": "\n", "r": "\r", "t": "\t", "v": "\v", "\\": "\\", "'": "'", '"': '"', "?": "?"}
    while i < n:
        ch = inner[i]
        if ch == "\\" and i + 1 < n:
            nxt = inner[i + 1]
            if nxt in simple:
                out.append(simple[nxt])
                i += 2
                continue
            if nxt == "x":
                m = re.match(r"[0-9a-fA-F]{1,2}", inner[i + 2:])
                if m:
                    out.append(chr(int(m.group(0), 16)))
                    i += 2 + len(m.group(0))
                    continue
            if nxt == "u":
                m = re.match(r"[0-9a-fA-F]{1,4}", inner[i + 2:])
                if m:
                    out.append(chr(int(m.group(0), 16)))
                    i += 2 + len(m.group(0))
                    continue
            if nxt == "U":
                m = re.match(r"[0-9a-fA-F]{1,8}", inner[i + 2:])
                if m:
                    out.append(chr(int(m.group(0), 16)))
                    i += 2 + len(m.group(0))
                    continue
            if "0" <= nxt <= "7":
                m = re.match(r"[0-7]{1,3}", inner[i + 1:])
                if m:
                    out.append(chr(int(m.group(0), 8)))
                    i += 1 + len(m.group(0))
                    continue
        out.append(ch)
        i += 1
    return "".join(out)


def unquote_zsh_val(raw: str) -> str:
    s = raw.strip()
    if s.startswith("$'") and s.endswith("'") and len(s) >= 3:
        return _decode_ansi_c_escapes(s[2:-1])
    if len(s) >= 2 and s.startswith("'") and s.endswith("'"):
        return s[1:-1]
    if len(s) >= 2 and s.startswith('"') and s.endswith('"'):
        inner = s[1:-1]
        inner = inner.replace('\\"', '"').replace("\\\\", "\\").replace("\\$", "$")
        return inner
    return s


def parse_kv_file(path: Path, allowed: Sequence[str] | None = ALLOWED_KEYS) -> dict[str, str]:
    out: dict[str, str] = {}
    if not path.is_file():
        return out
    allow_set = set(allowed) if allowed is not None else None
    for raw_line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw_line.rstrip("\r")
        stripped = line.strip()
        if not stripped or stripped.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        k = k.strip()
        if not KEY_RE.match(k):
            continue
        if allow_set is not None and k not in allow_set:
            continue
        out[k] = unquote_zsh_val(v)
    return out


def atomic_write_lines(dest: Path, lines: Iterable[str]) -> None:
    target = writable_dest(dest)
    target.parent.mkdir(parents=True, exist_ok=True)
    payload = "\n".join(lines) + "\n"
    fd, tmp_name = tempfile.mkstemp(prefix=".prefs.", dir=str(target.parent.resolve()))
    tmp_path = Path(tmp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(payload)
        os.replace(tmp_path, target)
    except Exception:
        try:
            tmp_path.unlink(missing_ok=True)
        except OSError:
            pass
        raise


def _is_ascii_ui(prefs: dict[str, str]) -> bool:
    mode = prefs.get("PROMPT_ASCII", "auto").lower()
    term = os.environ.get("TERM", "")
    if mode in ("true", "1", "yes", "on"):
        return True
    if mode == "auto" and term in ("linux", "dumb", "vt100", "vt220", "cons25"):
        return True
    return False


class ActionSink:
    def __init__(self, path: str | None) -> None:
        self.path = Path(path) if path else None
        self.actions: list[str] = []

    def emit(self, action: str) -> None:
        if action not in self.actions:
            self.actions.append(action)

    def flush(self) -> None:
        if not self.path or not self.actions:
            return
        self.path.write_text("\n".join(self.actions) + "\n", encoding="utf-8")


def msg(level: str, text: str, ascii_mode: bool = False) -> None:
    stream = sys.stderr if level == "err" else sys.stdout
    use_color = not os.environ.get("NO_COLOR") and stream.isatty() and os.environ.get("TERM") != "dumb"
    rst = "\x1b[0m" if use_color else ""
    colors = {
        "ok": "\x1b[32m",
        "warn": "\x1b[33m",
        "del": "\x1b[33m",
        "err": "\x1b[31m",
        "info": "\x1b[35m",
        "dim": "\x1b[90m",
        "head": "\x1b[34m",
    }
    icons = {
        "ok": "[ok] " if ascii_mode else "󰄲 ",
        "warn": "[!] " if ascii_mode else "󰀦 ",
        "err": "[x] " if ascii_mode else "󰅚 ",
        "info": "[*] " if ascii_mode else "󰄛 ",
        "head": "> " if ascii_mode else "󰞷 ",
        "del": "[-] " if ascii_mode else "󰆴 ",
        "dim": "",
    }
    c = colors.get(level, "") if use_color else ""
    ico = icons.get(level, "")
    print(f"{c}{ico}{text}{rst}", file=stream)


def load_prefs(prefs_path: Path) -> dict[str, str]:
    if not prefs_path.is_file():
        init_prefs(prefs_path)
    raw = parse_kv_file(prefs_path, ALLOWED_KEYS)
    merged = dict(DEFAULT_PREFS_MAP)
    merged.update(raw)
    return merged


def init_prefs(prefs_path: Path) -> None:
    lines = [f"{k}={quote_pref_val(v)}" for k, v in DEFAULT_PREFS]
    atomic_write_lines(prefs_path, lines)


def save_prefs(
    prefs_path: Path,
    updates: dict[str, str],
    deletes: Sequence[str] = (),
    actions: ActionSink | None = None,
) -> None:
    clean_updates = {k: str(v) for k, v in updates.items() if KEY_RE.match(k)}
    del_set = set(deletes) - set(clean_updates.keys())
    if not clean_updates and not del_set:
        return

    target = writable_dest(prefs_path)
    existing_lines: list[str] = []
    if target.is_file():
        existing_lines = target.read_text(encoding="utf-8", errors="replace").splitlines()

    seen: set[str] = set()
    out_lines: list[str] = []
    for raw_line in existing_lines:
        line = raw_line.rstrip("\r")
        if "=" in line:
            k = line.split("=", 1)[0].strip()
            if k in del_set:
                continue
            if k in clean_updates:
                if k not in seen:
                    out_lines.append(f"{k}={quote_pref_val(clean_updates[k])}")
                    seen.add(k)
                continue
        out_lines.append(line)

    for k, v in clean_updates.items():
        if k not in seen:
            out_lines.append(f"{k}={quote_pref_val(v)}")

    atomic_write_lines(prefs_path, out_lines)
    if actions is not None:
        actions.emit("RELOAD_PREFS")
        if "KEY_BIND_MODE" in clean_updates:
            actions.emit("RELOAD_KEYBINDS")
        if "VI_CURSOR_SHAPE" in clean_updates:
            actions.emit("RELOAD_VICURSOR")


def resolve_editor(prefs: dict[str, str]) -> list[str]:
    raw = prefs.get("PREFERRED_EDITOR") or os.environ.get("EDITOR") or "micro"
    parts = raw.split()
    if parts and shutil.which(parts[0]):
        return parts
    for cand in ("nvim", "micro", "hx", "vim", "vi", "nano"):
        if shutil.which(cand):
            return [cand]
    return []


def edit_file(path: Path, prefs: dict[str, str], actions: ActionSink | None) -> int:
    if actions is not None and not sys.stdin.isatty():
        actions.emit(f"EDIT:{path}")
        return 0
    ed = resolve_editor(prefs)
    if not ed:
        msg("err", "no editor found in PATH", _is_ascii_ui(prefs))
        return 1
    return subprocess.call(ed + ["--", str(path)])


def open_file_manager(target: Path, prefs: dict[str, str], actions: ActionSink | None) -> int:
    pref = prefs.get("PREFERRED_FILE_MANAGER", "").strip().lower()
    if pref == "yazi" or not pref:
        if actions is not None:
            actions.emit(f"OPEN_FM:{target}")
            return 0
        if shutil.which("yazi"):
            return subprocess.call(["yazi", str(target)])
    if shutil.which(pref):
        subprocess.Popen([pref, str(target)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        return 0
    for cand in ("dolphin", "nautilus", "thunar"):
        if shutil.which(cand):
            subprocess.Popen([cand, str(target)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
            return 0
    if actions is not None:
        actions.emit(f"OPEN_FM:{target}")
    return 0


def run_fzf(items: Sequence[str], header: str, height: str = "50%", extra: Sequence[str] = ()) -> str | None:
    fzf_bin = shutil.which("fzf")
    if not fzf_bin:
        return None
    proc = subprocess.run(
        [fzf_bin, f"--header={header}", "--reverse", f"--height={height}", *extra],
        input="\n".join(items),
        text=True,
        capture_output=False,
        stdout=subprocess.PIPE,
    )
    if proc.returncode != 0:
        return None
    return proc.stdout.rstrip("\n")


@dataclasses.dataclass(frozen=True)
class ModuleSpec:
    mod_id: str
    aliases: tuple[str, ...]
    rel_path: str
    desc: str


def resolve_spec_target(base_dir: Path, spec_path: str) -> str:
    if spec_path.startswith("dir:"):
        sub = spec_path[4:]
        p = Path(sub) if sub.startswith("/") else (base_dir / sub)
        return f"dir:{p}"
    p = Path(spec_path)
    return str(p if p.is_absolute() else (base_dir / spec_path))


def open_module(
    header: str,
    base_dir: Path,
    arg: str,
    subdirs: Sequence[str],
    exts: Sequence[str],
    specs: Sequence[ModuleSpec],
    prefs: dict[str, str],
    actions: ActionSink | None,
) -> int:
    target = ""
    if arg:
        for sp in specs:
            if arg in sp.aliases:
                target = resolve_spec_target(base_dir, sp.rel_path)
                break
        if not target and ".." not in arg and not arg.startswith("/"):
            probes: list[Path] = [base_dir / arg]
            for ext in exts:
                probes.append(base_dir / f"{arg}.{ext}")
            for sd in subdirs:
                probes.append(base_dir / sd / arg)
                for ext in exts:
                    probes.append(base_dir / sd / f"{arg}.{ext}")
            for cand in probes:
                if cand.is_file():
                    target = str(cand)
                    break

    if not target:
        rows = [f"{sp.mod_id:<12} ({sp.desc})" for sp in specs]
        if not shutil.which("fzf"):
            msg("info", header, _is_ascii_ui(prefs))
            for r in rows:
                print(r)
            return 0
        pick = run_fzf(rows, header, "50%")
        if not pick:
            return 0
        sel = pick.split()[0]
        for sp in specs:
            if sp.mod_id == sel:
                target = resolve_spec_target(base_dir, sp.rel_path)
                break

    if target.startswith("dir:"):
        return open_file_manager(Path(target[4:]), prefs, actions)
    target_path = Path(target)
    if target and target_path.is_file():
        return edit_file(target_path, prefs, actions)
    msg("err", f"file not found: {target or arg}", _is_ascii_ui(prefs))
    return 1


def module_specs_for(cat: str, dots: Path, prefs_path: Path) -> tuple[str, Path, tuple[str, ...], tuple[str, ...], list[ModuleSpec]] | None:
    if cat in ("nvim", "neovim"):
        return (
            "[neovim lua configs | choose module to edit]",
            dots / "nvim",
            ("lua/config", "lua/plugins", "lua/plugins/lsp"),
            ("lua",),
            [
                ModuleSpec("init", ("init", "root", "main"), "init.lua", "init.lua root entrypoint"),
                ModuleSpec("keybinds", ("keybinds", "keys", "bind", "binds"), "lua/config/keybinds.lua", "custom IJKL home row binds, insert mode, shortcuts"),
                ModuleSpec("options", ("options", "opt", "settings"), "lua/config/options.lua", "tabs, line numbers, smoothscroll, split settings"),
                ModuleSpec("roast", ("roast", "roasts"), "lua/config/roast.lua", "neovim home-row critic"),
                ModuleSpec("cheatsheet", ("cheatsheet", "cheat", "help"), "lua/config/cheatsheet.lua", "interactive floating cheatsheet"),
                ModuleSpec("theme", ("theme",), "lua/config/theme.lua", "ANSI highlight overrides"),
                ModuleSpec("colors", ("colors", "color"), "lua/config/colors.lua", "matugen generated truecolor palette"),
                ModuleSpec("color-plugin", ("color-plugin", "lualine"), "lua/plugins/color.lua", "plugin color integration"),
                ModuleSpec("lazy", ("lazy", "plugins", "pkg"), "lua/config/lazy.lua", "lazy.lua package manager bootstrap"),
                ModuleSpec("lsp", ("lsp",), "lua/plugins/lsp/lsp.lua", "language server configurations"),
                ModuleSpec("treesitter", ("treesitter", "ts", "tree"), "lua/plugins/treesitter.lua", "syntax treesitter parsers & indent"),
                ModuleSpec("telescope", ("telescope", "tele", "find"), "lua/plugins/telescope.lua", "fuzzy finder & fzf native mappings"),
                ModuleSpec("markdown", ("markdown", "render", "md"), "lua/plugins/render-markdown.lua", "render-markdown & live preview"),
                ModuleSpec("preview", ("preview", "mp"), "lua/plugins/markdown-preview.lua", "markdown-preview plugin"),
                ModuleSpec("gitsigns", ("gitsigns", "git", "diff"), "lua/plugins/gitsigns.lua", "git diff hunks, blame, signs"),
                ModuleSpec("directory", ("directory", "dir", "all"), f"dir:{dots / 'nvim'}", "browse nvim dotfiles in file manager"),
            ],
        )
    if cat == "zsh":
        return (
            "[zsh configs | choose module to edit]",
            dots / "zsh",
            ("core", "prompt", "tools", "functions", "modules", "nuke", "py"),
            ("zsh", "py"),
            [
                ModuleSpec("sources", ("sources", "main", "init"), "sources.zsh", "master modular zsh entrypoint"),
                ModuleSpec("aliases", ("aliases", "alias"), "aliases.zsh", "cli aliases, rebuilds & shorthand commands"),
                ModuleSpec("plugins", ("plugins", "plug"), "plugins.zsh", "fzf-tab, autosuggestions, syntax highlighting"),
                ModuleSpec("exports", ("exports", "export", "env"), "exports.zsh", "environment variables, path, default pager"),
                ModuleSpec("core", ("core",), "core/completion.zsh", "history, completions, keybinds & .zwc compiler"),
                ModuleSpec("prompt", ("prompt", "theme"), "prompt/hooks.zsh", "modular reactive kaomoji prompt (colors/git/mood/render/hooks)"),
                ModuleSpec("tools", ("tools", "tool"), "tools/fs.zsh", "eza, bat, fd, rg, zoxide, yazi & fzf wrappers"),
                ModuleSpec("functions", ("functions", "func"), "functions/files.zsh", "file, nav, nix & utility functions"),
                ModuleSpec("critic", ("critic", "banter"), "modules/critic.zsh", "unified syntax critic, banter & session check-in"),
                ModuleSpec("nuke", ("nuke",), "nuke/run.zsh", "interactive process sniper"),
                ModuleSpec("settings", ("settings", "config"), "py/settings.py", "python settings engine + zsh wrapper"),
                ModuleSpec("help", ("help",), "modules/help.zsh", "quick cheatsheet & reference guide"),
                ModuleSpec("prefs", ("prefs", "user"), str(prefs_path), "raw user_prefs.conf key-value pairs"),
                ModuleSpec("directory", ("directory", "dir", "all"), f"dir:{dots / 'zsh'}", "browse zsh dotfiles in file manager"),
            ],
        )
    if cat in ("hypr", "hyprland"):
        return (
            "[hyprland lua configs | choose module to edit]",
            dots / "hypr",
            (),
            ("lua",),
            [
                ModuleSpec("binds", ("binds", "bind", "keys"), "binds.lua", "keybindings, mouse binds, hardware toggles"),
                ModuleSpec("anims", ("anims", "anim", "animations"), "anims.lua", "window animations & bezier curves"),
                ModuleSpec("config", ("config", "conf", "general"), "config.lua", "general gaps, borders, layout, decoration"),
                ModuleSpec("monitors", ("monitors", "monitor", "mon"), "monitors.lua", "display resolution, refresh rate, position"),
                ModuleSpec("rules", ("rules", "rule"), "rules.lua", "window rules, float rules, layer rules"),
                ModuleSpec("startup", ("startup", "start", "exec"), "startup.lua", "autostart daemons, wallpaper, polkit"),
                ModuleSpec("colors", ("colors", "color", "theme"), "colors.lua", "matugen theme color mappings"),
                ModuleSpec("gestures", ("gestures", "gesture", "swipe"), "gestures.lua", "touchpad workspace swipes"),
                ModuleSpec("main", ("main", "init", "root"), "hyprland.lua", "hyprland.lua root loader"),
                ModuleSpec("directory", ("directory", "dir", "all"), f"dir:{dots / 'hypr'}", "browse hyprland dotfiles in file manager"),
            ],
        )
    if cat in ("qs", "quickshell"):
        state_home = Path(os.environ.get("XDG_STATE_HOME") or (Path.home() / ".local" / "state")).expanduser()
        return (
            "[quickshell configs | choose module to edit]",
            dots / "quickshell",
            ("widgets", "lockscreen", "bar", "controls", "services", "scripts"),
            ("qml", "py", "mjs", "conf"),
            [
                ModuleSpec("shell", ("shell", "main", "root"), "shell.qml", "shell.qml root desktop composition"),
                ModuleSpec("theme", ("theme", "colors"), "Theme.qml", "Theme.qml matugen tokens & dimensions"),
                ModuleSpec("settings", ("settings", "conf"), str(state_home / "quickshell" / "settings.conf"), "settings.conf quickshell runtime state"),
                ModuleSpec("widgets", ("widgets", "widget"), "dir:widgets", "browse widgets folder"),
                ModuleSpec("scripts", ("scripts", "script"), "dir:scripts", "cli.py, wallpaper.py, etc."),
                ModuleSpec("bar", ("bar",), "dir:bar", "status bar components"),
                ModuleSpec("lockscreen", ("lockscreen", "lock"), "dir:lockscreen", "lockscreen & studio drawer"),
                ModuleSpec("directory", ("directory", "dir", "all"), f"dir:{dots / 'quickshell'}", "browse quickshell dotfiles in file manager"),
            ],
        )
    if cat in ("nix", "nixos"):
        return (
            "[nixos configs | choose file to edit]",
            dots / "nixos",
            (),
            ("nix",),
            [
                ModuleSpec("config", ("config", "configuration", "conf"), "configuration.nix", "configuration.nix - system packages, tlp, fan daemon"),
                ModuleSpec("hardware", ("hardware", "hw"), "hardware-configuration.nix", "hardware-configuration.nix - mount points & cpu drivers"),
                ModuleSpec("flake", ("flake",), str(dots / "flake.nix"), "flake.nix - inputs & system outputs"),
                ModuleSpec("fan", ("fan", "fancontrol"), str(dots / "pkgs/fan-control/default.nix"), "pkgs/fan-control/default.nix - fan control derivation"),
                ModuleSpec("sddm", ("sddm", "greeter"), str(dots / "pkgs/delirium-sddm/Main.qml"), "pkgs/delirium-sddm/Main.qml - custom sddm greeter"),
                ModuleSpec("directory", ("directory", "dir", "all"), f"dir:{dots / 'nixos'}", "browse nixos dotfiles in file manager"),
            ],
        )
    if cat == "matugen":
        return (
            "[matugen configs & templates]",
            dots / "matugen",
            ("templates",),
            ("toml", "css", "conf", "lua", "zsh"),
            [
                ModuleSpec("config", ("config", "conf", "toml"), "config.toml", "config.toml matugen targets & hooks"),
                ModuleSpec("ptyxis", ("ptyxis",), "templates/ptyxis-colors.palette", "templates/ptyxis-colors.palette"),
                ModuleSpec("gnome-shell", ("gnome-shell", "gnome"), "templates/gnome-shell.css", "templates/gnome-shell.css"),
                ModuleSpec("gtk4", ("gtk4",), "templates/gtk4.css", "templates/gtk4.css"),
                ModuleSpec("gtk3", ("gtk3",), "templates/gtk3.css", "templates/gtk3.css"),
                ModuleSpec("kitty", ("kitty",), "templates/kitty-colors.conf", "templates/kitty-colors.conf"),
                ModuleSpec("zsh", ("zsh",), "templates/zsh-colors.zsh", "templates/zsh-colors.zsh"),
                ModuleSpec("nvim", ("nvim",), "templates/nvim-colors.lua", "templates/nvim-colors.lua"),
                ModuleSpec("hypr", ("hypr", "hyprland"), "templates/hyprland-colors.lua", "templates/hyprland-colors.lua"),
                ModuleSpec("palette", ("palette", "qs"), "templates/palette.css", "templates/palette.css"),
                ModuleSpec("hooks", ("hooks", "scripts"), "dir:post-hook-scripts", "browse post-hook-scripts/ folder"),
                ModuleSpec("directory", ("directory", "dir", "all"), f"dir:{dots / 'matugen'}", "browse matugen dotfiles"),
            ],
        )
    return None


def preview_prompt(
    prefs: dict[str, str],
    style: str = "",
    left: str = "",
    right: str = "",
    exit_code: int = 0,
    keymap: str = "main",
) -> None:
    zsh_bin = shutil.which("zsh")
    if not zsh_bin:
        return
    env = os.environ.copy()
    env.update(prefs)
    env.setdefault("COLUMNS", str(shutil.get_terminal_size((80, 24)).columns))
    if style:
        env["PROMPT_STYLE"] = style
    if left:
        env["PROMPT_CUSTOM_LEFT"] = left
    if right:
        env["PROMPT_CUSTOM_RIGHT"] = right
    env["_PREVIEW_EXIT"] = str(exit_code)
    env["_PREVIEW_KEYMAP"] = keymap
    script = r'''
        emulate -L zsh
        unsetopt xtrace prompt_subst
        local z="$1"
        for f in colors git mood render hooks; do
            [[ -f "$z/prompt/$f.zsh" ]] && source "$z/prompt/$f.zsh"
        done
        _GP_EXIT="${_PREVIEW_EXIT:-0}"
        _GP_KEYMAP="${_PREVIEW_KEYMAP:-main}"
        _GP_MOOD_KEY=""
        (( $+functions[_gp_sync_opts] )) && _gp_sync_opts
        _gp_colors; _gp_git; _gp_mood; _gp_build 1
        print -rP -- "${_GP_LEFT}ls -la"
        if [[ -n "${_GP_RIGHT-}" ]]; then
            if (( _GP_NO_COLOR )); then
                print -rP -- "rprompt: ${_GP_RIGHT}"
            else
                print -rP -- "%F{8}rprompt:%f ${_GP_RIGHT}"
            fi
        fi
    '''
    subprocess.run([zsh_bin, "-f", "-c", script, "settings-preview", str(ZSH_DIR)], env=env, check=False)


def sanitize_preset_name(raw: str) -> str | None:
    name = re.sub(r"[^A-Za-z0-9_.-]", "-", raw)
    name = re.sub(r"\.{2,}", "-", name).strip("-.")
    if not name or "/" in name or ".." in name:
        return None
    return name


def save_prompt_preset(name: str, prefs: dict[str, str], prefs_path: Path, actions: ActionSink | None) -> int:
    ascii_mode = _is_ascii_ui(prefs)
    if not name:
        if not sys.stdin.isatty():
            msg("err", "preset name required in non-interactive mode", ascii_mode)
            return 1
        try:
            name = input("preset name (e.g. chill-bar): ").strip()
        except EOFError:
            return 0
    clean = sanitize_preset_name(name)
    if not clean:
        msg("err", "invalid preset name", ascii_mode)
        return 1

    pdir = prompt_presets_dir()
    pdir.mkdir(parents=True, exist_ok=True)
    target = pdir / f"{clean}.prompt"
    lines = [f"# saved prompt preset: {clean}"]
    for k in PRESET_KEYS:
        if k == "PROMPT_CUSTOM_NAME":
            continue
        lines.append(f"{k}={quote_pref_val(prefs.get(k, DEFAULT_PREFS_MAP.get(k, '')))}")
    lines.append(f"PROMPT_CUSTOM_NAME={quote_pref_val(clean)}")
    atomic_write_lines(target, lines)
    save_prefs(prefs_path, {"PROMPT_CUSTOM_NAME": clean}, actions=actions)
    prefs["PROMPT_CUSTOM_NAME"] = clean
    msg("ok", f"saved prompt preset -> {clean} ({target})", ascii_mode)
    return 0


def load_prompt_preset(name: str, prefs: dict[str, str], prefs_path: Path, actions: ActionSink | None) -> int:
    ascii_mode = _is_ascii_ui(prefs)
    pdir = prompt_presets_dir()
    if not pdir.is_dir():
        msg("warn", "no saved prompt presets yet", ascii_mode)
        return 0

    if not name:
        files = sorted(p.stem for p in pdir.glob("*.prompt"))
        if not files:
            msg("warn", "no saved prompt presets yet", ascii_mode)
            return 0
        if not shutil.which("fzf"):
            msg("info", "available presets:", ascii_mode)
            for f in files:
                print(f)
            return 0
        picked = run_fzf(
            files,
            "[saved prompt presets | select to load]",
            "45%",
            extra=("--preview", f"cat -- {shlex.quote(str(pdir))}/{{}}.prompt", "--preview-window=right:55%:wrap"),
        )
        if not picked:
            return 0
        name = picked

    if name.endswith(".prompt"):
        name = name[:-7]
    if not name or "/" in name or ".." in name or name.startswith("."):
        msg("err", f"invalid preset name: {name}", ascii_mode)
        return 1
    target = pdir / f"{name}.prompt"
    if not target.is_file():
        msg("err", f"preset not found: {name}", ascii_mode)
        return 1

    loaded = parse_kv_file(target, PRESET_KEYS)
    if not loaded:
        msg("err", f"failed to read preset: {target}", ascii_mode)
        return 1
    loaded.setdefault("PROMPT_CUSTOM_NAME", name)
    pstyle = loaded.get("PROMPT_STYLE", "").lower()
    if pstyle and pstyle not in PROMPT_STYLES:
        msg("warn", f"unknown PROMPT_STYLE '{pstyle}' in preset (falling back to two-line)", ascii_mode)
    save_prefs(prefs_path, loaded, actions=actions)
    prefs.update(loaded)
    msg("ok", f"loaded prompt preset -> {name}", ascii_mode)
    preview_prompt(prefs, prefs.get("PROMPT_STYLE", "two-line"))
    return 0


def prompt_presets_hub(prefs: dict[str, str], prefs_path: Path, actions: ActionSink | None) -> int:
    if not shutil.which("fzf"):
        return load_prompt_preset("", prefs, prefs_path, actions)
    pdir = prompt_presets_dir()
    while True:
        pcount = len(list(pdir.glob("*.prompt"))) if pdir.is_dir() else 0
        active = prefs.get("PROMPT_CUSTOM_NAME") or "none"
        choice = run_fzf(
            [
                f"󰉋 load saved preset ({pcount} available)",
                "󰆓 save current prompt as new preset",
                "󰆴 delete a saved preset",
                f"󰈙 open presets folder ({pdir})",
                "󰁍 back",
            ],
            f"[saved prompt profiles | active: {active}]",
            "35%",
        )
        if not choice or "back" in choice:
            return 0
        if "load saved" in choice:
            load_prompt_preset("", prefs, prefs_path, actions)
        elif "save current" in choice:
            save_prompt_preset("", prefs, prefs_path, actions)
        elif "open presets" in choice:
            pdir.mkdir(parents=True, exist_ok=True)
            open_file_manager(pdir, prefs, actions)
        elif "delete a saved" in choice and pdir.is_dir():
            files = sorted(p.stem for p in pdir.glob("*.prompt"))
            if not files:
                continue
            del_name = run_fzf(files, "[choose preset to delete]", "35%")
            if del_name and "/" not in del_name and ".." not in del_name:
                target = pdir / f"{del_name}.prompt"
                if target.is_file():
                    target.unlink()
                    if prefs.get("PROMPT_CUSTOM_NAME") == del_name:
                        save_prefs(prefs_path, {"PROMPT_CUSTOM_NAME": ""}, actions=actions)
                        prefs["PROMPT_CUSTOM_NAME"] = ""
                    msg("del", f"deleted preset: {del_name}", _is_ascii_ui(prefs))


def custom_prompt_builder(prefs: dict[str, str], prefs_path: Path, actions: ActionSink | None) -> int:
    ascii_mode = _is_ascii_ui(prefs)
    if not shutil.which("fzf"):
        msg("err", "fzf is required for the interactive custom prompt builder", ascii_mode)
        return 1

    left_tokens = [
        "{nl}        newline (for multi-line prompt)",
        "{id}        user@host",
        "{user}      username only",
        "{host}      hostname only",
        "{dir}       working dir (respects shortpath setting)",
        "{pwd}       current folder name only",
        "{full}      full ~/... path",
        "{git}       parenthesized git branch + counts + stash + action",
        "{git_raw}   un-parenthesized git badge with counts + stash + action",
        "{git_short} compact git branch + counts",
        "{branch}    plain branch name only",
        "{action}    in-progress git rebase/am/merge/cherry/revert/bisect",
        "{stash}     git stash count badge (≡N / $N)",
        "{vi}        vi normal-mode [n] badge (blank in emacs/viins)",
        "{venv}      python/conda env badge",
        "{nix}       nix shell [nix] badge",
        "{extras}    lock / gone / jobs / ssh / shlvl / nix",
        "{context}   {git}{venv}{extras} combined",
        "{face}      active kaomoji",
        "{sym}       configured prompt symbol",
        "{dollar}    classic $ / # indicator",
        "{time24}    24h clock HH:MM:SS",
        "{pri}       primary theme color",
        "{sec}       secondary theme color",
        "{ter}       tertiary theme color",
        "{out}       muted outline color",
        "{ok}        green color",
        "{wrn}       yellow color",
        "{err}       red color",
        "{acc}       accent / exit status color",
        "{miss}      non-zero exit accent color",
        "{rst}       reset foreground color (%f)",
    ]
    right_tokens = [
        "{exit}      non-zero exit code / signal badge",
        "{timer}     last command duration",
        "{banter}    wide-screen banter line",
        "{time}      timestamp (respects clock toggle)",
        "{time24}    24h clock always",
        "{time12}    12h clock always",
        "{date}      mm/dd date",
        "{git}       parenthesized git badge",
        "{git_raw}   un-parenthesized git badge",
        "{git_short} compact git badge",
        "{action}    git rebase/am/merge/bisect badge",
        "{stash}     git stash count badge",
        "{vi}        vi normal-mode [n] badge",
        "{face}      active kaomoji",
    ]
    starters = [
        "standard-two   :: {nl}{id} {out}in {dir}{context} {face}{nl}{sym} ",
        "open-rail      :: {nl}{out}│ {id} {out}· {dir}{context} {face}{nl}{acc}┃ {vi}{sym} ",
        "circuit-bus    :: {nl}{out}┌─┬[ {id} :: {dir}{out} ] {face}{nl}{out}│ └─┤ {git_raw}{venv}{extras}{nl}{out}└──╼ {vi}{sym} ",
        "bash-remix     :: {ok}{user}{out}@{ok}{host}{out}:{pri}{dir}{context} {face} {vi}{dollar} ",
        "minimal-clean  :: {pwd}{git_short}{venv}{extras} {face} {vi}{sym} ",
        "time-capsule   :: {out}[{time24}{out}] {dir}{git_raw}{venv} {face} {vi}{sym} ",
        "pure-kaomoji   :: {nl}{dir}{context} {face}{nl}{vi}{sym} ",
    ]
    tight_tokens = {"{nl}", "{git}", "{venv}", "{nix}", "{extras}", "{context}", "{rst}"}

    while True:
        d_left = prefs.get("PROMPT_CUSTOM_LEFT") or "{nl}{id} {out}in {dir}{context} {face}{nl}{sym} "
        print()
        msg("head", "live custom prompt preview:", ascii_mode)
        preview_prompt(prefs, "custom")
        print(f"left:  {d_left}")
        print(f"right: {prefs.get('PROMPT_CUSTOM_RIGHT') or '<auto default right prompt>'}")

        choice = run_fzf(
            [
                "󰏫 edit left template",
                "󰏫 edit right template (or 'none' to hide)",
                "󰐕 append token to left template",
                "󰐕 append token to right template",
                "󰚰 load starter custom template",
                "󰄲 apply & activate PROMPT_STYLE=custom",
                "󰆓 save current prompt as named preset",
                "󰉋 saved presets (load / delete)",
                "󰁍 back",
            ],
            "[custom prompt builder | tokens + zsh % codes supported]",
            "45%",
        )
        if not choice or "back" in choice:
            return 0
        if "edit left template" in choice:
            msg("dim", "tokens: {nl} {id} {user} {host} {dir} {pwd} {full} {git} {git_raw} {git_short} {branch} {action} {stash} {vi} {venv} {nix} {extras} {face} {sym} {dollar} {pri} {sec} {ter} {out} {acc} {miss} {rst}", ascii_mode)
            try:
                edited = input(f"left [{d_left}]> ")
            except EOFError:
                continue
            upd = {"PROMPT_CUSTOM_LEFT": edited or d_left, "PROMPT_STYLE": "custom", "PROMPT_CUSTOM_NAME": ""}
            save_prefs(prefs_path, upd, actions=actions)
            prefs.update(upd)
        elif "edit right template" in choice:
            msg("dim", "tokens: {exit} {timer} {banter} {time} {time24} {time12} {date} {git} {git_raw} {git_short} {action} {stash} {vi} {face} (blank = auto, 'none' = empty)", ascii_mode)
            try:
                edited = input(f"right [{prefs.get('PROMPT_CUSTOM_RIGHT', '')}]> ")
            except EOFError:
                continue
            upd = {"PROMPT_CUSTOM_RIGHT": edited, "PROMPT_STYLE": "custom", "PROMPT_CUSTOM_NAME": ""}
            save_prefs(prefs_path, upd, actions=actions)
            prefs.update(upd)
        elif "append token to left" in choice:
            pick = run_fzf(left_tokens, "[choose token to append to left template]", "55%")
            if pick:
                tok = pick.split()[0]
                sep = "" if (not d_left or d_left.endswith(" ") or d_left.endswith("{nl}") or tok in tight_tokens) else " "
                upd = {"PROMPT_CUSTOM_LEFT": f"{d_left}{sep}{tok}", "PROMPT_STYLE": "custom", "PROMPT_CUSTOM_NAME": ""}
                save_prefs(prefs_path, upd, actions=actions)
                prefs.update(upd)
        elif "append token to right" in choice:
            pick = run_fzf(right_tokens, "[choose token to append to right template]", "45%")
            if pick:
                tok = pick.split()[0]
                cur = prefs.get("PROMPT_CUSTOM_RIGHT", "")
                if cur.lower() in ("none", "off", "empty"):
                    cur = ""
                sep = " " if cur and not cur.endswith(" ") else ""
                upd = {"PROMPT_CUSTOM_RIGHT": f"{cur}{sep}{tok}", "PROMPT_STYLE": "custom", "PROMPT_CUSTOM_NAME": ""}
                save_prefs(prefs_path, upd, actions=actions)
                prefs.update(upd)
        elif "starter custom" in choice:
            pick = run_fzf(starters, "[choose a custom starter template]", "40%")
            if pick and " :: " in pick:
                tpl = pick.split(" :: ", 1)[1]
                upd = {"PROMPT_CUSTOM_LEFT": tpl, "PROMPT_STYLE": "custom", "PROMPT_CUSTOM_NAME": ""}
                save_prefs(prefs_path, upd, actions=actions)
                prefs.update(upd)
        elif "apply & activate" in choice:
            save_prefs(prefs_path, {"PROMPT_STYLE": "custom"}, actions=actions)
            prefs["PROMPT_STYLE"] = "custom"
        elif "save current" in choice:
            save_prompt_preset("", prefs, prefs_path, actions)
        elif "saved presets" in choice:
            prompt_presets_hub(prefs, prefs_path, actions)


def pick_file_manager(prefs: dict[str, str], prefs_path: Path, actions: ActionSink | None) -> int:
    if not shutil.which("fzf"):
        msg("err", "fzf required for picker; pass a name directly (e.g. settings fm yazi)", _is_ascii_ui(prefs))
        return 1
    pick = run_fzf(
        [
            "yazi      (terminal file manager with image previews & vim keybinds)",
            "dolphin   (kde plasma powerhouse gui)",
            "nautilus  (gnome modern minimal gui)",
            "thunar    (xfce classic lightweight gui)",
        ],
        "[choose your preferred file manager]",
        "35%",
    )
    if pick:
        fm = pick.split()[0]
        save_prefs(prefs_path, {"PREFERRED_FILE_MANAGER": fm}, actions=actions)
        prefs["PREFERRED_FILE_MANAGER"] = fm
    return 0


def _pause_tty(prefs: dict[str, str], label: str) -> None:
    msg("dim", label, _is_ascii_ui(prefs))
    if sys.stdin.isatty():
        try:
            input()
        except EOFError:
            pass


def interactive_hub(prefs: dict[str, str], prefs_path: Path, dots: Path, actions: ActionSink | None) -> int:
    ascii_mode = _is_ascii_ui(prefs)
    if not shutil.which("fzf"):
        msg("info", f"zsh preferences ({prefs_path})", ascii_mode)
        if prefs_path.is_file():
            print(prefs_path.read_text(encoding="utf-8", errors="replace").rstrip())
        msg("dim", "tip: install fzf for the interactive menu or run 'settings --help'", ascii_mode)
        return 0

    while True:
        items = [
            "󰈙 edit config files (nvim / hypr / zsh / qs / btop / kitty / matugen)",
            f"󰞷 prompt style: [{prefs.get('PROMPT_STYLE', 'two-line')}]",
            f"󰏫 custom prompt builder ({prefs.get('PROMPT_CUSTOM_NAME') or 'edit template'})",
            "󰉋 saved prompt presets (save / load / delete)",
            f"󰊠 prompt symbol: [{prefs.get('PROMPT_SYMBOL', '❯')}]",
            f"󰏘 prompt symbol accent: [{prefs.get('PROMPT_ACCENT', 'primary')}]",
            f"󰄛 kaomoji mood set: [{prefs.get('KAOMOJI_SET', 'cute')}]",
            f"󰁕 transient prompt collapse: [{prefs.get('TRANSIENT_PROMPT', 'false')}]",
            f"󰌾 sync sudo prompt with zsh: [{prefs.get('SYNC_SUDO_PROMPT', 'true')}]",
            f"󰌑 blank line before multi-line prompt: [{prefs.get('PROMPT_BLANK_LINE', 'true')}]",
            f"󰉋 short folder-only path: [{prefs.get('SHOW_PWD_ONLY', 'false')}]",
            f"󰆍 nested shell badge ([lvl:N]): [{prefs.get('SHOW_SHLVL', 'true')}]",
            f"󱄅 nix shell badge ([nix]): [{prefs.get('SHOW_NIX_SHELL', 'true')}]",
            f"󰈉 hide user@host (opsec/streaming): [{prefs.get('PROMPT_HIDE_IDENTITY', 'false')}]",
            f"󰌌 ascii fallback mode: [{prefs.get('PROMPT_ASCII', 'auto')}]",
            f"󰏘 default editor: [{prefs.get('PREFERRED_EDITOR', 'micro')}]",
            f"󰉋 preferred file manager: [{prefs.get('PREFERRED_FILE_MANAGER', 'yazi')}]",
            f" git details in prompt: [{prefs.get('SHOW_GIT_PROMPT', 'true')}]",
            f" git branch max length: [{prefs.get('PROMPT_GIT_BRANCH_MAX', '36')}]",
            f"󰁕 execution timer in prompt: [{prefs.get('SHOW_CMD_TIMER', 'true')}]",
            f"󰔟 timer min threshold: [{prefs.get('CMD_TIMER_MIN', '1')}s]",
            f"󰉋 auto-listing (ls) on cd: [{prefs.get('AUTO_LS', 'false')}]",
            f"󰄛 fastfetch on open: [{prefs.get('SHOW_FASTFETCH', 'false')}]",
            f"󰄛 session check-in on open: [{prefs.get('SHOW_SESSION_CHECKIN', 'false')}]",
            f"󰅚 syntax critic & typo banter: [{prefs.get('ENABLE_SYNTAX_CRITIC', 'true')}]",
            f"󰄲 prompt banter on wide screen: [{prefs.get('SHOW_PROMPT_BANTER', 'true')}]",
            f"󰥔 prompt clock/time: [{prefs.get('SHOW_TIMESTAMP', 'true')}]",
            f"󰌌 keybinding mode: [{prefs.get('KEY_BIND_MODE', 'vi')}]",
            f"󰇀 vi cursor shape (bar/block): [{prefs.get('VI_CURSOR_SHAPE', 'true')}]",
            "󰄲 focus mode: distraction-free preset",
            "󰄛 expressive preset: reactive prompt & banter",
            "󰄲 view help cheatsheet",
            "󰚰 recompile zsh bytecode (.zwc speedup)",
            "󰀦 purge .zwc bytecode cache (reset)",
            "󰅚 exit settings",
        ]
        choice = run_fzf(items, "[󰄛 settings & config center | select to customize]", "60%")
        if not choice or "exit settings" in choice:
            break

        if "edit config files" in choice:
            f_pick = run_fzf(
                [
                    f"neovim       ({dots / 'nvim/'} -> keys, options, lsp...)",
                    f"hyprland     ({dots / 'hypr/'} -> binds, anims, rules...)",
                    f"zsh          ({dots / 'zsh/'}  -> prompt, critic, tools...)",
                    f"quickshell   ({dots / 'quickshell/'} -> shell.qml, Theme.qml...)",
                    f"btop         ({dots / 'btop/btop.conf'})",
                    f"kitty        ({dots / 'kitty/kitty.conf'})",
                    f"matugen      ({dots / 'matugen/config.toml & templates'})",
                    f"nixos        ({dots / 'nixos/'} -> configuration.nix, flake...)",
                    "micro        (~/.config/micro/settings.json)",
                    f"dotfiles     (open {dots} in file manager)",
                ],
                "[choose config category to navigate]",
                "50%",
            )
            if f_pick:
                head = f_pick.split()[0]
                if head == "micro":
                    edit_file(Path.home() / ".config/micro/settings.json", prefs, actions)
                elif head == "dotfiles":
                    open_file_manager(dots, prefs, actions)
                elif head in ("btop",):
                    edit_file(dots / "btop/btop.conf", prefs, actions)
                elif head in ("kitty",):
                    edit_file(dots / "kitty/kitty.conf", prefs, actions)
                else:
                    cat = {"neovim": "nvim", "hyprland": "hypr", "quickshell": "qs", "nixos": "nix"}.get(head, head)
                    spec = module_specs_for(cat, dots, prefs_path)
                    if spec:
                        open_module(spec[0], spec[1], "", spec[2], spec[3], spec[4], prefs, actions)
        elif "default editor" in choice:
            p = run_fzf(["micro (quick & lightweight)", "nvim  (modal power editor)", "hx    (helix modal rust editor)"], "[choose default editor]", "30%")
            if p:
                val = p.split()[0]
                save_prefs(prefs_path, {"PREFERRED_EDITOR": val}, actions=actions)
                prefs["PREFERRED_EDITOR"] = val
        elif "preferred file manager" in choice:
            pick_file_manager(prefs, prefs_path, actions)
        elif "prompt style" in choice:
            p = run_fzf(
                [
                    "two-line       (╭─[ id ]──[ dir ]──[ git ]──[ env ] face + ╰─❯)",
                    "open-line      (borderless left-rail gutter │ id · dir + ┃ ❯)",
                    "bash           (tight [id:dir] git env face $)",
                    "pure           (un-parenthesized dir branch* ≡N ↑N ↓N · env + ❯)",
                    "robby          (➜ dir git:(branch) ✗ ≡N ↑N ↓N)",
                    "lambda         (λ dir git_raw env face)",
                    "face-prompt    (side-by-side face gutter (face) │ id · dir + │ ❯)",
                    "kaomoji-speech (face ◁ speech bubble with context + banter + ❯)",
                    "schematic      (circuit bus ┌─┬[ id :: dir ] / │ └─┤ git · env / └──╼ ❯)",
                    "capsule        (multi-pill powerline caps id/dir/git/nix/venv; ascii [...])",
                    "single-line    (compact face id in dir ... ❯, degrades on narrow cols)",
                    "minimal        (zen face dir branch* ≡N ↑N ↓N ❯)",
                    "custom         (use your custom {token} template)",
                ],
                "[choose your prompt layout style]",
                "55%",
            )
            if p:
                st = p.split()[0]
                upd = {"PROMPT_STYLE": st} if st == "custom" else {"PROMPT_STYLE": st, "PROMPT_CUSTOM_NAME": ""}
                save_prefs(prefs_path, upd, actions=actions)
                prefs.update(upd)
        elif "custom prompt builder" in choice:
            custom_prompt_builder(prefs, prefs_path, actions)
        elif "saved prompt presets" in choice:
            prompt_presets_hub(prefs, prefs_path, actions)
        elif "kaomoji mood set" in choice:
            p = run_fzf(
                [
                    "none      (no kaomoji)",
                    "reactive  (switches expression with exit code, git state, crash, and slow commands)",
                    "cats      (cat expressions: ᓚᘏᗢ, (=^･ω･^=), (=；ェ；=))",
                    "cute      (cute expressions: (◕‿◕✿), (｡♥‿♥｡), (╥﹏╥))",
                    "deadpan   (deadpan / tired: (눈_눈), (¬_¬ ), (x_x))",
                    "angry     (angry / table-flip: (╯°□°)╯︵ ┻━┻, (ノಠ益ಠ)ノ, (╬ಠ益ಠ))",
                    "feral     (unhinged / feral: (◉‿◉), (つ◉益◉)つ, (҂‾ ▵‾)︻デ═一)",
                    "void      (eldritch / dead-eyed: (◉_◉), (⏓_⏓), †(◉_◉)†)",
                    "bear      (bears: ʕ•ᴥ•ʔ, ʕノ•ᴥ•ʔノ ︵ ┻━┻, ʕ ಠᴥಠ ʔ)",
                    "ascii     (plain ascii faces: (^_^), (>_<), (?_?))",
                ],
                "[choose your kaomoji expression set]",
                "45%",
            )
            if p:
                ks = p.split()[0]
                save_prefs(prefs_path, {"KAOMOJI_SET": ks}, actions=actions)
                prefs["KAOMOJI_SET"] = ks
        elif "prompt symbol:" in choice:
            p = run_fzf(
                [
                    "❯  (default sharp arrow)", "▲  (triangle)", "⚡ (high voltage)", "󰄛  (hypr cat)",
                    "λ  (lambda)", "$  (unix classic)", ">  (simple chevron)", "%  (zsh percent)",
                    ">> (double chevron)", "󰊠  (diamond)",
                ],
                "[choose your prompt symbol character]",
                "40%",
            )
            if p:
                sym = p.split()[0]
                save_prefs(prefs_path, {"PROMPT_SYMBOL": sym}, actions=actions)
                prefs["PROMPT_SYMBOL"] = sym
        elif "prompt symbol accent" in choice:
            p = run_fzf(
                [
                    "primary    (wallpaper matugen primary accent)", "secondary  (wallpaper matugen secondary accent)",
                    "tertiary   (wallpaper matugen tertiary accent)", "cyan       (bright cyan accent)",
                    "green      (neon green accent)", "magenta    (lavender magenta accent)",
                    "yellow     (golden yellow accent)", "red        (alert red accent)",
                    "blue       (cobalt blue accent)", "white      (crisp white)",
                ],
                "[choose your prompt arrow color accent]",
                "45%",
            )
            if p:
                acc = p.split()[0]
                save_prefs(prefs_path, {"PROMPT_ACCENT": acc}, actions=actions)
                prefs["PROMPT_ACCENT"] = acc
        elif "ascii fallback mode" in choice:
            p = run_fzf(["auto   (ascii on linux vt/dumb terms, nerd fonts elsewhere)", "true   (always plain ascii)", "false  (always unicode/nerd fonts)"], "[ascii fallback mode]", "30%")
            if p:
                val = p.split()[0]
                save_prefs(prefs_path, {"PROMPT_ASCII": val}, actions=actions)
                prefs["PROMPT_ASCII"] = val
        elif "git branch max length" in choice:
            p = run_fzf(["24   (tight splits)", "36   (default)", "50   (wide screens)", "0    (never truncate)"], "[max git branch name length]", "30%")
            if p:
                val = p.split()[0]
                save_prefs(prefs_path, {"PROMPT_GIT_BRANCH_MAX": val}, actions=actions)
                prefs["PROMPT_GIT_BRANCH_MAX"] = val
        elif "timer min threshold" in choice:
            p = run_fzf(["0s   (always show command timer)", "1s   (default: 1 second or longer)", "2s   (2 seconds or longer)", "5s   (only long commands >= 5s)", "10s  (only heavy commands >= 10s)"], "[minimum duration before timer shows]", "35%")
            if p:
                val = p.split("s", 1)[0]
                save_prefs(prefs_path, {"CMD_TIMER_MIN": val}, actions=actions)
                prefs["CMD_TIMER_MIN"] = val
        elif "keybinding mode" in choice:
            nxt = "vi" if prefs.get("KEY_BIND_MODE", "vi") == "emacs" else "emacs"
            save_prefs(prefs_path, {"KEY_BIND_MODE": nxt}, actions=actions)
            prefs["KEY_BIND_MODE"] = nxt
        elif "focus mode" in choice:
            save_prefs(prefs_path, FOCUS_PRESET, actions=actions)
            prefs.update(FOCUS_PRESET)
            msg("ok", "focus mode enabled (zero distractions, transient prompt).", ascii_mode)
            _pause_tty(prefs, "press enter...")
        elif "expressive preset" in choice:
            save_prefs(prefs_path, EXPRESSIVE_PRESET, actions=actions)
            prefs.update(EXPRESSIVE_PRESET)
            msg("info", "expressive preset enabled.", ascii_mode)
            _pause_tty(prefs, "press enter...")
        elif "view help cheatsheet" in choice:
            zsh_bin = shutil.which("zsh") or "zsh"
            subprocess.run([zsh_bin, "-i", "-c", "dots_help"], check=False)
            _pause_tty(prefs, "press enter to return to settings...")
        elif "recompile zsh" in choice:
            if actions and actions.path:
                actions.emit("RUN_ZRECOMPILE")
                _pause_tty(prefs, "queued .zwc recompile; press enter to continue...")
            else:
                zsh_bin = shutil.which("zsh") or "zsh"
                subprocess.run([zsh_bin, "-f", "-c", 'source "$1/core/bytecode.zsh" && zrecompile', "_", str(ZSH_DIR)], check=False)
                _pause_tty(prefs, "press enter to continue...")
        elif "purge .zwc" in choice:
            if actions and actions.path:
                actions.emit("RUN_ZCLEAN")
                _pause_tty(prefs, "queued .zwc cache purge; press enter to continue...")
            else:
                zsh_bin = shutil.which("zsh") or "zsh"
                subprocess.run([zsh_bin, "-f", "-c", 'source "$1/core/bytecode.zsh" && zclean', "_", str(ZSH_DIR)], check=False)
                _pause_tty(prefs, "press enter to continue...")
        else:
            toggle_map = {
                "transient prompt": "TRANSIENT_PROMPT",
                "sync sudo prompt": "SYNC_SUDO_PROMPT",
                "blank line before": "PROMPT_BLANK_LINE",
                "short folder-only": "SHOW_PWD_ONLY",
                "nested shell badge": "SHOW_SHLVL",
                "nix shell badge": "SHOW_NIX_SHELL",
                "hide user@host": "PROMPT_HIDE_IDENTITY",
                "git details": "SHOW_GIT_PROMPT",
                "execution timer": "SHOW_CMD_TIMER",
                "auto-listing": "AUTO_LS",
                "fastfetch": "SHOW_FASTFETCH",
                "session check-in": "SHOW_SESSION_CHECKIN",
                "syntax critic": "ENABLE_SYNTAX_CRITIC",
                "prompt banter": "SHOW_PROMPT_BANTER",
                "prompt clock": "SHOW_TIMESTAMP",
                "vi cursor shape": "VI_CURSOR_SHAPE",
            }
            for needle, key in toggle_map.items():
                if needle in choice:
                    nxt = "false" if prefs.get(key, "false").lower() == "true" else "true"
                    save_prefs(prefs_path, {key: nxt}, actions=actions)
                    prefs[key] = nxt
                    break

    msg("ok", f"zsh preferences synced -> {prefs_path}", ascii_mode)
    return 0


def print_help() -> None:
    print("usage: settings [--json] [subcommand] [value]")
    print("  modules: dots | nvim | zsh | hypr | qs | nix | matugen | micro | btop | kitty")
    print("  prompt:  prompt|style | custom | presets|load-prompt | save-prompt | symbol | accent | kaomoji|mood")
    print("  toggles: git | timer | blankline | shortpath | shlvl | nixshell | hideid | transient | sudoprompt | banter | clock | autols | fastfetch | checkin | critic | vicursor")
    print("  numbers: timermin | slowmin | branchmax | bantermin | cleanup")
    print("  other:   ascii <auto|true|false> | editor [name] | fm [name] | focus | expressive | list | reset")


def dispatch(argv: Sequence[str], action_file: str | None = None) -> int:
    as_json = False
    clean_args: list[str] = []
    for a in argv:
        if a == "--json":
            as_json = True
        else:
            clean_args.append(a)

    cmd = clean_args[0] if clean_args else ""
    arg = clean_args[1] if len(clean_args) > 1 else ""

    prefs_path = prefs_file_path()
    dots = dotfiles_dir()
    actions = ActionSink(action_file)

    try:
        prefs = load_prefs(prefs_path)
        ascii_mode = _is_ascii_ui(prefs)

        if cmd in ("-h", "--help", "help"):
            print_help()
            return 0
        if cmd == "dots":
            if not dots.is_dir():
                msg("err", f"dotfiles directory not found: {dots}", ascii_mode)
                return 1
            if action_file:
                actions.emit(f"CD:{dots}")
            else:
                print(dots)
            return 0

        mod = module_specs_for(cmd, dots, prefs_path)
        if mod is not None:
            return open_module(mod[0], mod[1], arg, mod[2], mod[3], mod[4], prefs, actions)

        if cmd == "micro":
            return edit_file(Path.home() / ".config/micro/settings.json", prefs, actions)
        if cmd == "btop":
            return edit_file(dots / "btop/btop.conf", prefs, actions)
        if cmd == "kitty":
            return edit_file(dots / "kitty/kitty.conf", prefs, actions)
        if cmd in ("list", "show"):
            if as_json:
                print(json.dumps({"file": str(prefs_path), "prefs": prefs}, indent=2))
            else:
                msg("info", f"zsh preferences ({prefs_path})", ascii_mode)
                if prefs_path.is_file():
                    print(prefs_path.read_text(encoding="utf-8", errors="replace").rstrip())
            return 0
        if cmd == "editor":
            if arg:
                nxt = arg
            else:
                nxt = "micro" if prefs.get("PREFERRED_EDITOR", "micro") == "nvim" else "nvim"
            save_prefs(prefs_path, {"PREFERRED_EDITOR": nxt}, actions=actions)
            msg("ok", f"default editor set -> {nxt}", ascii_mode)
            return 0
        if cmd in ("fm", "files", "filemanager"):
            if arg:
                save_prefs(prefs_path, {"PREFERRED_FILE_MANAGER": arg}, actions=actions)
                msg("ok", f"preferred file manager set -> {arg}", ascii_mode)
                return 0
            rc = pick_file_manager(prefs, prefs_path, actions)
            if rc == 0:
                msg("ok", f"preferred file manager set -> {prefs.get('PREFERRED_FILE_MANAGER', '')}", ascii_mode)
            return rc
        if cmd in ("prompt", "style"):
            if not arg:
                msg("warn", f"usage: settings {cmd} <style> (current: {prefs.get('PROMPT_STYLE', 'two-line')})", ascii_mode)
                return 2
            st = arg.lower()
            if st not in PROMPT_STYLES:
                msg("err", f"unknown prompt style '{st}' (valid: {', '.join(PROMPT_STYLES)})", ascii_mode)
                return 1
            upd = {"PROMPT_STYLE": st} if st == "custom" else {"PROMPT_STYLE": st, "PROMPT_CUSTOM_NAME": ""}
            save_prefs(prefs_path, upd, actions=actions)
            msg("ok", f"prompt style set -> {st}", ascii_mode)
            return 0
        if cmd in ("custom", "builder", "prompt-edit"):
            return custom_prompt_builder(prefs, prefs_path, actions)
        if cmd in ("prompts", "presets", "load-prompt"):
            return load_prompt_preset(arg, prefs, prefs_path, actions) if arg else prompt_presets_hub(prefs, prefs_path, actions)
        if cmd == "save-prompt":
            return save_prompt_preset(arg, prefs, prefs_path, actions)
        if cmd == "symbol":
            if not arg:
                msg("warn", f"usage: settings symbol <char> (current: {prefs.get('PROMPT_SYMBOL', '❯')})", ascii_mode)
                return 2
            save_prefs(prefs_path, {"PROMPT_SYMBOL": arg}, actions=actions)
            msg("ok", f"prompt symbol set -> {arg}", ascii_mode)
            return 0
        if cmd == "accent":
            if not arg:
                msg("warn", f"usage: settings accent <color> (current: {prefs.get('PROMPT_ACCENT', 'primary')})", ascii_mode)
                return 2
            save_prefs(prefs_path, {"PROMPT_ACCENT": arg}, actions=actions)
            msg("ok", f"prompt accent set -> {arg}", ascii_mode)
            return 0
        if cmd in INT_SPECS:
            key, label, lo, hi, suffix = INT_SPECS[cmd]
            if not arg:
                cur = prefs.get(key, "")
                cur_disp = "none (-d)" if (key == "CLEANUP_DAYS" and cur == "0") else f"{cur}{suffix}"
                msg("warn", f"usage: settings {cmd} <{lo}..{hi}{' or none' if key == 'CLEANUP_DAYS' else ''}> (current: {cur_disp})", ascii_mode)
                return 2
            raw_arg = "0" if (key == "CLEANUP_DAYS" and arg.lower() == "none") else arg
            if key == "CLEANUP_DAYS" and raw_arg.lower().endswith("d"):
                raw_arg = raw_arg[:-1]
            if not re.fullmatch(r"\d{1,6}", raw_arg):
                msg("err", f"expected integer ({lo}..{hi}) for {label}, got '{arg}'", ascii_mode)
                return 1
            n = int(raw_arg, 10)
            if n < lo or n > hi:
                msg("err", f"out of range ({lo}..{hi}) for {label}: {n}", ascii_mode)
                return 1
            save_prefs(prefs_path, {key: str(n)}, actions=actions)
            done_disp = "none (-d)" if (key == "CLEANUP_DAYS" and n == 0) else f"{n}{suffix}"
            msg("ok", f"{label} -> {done_disp}", ascii_mode)
            return 0
        if cmd == "ascii":
            if not arg:
                msg("warn", f"usage: settings ascii <auto|true|false> (current: {prefs.get('PROMPT_ASCII', 'auto')})", ascii_mode)
                return 2
            low = arg.lower()
            if low not in ("auto", "true", "false"):
                msg("err", f"expected auto|true|false for ascii mode, got '{arg}'", ascii_mode)
                return 1
            save_prefs(prefs_path, {"PROMPT_ASCII": low}, actions=actions)
            msg("ok", f"ascii fallback mode -> {low}", ascii_mode)
            return 0
        if cmd in ("kaomoji", "mood"):
            if not arg:
                msg("warn", f"usage: settings {cmd} <set> (current: {prefs.get('KAOMOJI_SET', 'cute')})", ascii_mode)
                return 2
            ks = arg.lower()
            save_prefs(prefs_path, {"KAOMOJI_SET": ks}, actions=actions)
            msg("ok", f"kaomoji mood set -> {ks}", ascii_mode)
            return 0
        if cmd in BOOL_SPECS:
            key, label = BOOL_SPECS[cmd]
            if arg:
                low = arg.lower()
                if low in ("true", "on", "1", "yes"):
                    nxt = "true"
                elif low in ("false", "off", "0", "no"):
                    nxt = "false"
                else:
                    msg("err", f"expected true|false for {label}, got '{arg}'", ascii_mode)
                    return 1
            else:
                nxt = "false" if prefs.get(key, "false").lower() == "true" else "true"
            save_prefs(prefs_path, {key: nxt}, actions=actions)
            msg("ok", f"{label} -> {nxt}", ascii_mode)
            return 0
        if cmd == "focus":
            save_prefs(prefs_path, FOCUS_PRESET, actions=actions)
            msg("ok", "focus mode enabled (zero distractions, transient prompt)", ascii_mode)
            return 0
        if cmd == "expressive":
            save_prefs(prefs_path, EXPRESSIVE_PRESET, actions=actions)
            msg("info", "expressive preset enabled (reactive kaomoji, banter, and timer)", ascii_mode)
            return 0
        if cmd == "reset":
            init_prefs(prefs_path)
            actions.emit("RELOAD_PREFS")
            msg("ok", "reset zsh settings to factory stock", ascii_mode)
            return 0
        if cmd == "":
            return interactive_hub(prefs, prefs_path, dots, actions)

        msg("err", f"unknown settings command: '{cmd}' (run 'settings --help')", ascii_mode)
        return 2
    finally:
        actions.flush()


def main(argv: Sequence[str] | None = None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    action_file: str | None = None
    rest: list[str] = []
    i = 0
    while i < len(args):
        if args[i] == "--action-file" and i + 1 < len(args):
            action_file = args[i + 1]
            i += 2
        elif args[i].startswith("--action-file="):
            action_file = args[i].split("=", 1)[1]
            i += 1
        else:
            rest.append(args[i])
            i += 1
    return dispatch(rest, action_file=action_file)


if __name__ == "__main__":
    raise SystemExit(main())
