# prompt lifecycle hooks, vi-mode redraw, transient collapse, and precmd registration
_gp_preexec() {
    emulate -L zsh
    unsetopt xtrace
    # epochseconds is a read-only int, immune to seconds=0, float seconds, and locale commas
    if (( $+EPOCHSECONDS )); then
        _GP_START="$EPOCHSECONDS"
    else
        local -i now=$(( SECONDS ))
        _GP_START="$now"
    fi
    _GP_RAN=1
    return 0
}

_gp_zle_keymap_select() {
    _gp_sync_opts
    emulate -L zsh
    unsetopt xtrace
    local km="${KEYMAP:-main}"
    [[ "$km" == "$_GP_KEYMAP" ]] && return 0
    _GP_KEYMAP="$km"
    [[ "${CONTEXT-}" == start ]] || return 0
    _gp_build 1
    _gp_set_prompts
    zle .reset-prompt 2>/dev/null || zle reset-prompt 2>/dev/null || true
    return 0
}

_gp_zle_line_init() {
    _gp_sync_opts
    emulate -L zsh
    unsetopt xtrace
    local km="${KEYMAP:-main}"
    if [[ "$km" != "$_GP_KEYMAP" ]]; then
        _GP_KEYMAP="$km"
        if [[ "${CONTEXT-}" == start ]]; then
            _gp_build 1
            _gp_set_prompts
            zle .reset-prompt 2>/dev/null || zle reset-prompt 2>/dev/null || true
        fi
    fi
    return 0
}

_gp_zle_line_finish() {
    _gp_sync_opts
    emulate -L zsh
    unsetopt xtrace

    # stay out of vared, ps2 continuations, and select prompts
    [[ "${CONTEXT-}" == start ]] || return 0
    _GP_ACCEPTED=1

    if [[ "${(L)TRANSIENT_PROMPT:-false}" == true ]] && (( _GP_IS_MULTILINE )); then
        if (( _GP_OPT_PSUBST )); then
            PROMPT='${_GP_TRANSIENT_LEFT-}'
        else
            PROMPT="$_GP_TRANSIENT_LEFT"
        fi
        RPROMPT=''
        zle .reset-prompt 2>/dev/null || zle reset-prompt 2>/dev/null || true
    fi
    return 0
}

_gp_reload() {
    _gp_sync_opts
    emulate -L zsh
    unsetopt xtrace
    _GP_MOOD_KEY=""
    _GP_KEYMAP="main"
    _gp_colors
    _gp_git
    _gp_mood
    _gp_build
    _gp_set_prompts
    return 0
}

_gp_precmd() {
    local -i last_exit=$?
    _gp_sync_opts
    emulate -L zsh
    unsetopt xtrace

    if (( _GP_RAN )); then
        _GP_EXIT=$last_exit
        _GP_LAST_RAN=1
        _GP_ELAPSED=0

        if [[ -n "$_GP_START" && "$_GP_START" == <-> ]]; then
            local -i now=0
            if (( $+EPOCHSECONDS )); then
                now=$EPOCHSECONDS
            else
                now=$(( SECONDS ))
            fi
            (( _GP_ELAPSED = now - _GP_START ))
            (( _GP_ELAPSED < 0 )) && _GP_ELAPSED=0
        fi
        _GP_START=""
    elif (( last_exit == 130 )) &&
         (( ( _GP_ZLE_HOOKED && ! _GP_ACCEPTED ) || ( ! _GP_ZLE_HOOKED && ! _GP_LAST_WAS_130 ) )); then
        # mid-prompt ctrl-c skips preexec and zle-line-finish, whereas empty enter fires zle-line-finish
        _GP_EXIT=130
        _GP_LAST_RAN=0
        _GP_ELAPSED=0
    else
        _GP_EXIT=0
        _GP_LAST_RAN=0
        _GP_ELAPSED=0
    fi

    _GP_LAST_WAS_130=0
    (( _GP_EXIT == 130 )) && _GP_LAST_WAS_130=1
    _GP_KEYMAP="main"

    _gp_colors
    _gp_git
    _gp_mood
    _gp_build
    _gp_set_prompts

    _GP_RAN=0
    _GP_ACCEPTED=0
    return 0
}

if [[ -o interactive ]]; then
    setopt PROMPT_SUBST PROMPT_PERCENT
    unsetopt PROMPT_BANG

    add-zsh-hook -d preexec _gp_preexec 2>/dev/null || true
    add-zsh-hook -d precmd _gp_precmd 2>/dev/null || true

    # load zsh/zle unconditionally inside interactive shells (options[zle] is still off during .zshrc even on a tty)
    if zmodload -i zsh/zle 2>/dev/null; then
        _GP_ZLE_HOOKED=0
        zle -N _gp_zle_line_finish 2>/dev/null || true
        zle -N _gp_zle_keymap_select 2>/dev/null || true
        zle -N _gp_zle_line_init 2>/dev/null || true
        if autoload -Uz add-zle-hook-widget 2>/dev/null; then
            add-zle-hook-widget -d zle-line-finish _gp_zle_line_finish 2>/dev/null || true
            add-zle-hook-widget -d zle-keymap-select _gp_zle_keymap_select 2>/dev/null || true
            add-zle-hook-widget -d zle-line-init _gp_zle_line_init 2>/dev/null || true
            if add-zle-hook-widget zle-line-finish _gp_zle_line_finish 2>/dev/null; then
                _GP_ZLE_HOOKED=1
            fi
            add-zle-hook-widget zle-keymap-select _gp_zle_keymap_select 2>/dev/null || true
            add-zle-hook-widget zle-line-init _gp_zle_line_init 2>/dev/null || true
        elif (( ! $+widgets[zle-line-finish] )); then
            # never clobber an existing widget if add-zle-hook-widget is unavailable
            zle -N zle-line-finish _gp_zle_line_finish 2>/dev/null && _GP_ZLE_HOOKED=1
        fi
    fi

    add-zsh-hook preexec _gp_preexec
    add-zsh-hook precmd _gp_precmd
    _gp_precmd
fi
