# dnd: do not disturb mode controller (syncs quickshell settings.conf and GNOME banners)
zmodload -i zsh/system 2>/dev/null || true

dnd() {
    emulate -L zsh
    unsetopt xtrace
    setopt extended_glob
    local arg="${1:-toggle}"
    local state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell"
    local conf_file="$state_dir/settings.conf"
    local -i in_gnome=0
    [[ "${XDG_CURRENT_DESKTOP:l}" == *gnome* ]] && in_gnome=1

    local current_dnd="false" line=""
    if (( in_gnome )) && (( $+commands[gsettings] )); then
        local banners
        banners=$(gsettings get org.gnome.desktop.notifications show-banners 2>/dev/null || true)
        [[ "$banners" == "false" ]] && current_dnd="true"
    elif [[ -f "$conf_file" && -r "$conf_file" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            line="${line%$'\r'}"
            if [[ "$line" == dnd=(true|1)[[:space:]]# ]]; then
                current_dnd="true"
                break
            fi
        done < "$conf_file"
    fi

    local new_val=""
    case "$arg" in
        on|enable|1)   new_val="true" ;;
        off|disable|0) new_val="false" ;;
        status)
            if [[ "$current_dnd" == "true" ]]; then
                print -P "%F{magenta}󰂛 dnd is active%f (%F{8}toasts muted%f)"
            else
                print -P "%F{green}󰂚 dnd is inactive%f (%F{8}toasts unmuted%f)"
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

    [[ -d "$state_dir" ]] || command mkdir -m 0700 -p -- "$state_dir"
    local -a out_lines=()
    local -i found_dnd=0
    if [[ -s "$conf_file" && -r "$conf_file" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            line="${line%$'\r'}"
            if [[ "$line" == dnd=* ]]; then
                out_lines+=( "dnd=${new_val}" )
                found_dnd=1
            else
                out_lines+=( "$line" )
            fi
        done < "$conf_file"
    fi
    (( found_dnd )) || out_lines+=( "dnd=${new_val}" )

    local tmp_conf=""
    local -i fd=0 tries=0 pid=${sysparams[pid]:-$$}
    if (( $+builtins[sysopen] )); then
        while (( ++tries <= 32 )); do
            local cand="${conf_file}.${pid}.${RANDOM}.${tries}"
            if sysopen -w -o creat,excl,trunc -m 0600 -u fd -- "$cand" 2>/dev/null; then
                tmp_conf="$cand"
                break
            fi
        done
    fi
    if [[ -z "$tmp_conf" ]]; then
        tmp_conf=$(command mktemp "${conf_file}.XXXXXX") || return 1
        {
            print -rl -- "${out_lines[@]}" > "$tmp_conf" || return 1
            command mv -f -- "$tmp_conf" "$conf_file" || return 1
            tmp_conf=""
        } always {
            [[ -n "$tmp_conf" ]] && command rm -f -- "$tmp_conf" 2>/dev/null || true
        }
    else
        {
            print -rl -u "$fd" -- "${out_lines[@]}" || return 1
            exec {fd}>&-
            fd=0
            command mv -f -- "$tmp_conf" "$conf_file" || return 1
            tmp_conf=""
        } always {
            (( fd > 0 )) && exec {fd}>&-
            [[ -n "$tmp_conf" ]] && command rm -f -- "$tmp_conf" 2>/dev/null || true
        }
    fi

    if [[ "$new_val" == "true" ]]; then
        (( $+commands[gsettings] )) && gsettings set org.gnome.desktop.notifications show-banners false 2>/dev/null || true
        print -P "%F{magenta}󰂛 dnd enabled%f - %F{8}notification toasts silenced%f"
    else
        (( $+commands[gsettings] )) && gsettings set org.gnome.desktop.notifications show-banners true 2>/dev/null || true
        print -P "%F{green}󰂚 dnd disabled%f - %F{8}notification toasts active%f"
    fi
}
