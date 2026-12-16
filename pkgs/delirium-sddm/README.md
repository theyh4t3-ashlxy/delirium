# pkgs/delirium-sddm

qt 6 sddm greeter theme (`Main.qml` + `theme.conf`) built to match `quickshell`'s `LockScreen` so the login screen does not look like a 2014 kde mock-up before fading into hyprland.

## how it stays in sync without exposing `$HOME`

sddm runs outside your user session and should never read raw files out of `/home/ashley`. [`sddm_sync.py`](../../quickshell/scripts/sddm_sync.py) copies non-secret `matugen` colors, lockscreen layout/typography/quotes preferences, custom fonts, and the static wallpaper out to `/var/lib/delirium-sddm` (kept world-readable via `systemd.tmpfiles.rules` + `impermanence` in [`nixos/configuration.nix`](../../nixos/README.md)).

## files

- `default.nix`: packages `Main.qml`, `metadata.desktop`, and `theme.conf` under `$out/share/sddm/themes/delirium/`.
- `Main.qml`: qt 6 greeter stage supporting ambient orbs, texture overlays, clock/date badges, quotes, and synced palette colors.
- `theme.conf`: default theme tokens (`syncDir=/var/lib/delirium-sddm`, `Noto Sans`, `JetBrainsMono Nerd Font`) used when `/var/lib/delirium-sddm` has not been populated yet.
- `metadata.desktop`: declares `Theme-API=2.0` and `QtVersion=6`.

note that [`nixos/configuration.nix`](../../nixos/README.md) pairs this with `sddm.wayland.compositor = "kwin"` because `weston`'s kiosk-shell breaks cursor rendering and i2c touch input on cold boot.
