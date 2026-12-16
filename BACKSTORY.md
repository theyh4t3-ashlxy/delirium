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

### arch (and `atomic-lockfile` unrelatedly)

yes, i once ran `npm install atomic-lockfile` on bare metal on my own thinkpad with zero vm or container just to watch what the postinstall script would do, rotated my passwords, and wiped that install. contrary to how people read that story, malware paranoia is not why i moved to nixos. i left arch simply because i wanted to try something different and chase the "linux purist" itch.

### gentoo

tried gentoo next for the purist angle until i realized a distro that makes you compile everything from scratch and waste your machine's resources still left me stuck on `gnome 48` instead of shipping the latest gnome. if i am burning cpu and listening to the fan scream for compiles, i expect the latest packages out of it, not falling behind upstream, so i wiped it.

### nixos (`impermanence` + `4G` `tmpfs`)

tried nixos, hated stock gnome the first time around, left, and ended up coming back to nixos anyway. the second time i decided if i was going to suffer nixos i might as well use the stuff that actually makes it nixos instead of running it like spicy ubuntu, so i prompted an ai for flakes, `lanzaboote`, and an `impermanence` setup where `/` sits on a `4G` `tmpfs` ramdisk and reboots wipe anything outside `/persist`, `/nix`, `/home`, `/var/log`, `/var/lib/flatpak`, and `/boot`. it took a few prompts and a couple rescue shells to stop breaking boot, and now it also doubles as crash insurance whenever a subagent melts `configuration.nix` so i can just boot yesterday's generation instead of chrooting at 2 am.

> "but ashley!! isn't `tmpfs` annoying when you install or save something outside `/persist` and lose it on reboot?!"

yes. every time a local agent drops something new in `/var` or `/etc` and i forget to add it to `environment.persistence."/persist"` inside [`nixos/configuration.nix`](nixos/configuration.nix), cold booting deletes it cleanly and i get to figure out what disappeared. still beats waking up to four months of silent system drift.

## stealing parts cleanly

see [CONTRIBUTING.md](CONTRIBUTING.md) if you somehow found a bug worth reporting, or [SECURITY.md](SECURITY.md) for anything sensitive. copy `cli.py`, the bezier screen corners, `screenshot.py`, `sddm_sync.py`, `delirium-sddm`, or `fan-control` if any of them look useful, keep the gpl license header, and do not expect me to remember why half those regexes are written like that.
