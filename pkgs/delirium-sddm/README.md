# pkgs/delirium-sddm

my qt 6 sddm greeter theme (`Main.qml` + `theme.conf`) matching `quickshell`'s `LockScreen`, because the default login screen looked completely out of place next to hyprland.

## keeping it synced without exposing `$HOME`

sddm runs outside my user session, so it shouldnt read files straight out of `/home/ashley`. [`sddm_sync.py`](../../quickshell/scripts/sddm_sync.py) copies non-secret `matugen` colors, lockscreen prefs, custom fonts, and the static wallpaper into `/var/lib/delirium-sddm`. `systemd.tmpfiles.rules` + `impermanence` in [`nixos/configuration.nix`](../../nixos/README.md) keep it world-readable and persisted across reboots.

## files

- `default.nix` installs `Main.qml`, `metadata.desktop`, and `theme.conf` into `$out/share/sddm/themes/delirium/`.
- `Main.qml` is the qt 6 greeter with ambient orbs, texture overlays, clock/date badges, quotes, and synced colors.
- `theme.conf` keeps fallback tokens (`syncDir=/var/lib/delirium-sddm`, `Noto Sans`, `JetBrainsMono Nerd Font`) for before `/var/lib/delirium-sddm` exists.
- `metadata.desktop` declares `Theme-API=2.0` and `QtVersion=6`.

[`nixos/configuration.nix`](../../nixos/README.md) pairs this with `sddm.wayland.compositor = "kwin"` because `weston` broke cursor rendering and i2c touch on cold boot (fun bug to discover before logging in).
