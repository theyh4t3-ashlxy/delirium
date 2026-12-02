# matugen

material 3 color generator that updates hyprland, kitty, quickshell, fastfetch, zsh, nvim, yazi, and gtk from a single wallpaper.

running `wp random` rewrites theme files across the desktop while open windows stay running. `pkill -USR1 kitty` reloads active terminal colors live, including existing scrollback.

## layout

- `config.toml`: maps each template to its output path and post-hook command.
- `templates/`: source templates with `{{ variable }}` placeholders.
  - `kitty-colors.conf` -> `kitty/colors.conf`: defines ansi slots `color0` to `color15`, cursor, selection, and background.
  - `fastfetch-colors.jsonc` -> `fastfetch/config.jsonc`: layout and ansi slots. `config.jsonc` is gitignored because matugen overwrites it on every run.
  - `zsh-colors.zsh` -> `zsh/matugen.zsh`: sets palette variables for `fzf`, `zsh-syntax-highlighting`, and `NEWT_COLORS`.
  - `palette.css` -> `quickshell/palette.css`: material 3 colors watched on disk by `Theme.qml`.
  - `ptyxis-colors.palette` -> `~/.local/share/org.gnome.Ptyxis/palettes/matugen.palette`: writes both `[Dark]` (`.dark.hex`) and `[Light]` (`.light.hex`) blocks so ptyxis follows system theme switches.
  - `gnome-shell.css` -> `~/.local/share/themes/Matugen/gnome-shell/gnome-shell.css`: gnome shell stylesheet paired with `gnome-theme-reload.zsh`.
  - gtk3, gtk4, hyprland, nvim, and kde use the same template setup.
- `post-hook-scripts/`: scripts that wait briefly for sibling outputs (`gtk-4.0/matugen.css`, `quickshell/palette.css`), then signal kitty (`USR1`), reload hyprland lua, update ptyxis/dconf/gnome extensions, and apply kde/qt colors.

## notes

- pass `--source-color-index 0` in scripts. without it, matugen blocks on stdin waiting for manual input.
- `ptyxis-colors.palette` writes separate `[Dark]` and `[Light]` sections. other templates branch with `<* if {{is_dark_mode}} *>` and `<* else *>`.
- hardcoded hex colors are kept out of app configs so `kitty/colors.conf` and `palette.css` hold the only color definitions.
