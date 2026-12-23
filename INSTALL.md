# install

this page is mostly just telling you not to install `delirium`.

yes i complained about 42 arch packages in [BRAINSHELL.md](BRAINSHELL.md). but mine puts 78 entries in `environment.systemPackages` plus `hyprland` with `uwsm`, `gnome` fallback, `gpu-screen-recorder`, `trippy`, custom `sddm`, and fan-control. and `--doctor` still wants one font installed by hand.

read [README.md](README.md) and [BACKSTORY.md](BACKSTORY.md) first so you know this is my laptop config backup and not a distro installer.

## why it wont work as-is

1. host flake and thinkpad paths: [`flake.nix`](flake.nix) exports `nixosConfigurations.lost` (`x86_64-linux` on `nixos-unstable`) wired to my btrfs layout in [`nixos/hardware-configuration.nix`](nixos/hardware-configuration.nix), `lanzaboote` keys in `/var/lib/sbctl`, a `4G` `tmpfs` `/`, and `antigravity-nix`, and `fan-control` plus `quickshell/scripts/battery.py` read `/proc/acpi/ibm/fan` at runtime so they fail on non-thinkpads
2. monitors: [`hypr/monitors.lua`](hypr/monitors.lua) pins `eDP-1` and `HDMI-A-1` (`auto-left`), so run `hyprctl monitors` and change that file
3. hyprland `0.57+` lua config: upstream moved off `.conf` to lua (`hypr/hyprland.lua`), which older hyprland builds wont load
4. `tmpfs` root: if you copy `tmpfs` `/` without keeping `/home`, `/nix`, `/persist`, and `/var/log` mounted on disk then rebooting wipes everything

## how nixos builds this

my system config lives in this repo ([`nixos/README.md`](nixos/README.md)) and builds from [`flake.nix`](flake.nix). old docs mentioned copying into `/etc/nixos/configuration.nix`, but that doesnt apply anymore.

```zsh
git clone https://github.com/theyh4t3-ashlxy/delirium.git ~/.local/share/dotfiles
cd ~/.local/share/dotfiles
sudo nixos-rebuild switch --flake .#lost
```

dont run that straight onto another machine without replacing [`nixos/hardware-configuration.nix`](nixos/hardware-configuration.nix). the `UUID`s, swap device, and `lanzaboote` `/var/lib/sbctl` keys are mine. rebuilding someone else's `tmpfs` `/` + `lanzaboote` setup can keep it from booting.

on arch or fedora install these binaries yourself:

```text
quickshell matugen awww mpvpaper kitty ptyxis hyprpicker wl-clipboard cliphist
grim slurp wf-recorder wtype tesseract zbar brightnessctl playerctl imagemagick
python3 pillow fastfetch neovim yazi zsh fzf eza zoxide bat ripgrep fd jq btop
```

two quirks in [`nixos/configuration.nix`](nixos/configuration.nix):

- `pkgs/delirium-sddm` runs sddm on wayland with `kwin` (`services.displayManager.sddm.wayland.compositor = "kwin"`) because `weston` broke cursor rendering and i2c touch on cold boot. [`sddm_sync.py`](quickshell/scripts/sddm_sync.py) copies theme and wallpaper state into `/var/lib/delirium-sddm` via `systemd.tmpfiles.rules` + `impermanence`.
- root gets a read-only copy of [`zsh/`](zsh/README.md) from `/nix/store` via `system.activationScripts.rootZsh`. which keeps `sudo` from sourcing writable files in `/home`.

## `--doctor` fonts

[`nixos/configuration.nix`](nixos/configuration.nix) only installs `nerd-fonts.jetbrains-mono`, `noto-fonts`, `noto-fonts-cjk-sans`, and `noto-fonts-color-emoji`, not the icon fonts.

on a normal run `./install.zsh` downloads `MaterialSymbolsRounded.ttf`, `MaterialSymbolsOutlined.ttf`, `MaterialSymbolsSharp.ttf`, `FontAwesome6Free-Solid.ttf`, `FontAwesome6Free-Regular.ttf`, and `SegoeIcons.ttf` into `~/.local/share/fonts` and runs `fc-cache -f`. so running `--doctor` before that flags all six in red. `Google Sans Flex` isnt in `nixpkgs` either. so that prints a yellow warning until you drop it in `~/.local/share/fonts` yourself.

## running `./install.zsh`

dont run `./install.zsh` with `sudo` because it checks uid and exits so you dont `chown root` half of `~/.config`.

clone into `~/.local/share/dotfiles`, not `$HOME`, and dont pipe `curl` into `zsh` because it resolves paths from its own folder and blocks stdin streaming.

```zsh
git clone https://github.com/theyh4t3-ashlxy/delirium.git ~/.local/share/dotfiles
cd ~/.local/share/dotfiles
./install.zsh --dry-run
```

if `fzf` is around you get a checkbox menu, otherwise comma-separated numbers. all flags live in `./install.zsh --help`:

- `--all` (`-a`), `--custom` / `--interactive` (`-i` / `-c`), `--links` (`-l`), `--gnome` (`-g`), `--rebuild` (`-r`), `--update` (`-u`), `--doctor` / `--check`, `--reload`, `--fetch-wp`
- `--dry-run` (`-n`), `--backup` / `--no-backup`, `--dots=d1,d2`, `--host=<name>`, `--no-theme`, `--no-reload`, `--icons=auto|nerd|ascii` (`--ascii`, `--nerd`), `--set KEY=VALUE` (`NO_NERD_FONT=1`, `NO_COLOR=1`)

keep `~/.local/bin` on `$PATH`. eleven scripts get linked there (`cli`, `wp`, `shot`, `pick`, `net`, `pwr`, `session`, `wx`, `clip`, `settings`, `sync-gnome-wallpapers`), and it writes a `qs` wrapper (plus a `quickshell` symlink) that sets `TZDIR` and silences qt/dbus warnings in `$XDG_RUNTIME_DIR/quickshell`.
