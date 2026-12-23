# quickshell

my wayland desktop shell in qml and python (`0.3.2` on `nixpkgs`), with zero electron in it.

if a popup stops opening or turns invisible i probably left a qml type error in `$XDG_RUNTIME_DIR/quickshell`. run `cli logs` to see what broke and `cli reload` to restart it. icons come from google material symbols, font awesome 6, and `SegoeIcons.ttf` (downloaded by `install.zsh`) so nerd-font updates dont turn tray glyphs into empty boxes.

i made `BarStudio` and `LockStudioDrawer` because digging through nested nixos symlinks just to move a corner radius by two pixels got old. they write flat `.conf` files, which keeps `git status` clean until i want to commit defaults.

## whats in here

- bar, studio, and corners (`bar/`, `corners/`, `presets/`, `scripts/presets.py`). docks to any edge and groups widgets into pills or floating islands. draws bezier screen corners (`ScreenCorners.qml`, `ConcaveCorner.qml`) with empty `Region {}` masks so clicks pass through. `bar/` holds `BarStudio*.qml`, `Workspaces.qml`, `LayoutSwitcher.qml`, `WindowTitle*.qml`, and `SystemTray.qml` alongside `StatusBar.qml` with nine built-in `.conf` presets (`solid`, `glass`, `frosted`, `translucent`, `tinted`, `outlined`, `oled`, `monochrome`, `islands`).
- variable font loader (`Theme.qml`, `scripts/fonts.py`). calls `fc-list` and parses sfnt `fvar` tables directly so sliders drive real weight, width, and optical size axes (`Segoe UI Variable`, `Google Sans Flex`, `JetBrains Mono`) and not qt fake bold.
- lockscreen and sddm sync (`lockscreen/`, `scripts/sddm_sync.py`). pam lockscreen (`LockScreen.qml`, `LockStudioDrawer.qml`, etc.) with live pipewire spectrum bars and inline styling. `sddm_sync.py` copies non-secret theme, quote, font, and static wallpaper prefs into `/var/lib/delirium-sddm` for [`pkgs/delirium-sddm`](../pkgs/delirium-sddm/README.md).
- built-in polkit agent (`polkit/`). native `Quickshell.Services.Polkit` dialog (`PolkitDialog.qml` + `PolkitHeader`, `PolkitCommandCard`, `PolkitDetailsCard`, `PolkitStudioPanel`), which means no extra polkit gui daemon.
- screenshot and capture (`screenshot/`, `scripts/screenshot.py`). region, window, fullscreen, and delayed capture with loupe, eyedropper, pinned overlays, `imagemagick` borders, drawing tools, three redaction modes (`mosaic`, `blur`, `solid`), and `tesseract`/`zbar` ocr/qr.
- app launcher and wallpaper browser (`launcher/`, `wallpaper/`, `scripts/wallpaper.py`). split `AppLauncher.qml` (`AppLauncher*.qml`, `launcherHelpers.mjs`) with positional-argv launches and `>`/`$` command prefixes. split `WallpaperBrowser.qml` (`Wallpaper*.qml`, `wallpaperHelpers.mjs`) for local, wallhaven, live video, and theme tabs.
- power and thinkpad battery (`widgets/Battery*.qml`, `scripts/battery.py`). skips `powerprofilesctl` and talks straight to `tlp`, acpi `platform_profile`, `intel_pstate`, charge thresholds, and `fanctl`.
- other bar widgets (`widgets/`, `scripts/`). three-tab network menu (`wi-fi`, `vpn`, `hotspot` via `0600` temp `passwd-file`) with offline python qr codes. bluetooth codec switching (`a2dp` vs `hfp`) via `pw-dump`/`wpctl`. pipewire mixer, lyrics, and fft spectrum (`spectrum.py`, `lyrics.py`). open-meteo weather (`weather.py`), pomodoro timers (`TimerService.qml`), clipboard history (`clipboard.py`, prompts before wipes/urls/escapes), `QuickNotes.qml`, `QuickSettings.qml`, `WelcomeWizard.qml`, and `KeybindsPreview.qml`.
- flat `.conf` storage. `Settings.qml` keeps defaults in code and writes changes to `~/.local/state/quickshell/settings.conf` (`0600` inside `0700` state) via `theme/confFormat.mjs` and `scripts/write-file.zsh`, which replaces dangling nix store links and avoids json double-click/lost-save bugs.

## `cli` (`scripts/cli.py` + `scripts/cli_lib/` + `scripts/_cli_ui.py`)

running `cli` with no args opens `ControlHubTUI` (same as `cli ui`). subcommands plug into hyprland binds, gnome fallbacks, and `shell.qml` ipc handlers:

```zsh
cli                           # interactive pure-python control hub tui
cli status                    # active shell, pids, ram, uptime, theme
cli doctor [--fix]            # shell, matugen, ptyxis, ansi, btop, zsh checks
cli logs [n] [-f] [-e]        # tail or follow runtime quickshell logs
cli reload                    # restart active shell
cli shell [qs|bs|toggle]      # swap between quickshell and Brain_Shell (via detect-brainshell.zsh)

cli launcher                  # app drawer
cli dashboard                 # quicksettings / studio
cli notifs | dnd              # notifications or do-not-disturb
cli wp [subcmd]               # roll wallpaper and matugen theme
cli vol [status|sink|app]     # pipewire volume and per-app stream routing
cli ss [region|window|full]   # screenshot studio
cli vpn | hotspot | bt        # network or bluetooth popups
cli fan [subcmd]              # fan-control ui or fanctl passthrough
```
