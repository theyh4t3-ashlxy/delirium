# nixos

my system config for `lost` on `nixos-unstable`. mostly here so `/etc/nixos` isnt just sitting around unmanaged until i forget what i changed.

dont run `nixos-rebuild switch --flake .#lost` on your own laptop unless you replace [`hardware-configuration.nix`](hardware-configuration.nix) first. it mounts my nvme by `UUID` and boots `/` on a `4G` `tmpfs` ramdisk and expects my `lanzaboote` keys in `/var/lib/sbctl`, which will probably ruin your evening.

## what `configuration.nix` actually does

- `lanzaboote` and `plymouth`: i turned `systemd-boot` off and put `lanzaboote` in charge (`configurationLimit = 10`, boot menu `editor = false`) with `linuxPackages_latest`, `bgrt` plymouth splash, and `boot.consoleLogLevel = 0`. also sets `thinkpad_acpi fan_control=1`, blacklists `nouveau` so my dgpu stays suspended instead of spamming runtime errors, and sets `kernel.sysrq = 244` so i have reisub when something locks up.
- `impermanence`: `/` is a `4G` `tmpfs` ramdisk, which means anything i forget to persist dies on reboot. `/persist`, `/nix`, `/home`, `/var/lib/flatpak`, and `/var/log` live on `btrfs` subvolumes (`compress=zstd:3`). `/persist` holds `/var/lib/nixos`, `/var/lib/bluetooth`, `/var/lib/sbctl`, `/var/lib/upower`, `/var/lib/systemd`, `/var/lib/delirium-sddm`, `/etc/NetworkManager/system-connections`, and `/etc/machine-id`.
- power and thermals: i disabled `power-profiles-daemon` because it kept fighting `tlp` (`75%` start, `80%` stop charge thresholds, runtime pm leaving usb and touchpad awake). `zramSwap` is 50% `zstd` (`vm.swappiness = 180`). `systemd.services.fan-control` comes from [`pkgs/fan-control`](../pkgs/fan-control/README.md), because lenovo thinks heat is a feature.
- desktop sessions: `sddm` runs on wayland with `kwin` using my `delirium` theme from [`pkgs/delirium-sddm`](../pkgs/delirium-sddm/README.md). `hyprland` runs under `uwsm` (`hyprlandUwsmPackage`), but trimmed `gnome` with extensions (`environment.gnome.excludePackages`) stays installed as my panic backup. `flatpak`, `pipewire`, and `xdg.portal` are on.
- root zsh: `system.activationScripts.rootZsh` links `/root/.config/zsh` to a read-only `/nix/store` copy of `../zsh`. so `root` keeps my prompt without sourcing writable files out of `/home` (which would be dumb).
- packages: 79 entries in `environment.systemPackages`. includes `fanControlPkg`, `deliriumSddmPkg`, `gsrGnomeExtension`, and both `antigravity-nix` packages (`default`, `google-antigravity-cli`), plus module-enabled `hyprland`, `gnome`, `trippy`, and `gpu-screen-recorder`. `fonts.packages` installs `nerd-fonts.jetbrains-mono`, `noto-fonts`, `noto-fonts-cjk-sans`, and `noto-fonts-color-emoji`. (`obs-studio` and `joycond` got dropped in `b4b019b` because i never opened them.)
