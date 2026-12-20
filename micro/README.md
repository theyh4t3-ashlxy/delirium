# micro

quick terminal editor for config edits when booting full `nvim` feels like overkill.

## files

- `settings.json`: enables `matugen` colorscheme with `truecolor: "off"`, 4-space tabs, `diffgutter`, `hltaberrors`, `rmtrailingws`, `autosu`, persistent cursor/undo/history, and a minimal nerd-font statusline (`nf-md-file_outline` `U+F0224` + `·` separators).
- `bindings.json`: kept empty (`{}`) to preserve stock micro keybinds.
- `colorschemes/matugen.micro`: ANSI-16 `color-link` palette matching `nvim/lua/config/theme.lua` (`0`..`8` terminal registers), leaving the default background transparent so `kitty` / `ptyxis` opacity and live `USR1` matugen reloads carry straight through.

## runtime links

`~/.config/micro` is **not** symlinked wholesale so runtime `backups/` and `buffers/` stay outside git. `install.zsh` links only the tracked files:

- `~/.config/micro/settings.json` -> `~/.local/share/dotfiles/micro/settings.json`
- `~/.config/micro/bindings.json` -> `~/.local/share/dotfiles/micro/bindings.json`
- `~/.config/micro/colorschemes/matugen.micro` -> `~/.local/share/dotfiles/micro/colorschemes/matugen.micro`
