#!/usr/bin/env zsh
# zen-theme-reload.zsh - sync matugen palette and zen config files into Zen profiles

(( $+commands[python3] )) || exit 0

dots_dir="${DOTFILES_DIR:-$HOME/.local/share/dotfiles}"
zen_src="$dots_dir/zen"
matugen_css="${XDG_CACHE_HOME:-$HOME/.cache}/matugen/zen-matugen.css"

[[ -f "$matugen_css" && ! -L "$matugen_css" ]] || exit 0

python3 - "$matugen_css" "$zen_src" <<'PY'
import errno
import os
import pathlib
import secrets
import stat
import sys

matugen_css = pathlib.Path(sys.argv[1])
zen_src = pathlib.Path(sys.argv[2])
home = pathlib.Path.home()

DIR_FLAGS = os.O_RDONLY | os.O_DIRECTORY | getattr(os, "O_NOFOLLOW", 0)
FILE_RO_FLAGS = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0)
TMP_FLAGS = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0)


def read_regular_source(path: pathlib.Path) -> bytes | None:
    try:
        fd = os.open(str(path), FILE_RO_FLAGS)
    except OSError:
        return None
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            return None
        with os.fdopen(fd, "rb") as fh:
            fd = -1
            return fh.read()
    except OSError:
        if fd >= 0:
            os.close(fd)
        return None


def open_dir_chain(root: pathlib.Path, parts: tuple[str, ...]) -> int | None:
    try:
        cur_fd = os.open(str(root), DIR_FLAGS)
    except OSError:
        return None
    for part in parts:
        try:
            nxt_fd = os.open(part, DIR_FLAGS, dir_fd=cur_fd)
        except OSError:
            os.close(cur_fd)
            return None
        os.close(cur_fd)
        cur_fd = nxt_fd
    return cur_fd


def ensure_subdir_nofollow(parent_fd: int, name: str, mode: int = 0o755) -> int | None:
    try:
        return os.open(name, DIR_FLAGS, dir_fd=parent_fd)
    except FileNotFoundError:
        try:
            os.mkdir(name, mode, dir_fd=parent_fd)
        except FileExistsError:
            pass
        except OSError:
            return None
        try:
            return os.open(name, DIR_FLAGS, dir_fd=parent_fd)
        except OSError:
            return None
    except OSError:
        return None


def is_regular_nofollow(dir_fd: int, name: str) -> bool:
    try:
        st = os.lstat(name, dir_fd=dir_fd)
    except OSError:
        return False
    return stat.S_ISREG(st.st_mode)


def write_atomic_if_changed(dir_fd: int, name: str, data: bytes, mode: int = 0o644) -> None:
    try:
        st = os.lstat(name, dir_fd=dir_fd)
        if not stat.S_ISREG(st.st_mode):
            return
        cur_fd = os.open(name, FILE_RO_FLAGS, dir_fd=dir_fd)
        try:
            with os.fdopen(cur_fd, "rb") as fh:
                cur_fd = -1
                if fh.read() == data:
                    return
        finally:
            if cur_fd >= 0:
                os.close(cur_fd)
    except FileNotFoundError:
        pass
    except OSError:
        return

    tmp_name = f".{name}.{secrets.token_hex(6)}"
    try:
        fd = os.open(tmp_name, TMP_FLAGS, mode, dir_fd=dir_fd)
    except OSError:
        return
    try:
        with os.fdopen(fd, "wb") as fh:
            fd = -1
            fh.write(data)
            fh.flush()
            os.fchmod(fh.fileno(), mode)
        os.replace(tmp_name, name, src_dir_fd=dir_fd, dst_dir_fd=dir_fd)
    except OSError:
        if fd >= 0:
            os.close(fd)
        try:
            os.unlink(tmp_name, dir_fd=dir_fd)
        except OSError:
            pass


sources = {
    "zen-matugen.css": read_regular_source(matugen_css),
    "userChrome.css": read_regular_source(zen_src / "userChrome.css"),
    "userContent.css": read_regular_source(zen_src / "userContent.css"),
    "user.js": read_regular_source(zen_src / "user.js"),
}
if sources["zen-matugen.css"] is None:
    sys.exit(0)

roots = [
    (".var", "app", "app.zen_browser.zen", ".zen"),
    (".zen",),
]

for parts in roots:
    base_fd = open_dir_chain(home, parts)
    if base_fd is None:
        continue
    try:
        try:
            entries = os.listdir(base_fd)
        except OSError:
            continue
        for entry in entries:
            if entry in (".", "..") or "/" in entry:
                continue
            try:
                prof_fd = os.open(entry, DIR_FLAGS, dir_fd=base_fd)
            except OSError as exc:
                if exc.errno in (errno.ELOOP, errno.ENOTDIR, errno.ENOENT, errno.EACCES):
                    continue
                continue
            try:
                if not is_regular_nofollow(prof_fd, "prefs.js"):
                    continue
                chrome_fd = ensure_subdir_nofollow(prof_fd, "chrome", 0o755)
                if chrome_fd is None:
                    continue
                try:
                    for fname in ("zen-matugen.css", "userChrome.css", "userContent.css"):
                        payload = sources[fname]
                        if payload is not None:
                            write_atomic_if_changed(chrome_fd, fname, payload, 0o644)
                finally:
                    os.close(chrome_fd)
                if sources["user.js"] is not None:
                    write_atomic_if_changed(prof_fd, "user.js", sources["user.js"], 0o644)
            finally:
                os.close(prof_fd)
    finally:
        os.close(base_fd)
PY
