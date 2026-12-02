# backstory

## the hardware

this runs on an older intel/nvidia thinkpad. the discrete gpu sits idle on `nouveau`, drawing power and rendering nothing.

boot required separate fixes. `lanzaboote` handles secure boot with `plymouth`, and `i915` early kms (`fastboot=1`) stays in initrd to stop the vendor splash from flickering for twelve seconds before display handoff.

`pkgs/fan-control/` exists because stock lenovo ec firmware keeps the fan silent enough for a quiet office, leaving the laptop hot under load. `daemon.py` and `watchdog.py` take direct control of `/proc/acpi/ibm/fan` so the cooler spins hard enough to hear and move air.

---

## the tooling

most of this tree was written by automated tools that do not verify their own output. after google switched **jules** to read-only on november 11, 2026 ahead of its december 31 shutdown and folded that work into **antigravity**, two paths remained:

- **`ai studio`**: raw wayland protocol headers and broken qml bindings get pasted in until the model invents nonexistent c++ methods and tries to compile them.
- **`antigravity`**: parallel local sub-agents editing separate branches while the cpu sits near 98°c. one removes array bounds, another writes state files nothing reads, and two rewrite the same border radius back and forth for an hour.

the desktop layer runs inside `quickshell` (`qs`) with manual qml anchors. a bad binding in a popup logs type errors to `$XDG_RUNTIME_DIR/quickshell` and leaves that widget blank until reloaded. a full `quickshell` crash drops the bar and lockscreen while `hyprland` keeps running underneath. `cli.py` replaced older shell scripts so one standard-library python file handles reloads, layer cleanup, screenshots, network tabs, and launcher calls. `hyprland` (`0.57+`) reads lua configs directly, and runtime state uses flat `.conf` files and no `.json`.

if the compositor exits on startup, run `coredumpctl`.

---

## distro sequence (`windows` -> `arch` -> `gentoo` -> `nixos`)

### windows

left windows because the `Administrator` account does not own the filesystem. `SYSTEM` and `TrustedInstaller` deny writes to your own directories while background telemetry services restart themselves and heat up the chassis.

### arch and `atomic-lockfile`

most claims that arch breaks itself on `pacman -Syu` are user error. my install ran fine until i executed `npm install atomic-lockfile` from the june 2026 atomic arch campaign on bare metal with no vm or sandbox just to observe the payload. there were no ssh keys on disk, so its `preinstall` hook ran the bundled binary, scraped discord tokens, uploaded them to `temp.sh` with tor c2, and attempted systemd persistence. watching live credentials leave ram settled whether i should keep a stateful root partition. i booted a live iso, ran `blkdiscard` across the drive, and moved on.

### five hours of gentoo

tried gentoo for five hours. the fan ran at max speed compiling `glibc`, gnome packages were behind upstream anyway, and i cleared the partition table.

### nixos and a `tmpfs` root

nixos stayed because a broken rebuild rolls back at boot and never burns three hours on manual repairs. after reading another shell repo (`brain_shell`) that nested subshells via `(setsid bash -c 'systemctl poweroff' &)` just to power off a laptop and spawned `xargs -P 4` to resize jpegs, maintaining mutable state on `/` stopped making sense.

`/` mounts inside a `tmpfs` ramdisk alongside `zram` and swap, booting through `lanzaboote`. powering off erases everything not bound to a btrfs `@persist` subvolume (`/home`, `/persist`, `/var/log`). every cold boot starts from an empty root filesystem.

---

## bugs and patches

see [CONTRIBUTING.md](CONTRIBUTING.md) for issue expectations and pull requests, or [SECURITY.md](SECURITY.md) for security reports. copy whatever works on your machine (`cli.py`, bezier screen corners, `screenshot.py`, `fan-control`), keep the license intact, and leave the rest alone.
