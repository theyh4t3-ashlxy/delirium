# quickshell

wayland desktop shell written in qml and python.

nothing here uses electron. a bad binding in a popup logs type errors to `$XDG_RUNTIME_DIR/quickshell` and leaves that widget blank until fixed and reloaded with `cli reload`. icons come from google material symbols, font awesome 6, and `SegoeIcons.ttf` instead of patched nerd-font private-use ranges that shift codepoints across releases.

## modules

- **status bar (`bar/StatusBar.qml`)**: docks to any monitor edge (`top`, `bottom`, `left`, `right`) while keeping wayland surfaces alive. supports zone grouping, floating islands, bezier bar cutouts, and live layout edits from `BarStudio`.
- **bar studio (`widgets/BarStudio.qml`, `presets.py`)**: four-tab settings panel (`layout`, `bar style`, `widgets`, `motion lab`). moves widgets across zones, switches between nine presets (`solid`, `glass`, `frosted`, `translucent`, `tinted`, `outlined`, `oled`, `monochrome`, `islands`) stored as flat `.conf` files, saves custom layouts, and tests spring animations against a live preview bar.
- **variable font loader (`scripts/fonts.py`, `Theme.qml`)**: queries `fc-list` and reads binary sfnt `fvar` tables directly from font files so sliders adjust real `wght`, width, and optical size axes (`Segoe UI Variable`, `Google Sans Flex`, `JetBrains Mono`) instead of qt synthetic bolding.
- **screenshot studio (`ScreenshotOverlay.qml`, `ScreenshotHud.qml`, `ScreenshotPinLayer.qml`, `scripts/screenshot.py`)**: region, window, fullscreen, and delayed capture with a magnifier loupe, pixel eyedropper, floating screen pins, imagemagick `prettify` borders, and canvas annotations (`pen`, `highlighter`, `arrow`, `rect`, `ellipse`, `step`, `text`). includes three redaction modes (`mosaic`, `blur`, `solid`).
- **power and battery (`Battery.qml`, `BatteryPopup.qml`, `scripts/battery.py`)**: bypasses `powerprofilesctl` and reads or writes `tlp`, acpi `platform_profile`, `intel_pstate` (`no_turbo`), sysfs charge thresholds, and the local `fanctl` daemon directly so `"performance"` mode stays available when the ec triggers false `BD PROCHOT` throttling.
- **network, vpn, and hotspot (`NetworkStatus.qml`, `scripts/network.py`)**: three-tab network menu (`wi-fi`, `vpn`, `hotspot`) showing ipv4, gateway, dns, and sysfs rx/tx throughput. deletes dead saved profiles, starts a local ap hotspot with saved credentials, and renders an offline python qr matrix onto a qml `Canvas`.
- **clock, weather, and timer (`Clock.qml`, `TimerService.qml`, `scripts/weather.py`)**: pulls open-meteo conditions, feels-like temperature, humidity, wind, and daily highs/lows cached in `$XDG_RUNTIME_DIR`. includes a calendar, countdown timers, and a `25m / 5m` pomodoro loop.
- **notifications, tray, and osd (`Notifications.qml`, `NotificationService.qml`, `SystemTray.qml`, `OSD.qml`)**: wayland notification layer with drag-to-dismiss, search, `uniqueApps` filters, and timed do-not-disturb options (`30m`, `1h`, `2h`, `off`). power profile switches, idle inhibit, and dnd state route to the osd pill. tray collapse state saves to `Settings.trayCollapsed`.
- **bluetooth and power menu (`Bluetooth.qml`, `PowerMenu.qml`)**: paired-device filtering, discoverable toggle, trust/pair actions, and pipewire bluez profile switching (`a2dp` vs `hfp`) through `pw-dump` and `wpctl`. the power menu uses a six-card keyboard grid (`1` to `6`, arrows, `Enter`, `Escape`) including `hibernate`.
- **pam lockscreen (`lockscreen/`)**: layer-shell lock surface rendering pipewire audio spectrum bars while reading pam input.
- **flat `.conf` state**: runtime settings, bar styles, and ipc state serialize as key-value `.conf` blocks via `theme/confFormat.mjs` with no json config trees.

## directory layout

- `shell.qml`: root entry point registering ipc handlers (`notifs`, `lock`, `studio`, `caffeine`, `network`, `wifi`, `screenshot`, `record`).
- `Theme.qml`: singleton watching `~/.config/quickshell/palette.css` and updating color tokens, corner radii, icons, and variable font axes on change.
- `settings.conf`: tracked default config loaded via `fallbackConfPath` in `Settings.qml`. runtime changes write to `~/.local/state/quickshell/settings.conf` so slider edits leave `git status` clean.
- `bar/`: `StatusBar.qml` dock surface and `pill` widgets.
- `corners/`: `ScreenCorners.qml` and `ConcaveCorner.qml` drawing wayland subsurfaces with cubic bezier curves and empty `Region {}` input masks for click-through.
- `controls/`: custom qml primitives (`PopupPanel`, `Slider`, `SliderRow`, `ToggleRow`, `ChoiceGrid`, `ScreenshotActions`) replacing default `QtQuick.Controls` styling.
- `widgets/`: bar pills, popups, studios, and capture overlays.
- `services/`: singletons wrapping dbus, pipewire, sysfs, hyprland ipc, notifications, timers, and screen capture.
- `presets/`: material `.conf` presets (`catalog.conf` and built-in styles parsed by `presets.py`).
- `scripts/`: python and zsh helpers (`cli.py`, `battery.py`, `network.py`, `screenshot.py`, `weather.py`, `fonts.py`, `presets.py`, `wallpaper.py`, `clipboard.py`, `session.py`, `spectrum.py`, `lyrics.py`).

## cli

```zsh
cli status                    # process state, uptime, and memory usage
cli reload                    # kill stale layer surfaces and restart quickshell
cli shell toggle              # toggle shell process

cli launcher                  # app drawer
cli studio                    # bar layout studio
cli quicksettings             # appearance and system toggles
cli notifs                    # notification list
cli dnd                       # toggle do-not-disturb
cli vpn                       # open network popup on vpn tab
cli hotspot                   # open network popup on hotspot tab
cli ss [region|window|full]   # screenshot overlay
cli files                     # file manager
```
