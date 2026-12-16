# thin zsh boot loader & python settings.py wrapper (keeps shell startup zero-fork)
typeset -g _SETTINGS_ZSH_DIR="${${(%):-%x}:A:h}"
typeset -g PREFS_FILE="${PREFS_FILE:-${ZDOTDIR:-$HOME/.config/zsh}/user_prefs.conf}"

typeset -gA _SETTINGS_DEFAULTS=(
    SHOW_FASTFETCH false SHOW_SESSION_CHECKIN false SHOW_GIT_PROMPT true
    SHOW_CMD_TIMER true ENABLE_SYNTAX_CRITIC true PROMPT_STYLE two-line
    PROMPT_SYMBOL "❯" PROMPT_ACCENT primary PROMPT_BLANK_LINE true
    SHOW_PWD_ONLY false SHOW_SHLVL true SHOW_NIX_SHELL true
    PROMPT_HIDE_IDENTITY false PROMPT_ASCII auto PROMPT_GIT_BRANCH_MAX 36
    PROMPT_SLOW_MIN 5 PROMPT_BANTER_MIN_COLS 110 CMD_TIMER_MIN 1
    VI_CURSOR_SHAPE true KEY_BIND_MODE vi AUTO_LS false KAOMOJI_SET cute
    PREFERRED_EDITOR micro PREFERRED_FILE_MANAGER yazi
    SHOW_PROMPT_BANTER true SHOW_TIMESTAMP true TRANSIENT_PROMPT false
    SYNC_SUDO_PROMPT true
    PROMPT_CUSTOM_LEFT '{nl}{id} {out}in {dir}{context} {face}{nl}{sym} '
    PROMPT_CUSTOM_RIGHT '' PROMPT_CUSTOM_NAME ''
)

_settings_sync_env() {
    emulate -L zsh
    unsetopt xtrace
    setopt extended_glob
    local line k raw val dk

    if [[ -f "$PREFS_FILE" && -r "$PREFS_FILE" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            line="${line%$'\r'}"
            [[ -z "${line//[[:space:]]/}" || "$line" == [[:space:]]#\#* ]] && continue
            [[ "$line" == *=* ]] || continue
            k="${line%%=*}"
            [[ "$k" == [A-Za-z_][A-Za-z0-9_]* ]] || continue
            raw="${line#*=}"
            val="${(Q)raw}"
            typeset -g "${k}=${val}"
        done < "$PREFS_FILE"
    fi

    # normalize legacy keys cleanly in memory (python settings persists migration on first write)
    [[ -z "${SHOW_SESSION_CHECKIN-}" && -n "${SHOW_GREETING_ROAST-}" ]] && SHOW_SESSION_CHECKIN="$SHOW_GREETING_ROAST"
    [[ -z "${ENABLE_SYNTAX_CRITIC-}" && -n "${ENABLE_PSYCHO_ROASTS-}" ]] && ENABLE_SYNTAX_CRITIC="$ENABLE_PSYCHO_ROASTS"
    case "${(L)PROMPT_STYLE-}" in
        unhinged)  PROMPT_STYLE="open-line" ;;
        gremlin)   PROMPT_STYLE="face-prompt" ;;
        cyberpunk) PROMPT_STYLE="schematic" ;;
    esac
    case "${(L)KAOMOJI_SET-}" in
        doom) KAOMOJI_SET="deadpan" ;;
        rage) KAOMOJI_SET="angry" ;;
    esac

    for dk in "${(@k)_SETTINGS_DEFAULTS}"; do
        (( ! ${+parameters[$dk]} )) && typeset -g "${dk}=${_SETTINGS_DEFAULTS[$dk]}"
    done

    if [[ -n "${PREFERRED_EDITOR-}" ]]; then
        export EDITOR="$PREFERRED_EDITOR"
        export VISUAL="$PREFERRED_EDITOR"
    fi
    return 0
}

# zero-fork boot hydration
_settings_sync_env

settings() {
    emulate -L zsh
    unsetopt xtrace
    local py_bin="${commands[python3]:-python3}"
    local py_script="${_SETTINGS_ZSH_DIR}/py/settings.py"
    if [[ ! -f "$py_script" ]]; then
        print -r -u2 -- "settings: missing ${py_script}"
        return 1
    fi

    local act_file="" line rc=0
    act_file=$(command mktemp -t "zsh-settings-act.XXXXXX" 2>/dev/null) || act_file=""
    if [[ -n "$act_file" ]]; then
        "$py_bin" "$py_script" --action-file "$act_file" "$@"
        rc=$?
        if [[ -s "$act_file" ]]; then
            while IFS= read -r line || [[ -n "$line" ]]; do
                case "$line" in
                    RELOAD_PREFS)
                        _settings_sync_env
                        (( $+functions[_gp_reload] )) && _gp_reload
                        ;;
                    RELOAD_KEYBINDS)
                        (( $+functions[_apply_key_binds] )) && _apply_key_binds
                        ;;
                    RELOAD_VICURSOR)
                        (( $+functions[_vi_cursor_update] )) && _vi_cursor_update
                        ;;
                    CD:*)
                        local target="${line#CD:}"
                        if (( $+functions[c] )); then c "$target"; else builtin cd -- "$target" && ls; fi
                        ;;
                    OPEN_FM:*)
                        local target="${line#OPEN_FM:}"
                        if (( $+functions[fm] )); then fm "$target"; else yazi "$target"; fi
                        ;;
                    EDIT:*)
                        local target="${line#EDIT:}"
                        if (( $+functions[edit] )); then edit "$target"; else ${EDITOR:-micro} -- "$target"; fi
                        ;;
                    RUN_HELP)
                        (( $+functions[dots_help] )) && dots_help
                        ;;
                    RUN_ZRECOMPILE)
                        (( $+functions[zrecompile] )) && zrecompile
                        ;;
                    RUN_ZCLEAN)
                        (( $+functions[zclean] )) && zclean
                        ;;
                esac
            done < "$act_file"
        fi
        command rm -f -- "$act_file" 2>/dev/null || true
    else
        "$py_bin" "$py_script" "$@"
        rc=$?
    fi
    return $rc
}

alias config="settings"
