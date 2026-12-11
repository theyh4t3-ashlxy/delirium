# install

after spending [BRAINSHELL.md](BRAINSHELL.md) complaining about `Brain_Shell` pulling dozens of runtime dependencies onto `$PATH`, here is the part where `delirium` asks you to put over 35 packages into nixos just to draw a status bar, pick wallpaper colors, and blur lockscreen images. if you insist on installing this anyway, read [BACKSTORY.md](BACKSTORY.md) first so you are not surprised when something breaks after reboot.

## before blaming the script

the dotfiles assume nixos running `quickshell` over `hyprland` (`0.57+`, because hyprland dropped `.conf` support for lua and older distro packages stuck behind upstream will choke on the compositor files). if you are on arch or fedora, install the same command binaries with your own package manager, skip `nixos-rebuild`, and wonder why you skipped `ml4w` or `caelestia` when the main readme warned you.

a couple things trip people up before `./install.zsh` even links a file:

- **thinkpad hardware checks:** `fanctl` (compiled from `pkgs/fan-control`) and `battery.py` expect thinkpad acpi controls. running `--doctor` on a desktop motherboard or another laptop brand fails looking for fan sensors that do not exist.
- **ephemeral root setups:** if you copied the `tmpfs` root setup from [BACKSTORY.md](BACKSTORY.md) and forgot to keep `~/.config`, `~/.local/share/fonts`, and `~/.local/bin` on persistent storage, every cold reboot wipes your downloaded fonts and symlinked `cli` commands so you get to reinstall your bar every morning.

## nixos base packages

drop these into `/etc/nixos/configuration.nix` or a flake module before running `./install.zsh`. without them, `--doctor` yells in red, `quickshell` refuses to launch because `qs` is missing, panel icons turn into empty boxes, and half the widgets stop working when you click clipboard or media controls.

```nix
  programs.hyprland = {
    enable = true;
    withUWSM = true; # install.zsh restarts quickshell through 'uwsm app -- qs -d'
  };
  programs.zsh.enable = true; # so chsh does not lock you out of tty1
  programs.dconf.enable = true; # gtk dark theme toggles fail without this

  environment.systemPackages = with pkgs; [
    kitty
    ptyxis # yes --doctor checks for two separate terminals
    quickshell # provides 'qs'
    matugen
    awww
    mpvpaper
    hyprpicker
    wl-clipboard
    cliphist
    imagemagick
    grim
    slurp
    wf-recorder
    wtype
    tesseract
    zbar
    brightnessctl
    playerctl
    adw-gtk3
    glib
    dconf
    libnotify
    ffmpeg
    rsync
    curl
    fontconfig

    micro # panic fallback when neovim config breaks
    neovim # mapped to ijkl navigation, sorry
    fastfetch
    eza
    zoxide
    fzf
    bat
    ripgrep
    fd
    jq
    yazi
    git
    zsh

    python3 # runs cli.py and the other helper scripts
    python3Packages.pillow # blurs lockscreen wallpapers
    ouch-rar
    gh
  ];

  fonts.packages = with pkgs; [
    nerd-fonts.jetbrains-mono
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
  ];
```

`--doctor` also looks for `fanctl` (built from `pkgs/fan-control`) and active session binaries (`Hyprland`/`uwsm` or `gnome-shell`/`gnome-control-center`). apply your generation before running the installer, or pass `--rebuild` later and let the script run `nixos-rebuild switch` itself:

```zsh
sudo nixos-rebuild switch
```

## the `--doctor` font trap

`./install.zsh` downloads google material symbols, font awesome 6 free, and `SegoeIcons.ttf` (yes, windows icon glyphs on nixos hyprland) into `~/.local/share/fonts` and runs `fc-cache -f` on its first run. running `./install.zsh --doctor` right after rebuilding nixos complains about missing fonts that the installer itself has not downloaded yet, punishing you for trying to verify dependencies in order. `--doctor` also checks for `Google Sans Flex`, which is not even packaged in `nixpkgs`, so even a clean rebuild fails that check until you hunt the font down and drop it into `~/.local/share/fonts` by hand.

## cloning and running `./install.zsh`

do not run `./install.zsh` with `sudo`. the script checks your user id on startup and quits immediately before you can turn `~/.config` into folders owned by root and break your own user session. if you already have hyprland or quickshell files you care about, run `--dry-run` first so the symlinks do not pave over them.

put the repository under `~/.local/share/dotfiles` so you do not leave another directory cluttering `$HOME`:

```zsh
mkdir -p ~/.local/share
git clone https://github.com/theyh4t3-ashlxy/delirium.git ~/.local/share/dotfiles
cd ~/.local/share/dotfiles
chmod +x install.zsh
./install.zsh
```

make sure `~/.local/bin` sits on `$PATH`, because the installer symlinks ten helper wrappers (`cli`, `wp`, `shot`, `pick`, `net`, `pwr`, `session`, `wx`, `clip`, `sync-gnome-wallpapers`) and a `qs` logger there. run `./install.zsh --help` to see all flags (`--all`, `--links`, `--gnome`, `--rebuild`, `--update`, `--doctor`, `--reload`, `--fetch-wp`, `--dry-run`, `--dots=...`). if `fzf` is on `$PATH` you get an interactive checkbox menu, and if it is missing you get bumped down to typing numbers separated by commas, which only happens if you skipped the package list above anyway.

unlike repos that tell you to pipe `curl` straight into `bash`, do not save `install.zsh` loose into `$HOME` or pipe `curl` into `zsh`. the script looks up the repo relative to where `install.zsh` sits on disk and never clones itself, so running it loose inside `$HOME` either breaks path resolution or tries symlinking your existing home folders as dotfiles. if you really want one command that clones into `~/.local/share/dotfiles` and reads prompts from `/dev/tty`, run:

```zsh
git clone https://github.com/theyh4t3-ashlxy/delirium.git ~/.local/share/dotfiles && ~/.local/share/dotfiles/install.zsh
```
