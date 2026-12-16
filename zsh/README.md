# zsh

frameworkless zsh compiled to `.zwc` bytecode so interactive prompts appear instantaneously before doubt reaches your prefrontal cortex.

oh-my-zsh wastes hundreds of milliseconds parsing dead plugin wrappers so newcomers feel cushioned while waiting for a prompt. everything here runs native, compiled, and openly contemptuous of hesitant typing.

## modules

- `prompt/{colors,git,mood,render,hooks}.zsh`: reactive prompt reporting git v2 state, command timing, transient line collapse, and layout switching via `settings`.
- `core/{options,completion,keys,bytecode}.zsh`: history, completion styles (`zsh-completions` + `fzf-tab` hooks), vi/emacs cursor bindings, and recursive `.zwc` compilation.
- `modules/{critic,dnd,help}.zsh`: unified `critic` + `banter` typo/exit feedback and prompt check-ins, `dnd` quickshell state helper, and `dots_help` cheatsheet.
- `nuke/{probe,run}.zsh`: `fzf` process termination selector using live previews, multi-select marking, and batched `sudo` signal escalation.
- `tools/{fs,nav}.zsh`: integrates `zoxide`, `eza`, `bat`, `rg`, `fd`, `btop`, `yazi`, and `fzf`. redefines `c` to replace `cd` with immediate directory listing.
- `functions/{files,sys}.zsh`: archive extraction (`extract`), socket auditing (`ports`, `serve`), `calc`, `take`, `fif`, `fe`, bookmarks (`mark`/`jump`), and `nixs`/`nix-diff`.
- `aliases.zsh`: full-flake rebuild pipeline (`sysup` / `nixup`), generation purge (`cleanup`), interactive file guardrails (`rm -I`, `cp -iv`, `mv -iv`), `why`, `please`, and named hashes (`~qs`, `~hypr`, `~nix`).
- `py/settings.py`, `settings.zsh` & `user_prefs.conf`: python settings engine + thin zero-fork zsh wrapper for prompt layouts, custom builder, presets, and config editors. `user_prefs.conf` stays gitignored so machine changes never pollute `git status`.
- `matugen.zsh`: exports runtime wallpaper colors into `fzf`, `zsh-syntax-highlighting`, and `NEWT_COLORS`.

## operations

```zsh
sysup              # nix flake update + nixos-rebuild switch + commit flake.lock + push
sysup "message"    # override randomized lockfile commit quote
nixup              # alias for sysup

rebuild            # sudo nixos-rebuild switch --flake .#lost
test-build         # nixos-rebuild test (volatile generation, skipped on boot menu)
boot-build         # nixos-rebuild boot (activates only after reboot)
cleanup            # purge nix generations older than 7 days across user and system
gens               # list nixos generations

settings           # terminal customization panel
dots_help          # full command reference
why                # translate previous exit status
please             # replay last command wrapped in sudo
nuke               # fzf process termination
dnd                # toggle quickshell do-not-disturb
```
