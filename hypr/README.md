# hypr

`hyprland 0.57+` config written in lua because upstream dropped `.conf` syntax and dragging everything into lua broke half the internet's muscle memory.

before blaming hyprland for anything weird: `monitors.lua` hardcodes my own laptop display (`eDP-1`) and hdmi monitor (`HDMI-A-1` to the left), `binds.lua` puts directional focus/swaps on `WIN` + `i/j/k/l` instead of vim keys, and `hyprmod.lua` leaves blur turned off at the compositor level while `rules.lua` applies layer blur to `quickshell` namespaces.

## files

- `hyprland.lua`: entry point loading `config`, `colors` (via `pcall` so a missing matugen run falls back without exploding), `monitors`, `anims`, `binds`, `startup`, `rules`, `gestures`, and `hyprmod`.
- `config.lua`: core compositor settings plus a hardcoded fallback palette for when `matugen` has not written `colors.lua` yet and the borders look like dry concrete.
- `binds.lua`: `WIN` + `ijkl` focus/swap bindings, workspace `1` through `10`, `WIN + T` for `uwsm app -- kitty`, thinkpad `XF86*` keys, and `~/.local/bin/cli` shortcuts (`launcher`, `dashboard`, `notes`, `screenshot`, `record`, `lock`, `powermenu`, `wifi`, `bluetooth`).
- `startup.lua`: launches `awww-daemon --format argb`, `qs -d`, and `hyprctl setcursor Windows-Aero 24` via `hl.on("hyprland.start", ...)`. there is no `exec-once`, no `hypridle` daemon, and no external polkit binary here because `quickshell` owns both the idle service and the polkit dialog while nixos handles `wireplumber`.
- `anims.lua`: `bloomSpring`, `driftSpring`, and `veilSpring` solved for `1920x1200@60` (note `0.57+` renamed `dampening` to `damping`).
- `rules.lua`: enables layer blur (`ignore_alpha = 0.1`) on `quickshell:(bar|notifications|osd|popup|screenshot|motionsandbox).*`, disables animations on `quickshell:corners`, and floats `PipeWireControlCenter`.
- `gestures.lua`: 4-finger horizontal workspace swipe, 3-finger down to close a window, 4-finger up to run `qs ipc call notifs toggle`.
- `monitors.lua`: hardcoded `eDP-1` (`1920x1200@60`) and `HDMI-A-1` (`1920x1080@60`, `auto-left`). run `hyprctl monitors` and change this first if your second screen spawns in another zip code.
- `hyprmod.lua`: cursor theme/size env (`Windows-Aero` `24`) and toggles for hyprcursor/blur/tearing.
- `colors.lua`: gitignored output overwritten by `matugen` on every wallpaper change.
