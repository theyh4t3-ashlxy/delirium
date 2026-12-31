# system configuration

{ config, pkgs, lib, inputs, ... }:

let
  # host-specific identity; keep inline because gitignored files break pure flake eval
  user = "ashley";
  fanControlPkg = pkgs.callPackage ../pkgs/fan-control { };
  deliriumSddmPkg = pkgs.callPackage ../pkgs/delirium-sddm { };
  gsrGnomeExtension = pkgs.runCommand "gnome-shell-extension-gpu-screen-recorder" { } ''
    mkdir -p "$out/share/gnome-shell/extensions/gpu-screen-recorder@dec05eba.com"
    cp -r ${pkgs.gpu-screen-recorder-ui}/share/gsr-ui/gnome-extension/. \
      "$out/share/gnome-shell/extensions/gpu-screen-recorder@dec05eba.com/"
  '';
  rootZshDir = ../zsh;
  # replace standard hyprland.desktop and hyprland-uwsm.desktop with one uwsm-managed Hyprland session
  hyprlandUwsmPackage = pkgs.symlinkJoin {
    name = "hyprland-${pkgs.hyprland.version}";
    inherit (pkgs.hyprland) pname version;
    paths = [ pkgs.hyprland ];
    postBuild = ''
      if [ -L "$out/share/wayland-sessions" ] || [ -e "$out/share/wayland-sessions" ]; then
        rm -rf "$out/share/wayland-sessions"
      fi
      mkdir -p "$out/share/wayland-sessions"
      cat > "$out/share/wayland-sessions/hyprland.desktop" <<EOF
      [Desktop Entry]
      Name=Hyprland
      Comment=An intelligent dynamic tiling Wayland compositor managed by UWSM
      Exec=${pkgs.uwsm}/bin/uwsm start -e -D Hyprland -F -- ${pkgs.hyprland}/bin/start-hyprland
      TryExec=${pkgs.uwsm}/bin/uwsm
      DesktopNames=Hyprland
      Type=Application
      Keywords=tiling;wayland;compositor;
      EOF
    '';
    passthru = (pkgs.hyprland.passthru or { }) // {
      providedSessions = [ "hyprland" ];
      override = { }: hyprlandUwsmPackage;
    };
  };
in
{
  imports = [
    ./hardware-configuration.nix
  ];

  # bootloader and secure boot
  boot.loader.systemd-boot.enable = lib.mkForce false;
  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";
    # lanzaboote ignores systemd-boot's generation limit; set it here so /boot does not fill up
    configurationLimit = 10;
    settings = {
      # block boot-menu cmdline edits if firmware ever drops out of enforcing secure boot
      editor = false;
    };
  };
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.timeout = 2;
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # keep firmware splash intact through early boot
  boot.plymouth = {
    enable = true;
    theme = "bgrt";
  };
  boot.initrd.kernelModules = [ "i915" ];

  # quiet boot without baking an unauthenticated root shell (boot.shell_on_fail) into a signed uki
  boot.consoleLogLevel = 0;
  boot.kernelParams = [
    "quiet"
    "splash"
    "loglevel=3"
    "rd.systemd.show_status=false"
    "rd.udev.log_level=3"
    "udev.log_priority=3"
    "8250.nr_uarts=0"
  ];

  # disable nouveau (gsp wedges runtime suspend with -22; NvGspRm=0 loses pmu firmware and kills gpu jobs)
  boot.blacklistedKernelModules = [ "nouveau" ];

  # allow userspace fan daemon to write thinkpad ec registers
  boot.extraModprobeConfig = ''
    options thinkpad_acpi fan_control=1
  '';

  # power management (disable ppd so it does not fight tlp over platform profiles)
  services.power-profiles-daemon.enable = false;

  services.tlp = {
    enable = true;
    settings = {
      # hybrid intel pstate: keep powersave governor active and steer clocks through epp
      CPU_SCALING_GOVERNOR_ON_AC = "powersave";
      CPU_SCALING_GOVERNOR_ON_BAT = "powersave";

      # avoid plain "power" epp on hybrid intel chips unless 400mhz desktop lag sounds appealing
      CPU_ENERGY_PERF_POLICY_ON_AC = "balance_performance";
      CPU_ENERGY_PERF_POLICY_ON_BAT = "balance_power";
      CPU_ENERGY_PERF_POLICY_ON_SAV = "balance_power";

      CPU_BOOST_ON_AC = 1;
      CPU_BOOST_ON_BAT = 1;
      CPU_HWP_DYNAMIC_BOOST_ON_AC = 1;
      CPU_HWP_DYNAMIC_BOOST_ON_BAT = 0;

      PLATFORM_PROFILE_ON_AC = "performance";
      PLATFORM_PROFILE_ON_BAT = "balanced";
      PLATFORM_PROFILE_ON_SAV = "low-power";

      # keep igpu ceiling unlocked on battery so wayland stays smooth
      INTEL_GPU_MIN_FREQ_ON_AC = 300;
      INTEL_GPU_MIN_FREQ_ON_BAT = 300;
      INTEL_GPU_MAX_FREQ_ON_AC = 1400;
      INTEL_GPU_MAX_FREQ_ON_BAT = 1400;
      INTEL_GPU_BOOST_FREQ_ON_AC = 1400;
      INTEL_GPU_BOOST_FREQ_ON_BAT = 1400;

      # let idle dgpu enter runtime suspend; keep usb, mei, and i2c hid controllers awake so touchpad/touchscreen respond on boot
      RUNTIME_PM_ON_AC = "auto";
      RUNTIME_PM_ON_BAT = "auto";
      RUNTIME_PM_DRIVER_DENYLIST = "amdgpu mei_me nvidia xhci_hcd intel-lpss i2c_designware_pci";

      PCIE_ASPM_ON_AC = "default";
      PCIE_ASPM_ON_BAT = "powersupersave";
      PCIE_ASPM_ON_SAV = "powersupersave";
      SOUND_POWER_SAVE_ON_AC = 1;
      SOUND_POWER_SAVE_ON_BAT = 1;

      # cap battery charge window to slow cell wear
      START_CHARGE_THRESH_BAT0 = 75;
      STOP_CHARGE_THRESH_BAT0 = 80;
    };
  };

  services.upower.enable = true;

  # userspace fan curve and throttle watchdog
  services.dbus.packages = [ fanControlPkg ];

  systemd.services.fan-control = {
    description = "Hardware fan curve and clock throttle watchdog";
    after = [ "dbus.service" ];
    wantedBy = [ "multi-user.target" ];
    unitConfig.ConditionPathExists = "/proc/acpi/ibm/fan";
    serviceConfig = {
      Type = "simple";
      ExecStart = "${fanControlPkg}/bin/fan-control-daemon";
      Restart = "always";
      RestartSec = 3;
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectHome = true;
    };
  };

  # storage maintenance and compressed swap
  services.fstrim = {
    enable = true;
    interval = "weekly";
  };
  services.btrfs.autoScrub = {
    enable = true;
    interval = "monthly";
    fileSystems = [ "/persist" ];
  };

  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 50;
    priority = 100;
  };

  # prefer fast in-ram zram compression over evicting page cache, and disable swap readahead for zram
  boot.kernel.sysctl = {
    "vm.swappiness" = 180;
    "vm.page-cluster" = 0;
    "vm.watermark_boost_factor" = 0;
    "vm.watermark_scale_factor" = 125;
    # magic sysrq bitmask for REISUB (4+16+32+64+128) without debug dumps
    "kernel.sysrq" = 244;
  };

  # networking and mac randomization
  networking = {
    hostName = "lost";
    nftables.enable = true;
    firewall.enable = true;
    networkmanager = {
      enable = true;
      wifi = {
        macAddress = "random";
        scanRandMacAddress = true;
      };
    };
  };

  # time and locale
  time.timeZone = "America/Chicago";
  i18n.defaultLocale = "en_US.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_US.UTF-8";
    LC_IDENTIFICATION = "en_US.UTF-8";
    LC_MEASUREMENT = "en_US.UTF-8";
    LC_MONETARY = "en_US.UTF-8";
    LC_NAME = "en_US.UTF-8";
    LC_NUMERIC = "en_US.UTF-8";
    LC_PAPER = "en_US.UTF-8";
    LC_TELEPHONE = "en_US.UTF-8";
    LC_TIME = "en_US.UTF-8";
  };

  # display manager and fallback desktop
  services.xserver.enable = true;
  services.displayManager = {
    defaultSession = "hyprland";
    sddm = {
      enable = true;
      theme = "delirium";
      wayland = {
        enable = true;
        # kwin + layer-shell-qt handles cursor rendering and i2c touch input cleanly on cold boot unlike weston kiosk-shell
        compositor = "kwin";
      };
      settings = {
        General = {
          GreeterEnvironment = "QT_WAYLAND_SHELL_INTEGRATION=layer-shell,QML_XHR_ALLOW_FILE_READ=1";
        };
        Theme = {
          CursorTheme = "breeze_cursors";
          CursorSize = 24;
        };
      };
    };
  };
  services.desktopManager.gnome.enable = true;

  environment.gnome.excludePackages = with pkgs; [
    baobab
    decibels
    epiphany
    geary
    gnome-calendar
    gnome-characters
    gnome-clocks
    gnome-connections
    gnome-console
    gnome-contacts
    gnome-font-viewer
    gnome-initial-setup
    gnome-logs
    gnome-maps
    gnome-music
    gnome-system-monitor
    gnome-text-editor
    gnome-tour
    gnome-user-docs
    gnome-weather
    loupe
    papers
    seahorse
    showtime
    simple-scan
    snapshot
    totem
    yelp
  ];

  services.xserver.excludePackages = [ pkgs.xterm ];
  services.xserver.xkb = {
    layout = "us";
    variant = "";
  };

  services.flatpak.enable = true;

  qt = {
    enable = true;
    platformTheme = "kde";
    style = "breeze";
  };

  programs.hyprland = {
    enable = true;
    package = hyprlandUwsmPackage;
    withUWSM = true;
  };

  # audio and bluetooth
  services.printing.enable = false;
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    wireplumber.enable = true;
  };
  hardware.bluetooth.enable = true;

  # users and privilege boundary
  # omit static video/audio groups so logind only grants device acls to the active seat
  users.mutableUsers = false;
  users.users.${user} = {
    isNormalUser = true;
    description = user;
    extraGroups = [ "networkmanager" "wheel" ];
    shell = pkgs.zsh;
    hashedPasswordFile = "/persist/etc/shadow-${user}";
  };
  users.users.root = {
    shell = pkgs.zsh;
    hashedPasswordFile = "/persist/etc/shadow-root";
  };

  # give root an immutable nix-store copy of zsh config instead of symlinking user-writable dotfiles
  system.activationScripts.rootZsh = ''
    mkdir -p /root/.config
    chmod 0700 /root/.config
    ln -sfnT ${rootZshDir} /root/.config/zsh
    cat <<'EOF' > /root/.zshrc
    export PREFS_FILE="/root/.config/zsh-prefs.conf"
    [[ -f "/root/.config/zsh/sources.zsh" ]] && source "/root/.config/zsh/sources.zsh"
    EOF
    chmod 0600 /root/.zshrc
  '';

  # cache sudo auth for 15 minutes during rebuilds instead of handing passwordless root to every user process
  security.sudo.wheelNeedsPassword = true;
  security.sudo.extraConfig = ''
    Defaults timestamp_timeout=15
  '';

  # nix settings, logs, docs, and privileged cli wrappers
  programs.zsh.enable = true;
  # enable trippy via its nixos module so cap_net_raw works without sudo
  programs.trippy.enable = true;
  nixpkgs.config.allowUnfree = true;
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nix.settings.auto-optimise-store = true;
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 3d";
  };

  services.journald.settings.Journal = {
    SystemMaxUse = "100M";
  };

  documentation.nixos.enable = false;
  documentation.doc.enable = false;

  # media capture and portals
  security.polkit.enable = true;

  programs.gpu-screen-recorder = {
    enable = true;
    ui.enable = true;
  };

  xdg.portal = {
    enable = true;
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    config = {
      common.default = [ "hyprland" "gtk" ];
      gnome.default = [ "gnome" "gtk" ];
    };
  };

  # system packages
  environment.systemPackages = with pkgs; [
    sbctl
    efibootmgr

    # desktop and wayland utilities
    kitty
    ptyxis
    git
    quickshell
    matugen
    adw-gtk3
    kdePackages.breeze-icons
    awww
    mpvpaper
    hyprpicker
    wl-clipboard
    brightnessctl
    playerctl

    # capture, clipboard, and ocr
    imagemagick
    libnotify
    cliphist
    grim
    slurp
    wf-recorder
    wtype
    tesseract
    zbar

    # editors and modern cli tools (wired into tools/fs.zsh and tools/nav.zsh)
    micro
    neovim
    fastfetch
    eza
    zoxide
    fzf
    bat
    ripgrep
    ripgrep-all
    fd
    duf
    dust
    dua
    procs
    difftastic
    delta
    atuin
    viddy
    gping
    xh
    tokei
    sd
    tealdeer
    ouch-rar
    hyperfine
    chafa
    jq
    yazi

    # scripting, sync, and system monitoring
    python3
    python3Packages.pillow
    ffmpeg
    gh
    keepassxc
    inxi
    rclone
    btop
    nvtop
    fanControlPkg
    deliriumSddmPkg

    # adb
    android-tools

    # gnome fallback extensions
    gnome-tweaks
    morewaita-icon-theme
    gnomeExtensions.user-themes
    gnomeExtensions.blur-my-shell
    gnomeExtensions.dash-to-dock
    gnomeExtensions.appindicator
    gnomeExtensions.just-perfection
    gnomeExtensions.rounded-window-corners-reborn
    gnomeExtensions.space-bar
    gnomeExtensions.caffeine
    gnomeExtensions.clipboard-indicator
    gnomeExtensions.alphabetical-app-grid
    gsrGnomeExtension

    inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.default
    inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli
  ];

  fonts.packages = with pkgs; [
    nerd-fonts.jetbrains-mono
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
  ];

  # ephemeral root persistence & world-readable greeter sync cache
  # /var/lib/flatpak is mounted directly via subvol=flatpak in hardware-configuration.nix
  systemd.tmpfiles.rules = [
    "Z /var/lib/delirium-sddm 0755 ${user} users -"
  ];
  programs.fuse.userAllowOther = true;
  environment.persistence."/persist" = {
    hideMounts = true;
    directories = [
      "/var/lib/nixos"
      "/var/lib/bluetooth"
      "/var/lib/sbctl"
      "/var/lib/upower"
      "/var/lib/systemd"
      { directory = "/var/lib/delirium-sddm"; user = user; group = "users"; mode = "0755"; }
      "/etc/NetworkManager/system-connections"
      "/etc/nixos"
    ];
    files = [
      "/etc/machine-id"
    ];
  };

  system.stateVersion = "27.05";
  system.configurationRevision = inputs.self.rev or inputs.self.dirtyRev or null;
}
