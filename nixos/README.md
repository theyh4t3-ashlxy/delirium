# nixos

system config for host `lost` on `nixos-unstable`, kept here so nobody has to pretend `/etc/nixos` was managed cleanly by hand.

please do **not** run `nixos-rebuild switch --flake .#lost` on your own laptop without editing [`hardware-configuration.nix`](hardware-configuration.nix) and removing host-specific keys first. `hardware-configuration.nix` mounts a specific nvme disk by `UUID`, boots `/` on a `4G` `tmpfs` ramdisk, and assumes `lanzaboote` secure boot keys in `/var/lib/sbctl`.

## what `configuration.nix` actually does

- **boot and secure boot (`lanzaboote` + `plymouth`):** `systemd-boot` is forced off in favor of `lanzaboote` (`configurationLimit = 10`, boot-menu `editor = false`) with `linuxPackages_latest`, `bgrt` plymouth splash, `boot.consoleLogLevel = 0`, and `thinkpad_acpi fan_control=1`.
- **ephemeral `/` (`impermanence`):** `/` is `tmpfs` (`size=4G`). `/persist`, `/nix`, `/home`, `/var/lib/flatpak`, and `/var/log` mount from `btrfs` subvolumes (`compress=zstd:3`), while `/persist` keeps `/var/lib/nixos`, `/var/lib/bluetooth`, `/var/lib/sbctl`, `/var/lib/upower`, `/var/lib/systemd`, `/var/lib/delirium-sddm`, `/etc/NetworkManager/system-connections`, and `/etc/machine-id`.
- **power, swap, and thermals:** turns off `power-profiles-daemon` so it stops fighting `tlp` (`75%` start / `80%` stop battery thresholds, runtime pm keeping usb/touchpad controllers awake), enables 50% `zstd` `zramSwap` (`vm.swappiness = 180`), and runs `systemd.services.fan-control` from [`pkgs/fan-control`](../pkgs/fan-control/README.md).
- **desktop sessions:** runs `sddm` on wayland using `kwin` (`delirium` theme from [`pkgs/delirium-sddm`](../pkgs/delirium-sddm/README.md)), wraps `hyprland` through `uwsm` (`hyprlandUwsmPackage`), keeps trimmed `gnome` + extensions (`environment.gnome.excludePackages`) as a fallback session, enables `flatpak`, and configures `pipewire` + `xdg.portal`.
- **root zsh from `/nix/store`:** `system.activationScripts.rootZsh` symlinks `/root/.config/zsh` straight to an immutable nix store copy of `../zsh` instead of trusting symlinks back into `/home`.
- **78 packages in `environment.systemPackages`:** includes `fanControlPkg`, `deliriumSddmPkg`, and both `antigravity-nix` packages (`default`, `google-antigravity-cli`); plus module-enabled `hyprland`, `gnome`, `trippy`, and `gpu-screen-recorder`, and the four base font packages in `fonts.packages` (`nerd-fonts.jetbrains-mono`, `noto-fonts`, `noto-fonts-cjk-sans`, `noto-fonts-color-emoji`). (`obs-studio` and `joycond` were removed in `b4b019b`.)
