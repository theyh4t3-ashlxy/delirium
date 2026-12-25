#!/usr/bin/env zsh
# apply.zsh — load delirium's GNOME dconf layout and trigger Material You shell/wallpaper sync
setopt ERR_EXIT NO_UNSET PIPE_FAIL

SCRIPT_DIR="${0:A:h}"
DCONF_FILE="$SCRIPT_DIR/dconf.ini"

if ! (( $+commands[dconf] )); then
    print -u2 "dconf binary not found"
    exit 1
fi

if [[ ! -f "$DCONF_FILE" ]]; then
    print -u2 "missing $DCONF_FILE"
    exit 1
fi

BACKUP_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles-backups"
mkdir -p "$BACKUP_DIR"
dconf dump /org/gnome/ > "$BACKUP_DIR/gnome_dconf_$(date +%Y%m%d_%H%M%S).ini" 2>/dev/null || true

dconf load /org/gnome/ < "$DCONF_FILE"
print -P "%F{120}󰄲%f loaded gnome dconf profile from $DCONF_FILE"

SYNC_WP="$SCRIPT_DIR/sync-gnome-wallpapers"
if [[ -x "$SYNC_WP" && -d "$HOME/.wallpapers" ]]; then
    "$SYNC_WP" --clean >/dev/null 2>&1 || true
fi

SETTINGS_CONF="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/settings.conf"
MATUGEN_SCHEME="scheme-vibrant"
if [[ -f "$SETTINGS_CONF" ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line##[[:space:]]#}"
        if [[ "$line" == matugenScheme=* ]]; then
            val="${line#matugenScheme=}"
            val="${val##[[:space:]]#}"
            val="${val%%[[:space:]]#}"
            val="${val#\"}"; val="${val%\"}"
            val="${val#\'}"; val="${val%\'}"
            [[ -n "$val" ]] && MATUGEN_SCHEME="$val"
            break
        fi
    done < "$SETTINGS_CONF"
fi

THEME_CSS="$HOME/.local/share/themes/Matugen/gnome-shell/gnome-shell.css"
if [[ ! -f "$THEME_CSS" ]] && (( $+commands[matugen] )) && [[ -e "$HOME/.curr_wall_static.jpg" ]]; then
    matugen image "$(readlink -f "$HOME/.curr_wall_static.jpg")" -m dark -t "$MATUGEN_SCHEME" --source-color-index 0 >/dev/null 2>&1 || true
fi

HOOK_DIR="${SCRIPT_DIR:h}/matugen/post-hook-scripts"
for hook in gtk-themes-reload.zsh qt-kde-theme-reload.zsh gnome-theme-reload.zsh; do
    if [[ -x "$HOOK_DIR/$hook" ]]; then
        "$HOOK_DIR/$hook" || true
    fi
done
print -P "%F{120}󰄲%f synced matugen gnome shell, gtk, qt/kde, and wallpaper"
