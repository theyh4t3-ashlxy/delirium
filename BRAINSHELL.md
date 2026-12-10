# brain_shell

people used to ask in discord why i spent half my week picking apart [`Brainitech/Brain_Shell`](https://github.com/Brainitech/Brain_Shell) while still telling newcomers to install it. i deleted my discord account completely because the platform got too toxic to stay on, though the same question still pops up whenever someone reads `Brain_Shell`'s readme and sees my handle there.

## the discord endorsement

if you scroll down to special thanks on `Brain_Shell`, my handle sits right there calling me "menace of the discord server" who shows up, vibe codes, complains about the shell, aggressively supports it anyway, and somehow keeps the server alive. i am good friends with the maintainer, and that summary is still fair. after deleting discord, i emailed him so we could move over to google chat, he agreed, said "hey there," and never wrote back after i sent my message, so the endorsement on `main` and `dev` is probably staying up as a memorial to a discord account that does not exist anymore.

half of `delirium` was written by antigravity and ai studio inside browser tabs, and `delirium` pulls dozens of nix packages into `configuration.nix` too, so i have zero standing to pretend my own setup is minimal engineering.

## what still bugs me on `dev` (`v0.2.2`)

`v0.2.2` cleaned up a lot compared to `main`, adding a global `brain-shell` cli wrapper, twenty ipc targets, lua rules for `hyprland` `0.55+`, and standalone nix flakes. a few design choices on `dev` still explain why i keep an ephemeral root setup for myself:

- **42 official arch packages before aur dependencies:** the manual arch block still asks for 42 official packages plus aur builds like `quickshell-git` and `grimblast-git`, alongside optional power and fan tools (`envycontrol`, `nbfc-linux`, `auto-cpufreq`). clicking the gpu mode switcher in the dashboard also triggers `pkexec` and forces an automatic reboot, which gets risky if you ever mix it with an unpersisted root.
- **a notch player and kanban board inside a compositor bar:** `Brain_Shell` packs workspace switching, timers, audio mixers, screen recording, clipboard history, an interactive top notch, and a kanban board (`dashboard-kanban` on `SUPER + Z`) straight into the desktop shell. that makes sense if you are looking for a full productivity suite inside your bar, though once a bar ships project boards it stops feeling light.
- **mutable home state inside a declarative nix flake:** `dev` leans heavily on declarative nixos and home manager flake modules (injecting `~/.config/hypr/lua.d/brain-shell.lua`), then adds a note admitting runtime files in `~/.config/Brain_Shell/src/user_data/`, `matugen/`, and `Brain_ShellKeybinds.lua` stay mutable on first launch. rolling back a nixos generation does not clean out stale state sitting inside `$HOME`.
- **the `dev` readme itself:** `Brain_Shell` keeps an ai assistance notice near the top noting that parts of the project used ai for planning, cleanups, and workflows. you can still see it in `v0.2.2` where the feature list includes two separate bullets for screen capture in the exact same list, calls animations "smoother than a perfectly timed parry," and puts a `YOU DIED` joke right above the uninstall commands.

## why i still tell people to use it anyway

despite all of that, `dev` is a working setup right after login. it supports arch and nixos (`nixos-unstable`), ships `brain-shell ipc` targets, handles wallpaper theming, network and vpn toggles, bluetooth, audio mixing, and openly documents its own limitations under known issues (like lua keybinds without descriptions falling back to code line numbers in the conflict detector, or identical behavior across multiple monitors). `delirium` has none of that polish and breaks qml anchors overnight.

if you want a quickshell setup you can install without fixing python scripts and lua configs yourself, try `Brain_Shell` (or `caelestia` / `ml4w`) before touching anything here. just remember to run `rm -rf ~/.config/Brain_Shell` when uninstalling because nixos generations do not clear mutable home directories.

for how the nixos setup in `delirium` came together, read [BACKSTORY.md](BACKSTORY.md).
