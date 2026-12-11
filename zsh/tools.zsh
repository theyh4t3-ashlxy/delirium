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

# zoxide: smart cd without alias-time leakage into other functions
typeset -gi _CLI_IN_C=0
unalias cd z zi 2>/dev/null || true

if (( $+commands[zoxide] )); then
    _cli_zo_init=$(command zoxide init zsh --cmd cd 2>/dev/null) || _cli_zo_init=""
    if [[ -n "$_cli_zo_init" ]]; then
        eval "$_cli_zo_init"
        # keep builtin cd flags (-p, -l, -q, -s) working even with zoxide owning cd
        if (( $+functions[__zoxide_z] )); then
            cd() {
                if (( $# > 0 )) && [[ "$1" == -(P|L|q|s) ]]; then
                    builtin cd "$@"
                else
                    __zoxide_z "$@"
                fi
            }
            z()  { cd "$@"; }
            zi() { __zoxide_zi "$@"; }
        fi
    fi
    unset _cli_zo_init
fi

# cd and list once (coordinates with auto_ls so directories are never printed twice)
c() {
    emulate -L zsh
    unsetopt xtrace
    _CLI_IN_C=1
    {
        if (( $# == 0 )); then
            builtin cd "$HOME" || return $?
        elif (( $+functions[cd] )); then
            cd "$@" || return $?
        else
            builtin cd "$@" || return $?
        fi
    } always {
        _CLI_IN_C=0
    }
    ls
}

# automatic ls on directory change when auto_ls=true (guarded against double-listing from c())
_auto_ls_chpwd() {
    emulate -L zsh
    unsetopt xtrace
    (( _CLI_IN_C )) && return 0
    [[ "${(L)AUTO_LS:-false}" == true && -o interactive && -t 1 ]] || return 0
    ls
}
add-zsh-hook -d chpwd _auto_ls_chpwd 2>/dev/null || true
add-zsh-hook chpwd _auto_ls_chpwd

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
unalias df du dus duai free mem 2>/dev/null || true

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

# memory snapshot: pure procfs readout on linux, fallback to free or fastfetch
mem() {
    emulate -L zsh
    unsetopt xtrace
    if [[ -r /proc/meminfo ]]; then
        local k v u
        local -i total=0 avail=0 stotal=0 sfree=0
        while IFS=' :' read -r k v u; do
            case "$k" in
                MemTotal)     total=$v ;;
                MemAvailable) avail=$v ;;
                SwapTotal)    stotal=$v ;;
                SwapFree)     sfree=$v ;;
            esac
        done < /proc/meminfo
        if (( total > 0 )); then
            local -i used=$(( total - avail ))
            local -i pct=$(( used * 100 / total ))
            printf 'ram   %5.1f / %5.1f GiB (%d%%)\n' \
                $(( used / 1048576.0 )) $(( total / 1048576.0 )) $pct
            if (( stotal > 0 )); then
                local -i sused=$(( stotal - sfree ))
                local -i spct=$(( sused * 100 / stotal ))
                printf 'swap  %5.1f / %5.1f GiB (%d%%)\n' \
                    $(( sused / 1048576.0 )) $(( stotal / 1048576.0 )) $spct
            fi
            return 0
        fi
    fi
    if (( $+commands[free] )); then
        command free -h "$@"
    elif (( $+commands[fastfetch] )); then
        command fastfetch -s memory:swap
    fi
}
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

# smart cross-environment clipboard (wayland -> x11 -> macos -> wsl -> osc 52 over ssh)
unalias copy paste pbcopy pbpaste 2>/dev/null || true

copy() {
    emulate -L zsh
    unsetopt xtrace
    if [[ -n "${WAYLAND_DISPLAY-}" ]] && (( $+commands[wl-copy] )); then
        command wl-copy "$@"
    elif [[ -n "${DISPLAY-}" ]] && (( $+commands[xclip] )); then
        command xclip -selection clipboard "$@"
    elif [[ -n "${DISPLAY-}" ]] && (( $+commands[xsel] )); then
        command xsel --clipboard --input "$@"
    elif (( $+commands[pbcopy] )); then
        command pbcopy "$@"
    elif (( $+commands[clip.exe] )); then
        command clip.exe "$@"
    elif (( $+commands[base64] )) && [[ -w /dev/tty ]]; then
        # osc 52 fallback so copy still works over ssh without x11/wayland forwarding
        local b64=""
        b64=$(command base64 | command tr -d '\r\n')
        if [[ -n "${TMUX-}" ]]; then
            printf '\x1bPtmux;\x1b\x1b]52;c;%s\x07\x1b\\' "$b64" > /dev/tty
        else
            printf '\x1b]52;c;%s\x07' "$b64" > /dev/tty
        fi
    else
        print -r -u2 -- "copy: no clipboard backend available"
        return 1
    fi
}

paste() {
    emulate -L zsh
    unsetopt xtrace
    if [[ -n "${WAYLAND_DISPLAY-}" ]] && (( $+commands[wl-paste] )); then
        command wl-paste --no-newline "$@"
    elif [[ -n "${DISPLAY-}" ]] && (( $+commands[xclip] )); then
        command xclip -selection clipboard -o "$@"
    elif [[ -n "${DISPLAY-}" ]] && (( $+commands[xsel] )); then
        command xsel --clipboard --output "$@"
    elif (( $+commands[pbpaste] )); then
        command pbpaste "$@"
    elif (( $+commands[powershell.exe] )); then
        command powershell.exe -NoProfile -Command Get-Clipboard
    else
        print -r -u2 -- "paste: no clipboard backend available"
        return 1
    fi
}

if ! (( $+commands[pbcopy] )); then
    pbcopy()  { copy "$@"; }
    pbpaste() { paste "$@"; }
fi

# system info
unalias ff fetch 2>/dev/null || true
if (( $+commands[fastfetch] )); then
    alias ff="fastfetch"
    alias fetch="fastfetch"
fi

# editor shortcuts (follow PREFERRED_EDITOR / EDITOR from user_prefs.conf; never clobber midnight commander or minio mc)
unalias edit 2>/dev/null || true
edit() {
    emulate -L zsh
    unsetopt xtrace
    local ed_raw="${PREFERRED_EDITOR:-${EDITOR:-micro}}"
    local -a ed_cmd=( ${=ed_raw} )
    local bin="${ed_cmd[1]-}"
    if [[ -z "$bin" ]] || ! (( $+commands[$bin] )); then
        local cand
        ed_cmd=()
        for cand in micro nvim hx vim vi nano; do
            if (( $+commands[$cand] )); then
                ed_cmd=( "$cand" )
                break
            fi
        done
    fi
    if (( ${#ed_cmd} == 0 )); then
        print -r -u2 -- "edit: no editor found in PATH"
        return 1
    fi
    "${ed_cmd[@]}" "$@"
}
if (( $+commands[micro] )) && ! (( $+commands[mc] )); then
    alias mc="micro"
fi

# yazi: self-contained cwd wrapper (fixes missing yz and cleans up temp file even on ctrl-c)
unalias y yazi 2>/dev/null || true

if (( $+commands[yazi] )); then
    yz() {
        emulate -L zsh
        unsetopt xtrace
        local tmp="" cwd=""
        tmp=$(command mktemp -t "yazi-cwd.XXXXXX") || return 1
        {
            command yazi "$@" --cwd-file="$tmp"
            IFS= read -r -d '' cwd < "$tmp" 2>/dev/null || IFS= read -r cwd < "$tmp" 2>/dev/null || cwd=""
            if [[ -n "$cwd" && "$cwd" != "$PWD" && -d "$cwd" ]]; then
                builtin cd -- "$cwd"
            fi
        } always {
            command rm -f -- "$tmp"
        }
    }
    alias y="yz"
    alias yazi="yz"
fi

# atuin: modern sqlite shell history (if installed, beats plain ctrl-r)
if (( $+commands[atuin] )); then
    _cli_atuin_init=$(command atuin init zsh --disable-up-arrow 2>/dev/null) || _cli_atuin_init=""
    [[ -n "$_cli_atuin_init" ]] && eval "$_cli_atuin_init"
    unset _cli_atuin_init
fi

# fzf: safe previews (fifo/binary/leading-dash safe, multi-terminal images, legacy distro fallback)
if (( $+commands[fzf] )); then
    _cli_fzf_init=$(command fzf --zsh 2>/dev/null || command fzf --shell=zsh 2>/dev/null || true)
    if [[ -n "$_cli_fzf_init" ]]; then
        eval "$_cli_fzf_init"
    else
        # fallback for debian 12 / ubuntu 22.04 / older lts with fzf < 0.48
        for _cli_fzf_kb in \
            /usr/share/doc/fzf/examples/key-bindings.zsh \
            /usr/share/fzf/key-bindings.zsh \
            /opt/homebrew/opt/fzf/shell/key-bindings.zsh; do
            [[ -r "$_cli_fzf_kb" ]] && { source "$_cli_fzf_kb"; break; }
        done
        unset _cli_fzf_kb
    fi
    unset _cli_fzf_init

    # omit --follow by default so symlinks into /nix/store or network mounts do not freeze ctrl-t
    if [[ -n "$_CLI_FD" ]]; then
        export FZF_DEFAULT_COMMAND="${_CLI_FD} --type f --strip-cwd-prefix --hidden --exclude .git"
        export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
        export FZF_ALT_C_COMMAND="${_CLI_FD} --type d --strip-cwd-prefix --hidden --exclude .git"
    elif (( $+commands[rg] )); then
        export FZF_DEFAULT_COMMAND="rg --files --hidden --glob '!.git'"
        export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
    fi

    if [[ "${FZF_DEFAULT_OPTS-}" != *"--layout="* ]]; then
        export FZF_DEFAULT_OPTS="--height 40% --layout=reverse --border=none --info=inline ${FZF_DEFAULT_OPTS-}"
    fi

    _cli_p_bat="${_CLI_BAT:-bat}"
    _cli_p_icons="auto"
    _cli_is_ascii && _cli_p_icons="never"

    # preview runs under sh; always guard with --, check file type to avoid fifo hangs and binary dumps
    export FZF_CTRL_T_OPTS="--preview 'p={}; if [ -L \"\$p\" ] && [ ! -e \"\$p\" ]; then printf \"broken symlink -> %s\\n\" \"\$(readlink -- \"\$p\" 2>/dev/null)\"; elif [ -d \"\$p\" ]; then eza --tree --level=2 --icons=${_cli_p_icons} --color=always -- \"\$p\" 2>/dev/null || ls -la -- \"\$p\"; elif [ ! -f \"\$p\" ]; then ls -ld -- \"\$p\"; else case \"\$p\" in *.png|*.PNG|*.jpg|*.JPG|*.jpeg|*.JPEG|*.webp|*.WEBP|*.gif|*.GIF|*.avif|*.AVIF|*.bmp|*.BMP) if [ -n \"\${KITTY_WINDOW_ID:-}\${GHOSTTY_RESOURCES_DIR:-}\" ] && command -v kitten >/dev/null 2>&1; then kitten icat --clear --transfer-mode=memory --unicode-placeholder --stdin=no --place=\"\${FZF_PREVIEW_COLUMNS:-60}x\${FZF_PREVIEW_LINES:-20}@0x0\" -- \"\$p\"; elif command -v chafa >/dev/null 2>&1; then chafa -s \"\${FZF_PREVIEW_COLUMNS:-60}x\${FZF_PREVIEW_LINES:-20}\" -- \"\$p\"; elif command -v file >/dev/null 2>&1; then file -b -- \"\$p\"; else ls -lh -- \"\$p\"; fi ;; *) if command -v ${_cli_p_bat} >/dev/null 2>&1; then ${_cli_p_bat} --style=numbers --color=always --line-range :100 -- \"\$p\"; elif command -v file >/dev/null 2>&1; then if file -b --mime-encoding -- \"\$p\" 2>/dev/null | grep -qv binary; then head -n 100 -- \"\$p\"; else file -b -- \"\$p\"; fi; elif [ ! -s \"\$p\" ] || LC_ALL=C grep -Iq . -- \"\$p\" 2>/dev/null; then head -n 100 -- \"\$p\"; else printf \"binary file: \"; ls -lh -- \"\$p\"; fi ;; esac; fi' --bind 'ctrl-/:toggle-preview'"

    export FZF_ALT_C_OPTS="--preview 'eza --tree --level=2 --icons=${_cli_p_icons} --color=always -- {} 2>/dev/null || ls -la -- {}'"

    unset _cli_p_bat _cli_p_icons
fi
