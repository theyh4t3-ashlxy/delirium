# brain_shell

people used to ask in discord why i spent half my week complaining about [`Brainitech/Brain_Shell`](https://github.com/Brainitech/Brain_Shell) while still telling newcomers to install it over my own dotfiles. i deleted my discord account completely because that site turned into a cesspool, though people still stumble onto my old handle inside `Brain_Shell`'s readme and get confused.

## the discord endorsement

if you scroll down to special thanks on `Brain_Shell`, my handle sits there calling me "menace of the discord server" who shows up, vibe codes, complains about the shell, aggressively supports it anyway, and keeps the server alive. i am good friends with the maintainer, and honestly he nailed it. after deleting discord i emailed him to move over to google chat, he agreed, dropped a single "hey there," and vanished into thin air after i replied, so that endorsement on `main` and `dev` is probably staying up as a tombstone for a discord account that no longer exists.

half of `delirium` came out of antigravity and ai studio browser tabs and `delirium` dumps 77 packages into `environment.systemPackages`, so i have zero standing to act like my setup is artisanal hand-carved systems engineering.

## what still annoys me on `dev` (`v0.2.2`)

`v0.2.2` fixed a ton compared to `main` (global `brain-shell` cli, twenty ipc targets, lua rules for hyprland `0.55+`, standalone nix flakes). a few things on `dev` still keep me glued to my own cursed setup:

- **42 official arch packages before aur:** the manual arch instructions pull 42 official packages plus aur builds like `quickshell-git` and `grimblast-git`, alongside optional power/fan daemons (`envycontrol`, `nbfc-linux`, `auto-cpufreq`). clicking the gpu mode switcher in the dashboard also fires `pkexec` and forces an automatic reboot, which gets sketchy fast if your root filesystem lives in memory.
- **a notch player and kanban board inside a bar:** `Brain_Shell` crams workspace switchers, timers, audio mixers, screen recording, clipboard history, an interactive top notch, and a whole kanban board (`dashboard-kanban` on `SUPER + Z`) into the desktop shell. cool if you want notion living inside your top panel, less cool if you just wanted a bar.
- **mutable home files inside a declarative nix flake:** `dev` ships proper nixos and home manager modules (injecting `~/.config/hypr/lua.d/brain-shell.lua`), then adds a note admitting runtime files under `~/.config/Brain_Shell/src/user_data/`, `matugen/`, and `Brain_ShellKeybinds.lua` stay mutable after launch. rolling back a nixos generation cannot scrub stale junk left sitting in `$HOME`.
- **the `dev` readme prose:** `Brain_Shell` admits up top that parts of the project used ai for planning and cleanups, and you can spot it immediately in `v0.2.2` where the feature list repeats screen capture twice in the exact same section, claims animations are "smoother than a perfectly timed parry," and drops a `YOU DIED` joke right above uninstall commands.

## why i still tell people to use it instead of delirium

> "wait ashley!! you just wrote four bullets roasting it, why are you telling me to install `Brain_Shell` over your own repo?!"

because `dev` actually turns on and works after you log in. it runs on arch and `nixos-unstable`, documents its own known issues instead of pretending nothing is broken (like lua keybinds without descriptions falling back to line numbers in the conflict checker, or identical state across monitors), and handles network/vpn, bluetooth, pipewire audio, and wallpaper theming cleanly without forcing you to read python scripts at midnight.

`delirium` does none of that reliably and literally keeps a `detect-brainshell.zsh` probe + `cli shell bs` switcher in `cli.py` for switching to `Brain_Shell` when i get tired of my own bugs. if you want a quickshell rice you can actually daily-drive, clone `Brain_Shell` (or `caelestia` / `ml4w`) and walk away from here. just remember to run `rm -rf ~/.config/Brain_Shell` if you remove it on nixos because generation rollbacks will not wipe mutable home folders.

for why `delirium` ended up on `tmpfs` nixos in the first place, see [BACKSTORY.md](BACKSTORY.md).
