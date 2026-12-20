#!/usr/bin/env zsh
# Write content atomically inside Quickshell XDG dirs, safely breaking /nix/store symlinks
unalias -m '*' 2>/dev/null || true
emulate -R zsh
setopt ERR_EXIT NO_UNSET PIPE_FAIL

target="${1-}"
has_content=$(( $# >= 2 ))
content="${2-}"

(( has_content )) || exit 1
[[ -n "$target" && "$target" != */ && ! -d "$target" ]] || exit 1

leaf="${target:t}"
[[ -n "$leaf" && "$leaf" != "." && "$leaf" != ".." ]] || exit 1

parent="${target:h}"
[[ "$target" != */* ]] && parent="."

state_root="${${:-${XDG_STATE_HOME:-$HOME/.local/state}/quickshell}:A}"
config_root="${${:-${XDG_CONFIG_HOME:-$HOME/.config}/quickshell}:A}"
cache_root="${${:-${XDG_CACHE_HOME:-$HOME/.cache}/quickshell}:A}"

_in_allowed_root() {
    local check="${1:A}"
    local root
    for root in "$state_root" "$config_root" "$cache_root"; do
        if [[ "$check" == "$root" || "$check" == "$root"/* ]]; then
            return 0
        fi
    done
    return 1
}

# Confine before creating directories or removing any symlink
_in_allowed_root "$parent" || exit 1

# Break /nix/store symlinks (even dangling ones), refuse all other symlinks
if [[ -L "$target" ]]; then
    raw_link=$(readlink -- "$target" 2>/dev/null || true)
    if [[ "$raw_link" == /nix/store/* || "${target:A}" == /nix/store/* ]]; then
        rm -f -- "$target" || exit 1
    else
        exit 1
    fi
fi

mkdir -p -- "$parent" || exit 1
real_parent="${parent:A}"
_in_allowed_root "$real_parent" || exit 1

# Refuse writing through a leaf symlink that appeared after confinement
[[ ! -L "${real_parent}/${leaf}" ]] || exit 1

tmpfile=""
trap '[[ -n "$tmpfile" ]] && rm -f -- "$tmpfile" 2>/dev/null || true' EXIT INT TERM
tmpfile=$(mktemp -- "${real_parent}/.write.XXXXXX")

if [[ "$leaf" == "settings.conf" ]]; then
    chmod 0600 -- "$tmpfile"
elif [[ -e "${real_parent}/${leaf}" ]]; then
    chmod --reference="${real_parent}/${leaf}" -- "$tmpfile" 2>/dev/null || chmod 0644 -- "$tmpfile"
else
    chmod 0644 -- "$tmpfile"
fi

print -rn -- "$content" >| "$tmpfile"
mv -f -- "$tmpfile" "${real_parent}/${leaf}"
tmpfile=""
