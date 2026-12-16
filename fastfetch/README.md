# fastfetch

yes, every single hardware stat in the ascii block below is fake (`ThinkPad T480`, `i3-8145U @ 4.20 GHz [69°C]`, `NVIDIA dGPU (nouveau)`, `NixOS 24.25 (Funnier than 24)`, `Linux i.for.got`, `Hyprland 8.00.85`, `zsh 6.9.420`, `1337 nix`, `104%` battery). nobody outside `r/unixporn` cares about reading real `fastfetch` screenshots anyway.

this repo actually runs on a `ThinkPad T16 Gen 1` (`NixOS 26.05`, `15.29 gib` ram, real kernel versions), and `zsh/sources.zsh` even keeps `SHOW_FASTFETCH` off by default unless you turn it on in `settings`.

the real config at `fastfetch/config.jsonc` is gitignored and generated from [`matugen/templates/fastfetch-colors.jsonc`](../matugen/templates/fastfetch-colors.jsonc) whenever `matugen` runs. module colors follow kitty ANSI registers (`0` to `15`), updated live via `pkill -USR1 kitty`, and disk usage points at `/home` (`btrfs`) because `/` sits on a `4G` `tmpfs` ramdisk. do not hand-edit `config.jsonc` unless you enjoy watching the next wallpaper roll pave right over it.

## fake screenshot

```text
          ▗▄▄▄       ▗▄▄▄▄    ▄▄▄▖             ashley@lost  •  /home/ashley/
          ▜███▙       ▜███▙  ▟███▛             ────────────────────────────────────────────
           ▜███▙       ▜███▙▟███▛              ╭─  os     · NixOS 24.25 (Funnier than 24) x86_64
            ▜███▙       ▜██████▛               │  󰌢 host   · ThinkPad T480
     ▟█████████████████▙ ▜████▛     ▟▙         │  󰌽 kernel · Linux i.for.got
    ▟███████████████████▙ ▜███▙    ▟██▙        │  󰏖 pkgs   · 1337 nix • 21 flatpak
           ▄▄▄▄▖           ▜███▙  ▟███▛        ╰─ 󰅐 uptime · 17 h, 38 m
          ▟███▛             ▜██▛ ▟███▛         ╭─ 󱂬 wm     · Hyprland 8.00.85
         ▟███▛               ▜▛ ▟███▛          │  󰞍 term   · kitty
▟███████████▛                  ▟██████████▙    ╰─ 󰞷 shell  · zsh 6.9.420
▜██████████▛                  ▟███████████▛    ╭─ 󰍛 cpu    · Intel® Core™ i3-8145U @ 4.20 GHz [69°C]
      ▟███▛ ▟▙               ▟███▛             │  󰢮 gpu    · NVIDIA dGPU (nouveau)
     ▟███▛ ▟██▙             ▟███▛              │  󰢮 gpu    · Intel Integrated Graphics
    ▟███▛  ▜███▙           ▝▀▀▀▀               │  󰘚 mem    · 9.0 GiB / 10.0 GiB   ━━━━━━━━━─ 21%
    ▜██▛    ▜███▙ ▜██████████████████▛         │  󰋊 disk   · 420.0 GiB / 1.0 TiB  ━━━━────── 41%
     ▜▛     ▟████▙ ▜████████████████▛          ╰─ 󰂄 bat    · 104%  ━━━━━━━━━━ [Discharging]
           ▟██████▙         ▜███▙
          ▟███▛▜███▙         ▜███▙                           ● ● ● ● ● ● ● ●
         ▟███▛  ▜███▙         ▜███▙
         ▝▀▀▀    ▀▀▀▀▘         ▀▀▀▘
```

the eight dots at the bottom show whichever ANSI palette `kitty` currently has loaded.
