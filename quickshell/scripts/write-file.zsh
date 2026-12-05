#!/usr/bin/env zsh
# Write content atomically to file, creating parent directories if needed
target="$1"
has_content=$(( $# >= 2 ))
content="${2-}"

if [[ -z "$target" ]]; then
    exit 1
fi

# Resolve parent safely even for relative filenames without a slash
parent="${target:h}"
[[ "$target" != */* ]] && parent="."

mkdir -p -- "$parent" || exit 1

# Break read-only /nix/store symlinks only; refuse overwriting arbitrary symlinks
if [[ -L "$target" ]]; then
    link_dest="${target:A}"
    if [[ "$link_dest" == /nix/store/* ]]; then
        rm -f -- "$target" || exit 1
    else
        exit 1
    fi
fi

tmpfile=$(mktemp -- "${parent}/.write.XXXXXX") || exit 1
if (( has_content )); then
    print -r -- "$content" >| "$tmpfile" || { rm -f -- "$tmpfile"; exit 1; }
else
    print -r -- "true" >| "$tmpfile" || { rm -f -- "$tmpfile"; exit 1; }
fi
mv -f -- "$tmpfile" "$target" || { rm -f -- "$tmpfile"; exit 1; }
