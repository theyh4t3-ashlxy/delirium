# zsh

frameworkless zsh compiled down to `.zwc` bytecode (`core/bytecode.zsh`) because waiting half a second on `oh-my-zsh` plugin wrappers just to mistype `ls` feels embarrassing.

every `.zsh` file here gets linked into `~/.config/zsh`, and [`nixos/configuration.nix`](../nixos/README.md) also mounts a read-only copy straight from `/nix/store` into `/root/.config/zsh` (`system.activationScripts.rootZsh`) so escalating with `sudo -s` keeps the same prompt without letting `root` source user-writable files in `$HOME`.

## modules (`sources.zsh`)

- `prompt/{colors,git,mood,render,hooks}.zsh`: git v2 state, command timing, transient prompt collapse, and `_gp_mood` kaomoji/banter reactions.
- `core/{options,completion,keys,bytecode}.zsh`: history, `fzf-tab` / `zsh-completions`, cursor bindings (`alt+s` sudo prefix toggle, `ctrl+x e` edit line), and recursive `.zwc` compilation.
- `modules/{critic,dnd,help}.zsh`: `critic` + `banter` command typo feedback and session check-ins, `dnd` quickshell state helper, and `dots_help` cheatsheet.
- `nuke/{probe,run}.zsh`: `fzf` process sniper with live previews and multi-select kill + auto-`sudo` escalation.
- `tools/{fs,nav}.zsh`: wires `zoxide`, `eza`, `bat`, `rg`, `fd`, `btop`, `yazi`, and `fzf`, and turns `c` into `cd` + automatic listing.
- `functions/{files,sys}.zsh`: `take`, `mkfile`, `up` / `..` (accepts a level count or ancestor folder name, paired with an `accept-line` widget that rewrites `...`, `....`, or any dot chain dynamically without alias spam), `extract`, `fif`, `fe`, `mark`/`jump`, `scratch`, `calc`, `ports`, `serve`, `nixs`, `try`, `un`, `gens`, `confirm`, `wip`, `undo`, `diffcopy`, and `nix-diff`.
- `aliases.zsh`: nixos rebuild wrappers (`rebuild`, `test-build`, `boot-build`, `sysup`/`nixup` committing `flake.lock` with randomized nix quotes), `cleanup` (`7d` gc wrapper), `why`/`ouch`, `please`, `fm`, `color`, `agy` fallback, and directory hashes (`~dots`, `~hypr`, `~qs`, `~nix`, `~btop`, `~mat`, `~wp`, `~conf`).
- `py/settings.py`, `settings.zsh`, and `user_prefs.conf`: python settings tui (`settings`) + thin zsh wrapper for prompt presets and editor/file-manager prefs. `user_prefs.conf` stays gitignored so machine edits do not dirty `git status`.
- `matugen.zsh`: gitignored ansi palette definitions exported for `fzf`, `zsh-syntax-highlighting`, and `NEWT_COLORS`.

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
