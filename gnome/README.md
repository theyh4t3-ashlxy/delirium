# gnome

`gnome 51` fallback session sharing the same wallpaper palette and variable fonts as `hyprland` when switching sessions from `sddm`.

tiling extensions (`forge`, `paperwm`, `tiling-shell`) are excluded on purpose. gnome stays a floating desktop while `matugen` updates `gnome-shell.css`, workspace pills, dock indicators, window corner borders, accent color, and `dconf` wallpaper paths whenever `wp` runs.

## stack

- **shell theme (`matugen/templates/gnome-shell.css`)**: imports `resource:///org/gnome/shell/theme/gnome-shell-{dark,light}.css` and restyles `#panel`, `.quick-settings`, `.popup-menu-content`, `.calendar`, `.message`, `.notification-banner`, `.osd-window`, `.search-entry`, `#dash`, and `.unlock-dialog` using generated material 3 colors and `Google Sans Flex` / `Segoe UI Variable` fonts.
- **extensions (`nixos/configuration.nix`)**: `user-themes`, `blur-my-shell`, `dash-to-dock`, `just-perfection`, `rounded-window-corners-reborn` (`16px` radius with `tweak-kitty-terminal`), `space-bar`, `caffeine`, `clipboard-indicator` (`<Super>v`), `appindicator`, `alphabetical-app-grid`, `MoreWaita` icons, and `Windows-Aero` cursors.
- **live sync (`matugen/post-hook-scripts/gnome-theme-reload.zsh`)**: writes `/org/gnome/desktop/background/picture-uri*`, `screensaver/picture-uri`, the nearest `accent-color` value, `space-bar` pill colors, `dash-to-dock` dot colors, and `rounded-window-corners-reborn` `borderColor`, then reloads `user-theme` (`Matugen`).

## apply

```zsh
~/.local/share/dotfiles/gnome/apply.zsh   # load dconf.ini and sync current palette
wp random                                 # set new wallpaper and recolor gnome or hyprland
```
