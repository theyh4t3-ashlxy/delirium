# btop

i keep `btop` around to catch browser tabs or leaked qml objects eating ram and `zram` before the laptop locks up. `CTRL + SHIFT + ESCAPE` or `cli stats` opens it (`nvtop` handles gpu via `sysmon.zsh`).

## settings

- `color_theme = "TTY"` grabs ANSI slots straight from `kitty`. so changing wallpapers and running `pkill -USR1 kitty` updates the graphs while its open.
- `save_config_on_exit = false` because i dont want random menu clicks rewritten straight back into git.
- `theme_background = False` leaves the background transparent for `kitty`'s opacity.
- `truecolor = true` keeps 24-bit gradients inside whatever palette is loaded.

## `themes/`

empty on purpose. `btop` complains on startup if `$HOME/.config/btop/themes` isnt there, but nothing reads it under `TTY`.

## runtime link

`~/.config/btop/btop.conf` links to `~/.local/share/dotfiles/btop/btop.conf`. if the colors stay stuck on the last wallpaper then `kitty` missed `USR1`, so just run `pkill -USR1 kitty`.
