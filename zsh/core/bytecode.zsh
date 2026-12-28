# recursive .zwc bytecode compiler & cache purge helpers
zrecompile() {
    emulate -L zsh
    setopt extended_glob
    local zdir="${XDG_CONFIG_HOME:-$HOME/.config}/zsh"
    local pdir="${XDG_DATA_HOME:-$HOME/.local/share}/zsh/plugins"
    local cdir="${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
    local -i count=0
    local f
    for f in "$zdir"/**/*.zsh(N); do
        [[ "$f" == *"/tests/"* || "$f" == *"/py/"* ]] && continue
        zcompile -R "$f" 2>/dev/null && (( ++count ))
    done
    for f in "$pdir"/**/*.zsh(N); do
        [[ "$f" == *"test-data"* || "$f" == *"/tests/"* ]] && continue
        zcompile -R "$f" 2>/dev/null && (( ++count ))
    done
    for f in "$cdir"/*.zsh(N); do
        zcompile -R "$f" 2>/dev/null && (( ++count ))
    done
    local zcomp="$cdir/zcompdump-${ZSH_VERSION}"
    [[ -f "$zcomp" ]] && zcompile -R "$zcomp" 2>/dev/null
    print -P "%F{green}󰄲 compiled ${count} scripts into fresh .zwc bytecode%f"
}

# wipe all .zwc bytecode caches if anything gets cursed
zclean() {
    emulate -L zsh
    local zdir="${XDG_CONFIG_HOME:-$HOME/.config}/zsh"
    local pdir="${XDG_DATA_HOME:-$HOME/.local/share}/zsh/plugins"
    local cdir="${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
    command rm -f -- "$zdir"/**/*.zwc(N) "$pdir"/**/*.zwc(N) "$cdir"/*.zwc(N)
    print -P "%F{yellow}󰀦 purged all .zwc bytecode caches%f"
}

alias zwc="zrecompile"
alias unzwc="zclean"
