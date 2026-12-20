# micro

because waiting for `nvim` plugins just to fix one typo in `configuration.nix` gets old fast.

this is mostly here for quick edits when i do not want modal keybinds fighting me at 2 am. `settings.json` stays boring on purpose (`4`-space tabs, `diffgutter`, `rmtrailingws`, `autosu`, persistent undo/cursor), `bindings.json` stays `{}` so stock shortcuts still behave, and `colorschemes/matugen.micro` steals ansi slots `0` to `15` straight from `kitty` / `ptyxis` with `truecolor: "off"` so the background stays transparent and every wallpaper roll recolors the editor live.

> "but ashley!! you already spent hours configuring `nvim` with lsp and treesitter, why even keep `micro`?!"

fair question, `nvim` really is better for multi-file edits. still, opening a full lua plugin stack just to flip `false` to `true` in `configuration.nix` feels silly, and keeping `micro` around does not hurt `nvim` at all (so no, nobody is saying throw out vim).

## files

- `settings.json`: core editor prefs plus a stripped-down nerd-font statusline (`nf-md-file_outline` + `·` separators).
- `bindings.json`: empty on purpose.
- `colorschemes/matugen.micro`: ansi-16 `color-link` scheme matching `nvim/lua/config/theme.lua`.

## why `~/.config/micro` is not a single symlink

`micro` drops runtime `backups/` and `buffers/` straight into `~/.config/micro`, and nobody wants half-edited swap buffers showing up in `git status`. `install.zsh` only links the three tracked files:

- `~/.config/micro/settings.json` -> `~/.local/share/dotfiles/micro/settings.json`
- `~/.config/micro/bindings.json` -> `~/.local/share/dotfiles/micro/bindings.json`
- `~/.config/micro/colorschemes/matugen.micro` -> `~/.local/share/dotfiles/micro/colorschemes/matugen.micro`
