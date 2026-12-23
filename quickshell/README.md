# quickshell

my wayland desktop shell in qml and python (`0.3.2` on `nixpkgs`), which has zero electron in it for once.

if a popup stops opening or turns invisible i probably left a qml type error in `$XDG_RUNTIME_DIR/quickshell`. run `cli logs` to see what broke and `cli reload` to restart it. my icons come from google material symbols, font awesome 6, and `SegoeIcons.ttf` (downloaded by `install.zsh`) so nerd-font updates dont turn my tray into empty boxes.

i only built `BarStudio` and `LockStudioDrawer` because digging through nested nixos symlinks just to move one corner radius by two pixels got really old. they write flat `.conf` files, which keeps `git status` quiet until i actually feel like committing defaults.

## what i ended up putting in here

- `bar/`, `corners/`, `presets/`, `scripts/presets.py`: the bar docks to any edge and groups widgets into pills or floating islands. `ScreenCorners.qml` and `ConcaveCorner.qml` draw bezier corners with empty `Region {}` masks so clicks go straight through (took forever to stop blocking window corners). `bar/` keeps `BarStudio*.qml`, `Workspaces.qml`, `LayoutSwitcher.qml`, `WindowTitle*.qml`, and `SystemTray.qml` next to `StatusBar.qml`, with nine `.conf` presets (`solid`, `glass`, `frosted`, `translucent`, `tinted`, `outlined`, `oled`, `monochrome`, `islands`).
- `Theme.qml` and `scripts/fonts.py`: calls `fc-list` and parses sfnt `fvar` tables by hand so sliders move real weight, width, and optical size axes (`Segoe UI Variable`, `Google Sans Flex`, `JetBrains Mono`) and not qt's blurry fake bold.
- `lockscreen/` and `scripts/sddm_sync.py`: my pam lockscreen (`LockScreen.qml`, `LockStudioDrawer.qml`, etc.) with live pipewire spectrum bars and inline styling. `sddm_sync.py` copies non-secret theme, quote, font, and static wallpaper prefs into `/var/lib/delirium-sddm` for [`pkgs/delirium-sddm`](../pkgs/delirium-sddm/README.md) so sddm never has to touch `/home`.
- `polkit/`: native `Quickshell.Services.Polkit` auth dialog (`PolkitDialog.qml` + `PolkitHeader`, `PolkitCommandCard`, `PolkitDetailsCard`, `PolkitStudioPanel`), which means i didnt have to run a second polkit gui daemon.
- `screenshot/` and `scripts/screenshot.py`: region, window, fullscreen, and delayed capture with loupe, eyedropper, pinned overlays, `imagemagick` borders, drawing tools, three redaction modes (`mosaic`, `blur`, `solid`), and `tesseract`/`zbar` ocr/qr. way more features than i actually use, but i kept adding things.
- `launcher/`, `wallpaper/`, `scripts/wallpaper.py`: `AppLauncher.qml` (`AppLauncher*.qml`, `launcherHelpers.mjs`) launches via positional argv and gates shell commands behind `>`/`$`. `WallpaperBrowser.qml` (`Wallpaper*.qml`, `wallpaperHelpers.mjs`) covers local, wallhaven, live video, and theme tabs.
- `widgets/Battery*.qml` and `scripts/battery.py`: skips `powerprofilesctl` and talks straight to `tlp`, acpi `platform_profile`, `intel_pstate`, charge thresholds, and `fanctl`.
- `widgets/` and `scripts/`: three-tab network menu (`wi-fi`, `vpn`, `hotspot` via `0600` temp `passwd-file`) with offline python qr codes. bluetooth codec switching (`a2dp` vs `hfp`) via `pw-dump`/`wpctl`. pipewire mixer, lyrics, and fft spectrum (`spectrum.py`, `lyrics.py`). open-meteo weather (`weather.py`), pomodoro timers (`TimerService.qml`), clipboard history (`clipboard.py`, prompts before wipes/urls/escapes), `QuickNotes.qml`, `QuickSettings.qml`, `WelcomeWizard.qml`, and `KeybindsPreview.qml`.
- flat `.conf` storage: `Settings.qml` keeps defaults in code and writes changes to `~/.local/state/quickshell/settings.conf` (`0600` inside `0700` state) via `theme/confFormat.mjs` and `scripts/write-file.zsh`. it replaces dangling nix store links and avoids the json double-click and lost-save bugs i kept hitting.

## `cli` (`scripts/cli.py` + `scripts/cli_lib/` + `scripts/_cli_ui.py`)

running `cli` alone drops into `ControlHubTUI` (same as `cli ui`). everything else plugs into hyprland binds, gnome fallbacks, and `shell.qml` ipc handlers:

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
