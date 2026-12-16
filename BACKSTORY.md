# backstory

if you are looking for an inspiring "clean engineering journey," read someone else's repo. half of `delirium` exists because i got lazy at 3 am and threw error logs at language models until my status bar stopped disappearing.

## hardware and boot quirks

this lives on a thinkpad (`ThinkPad T16 Gen 1`, even though [`fastfetch/README.md`](fastfetch/README.md) still pretends it is a `T480` for fun). out of the box, lenovo ships embedded controller fan curves tuned so quiet for office cubicles that the laptop stays silent while warming up your wrists under load, and the boot splash flickered before hitting the login screen.

reading fifty pages of kernel parameter docs sounded awful, so i fed symptoms into chat until it gave me `lanzaboote` secure boot signing, `bgrt` plymouth tweaks, and a python ec fan daemon under [`pkgs/fan-control/`](pkgs/fan-control/README.md). i barely touch the low-level hardware parts now. as long as the fan ramps when it gets hot and `bootctl` stops blinking on boot, i leave those files alone.

## tooling and why everything is python

almost everything in this tree was touched at some point by automated tools that rarely run what they just edited. after google froze jules and folded everything into antigravity, my setup split between two awful habits:

- **ai studio:** when a bar popup refuses to open or hyprland rejects a lua key, i paste the traceback into browser chat until gemini stops inventing nonexistent qt properties. usually takes three or four rounds before it quits lying about `QtQuick` methods.
- **antigravity:** local subagents editing different folders in parallel while chewing through quota. one subagent removes an import while another writes config state nothing reads, and both output a neat green summary swearing everything builds cleanly even when my entire lockscreen refuses to render.

the desktop itself runs `quickshell` under `hyprland` `0.57+` via `uwsm` (since upstream dropped old `.conf` configs for lua). `cli.py` and `_cli_ui.py` exist because bash string quoting kept snapping in half whenever an agent refactored a shell helper, so dumping screenshots, pipewire volume routing, reloads, network menus, and a terminal control hub into plain python turned out way easier to debug. runtime state uses flat `.conf` files instead of json because `quickshell` made json settings buggy to the point where clicking a toggle either required double-clicking it or just never saved at all. whenever the compositor actually dies, `coredumpctl` gives me the stack trace to paste straight back into chat.

## how it ended up wiping `/` on every reboot

### windows

left windows because even a supposed administrator hits `SYSTEM` and `TrustedInstaller` permission walls on its own box while background telemetry services wake up and heat the chassis at idle.

### arch and `atomic-lockfile`

my arch install was completely fine until i intentionally ran `npm install atomic-lockfile` on bare metal on my own thinkpad with zero vm or container just to watch what the malware did. i did not run it with `sudo` and had no ssh keys sitting around, though the postinstall script still fired, started digging for local tokens, and tried setting up persistence. rotated my passwords, booted a live usb, wiped the disk, and realized keeping a mutable stateful `/` partition forever was dumb.

### gentoo

tried gentoo until i realized a distro that makes you compile everything from scratch and waste your machine's resources still left me stuck on `gnome 48` instead of shipping the latest gnome. if i am burning cpu and listening to the fan scream for compiles, i expect the latest packages out of it, not falling behind upstream, so i wiped it.

### nixos (`impermanence` + `4G` `tmpfs`)

nixos stuck because when a subagent melts `/etc/nixos` or `configuration.nix`, rebooting lets me pick yesterday's generation from the boot menu instead of chrooting out of a live iso at 2 am. after watching other quickshell rices spray random state folders all over `$HOME` and `~/.config`, i asked for an `impermanence` setup where `/` sits on a `4G` `tmpfs` ramdisk and reboots wipe anything outside `/persist`, `/nix`, `/home`, `/var/log`, `/var/lib/flatpak`, and `/boot`.

> "but ashley!! isn't `tmpfs` annoying when you install or save something outside `/persist` and lose it on reboot?!"

yes. every time a local agent drops something new in `/var` or `/etc` and i forget to add it to `environment.persistence."/persist"` inside [`nixos/configuration.nix`](nixos/configuration.nix), cold booting deletes it cleanly and i get to figure out what disappeared. still beats waking up to four months of silent system drift.

## stealing parts cleanly

see [CONTRIBUTING.md](CONTRIBUTING.md) if you somehow found a bug worth reporting, or [SECURITY.md](SECURITY.md) for anything sensitive. copy `cli.py`, the bezier screen corners, `screenshot.py`, `sddm_sync.py`, `delirium-sddm`, or `fan-control` if any of them look useful, keep the gpl license header, and do not expect me to remember why half those regexes are written like that.
