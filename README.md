# delirium

dont install this.

if you need your laptop to work tomorrow i mean go use [ml4w](https://github.com/mylinuxforwork/dotfiles) or [caelestia](https://github.com/caelestia-dots/caelestia) or [HyDE](https://github.com/HyDE-Project/HyDE) or [Brain_Shell](BRAINSHELL.md). this is just my nixos config backup so wiping `/` on reboot doesnt delete months of things i changed.

i broke like half of it myself and ai broke the rest, but it still boots most days.

## preview

<div align="center">
  <video src="https://github.com/user-attachments/assets/bbc2284c-7273-48a3-8108-871a036a0b3f" controls="controls" style="max-width: 100%; height: auto;">
  </video>
</div>

github might not load the video. which is fine because its just a status bar and kitty.

## other setups

i have 78 packages in `environment.systemPackages` (`fanControlPkg`, `deliriumSddmPkg`, `antigravity-nix`). plus `hyprland`, `gnome`, `trippy`, and `gpu-screen-recorder`. it expects thinkpad fan controls and ships `SegoeIcons.ttf` on linux. and `/` wipes on reboot.

| setup | stack | stars | good for | why over this | boots monday |
|---|---|---|---|---|---|
| [ml4w](https://github.com/mylinuxforwork/dotfiles) | quickshell + waybar + shell + css | ~5.1k | ex-windows users | tested releases and a live iso | very high |
| [HyDE](https://github.com/HyDE-Project/HyDE) | waybar + rofi + wallbash + lua + python | ~9.8k | theme hopping | active releases and `hydenix` | high |
| [caelestia](https://github.com/caelestia-dots/caelestia) | quickshell + ts + `caelestia-cli` + lua | ~4.9k (~13.9k shell) | screenshots | active maintainers and a nix flake | high |
| [end4-pC](https://github.com/pctrade/end4-pC) | qml fork on `illogical-impulse` | ~4.1k | lyrics and graphs | active fork with presets | moderate |
| [Brain_Shell](BRAINSHELL.md) | quickshell + hyprland lua + nix flake | 403 | daily driving | actually works on `dev`, see [BRAINSHELL.md](BRAINSHELL.md) | moderate |
| delirium | nixos flake + `impermanence` + `lanzaboote` + quickshell | 2 | me | idk | maybe |

i only wrote `install.zsh` because `/` is `tmpfs` and relinking my files by hand got annoying. which is also why `--doctor` exists. it prints a yellow warning for `Google Sans Flex` and red errors for icon fonts before you install them.

## parts you can take

just take one folder and leave the rest. the stuff worth taking is `cli.py` (with `cli_lib/`), `screenshot.py`, `sddm_sync.py`, `pkgs/fan-control`, `pkgs/delirium-sddm`, and `zsh/`.

`pkgs/fan-control` and `quickshell/scripts/battery.py` read `/proc/acpi/ibm/fan`, which means on non-thinkpads they just fail.

## if you still want to run it

read [INSTALL.md](INSTALL.md) and [BACKSTORY.md](BACKSTORY.md) first. but dont run the command below blindly on your own laptop either. everything here is wired for my machine (`thinkpad_acpi`, my monitors, `tmpfs` `/`, `lanzaboote` keys). so clone it somewhere harmless and tell an ai agent to rewrite the parts for your hardware.

```zsh
git clone https://github.com/theyh4t3-ashlxy/delirium.git ~/.local/share/dotfiles && ~/.local/share/dotfiles/install.zsh
```

no `sudo` and no `curl | zsh`.

## index

- [INSTALL.md](INSTALL.md)
- [nixos/README.md](nixos/README.md)
- [BACKSTORY.md](BACKSTORY.md)
- [BRAINSHELL.md](BRAINSHELL.md)
- [CONTRIBUTING.md](CONTRIBUTING.md)
- [SECURITY.md](SECURITY.md)
