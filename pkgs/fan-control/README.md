# pkgs/fan-control

fan curve daemon, gtk4/libadwaita gui (`fan-control`), and cli (`fanctl`) for thinkpads exposing `/proc/acpi/ibm/fan`.

lenovo tunes stock embedded controller fan tables for quiet offices, which keeps the fan too quiet to hear and lets the chassis run hot. this package overrides the ec directly to run steeper curves or hold maximum fan speed.

it talks to `/proc/acpi/ibm/fan` over d-bus (`org.thinkpad.FanControl`), bypassing `powerprofilesctl`. it serves `quickshell/scripts/battery.py` and the `fan-control` window under `systemd.services.fan-control` in [configuration.nix](../../nixos/configuration.nix).

## modules

- `app.py` (`fan-control`): gtk4/libadwaita gui styled via `matugen` with async d-bus polling, temperature meters, mode buttons (`auto`, `curve`, `full-speed`, `manual 0-7`), editable curve steps, debounced slider control, and watchdog toggles.
- `cli.py` (`fanctl`): terminal client for reading hwmon temperatures and fan rpm, setting ec levels (`0-7`, `auto`, `full-speed`, `curve`), watching live values, printing `--json`, or opening the gui (`fanctl ui`).
- `fanctl/daemon.py` (`fan-control-daemon`): root daemon polling hwmon and cpufreq sysfs nodes and writing ec states to `/proc/acpi/ibm/fan`.
- `fanctl/watchdog.py`: watchdog that forces `full-speed` and level `7` when active cores stall under thermal load.
- `default.nix`: nix package definition bundling python3, pygobject3, gtk4, and libadwaita with `wrapGAppsHook4`.

## usage

```zsh
fan-control             # open the gtk4/libadwaita gui (or cli fan)
fanctl status           # print temp, fan rpm, and active curve
fanctl curve quiet      # switch curve (quiet, balanced, aggressive)
fanctl full             # run fan at maximum speed
fanctl auto             # return fan control to the ec
```
