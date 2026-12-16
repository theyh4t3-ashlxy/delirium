# completion styles, fpath registration, cached compinit, and ijkl menu navigation
local _zcomp_root="${0:A:h:h}"

zstyle ':completion:*' use-cache on
zstyle ':completion:*' cache-path "${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
zstyle ':completion:*' rehash true

# category headers styled with matugen accents
zstyle ':completion:*' verbose yes
zstyle ':completion:*:*:*:*:descriptions' format '%F{cyan}󰅂 %d%f'
zstyle ':completion:*:messages' format '%F{yellow}󰅂 %d%f'
zstyle ':completion:*:warnings' format '%F{5}󰅂 no matches found: %d%f'
zstyle ':completion:*:corrections' format '%F{green}󰅂 %d (errors: %e)%f'
zstyle ':completion:*' group-name ''

# colorize completion entries using ls colors
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"

# case-insensitive + typo correction so i dont cry when typing fast
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=*' 'l:|=* r:|='

# ijkl because hjkl is an actual war crime
zstyle ':completion:*' menu select
zmodload zsh/complist
bindkey -M menuselect 'i' up-line-or-history
bindkey -M menuselect 'k' down-line-or-history
bindkey -M menuselect 'j' backward-char
bindkey -M menuselect 'l' forward-char
bindkey -M menuselect '^[[Z' reverse-menu-complete

# process list formatting so kill is interactive
zstyle ':completion:*:*:*:*:processes' command "ps -u $USER -o pid,user,%cpu,%mem,command -w"
zstyle ':completion:*:*:kill:*:processes' list-colors '=(#b) #([0-9]#)*=0=01;31'

# register zsh-completions before compinit if already installed
local _pdir=""
if [[ -d "/home/ashley/.local/share/zsh/plugins" ]]; then
    _pdir="/home/ashley/.local/share/zsh/plugins"
else
    _pdir="${XDG_DATA_HOME:-$HOME/.local/share}/zsh/plugins"
fi
if [[ -d "$_pdir/zsh-completions/src" ]]; then
    fpath=("$_pdir/zsh-completions/src" $fpath)
fi

# custom completions for dotfiles scripts (cli, wp, settings, etc.)
local _compdir="${_zcomp_root}/completions"
[[ -d "$_compdir" ]] && fpath=("$_compdir" $fpath)

autoload -Uz compinit
local zcomp_dir="${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
[[ -d "$zcomp_dir" ]] || command mkdir -p "$zcomp_dir"

local -a _compinit_flags=()
(( EUID == 0 )) && _compinit_flags=(-u)

local zcomp="$zcomp_dir/zcompdump-${ZSH_VERSION}"
if [[ -n ${zcomp}(#qN.mh-24) ]]; then
    compinit "${_compinit_flags[@]}" -C -d "$zcomp"
else
    compinit "${_compinit_flags[@]}" -d "$zcomp"
    touch "$zcomp"
    { zcompile -R "$zcomp" } >/dev/null 2>&1 &!
fi

# ensure custom _pick wins over nmh's built-in _mh
(( $+functions[compdef] )) && compdef _pick pick color 2>/dev/null || true
unset _zcomp_root _pdir _compdir _compinit_flags zcomp_dir zcomp
