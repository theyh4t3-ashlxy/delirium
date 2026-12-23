# micro

i keep `micro` because opening all of `nvim`'s plugins just to fix one typo in `configuration.nix` gets old.

mostly for quick edits when i dont feel like dealing with modal binds. `settings.json` stays plain (`4`-space tabs, `diffgutter`, `rmtrailingws`, `autosu`, persistent undo and cursor). `bindings.json` is `{}` so default shortcuts still work. `colorschemes/matugen.micro` uses ANSI slots `0` to `15` from `kitty` / `ptyxis` with `truecolor: "off"`, which keeps the background transparent and updates on wallpaper changes.

`nvim` is still better for multi-file edits. but keeping `micro` for flipping `false` to `true` in one nix file doesnt hurt it, which is why both are here.

## files

- `settings.json` has editor prefs and a minimal nerd-font statusline (`nf-md-file_outline` + `·` separators).
- `bindings.json` stays empty on purpose because stock binds are fine.
- `colorschemes/matugen.micro` is the ansi-16 `color-link` scheme matching `nvim/lua/config/theme.lua`.

## why `~/.config/micro` isnt one symlink

`micro` drops `backups/` and `buffers/` straight inside `~/.config/micro`, and i dont want swap buffers showing up in `git status`. so `install.zsh` only links the three tracked files:

- `~/.config/micro/settings.json` -> `~/.local/share/dotfiles/micro/settings.json`
- `~/.config/micro/bindings.json` -> `~/.local/share/dotfiles/micro/bindings.json`
- `~/.config/micro/colorschemes/matugen.micro` -> `~/.local/share/dotfiles/micro/colorschemes/matugen.micro`
