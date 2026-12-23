# zsh

plain zsh compiled to `.zwc` bytecode (`core/bytecode.zsh`), because waiting on `oh-my-zsh` just to mistype `ls` felt embarrassing.

every `.zsh` file links into `~/.config/zsh`. [`nixos/configuration.nix`](../nixos/README.md) also mounts a read-only copy from `/nix/store` into `/root/.config/zsh` (`system.activationScripts.rootZsh`), which keeps `sudo -s` on my prompt without letting `root` source writable files in `$HOME`.

## modules (`sources.zsh`)

- `prompt/{colors,git,mood,render,hooks}.zsh`: git v2 state, command timing, transient collapse, and `_gp_mood` kaomoji reactions (yes my shell judges my exit codes).
- `core/{options,completion,keys,bytecode}.zsh`: history, `fzf-tab` / `zsh-completions`, cursor binds (`alt+s` sudo toggle, `ctrl+x e` edit line), and recursive `.zwc` builds so startup stays quick.
- `modules/{critic,dnd,help}.zsh`: `critic` + `banter` typo feedback, `dnd` quickshell state helper, and `dots_help` cheatsheet for when i forget my own aliases.
- `nuke/{probe,run}.zsh`: `fzf` process killer with live previews, multi-select, and auto-`sudo`. way faster than typing `ps aux` twice.
- `tools/{fs,nav}.zsh`: wires `zoxide`, `eza`, `bat`, `rg`, `fd`, `btop`, `yazi`, and `fzf`. also turns `c` into `cd` plus automatic listing because i got tired of typing `ls` right after.
- `functions/{files,sys}.zsh`: packs `take`, `mkfile`, `up` / `..`, `extract`, `fif`, `fe`, `mark`/`jump`, `scratch`, `calc`, `ports`, `serve`, `nixs`, `try`, `un`, `gens`, `confirm`, `wip`, `undo`, `diffcopy`, and `nix-diff`. `up` takes a count or parent folder name, and an `accept-line` widget expands `...` or `....` dynamically because hardcoded dot aliases looked dumb.
- `aliases.zsh`: wraps nixos commands (`rebuild`, `test-build`, `boot-build`, `sysup`/`nixup` committing `flake.lock` with random nix quotes) plus `cleanup` (configurable `CLEANUP_DAYS` gc wrapper). also sets `why`/`ouch`, `please`, `fm`, `color`, `agy` fallback, and directory hashes (`~dots`, `~hypr`, `~qs`, `~nix`, `~btop`, `~mat`, `~wp`, `~conf`).
- `py/settings.py`, `settings.zsh`, and `user_prefs.conf`: my python settings tui (`settings`) and wrapper for prompt presets and editor prefs. `user_prefs.conf` stays gitignored so local changes dont dirty `git status`.
- `matugen.zsh`: gitignored ansi palette vars for `fzf`, `zsh-syntax-highlighting`, and `NEWT_COLORS` (i dont want generated hex diffs in git).

## commands i actually remember

```zsh
sysup              # nix flake update + nixos-rebuild switch --flake .#lost + commit lockfile + push
sysup "message"    # skip the randomized nixos quote array
nixup              # alias for sysup

rebuild            # sudo nixos-rebuild switch --flake ~/.local/share/dotfiles#lost
test-build         # volatile test generation (skipped on boot menu)
boot-build         # activate on next reboot
cleanup            # purge nix generations older than saved CLEANUP_DAYS (prompts on first run)
cleanup 14d        # one-off override (or 'none' for -d; add --save to persist, --dry-run to preview)
cleanup --settings # reopen picker to change & save default retention days
gens               # list nixos generations (alias nix-gens also runs nixos-rebuild list-generations)

settings           # terminal prompt and pref configurator
dots_help          # full cheatsheet
why                # translate last non-zero exit code
please             # re-run last command prefixed with sudo
nuke               # interactive process killer
dnd                # toggle quickshell do-not-disturb
```
