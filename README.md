# delirium

if you need your laptop to boot tomorrow, install [ml4w](https://github.com/mylinuxforwork/dotfiles) or [caelestia](https://github.com/caelestia-dots/caelestia). this repository is edited overnight by local agents that break qml anchors and never read the logs.

## preview

recorded right before hyprland crashed back to `tty1`. if github fails to stream the mp4 or your browser drops the codec, move on. there is only a status bar and a terminal in the video anyway.

<div align="center">
  <video src="https://github.com/user-attachments/assets/bbc2284c-7273-48a3-8108-871a036a0b3f" controls="controls" style="max-width: 100%; height: auto;">
  </video>
</div>

## why you probably want another repo

if you expect audio sliders and bluetooth menus that stay working after system updates, check the table below before cloning anything. delirium exists mostly as an offsite backup so i do not lose my dotfiles when i rebuild or wipe the drive, and the full explanation for why it ended up like this is in [BACKSTORY.md](BACKSTORY.md).

| setup | stack | stars | typical user | why pick it | stability |
|---|---|---|---|---|---|
| **[ml4w](https://github.com/mylinuxforwork/dotfiles)** | quickshell, optional waybar, shell, css, live iso | ~5.1k | former windows users looking for a graphical installer | live iso, tested releases, separate welcome app | very high |
| **[HyDE](https://github.com/HyDE-Project/HyDE)** | waybar, rofi, `wallbash`, shell, lua, python | ~9.8k | people trying seventy themes before learning what a compositor does | active releases, separate nixos port (`hydenix`) | high |
| **[caelestia](https://github.com/caelestia-dots/caelestia)** | quickshell, typescript, python (`caelestia-cli`), lua | ~4.8k (~13.5k shell) | `r/unixporn` regulars who post a `fastfetch` screenshot and go back to their browser | active maintainers, official nix flake | high |
| **[end4-pC](https://github.com/pctrade/end4-pC)** | qml fork on `illogical-impulse`, quickshell | ~3.9k | people who want lyrics overlays and system graphs open next to youtube | active fork, community preset gallery | moderate |
| **delirium** | quickshell, python, hyprland lua, nixos | n/a | me | copy a script like `cli.py` and leave | none |

if `cli.py`, `screenshot.py`, `battery.py`, or `pkgs/fan-control` look useful, grab whatever file you need without cloning the whole desktop. `fanctl` and the battery script expect thinkpad hardware interfaces, so copying them onto desktop boards or other laptops will fail looking for controls that do not exist.

## install

clone into `~/.local/share/dotfiles` and run the installer without `sudo`:

```zsh
git clone https://github.com/theyh4t3-ashlxy/delirium.git ~/.local/share/dotfiles && ~/.local/share/dotfiles/install.zsh
```

full nixos packages, font quirks, `--doctor` behavior, and installer flags are in [INSTALL.md](INSTALL.md).

## other files

- **installation:** [INSTALL.md](INSTALL.md)
- **history:** [BACKSTORY.md](BACKSTORY.md)
- **bugs and pull requests:** [CONTRIBUTING.md](CONTRIBUTING.md)
- **security:** [SECURITY.md](SECURITY.md)
