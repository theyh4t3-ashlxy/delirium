# dnd: do not disturb mode controller (syncs quickshell settings.conf and GNOME banners)

dnd() {
    local arg="${1:-toggle}"
    local state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell"
    local conf_file="$state_dir/settings.conf"
    local in_gnome=0
    [[ "${XDG_CURRENT_DESKTOP:l}" == *gnome* ]] && in_gnome=1

    [[ -d "$state_dir" ]] || command mkdir -p "$state_dir"
    [[ -f "$conf_file" ]] || touch "$conf_file"

    local current_dnd="false"
    if (( in_gnome )) && (( $+commands[gsettings] )); then
        local banners
        banners=$(gsettings get org.gnome.desktop.notifications show-banners 2>/dev/null || true)
        [[ "$banners" == "false" ]] && current_dnd="true"
    elif grep -Eq '^dnd=(true|1)\s*$' "$conf_file" 2>/dev/null; then
        current_dnd="true"
    fi

    _dnd_write_conf() {
        local val="$1"
        local tmp_conf
        tmp_conf=$(mktemp "${conf_file}.XXXXXX") || return 1
        if [[ -s "$conf_file" ]]; then
            awk -v v="$val" '
                BEGIN { done = 0 }
                /^dnd=/ { print "dnd=" v; done = 1; next }
                { print }
                END { if (!done) print "dnd=" v }
            ' "$conf_file" > "$tmp_conf"
        else
            print -r -- "dnd=${val}" > "$tmp_conf"
        fi
        mv -f -- "$tmp_conf" "$conf_file"
    }

    case "$arg" in
        on|enable|1)
            _dnd_write_conf "true"
            (( $+commands[gsettings] )) && gsettings set org.gnome.desktop.notifications show-banners false 2>/dev/null || true
            print -P "%F{magenta}󰂛 dnd enabled%f - %F{dim}notification toasts silenced%f"
            ;;
        off|disable|0)
            _dnd_write_conf "false"
            (( $+commands[gsettings] )) && gsettings set org.gnome.desktop.notifications show-banners true 2>/dev/null || true
            print -P "%F{green}󰂚 dnd disabled%f - %F{dim}notification toasts active%f"
            ;;
        status)
            if [[ "$current_dnd" == "true" ]]; then
                print -P "%F{magenta}󰂛 dnd is active%f (%F{dim}toasts muted%f)"
            else
                print -P "%F{green}󰂚 dnd is inactive%f (%F{dim}toasts unmuted%f)"
            fi
            ;;
        toggle)
            if [[ "$current_dnd" == "true" ]]; then
                dnd off
            else
                dnd on
            fi
            ;;
        *)
            print -P "%F{3}󰀦 usage: dnd [toggle|on|off|status]%f" >&2
            return 1
            ;;
    esac
}
