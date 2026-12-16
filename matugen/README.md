# matugen

material 3 color generator piping one wallpaper image into `hyprland`, `kitty`, `ptyxis`, `quickshell`, `fastfetch`, `zsh`, `nvim`, `gtk-3.0`, `gtk-4.0`, `gnome-shell`, and `kde`/`qt` so i never have to hand-pick hex codes again.

running `wp random` rewrites every gitignored output file below and runs post-hooks across open windows (`pkill -USR1 kitty` updates active terminal panes and `vim` ANSI slots immediately).

## layout

- `config.toml`: maps all 11 templates in `templates/` to their generated outputs and `post_hook` scripts.
- `templates/`: source templates with `{{ ... }}` placeholders:
  - `hyprland-colors.lua` -> `hypr/colors.lua`
  - `kitty-colors.conf` -> `kitty/colors.conf`
  - `fastfetch-colors.jsonc` -> `fastfetch/config.jsonc`
  - `palette.css` -> `quickshell/palette.css`
  - `zsh-colors.zsh` -> `zsh/matugen.zsh`
  - `gtk3.css` -> `gtk-3.0/matugen.css`
  - `gtk4.css` -> `gtk-4.0/matugen.css`
  - `nvim-colors.lua` -> `nvim/lua/config/colors.lua`
  - `kde-colors.colors` -> `~/.local/share/color-schemes/Matugen.colors`
  - `gnome-shell.css` -> `~/.local/share/themes/Matugen/gnome-shell/gnome-shell.css`
  - `ptyxis-colors.palette` -> `~/.local/share/org.gnome.Ptyxis/palettes/matugen.palette`
- `post-hook-scripts/`: waits for sibling files (`gtk-themes-reload.zsh`), reloads `hyprland` borders, sends `USR1` to `kitty`, updates `gnome-shell`/extensions/dconf, updates `ptyxis`, and refreshes qt/kde palettes.

## quirks

- pass `--source-color-index 0` in scripts, otherwise `matugen` sits waiting on stdin for someone to pick a seed color interactively.
- `ptyxis-colors.palette` emits separate `[Dark]` and `[Light]` sections, while templates like `gtk3.css`, `gtk4.css`, `kitty-colors.conf`, `zsh-colors.zsh`, and `gnome-shell.css` branch with `<* if {{is_dark_mode}} *>` / `<* else *>`.
- static app configs (`btop/btop.conf`, `yazi/theme.toml`, `nvim/lua/config/theme.lua`) avoid hardcoded hex values and reference terminal ANSI colors `0` to `15` so `kitty` redraws them live without restarting anything.
