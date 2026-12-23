# delirium

do not install this.

if you actually need your laptop to boot cleanly for school or work tomorrow, close this tab right now and go install [ml4w](https://github.com/mylinuxforwork/dotfiles), [caelestia](https://github.com/caelestia-dots/caelestia), [HyDE](https://github.com/HyDE-Project/HyDE), or [Brain_Shell](BRAINSHELL.md). this repo is my personal nixos dotfiles dump that gets edited at 3 am by local agents that break qml anchors, write files nothing imports, and tell me "everything builds cleanly" right before hyprland drops me back onto `tty1`.

there is zero reason for another human being to install this whole desktop. the entire point of publishing it is offsite backup so wiping root on reboot does not delete months of config work, plus a warning label so people see what a terminal addict + two unchaperoned language models end up building.

## preview

recorded approximately four seconds before something panicked and exited to `tty1`. if github refuses to stream the mp4 or your codec breaks, move along, there is only a status bar and kitty in it anyway.

<div align="center">
  <video src="https://github.com/user-attachments/assets/bbc2284c-7273-48a3-8108-871a036a0b3f" controls="controls" style="max-width: 100%; height: auto;">
  </video>
</div>

## why you should install literally anything else

most dotfiles readmes try to sell you on why their rice is cleaner and faster than everyone else's. this one puts 78 entries into `environment.systemPackages` (including `fanControlPkg`, `deliriumSddmPkg`, and `antigravity-nix`) on top of module-enabled `hyprland`, `gnome`, `trippy`, and `gpu-screen-recorder`, expects a thinkpad ec fan interface, installs `SegoeIcons.ttf` on linux, and wipes anything you forgot to persist when `/` resets on reboot. pick an actual maintained project instead:

| setup | stack | stars | typical user | why you want it over delirium | likelihood of booting monday |
|---|---|---|---|---|---|
| **[ml4w](https://github.com/mylinuxforwork/dotfiles)** | quickshell, optional waybar, shell, css, live iso | ~5.1k | ex-windows users who want a real installer | tested releases, live iso, doesn't insult your intelligence | very high |
| **[HyDE](https://github.com/HyDE-Project/HyDE)** | waybar, rofi, `wallbash`, shell, lua, python | ~9.8k | people hopping through seventy themes before learning what a compositor does | active releases, dedicated nixos port (`hydenix`) | high |
| **[caelestia](https://github.com/caelestia-dots/caelestia)** | quickshell, typescript, python (`caelestia-cli`), lua | ~4.9k (~13.9k shell) | `r/unixporn` regulars posting a `fastfetch` screenshot and closing the lid | active maintainers, official nix flake | high |
| **[end4-pC](https://github.com/pctrade/end4-pC)** | qml fork on `illogical-impulse`, quickshell | ~4.1k | people who want lyrics overlays and graphs parked next to youtube | active fork, community preset gallery | moderate |
| **[Brain_Shell](BRAINSHELL.md)** | quickshell, hyprland lua, standalone nix flake | 403 | people who want a working shell without writing python helpers themselves | actually works after login (`dev`), see [BRAINSHELL.md](BRAINSHELL.md) | moderate |
| **delirium** | nixos flake (`impermanence` + `lanzaboote`), `quickshell`, python, hyprland lua, gnome fallback | 2 | me | you enjoy reading `coredumpctl` tracebacks at 2 am | coin flip |

> "but ashley!! if it's that cursed why is there an entire `install.zsh` wizard with `--doctor` and everything?!"

because i keep a `tmpfs` root partition that deletes everything outside `/persist` when the power goes out, and re-running manual symlinks every time i experiment gets annoying fast. also because it is funny watching `--doctor` scream in red over missing fonts and nag in yellow until you install `Google Sans Flex` by hand.

## what you are allowed to steal without feeling bad

if a standalone piece looks mildly useful (`cli.py` + `cli_lib/`, `screenshot.py`, `sddm_sync.py`, `pkgs/fan-control`, `pkgs/delirium-sddm`, `zsh/`), yoink that single folder or script and leave the rest behind. note that `pkgs/fan-control` and `quickshell/scripts/battery.py` assume `/proc/acpi/ibm/fan` and thinkpad power controls, so running them on a desktop motherboard or a gaming laptop will just fail looking for hardware interfaces that do not exist.

## if you ignored all of that anyway

read [INSTALL.md](INSTALL.md) and [BACKSTORY.md](BACKSTORY.md) before running this on bare metal unless you want to debug why half your bar turned into missing-glyph rectangles. do not blindly run the install command below on your own machine either, since everything here is wired around my specific laptop (`thinkpad_acpi`, hardcoded monitor names, `tmpfs` `/`, `lanzaboote` keys). if you actually want parts of this working, clone it somewhere harmless and have an ai agent read the repo and adapt the pieces for your hardware instead of installing mine as-is:

```zsh
git clone https://github.com/theyh4t3-ashlxy/delirium.git ~/.local/share/dotfiles && ~/.local/share/dotfiles/install.zsh
```

do not run it with `sudo` or pipe `curl` straight into `zsh` like a crypto tutorial.

## index

- **why it should not be installed (technical details):** [INSTALL.md](INSTALL.md)
- **nixos flake, `lanzaboote`, and wiping root:** [nixos/README.md](nixos/README.md)
- **how it got this way:** [BACKSTORY.md](BACKSTORY.md)
- **why i hype `Brain_Shell` while nitpicking it:** [BRAINSHELL.md](BRAINSHELL.md)
- **issues and prs:** [CONTRIBUTING.md](CONTRIBUTING.md)
- **security:** [SECURITY.md](SECURITY.md)
