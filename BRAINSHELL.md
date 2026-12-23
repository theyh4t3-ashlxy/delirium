# brain_shell

people on discord used to ask why i complained about [`Brainitech/Brain_Shell`](https://github.com/Brainitech/Brain_Shell) but still told them to install it over mine. i deleted my discord though, and my old handle is still sitting in `Brain_Shell`'s readme so people still see it.

## the special thanks line

`Brain_Shell` lists me as "menace of the discord server" who vibe codes, complains, and supports it anyway. which is fair. after deleting discord i emailed the dev about moving to google chat. he sent one "hey there" and never replied again.

anyway.

i built like half of `delirium` in antigravity and ai studio tabs. and i put 78 packages in `environment.systemPackages`. so im not pretending mine is pure hand-built either.

## things that bug me on `dev` (`v0.2.2`)

`v0.2.2` fixed a lot over `main` (`brain-shell` cli, twenty ipc targets, lua rules for hyprland `0.55+`, standalone nix flakes). but a few things still keep me here:

- 42 arch packages before aur. plus `quickshell-git`, `grimblast-git`, and optional fan daemons (`envycontrol`, `nbfc-linux`, `auto-cpufreq`). the gpu switcher runs `pkexec` and forces a reboot. which feels rough when `/` sits in ram
- a notch player and a whole kanban board inside the bar (`dashboard-kanban` on `SUPER + Z`). fine if you want that. but i just wanted a bar
- mutable home state even on nix. `dev` ships nixos and home manager modules (adding `~/.config/hypr/lua.d/brain-shell.lua`). then it notes `~/.config/Brain_Shell/src/user_data/`, `matugen/`, and `Brain_ShellKeybinds.lua` stay mutable. so rollbacks dont clear old files in `$HOME`
- the `dev` readme sounds pretty ai in places. it admits using ai up top. in `v0.2.2` screen capture gets listed twice in one section. plus a parry animation line and a `YOU DIED` joke right above uninstall

## why i still recommend it

it actually starts after you log in. works on arch and `nixos-unstable`. it lists its own known bugs too (missing lua keybind descriptions falling back to line numbers, shared state across monitors). network, vpn, bluetooth, audio, and wallpapers just work. so you arent stuck reading python files.

`delirium` doesnt do that reliably. which is why i kept `detect-brainshell.zsh` and `cli shell bs` in `cli.py` so i can switch to `Brain_Shell` when mine breaks. grab `Brain_Shell` (or `caelestia` or `ml4w`) if you want something normal. run `rm -rf ~/.config/Brain_Shell` if you remove it on nixos because rollbacks wont wipe mutable home dirs.

if you care why my `/` is `tmpfs` see [BACKSTORY.md](BACKSTORY.md).
