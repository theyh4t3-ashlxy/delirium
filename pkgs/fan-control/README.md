# pkgs/fan-control

fan curve daemon and gtk4/libadwaita app (`fan-control`) with a cli (`fanctl`) for thinkpads exposing `/proc/acpi/ibm/fan`.

i did not put this together because my thinkpad was hitting `BD PROCHOT` throttling or shutting down from heat. lenovo sets stock embedded controller fan curves so conservatively for quiet offices that the fan barely makes a sound under load, and the laptop was simply too quiet. this package bypasses `powerprofilesctl` and writes straight to the ec over d-bus (`org.thinkpad.FanControl`) so you can run steeper curves or keep airflow up.

it serves `quickshell/scripts/battery.py` and the `fan-control` window through `systemd.services.fan-control` in [configuration.nix](../../nixos/configuration.nix).

## prerequisites and edge cases

- **`thinkpad_acpi` needs `fan_control=1`:** the linux kernel disables fan speed writes to `/proc/acpi/ibm/fan` by default for safety. unless `thinkpad_acpi` is loaded with `fan_control=1` in your modprobe config or kernel parameters, even the root daemon gets invalid argument errors trying to change levels.
- **thinkpads only:** desktop motherboards and other laptop brands lacking `/proc/acpi/ibm/fan` cannot use the daemon or `fanctl`.
- **`level 7` vs `full-speed`:** levels `0` through `7` stay under the embedded controller's speed governor, whereas `full-speed` disengages speed regulation completely and runs the fan as fast as the motor goes.

## modules

- `app.py` (`fan-control`): desktop window styled via `matugen` with async d-bus polling. shows live temperatures, mode buttons (`auto`, `curve`, `full-speed`, manual levels `0` through `7`), editable curve steps, debounced sliders, and watchdog toggles.
- `cli.py` (`fanctl`): terminal client for reading hwmon temperatures and rpm, switching ec modes, watching live values, dumping `--json`, or opening the gui (`fanctl ui`).
- `fanctl/daemon.py` (`fan-control-daemon`): root daemon polling hwmon and cpufreq sysfs sensors and writing levels to `/proc/acpi/ibm/fan`.
- `fanctl/watchdog.py`: safety fallback that forces `full-speed` and level `7` when active cpu clocks stall under thermal load.
- `default.nix`: nix package definition bundling python3, pygobject3, gtk4, and libadwaita with `wrapGAppsHook4`.

## usage

```zsh
fan-control # opens the gui
fanctl status
fanctl curve quiet # quiet, balanced, or aggressive
fanctl full
fanctl auto # hands control back to the stock ec
```
