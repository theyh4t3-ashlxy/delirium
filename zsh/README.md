# zsh

plain zsh compiled to `.zwc` bytecode (`core/bytecode.zsh`), because `oh-my-zsh` startup lag just to mistype `ls` felt bad.

every `.zsh` file gets symlinked into `~/.config/zsh`. [`nixos/configuration.nix`](../nixos/README.md) also mounts a read-only copy from `/nix/store` into `/root/.config/zsh` (`system.activationScripts.rootZsh`), which keeps `sudo -s` on the same prompt without letting `root` source writable files in `$HOME`.

## modules (`sources.zsh`)

- `prompt/{colors,git,mood,render,hooks}.zsh` handles git v2 state, timing, transient prompt collapse, and `_gp_mood` kaomoji/banter.
- `core/{options,completion,keys,bytecode}.zsh` handles history, `fzf-tab` / `zsh-completions`, cursor binds (`alt+s` sudo toggle, `ctrl+x e` edit line), and recursive `.zwc` builds.
- `modules/{critic,dnd,help}.zsh` has `critic` + `banter` typo feedback, `dnd` quickshell state helper, and `dots_help` cheatsheet.
- `nuke/{probe,run}.zsh` is the `fzf` process killer with live previews, multi-select, and auto-`sudo`.
- `tools/{fs,nav}.zsh` wires `zoxide`, `eza`, `bat`, `rg`, `fd`, `btop`, `yazi`, and `fzf`, and turns `c` into `cd` + listing.
- `functions/{files,sys}.zsh` packs `take`, `mkfile`, `up` / `..`, `extract`, `fif`, `fe`, `mark`/`jump`, `scratch`, `calc`, `ports`, `serve`, `nixs`, `try`, `un`, `gens`, `confirm`, `wip`, `undo`, `diffcopy`, and `nix-diff`. `up` takes a count or parent folder name, and an `accept-line` widget expands `...` or `....` dynamically.
- `aliases.zsh` wraps nixos commands (`rebuild`, `test-build`, `boot-build`, `sysup`/`nixup` committing `flake.lock` with random nix quotes) plus `cleanup` (configurable `CLEANUP_DAYS` gc wrapper). it also sets `why`/`ouch`, `please`, `fm`, `color`, `agy` fallback, and directory hashes (`~dots`, `~hypr`, `~qs`, `~nix`, `~btop`, `~mat`, `~wp`, `~conf`).
- `py/settings.py`, `settings.zsh`, and `user_prefs.conf` run my python settings tui (`settings`) + wrapper for prompt presets and editor prefs. `user_prefs.conf` stays gitignored so local changes dont dirty `git status`.
- `matugen.zsh` exports gitignored ansi palette vars for `fzf`, `zsh-syntax-highlighting`, and `NEWT_COLORS`.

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
