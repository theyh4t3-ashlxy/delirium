# backstory

## the hardware

none of this runs on a proper workstation. it lives on an aging intel/nvidia thinkpad where the discrete gpu sits idle on `nouveau` with no job other than turning battery charge into heat.

getting startup to behave took separate work. `lanzaboote` handles secure boot with `plymouth`, and `i915` early kms (`fastboot=1`) stays pinned inside initrd to stop the vendor splash from flickering for twelve seconds during display handoff.

`pkgs/fan-control/` exists because stock lenovo ec firmware (`dytc`) would rather let the cpu trip false `BD PROCHOT` latches and clamp all cores to `400 mhz` than spin the fan loud enough to bother an empty room. `daemon.py` and `watchdog.py` take register control away from the bios and kick `/proc/acpi/ibm/fan` back up whenever core clocks stall below `500 mhz`. if the fan bearing starts clicking, ignore it.

---

## the tooling

most of this repository is an ongoing disagreement between one person and two google tools. after google switched **jules** to read-only on november 11, 2026 ahead of its december 31 shutdown and folded that work into **antigravity**, only two paths remained:

- **`ai studio`**: where raw wayland protocol headers and broken qml bindings get pasted at 3 am until a model invents nonexistent c++ methods and insists they compile.
- **`antigravity`**: parallel local sub-agents racing across branches while the cpu sits near 98°c. one deletes array bounds, another creates state files nothing reads, and two spend an hour debating border radii.

everything visible on screen runs inside `quickshell` (`qs`) with manual qml anchors. a bad binding in a popup logs type errors into `$XDG_RUNTIME_DIR/quickshell` and leaves that widget blank until reloaded. a full `quickshell` crash removes the bar and lockscreen while `hyprland` keeps running underneath. `cli.py` replaced old shell wrappers so one standard-library python script handles reloads, layer cleanup, screenshots, network tabs, and launcher calls. `hyprland` (`0.57+`) evaluates lua configs directly, and runtime state uses flat `.conf` files instead of `.json`.

if the compositor dies on startup, check `coredumpctl`.

---

## distro sequence (`windows` -> `arch` -> `gentoo` -> `nixos`)

### windows

left windows after noticing that `Administrator` is mostly a polite label. background services eat thermals, telemetry respawns on its own, and the os refuses writes to your own disk because `SYSTEM` or `TrustedInstaller` owns the folder.

### arch and `atomic-lockfile`

people still claim arch breaks itself on `pacman -Syu`, which is almost always user error. my install worked fine until i decided at 3 am to run `npm install atomic-lockfile` from the june 2026 atomic arch campaign on bare metal with no sandbox or vm, purely to watch what it did. there were no ssh keys worth stealing, so thirty seconds later its hook scraped discord session tokens, sent them to a telegram bot, and probed for persistence. watching your own tokens leave memory live settles the question of whether you deserve a stateful system. i booted a live iso, ran `blkdiscard` across the drive, and moved on.

### five hours of gentoo

tried gentoo for around five hours. listened to the cooling fan fight through compiling `glibc`, noticed gnome packages were lagging upstream anyway, and wiped the partition table.

### nixos and a `tmpfs` root

nixos stuck because a broken rebuild rolls back at boot instead of burning an afternoon. after reading another shell repo (`brain_shell`) that nested subshells via `(setsid bash -c 'systemctl poweroff' &)` just to shut down a laptop and spammed `xargs -P 4` resizing jpegs, letting random state accumulate on `/` stopped making sense.

`/` now mounts inside a `tmpfs` ramdisk alongside `zram` and swap, booting through `lanzaboote`. powering off clears everything not bound inside a btrfs `@persist` subvolume (`/home`, `/persist`, `/var/log`). every cold start begins with a blank root filesystem.

---

## bugs and patches

see [CONTRIBUTING.md](CONTRIBUTING.md) for issue expectations and pull requests, or [SECURITY.md](SECURITY.md) if something actually leaks credentials. take whatever works on your machine (`cli.py`, bezier screen corners, `screenshot.py`, `fan-control`), keep the license intact, and skip the rest.
