# backstory

nothing super deep about how this started. i didnt feel like reading docs so i just pasted errors into ai until the bar stopped breaking.

## hardware

this runs on a thinkpad. lenovo leaves stock fan curves quiet until the chassis is already warm. the boot splash also flickered before login.

i wasnt reading fifty pages of kernel docs. so i asked chat until i got `lanzaboote` signing, `bgrt` plymouth flags, and a python fan daemon under [`pkgs/fan-control/`](pkgs/fan-control/README.md). i rarely touch those files now. as long as the fan spins up under load im leaving them alone.

## why everything is python

pretty much every folder in here got touched by ai at some point. after google froze jules and moved things to antigravity i ended up with two habits:

- ai studio in the browser. i paste tracebacks when a popup breaks or hyprland rejects a lua key. then gemini eventually stops inventing qt properties that arent real (usually takes like three or four tries)
- antigravity in the editor. it runs parallel edits across folders. sometimes it drops an import or writes state nothing reads, then prints a green summary even though my lockscreen wont open

the desktop runs `quickshell` on `hyprland` `0.57+` with `uwsm` because hyprland moved off `.conf` to lua. `cli.py`, `cli_lib/`, and `_cli_ui.py` are python because bash quoting kept breaking on refactors. debugging screenshots, volume routing, and network menus is just easier in python.

my settings live in flat `.conf` files and not json. json toggles in `quickshell` needed two clicks or just never saved at all. when hyprland dies `coredumpctl` gives me the trace to paste back in.

## how `/` ended up on `tmpfs`

### windows

i left windows because even as admin i still hit `SYSTEM` and `TrustedInstaller` walls on my own machine. background telemetry also kept warming it up at idle.

### arch

yes i ran `npm install atomic-lockfile` bare metal with no vm just to see what the postinstall script did. then i rotated my passwords and wiped it.

> so that made you switch to nixos

no, i just wanted to try something else.

### gentoo

i tried gentoo next. but compiling everything still left me on `gnome 48` behind upstream. if my fan is going to stay loud all day i want current packages. so i wiped that too.

### nixos (`impermanence` + `4G` `tmpfs`)

i tried nixos once and hated stock gnome so i left. then i came back anyway. the second time i figured if im on nixos i might as well use flakes, `lanzaboote`, and `impermanence`. running it like ubuntu with extra syntax felt pointless.

`/` sits on a `4G` `tmpfs` ramdisk. which means every reboot wipes anything outside `/persist`, `/nix`, `/home`, `/var/log`, `/var/lib/flatpak`, and `/boot`. i broke boot a couple times setting it up. but now when an edit ruins `configuration.nix` i just pick the last generation.

`tmpfs` does wipe `/var` or `/etc` things when i forget to put them in `environment.persistence."/persist"` inside [`nixos/configuration.nix`](nixos/configuration.nix). then i have to figure out what vanished. still beats random junk piling up though.

## taking stuff

bugs go to [CONTRIBUTING.md](CONTRIBUTING.md) and private things go to [SECURITY.md](SECURITY.md). copy whatever helper, corner shader, or `fan-control` file you want, just keep the gpl header. i dont remember how half the regexes work anyway.
