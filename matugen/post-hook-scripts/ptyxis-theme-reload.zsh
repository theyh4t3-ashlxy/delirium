#!/usr/bin/env zsh
# ptyxis-theme-reload.zsh - sync Ptyxis palette dconf key on wallpaper change

if [[ ! -f /.flatpak-info ]] && [[ "${DBUS_SESSION_BUS_ADDRESS:-}" == *"/run/flatpak/bus"* || -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
    _host_bus="${XDG_RUNTIME_DIR:-/run/user/$UID}/bus"
    [[ -S "$_host_bus" ]] && export DBUS_SESSION_BUS_ADDRESS="unix:path=$_host_bus"
fi

(( $+commands[dconf] )) || exit 0

uuid=$(dconf read /org/gnome/Ptyxis/default-profile-uuid | tr -d "' \t\r\n")
[[ "$uuid" =~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$|^[0-9a-fA-F]{32}$' ]] || exit 0

key="/org/gnome/Ptyxis/Profiles/${uuid}/palette"
cur=$(dconf read "$key")
if [[ "$cur" == "'matugen'" ]]; then
    # only pulse when ptyxis is actually running so open tabs pick up the updated palette file
    if pgrep -x ptyxis >/dev/null 2>&1; then
        dconf write "$key" "'gnome'"
        sleep 0.05
        dconf write "$key" "'matugen'"
    fi
else
    dconf write "$key" "'matugen'"
fi
