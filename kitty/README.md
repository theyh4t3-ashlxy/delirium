# kitty

i use `kitty` because running electron just to open `zsh` felt dumb.

## files

- `kitty.conf` uses `JetBrainsMono Nerd Font` (`11.0`), `0.8` opacity, cursor trails (`cursor_trail 3`), bottom tabs, zero audio bell (`"no bell. i know when i fuck up."`), and `include colors.conf`.
- `colors.conf` stays gitignored since `matugen` regenerates it.

if open windows keep old colors after a wallpaper change just run `pkill -USR1 kitty`. it reloads `colors.conf` live without closing my tabs.
