# interactive directory navigation, clipboard, editor, yazi, atuin, and fzf integrations
[[ -o interactive ]] || return 0

autoload -Uz add-zsh-hook 2>/dev/null || true
zmodload -i zsh/system 2>/dev/null || true

# create an exclusive 0600 temp file without forking mktemp (sets REPLY)
_cli_mktemp() {
    emulate -L zsh
    unsetopt xtrace
    local prefix="${1:-zsh-tmp}"
    local tmpdir="${TMPDIR:-/tmp}"
    tmpdir="${tmpdir%/}"
    local fd=0 cand=""
    local -i tries=0 pid=${sysparams[pid]:-$$}
    if (( $+builtins[sysopen] )); then
        while (( ++tries <= 32 )); do
            cand="${tmpdir}/${prefix}.${pid}.${RANDOM}.${tries}"
            if sysopen -w -o creat,excl,trunc -m 0600 -u fd -- "$cand" 2>/dev/null; then
                exec {fd}>&-
                REPLY="$cand"
                return 0
            fi
        done
    fi
    cand=$(command mktemp -t "${prefix}.XXXXXX") || return 1
    REPLY="$cand"
    return 0
}

# cache generated shell init scripts keyed on resolved binary path + flags (zero startup forks on NixOS)
_cli_source_init() {
    emulate -L zsh
    unsetopt xtrace
    local name="$1" bin="$2"
    shift 2
    (( $+commands[$bin] )) || return 1

    local cdir="${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
    local cfile="${cdir}/init-${name}.zsh"
    local stamp="# src: ${commands[$bin]:A} ${(j: :)argv}"
    local hdr=""

    if [[ -r "$cfile" ]]; then
        IFS= read -r hdr < "$cfile" 2>/dev/null || hdr=""
        if [[ "$hdr" == "$stamp" ]]; then
            source "$cfile"
            return $?
        fi
    fi

    local out=""
    out=$(command "$bin" "$@" 2>/dev/null) || return 1
    [[ -n "$out" ]] || return 1

    if [[ -d "$cdir" ]] || command mkdir -p -- "$cdir" 2>/dev/null; then
        local tmp="" REPLY=""
        local -i fd=0
        tmp="${cfile}.${sysparams[pid]:-$$}.${RANDOM}"
        if (( $+builtins[sysopen] )) && sysopen -w -o creat,excl,trunc -m 0600 -u fd -- "$tmp" 2>/dev/null; then
            if print -ru "$fd" -- "${stamp}"$'\n'"${out}" 2>/dev/null; then
                exec {fd}>&-
                if command mv -f -- "$tmp" "$cfile" 2>/dev/null; then
                    { zcompile -R "$cfile" } >/dev/null 2>&1 &!
                    source "$cfile"
                    return $?
                fi
            else
                exec {fd}>&-
            fi
            command rm -f -- "$tmp" 2>/dev/null || true
        fi
    fi

    eval "$out"
}

# zoxide: smart cd without alias-time leakage into other functions
typeset -gi _CLI_IN_C=0
unalias cd z zi 2>/dev/null || true

if (( $+commands[zoxide] )); then
    _cli_source_init zoxide zoxide init zsh --cmd cd || true
    # keep builtin cd flags (-P, -L, -q, -s, -e) working even with zoxide owning cd
    if (( $+functions[__zoxide_z] )); then
        cd() {
            if (( $# > 0 )) && [[ "$1" == -(P|L|q|s|e) ]]; then
                builtin cd "$@"
            else
                __zoxide_z "$@"
            fi
        }
        z()  { cd "$@"; }
        zi() { __zoxide_zi "$@"; }
    fi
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
        b64=$(command base64)
        b64="${b64//[$'\r\n']/}"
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
unalias ff 2>/dev/null || true
if (( $+commands[fastfetch] )); then
    alias ff="fastfetch"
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
        local tmp="" cwd="" REPLY=""
        _cli_mktemp "yazi-cwd" || return 1
        tmp="$REPLY"
        {
            command yazi --cwd-file="$tmp" "$@"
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
    _cli_source_init atuin atuin init zsh --disable-up-arrow || true
fi

# fzf: safe previews (fifo/binary/leading-dash safe, multi-terminal images)
if (( $+commands[fzf] )); then
    _cli_source_init fzf fzf --zsh || true

    # omit --follow by default so symlinks into /nix/store or network mounts do not freeze ctrl-t
    if (( $+commands[fd] )); then
        export FZF_DEFAULT_COMMAND="fd --type f --strip-cwd-prefix --hidden --exclude .git"
        export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
        export FZF_ALT_C_COMMAND="fd --type d --strip-cwd-prefix --hidden --exclude .git"
    elif (( $+commands[rg] )); then
        export FZF_DEFAULT_COMMAND="rg --files --hidden --glob '!.git'"
        export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
    fi

    if [[ "${FZF_DEFAULT_OPTS-}" != *"--layout="* ]]; then
        export FZF_DEFAULT_OPTS="--height 40% --layout=reverse --border=none --info=inline ${FZF_DEFAULT_OPTS-}"
    fi

    _cli_p_icons="auto"
    (( $+functions[_cli_is_ascii] )) && _cli_is_ascii && _cli_p_icons="never"

    # preview runs under sh; always guard with --, check file type to avoid fifo hangs and binary dumps
    export FZF_CTRL_T_OPTS="--preview 'p={}; if [ -L \"\$p\" ] && [ ! -e \"\$p\" ]; then printf \"broken symlink -> %s\\n\" \"\$(readlink -- \"\$p\" 2>/dev/null)\"; elif [ -d \"\$p\" ]; then eza --tree --level=2 --icons=${_cli_p_icons} --color=always -- \"\$p\" 2>/dev/null || ls -la -- \"\$p\"; elif [ ! -f \"\$p\" ]; then ls -ld -- \"\$p\"; else case \"\$p\" in *.png|*.PNG|*.jpg|*.JPG|*.jpeg|*.JPEG|*.webp|*.WEBP|*.gif|*.GIF|*.avif|*.AVIF|*.bmp|*.BMP) if [ -n \"\${KITTY_WINDOW_ID:-}\${GHOSTTY_RESOURCES_DIR:-}\" ] && command -v kitten >/dev/null 2>&1; then kitten icat --clear --transfer-mode=memory --unicode-placeholder --stdin=no --place=\"\${FZF_PREVIEW_COLUMNS:-60}x\${FZF_PREVIEW_LINES:-20}@0x0\" -- \"\$p\"; elif command -v chafa >/dev/null 2>&1; then chafa -s \"\${FZF_PREVIEW_COLUMNS:-60}x\${FZF_PREVIEW_LINES:-20}\" -- \"\$p\"; elif command -v file >/dev/null 2>&1; then file -b -- \"\$p\"; else ls -lh -- \"\$p\"; fi ;; *) if command -v bat >/dev/null 2>&1; then bat --style=numbers --color=always --line-range :100 -- \"\$p\"; elif command -v file >/dev/null 2>&1; then if file -b --mime-encoding -- \"\$p\" 2>/dev/null | grep -qv binary; then head -n 100 -- \"\$p\"; else file -b -- \"\$p\"; fi; elif [ ! -s \"\$p\" ] || LC_ALL=C grep -Iq . -- \"\$p\" 2>/dev/null; then head -n 100 -- \"\$p\"; else printf \"binary file: \"; ls -lh -- \"\$p\"; fi ;; esac; fi' --bind 'ctrl-/:toggle-preview'"

    export FZF_ALT_C_OPTS="--preview 'eza --tree --level=2 --icons=${_cli_p_icons} --color=always -- {} 2>/dev/null || ls -la -- {}'"

    unset _cli_p_icons
fi

unfunction _cli_source_init 2>/dev/null || true
