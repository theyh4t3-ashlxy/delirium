# nixos system rebuild & package management (flake-driven)
zmodload -i zsh/datetime 2>/dev/null || true
_dotfiles_dir="${DOTFILES_DIR:-$HOME/.local/share/dotfiles}"
alias rebuild="sudo nixos-rebuild switch --flake '$_dotfiles_dir#lost'"
alias test-build="sudo nixos-rebuild test --flake '$_dotfiles_dir#lost'"
alias boot-build="sudo nixos-rebuild boot --flake '$_dotfiles_dir#lost'"
alias nshell="nix-shell -p"

# ephemeral nixpkgs command runner
nrun() {
    emulate -L zsh
    unsetopt xtrace
    if [[ -z "${1:-}" ]]; then
        print -P "%F{3}󰀦 usage: nrun <package> [args...]%f"
        return 1
    fi
    local pkg="$1"
    shift
    if (( $# > 0 )); then
        nix run "nixpkgs#${pkg}" -- "$@"
    else
        nix run "nixpkgs#${pkg}"
    fi
}
alias nix-gens="nixos-rebuild list-generations"

# all-in-one nixos flake update -> rebuild -> commit flake.lock -> push
sysup() {
    emulate -L zsh
    unsetopt xtrace
    local dir="${DOTFILES_DIR:-$HOME/.local/share/dotfiles}"
    local custom_msg="$*"

    if [[ ! -d "$dir" ]]; then
        print -P "%F{1}󰅚 dotfiles directory not found:%f $dir"
        return 1
    fi

    print -P "%F{4}󰚰 updating flake inputs...%f"
    nix flake update --flake "$dir" || return 1

    print -P "%F{5}󱄅 rebuilding nixos (#lost)...%f"
    sudo nixos-rebuild switch --flake "$dir#lost" || return 1

    if git -C "$dir" diff --quiet -- flake.lock && git -C "$dir" diff --cached --quiet -- flake.lock; then
        print -P "%F{2}󰄲 system rebuilt cleanly (flake.lock unchanged, skipping push)%f"
        return 0
    fi

    local -a quotes=(
        "flakey flake"
        "flake"
        "nixos wrath"
        "fed the nix store"
        "pray the build passes"
        "nixpkgs roulette"
        "bump lockfile and hope"
        "declarative suffering"
        "another sacrifice to hydra"
        "impermanent sanity"
        "eval took 4gb for this"
        "rolling the unstable dice"
        "lockfile roulette"
        "sudo make me a generation"
        "fresh inputs, same questionable habits"
        "blessing the store with a new closure"
        "please don't break wayland today"
        "another week of unstable surprises"
        "flake.lock moved, fingers crossed"
        "one generation closer to perfection (or rollback)"
        "feeding nixpkgs into the void"
        "certified nixos Tuesday behavior"
    )
    local msg="${custom_msg:-${quotes[$(( RANDOM % ${#quotes[@]} + 1 ))]}}"

    print -P "%F{6}󰊢 committing & pushing flake.lock:%f %F{3}\"$msg\"%f"
    git -C "$dir" commit -m "$msg" -- flake.lock || return 1
    git -C "$dir" push || return 1
    print -P "%F{2}󰄲 system updated & pushed%f"
}
alias nixup="sysup"

# sudo with trailing space for alias expansion
alias sudo="sudo "

_cleanup_pick_days() {
    emulate -L zsh
    unsetopt xtrace
    local current="${1:-7}"
    local cur_label="${current}d"
    [[ "$current" == "0" || "$current" == "none" ]] && cur_label="none (-d)"
    local -a opts=(
        "none   | keep 0 old generations (-d)"
        "3d     | keep 3 days (matches auto-gc)"
        "7d     | keep 1 week"
        "14d    | keep 2 weeks"
        "30d    | keep 1 month"
        "60d    | keep 2 months"
        "90d    | keep 3 months"
        "custom | enter any number of days (0-365, 0 = -d)"
    )
    local choice="" raw=""
    if (( $+commands[fzf] )); then
        choice=$(printf '%s\n' "${opts[@]}" | fzf --height=45% --layout=reverse --border=rounded --prompt="cleanup retention (current: ${cur_label}) ❯ ") || return 1
        raw="${choice%% *}"
    else
        print -P "%F{6}󰄛 cleanup retention%f (current: ${cur_label})"
        local i
        for (( i=1; i<=${#opts[@]}; i++ )); do
            print -P "  %F{8}[$i]%f ${opts[$i]}"
        done
        print -Pn "pick [1-${#opts[@]}], none, or days (0-365) ❯ "
        IFS= read -r choice || return 1
        choice="${choice//[[:space:]]/}"
        if [[ "$choice" == [1-8] ]]; then
            raw="${opts[$choice]%% *}"
        else
            raw="$choice"
        fi
    fi

    if [[ "$raw" == "custom" ]]; then
        print -Pn "days to keep (0-365, or 'none' for -d) ❯ "
        IFS= read -r raw || return 1
    fi
    raw="${raw//[[:space:]]/}"
    raw="${raw:l}"
    [[ "$raw" == "none" || "$raw" == "all" ]] && raw="0"
    raw="${raw%d}"
    if [[ "$raw" != <-> ]] || (( 10#$raw < 0 || 10#$raw > 365 )); then
        print -P "%F{1}󰅚 invalid retention:%f ${raw:-<empty>} (expected none or 0-365)"
        return 1
    fi
    REPLY="$(( 10#$raw ))"
}

# purge dead nix store paths with remembered retention days (0 / none = -d)
cleanup() {
    emulate -L zsh
    unsetopt xtrace
    setopt extended_glob
    local prefs_file="${PREFS_FILE:-${XDG_CONFIG_HOME:-$HOME/.config}/zsh/user_prefs.conf}"
    local saved_days="" open_settings=false save_override=false dry_run=false days=""
    local has_saved=false REPLY=""

    if [[ -f "$prefs_file" && -r "$prefs_file" ]]; then
        local _line="" _k="" _v=""
        while IFS= read -r _line || [[ -n "$_line" ]]; do
            _line="${_line%$'\r'}"
            [[ "$_line" == [[:space:]]#CLEANUP_DAYS[[:space:]]#=* ]] || continue
            _v="${_line#*=}"
            saved_days="${_v//[[:space:]\"\']/}"
            break
        done < "$prefs_file"
        [[ "${saved_days:l}" == "none" ]] && saved_days="0"
        [[ "$saved_days" == <-> ]] && (( 10#$saved_days >= 0 && 10#$saved_days <= 365 )) && has_saved=true
    fi
    local active_days="7"
    if $has_saved; then
        active_days="$saved_days"
    elif [[ -n "${CLEANUP_DAYS:-}" ]]; then
        local env_days="${CLEANUP_DAYS:l}"
        [[ "$env_days" == "none" ]] && env_days="0"
        [[ "$env_days" == <-> ]] && (( 10#$env_days >= 0 && 10#$env_days <= 365 )) && active_days="$env_days"
    fi
    local active_label="${active_days}d"
    [[ "$active_days" == "0" ]] && active_label="none (-d)"

    while (( $# > 0 )); do
        case "$1" in
            -h|--help)
                print -P "%F{6}󰄛 cleanup%f - purge old nix generations (current default: %F{2}${active_label}%f)"
                print -P "  cleanup                   run using remembered retention (${active_label})"
                print -P "  cleanup <none|n|nd>       one-off override (none/0 = -d, or 1-365 days)"
                print -P "  cleanup --save            with an override, persist it as default"
                print -P "  cleanup --settings|-s     pick & remember default retention"
                print -P "  cleanup --dry-run|-n      preview gc without deleting"
                return 0
                ;;
            -s|--settings)
                open_settings=true
                shift
                ;;
            --save)
                save_override=true
                shift
                ;;
            -n|--dry-run)
                dry_run=true
                shift
                ;;
            --days)
                [[ -n "${2:-}" ]] || { print -P "%F{1}󰅚 missing value for --days%f"; return 1; }
                local dval="${2:l}"
                [[ "$dval" == "none" ]] && dval="0"
                days="${dval%d}"
                shift 2
                ;;
            *)
                local tok="${1:l}"
                [[ "$tok" == "none" ]] && tok="0"
                tok="${tok%d}"
                if [[ "$tok" == <-> ]] && (( 10#$tok >= 0 && 10#$tok <= 365 )); then
                    days="$tok"
                    shift
                else
                    print -P "%F{1}󰅚 unknown cleanup arg:%f $1 (try 'cleanup --help')"
                    return 1
                fi
                ;;
        esac
    done

    if [[ -n "$days" ]] && { [[ "$days" != <-> ]] || (( 10#$days < 0 || 10#$days > 365 )); }; then
        print -P "%F{1}󰅚 invalid retention:%f $days (expected none or 0-365)"
        return 1
    fi

    if $open_settings || { [[ -z "$days" ]] && ! $has_saved && [[ -t 0 && -t 1 ]]; }; then
        _cleanup_pick_days "$active_days" || return 1
        days="$REPLY"
        settings cleanup "$days" || return 1
        CLEANUP_DAYS="$days"
        if $open_settings && ! $dry_run; then
            local ask_label="${days}d"
            [[ "$days" == "0" ]] && ask_label="none (-d, drops all old rollbacks)"
            print -Pn "run cleanup (${ask_label}) now? [y/N] ❯ "
            local run_now=""
            IFS= read -r run_now || return 0
            [[ "${run_now:l}" == y* ]] || return 0
        fi
    elif [[ -n "$days" ]] && $save_override; then
        settings cleanup "$days" || return 1
        CLEANUP_DAYS="$days"
    fi

    local eff="${days:-$active_days}" rc=0
    local -a gc_args
    local label msg
    if (( 10#$eff == 0 )); then
        gc_args=(-d)
        label="none (-d)"
        msg="dropping all old generations (-d) because you like living dangerously .."
    else
        gc_args=(--delete-older-than "${eff}d")
        label="${eff}d"
        msg="killing generations older than ${eff}d because i want my disk space back .."
    fi
    $dry_run && gc_args+=(--dry-run)

    print -P "%F{cyan}󰄛 ${msg}%f"
    nix-collect-garbage "${gc_args[@]}" || rc=$?
    if (( $+commands[sudo] )); then
        print -P "%F{cyan}󰄛 purging system generations (${label})...%f"
        sudo nix-collect-garbage "${gc_args[@]}" || rc=$?
    fi
    if (( rc != 0 )); then
        print -P "%F{1}󰅚 nix store cleanup failed (exit $rc)%f"
        return $rc
    fi
    $dry_run && print -P "%F{3}󰀦 dry run complete (nothing deleted)%f" || print -P "%F{green}󰄲 nix store cleanup complete (${label})%f"
}

# safe file operations with speed bumps
alias rm="rm -I"
alias cp="cp -iv"
alias mv="mv -iv"
alias mkdir="mkdir -pv"
alias chown="chown --preserve-root"
alias chmod="chmod --preserve-root"
alias chgrp="chgrp --preserve-root"

# launch file manager respecting PREFERRED_FILE_MANAGER without hijacking stdout
fm() {
    emulate -L zsh
    unsetopt xtrace
    [[ "${1:-}" == -- ]] && shift
    local target="${1:-.}"
    local pref="${PREFERRED_FILE_MANAGER:-}"
    if [[ "$pref" == yazi ]] && (( $+functions[yz] )); then
        yz -- "$target"
        return $?
    elif [[ -n "$pref" ]] && (( $+commands[$pref] )); then
        command "$pref" -- "$target" >/dev/null 2>&1 &!
        return 0
    elif [[ "${XDG_CURRENT_DESKTOP:l}" == *gnome* ]] && (( $+commands[nautilus] )); then
        nautilus -- "$target" >/dev/null 2>&1 &!
    elif (( $+commands[dolphin] )); then
        dolphin -- "$target" >/dev/null 2>&1 &!
    elif (( $+commands[nautilus] )); then
        nautilus -- "$target" >/dev/null 2>&1 &!
    elif (( $+functions[yz] )); then
        yz -- "$target"
    else
        print -P "%F{1}󰅚 no file manager found%f" >&2
        return 1
    fi
}

# terminal git gui
if (( $+commands[lazygit] )); then
    alias lg="lazygit"
fi

# screen color picker (wraps standalone pick cli across hyprland & gnome)
unalias color 2>/dev/null || true
color() {
    emulate -L zsh
    unsetopt xtrace
    if (( $+commands[pick] )); then
        command pick --copy
    else
        python3 "${_dotfiles_dir}/quickshell/scripts/colorpicker.py" --copy
    fi
}

# fallbacks for standalone screenshot ocr/qr subcommands
if (( ! $+commands[ocr] )); then alias ocr="shot ocr"; fi
if (( ! $+commands[qr] )); then alias qr="shot qr"; fi

# directory stack & jumps (dynamic .. / ... / .... handled via accept-line + up())
alias d="dirs -v"
alias -- -='cd -'
alias dots="cd '$_dotfiles_dir'"

# quick terminal commands
alias q="exit"
alias cl="clear"
alias config="settings"
alias prompt-edit="settings custom"
alias prompt-save="settings save-prompt"
alias prompt-load="settings prompts"

# quick timestamped backup copy
bak() {
    emulate -L zsh
    unsetopt xtrace
    local src="${1:-}"
    [[ -e "$src" ]] || { print -P "%F{5}󰅚 missing path: ${src:-<none>}%f"; return 1; }
    local clean="${src%/}"
    [[ -n "$clean" ]] || { print -P "%F{5}󰅚 refusing to back up filesystem root%f"; return 1; }
    local ts=""
    if (( $+EPOCHSECONDS )); then
        strftime -s ts '%Y%m%d_%H%M%S' "$EPOCHSECONDS"
    else
        ts=$(command date +%Y%m%d_%H%M%S)
    fi
    command cp -aiv -- "$clean" "${clean}.bak.${ts}"
}

if (( $+commands[wl-copy] )); then
    copyfile() {
        [[ -f "${1:-}" ]] || { print -P "%F{5}󰅚 file not found: ${1:-<none>}%f"; return 1; }
        wl-copy < "$1" && print -P "%F{2}󰄲 copied file contents -> clipboard%f"
    }
    copydir() {
        print -rn -- "$PWD" | wl-copy && print -P "%F{2}󰄲 copied path -> ${PWD}%f"
    }
fi

# directory shortcuts
hash -d dots="$_dotfiles_dir"
hash -d hypr="$_dotfiles_dir/hypr"
hash -d qs="$_dotfiles_dir/quickshell"
hash -d nix="$_dotfiles_dir/nixos"
hash -d btop="$_dotfiles_dir/btop"
hash -d mat="$_dotfiles_dir/matugen"
hash -d wp="$HOME/.wallpapers"
hash -d conf="$HOME/.config"

# antigravity cli fallback
if (( ! $+commands[agy] )); then
    alias agy="nix run 'github:jacopone/antigravity-nix#google-antigravity-cli'"
fi

# shell reload
alias reload="exec zsh"
alias sz="source \${XDG_CONFIG_HOME:-\$HOME/.config}/zsh/sources.zsh"

# explain last exit code (falls back to $_GP_EXIT recorded by prompt hook)
why() {
    local -i prev_exit=$?
    emulate -L zsh
    unsetopt xtrace
    local code="${1:-${_GP_EXIT:-$prev_exit}}"
    if [[ "$code" != <-> ]]; then
        print -P "%F{1}󰅚 usage: why [exit-code]%f"
        return 1
    fi
    case "$code" in
        0)   print -P "%F{2}󰄲 exit 0:%f nothing failed. clean run." ;;
        1)   print -P "%F{5}󰅚 exit 1:%f general failure. something exited non-zero without specifics." ;;
        2)   print -P "%F{5}󰅚 exit 2:%f misuse / bad arguments or missing flag." ;;
        126) print -P "%F{5}󰅚 exit 126:%f permission denied. file exists but isn't executable." ;;
        127) print -P "%F{5}󰅚 exit 127:%f command not found in PATH." ;;
        130) print -P "%F{3}󰀦 exit 130:%f sigint (ctrl+c)." ;;
        134) print -P "%F{9}󰅚 exit 134:%f sigabrt. process aborted itself." ;;
        137) print -P "%F{9}󰅚 exit 137:%f sigkill (killed or out of memory)." ;;
        139) print -P "%F{9}󰅚 exit 139:%f sigsegv (segmentation fault)." ;;
        141) print -P "%F{3}󰀦 exit 141:%f sigpipe (downstream reader closed pipe early)." ;;
        143) print -P "%F{3}󰀦 exit 143:%f sigterm (graceful kill requested)." ;;
        *)   print -P "%F{5}󰅚 exit $code:%f non-zero status returned." ;;
    esac
}
(( $+commands[ouch] )) || alias ouch="why"

# repeat last command with sudo
please() {
    emulate -L zsh
    unsetopt xtrace
    local last_cmd
    last_cmd=$(fc -ln -1 2>/dev/null) || return 1
    last_cmd="${last_cmd#"${last_cmd%%[![:space:]]*}"}"
    [[ -n "$last_cmd" ]] || return 1
    if [[ "$last_cmd" == sudo\ * ]]; then
        print -Pn "%F{3}󰀦 re-running:%f "
        print -r -- "$last_cmd"
        eval "$last_cmd"
    else
        print -Pn "%F{3}󰀦 escalating with sudo:%f "
        print -r -- "sudo $last_cmd"
        eval "sudo $last_cmd"
    fi
}
