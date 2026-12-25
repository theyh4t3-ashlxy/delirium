# gnome

`gnome 51.1` is my backup session behind `sddm` for when i break `hyprland` or `quickshell` and still need a working desktop.

i leave tiling extensions (`forge`, `paperwm`, `tiling-shell`) uninstalled because turning gnome into a half-working tiler just feels like worse hyprland. gnome stays floating, with keybinds, bar height, radii, and workspace count lined up with my hyprland and quickshell defaults.

## what runs

- `dconf.ini` strips deprecated keys (`mutter/experimental-features`, `blur-my-shell/{sigma,brightness}`) and redundant schema defaults so it only carries real overrides.
- `blur-my-shell` uses `settings-version=10` with a full v78 `pipelines` dict (`pipeline_default` keeps `unscaled_radius=26` and `brightness=0.68`). `override-background` stays `false` on `panel`, `dash-to-dock`, and `popup` so matugen css owns surfaces. popup radii match quickshell (`16px` menus, calendar, quick settings, notifications, dialogs, screenshot, overview workspaces; `14px` submenus; `999px` pill osds and resize popup).
- `rounded-window-corners-reborn` seeds `global-rounded-corner-settings` with `borderRadius=16`, `border-width=2` to match `hypr/config.lua`, `skip-libadwaita-app=true`, and `tweak-kitty-terminal=true`. `gnome-theme-reload.zsh` patches only `borderColor`.
- `just-perfection` sets a `32px` top bar (`panel-size=32`, button/indicator padding `3`), right-edge notification banners, and hides activities, accessibility, keyboard layout, weather, world clock, and the ripple box.
- `space-bar` matches the `32px` bar with `4px` workspace pills, `10pt` `500` weight labels, `7x2` padding, `show-empty-workspaces=false`, `toggle-overview=true`, and `enable-activate-workspace-shortcuts=true`.
- `dash-to-dock` autohides with intellihide, `38px` icons, `0.88` opacity, `DOTS` indicators, `switch-workspace` scrolling, no mounts/trash, and cleared `hot-keys`/`shortcut` so `<Super>q` and `<Super>1..0` stay free. `background-color` is left out because `gnome-theme-reload.zsh` colors the dock dots and css handles surfaces.
- clock matches `~/.local/state/quickshell/settings.conf` (`12h`, no date, no seconds, no weekday). ergonomic live tweaks and `ptyxis` (`matugen` palette, `JetBrainsMono Nerd Font 10`, `/run/current-system/sw/bin/zsh`) are kept in `dconf.ini`.
- keybinds match `hypr/binds.lua` with `10` static workspaces (`dynamic-workspaces=false`): `<Super>1..0` switches workspaces, `<Super><Shift>1..0` moves windows, `<Super>q` closes, `<Super>f` fullscreens, `<Super>d` toggles overview, `<Super>s` toggles quick settings, `<Super>n` toggles notifications (`focus-active-notification` cleared), `<Super>v` opens clipboard-indicator, `<Super>x` / `<Super>End` / `XF86Favorites` locks (`switch-to-workspace-last` cleared), `<Super>Escape` logs out, and `switch-to-application-1..9` plus `switch-input-source{,-backward}` are cleared. custom bindings cover `<Super>t` (`kitty`), `<Super>e` (`nautilus`), `<Super>c` (`gnome-control-center`), `<Control><Shift>Escape` (`kitty -e btop`), `<Alt>F9` (`gsr-ui launch-show`), `<Super><Alt>w` (wifi), and `<Super><Alt>b` (bluetooth). volume step is `5`.
- `nixos/configuration.nix` packages `gpu-screen-recorder@dec05eba.com` straight from `pkgs.gpu-screen-recorder-ui` alongside `user-themes`, `blur-my-shell`, `dash-to-dock`, `appindicator`, `just-perfection`, `rounded-window-corners-reborn`, `space-bar`, `caffeine`, `clipboard-indicator`, and `alphabetical-app-grid`.
- `apply.zsh` backs up `/org/gnome/`, loads `dconf.ini`, runs `sync-gnome-wallpapers --clean` (writes `gnome-background-properties/custom-wallpapers.xml` straight to resolved `~/.wallpapers` paths and drops legacy symlinks in `~/.local/share/backgrounds`), falls back to `matugenScheme` from `~/.local/state/quickshell/settings.conf` (`scheme-vibrant` default) if `gnome-shell.css` is missing, then runs `gtk-themes-reload.zsh`, `qt-kde-theme-reload.zsh`, and `gnome-theme-reload.zsh` in that order. `install.zsh` uses the same hook order and stops `--gnome --reload` from running those hooks twice.
- `quickshell/scripts/wallpaper.py` switches light mode to `prefer-light` and applies the video static frame before running `matugen`, matching the static and solid wallpaper branches.

## commands

```zsh
~/.local/share/dotfiles/gnome/apply.zsh   # back up /org/gnome/ dconf, load dconf.ini, sync themes
wp random                                 # roll wallpaper and recolor whichever desktop is up
```
