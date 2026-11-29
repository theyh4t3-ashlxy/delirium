# pkgs/fan-control

active thermal curve daemon, gtk4/libadwaita gui (`fan-control`), and cli (`fanctl`) for the `thinkpad t16 gen 1` (`21BWS23200`).

lenovo calibrates stock embedded controller tables for quiet corporate offices where audible airflow might hurt conference-call feelings. firmware prefers soaking chassis plastic until `BAT0` degrades to `83.1%` health (`43.6 / 52.5 Wh` sitting at `14.14 V` below nominal minimum) and tripping false-positive `BD PROCHOT` latches—clamping all `i7-1260P` cores into a `400 mhz` coma—over spinning up the cooler.

this package strips the ec of discretion without asking `powerprofilesctl` for permission. it drives `/proc/acpi/ibm/fan` directly over d-bus (`org.thinkpad.FanControl`), feeds both `pwr` (`quickshell/scripts/battery.py`) and the gnome/hyprland `fan-control` window, and runs permanently under `systemd.services.fan-control` in [configuration.nix](../../nixos/configuration.nix).

## modules

- `app.py` (`fan-control`): matugen-synced gtk4/libadwaita cockpit with async d-bus polling, aligned thermal bars, clickable mode grid (`auto`, `curve`, `full-speed`, `manual 0-7`), editable curve steps, debounced ec slider, and watchdog controls for when the cpu pretends to be a calculator.
- `cli.py` (`fanctl`): terminal escape hatch inspecting hwmon temps, reading tachometer rpm, forcing ec states (`0-7`, `auto`, `full-speed`, `curve`), watching live telemetry, spitting out `--json`, or opening the gui (`fanctl ui`).
- `fanctl/daemon.py` (`fan-control-daemon`): privileged root babysitter reading hwmon/cpufreq sysfs nodes and bossing `/proc/acpi/ibm/fan` around.
- `fanctl/watchdog.py`: frequency panic switch pulsing `full-speed` -> level `7` whenever active cores stall near `400 mhz`.
- `default.nix`: nix derivation gluing python3, pygobject3, gtk4, and libadwaita together via `wrapGAppsHook4`.

## usage

```zsh
fan-control             # open the gtk4 / libadwaita gui (or `cli fan`)
fanctl status           # print temp, fan rpm, and active curve
fanctl curve quiet      # swap thermal curve (`quiet`, `balanced`, `aggressive`)
fanctl full             # disengage limiter and run maximum exhaust
fanctl auto             # surrender fan register back to lenovo ec
```

if the bearing starts clicking from long sessions at max rpm, leave it.
