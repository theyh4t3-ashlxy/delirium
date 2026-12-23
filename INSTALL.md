# install

this page is mostly here to talk you out of installing `delirium`.

if you read [BRAINSHELL.md](BRAINSHELL.md) watching me nitpick another rice for pulling 42 arch packages, welcome to the part where my own repo puts 78 entries inside `environment.systemPackages`, adds `hyprland` with `uwsm`, `gnome` as a fallback session, `gpu-screen-recorder`, `trippy`, custom `sddm` + fan-control packages, and still expects you to hunt down a missing font manually before `--doctor` stops yelling at you.

if you have not read [README.md](README.md) or [BACKSTORY.md](BACKSTORY.md) yet, read those first so you understand why this repo is a personal nixos laptop setup and not a clean turnkey distro installer.

## why this will probably break on your machine

1. **hardcoded host flake and thinkpad hardware:** [`flake.nix`](flake.nix) exports `nixosConfigurations.lost` (`x86_64-linux` on `nixos-unstable`) wired to a specific btrfs partition layout in [`nixos/hardware-configuration.nix`](nixos/hardware-configuration.nix), `lanzaboote` secure boot keys in `/var/lib/sbctl`, `impermanence` on a `4G` `tmpfs` `/`, `antigravity-nix`, and a thinkpad. `fan-control` and `quickshell/scripts/battery.py` probe `/proc/acpi/ibm/fan` directly at runtime, so running them on a desktop motherboard or non-thinkpad laptop fails looking for interfaces that do not exist.
2. **hardcoded monitor layout:** [`hypr/monitors.lua`](hypr/monitors.lua) pins `eDP-1` (`1920x1200@60`) and `HDMI-A-1` (`1920x1080@60` on `auto-left`). different monitor names or high-dpi scaling will boot to weird positions until you check `hyprctl monitors`.
3. **hyprland `0.57+` lua configs:** upstream hyprland moved on to lua configuration (`hypr/hyprland.lua`). older distro packages will stare blankly at `.lua` files and refuse to load binds or window rules.
4. **ephemeral `/` footgun:** if you copy the `tmpfs` root setup from `hardware-configuration.nix` + `configuration.nix` without keeping `/home` (`subvol=home`), `/nix`, `/persist`, and `/var/log` mounted on disk, every reboot vaporizes your downloads, symlinks, and half your sanity.

## how nixos actually builds this box

older versions of this doc told you to copy a trimmed snippet into `/etc/nixos/configuration.nix` and run plain `nixos-rebuild switch`. that was stale. the real system config lives inside this repo ([`nixos/README.md`](nixos/README.md)) and builds directly from [`flake.nix`](flake.nix):

```zsh
git clone https://github.com/theyh4t3-ashlxy/delirium.git ~/.local/share/dotfiles
cd ~/.local/share/dotfiles
sudo nixos-rebuild switch --flake .#lost
```

do **not** run that verbatim on an unconfigured box without replacing [`nixos/hardware-configuration.nix`](nixos/hardware-configuration.nix) (`UUID`s, swap device, and `lanzaboote` `/var/lib/sbctl` keys belong to my drive and secure boot enrollment, and blindly rebuilding someone else's root `tmpfs` + `lanzaboote` config can leave your machine unbootable). if you are on arch or fedora instead, install the matching runtime binaries (`quickshell`, `matugen`, `awww`, `mpvpaper`, `kitty`, `ptyxis`, `hyprpicker`, `wl-clipboard`, `cliphist`, `grim`, `slurp`, `wf-recorder`, `wtype`, `tesseract`, `zbar`, `brightnessctl`, `playerctl`, `imagemagick`, `python3` + `pillow`, `fastfetch`, `neovim`, `yazi`, `zsh`, `fzf`, `eza`, `zoxide`, `bat`, `ripgrep`, `fd`, `jq`, `btop`) with your own package manager and wonder why you ignored `ml4w`.

note two stupid quirks inside [`nixos/configuration.nix`](nixos/configuration.nix) that bite people who skim it:

- `pkgs/delirium-sddm` runs SDDM on Wayland using `kwin` (`services.displayManager.sddm.wayland.compositor = "kwin"`) because `weston`'s kiosk-shell breaks cursor rendering and i2c touch input on cold boot, and [`sddm_sync.py`](quickshell/scripts/sddm_sync.py) mirrors palette/wallpaper state into `/var/lib/delirium-sddm` via `systemd.tmpfiles.rules` + `impermanence`.
- root gets an immutable copy of [`zsh/`](zsh/README.md) symlinked directly from `/nix/store` via `system.activationScripts.rootZsh` so escalating to `root` does not load user-writable dotfiles out of `/home`.

## the `--doctor` font trap

> "but ashley!! i rebuilt nixos, ran `./install.zsh --doctor`, and it's already screaming in red about six missing fonts!!"

yep, that order trips everybody. [`nixos/configuration.nix`](nixos/configuration.nix) only declares `nerd-fonts.jetbrains-mono`, `noto-fonts`, `noto-fonts-cjk-sans`, and `noto-fonts-color-emoji`. it does not download the icon fonts `quickshell` relies on.

on its first normal run, `./install.zsh` downloads `MaterialSymbolsRounded.ttf`, `MaterialSymbolsOutlined.ttf`, `MaterialSymbolsSharp.ttf`, `FontAwesome6Free-Solid.ttf`, `FontAwesome6Free-Regular.ttf`, and `SegoeIcons.ttf` (yes, windows fluent icon glyphs on nixos hyprland, because icon font coverage matters more than pride) into `~/.local/share/fonts` and runs `fc-cache -f`. running `--doctor` *before* letting `./install.zsh` download those fonts fails its own font scan. even worse, `--doctor` also checks for `Google Sans Flex`, which is not packaged in `nixpkgs` at all, so you get a yellow warning until you track it down and drop it into `~/.local/share/fonts` yourself.

## running `./install.zsh`

do not run `./install.zsh` with `sudo`. it checks your user id immediately and exits before you can accidentally `chown root` half of `~/.config` and break your session.

clone into `~/.local/share/dotfiles` (never run it loose from `$HOME` or pipe `curl` into `zsh`, because `install.zsh` resolves config directories relative to where it sits on disk and refuses stdin streaming):

```zsh
git clone https://github.com/theyh4t3-ashlxy/delirium.git ~/.local/share/dotfiles
cd ~/.local/share/dotfiles
./install.zsh --dry-run
```

if you have `fzf` on `$PATH`, `./install.zsh` opens a checkbox menu, and without `fzf` you type numbers separated by commas. available modes and flags live in `./install.zsh --help`:

- `--all` (`-a`), `--custom` / `--interactive` (`-i` / `-c`), `--links` (`-l`), `--gnome` (`-g`), `--rebuild` (`-r`), `--update` (`-u`), `--doctor` / `--check`, `--reload`, `--fetch-wp`
- `--dry-run` (`-n`), `--backup` / `--no-backup`, `--dots=d1,d2`, `--host=<name>`, `--no-theme`, `--no-reload`, `--icons=auto|nerd|ascii` (`--ascii`, `--nerd`), `--set KEY=VALUE` (`NO_NERD_FONT=1`, `NO_COLOR=1`)

make sure `~/.local/bin` is on `$PATH`. the installer symlinks eleven scripts there (`cli`, `wp`, `shot`, `pick`, `net`, `pwr`, `session`, `wx`, `clip`, `settings`, `sync-gnome-wallpapers`) plus writes a tiny `qs` wrapper (and `quickshell` symlink) that sets `TZDIR` and silences noisy qt/dbus logs so `$XDG_RUNTIME_DIR/quickshell` does not fill up with garbage warnings.
