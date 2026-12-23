# gnome

`gnome 51` is my backup session behind `sddm` for when i break `hyprland` or `quickshell` and still need a working desktop.

i leave tiling extensions (`forge`, `paperwm`, `tiling-shell`) uninstalled because turning gnome into a half-working tiler just feels like worse hyprland. gnome stays floating, but `matugen` still rewrites `gnome-shell.css`, workspace pills, dock dots, window borders, accent colors, and wallpaper keys whenever `wp` runs.

## what runs

- `matugen/templates/gnome-shell.css` imports stock `gnome-shell-{dark,light}.css` and overrides `#panel`, `.quick-settings`, `.popup-menu-content`, `.calendar`, `.message`, `.notification-banner`, `.osd-window`, `.search-entry`, `#dash`, and `.unlock-dialog` with material 3 colors, radii, borders, and `tnum` numerals. font family comes from dconf `font-name`, which `gtk-themes-reload.zsh` syncs from `quickshell/settings.conf` (so gnome stops drifting off my font settings).
- `nixos/configuration.nix` + `dconf.ini` pull `user-themes`, `blur-my-shell`, `dash-to-dock`, `just-perfection`, `rounded-window-corners-reborn` (`16px` radius + `tweak-kitty-terminal`), `space-bar`, `caffeine`, `clipboard-indicator` (`<Super>v`), `appindicator`, `alphabetical-app-grid`, `gpu-screen-recorder`, `MoreWaita` icons, and `Windows-Aero` cursors. yes its a lot of extensions, but stock gnome without them drives me crazy.
- `matugen/post-hook-scripts/gnome-theme-reload.zsh` writes percent-encoded `picture-uri*`, `screensaver/picture-uri`, the nearest stock gnome `accent-color`, `space-bar` colors, `dash-to-dock` dots, and `rounded-window-corners-reborn` `borderColor` (leaving other keys alone). then it reloads the `user-theme` (`Matugen`) extension.

## commands

```zsh
~/.local/share/dotfiles/gnome/apply.zsh   # back up /org/gnome/ dconf, load dconf.ini, sync themes
wp random                                 # roll wallpaper and recolor whichever desktop is up
```
