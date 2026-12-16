# modern cli wrappers and integrations (rust/go first, safe fallbacks when absent)
[[ -o interactive ]] || return 0

autoload -Uz add-zsh-hook 2>/dev/null || true

# detect terminal capability once so wrappers do not vomit nerd font boxes on tty1 or dumb terms
_cli_is_ascii() {
    emulate -L zsh
    unsetopt xtrace
    local mode="${(L)PROMPT_ASCII:-auto}"
    [[ "$mode" == (true|1|yes|on) ]] && return 0
    [[ "$mode" == (false|0|no|off) ]] && return 1
    [[ "${TERM-}" == (linux|dumb|vt100|vt220|cons25) ]]
}

# resolve distro-renamed binaries (debian/ubuntu ship batcat and fdfind)
typeset -g _CLI_BAT="" _CLI_FD=""
if (( $+commands[bat] )); then
    _CLI_BAT="bat"
elif (( $+commands[batcat] )); then
    _CLI_BAT="batcat"
fi

if (( $+commands[fd] )); then
    _CLI_FD="fd"
elif (( $+commands[fdfind] )); then
    _CLI_FD="fdfind"
fi

# eza: modern ls defined before c() and chpwd hooks so functions actually call it
unalias ls l la ll lt Rlah tree 2>/dev/null || true

if (( $+commands[eza] )); then
    _cli_ls_flags() {
        emulate -L zsh
        unsetopt xtrace
        reply=( --color=auto --group-directories-first )
        if [[ -n "${NO_COLOR-}" || "${TERM-}" == dumb ]]; then
            reply=( --color=never --group-directories-first --icons=never )
        elif _cli_is_ascii; then
            reply+=( --icons=never )
        else
            # always =auto, never bare --icons (clap eats the next filename as the when value)
            reply+=( --icons=auto )
        fi
    }

    ls() {
        emulate -L zsh
        unsetopt xtrace
        local -a reply base=() out=() tail=()
        _cli_ls_flags
        base=( "${reply[@]}" )

        # translate gnu ls muscle memory (-lt, -ltr, -lrt, -l -t -r, almost-all) without breaking eza's native -t <field>
        local -i i=1 want_t=0 want_r=0
        while (( i <= $# )); do
            local a="${argv[$i]}"
            if [[ "$a" == -- ]]; then
                tail=( "${(@)argv[$i,-1]}" )
                break
            elif [[ "$a" == -t ]] && (( i < $# )) &&
                 [[ "${argv[$(( i + 1 ))]}" == (modified|changed|accessed|created) ]]; then
                out+=( "$a" "${argv[$(( i + 1 ))]}" )
                (( i += 2 ))
                continue
            elif [[ "$a" == -[!-]* && "$a" == *[trA]* ]]; then
                local rest="" ch
                local -i j
                for (( j = 2; j <= ${#a}; j++ )); do
                    ch="${a[$j]}"
                    case "$ch" in
                        t) want_t=1 ;;
                        r) want_r=1 ;;
                        A) rest+="a" ;;
                        *) rest+="$ch" ;;
                    esac
                done
                [[ -n "$rest" ]] && out+=( "-${rest}" )
            else
                out+=( "$a" )
            fi
            (( ++i ))
        done

        if (( want_t )); then
            # in eza, -s modified puts newest at bottom (gnu -ltr), and -s modified -r puts newest at top (gnu -lt)
            if (( want_r )); then
                out+=( -s modified )
            else
                out+=( -s modified -r )
            fi
        elif (( want_r )); then
            out+=( -r )
        fi

        command eza "${base[@]}" "${out[@]}" "${tail[@]}"
    }

    l()    { ls "$@"; }
    la()   { ls -a "$@"; }
    ll()   { ls -lh --git "$@"; }
    lt()   { ls -lh -s modified "$@"; }
    # skip --git on recursive listings so large monorepos do not stall for 20 seconds
    Rlah() { ls -Rlah "$@"; }
    tree() { ls --tree --level=3 "$@"; }
else
    # probe gnu vs bsd ls once so macos/bsd does not crash on --color=auto
    typeset -ga _CLI_LS_BASE=( )
    if command ls --color=auto --group-directories-first /dev/null >/dev/null 2>&1; then
        _CLI_LS_BASE=( --color=auto --group-directories-first )
    elif command ls -G /dev/null >/dev/null 2>&1; then
        _CLI_LS_BASE=( -G )
    fi

    ls() {
        emulate -L zsh
        unsetopt xtrace
        if [[ -n "${NO_COLOR-}" || "${TERM-}" == dumb ]]; then
            command ls "$@"
        else
            command ls "${_CLI_LS_BASE[@]}" "$@"
        fi
    }
    l()    { ls "$@"; }
    la()   { ls -A "$@"; }
    ll()   { ls -lh "$@"; }
    lt()   { ls -lhtr "$@"; }
    Rlah() { ls -lahR "$@"; }
    if ! (( $+commands[tree] )); then
        tree() { ls -R "$@"; }
    fi
fi


# bat: smart cat that stays out of pipes and gnu-only flags, plus colored man pages
unalias cat preview b batp 2>/dev/null || true

if [[ -n "$_CLI_BAT" ]]; then
    # expose canonical bat name on debian/ubuntu where only batcat exists
    if [[ "$_CLI_BAT" == batcat && ! $+commands[bat] ]]; then
        bat() { command batcat "$@"; }
    fi

    cat() {
        emulate -L zsh
        unsetopt xtrace
        # stay lossless and unbuffered for pipes, redirects, and gnu-only flags
        if [[ ! -t 1 ]] || (( $# == 0 && ! -t 0 )); then
            command cat "$@"
            return $?
        fi
        local a
        for a in "$@"; do
            [[ "$a" == -- ]] && break
            if [[ "$a" == -[!-]* && "$a" == *[bevEtTsu]* ]] || [[ "$a" == --show-* ]]; then
                command cat "$@"
                return $?
            fi
        done
        local color_opt="--color=auto"
        [[ -n "${NO_COLOR-}" || "${TERM-}" == dumb ]] && color_opt="--color=never"
        command "$_CLI_BAT" --style=plain --paging=never "$color_opt" "$@"
    }

    preview() {
        emulate -L zsh
        unsetopt xtrace
        local color_opt="--color=auto"
        [[ -t 1 && -z "${NO_COLOR-}" && "${TERM-}" != dumb ]] && color_opt="--color=always"
        command "$_CLI_BAT" --style=numbers "$color_opt" "$@"
    }

    b()    { command "$_CLI_BAT" "$@"; }
    batp() { command "$_CLI_BAT" --paging=always "$@"; }

    # colorize man pages with bat only when col is installed (prevents broken man in minimal containers)
    if (( $+commands[col] )) && [[ -z "${NO_COLOR-}" ]]; then
        export MANROFFOPT="-c"
        export GROFF_NO_SGR=1
        export MANPAGER="sh -c 'col -bx | ${_CLI_BAT} -l man -p'"
    fi

    # colorize --help output for any command: help git, help rg, etc.
    help() {
        emulate -L zsh
        unsetopt xtrace
        if (( $# == 0 )); then
            print -r -u2 -- "usage: help <command> [args...]"
            return 2
        fi
        "$@" --help 2>&1 | command "$_CLI_BAT" --plain --language=help
    }
else
    preview() { command less -R -N "$@"; }
fi

# ripgrep (and ripgrep-all for pdfs/archives if present); keep grep safe for scripts
unalias rgs rgh rgf grep 2>/dev/null || true

if (( $+commands[rg] )); then
    alias rgs="rg --smart-case"
    alias rgh="rg --hidden --glob '!.git'"
    alias rgf="rg --files"
fi
if (( $+commands[rga] )); then
    alias rgall="rga --smart-case"
fi
if command grep --color=auto "" /dev/null >/dev/null 2>&1; then
    alias grep="command grep --color=auto"
fi

# fd (also detects debian/ubuntu fdfind)
unalias fdd fdf fdh 2>/dev/null || true

if [[ -n "$_CLI_FD" ]]; then
    if [[ "$_CLI_FD" == fdfind && ! $+commands[fd] ]]; then
        fd() { command fdfind "$@"; }
    fi
    alias fdd="${_CLI_FD} -t d"
    alias fdf="${_CLI_FD} -t f"
    alias fdh="${_CLI_FD} -H"
fi

# storage and memory: duf, dust, dua/gdu instead of 1990s df/du/free
unalias df du dus duai free 2>/dev/null || true

if (( $+commands[duf] )); then
    df() {
        emulate -L zsh
        unsetopt xtrace
        if [[ ! -t 1 ]]; then
            command df -h "$@"
            return $?
        fi
        local a
        for a in "$@"; do
            if [[ "$a" == -* ]]; then
                command df -h "$@"
                return $?
            fi
        done
        command duf "$@"
    }
else
    alias df="command df -h"
fi

if (( $+commands[dust] )); then
    du() {
        emulate -L zsh
        unsetopt xtrace
        if [[ ! -t 1 ]]; then
            command du -h "$@"
            return $?
        fi
        local a
        for a in "$@"; do
            if [[ "$a" == -* ]]; then
                command du -h "$@"
                return $?
            fi
        done
        command dust "$@"
    }
    dus() { command dust -d 1 "$@"; }
else
    alias du="command du -h"
    # safe fallback: includes hidden files, handles empty dirs and leading-dash filenames, accepts optional dir
    dus() {
        emulate -L zsh
        unsetopt xtrace
        local target="${1:-.}"
        local -a entries=( "${target%/}"/*(DN) )
        if (( ${#entries} == 0 )); then
            print -r -- "empty: ${target}"
            return 0
        fi
        if command sort -h </dev/null >/dev/null 2>&1; then
            command du -sh -- "${entries[@]}" 2>/dev/null | command sort -h
        else
            command du -sh -- "${entries[@]}" 2>/dev/null
        fi
    }
fi

# interactive tui disk explorer (dua or gdu)
if (( $+commands[dua] )); then
    duai() { command dua interactive "$@"; }
elif (( $+commands[gdu] )); then
    duai() { command gdu "$@"; }
fi


(( $+commands[free] )) && alias free="command free -h"

# process lookup: procs (rust) instead of ps aux | grep -v grep | grep -i
unalias psg pst 2>/dev/null || true

if (( $+commands[procs] )); then
    psg() {
        emulate -L zsh
        unsetopt xtrace
        if (( $# == 0 )); then
            command procs
        else
            command procs -- "$@"
        fi
    }
    alias pst="command procs --tree"
else
    # safe fallback: never hides real grep processes, never hangs on empty args, handles leading dashes
    psg() {
        emulate -L zsh
        unsetopt xtrace
        if (( $# == 0 )); then
            print -r -u2 -- "usage: psg <pattern>"
            return 2
        fi
        local pat="$*"
        if (( $+commands[pgrep] )); then
            local -a found=( ${(f)"$(command pgrep -fi -- "$pat" 2>/dev/null)"} )
            found=( ${found:#} )
            found=( ${found:#$$} )
            if (( ${#found} == 0 )); then
                return 1
            fi
            command ps -ww -o pid,user,%cpu,%mem,stat,args -p "${(j:,:)found}"
        else
            command ps -eo pid,user,%cpu,%mem,stat,args | command awk -v q="${(L)pat}" -v me="$$" '
                NR == 1 { print; next }
                $1 == me { next }
                index(tolower($0), q) > 0 { print }
            '
        fi
    }
fi

# diffs: difftastic (ast diff) or delta for interactive diffs, raw diff when piping patches
unalias diff 2>/dev/null || true

if (( $+commands[difft] )); then
    diff() {
        emulate -L zsh
        unsetopt xtrace
        if [[ ! -t 1 ]] || (( $# != 2 )) || [[ "$1" == -* || "$2" == -* ]]; then
            command diff "$@"
            return $?
        fi
        command difft -- "$1" "$2"
    }
elif (( $+commands[delta] )); then
    diff() {
        emulate -L zsh
        unsetopt xtrace
        if [[ ! -t 1 ]]; then
            command diff "$@"
            return $?
        fi
        command diff -u "$@" | command delta
    }
fi

# extra modern cli upgrades when installed (keep gnu names safe where flags differ)
unalias top htop watch pingg traceroute http loc replace 2>/dev/null || true

if (( $+commands[btop] )); then
    alias top="btop"
    alias htop="btop"
elif (( $+commands[btm] )); then
    alias top="btm"
    alias htop="btm"
fi

(( $+commands[viddy] )) && alias watch="viddy"
(( $+commands[gping] )) && alias pingg="gping"
(( $+commands[trip] ))  && alias traceroute="trip"
(( $+commands[xh] ))    && alias http="xh"
(( $+commands[tokei] )) && alias loc="tokei"
(( $+commands[sd] ))    && alias replace="sd"
