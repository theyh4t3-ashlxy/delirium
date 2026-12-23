# nixos

my system config for host `lost` on `nixos-unstable` so `/etc/nixos` isnt sitting unmanaged on disk.

dont run `nixos-rebuild switch --flake .#lost` on your own laptop without editing [`hardware-configuration.nix`](hardware-configuration.nix) first, because it mounts my nvme by `UUID`, puts `/` on a `4G` `tmpfs` ramdisk, and expects `lanzaboote` keys in `/var/lib/sbctl`.

## what `configuration.nix` does

- boot and secure boot (`lanzaboote` + `plymouth`). `systemd-boot` is off and `lanzaboote` runs instead (`configurationLimit = 10`, boot-menu `editor = false`) with `linuxPackages_latest`, `bgrt` plymouth splash, `boot.consoleLogLevel = 0`, `thinkpad_acpi fan_control=1`, `boot.blacklistedKernelModules = [ "nouveau" ]`, and `kernel.sysrq = 244` for reisub.
- ephemeral `/` (`impermanence`). `/` is `tmpfs` (`size=4G`). `/persist`, `/nix`, `/home`, `/var/lib/flatpak`, and `/var/log` mount from `btrfs` subvolumes (`compress=zstd:3`). `/persist` keeps `/var/lib/nixos`, `/var/lib/bluetooth`, `/var/lib/sbctl`, `/var/lib/upower`, `/var/lib/systemd`, `/var/lib/delirium-sddm`, `/etc/NetworkManager/system-connections`, and `/etc/machine-id`.
- power, swap, and thermals. i turned off `power-profiles-daemon` so it stops fighting `tlp` (`75%` start / `80%` stop charge thresholds, runtime pm keeping usb and touchpad controllers awake). `zramSwap` runs at 50% with `zstd` (`vm.swappiness = 180`), and `systemd.services.fan-control` comes from [`pkgs/fan-control`](../pkgs/fan-control/README.md).
- desktop sessions. `sddm` runs on wayland with `kwin` (`delirium` theme from [`pkgs/delirium-sddm`](../pkgs/delirium-sddm/README.md)). `hyprland` goes through `uwsm` (`hyprlandUwsmPackage`), but trimmed `gnome` + extensions (`environment.gnome.excludePackages`) stays as my backup. `flatpak`, `pipewire`, and `xdg.portal` are on.
- root zsh from `/nix/store`. `system.activationScripts.rootZsh` symlinks `/root/.config/zsh` to a read-only nix store copy of `../zsh`. which keeps `root` from loading writable files out of `/home`.
- 78 packages in `environment.systemPackages`. includes `fanControlPkg`, `deliriumSddmPkg`, and both `antigravity-nix` packages (`default`, `google-antigravity-cli`), plus module-enabled `hyprland`, `gnome`, `trippy`, and `gpu-screen-recorder`. `fonts.packages` adds `nerd-fonts.jetbrains-mono`, `noto-fonts`, `noto-fonts-cjk-sans`, and `noto-fonts-color-emoji` (`obs-studio` and `joycond` got removed in `b4b019b`).
