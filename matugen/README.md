# matugen

material 3 color generator piping one wallpaper into `hyprland`, `kitty`, `ptyxis`, `quickshell`, `zsh`, `nvim`, `gtk-3.0`, `gtk-4.0`, `gnome-shell`, and `kde`/`qt`. i got tired of picking hex codes by hand and still making things clash.

`wp random` updates every gitignored output below and runs post-hooks across open windows. `pkill -USR1 kitty` updates terminal panes and `vim` ANSI slots right away (no idea why more apps dont support live reload like that).

## layout

- `config.toml` maps all 10 templates in `templates/` to outputs and `post_hook` scripts.
- `templates/` holds the `{{ ... }}` source templates:
  - `hyprland-colors.lua` -> `hypr/colors.lua`
  - `kitty-colors.conf` -> `kitty/colors.conf`
  - `palette.css` -> `quickshell/palette.css`
  - `zsh-colors.zsh` -> `zsh/matugen.zsh` (compiled to `matugen.zsh.zwc` by `post_hook`)
  - `gtk3.css` -> `gtk-3.0/matugen.css`
  - `gtk4.css` -> `gtk-4.0/matugen.css`
  - `nvim-colors.lua` -> `nvim/lua/config/colors.lua`
  - `kde-colors.colors` -> `~/.local/share/color-schemes/Matugen.colors`
  - `gnome-shell.css` -> `~/.local/share/themes/Matugen/gnome-shell/gnome-shell.css`
  - `ptyxis-colors.palette` -> `~/.local/share/org.gnome.Ptyxis/palettes/matugen.palette`
- `post-hook-scripts/` reloads `hyprland` borders, signals `USR1` to `kitty`, syncs `gtk`/`dconf` (locked with `flock` because concurrent matugen hooks raced each other), updates `gnome-shell` extensions, updates `ptyxis`, and refreshes qt/kde palettes.

## quirks

- pass `--source-color-index 0` in scripts. otherwise `matugen` sits waiting on stdin for someone to pick a color, which hangs headless hooks forever.
- `ptyxis-colors.palette` writes separate `[Dark]` and `[Light]` sections, but `gtk3.css`, `gtk4.css`, `kitty-colors.conf`, `zsh-colors.zsh`, and `gnome-shell.css` branch with `<* if {{is_dark_mode}} *>` / `<* else *>`.
- `btop/btop.conf`, `yazi/theme.toml`, `nvim/lua/config/theme.lua`, and `micro/colorschemes/matugen.micro` skip hardcoded hex values and use ANSI slots `0` to `15`. which lets `kitty` recolor them live without restarts.
