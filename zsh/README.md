# zsh

plain zsh 5.9.3 compiled to `.zwc` bytecode (`core/bytecode.zsh`), because waiting on `oh-my-zsh` just to mistype `ls` felt embarrassing.

every `.zsh` file links into `~/.config/zsh`. [`nixos/configuration.nix`](../nixos/README.md) also mounts a read-only copy from `/nix/store` into `/root/.config/zsh` (`system.activationScripts.rootZsh`), which keeps `sudo -s` on my prompt without letting `root` source writable files in `$HOME`.

## modules (`sources.zsh`)

- `prompt/{colors,git,mood,render,hooks}.zsh`: 13 distinct prompt styles (`two-line` rounded segment box, `open-line` borderless left rail, `capsule` multi-pill powerline caps with ascii `[...]` fallback, `schematic` 2/3-line circuit bus, `face-prompt` side-by-side gutter that stacks on narrow terminals, `kaomoji-speech` speech bubble, `pure`, `robby`, `lambda`, `single-line`, `minimal`, `bash`, and `custom` with `{stash}`, `{vi}`, `{git_short}`, `{git_raw}`). zero-fork `.git` parsing skips `git status` outside repos, reads stash counts and `rebase`/`am`/`merge`/`cherry`/`revert`/`bisect` steps straight from `.git`, degrades `RPROMPT` (`banter` -> `time` -> `timer` -> `exit`) and single-line prompts on narrow `COLUMNS`, keeps exit/timer/timestamp in transient mode, shows `[n]` + flipped symbol only when `KEYMAP == vicmd`, and hooks via `add-zle-hook-widget` without clobbering existing widgets.
- `core/{options,completion,keys,bytecode}.zsh`: `LONG_LIST_JOBS`, `COMBINING_CHARS`, `NO_FLOW_CONTROL`, `HIST_FCNTL_LOCK`, pure-zsh `zstat` `zcompdump` freshness + `squeeze-slashes` / `complete-options` / `NO_COLOR`-aware `fzf-tab` & `zsh-completions` with `ijkl` menu nav, composed `add-zle-hook-widget` cursor/vi hooks, `alt+s` sudo toggle, `alt+h` `run-help` (plus `git`/`sudo`/`ip`/`ssh`/`docker`/`podman`/`btrfs`/`openssl` helpers), `ctrl+x e` edit line (`v` in `vicmd`), `space` `magic-space`, `ctrl+del` `kill-word`, `shift+tab` `reverse-menu-complete`, `vicmd` home/end/del, `history-substring-search` across emacs/viins/vicmd, and recursive `.zwc` builds covering `$XDG_CACHE_HOME/zsh/*.zsh`.
- `modules/{critic,dnd,help}.zsh`: `critic` + `banter` typo feedback with `always`-guarded `command_not_found_handler`, zero-fork `dnd` (`sysopen`) quickshell state helper, and `dots_help` + `help` (`\run-help` builtin fix so `help cd` stops pulling up `man cd`).
- `nuke/{probe,run}.zsh`: `fzf` process killer with live previews, multi-select, and auto-`sudo`. way faster than typing `ps aux` twice.
- `tools/{fs,nav}.zsh`: caches `zoxide init`, `atuin init`, and `fzf --zsh` into `$XDG_CACHE_HOME/zsh/init-*.zsh` (keyed on resolved binary path, atomic `sysopen` + `.zwc`), zero-fork `gnugrep` color check, pure-zsh osc 52 `copy()`, `eza`/`bat`/`rg`/`fd`/`btop`/`yazi`, and `c` (`cd` plus optional auto-`ls`).
- `functions/{files,sys}.zsh`: `take`, `mkfile`, `up` / `..`, `path`, `extract`, `fif`, `fe`, `mark`/`unmark`/`marks`/`jump`, `scratch` (`strftime`), `recent`, `calc`, `ports`, `serve`, `nixs`, `try`, `un`, `gens`, `confirm`, `safe-rm`, `safe-push`, `topcpu`, `topmem`, `wip` (`strftime`), `undo`, `diffcopy` (via `copy()`), and `nix-diff`. `up` takes a count or parent folder name, and an `accept-line` widget expands `...` or `....` with pure-zsh `..##` because hardcoded dot aliases looked dumb.
- `aliases.zsh`: wraps nixos commands (`rebuild`, `test-build`, `boot-build`, `nrun`, `sysup`/`nixup` committing `flake.lock` with random nix quotes) plus `cleanup` (pure-zsh `CLEANUP_DAYS` reader, supports `none`/`-d`). also sets `bak` (`strftime`), `why`/`ouch`, `please`, `fm`, `color`, `agy` fallback, and directory hashes (`~dots`, `~hypr`, `~qs`, `~nix`, `~btop`, `~mat`, `~wp`, `~conf`).
- `py/settings.py`, `settings.zsh`, and `user_prefs.conf`: python 3.14 settings tui (`settings`) and zero-fork wrapper for prompt styles, live previews (`NO_COLOR`-safe), custom builder tokens, saved presets, and editor prefs. `user_prefs.conf` stays gitignored so local changes dont dirty `git status`.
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

settings           # terminal prompt and pref configurator (13 styles, custom builder, presets)
dots_help          # full cheatsheet
help cd            # zsh builtin help via run-help (falls back to bat --help / man)
why                # translate last non-zero exit code
please             # re-run last command prefixed with sudo
nuke               # interactive process killer
dnd                # toggle quickshell do-not-disturb
```

## keybinds worth remembering

- `alt+s`: toggle leading `sudo`
- `alt+h`: `run-help` for command under cursor (`git`, `sudo`, `ip`, `ssh`, `docker`, `podman`, `btrfs`, `openssl` included)
- `ctrl+x e` / `vicmd v`: edit current command line in `$EDITOR`
- `space`: `magic-space` (expands `!!`, `!$`, `!*`)
- `up` / `down` (and `vicmd k/j`): `history-substring-search` (kept across live emacs/vi swaps)
- `ctrl+del` / `shift+tab`: `kill-word` / `reverse-menu-complete`
- `ijkl` in `menuselect`: home-row completion navigation (plus `vicmd` home/end/del)
