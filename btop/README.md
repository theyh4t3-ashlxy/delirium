# btop

terminal monitor kept around mostly to catch browser tabs or leaked qml objects eating through `15.29 gib` of ram (`7.65 gib` `zram0` + `16.82 gib` nvme swap) before the laptop locks up. (`CTRL + SHIFT + ESCAPE` or `cli stats` opens it directly, or `nvtop` for gpu mode via `sysmon.zsh`.)

## settings

- `color_theme = "TTY"`: steals active terminal ANSI slots straight from `kitty`, so changing wallpapers + firing `pkill -USR1 kitty` updates graph colors while `btop` is still open.
- `save_config_on_exit = false`: stops `btop` from scribbling runtime UI toggles back into the tracked config file every time you quit.
- `theme_background = False`: leaves background transparent for `kitty`'s opacity.
- `truecolor = true`: keeps 24-bit color interpolation inside the active palette.

## `themes/`

empty directory kept because `btop` checks `$HOME/.config/btop/themes` on startup and complains otherwise. unused under `TTY`.

## runtime link

`~/.config/btop/btop.conf` links to `~/.local/share/dotfiles/btop/btop.conf`. if graphs stay stuck on the last wallpaper's palette, `kitty` missed `USR1`, so run `pkill -USR1 kitty`.
