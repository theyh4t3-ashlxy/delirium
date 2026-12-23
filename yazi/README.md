# yazi

i use `yazi` so jumping through folders stays fast and i dont have to open `nautilus` just to look at a file.

mapped to `ijkl` like everything else (`i`/`k` up and down, `j` parent, `l` child, `I`/`K` scroll preview), but `h` is unbound (`noop`) so old muscle memory stops working. it also has kitty image previews and archive inspection.

## files

- `yazi.toml` has `[mgr]`, `[preview]` (`lanczos3`, `1000x1000`), and `nvim` opener defaults.
- `theme.toml` uses kitty ANSI slot names (`blue`, `cyan`, `magenta`, etc.), which lets open `yazi` panes recolor on `matugen` + `USR1` without rewriting `theme.toml`.
- `keymap.toml` sets `ijkl` movement, `<Backspace>` parent dir, `z` zoxide jump, and disables `h`.
- `package.toml` & `plugins/` pin `smart-enter.yazi` so `<Enter>` opens files or enters folders on one key.
