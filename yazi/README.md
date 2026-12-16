# yazi

terminal file manager in rust so navigating messy folders stays fast without opening `nautilus` or clicking around tiny icons.

mapped to `ijkl` like everything else here (`i`/`k` up and down, `j` parent, `l` child, `I`/`K` scroll preview, and `h` unbound to `noop` so wrong muscle memory hits a brick wall), plus kitty image previews and archive inspection.

## files

- `yazi.toml`: `[mgr]`, `[preview]` (`lanczos3`, `1000x1000`), and `nvim` opener defaults.
- `theme.toml`: uses kitty ANSI slot names (`blue`, `cyan`, `magenta`, etc.) so open `yazi` panes recolor immediately on `matugen` + `USR1` without rewriting `theme.toml`.
- `keymap.toml`: `ijkl` movement, `<Backspace>` parent dir, `z` zoxide jump, and `h` disabled.
- `package.toml` & `plugins/`: `smart-enter.yazi` pinned so `<Enter>` descends folders or opens files in one key.
