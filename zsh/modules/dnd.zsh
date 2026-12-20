# dnd: do not disturb mode controller (syncs quickshell settings.conf and GNOME banners)

dnd() {
    local arg="${1:-toggle}"
    local state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell"
    local conf_file="$state_dir/settings.conf"
    local in_gnome=0
    [[ "${XDG_CURRENT_DESKTOP:l}" == *gnome* ]] && in_gnome=1

    local current_dnd="false"
    if (( in_gnome )) && (( $+commands[gsettings] )); then
        local banners
        banners=$(gsettings get org.gnome.desktop.notifications show-banners 2>/dev/null || true)
        [[ "$banners" == "false" ]] && current_dnd="true"
    elif [[ -f "$conf_file" ]] && grep -Eq '^dnd=(true|1)\s*$' "$conf_file" 2>/dev/null; then
        current_dnd="true"
    fi

    local new_val=""
    case "$arg" in
        on|enable|1)   new_val="true" ;;
        off|disable|0) new_val="false" ;;
        status)
            if [[ "$current_dnd" == "true" ]]; then
                print -P "%F{magenta}󰂛 dnd is active%f (%F{dim}toasts muted%f)"
            else
                print -P "%F{green}󰂚 dnd is inactive%f (%F{dim}toasts unmuted%f)"
            fi
            return 0
            ;;
        toggle)
            [[ "$current_dnd" == "true" ]] && new_val="false" || new_val="true"
            ;;
        *)
            print -P "%F{3}󰀦 usage: dnd [toggle|on|off|status]%f" >&2
            return 1
            ;;
    esac

    [[ -d "$state_dir" ]] || command mkdir -p "$state_dir"
    local tmp_conf
    tmp_conf=$(mktemp "${conf_file}.XXXXXX") || return 1
    if [[ -s "$conf_file" ]]; then
        awk -v v="$new_val" '
            BEGIN { done = 0 }
            /^dnd=/ { print "dnd=" v; done = 1; next }
            { print }
            END { if (!done) print "dnd=" v }
        ' "$conf_file" > "$tmp_conf"
    else
        print -r -- "dnd=${new_val}" > "$tmp_conf"
    fi
    mv -f -- "$tmp_conf" "$conf_file"

    if [[ "$new_val" == "true" ]]; then
        (( $+commands[gsettings] )) && gsettings set org.gnome.desktop.notifications show-banners false 2>/dev/null || true
        print -P "%F{magenta}󰂛 dnd enabled%f - %F{dim}notification toasts silenced%f"
    else
        (( $+commands[gsettings] )) && gsettings set org.gnome.desktop.notifications show-banners true 2>/dev/null || true
        print -P "%F{green}󰂚 dnd disabled%f - %F{dim}notification toasts active%f"
    fi
}
