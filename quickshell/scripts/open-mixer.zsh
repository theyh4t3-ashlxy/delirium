#!/usr/bin/env zsh
# Fallback runner for external audio control panel
mixers=(pavucontrol pwvucontrol pwcc pipewire-control-center easyeffects helvum)

for mixer in "${mixers[@]}"; do
    if (( $+commands[$mixer] )); then
        exec "$mixer" "$@"
    fi
done

if (( $+commands[notify-send] )); then
    notify-send -a "Volume Mixer" "no external mixer installed" \
        "use the inline volume card or add pavucontrol / pwvucontrol to configuration.nix"
fi
print -u2 "no external mixer found (${mixers[*]})"
exit 1
