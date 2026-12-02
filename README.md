# delirium

> [!WARNING]
> if you need your laptop to boot tomorrow, close this tab.
> this repository is edited overnight by local agents that break qml anchors and never read the logs.
> install [ml4w](https://github.com/mylinuxforwork/dotfiles) or [caelestia](https://github.com/caelestia-dots/caelestia) if you want a desktop that works after login.

## preview

recorded right before hyprland dropped a dead layer-shell surface and exited to `tty1`:

> [!NOTE]
> if github fails to stream the mp4 or your browser drops the codec, move on. it is a status bar and a terminal.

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

there is no reason to clone this. half the crowd searching for hyprland dotfiles are 12 years old, finished season one of mr. robot last night, and think a transparent terminal running `cmatrix` makes them an exploit developer. the other half want a panel that still displays the clock after a package update. both groups are looking at the wrong repository.

sorted by stability, highest to lowest (late 2026 numbers):

| setup | stack | stars | typical user | reason to pick it | stability |
|---|---|---|---|---|---|
| **[ml4w](https://github.com/mylinuxforwork/dotfiles)** | quickshell, optional waybar, shell, css, live iso | ~5.1k | former windows users who still double-click shell scripts | scripted installer, live iso, tested releases (v2.17+) | very high |
| **[HyDE](https://github.com/HyDE-Project/HyDE)** | waybar, rofi, `wallbash`, shell, lua, python | ~9.8k | 14-year-olds installing 70 themes on day one of arch before learning what a compositor does | regular releases, separate nixos port (`hydenix`) | high |
| **[caelestia](https://github.com/caelestia-dots/caelestia)** | quickshell, typescript, python (`caelestia-cli`), lua | ~4.8k (~13.5k shell) | r/unixporn users who post a `fastfetch` screenshot and then actually open a browser | active maintainers, official nix flake | high |
| **[end4-pC](https://github.com/pctrade/end4-pC)** | qml fork on `illogical-impulse`, quickshell | ~3.9k | anyone who needs six cpu graphs and a lyrics box open to watch youtube | active fork, lyrics, community preset gallery | moderate |
| **delirium** *(this repo)* | quickshell, python, hyprland lua, nixos | n/a | me | none. copy a python script and leave | none |

### why i didn't use those

all four setups above ship working volume sliders, functional bluetooth pairing, and screenshots you do not need to crop. they are built for people who use linux to get tasks done.

this repository exists as an offsite backup for when i wipe my drive at 4 am. if `cli.py`, the bezier screen corners, `screenshot.py`, `battery.py`, or the fan watchdog look useful, copy them and close the tab.

---

## step 1: nixos base packages

add these to `/etc/nixos/configuration.nix` (or your flake module) before touching `./install.zsh`. skipping them makes `./install.zsh --doctor` fail in red, stops `quickshell` from starting when `qs` is absent, turns ui icons into empty boxes (`[]`), and breaks widgets wired to `wl-copy`, `cliphist`, `hyprpicker`, or `playerctl`:

```nix
  # 1. wayland session: uwsm stops systemd and hyprland from leaving dead daemons behind
  programs.hyprland = {
    enable = true;
    withUWSM = true; # needed so install.zsh can restart quickshell via 'uwsm app -- qs -d'
  };
  programs.zsh.enable = true;   # prevents locking yourself out of tty1 on chsh
  programs.dconf.enable = true; # needed for gtk dark-mode toggles to persist

  # 2. packages checked by './install.zsh --doctor' and helper scripts
  environment.systemPackages = with pkgs; [
    # wayland & shell runtime
    kitty                # opengl terminal
    ptyxis               # gnome terminal checked by --doctor
    quickshell           # qml/c++ layer-shell host ('qs')
    matugen              # wallpaper color generator
    awww                 # wallpaper daemon
    mpvpaper             # video wallpaper host
    hyprpicker           # screen color picker
    wl-clipboard         # wl-copy / wl-paste
    cliphist             # clipboard history daemon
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
    micro                # fallback editor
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

`--doctor` also checks for `fanctl` (built from `pkgs/fan-control`) and active desktop binaries (`Hyprland`/`uwsm` or `gnome-shell`/`gnome-control-center`).

apply the generation before running the installer (or pass `--rebuild` to run `nixos-rebuild switch`):

```zsh
sudo nixos-rebuild switch
```

> [!NOTE]
> **fonts:**
> `install.zsh` downloads google material symbols, font awesome 6 free, and `SegoeIcons.ttf` into `~/.local/share/fonts`, then runs `fc-cache -f`. running `--doctor` ahead of your first `./install.zsh` pass will flag them as missing. `--doctor` also checks for `Google Sans Flex`, which has no standalone `nixpkgs` package and must be installed into `~/.local/share/fonts` or fetched separately.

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

make sure `~/.local/bin` is on `$PATH`. `install.zsh` links ten helper commands (`cli`, `wp`, `shot`, `pick`, `net`, `pwr`, `session`, `wx`, `clip`, `sync-gnome-wallpapers`) and a `qs` logging wrapper there.

run `./install.zsh --help` for all flags (`--all`, `--links`, `--gnome`, `--rebuild`, `--update`, `--doctor`, `--reload`, `--fetch-wp`, `--dry-run`, `--dots=...`). if `fzf` is on `$PATH`, you get a multi-select menu. otherwise it drops to comma-separated numbers.

### single-command bootstrap

do not download `install.zsh` straight into `$HOME` and run it there, or pipe `curl .../install.zsh | zsh`. `install.zsh` resolves `DOTS_DIR="${0:A:h}"` from `$0` and performs no `git clone`, so running it out of `$HOME` or over stdin breaks path lookup or treats directories next to the script as dotfiles to symlink:

```zsh
git clone https://github.com/theyh4t3-ashlxy/delirium.git ~/.local/share/dotfiles && ~/.local/share/dotfiles/install.zsh
```

interactive prompts read directly from `/dev/tty`.

---

## other files

- **bugs and pull requests:** [CONTRIBUTING.md](CONTRIBUTING.md)
- **security:** [SECURITY.md](SECURITY.md)
- **history:** [BACKSTORY.md](BACKSTORY.md)
