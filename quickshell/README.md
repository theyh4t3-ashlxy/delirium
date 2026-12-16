# quickshell

wayland desktop shell in qml and python (`0.3.2` on `nixpkgs`), with zero electron anywhere near the panel.

if a popup stops opening or turns into a blank invisible rectangle, one of my 3 am edits probably threw a type error into `$XDG_RUNTIME_DIR/quickshell`. run `cli logs` to see what qml hated and `cli reload` to kick the shell back upright. icons come from google material symbols, font awesome 6, and `SegoeIcons.ttf` (installed by `install.zsh`) so nerd-font codepoint churn never replaces tray toggles with tofu boxes.

> "wait ashley!! if you hate editing qml by hand so much why did you build an entire studio inside the shell?!"

because digging through nested nixos symlinks just to nudge a corner radius by two pixels got old fast, and having `BarStudio` + `LockStudioDrawer` save flat `.conf` files leaves `git status` clean until i decide to promote defaults.

## what actually lives here

- **status bar and corners (`bar/StatusBar.qml`, `corners/`)**: docks to any edge, groups widgets into pills or floating islands, and draws cubic bezier screen corners (`ScreenCorners.qml`, `ConcaveCorner.qml`) with empty `Region {}` input masks so clicks pass straight through.
- **bar studio (`widgets/BarStudio*.qml`, `presets/`, `scripts/presets.py`)**: four tabs (`layout`, `style`, `widgets`, `motion`) switching between nine built-in `.conf` presets (`solid`, `glass`, `frosted`, `translucent`, `tinted`, `outlined`, `oled`, `monochrome`, `islands`) or saving custom ones.
- **variable font loader (`Theme.qml`, `scripts/fonts.py`)**: calls `fc-list` and parses binary sfnt `fvar` tables directly so sliders drive real weight, width, and optical size axes (`Segoe UI Variable`, `Google Sans Flex`, `JetBrains Mono`) instead of blurry qt fake bold.
- **lockscreen and sddm sync (`lockscreen/`, `scripts/sddm_sync.py`)**: pam lockscreen (`LockScreen.qml`, `LockStudioDrawer.qml`, etc.) with live pipewire spectrum bars and inline lock customization, plus `sddm_sync.py` mirroring non-secret theme, quote, font, and static wallpaper settings out to `/var/lib/delirium-sddm` for [`pkgs/delirium-sddm`](../pkgs/delirium-sddm/README.md).
- **built-in polkit agent (`widgets/PolkitDialog.qml`)**: native `Quickshell.Services.Polkit` auth prompt with an inline settings drawer, removing the need for a separate polkit gui daemon.
- **screenshot and capture (`widgets/Screenshot*.qml`, `ScreenCapture.qml`, `scripts/screenshot.py`)**: region/window/fullscreen/delayed capture with loupe, eyedropper, floating screen pins, `imagemagick` borders, drawing tools, three redaction modes (`mosaic`, `blur`, `solid`), and `tesseract`/`zbar` ocr/qr decoding.
- **power and thinkpad battery (`widgets/Battery*.qml`, `scripts/battery.py`)**: skips `powerprofilesctl` and talks directly to `tlp`, acpi `platform_profile`, `intel_pstate`, charge thresholds, and the `fanctl` daemon.
- **network, bluetooth, media, notes (`widgets/`, `scripts/`)**: three-tab network menu (`wi-fi`, `vpn`, `hotspot`) with offline python qr matrices, bluetooth codec switching (`a2dp` vs `hfp`) via `pw-dump`/`wpctl`, pipewire mixer/volume/lyrics/fft spectrum (`spectrum.py`, `lyrics.py`), open-meteo weather (`weather.py`), pomodoro timers (`TimerService.qml`), clipboard history (`clipboard.py`), `QuickNotes.qml`, `WallpaperBrowser.qml` (`wallpaper.py`), `WelcomeWizard.qml`, and `KeybindsPreview.qml`.
- **flat `.conf` storage**: `Settings.qml` reads tracked defaults from `settings.conf` and writes runtime changes to `~/.local/state/quickshell/settings.conf` via `theme/confFormat.mjs` and `scripts/write-file.zsh` (which replaces dangling nix store links without crying) so you do not have to double-click toggles or watch settings silently fail to save like they did under `json`.

## `cli` (`scripts/cli.py` + `scripts/_cli_ui.py`)

running `cli` with no arguments drops into `ControlHubTUI` (or `cli ui`). subcommands wire into hyprland binds, gnome fallbacks, and shell ipc handlers (`shell.qml`):

```zsh
cli                           # interactive pure-python control hub tui
cli status                    # active shell, pids, ram, uptime, theme
cli doctor [--fix]            # shell, matugen, ptyxis, ansi, btop, zsh checks
cli logs [n] [-f] [-e]        # tail or follow runtime quickshell logs
cli reload                    # restart active shell cleanly
cli shell [qs|bs|toggle]      # swap between quickshell and Brain_Shell (detected via detect-brainshell.zsh)

cli launcher                  # app drawer
cli dashboard                 # quicksettings / studio
cli notifs | dnd              # notifications or do-not-disturb
cli wp [subcmd]               # roll wallpaper and matugen theme
cli vol [status|sink|app]     # pipewire volume and per-app stream routing
cli ss [region|window|full]   # screenshot studio
cli vpn | hotspot | bt        # network or bluetooth popups
cli fan [subcmd]              # fan-control ui or fanctl passthrough
```
