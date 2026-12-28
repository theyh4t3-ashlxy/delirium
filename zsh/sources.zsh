# master modular dotfiles wiring
local zdir="${0:A:h}"

# preferences load once (safely parsed) before exports and modules
[[ -f "$zdir/settings.zsh" ]] && source "$zdir/settings.zsh"
[[ -f "$zdir/exports.zsh" ]]  && source "$zdir/exports.zsh"

# modular components in dependency order
local -a _mods=(
    core/options
    core/completion
    core/keys
    core/bytecode
    matugen
    plugins
    aliases
    tools/fs
    tools/nav
    functions/files
    functions/sys
    nuke/probe
    nuke/run
    modules/dnd
    modules/critic
    modules/help
    prompt/colors
    prompt/git
    prompt/mood
    prompt/render
    prompt/hooks
    local
)

local mod f
for mod in "${_mods[@]}"; do
    f="$zdir/$mod.zsh"
    [[ -f "$f" ]] && source "$f"
done
unset _mods mod f zdir

# interactive terminal greeting
if [[ -o interactive && -t 0 && -t 1 ]]; then
    if [[ "${SHOW_FASTFETCH:-false}" == "true" ]] && (( $+commands[fastfetch] )); then
        fastfetch
    fi

    if [[ "${SHOW_SESSION_CHECKIN:-false}" == "true" ]]; then
        (( $+functions[session_checkin] )) && session_checkin
    fi
fi
