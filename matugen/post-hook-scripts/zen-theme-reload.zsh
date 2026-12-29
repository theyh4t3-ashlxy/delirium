#!/usr/bin/env zsh
# zen-theme-reload.zsh - sync matugen palette and zen config files into Zen profiles
setopt null_glob

dots_dir="${DOTFILES_DIR:-$HOME/.local/share/dotfiles}"
zen_src="$dots_dir/zen"
matugen_css="${XDG_CACHE_HOME:-$HOME/.cache}/matugen/zen-matugen.css"

[[ -f "$matugen_css" ]] || exit 0

copy_atomic_if_changed() {
    local src="$1" dst="$2"
    [[ -f "$src" ]] || return 0
    if [[ -f "$dst" ]] && cmp -s -- "$src" "$dst"; then
        return 0
    fi
    local dir="${dst:h}" tmp
    mkdir -p -- "$dir" || return 1
    tmp=$(mktemp "$dir/.${dst:t}.XXXXXX") || return 1
    if cp -- "$src" "$tmp" && chmod 0644 -- "$tmp" && mv -f -- "$tmp" "$dst"; then
        return 0
    fi
    rm -f -- "$tmp"
    return 1
}

profiles=(
    "$HOME"/.var/app/app.zen_browser.zen/.zen/*(/)
    "$HOME"/.zen/*(/)
)

for prof in "${profiles[@]}"; do
    [[ -f "$prof/prefs.js" ]] || continue
    mkdir -p -- "$prof/chrome" || continue
    copy_atomic_if_changed "$matugen_css" "$prof/chrome/zen-matugen.css"
    copy_atomic_if_changed "$zen_src/userChrome.css" "$prof/chrome/userChrome.css"
    copy_atomic_if_changed "$zen_src/userContent.css" "$prof/chrome/userContent.css"
    copy_atomic_if_changed "$zen_src/user.js" "$prof/user.js"
done
