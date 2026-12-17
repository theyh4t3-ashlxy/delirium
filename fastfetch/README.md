# fastfetch

the hardware stats in the ascii block below are a fake `ThinkPad T480` mockup of what the layout looks like without leaking real laptop specs, and `zsh/sources.zsh` keeps `SHOW_FASTFETCH` off by default anyway unless you turn it on in `settings`.

the real config at `fastfetch/config.jsonc` is gitignored and generated from [`matugen/templates/fastfetch-colors.jsonc`](../matugen/templates/fastfetch-colors.jsonc) whenever `matugen` runs. module colors follow kitty ANSI registers (`0` to `15`), updated live via `pkill -USR1 kitty`, and disk usage points at `/home` (`btrfs`) because `/` sits on a `4G` `tmpfs` ramdisk. do not hand-edit `config.jsonc` unless you enjoy watching the next wallpaper roll pave right over it.

## fake screenshot

```text
          ▗▄▄▄       ▗▄▄▄▄    ▄▄▄▖             ashley@lost  •  /home/ashley/
          ▜███▙       ▜███▙  ▟███▛             ────────────────────────────────────────────
           ▜███▙       ▜███▙▟███▛              ╭─  os     · NixOS 26.05 x86_64
            ▜███▙       ▜██████▛               │  󰌢 host   · ThinkPad T480
     ▟█████████████████▙ ▜████▛     ▟▙         │  󰌽 kernel · Linux 6.12.11
    ▟███████████████████▙ ▜███▙    ▟██▙        │  󰏖 pkgs   · 842 nix • 12 flatpak
           ▄▄▄▄▖           ▜███▙  ▟███▛        ╰─ 󰅐 uptime · 4 h, 19 m
          ▟███▛             ▜██▛ ▟███▛         ╭─ 󱂬 wm     · Hyprland 0.57.2
         ▟███▛               ▜▛ ▟███▛          │  󰞍 term   · kitty
▟███████████▛                  ▟██████████▙    ╰─ 󰞷 shell  · zsh 5.9.2
▜██████████▛                  ▟███████████▛    ╭─ 󰍛 cpu    · Intel® Core™ i5-8350U @ 3.60 GHz [58°C]
      ▟███▛ ▟▙               ▟███▛             │  󰢮 gpu    · Intel UHD Graphics 620
     ▟███▛ ▟██▙             ▟███▛              │  󰘚 mem    · 6.2 GiB / 15.4 GiB   ━━━━────── 40%
    ▟███▛  ▜███▙           ▝▀▀▀▀               │  󰋊 disk   · 128.0 GiB / 476.9 GiB ━━──────── 27%
    ▜██▛    ▜███▙ ▜██████████████████▛         ╰─ 󰂄 bat    · 84%  ━━━━━━━━── [Discharging]
     ▜▛     ▟████▙ ▜████████████████▛
           ▟██████▙         ▜███▙
          ▟███▛▜███▙         ▜███▙                           ● ● ● ● ● ● ● ●
         ▟███▛  ▜███▙         ▜███▙
         ▝▀▀▀    ▀▀▀▀▘         ▀▀▀▘
```

the eight dots at the bottom show whichever ANSI palette `kitty` currently has loaded.
