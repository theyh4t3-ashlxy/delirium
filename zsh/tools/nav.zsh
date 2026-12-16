# interactive directory navigation, clipboard, editor, yazi, atuin, and fzf integrations
[[ -o interactive ]] || return 0

autoload -Uz add-zsh-hook 2>/dev/null || true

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
