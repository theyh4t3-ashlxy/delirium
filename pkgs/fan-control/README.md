# pkgs/fan-control

my thinkpad fan daemon, `fanctl` cli, and gtk4/libadwaita gui talking to `/proc/acpi/ibm/fan` over d-bus (`org.thinkpad.FanControl`).

lenovo's default ec fan curve waits way too long to ramp up. so this replaces `powerprofilesctl` and writes straight to ec fan levels via `systemd.services.fan-control` in [`nixos/configuration.nix`](../../nixos/README.md). `quickshell/scripts/battery.py` and the `fan-control` gui both talk to it.

(yes `UnstickEngine` sits in `fanctl/watchdog.py` to kick `full-speed` -> `7` if cpu clocks stall thermally. mostly i just wrote this so i could force louder airflow when i want.)

## why it wont work on your pc

- thinkpads only. no `/proc/acpi/ibm/fan` means `systemd` skips the unit via `ConditionPathExists = "/proc/acpi/ibm/fan"`.
- needs `thinkpad_acpi fan_control=1`. linux locks ec fan writes by default, so even root gets invalid argument errors without `options thinkpad_acpi fan_control=1`.
- `level 7` vs `full-speed`. `0` to `7` stay inside the ec governor, but `full-speed` disables the ec limit and lets the fan spin as fast as it physically can.

## files

- `default.nix` packages python3, `pygobject3`, `gtk4`, and `libadwaita` (`pyproject = false`). only the gtk gui gets wrapped with `wrapGAppsHook4`, which keeps `fanctl` from paying gtk startup lag.
- `app.py` (`fan-control`) is the gtk4/libadwaita gui styled by `matugen`. it polls temps and rpm over async d-bus with editable curves, sliders, and watchdog toggles.
- `cli.py` (`fanctl`) calls `busctl` directly (skips ~150ms of `PyGObject` startup) to check thermals, swap curves, output `--json`, or open `fanctl ui`.
- `daemon.py` & `fanctl/daemon.py` (`fan-control-daemon`) run as root. they poll `hwmon` + `cpufreq` sysfs and write levels to `/proc/acpi/ibm/fan`.
- `fanctl/watchdog.py` has `UnstickEngine` to kick `full-speed` if clocks stall under heat.

## commands

```zsh
fan-control           # open the gtk4 ui
fanctl status         # print live temps, rpm, and mode
fanctl curve quiet    # quiet, balanced, or aggressive
fanctl full           # uncap fan speed
fanctl auto           # hand control back to thinkpad stock ec
```
