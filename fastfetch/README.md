# fastfetch

the specs below are fake (`ThinkPad T480`) because im not putting my actual hardware on github. i also keep `SHOW_FASTFETCH` off in `zsh/sources.zsh` unless you turn it on in `settings` (it gets old after seeing it fifty times a day).

`fastfetch/config.jsonc` is gitignored and static (i deleted `matugen/templates/fastfetch-colors.jsonc` because it wasnt doing anything). colors come from kitty ANSI slots `0` to `15`, which `pkill -USR1 kitty` reloads live. disk usage points at `/home` (`btrfs`) because `/` is a `4G` `tmpfs` ramdisk and reporting a 4gb root would look weird.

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

those eight dots just show whatever ANSI palette `kitty` has loaded right now.
