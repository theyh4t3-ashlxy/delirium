# delirium

> [!WARNING]
> if you need this machine to work tomorrow, close this tab.
> these dotfiles stay upright by coincidence and get edited overnight by local agents that routinely break qml layouts before morning.
> install [ml4w](https://github.com/mylinuxforwork/dotfiles) or [caelestia](https://github.com/caelestia-dots/caelestia) if you expect a desktop to survive first boot.

## preview

recorded shortly before hyprland dropped a dead layer-shell surface and returned to `tty1`:

> [!NOTE]
> if github fails to stream the mp4 or your browser gives up decoding it, keep scrolling. nothing notable happens.

<div align="center">
  <video src="https://github.com/user-attachments/assets/bbc2284c-7273-48a3-8108-871a036a0b3f" controls="controls" style="max-width: 100%; height: auto;">
  </video>
</div>

---

## contents

1. [other setups vs this](#other-setups-vs-this)
2. [step 1: nixos base packages](#step-1-nixos-base-packages)
3. [step 2: installation](#step-2-installation)
4. [other files](#other-files)

---

## other setups vs this

there is no reason to clone this onto your disk. most people browsing hyprland dots are 13, finished season one of mr. robot last night, and need a transparent terminal to feel busy. the rest want a status bar that still prints the time after an update. both groups are in the wrong repository.

sorted by stability, highest to lowest (late 2026 numbers):

| setup | stack | stars | typical user | reason to pick it | stability |
|---|---|---|---|---|---|
| **[ml4w](https://github.com/mylinuxforwork/dotfiles)** | quickshell, optional waybar, shell, css, live iso | ~5.1k | people who think dotfiles should install on the first click | scripted installer, live iso, tested releases (v2.17+) | very high |
| **[HyDE](https://github.com/HyDE-Project/HyDE)** | waybar, rofi, `wallbash`, shell, lua, python | ~9.8k | arch beginners who download 70 themes before learning what wayland is | regular releases, separate nixos port (`hydenix`) | high |
| **[caelestia](https://github.com/caelestia-dots/caelestia)** | quickshell, typescript, python (`caelestia-cli`), lua | ~4.8k (~13.5k shell) | r/unixporn regulars who still use their laptop afterward | active maintainers, official nix flake | high |
| **[end4-pC](https://github.com/pctrade/end4-pC)** | qml fork on `illogical-impulse`, quickshell | ~3.9k | people who judge a desktop by how many graphs fit on screen | active fork, lyrics, community preset gallery | moderate |
| **delirium** *(this repo)* | quickshell, python, hyprland lua, nixos | irrelevant | me | none. copy a python script and close the tab | none |

### why i didn't use those

all four projects above give you working volume sliders, normal bluetooth pairing, and screenshots you do not have to crop. they assume you intend to get work done.

this repository is an offsite copy for when i wipe my drive at 4 am. if `cli.py`, the bezier screen corners, `screenshot.py`, `battery.py`, or the fan watchdog look useful, take them and leave.

---

## step 1: nixos base packages

add these to `/etc/nixos/configuration.nix` (or your flake module) before touching `./install.zsh`. skipping them makes `./install.zsh --doctor` fail in red, stops `quickshell` from starting when `qs` is absent, turns ui icons into empty boxes (`[]`), and breaks widgets wired to `wl-copy`, `hyprpicker`, or `playerctl`:

```nix
  # 1. wayland session: uwsm stops systemd and hyprland from leaving dead daemons behind
  programs.hyprland = {
    enable = true;
    withUWSM = true; # needed so install.zsh can restart quickshell via 'uwsm app -- qs -d'
  };
  programs.zsh.enable = true;   # keeps you from getting locked out of tty1 on chsh
  programs.dconf.enable = true; # needed for gtk dark-mode toggles to persist

  # 2. packages checked by './install.zsh --doctor' and helper scripts
  environment.systemPackages = with pkgs; [
    # wayland & shell runtime
    kitty                # opengl terminal
    quickshell           # qml/c++ layer-shell host ('qs')
    matugen              # wallpaper color generator
    awww                 # wallpaper daemon
    mpvpaper             # video wallpaper host
    hyprpicker           # screen color picker
    wl-clipboard         # wl-copy / wl-paste
    brightnessctl        # backlight control
    playerctl            # mpris media controls
    adw-gtk3             # gtk3 dark theme support
    glib                 # gsettings cli
    dconf                # gnome settings backend
    libnotify            # notify-send alerts
    ffmpeg               # video wallpaper frame extraction
    rsync                # flatpak gtk-3.0/4.0 sync
    curl                 # downloads icon fonts on initial setup
    fontconfig           # fc-list / fc-cache tools

    # terminal utilities
    micro                # fallback editor for people who freeze inside vi
    neovim               # configured with ijkl navigation
    fastfetch            # system info readout
    eza                  # ls replacement
    zoxide               # directory jump tool
    fzf                  # fuzzy picker
    bat                  # cat with syntax highlighting
    ripgrep              # regex search
    fd                   # file finder
    jq                   # json parser
    yazi                 # terminal file manager
    git                  # version control
    zsh                  # shell

    # python & archives
    python3                # executes cli.py, battery.py, network.py, screenshot.py, weather.py
    python3Packages.pillow # blurs lockscreen wallpapers
    unar                   # archive extractor
    gh                     # github cli
  ];

  # 3. fonts: keeps missing codepoints from showing up as empty boxes
  fonts.packages = with pkgs; [
    nerd-fonts.jetbrains-mono
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
  ];
```

apply the generation before running the installer (or pass `--rebuild` later):

```zsh
sudo nixos-rebuild switch
```

> [!NOTE]
> **icon fonts:**
> `install.zsh` downloads google material symbols, font awesome 6 free, and `SegoeIcons.ttf` into `~/.local/share/fonts`, then runs `fc-cache -f`. packaging proprietary icon fonts in nix derivations adds extra work when `fontconfig` already checks `~/.local/share/fonts` on its own. running `--doctor` ahead of your first `./install.zsh` pass will flag them as absent.

---

## step 2: installation

never execute `./install.zsh` with `sudo`. the script checks `(( EUID == 0 ))` immediately and exits before it can ruin file ownership in `~/.config`.

### standard clone

put the checkout under `~/.local/share/dotfiles` so `~` stays uncluttered:

```zsh
mkdir -p ~/.local/share
git clone https://github.com/theyh4t3-ashlxy/delirium.git ~/.local/share/dotfiles
cd ~/.local/share/dotfiles
chmod +x install.zsh
./install.zsh
```

run `./install.zsh --help` for `--doctor`, `--dry-run`, `--fetch-wp`, `--update`, and `--rebuild`. if `fzf` is on `$PATH`, you get a multi-select menu. otherwise it drops to comma-separated numbers.

### one-liner bootstrap

do not pipe `curl .../install.zsh | zsh` from `$HOME`. the installer resolves `DOTS_DIR="${0:A:h}"` from its own path and skips `git clone`. piping it inside `~` will attempt to symlink `Downloads` and `Documents` straight into `~/.config`:

```zsh
git clone https://github.com/theyh4t3-ashlxy/delirium.git ~/.local/share/dotfiles && ~/.local/share/dotfiles/install.zsh
```

interactive prompts read directly from `/dev/tty`.

---

## other files

- **bugs and pull requests:** [CONTRIBUTING.md](CONTRIBUTING.md)
- **security:** [SECURITY.md](SECURITY.md)
- **lore:** [BACKSTORY.md](BACKSTORY.md)
