# pkgs/fan-control

thinkpad fan daemon, `fanctl` cli, and gtk4/libadwaita gui talking directly to `/proc/acpi/ibm/fan` over d-bus (`org.thinkpad.FanControl`).

lenovo tunes stock embedded controller curves so timidly for quiet office floors that the fan barely moves under load until the whole chassis feels like a space heater. this replaces `powerprofilesctl` and writes straight to ec registers via `systemd.services.fan-control` in [`nixos/configuration.nix`](../../nixos/README.md), feeding `quickshell/scripts/battery.py` and the `fan-control` window.

(before someone points at `fanctl/watchdog.py` yelling about `BD PROCHOT`: yes, `UnstickEngine` is in there to kick `full-speed` -> `7` if active cpu clocks ever stall thermally, though the whole reason i wrote the package was loud airflow on demand, not an unbootable brick.)

## why it fails on your machine

- **thinkpads only:** no `/proc/acpi/ibm/fan`, no fan daemon. `systemd` literally skips the service with `ConditionPathExists = "/proc/acpi/ibm/fan"`.
- **needs `thinkpad_acpi fan_control=1`:** the linux kernel locks ec fan writes by default, so without `options thinkpad_acpi fan_control=1` in modprobe/kernel args even running as root throws invalid argument errors.
- **`level 7` vs `full-speed`:** `0` to `7` stay inside the embedded controller governor, whereas `full-speed` takes the leash off completely and spins the blade as fast as physics lets it.

## files

- `default.nix`: nix package bundling python3, `pygobject3`, `gtk4`, and `libadwaita` (`pyproject = false`, wrapping only the gtk gui with `wrapGAppsHook4` so `fanctl` stays fast).
- `app.py` (`fan-control`): gtk4/libadwaita gui styled by `matugen`, polling temperatures/rpm over async d-bus with editable curve steps, sliders, and watchdog toggles.
- `cli.py` (`fanctl`): lightweight cli using a `busctl` proxy (avoiding ~150ms of `PyGObject` startup lag on terminal calls) to inspect thermals, swap curves, dump `--json`, or open `fanctl ui`.
- `daemon.py` & `fanctl/daemon.py` (`fan-control-daemon`): root daemon polling `hwmon` + `cpufreq` sysfs and writing levels to `/proc/acpi/ibm/fan`.
- `fanctl/watchdog.py`: `UnstickEngine` safety kick that slams `full-speed` if clocks stall under heat.

## commands

```zsh
fan-control           # open the gtk4 ui
fanctl status         # print live temps, rpm, and mode
fanctl curve quiet    # quiet, balanced, or aggressive
fanctl full           # uncap fan speed
fanctl auto           # hand control back to thinkpad stock ec
```
