# gnome

`gnome 51` panic session living behind `sddm` for whenever `hyprland` or `quickshell` refuses to cooperate at the worst possible moment.

tiling extensions (`forge`, `paperwm`, `tiling-shell`) stay uninstalled on purpose because turning gnome into a janky half-tiler just recreates hyprland worse. gnome stays normal floating while `matugen` still rewrites `gnome-shell.css`, workspace pills, dock dots, window borders, accent colors, and `dconf` wallpaper keys every time `wp` runs.

## what runs

- **shell skin (`matugen/templates/gnome-shell.css`)**: imports upstream `gnome-shell-{dark,light}.css` and overrides `#panel`, `.quick-settings`, `.popup-menu-content`, `.calendar`, `.message`, `.notification-banner`, `.osd-window`, `.search-entry`, `#dash`, and `.unlock-dialog` with material 3 colors, radii, borders, and `tnum` numerals (the font family itself comes from dconf `font-name`, synced from `quickshell/settings.conf` by `gtk-themes-reload.zsh`).
- **extensions (`nixos/configuration.nix` + `dconf.ini`)**: `user-themes`, `blur-my-shell`, `dash-to-dock`, `just-perfection`, `rounded-window-corners-reborn` (`16px` radius + `tweak-kitty-terminal`), `space-bar`, `caffeine`, `clipboard-indicator` (`<Super>v`), `appindicator`, `alphabetical-app-grid`, `gpu-screen-recorder`, `MoreWaita` icons, and `Windows-Aero` cursors.
- **live sync (`matugen/post-hook-scripts/gnome-theme-reload.zsh`)**: writes percent-encoded `picture-uri*`, `screensaver/picture-uri`, the nearest stock gnome `accent-color`, `space-bar` colors, `dash-to-dock` dots, and `rounded-window-corners-reborn` `borderColor` (preserving existing keys), then kicks the `user-theme` (`Matugen`) extension to reload.

## commands

```zsh
~/.local/share/dotfiles/gnome/apply.zsh   # back up current /org/gnome/ dconf, load dconf.ini, sync themes
wp random                                 # change wallpaper and recolor whichever desktop is running
```
