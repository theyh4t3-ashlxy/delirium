# interactive file, directory, archive, search, and bookmark utilities

# cd into a folder or clone a repository and enter it
take() {
    if [[ -z "$1" ]]; then
        print -P "%F{3}󰀦 usage: take <dir | repo-url>%f"
        return 1
    fi
    local target="$1"
    if [[ "$target" =~ ^(https?://|git@|ssh://) ]]; then
        git clone "$target" || return 1
        local dir="${target:t}"
        dir="${dir%.git}"
        builtin cd "$dir"
    elif [[ "$target" =~ ^(github\.com|gitlab\.com|codeberg\.org)/.+ ]]; then
        git clone "https://$target" || return 1
        local dir="${target:t}"
        dir="${dir%.git}"
        builtin cd "$dir"
    else
        mkdir -p -- "$target" && cd -- "$target"
    fi
}
alias mkcd="take"

# touch with automatic parent directory creation
mkfile() {
    if [[ -z "$1" ]]; then
        print -P "%F{3}󰀦 usage: mkfile <path/to/file>%f"
        return 1
    fi
    mkdir -p -- "${1:h}" && touch -- "$1" && print -P "%F{2}󰄲 created:%f $1"
}

# climb out of nested directories by level count or ancestor name
up() {
    local arg="${1:-1}"
    if [[ "$arg" =~ ^[0-9]+$ ]]; then
        local p=""
        local -i i
        for (( i=0; i<arg; i++ )); do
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
    print -P "%F{1}󰅚 no ancestor matching:%f $arg"
    return 1
}

..() { up "$@"; }

# audit PATH entries
path() {
    print -P "%F{5}󰄛 system PATH ($#path entries):%f"
    local idx=1
    for p in "${path[@]}"; do
        if [[ -d "$p" ]]; then
            print -P "  %F{8}[$idx]%f %F{6}${p}%f"
        else
            print -P "  %F{8}[$idx]%f %F{1}${p}%f %F{8}(missing)%f"
        fi
        (( idx++ ))
    done
}

# unpack any common archive format cleanly
extract() {
    if [[ $# -eq 0 ]]; then
        print -P "%F{3}󰀦 usage: extract <archive...>%f"
        return 1
    fi
    local f target rc=0
    for f in "$@"; do
        if [[ ! -f "$f" ]]; then
            print -P "%F{1}󰅚 not found:%f $f"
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
                print -P "%F{1}󰅚 unknown archive format:%f $f"
                rc=1
                ;;
        esac
    done
    return $rc
}
alias ex="extract"

# interactive live ripgrep search with fzf + bat preview
fif() {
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
    local root="${1:-.}"
    local file
    local prev='case "{}" in *.png|*.PNG|*.jpg|*.JPG|*.jpeg|*.JPEG|*.webp|*.WEBP|*.gif|*.GIF|*.avif|*.AVIF|*.bmp) if [ -n "${KITTY_WINDOW_ID:-}" ] && command -v kitten >/dev/null 2>&1; then kitten icat --clear --transfer-mode=memory --unicode-placeholder --stdin=no --place="${FZF_PREVIEW_COLUMNS}x${FZF_PREVIEW_LINES}@0x0" -- {}; else file -b -- {}; fi ;; *) bat --style=numbers --color=always --line-range :100 -- {} 2>/dev/null || head -n 100 -- {} ;; esac'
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
    local d="${XDG_DATA_HOME:-$HOME/.local/share}/quicknav/marks"
    [[ -d "$d" ]] || command mkdir -p "$d"
    print -r -- "$d"
}

mark() {
    local mdir name target="${PWD}"
    mdir=$(_quicknav_dir)
    name="${1:-${PWD:t}}"
    name="${name//\//-}"
    ln -sfn -- "$target" "$mdir/$name"
    print -P "%F{2}󰄲 marked:%f %F{5}${name}%f -> %F{8}${target}%f"
}

unmark() {
    local mdir name="${1:-}"
    mdir=$(_quicknav_dir)
    [[ -n "$name" ]] || { print -P "%F{3}󰀦 usage: unmark <bookmark>%f"; return 1; }
    if [[ -L "$mdir/$name" || -e "$mdir/$name" ]]; then
        command rm -f -- "$mdir/$name"
        print -P "%F{3}󰀦 unmarked:%f %F{5}${name}%f"
    else
        print -P "%F{5}󰅚 bookmark not found:%f ${name}"
        return 1
    fi
}

marks() {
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
        print -P "  %F{6}${(r:16:)name}%f -> %F{8}${target}%f"
    done
}

jump() {
    local mdir name="${1:-}"
    mdir=$(_quicknav_dir)
    if [[ -z "$name" ]]; then
        if (( $+commands[fzf] )); then
            local -a names=("$mdir"/*(N:t))
            (( ${#names} )) || { marks; return 0; }
            name=$(printf "%s\n" "${names[@]}" | FZF_MDIR="$mdir" fzf --header="[jump to bookmark]" --preview='p=$(readlink -- "$FZF_MDIR"/{}); eza --icons --color=always -- "$p" 2>/dev/null || ls -- "$p"' --reverse --height=45%)
            [[ -z "$name" ]] && return 0
        else
            marks
            return 0
        fi
    fi

    local dest="$mdir/$name"
    if [[ -d "$dest" ]]; then
        cd -- "${dest:A}"
    else
        print -P "%F{5}󰅚 bookmark '${name}' does not exist%f"
        return 1
    fi
}

# developer & system helpers
scratch() {
    local sdir="${XDG_DATA_HOME:-$HOME/.local/share}/zsh/scratch"
    command mkdir -p "$sdir"
    local sfile="$sdir/scratch_$(date +%Y%m%d_%H%M%S).md"
    ${EDITOR:-micro} "$sfile"
    [[ ! -s "$sfile" ]] && command rm -f -- "$sfile"
}

# list most recently modified files under current or target dir
recent() {
    local count=15 target="."
    if [[ "${1:-}" == <-> ]]; then
        count="$1"
        target="${2:-.}"
    elif [[ -n "${1:-}" ]]; then
        target="$1"
        [[ "${2:-}" == <-> ]] && count="$2"
    fi
    if (( $+commands[eza] )); then
        eza -al --sort=modified --reverse --color=always --icons=auto "$target" 2>/dev/null | head -n "$(( count + 1 ))"
    else
        ls -lht --color=auto "$target" | head -n "$(( count + 1 ))"
    fi
}
