# completion styles, fpath registration, cached compinit, and ijkl menu navigation
local _zcomp_root="${0:A:h:h}"

# ansi-indexed ls colors (zero-fork, follows matugen kitty dark/light reloads)
if [[ -z "${LS_COLORS:-}" ]]; then
    export LS_COLORS='di=1;34:ln=36:so=35:pi=33:ex=32:bd=1;33:cd=1;33:su=37;41:sg=30;43:tw=30;42:ow=34;42:or=31;1:mi=31;1:*.tar=31:*.tgz=31:*.zip=31:*.7z=31:*.rar=31:*.gz=31:*.bz2=31:*.xz=31:*.zst=31:*.png=35:*.jpg=35:*.jpeg=35:*.webp=35:*.gif=35:*.avif=35:*.svg=35:*.mp4=35:*.mkv=35:*.webm=35:*.nix=36:*.qml=34:*.zsh=32:*.sh=32:*.py=33:*.md=37:*.json=33:*.toml=33:*.lua=34'
fi

zstyle ':completion:*' use-cache on
zstyle ':completion:*' cache-path "${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
zstyle ':completion:*' rehash true

local _zc_no_color=0
[[ -n "${NO_COLOR-}" || "${TERM-}" == dumb ]] && _zc_no_color=1

# category headers styled with matugen ansi accents (respects PROMPT_ASCII and NO_COLOR)
local _zc_arrow='󰅂'
if [[ "${(L)PROMPT_ASCII:-auto}" == (true|1|yes|on) ]] ||
   [[ "${(L)PROMPT_ASCII:-auto}" == auto && "${TERM-}" == (linux|dumb|vt100|vt220|cons25) ]]; then
    _zc_arrow='>'
fi
zstyle ':completion:*' verbose yes
if (( _zc_no_color )); then
    zstyle ':completion:*:*:*:*:descriptions' format "${_zc_arrow} %d"
    zstyle ':completion:*:messages' format "${_zc_arrow} %d"
    zstyle ':completion:*:warnings' format "${_zc_arrow} no matches found: %d"
    zstyle ':completion:*:corrections' format "${_zc_arrow} %d (errors: %e)"
    zstyle ':completion:*' list-colors "ma=7"
else
    zstyle ':completion:*:*:*:*:descriptions' format "%F{cyan}${_zc_arrow} %d%f"
    zstyle ':completion:*:messages' format "%F{yellow}${_zc_arrow} %d%f"
    zstyle ':completion:*:warnings' format "%F{5}${_zc_arrow} no matches found: %d%f"
    zstyle ':completion:*:corrections' format "%F{green}${_zc_arrow} %d (errors: %e)%f"
    zstyle ':completion:*' list-colors "ma=7" "${(s.:.)LS_COLORS}"
fi
zstyle ':completion:*' group-name ''
zstyle ':completion:*' squeeze-slashes true
zstyle ':completion:*' special-dirs ..
zstyle ':completion:*' complete-options true
zstyle ':completion:*:cd:*' tag-order local-directories directory-stack path-directories
zstyle ':completion:*:cd:*' ignore-parents parent pwd
zstyle ':completion:*:manuals' separate-sections true
zstyle ':completion:*:manuals.*' insert-sections true
zstyle ':completion:*' list-prompt '%S%l (%p)%s'
zstyle ':completion:*' select-prompt '%S%l (%p)%s'

# case-insensitive + partial-word + substring matching
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=*' 'l:|=* r:|='

# ijkl menu navigation
zstyle ':completion:*' menu select
zmodload -i zsh/complist
bindkey -M menuselect 'i' up-line-or-history
bindkey -M menuselect 'k' down-line-or-history
bindkey -M menuselect 'j' backward-char
bindkey -M menuselect 'l' forward-char
bindkey -M menuselect '^[[Z' reverse-menu-complete

# process list formatting so kill is interactive
zstyle ':completion:*:*:*:*:processes' command "ps -u ${EUID:-$USER} -o pid,user,%cpu,%mem,command -w"
zstyle ':completion:*:*:kill:*' menu yes select
zstyle ':completion:*:*:kill:*' force-list always
if (( _zc_no_color )); then
    zstyle ':completion:*:*:kill:*:processes' list-colors ''
else
    zstyle ':completion:*:*:kill:*:processes' list-colors '=(#b) #([0-9]#)*=0=01;31'
fi

# skip user-writable plugin completions when running as root
local _pdir=""
if (( EUID != 0 )); then
    _pdir="${XDG_DATA_HOME:-$HOME/.local/share}/zsh/plugins"
    if [[ ! -d "$_pdir/zsh-completions" && -o interactive ]] && (( $+commands[git] )); then
        command mkdir -p "$_pdir"
        if [[ -w "$_pdir" ]]; then
            print -P "%F{cyan}󰄛 grabbing plugin:%f %F{green}zsh-completions%f..."
            GIT_TERMINAL_PROMPT=0 timeout 8 git clone --depth 1 "https://github.com/zsh-users/zsh-completions.git" "$_pdir/zsh-completions" >/dev/null 2>&1 || true
        fi
    fi
    if [[ -d "$_pdir/zsh-completions/src" ]] && (( ! ${fpath[(Ie)$_pdir/zsh-completions/src]} )); then
        fpath=("$_pdir/zsh-completions/src" $fpath)
    fi
fi

# custom completions for dotfiles scripts and missing daily tools
local _compdir="${_zcomp_root}/completions"
if [[ -d "$_compdir" ]] && (( ! ${fpath[(Ie)$_compdir]} )); then
    fpath=("$_compdir" $fpath)
fi

autoload -Uz compinit
local zcomp_dir="${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
[[ -d "$zcomp_dir" ]] || command mkdir -p "$zcomp_dir"

local -a _compinit_flags=()
(( EUID == 0 )) && _compinit_flags=(-u)

# rebuild zcompdump when older than 24h or when any file in completions/ changed (zero-fork via zstat)
local zcomp="$zcomp_dir/zcompdump-${ZSH_VERSION}"
local -i _zc_rebuild=0 _zc_mtime=0
if [[ ! -f "$zcomp" ]]; then
    _zc_rebuild=1
elif zmodload -F zsh/stat b:zstat 2>/dev/null && zmodload -i zsh/datetime 2>/dev/null; then
    if ! zstat -A _zc_stat +mtime -- "$zcomp" 2>/dev/null; then
        _zc_rebuild=1
    else
        _zc_mtime=${_zc_stat[1]:-0}
        (( EPOCHSECONDS - _zc_mtime >= 86400 )) && _zc_rebuild=1
    fi
    unset _zc_stat
elif [[ -z ${zcomp}(#qN.mh-24) ]]; then
    _zc_rebuild=1
fi
if (( ! _zc_rebuild )) && [[ -d "$_compdir" ]]; then
    if [[ "$_compdir" -nt "$zcomp" ]]; then
        _zc_rebuild=1
    else
        local _zcf
        for _zcf in "$_compdir"/_*(N); do
            if [[ "$_zcf" -nt "$zcomp" ]]; then
                _zc_rebuild=1
                break
            fi
        done
        unset _zcf
    fi
fi

if (( _zc_rebuild )); then
    compinit "${_compinit_flags[@]}" -d "$zcomp"
    touch "$zcomp"
    { zcompile -R "$zcomp" } >/dev/null 2>&1 &!
else
    compinit "${_compinit_flags[@]}" -C -d "$zcomp"
    if [[ ! -f "${zcomp}.zwc" || "$zcomp" -nt "${zcomp}.zwc" ]]; then
        { zcompile -R "$zcomp" } >/dev/null 2>&1 &!
    fi
fi

# keep custom helpers ahead of nmh/vi builtins and bind wrapper functions
if (( $+functions[compdef] )); then
    compdef _pick pick 2>/dev/null || true
    compdef _dots_helpers ex mark 2>/dev/null || true
    (( $+commands[eza] && $+_comps[eza] )) && compdef _eza l la ll lt Rlah tree 2>/dev/null || true
    (( $+commands[bat] && $+_comps[bat] )) && compdef _bat b batp preview 2>/dev/null || true
fi

unset _zcomp_root _zc_no_color _zc_arrow _pdir _compdir _compinit_flags zcomp_dir zcomp _zc_rebuild _zc_mtime
