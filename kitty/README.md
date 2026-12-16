# kitty

gpu-accelerated terminal emulator because running a whole browser engine just to open `zsh` and read compiler errors is stupid.

## files

- `kitty.conf`: `JetBrainsMono Nerd Font` (`11.0`), `0.8` background opacity, cursor trails (`cursor_trail 3`), bottom tab bar, zero audio bell (`"no bell. i know when i fuck up."`), and `include colors.conf`.
- `colors.conf`: gitignored output overwritten by `matugen` whenever the wallpaper changes.

if open windows cling to old palette colors after a wallpaper change, `pkill -USR1 kitty` forces active sessions and scrollback to reload `colors.conf` live without closing your tabs.
