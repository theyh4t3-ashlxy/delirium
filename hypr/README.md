# hypr

`hyprland 0.57+` configuration written in lua.

monitor positions and scaling in `monitors.lua` are hardcoded for my internal laptop display and an external hdmi output. if a window spawns off-screen on your hardware, run `hyprctl monitors` and edit `monitors.lua` before assuming hyprland broke.

## files

- `hyprland.lua`: entry point that loads layouts, rules, bindings, and the rest of this directory.
- `binds.lua`: `super`, `alt`, `shift`, and `ctrl` keybinds for `quickshell` ipc, terminals, screenshots, and scratchpads.
- `rules.lua`: window rules pinning electron dialogs, picture-in-picture frames, and file pickers to fixed sizes and focus behavior.
- `anims.lua`: short cubic bezier curves tuned for a 60hz panel.
- `startup.lua`: background daemons started through `exec-once` (`quickshell`, `hypridle`, polkit agent, `wireplumber`). if one crashes or drops off `dbus`, hyprland keeps running while audio, locking, or auth prompts stop responding.
- `monitors.lua`: hardcoded output placement and `srgb` settings for `eDP-1` and `HDMI-A-1`. change these to match your displays.
- `colors.lua`: border colors overwritten by `matugen` on every wallpaper change. manual edits will not survive.
