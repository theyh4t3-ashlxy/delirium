# hypr

my `hyprland 0.57+` config is lua because upstream dropped `.conf` syntax and made half the guides online useless.

before blaming hyprland for anything weird: `monitors.lua` pins my laptop panel (`eDP-1`) and my hdmi monitor (`HDMI-A-1` to the left). `binds.lua` puts movement on `WIN` + `i/j/k/l` (not vim keys because my brain refused `hjkl`). `hyprmod.lua` leaves compositor blur off, but `rules.lua` still blurs `quickshell` layers.

## files

- `hyprland.lua` just loads `config`, `monitors`, `anims`, `binds`, `startup`, `rules`, `gestures`, and `hyprmod`.
- `config.lua` has core compositor options plus fallback border colors for before `matugen` writes `colors.lua` (so fresh boots dont look completely broken).
- `binds.lua` puts `WIN` + `ijkl` focus/swap, workspaces `1` to `10`, `WIN + T` for `uwsm app -- kitty`, thinkpad `XF86*` keys, and `~/.local/bin/cli` binds (`launcher`, `dashboard`, `notes`, `screenshot`, `record`, `lock`, `powermenu`, `wifi`, `bluetooth`).
- `startup.lua` runs `awww-daemon --format argb`, `qs -d`, and `hyprctl setcursor Windows-Aero 24` inside `hl.on("hyprland.start", ...)`. no `exec-once`, no `hypridle`, and no separate polkit daemon because `quickshell` owns idle + polkit and nixos handles `wireplumber`.
- `anims.lua` defines `bloomSpring`, `driftSpring`, and `veilSpring` for `60hz` (`0.57+` renamed `dampening` to `damping`, which wasted twenty minutes of my life).
- `rules.lua` adds layer blur (`ignore_alpha = 0.1`) to `quickshell:(bar|notifications|osd|popup|screenshot).*`. it turns off animations on `quickshell:(corners(-vertical)?|border-(left|right|top|bottom))` and floats `PipeWireControlCenter`.
- `gestures.lua` handles 4-finger horizontal swipe for workspaces, 3-finger down to close a window, and 4-finger up for `"$HOME/.local/bin/cli" notifs`.
- `monitors.lua` pins `eDP-1` and `HDMI-A-1` (`auto-left`), which you should definitely edit first after running `hyprctl monitors` unless you want your second screen backwards.
- `hyprmod.lua` keeps cursor env (`Windows-Aero` `24`) plus hyprcursor/blur/tearing toggles.
- `colors.lua` stays gitignored and gets rewritten by `matugen`.
