# interactive file, directory, archive, search, and bookmark utilities
zmodload -i zsh/datetime 2>/dev/null || true

# cd into a folder or clone a repository and enter it
take() {
    emulate -L zsh
    unsetopt xtrace
    if [[ -z "${1:-}" ]]; then
        print -P "%F{3}󰀦 usage: take <dir | repo-url>%f"
        return 1
    fi
    local target="$1" url=""
    if [[ "$target" =~ ^(https?://|git@|ssh://) ]]; then
        url="$target"
    elif [[ "$target" =~ ^(github\.com|gitlab\.com|codeberg\.org)/.+ ]]; then
        url="https://$target"
    fi
    if [[ -n "$url" ]]; then
        git clone -- "$url" || return 1
        local dir="${target:t}"
        dir="${dir%.git}"
        builtin cd -- "$dir"
    else
        command mkdir -p -- "$target" && cd -- "$target"
    fi
}
alias mkcd="take"

# touch with automatic parent directory creation
mkfile() {
    emulate -L zsh
    unsetopt xtrace
    if [[ -z "${1:-}" ]]; then
        print -P "%F{3}󰀦 usage: mkfile <path/to/file>%f"
        return 1
    fi
    command mkdir -p -- "${1:h}" && touch -- "$1" && {
        print -Pn "%F{2}󰄲 created:%f "
        print -r -- "$1"
    }
}

# climb out of nested directories by level count or ancestor name
up() {
    emulate -L zsh
    unsetopt xtrace
    local arg="${1:-1}"
    if [[ "$arg" == <-> ]]; then
        local p=""
        local -i i n=$(( 10#$arg ))
        for (( i=0; i<n; i++ )); do
            p="../$p"
        done
        cd -- "${p:-.}"
        return $?
    fi
    local cur="$PWD" needle="${arg:l}"
    while [[ "$cur" != "/" && -n "$cur" ]]; do
        cur="${cur:h}"
        if [[ "${cur:t:l}" == *"$needle"* ]]; then
            cd -- "$cur"
            return $?
        fi
    done
    print -Pn "%F{1}󰅚 no ancestor matching:%f "
    print -r -- "$arg"
    return 1
}

..() { up "$@"; }

# audit PATH entries
path() {
    emulate -L zsh
    unsetopt xtrace
    print -P "%F{5}󰄛 system PATH ($#path entries):%f"
    local -i idx=1
    local p
    for p in "${path[@]}"; do
        if [[ -d "$p" ]]; then
            print -Pn "  %F{8}[$idx]%f %F{6}"
            print -rn -- "$p"
            print -P "%f"
        else
            print -Pn "  %F{8}[$idx]%f %F{1}"
            print -rn -- "$p"
            print -P "%f %F{8}(missing)%f"
        fi
        (( idx++ ))
    done
}

# unpack any common archive format cleanly
extract() {
    emulate -L zsh
    unsetopt xtrace
    if [[ $# -eq 0 ]]; then
        print -P "%F{3}󰀦 usage: extract <archive...>%f"
        return 1
    fi
    local f target
    local -i rc=0
    for f in "$@"; do
        if [[ ! -f "$f" ]]; then
            print -Pn "%F{1}󰅚 not found:%f "
            print -r -- "$f"
            rc=1
            continue
        fi
        target="$f"
        [[ "$target" == -* ]] && target="./$target"
        case "${f:l}" in
            *.tar.bz2|*.tbz2) tar xjf "$target" || rc=1 ;;
            *.tar.gz|*.tgz)   tar xzf "$target" || rc=1 ;;
            *.tar.xz|*.txz)   tar xJf "$target" || rc=1 ;;
            *.tar.zst|*.tzst) tar --zstd -xf "$target" || rc=1 ;;
            *.tar)            tar xf "$target" || rc=1 ;;
            *.bz2)            bunzip2 -- "$target" || rc=1 ;;
            *.gz)             gunzip -- "$target" || rc=1 ;;
            *.xz)             unxz -- "$target" || rc=1 ;;
            *.zst)            unzstd -- "$target" || rc=1 ;;
            *.zip)            unzip -- "$target" || rc=1 ;;
            *.7z)             7z x "$target" || rc=1 ;;
            *.rar)            unrar x "$target" || rc=1 ;;
            *)
                print -Pn "%F{1}󰅚 unknown archive format:%f "
                print -r -- "$f"
                rc=1
                ;;
        esac
    done
    return $rc
}
alias ex="extract"

# interactive live ripgrep search with fzf + bat preview
fif() {
    emulate -L zsh
    unsetopt xtrace
    if ! (( $+commands[rg] )) || ! (( $+commands[fzf] )); then
        print -P "%F{5}󰅚 rg or fzf missing%f"
        return 1
    fi
    local -a ed=( ${=${PREFERRED_EDITOR:-${EDITOR:-micro}}} )
    local rg_prefix="rg --column --line-number --no-heading --color=always --smart-case"
    local initial_query="${*:-}"
    local file_line
    file_line=$(
        FZF_DEFAULT_COMMAND="$rg_prefix ${(q)initial_query}" \
        fzf --ansi --disabled --query "$initial_query" \
            --header="[fif: live ripgrep · enter=open in ${ed[1]}]" \
            --bind "start:reload:$rg_prefix {q} || true" \
            --bind "change:reload:sleep 0.05; $rg_prefix {q} || true" \
            --delimiter : \
            --preview 'bat --style=numbers --color=always --highlight-line {2} -- {1}' \
            --preview-window 'right,60%,border-left,+{2}+3/3,~3'
    )
    if [[ -n "$file_line" ]]; then
        local file="${file_line%%:*}"
        local rest="${file_line#*:}"
        local line="${rest%%:*}"
        "${ed[@]}" "+${line}" -- "$file"
    fi
}

# fuzzy edit file (optionally inside a given directory, with kitty image preview)
fe() {
    emulate -L zsh
    unsetopt xtrace
    local root="${1:-.}"
    local file
    local prev='case "{}" in *.png|*.PNG|*.jpg|*.JPG|*.jpeg|*.JPEG|*.webp|*.WEBP|*.gif|*.GIF|*.avif|*.AVIF|*.bmp|*.BMP) if [ -n "${KITTY_WINDOW_ID:-}${GHOSTTY_RESOURCES_DIR:-}" ] && command -v kitten >/dev/null 2>&1; then kitten icat --clear --transfer-mode=memory --unicode-placeholder --stdin=no --place="${FZF_PREVIEW_COLUMNS:-60}x${FZF_PREVIEW_LINES:-20}@0x0" -- {}; else file -b -- {}; fi ;; *) bat --style=numbers --color=always --line-range :100 -- {} 2>/dev/null || head -n 100 -- {} ;; esac'
    if (( $+commands[fd] )); then
        file=$(fd --type f --hidden --follow --exclude .git . "$root" 2>/dev/null |
            fzf --preview "$prev" --header="[󰈙 open file in ${root}]")
    else
        file=$(fzf --walker-root="$root" --preview "$prev" --header="[󰈙 open file]")
    fi
    local -a ed=( ${=${PREFERRED_EDITOR:-${EDITOR:-micro}}} )
    [[ -n "$file" ]] && "${ed[@]}" -- "$file"
}

# quick directory bookmarks (mark / unmark / marks / jump)
_quicknav_dir() {
    emulate -L zsh
    unsetopt xtrace
    local d="${XDG_DATA_HOME:-$HOME/.local/share}/quicknav/marks"
    [[ -d "$d" ]] || command mkdir -p "$d"
    print -r -- "$d"
}

mark() {
    emulate -L zsh
    unsetopt xtrace
    local mdir name target="${PWD}"
    mdir=$(_quicknav_dir)
    name="${1:-${PWD:t}}"
    name="${name//\//-}"
    if [[ -z "$name" || "$name" == "." || "$name" == ".." ]]; then
        print -P "%F{3}󰀦 usage: mark <name> (required at /)%f"
        return 1
    fi
    ln -sfn -- "$target" "$mdir/$name"
    print -Pn "%F{2}󰄲 marked:%f %F{5}"
    print -rn -- "$name"
    print -Pn "%f -> %F{8}"
    print -rn -- "$target"
    print -P "%f"
}

unmark() {
    emulate -L zsh
    unsetopt xtrace
    local mdir name="${1:-}"
    mdir=$(_quicknav_dir)
    [[ -n "$name" && "$name" != */* && "$name" != "." && "$name" != ".." ]] || { print -P "%F{3}󰀦 usage: unmark <bookmark>%f"; return 1; }
    if [[ -L "$mdir/$name" || -e "$mdir/$name" ]]; then
        command rm -f -- "$mdir/$name"
        print -Pn "%F{3}󰀦 unmarked:%f %F{5}"
        print -rn -- "$name"
        print -P "%f"
    else
        print -Pn "%F{5}󰅚 bookmark not found:%f "
        print -r -- "$name"
        return 1
    fi
}

marks() {
    emulate -L zsh
    unsetopt xtrace
    local mdir l name target
    mdir=$(_quicknav_dir)
    local -a list=("$mdir"/*(N))
    if (( ! ${#list} )); then
        print -P "%F{8}no directory bookmarks saved (use 'mark [name]')%f"
        return 0
    fi
    print -P "%F{5}󰄛 directory bookmarks:%f"
    for l in "${list[@]}"; do
        name="${l:t}"
        target="${l:A}"
        print -Pn "  %F{6}"
        print -rn -- "${(r:16:)name}"
        print -Pn "%f -> %F{8}"
        print -rn -- "$target"
        print -P "%f"
    done
}

jump() {
    emulate -L zsh
    unsetopt xtrace
    local mdir name="${1:-}"
    mdir=$(_quicknav_dir)
    if [[ -z "$name" ]]; then
        if (( $+commands[fzf] )); then
            local -a names=("$mdir"/*(N:t))
            (( ${#names} )) || { marks; return 0; }
            name=$(printf "%s\n" "${names[@]}" | FZF_MDIR="$mdir" fzf --header="[jump to bookmark]" --preview='p=$(readlink -- "$FZF_MDIR"/{}); eza --icons=auto --color=always -- "$p" 2>/dev/null || ls -- "$p"' --reverse --height=45%)
            [[ -z "$name" ]] && return 0
        else
            marks
            return 0
        fi
    fi

    if [[ "$name" == */* || "$name" == "." || "$name" == ".." ]]; then
        print -Pn "%F{5}󰅚 invalid bookmark name: "
        print -r -- "'${name}'"
        return 1
    fi

    local dest="$mdir/$name"
    if [[ -d "$dest" ]]; then
        cd -- "${dest:A}"
    else
        print -Pn "%F{5}󰅚 bookmark does not exist: "
        print -r -- "'${name}'"
        return 1
    fi
}

# developer & system helpers
scratch() {
    emulate -L zsh
    unsetopt xtrace
    local sdir="${XDG_DATA_HOME:-$HOME/.local/share}/zsh/scratch"
    command mkdir -p "$sdir"
    local ts=""
    if (( $+EPOCHSECONDS )); then
        strftime -s ts '%Y%m%d_%H%M%S' "$EPOCHSECONDS"
    else
        ts=$(command date +%Y%m%d_%H%M%S)
    fi
    local sfile="$sdir/scratch_${ts}.md"
    local -a ed=( ${=${PREFERRED_EDITOR:-${EDITOR:-micro}}} )
    "${ed[@]}" -- "$sfile"
    [[ ! -s "$sfile" ]] && command rm -f -- "$sfile"
}

# list most recently modified files under current or target dir
recent() {
    emulate -L zsh
    unsetopt xtrace
    local count=15 target="."
    if [[ "${1:-}" == <-> ]]; then
        count="$1"
        target="${2:-.}"
    elif [[ -n "${1:-}" ]]; then
        target="$1"
        [[ "${2:-}" == <-> ]] && count="$2"
    fi
    local color_opt="--color=never" icon_opt="--icons=auto"
    [[ -t 1 && -z "${NO_COLOR-}" && "${TERM-}" != dumb ]] && color_opt="--color=always"
    if [[ -n "${NO_COLOR-}" || "${TERM-}" == dumb ]] || { (( $+functions[_cli_is_ascii] )) && _cli_is_ascii; }; then
        icon_opt="--icons=never"
    fi
    if (( $+commands[eza] )); then
        command eza -al --sort=modified --reverse "$color_opt" "$icon_opt" -- "$target" 2>/dev/null | head -n "$(( count + 1 ))"
    else
        ls -lht "$color_opt" -- "$target" | head -n "$(( count + 1 ))"
    fi
}
