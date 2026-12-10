# install

these notes cover the nixos packages, font quirks, and flags for `./install.zsh`. check [BACKSTORY.md](BACKSTORY.md) for how half of this ended up wired together, and keep in mind that nothing here guarantees a clean desktop on the first try.

## system requirements and distro quirks

the configs assume nixos running `hyprland` (`0.57+`, since older releases do not read the lua compositor files) alongside `quickshell`. if you run another linux distribution, install the equivalent packages through your own package manager and skip the nix rebuild commands below.

two hardware and layout caveats apply before touching anything:

- **thinkpad hardware checks:** `fanctl` (compiled from `pkgs/fan-control`) and `battery.py` assume thinkpad acpi interfaces. on a desktop board or another laptop brand, those checks fail looking for hardware paths that do not exist.
- **ephemeral root setups:** when running a `tmpfs` root setup where `/` clears on reboot, make sure `~/.config`, `~/.local/share/fonts`, and `~/.local/bin` live on persisted storage. otherwise rebooting wipes the symlinked commands and downloaded icon fonts.

## nixos base packages

add these to `/etc/nixos/configuration.nix` or a flake module before running `./install.zsh`. skipping them makes `./install.zsh --doctor` fail and leaves `quickshell`, icon glyphs, and clipboard or media widgets broken.

```nix
  programs.hyprland = {
    enable = true;
    withUWSM = true; # install.zsh restarts quickshell via 'uwsm app -- qs -d'
  };
  programs.zsh.enable = true;
  programs.dconf.enable = true; # gtk dark theme toggles fail without this

  environment.systemPackages = with pkgs; [
    kitty
    ptyxis # yes --doctor checks for two terminals
    quickshell # provides 'qs'
    matugen
    awww
    mpvpaper
    hyprpicker
    wl-clipboard
    cliphist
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

    micro # fallback when neovim breaks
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
    python3Packages.pillow
    unar
    gh
  ];

  fonts.packages = with pkgs; [
    nerd-fonts.jetbrains-mono
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
  ];
```

`--doctor` also checks for `fanctl` (built from `pkgs/fan-control`) and active session binaries (`Hyprland`/`uwsm` or `gnome-shell`/`gnome-control-center`). rebuild your generation first, or pass `--rebuild` when running `./install.zsh`:

```zsh
sudo nixos-rebuild switch
```

## fonts and `--doctor`

`./install.zsh` downloads google material symbols, font awesome 6 free, and `SegoeIcons.ttf` into `~/.local/share/fonts` and updates the font cache on its first run. running `--doctor` ahead of your first install pass will complain that those fonts are missing. `Google Sans Flex` also has no `nixpkgs` package, so getting `--doctor` completely green means dropping it into `~/.local/share/fonts` by hand.

## cloning and running the installer

never run `./install.zsh` with `sudo`. the script checks your user id right away and exits to avoid breaking file ownership inside `~/.config`. if you already keep hyprland or quickshell files you do not want overwritten, pass `--dry-run` first to see what gets linked.

clone into `~/.local/share/dotfiles` so `$HOME` stays uncluttered:

```zsh
mkdir -p ~/.local/share
git clone https://github.com/theyh4t3-ashlxy/delirium.git ~/.local/share/dotfiles
cd ~/.local/share/dotfiles
chmod +x install.zsh
./install.zsh
```

make sure `~/.local/bin` sits on `$PATH`, because the script links ten helper commands (`cli`, `wp`, `shot`, `pick`, `net`, `pwr`, `session`, `wx`, `clip`, `sync-gnome-wallpapers`) and a `qs` logging wrapper there. run `./install.zsh --help` to see all flags (`--all`, `--links`, `--gnome`, `--rebuild`, `--update`, `--doctor`, `--reload`, `--fetch-wp`, `--dry-run`, `--dots=...`). when `fzf` is installed it opens an interactive picker, and otherwise drops back to numbered choices separated by commas.

do not save `install.zsh` loose into `$HOME` or pipe `curl` directly into `zsh`. the script calculates its repo path from where `install.zsh` sits on disk and performs no automatic clone, so running it straight from `$HOME` or over stdin breaks relative lookups or tries symlinking neighboring home directories as dotfiles. for a single command that clones into `~/.local/share/dotfiles` and reads prompts from `/dev/tty`, run:

```zsh
git clone https://github.com/theyh4t3-ashlxy/delirium.git ~/.local/share/dotfiles && ~/.local/share/dotfiles/install.zsh
```
