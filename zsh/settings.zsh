# settings: interactive zsh, prompt, and terminal customizer

typeset -g PREFS_FILE="${PREFS_FILE:-${ZDOTDIR:-$HOME/.config/zsh}/user_prefs.conf}"

# single source of truth for stock defaults (new keys stay backwards-compatible with old user_prefs.conf)
typeset -ga DEFAULT_PREFS=(
    "SHOW_FASTFETCH=false"
    "SHOW_SESSION_CHECKIN=false"
    "SHOW_GIT_PROMPT=true"
    "SHOW_CMD_TIMER=true"
    "ENABLE_SYNTAX_CRITIC=true"
    "PROMPT_STYLE=two-line"
    "PROMPT_SYMBOL=❯"
    "PROMPT_ACCENT=primary"
    "PROMPT_BLANK_LINE=true"
    "SHOW_PWD_ONLY=false"
    "SHOW_SHLVL=true"
    "SHOW_NIX_SHELL=true"
    "PROMPT_HIDE_IDENTITY=false"
    "PROMPT_ASCII=auto"
    "PROMPT_GIT_BRANCH_MAX=36"
    "PROMPT_SLOW_MIN=5"
    "PROMPT_BANTER_MIN_COLS=110"
    "CMD_TIMER_MIN=1"
    "VI_CURSOR_SHAPE=true"
    "KEY_BIND_MODE=vi"
    "AUTO_LS=false"
    "KAOMOJI_SET=cute"
    "PREFERRED_EDITOR=micro"
    "PREFERRED_FILE_MANAGER=yazi"
    "SHOW_PROMPT_BANTER=true"
    "SHOW_TIMESTAMP=true"
    "TRANSIENT_PROMPT=false"
    "SYNC_SUDO_PROMPT=true"
    "PROMPT_CUSTOM_LEFT=\$'{nl}{id} {out}in {dir}{context} {face}{nl}{sym} '"
    "PROMPT_CUSTOM_RIGHT=''"
    "PROMPT_CUSTOM_NAME=''"
)

# whitelist of keys accepted from user_prefs.conf and shared .prompt presets (blocks path/ld_preload tampering)
typeset -ga _SETTINGS_ALLOWED_KEYS=(
    SHOW_FASTFETCH SHOW_SESSION_CHECKIN SHOW_GIT_PROMPT SHOW_CMD_TIMER
    ENABLE_SYNTAX_CRITIC PROMPT_STYLE PROMPT_SYMBOL PROMPT_ACCENT
    PROMPT_BLANK_LINE SHOW_PWD_ONLY SHOW_SHLVL SHOW_NIX_SHELL
    PROMPT_HIDE_IDENTITY PROMPT_ASCII PROMPT_GIT_BRANCH_MAX PROMPT_GIT_UNTRACKED
    PROMPT_SLOW_MIN PROMPT_BANTER_MIN_COLS PROMPT_SHLVL_MIN CMD_TIMER_MIN
    VI_CURSOR_SHAPE KEY_BIND_MODE AUTO_LS KAOMOJI_SET PREFERRED_EDITOR
    PREFERRED_FILE_MANAGER SHOW_PROMPT_BANTER SHOW_TIMESTAMP TRANSIENT_PROMPT
    SYNC_SUDO_PROMPT
    PROMPT_CUSTOM_LEFT PROMPT_CUSTOM_RIGHT PROMPT_CUSTOM_NAME
    SHOW_GREETING_ROAST ENABLE_PSYCHO_ROASTS
)

typeset -ga _SETTINGS_PRESET_KEYS=(
    PROMPT_STYLE PROMPT_SYMBOL PROMPT_ACCENT PROMPT_BLANK_LINE
    SHOW_PWD_ONLY SHOW_NIX_SHELL PROMPT_HIDE_IDENTITY PROMPT_ASCII
    PROMPT_GIT_BRANCH_MAX PROMPT_SLOW_MIN PROMPT_BANTER_MIN_COLS
    KAOMOJI_SET TRANSIENT_PROMPT
    PROMPT_CUSTOM_LEFT PROMPT_CUSTOM_RIGHT PROMPT_CUSTOM_NAME
)

# safe colored output without prompt expansion (immune to prompt_subst command execution and % mangling)
_settings_msg() {
    emulate -L zsh
    unsetopt xtrace
    local level="$1" text="$2"
    local c="" rst="" ico=""
    local -i ascii=0
    local mode="${(L)PROMPT_ASCII:-auto}"
    if [[ "$mode" == (true|1|yes|on) ]] ||
       [[ "$mode" == auto && "${TERM-}" == (linux|dumb|vt100|vt220|cons25) ]]; then
        ascii=1
    fi

    if [[ -z "${NO_COLOR-}" && -t 1 && "${TERM-}" != dumb ]]; then
        rst=$'\x1b[0m'
        case "$level" in
            ok)       c=$'\x1b[32m' ;;
            warn|del) c=$'\x1b[33m' ;;
            err)      c=$'\x1b[31m' ;;
            info)     c=$'\x1b[35m' ;;
            dim)      c=$'\x1b[90m' ;;
            head)     c=$'\x1b[34m' ;;
        esac
    fi

    case "$level" in
        ok)   (( ascii )) && ico='[ok] ' || ico='󰄲 ' ;;
        warn) (( ascii )) && ico='[!] '  || ico='󰀦 ' ;;
        err)  (( ascii )) && ico='[x] '  || ico='󰅚 ' ;;
        info) (( ascii )) && ico='[*] '  || ico='󰄛 ' ;;
        head) (( ascii )) && ico='> '    || ico='󰞷 ' ;;
        del)  (( ascii )) && ico='[-] '  || ico='󰆴 ' ;;
        dim)  ico='' ;;
    esac

    if [[ "$level" == err ]]; then
        print -r -u2 -- "${c}${ico}${text}${rst}"
    else
        print -r -- "${c}${ico}${text}${rst}"
    fi
    return 0
}

_open_file_manager() {
    emulate -L zsh
    unsetopt xtrace
    local target="${1:-$HOME}"
    local fm="${PREFERRED_FILE_MANAGER:-yazi}"
    case "$fm" in
        yazi)
            if [[ -n "${TMUX-}" || -n "${KITTY_WINDOW_ID-}" || -t 1 ]] && (( $+commands[yazi] )); then
                command yazi -- "$target"
            elif (( $+commands[uwsm] && $+commands[kitty] && $+commands[yazi] )); then
                command uwsm app -- kitty -e yazi -- "$target" 2>/dev/null || true
            elif (( $+commands[kitty] && $+commands[yazi] )); then
                command kitty -e yazi -- "$target" 2>/dev/null || true
            elif (( $+commands[xdg-open] )); then
                command xdg-open "$target" 2>/dev/null || true
            fi
            ;;
        dolphin|nautilus|thunar)
            if (( $+commands[uwsm] && $+commands[$fm] )); then
                command uwsm app -- "$fm" -- "$target" 2>/dev/null || command "$fm" -- "$target" 2>/dev/null || true
            elif (( $+commands[$fm] )); then
                command "$fm" -- "$target" 2>/dev/null || true
            elif (( $+commands[xdg-open] )); then
                command xdg-open "$target" 2>/dev/null || true
            fi
            ;;
        *)
            if (( $+commands[$fm] )); then
                command "$fm" -- "$target" 2>/dev/null || command "$fm" "$target" 2>/dev/null || true
            elif (( $+commands[yazi] )); then
                command yazi -- "$target"
            elif (( $+commands[xdg-open] )); then
                command xdg-open "$target" 2>/dev/null || true
            fi
            ;;
    esac
    return 0
}

_reload_prompt() {
    emulate -L zsh
    unsetopt xtrace
    (( $+functions[_gp_reload] )) && _gp_reload 2>/dev/null || true
    return 0
}

_quote_pref_val() {
    emulate -L zsh
    unsetopt xtrace
    local val="$1"
    if [[ -z "$val" || "$val" == *[[:space:]\'\"\\$\`\{\}\(\)\[\]\|\&\;\<\>\?\*#%~]* ]]; then
        REPLY="${(qqqq)val}"
    else
        REPLY="$val"
    fi
    return 0
}

# parse key=value files without source/eval so shared presets cannot execute shell code
# outputs alternating key, value pairs in the caller's reply array
_settings_parse_kv_file() {
    emulate -L zsh
    unsetopt xtrace
    setopt extended_glob
    local file="$1"
    shift
    local -A allow=()
    local ak line k raw val
    for ak in "$@"; do
        allow[$ak]=1
    done

    reply=()
    [[ -f "$file" && -r "$file" ]] || return 1

    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        # skip blank lines and comments
        [[ -z "${line//[[:space:]]/}" || "$line" == [[:space:]]#\#* ]] && continue
        [[ "$line" == *=* ]] || continue
        k="${line%%=*}"
        [[ "$k" == [A-Za-z_][A-Za-z0-9_]* ]] || continue
        (( ${+allow[$k]} )) || continue
        raw="${line#*=}"
        # zsh (q) unquote flag strips quotes and ansi-c escapes without ever running command substitution
        val="${(Q)raw}"
        reply+=( "$k" "$val" )
    done < "$file"
    return 0
}

# resolve writable target path so atomic mv updates symlinked dotfiles without destroying the symlink
_settings_writable_dest() {
    emulate -L zsh
    unsetopt xtrace
    local dest="$1"
    if [[ -L "$dest" ]]; then
        local resolved="${dest:A}"
        # keep nix store symlinks untouched (read-only); follow normal dotfiles symlinks
        if [[ -n "$resolved" && -w "${resolved:h}" ]]; then
            dest="$resolved"
        fi
    fi
    REPLY="$dest"
    return 0
}

_init_prefs() {
    emulate -L zsh
    unsetopt xtrace
    local REPLY dest dir tmpfile
    _settings_writable_dest "$PREFS_FILE"
    dest="$REPLY"
    dir="${dest:h}"
    command mkdir -p -- "$dir" 2>/dev/null || return 1

    tmpfile=$(command mktemp "${dir:A}/.prefs.XXXXXX" 2>/dev/null) || tmpfile=""
    if [[ -n "$tmpfile" ]]; then
        if print -rl -- "${DEFAULT_PREFS[@]}" >| "$tmpfile"; then
            command mv -f -- "$tmpfile" "$dest" || {
                command rm -f -- "$tmpfile" 2>/dev/null || true
                return 1
            }
        else
            command rm -f -- "$tmpfile" 2>/dev/null || true
            return 1
        fi
    else
        print -rl -- "${DEFAULT_PREFS[@]}" >| "$dest" || return 1
    fi
    return 0
}

# batch-update key/value pairs in prefs_file atomically (pass --delete key to drop legacy keys)
_save_prefs() {
    emulate -L zsh
    unsetopt xtrace
    local -A updates=() deletes=() seen=()
    local -a order=() lines=()
    local k val line REPLY dest dir tmpfile

    while (( $# > 0 )); do
        if [[ "$1" == --delete && $# -ge 2 ]]; then
            deletes[$2]=1
            shift 2
        elif (( $# >= 2 )); then
            k="$1"; val="$2"; shift 2
            [[ "$k" == [A-Za-z_][A-Za-z0-9_]* ]] || continue
            if (( ! ${+updates[$k]} )); then
                order+=( "$k" )
            fi
            updates[$k]="$val"
            unset "deletes[$k]"
        else
            break
        fi
    done
    (( ${#order} || ${#deletes} )) || return 0

    _settings_writable_dest "$PREFS_FILE"
    dest="$REPLY"
    dir="${dest:h}"

    if [[ -f "$dest" && -r "$dest" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            line="${line%$'\r'}"
            k="${line%%=*}"
            if [[ "$line" == *=* && ${+deletes[$k]} -eq 1 ]]; then
                continue
            elif [[ "$line" == *=* && ${+updates[$k]} -eq 1 ]]; then
                if (( ! ${+seen[$k]} )); then
                    _quote_pref_val "${updates[$k]}"
                    lines+=( "${k}=${REPLY}" )
                    seen[$k]=1
                fi
            else
                lines+=( "$line" )
            fi
        done < "$dest"
    fi

    for k in "${order[@]}"; do
        if (( ! ${+seen[$k]} )); then
            _quote_pref_val "${updates[$k]}"
            lines+=( "${k}=${REPLY}" )
        fi
    done

    command mkdir -p -- "$dir" 2>/dev/null || true
    tmpfile=$(command mktemp "${dir:A}/.prefs.XXXXXX" 2>/dev/null) || tmpfile=""
    if [[ -n "$tmpfile" ]]; then
        if print -r -- "${(F)lines}" >| "$tmpfile"; then
            if ! command mv -f -- "$tmpfile" "$dest"; then
                command rm -f -- "$tmpfile" 2>/dev/null || true
                _settings_msg err "failed to write preferences to ${dest}"
                return 1
            fi
        else
            command rm -f -- "$tmpfile" 2>/dev/null || true
            _settings_msg err "failed to write preferences to ${dest}"
            return 1
        fi
    else
        if ! print -r -- "${(F)lines}" >| "$dest"; then
            _settings_msg err "failed to write preferences to ${dest}"
            return 1
        fi
    fi

    for k in "${order[@]}"; do
        val="${updates[$k]}"
        typeset -g "${k}=${val}"
        if [[ "$k" == PREFERRED_EDITOR ]]; then
            export EDITOR="$val"
            export VISUAL="$val"
        fi
    done
    for k in "${(@k)deletes}"; do
        unset "$k" 2>/dev/null || true
    done

    _reload_prompt
    return 0
}

_save_pref() {
    _save_prefs "$1" "$2"
}

# generic boolean toggle using zsh indirect parameter expansion
_toggle_pref() {
    emulate -L zsh
    unsetopt xtrace
    local key="$1"
    local cur="${(P)key-}"
    local next="true"
    [[ "${(L)cur}" == true ]] && next="false"
    _save_prefs "$key" "$next"
}

# load user_prefs.conf safely, migrate legacy names atomically, then seed missing defaults in memory
() {
    emulate -L zsh
    unsetopt xtrace
    local src_file="${(%):-%x}"
    [[ -z "$src_file" ]] && src_file="$0"
    local src_dir="${src_file:A:h}"

    local -i created=0
    if [[ ! -f "$PREFS_FILE" ]]; then
        _init_prefs 2>/dev/null && created=1
    fi

    # skip re-reading if sources.zsh already loaded the colocated user_prefs.conf
    if (( created || ! $+PROMPT_STYLE )) || [[ "${PREFS_FILE:A}" != "${src_dir}/user_prefs.conf" ]]; then
        local -a reply=()
        if _settings_parse_kv_file "$PREFS_FILE" "${_SETTINGS_ALLOWED_KEYS[@]}"; then
            local -i i=1
            while (( i + 1 <= ${#reply} )); do
                typeset -g "${reply[$i]}=${reply[$(( i + 1 ))]}"
                (( i += 2 ))
            done
        fi
    fi

    # migrate legacy keys/values before seeding defaults so old false values do not get clobbered
    local -a mig=()
    if [[ -n "${SHOW_GREETING_ROAST-}" ]]; then
        if [[ -z "${SHOW_SESSION_CHECKIN-}" ]]; then
            SHOW_SESSION_CHECKIN="$SHOW_GREETING_ROAST"
            mig+=( SHOW_SESSION_CHECKIN "$SHOW_GREETING_ROAST" )
        fi
        mig+=( --delete SHOW_GREETING_ROAST )
    fi
    if [[ -n "${ENABLE_PSYCHO_ROASTS-}" ]]; then
        if [[ -z "${ENABLE_SYNTAX_CRITIC-}" ]]; then
            ENABLE_SYNTAX_CRITIC="$ENABLE_PSYCHO_ROASTS"
            mig+=( ENABLE_SYNTAX_CRITIC "$ENABLE_PSYCHO_ROASTS" )
        fi
        mig+=( --delete ENABLE_PSYCHO_ROASTS )
    fi
    case "${(L)PROMPT_STYLE-}" in
        unhinged)  PROMPT_STYLE="open-line";   mig+=( PROMPT_STYLE open-line ) ;;
        gremlin)   PROMPT_STYLE="face-prompt"; mig+=( PROMPT_STYLE face-prompt ) ;;
        cyberpunk) PROMPT_STYLE="schematic";   mig+=( PROMPT_STYLE schematic ) ;;
    esac
    case "${(L)KAOMOJI_SET-}" in
        doom) KAOMOJI_SET="deadpan"; mig+=( KAOMOJI_SET deadpan ) ;;
        rage) KAOMOJI_SET="angry";   mig+=( KAOMOJI_SET angry ) ;;
    esac
    (( ${#mig} )) && _save_prefs "${mig[@]}" 2>/dev/null || true

    # seed any newly added keys in memory so older user_prefs.conf files never fail under set -u
    local entry dk dval
    for entry in "${DEFAULT_PREFS[@]}"; do
        dk="${entry%%=*}"
        if (( ! ${+parameters[$dk]} )); then
            dval="${entry#*=}"
            typeset -g "${dk}=${(Q)dval}"
        fi
    done

    # keep editor and visual aligned when preferred_editor is configured
    if [[ -n "${PREFERRED_EDITOR-}" && -z "${EDITOR-}" ]]; then
        export EDITOR="$PREFERRED_EDITOR"
        export VISUAL="$PREFERRED_EDITOR"
    fi
}

_apply_focus_preset() {
    _save_prefs \
        KAOMOJI_SET none \
        SHOW_PROMPT_BANTER false \
        SHOW_SESSION_CHECKIN false \
        ENABLE_SYNTAX_CRITIC false \
        SHOW_FASTFETCH false \
        SHOW_CMD_TIMER false \
        SHOW_TIMESTAMP false \
        TRANSIENT_PROMPT true
}

_apply_expressive_preset() {
    _save_prefs \
        KAOMOJI_SET reactive \
        SHOW_PROMPT_BANTER true \
        SHOW_SESSION_CHECKIN true \
        ENABLE_SYNTAX_CRITIC true \
        SHOW_CMD_TIMER true \
        SHOW_TIMESTAMP true \
        TRANSIENT_PROMPT false
}

_prompt_presets_dir() {
    emulate -L zsh
    unsetopt xtrace
    print -r -- "${XDG_STATE_HOME:-$HOME/.local/state}/zsh/prompts"
}

_prompt_preview() {
    (
        emulate -L zsh
        unsetopt xtrace prompt_subst
        PROMPT_STYLE="${1:-custom}"
        PROMPT_CUSTOM_LEFT="${2-${PROMPT_CUSTOM_LEFT-}}"
        PROMPT_CUSTOM_RIGHT="${3-${PROMPT_CUSTOM_RIGHT-}}"
        _GP_EXIT="${4:-0}"
        _GP_MOOD_KEY=""
        if (( $+functions[_gp_colors] )); then
            (( $+functions[_gp_sync_opts] )) && _gp_sync_opts
            _gp_colors
            _gp_git
            _gp_mood
            _gp_build
            # prompt_subst is explicitly off here so branch names or templates cannot execute commands
            print -P -- "${_GP_LEFT}ls -la"
            [[ -n "${_GP_RIGHT-}" ]] && print -P -- "%F{8}rprompt:%f ${_GP_RIGHT}"
            if [[ "${(L)SYNC_SUDO_PROMPT:-true}" == true && -n "${SUDO_PROMPT-}" ]]; then
                local _sp_u="${(%):-%n}" _sp_h="${(%):-%m}" _sp_disp="${SUDO_PROMPT}"
                _sp_disp="${_sp_disp//\%p/$_sp_u}"
                _sp_disp="${_sp_disp//\%U/root}"
                _sp_disp="${_sp_disp//\%u/$_sp_u}"
                _sp_disp="${_sp_disp//\%h/$_sp_h}"
                _sp_disp="${_sp_disp//\%H/$_sp_h}"
                _sp_disp="${_sp_disp//\%\%/%}"
                if [[ "$_sp_disp" == *$'\n'* ]]; then
                    if (( ${+_GP_NO_COLOR} && _GP_NO_COLOR )); then
                        print -r -- "sudo:"
                    else
                        print -r -- $'\x1b[90msudo:\x1b[0m'
                    fi
                    print -r -- "${_sp_disp}"
                elif (( ${+_GP_NO_COLOR} && _GP_NO_COLOR )); then
                    print -r -- "sudo:    ${_sp_disp}"
                else
                    print -r -- $'\x1b[90msudo:    \x1b[0m'"${_sp_disp}"
                fi
            fi
        fi
    )
}

_prompt_save_preset() {
    emulate -L zsh
    unsetopt xtrace
    setopt extended_glob
    local name="${1:-}" dir REPLY target tmpfile k val
    local -a lines=()
    dir="$(_prompt_presets_dir)"

    if [[ -z "$name" ]]; then
        if [[ ! -t 0 ]]; then
            _settings_msg err "preset name required in non-interactive mode"
            return 1
        fi
        vared -p "preset name (e.g. chill-bar): " name || return 0
    fi

    # sanitize name cleanly: no path separators, no leading dots/dashes, no .. sequences
    name="${name//[^[:alnum:]_.-]/-}"
    name="${name//..##/-}"
    name="${name##[-.]##}"
    name="${name%%[-.]##}"
    if [[ -z "$name" || "$name" == */* || "$name" == *..* ]]; then
        _settings_msg err "invalid preset name"
        return 1
    fi

    command mkdir -p -- "$dir" || { _settings_msg err "failed to create presets dir: ${dir}"; return 1; }
    target="${dir}/${name}.prompt"
    lines=( "# saved prompt preset: ${name}" )
    for k in "${_SETTINGS_PRESET_KEYS[@]}"; do
        [[ "$k" == PROMPT_CUSTOM_NAME ]] && continue
        val="${(P)k-}"
        _quote_pref_val "$val"
        lines+=( "${k}=${REPLY}" )
    done
    _quote_pref_val "$name"
    lines+=( "PROMPT_CUSTOM_NAME=${REPLY}" )

    tmpfile=$(command mktemp "${dir:A}/.preset.XXXXXX" 2>/dev/null) || tmpfile=""
    if [[ -n "$tmpfile" ]]; then
        if print -r -- "${(F)lines}" >| "$tmpfile"; then
            command mv -f -- "$tmpfile" "$target" || {
                command rm -f -- "$tmpfile" 2>/dev/null || true
                _settings_msg err "failed to save preset: ${target}"
                return 1
            }
        else
            command rm -f -- "$tmpfile" 2>/dev/null || true
            _settings_msg err "failed to save preset: ${target}"
            return 1
        fi
    else
        print -r -- "${(F)lines}" >| "$target" || return 1
    fi

    _save_pref "PROMPT_CUSTOM_NAME" "$name"
    _settings_msg ok "saved prompt preset -> ${name} (${target})"
    return 0
}

_prompt_load_preset() {
    emulate -L zsh
    unsetopt xtrace
    local name="${1:-}" dir target="" k v
    local -a files=() reply=() batch=()
    local -i idx=1 loaded_name=0
    dir="$(_prompt_presets_dir)"
    [[ -d "$dir" ]] || { _settings_msg warn "no saved prompt presets yet"; return 0; }

    if [[ -z "$name" ]]; then
        files=( "$dir"/*.prompt(N:t:r) )
        (( ${#files} )) || { _settings_msg warn "no saved prompt presets yet"; return 0; }
        if ! (( $+commands[fzf] )); then
            _settings_msg info "available presets:"
            print -rl -- "${files[@]}"
            return 0
        fi
        name=$(print -rl -- "${files[@]}" | FZF_PDIR="$dir" command fzf \
            --header="[saved prompt presets | select to load]" \
            --preview='cat -- "$FZF_PDIR"/{}.prompt' \
            --preview-window=right:55%:wrap \
            --reverse --height=45%)
        [[ -z "$name" ]] && return 0
    fi

    name="${name%.prompt}"
    if [[ -z "$name" || "$name" == */* || "$name" == *..* || "$name" == .* ]]; then
        _settings_msg err "invalid preset name: ${name}"
        return 1
    fi
    target="${dir}/${name}.prompt"
    [[ -f "$target" ]] || { _settings_msg err "preset not found: ${name}"; return 1; }

    # parse safely without sourcing (zero chance of shared presets running shell commands)
    if ! _settings_parse_kv_file "$target" "${_SETTINGS_PRESET_KEYS[@]}"; then
        _settings_msg err "failed to read preset: ${target}"
        return 1
    fi

    while (( idx + 1 <= ${#reply} )); do
        k="${reply[$idx]}"
        v="${reply[$(( idx + 1 ))]}"
        [[ "$k" == PROMPT_CUSTOM_NAME ]] && loaded_name=1
        batch+=( "$k" "$v" )
        (( idx += 2 ))
    done
    (( ! loaded_name )) && batch+=( PROMPT_CUSTOM_NAME "$name" )
    (( ${#batch} )) && _save_prefs "${batch[@]}"

    _settings_msg ok "loaded prompt preset -> ${name}"
    _prompt_preview "${PROMPT_STYLE:-two-line}"
    return 0
}

_prompt_presets_hub() {
    emulate -L zsh
    unsetopt xtrace
    if ! (( $+commands[fzf] )); then
        _prompt_load_preset
        return $?
    fi

    local dir choice del_name
    local -i pcount=0
    local -a pfiles=() files=()
    dir="$(_prompt_presets_dir)"

    while true; do
        pcount=0
        if [[ -d "$dir" ]]; then
            pfiles=( "$dir"/*.prompt(N) )
            pcount=${#pfiles}
        fi
        choice=$(printf "%s\n" \
            "󰉋 load saved preset (${pcount} available)" \
            "󰆓 save current prompt as new preset" \
            "󰆴 delete a saved preset" \
            "󰈙 open presets folder (${dir})" \
            "󰁍 back" \
            | command fzf --header="[saved prompt profiles | active: ${PROMPT_CUSTOM_NAME:-none}]" --reverse --height=35%)
        [[ -z "$choice" || "$choice" == *"back"* ]] && break

        case "$choice" in
            *"load saved"*)    _prompt_load_preset ;;
            *"save current"*)  _prompt_save_preset ;;
            *"open presets"*)  command mkdir -p -- "$dir"; _open_file_manager "$dir" ;;
            *"delete a saved"*)
                if [[ -d "$dir" ]]; then
                    files=( "$dir"/*.prompt(N:t:r) )
                    (( ${#files} )) || continue
                    del_name=$(print -rl -- "${files[@]}" | command fzf --header="[choose preset to delete]" --reverse --height=35%)
                    if [[ -n "$del_name" && "$del_name" != */* && "$del_name" != *..* && -f "${dir}/${del_name}.prompt" ]]; then
                        command rm -f -- "${dir}/${del_name}.prompt"
                        [[ "${PROMPT_CUSTOM_NAME-}" == "$del_name" ]] && _save_pref "PROMPT_CUSTOM_NAME" ""
                        _settings_msg del "deleted preset: ${del_name}"
                    fi
                fi
                ;;
        esac
    done
    return 0
}

_custom_prompt_builder() {
    emulate -L zsh
    unsetopt xtrace
    if ! (( $+commands[fzf] )); then
        _settings_msg err "fzf is required for the interactive custom prompt builder"
        return 1
    fi

    local choice tok_choice tpl_choice edited="" d_left="" tok="" cur="" sep=""
    local -a left_tokens=(
        "{nl}      newline (for multi-line prompt)"
        "{id}      user@host"
        "{user}    username only"
        "{host}    hostname only"
        "{dir}     working dir (respects shortpath setting)"
        "{pwd}     current folder name only"
        "{full}    full ~/... path"
        "{git}     git branch badge + counts + rebase/merge state"
        "{branch}  plain branch name only"
        "{action}  in-progress git rebase/merge/cherry-pick/bisect badge"
        "{venv}    python/conda env badge"
        "{nix}     nix shell [nix] badge"
        "{extras}  lock / gone / jobs / ssh / shlvl / nix"
        "{context} {git}{venv}{extras} combined"
        "{face}    active kaomoji"
        "{sym}     configured prompt symbol"
        "{dollar}  classic \$ / # indicator"
        "{time24}  24h clock HH:MM:SS"
        "{pri}     primary theme color"
        "{sec}     secondary theme color"
        "{ter}     tertiary theme color"
        "{out}     muted outline color"
        "{ok}      green color"
        "{wrn}     yellow color"
        "{err}     red color"
        "{acc}     accent / exit status color"
        "{rst}     reset foreground color (%f)"
    )
    local -a right_tokens=(
        "{exit}    non-zero exit code / signal badge"
        "{timer}   last command duration"
        "{banter}  wide-screen banter line"
        "{time}    timestamp (respects clock toggle)"
        "{time24}  24h clock always"
        "{time12}  12h clock always"
        "{date}    mm/dd date"
        "{git}     git badge"
        "{action}  git rebase/merge/bisect badge"
        "{face}    active kaomoji"
    )

    while true; do
        d_left="${PROMPT_CUSTOM_LEFT-}"
        [[ -z "$d_left" ]] && d_left='{nl}{id} {out}in {dir}{context} {face}{nl}{sym} '
        print -r -- ""
        _settings_msg head "live custom prompt preview:"
        _prompt_preview "custom"
        print -r -- "left:  ${d_left}"
        print -r -- "right: ${PROMPT_CUSTOM_RIGHT:-<auto default right prompt>}"

        choice=$(printf "%s\n" \
            "󰏫 edit left template" \
            "󰏫 edit right template (or 'none' to hide)" \
            "󰐕 append token to left template" \
            "󰐕 append token to right template" \
            "󰚰 load starter custom template" \
            "󰄲 apply & activate PROMPT_STYLE=custom" \
            "󰆓 save current prompt as named preset" \
            "󰉋 saved presets (load / delete)" \
            "󰁍 back" \
            | command fzf --header="[custom prompt builder | tokens + zsh % codes supported]" --reverse --height=45%)
        [[ -z "$choice" || "$choice" == *"back"* ]] && break

        case "$choice" in
            *"edit left template"*)
                _settings_msg dim "tokens: {nl} {id} {user} {host} {dir} {pwd} {full} {git} {branch} {action} {venv} {nix} {extras} {face} {sym} {dollar} {pri} {sec} {ter} {out} {acc} {rst}"
                edited="$d_left"
                if vared -p "left> " edited; then
                    _save_prefs PROMPT_CUSTOM_LEFT "$edited" PROMPT_STYLE custom PROMPT_CUSTOM_NAME ""
                fi
                ;;
            *"edit right template"*)
                _settings_msg dim "tokens: {exit} {timer} {banter} {time} {time24} {time12} {date} {action} (blank = auto right prompt, 'none' = empty)"
                edited="${PROMPT_CUSTOM_RIGHT-}"
                if vared -p "right> " edited; then
                    _save_prefs PROMPT_CUSTOM_RIGHT "$edited" PROMPT_STYLE custom PROMPT_CUSTOM_NAME ""
                fi
                ;;
            *"append token to left"*)
                tok_choice=$(print -rl -- "${left_tokens[@]}" | command fzf --header="[choose token to append to left template]" --reverse --height=55%)
                if [[ -n "$tok_choice" ]]; then
                    tok="${tok_choice%% *}"
                    cur="$d_left"
                    sep=""
                    [[ -n "$cur" && "$cur" != *" " && "$cur" != *"{nl}" && "$tok" != "{nl}" && "$tok" != "{git}" && "$tok" != "{venv}" && "$tok" != "{nix}" && "$tok" != "{extras}" && "$tok" != "{context}" && "$tok" != "{rst}" ]] && sep=" "
                    _save_prefs PROMPT_CUSTOM_LEFT "${cur}${sep}${tok}" PROMPT_STYLE custom PROMPT_CUSTOM_NAME ""
                fi
                ;;
            *"append token to right"*)
                tok_choice=$(print -rl -- "${right_tokens[@]}" | command fzf --header="[choose token to append to right template]" --reverse --height=45%)
                if [[ -n "$tok_choice" ]]; then
                    tok="${tok_choice%% *}"
                    cur="${PROMPT_CUSTOM_RIGHT-}"
                    [[ "${(L)cur}" == (none|off|empty) ]] && cur=""
                    sep=""
                    [[ -n "$cur" && "$cur" != *" " ]] && sep=" "
                    _save_prefs PROMPT_CUSTOM_RIGHT "${cur}${sep}${tok}" PROMPT_STYLE custom PROMPT_CUSTOM_NAME ""
                fi
                ;;
            *"starter custom"*)
                tpl_choice=$(printf "%s\n" \
                    "standard-two   :: {nl}{id} {out}in {dir}{context} {face}{nl}{sym} " \
                    "bash-remix     :: {ok}{user}{out}@{ok}{host}{out}:{pri}{dir}{context} {face} {dollar} " \
                    "minimal-clean  :: {pwd}{context} {face} {sym} " \
                    "wide-box       :: {nl}{out}╭─ {id} {out}:: {dir}{context} {face}{nl}{out}╰─ {sym} " \
                    "time-capsule   :: {out}[{time24}{out}] {dir}{git}{venv} {face} {sym} " \
                    "pure-kaomoji   :: {nl}{dir}{context} {face}{nl}{sym} " \
                    | command fzf --header="[choose a custom starter template]" --reverse --height=40%)
                if [[ -n "$tpl_choice" ]]; then
                    _save_prefs PROMPT_CUSTOM_LEFT "${tpl_choice#* :: }" PROMPT_STYLE custom PROMPT_CUSTOM_NAME ""
                fi
                ;;
            *"apply & activate"*)
                _save_pref "PROMPT_STYLE" "custom"
                ;;
            *"save current"*)
                _prompt_save_preset
                ;;
            *"saved presets"*)
                _prompt_presets_hub
                ;;
        esac
    done
    return 0
}

_settings_resolve_spec_path() {
    emulate -L zsh
    unsetopt xtrace
    local base_dir="$1" p="$2"
    if [[ "$p" == dir:* ]]; then
        local sub="${p#dir:}"
        [[ "$sub" == /* ]] && REPLY="dir:${sub}" || REPLY="dir:${base_dir}/${sub}"
    elif [[ "$p" == /* ]]; then
        REPLY="$p"
    else
        REPLY="${base_dir}/${p}"
    fi
    return 0
}

_settings_edit_file() {
    emulate -L zsh
    unsetopt xtrace
    local target_file="$1"
    local ed_raw="${PREFERRED_EDITOR:-${EDITOR:-micro}}"
    local -a ed_cmd=( ${=ed_raw} )
    local bin="${ed_cmd[1]-}"

    # fall back cleanly if configured editor was uninstalled
    if [[ -z "$bin" ]] || ! (( $+commands[$bin] )); then
        local cand
        for cand in nvim micro hx vim vi nano; do
            if (( $+commands[$cand] )); then
                ed_cmd=( "$cand" )
                break
            fi
        done
    fi
    if (( ${#ed_cmd} == 0 )); then
        _settings_msg err "no editor found in PATH"
        return 1
    fi
    "${ed_cmd[@]}" -- "$target_file"
}

_settings_open_module() {
    emulate -L zsh
    unsetopt xtrace
    local header="$1" base_dir="$2" arg="$3" subdirs="$4" ext="$5"
    shift 5
    local -a specs=( "$@" )
    local target_file="" spec s_id s_al s_path s_desc al REPLY sd cand pick sel
    local -a probes=() menu_rows=()

    if [[ -n "$arg" ]]; then
        for spec in "${specs[@]}"; do
            IFS='|' read -r s_id s_al s_path s_desc <<< "$spec"
            for al in ${=s_al}; do
                if [[ "$arg" == "$al" ]]; then
                    _settings_resolve_spec_path "$base_dir" "$s_path"
                    target_file="$REPLY"
                    break 2
                fi
            done
        done
        if [[ -z "$target_file" ]]; then
            # reject path traversal out of dotfiles module dir when probing by filename
            if [[ "$arg" != *..* && "$arg" != /* ]]; then
                probes=( "${base_dir}/${arg}" )
                [[ -n "$ext" ]] && probes+=( "${base_dir}/${arg}.${ext}" )
                for sd in ${(s.:.)subdirs}; do
                    [[ -z "$sd" ]] && continue
                    probes+=( "${base_dir}/${sd}/${arg}" )
                    [[ -n "$ext" ]] && probes+=( "${base_dir}/${sd}/${arg}.${ext}" )
                done
                for cand in "${probes[@]}"; do
                    if [[ -f "$cand" ]]; then
                        target_file="$cand"
                        break
                    fi
                done
            fi
        fi
    fi

    if [[ -z "$target_file" ]]; then
        for spec in "${specs[@]}"; do
            IFS='|' read -r s_id s_al s_path s_desc <<< "$spec"
            menu_rows+=( "$(printf '%-12s(%s)' "$s_id" "$s_desc")" )
        done
        if ! (( $+commands[fzf] )); then
            _settings_msg info "${header}"
            print -rl -- "${menu_rows[@]}"
            return 0
        fi
        pick=$(print -rl -- "${menu_rows[@]}" | command fzf --header="$header" --reverse --height=50%)
        [[ -z "$pick" ]] && return 0
        sel="${pick%% *}"
        for spec in "${specs[@]}"; do
            IFS='|' read -r s_id s_al s_path s_desc <<< "$spec"
            if [[ "$s_id" == "$sel" ]]; then
                _settings_resolve_spec_path "$base_dir" "$s_path"
                target_file="$REPLY"
                break
            fi
        done
    fi

    if [[ "$target_file" == dir:* ]]; then
        _open_file_manager "${target_file#dir:}"
        return 0
    fi
    if [[ -n "$target_file" && -f "$target_file" ]]; then
        _settings_edit_file "$target_file"
    else
        _settings_msg err "file not found: ${target_file:-$arg}"
        return 1
    fi
    return 0
}

_pick_file_manager() {
    emulate -L zsh
    unsetopt xtrace
    if ! (( $+commands[fzf] )); then
        _settings_msg err "fzf required for picker; pass a name directly (e.g. settings fm yazi)"
        return 1
    fi
    local fm_pick
    fm_pick=$(printf "%s\n" \
        "yazi      (terminal file manager with image previews & vim keybinds)" \
        "dolphin   (kde plasma powerhouse gui)" \
        "nautilus  (gnome modern minimal gui)" \
        "thunar    (xfce classic lightweight gui)" \
        | command fzf --header="[choose your preferred file manager]" --reverse --height=35%)
    [[ -n "$fm_pick" ]] && _save_pref "PREFERRED_FILE_MANAGER" "${fm_pick%% *}"
    return 0
}

_settings_bool_cli() {
    emulate -L zsh
    unsetopt xtrace
    local key="$1" label="$2" val="$3"
    if [[ -n "$val" ]]; then
        case "${(L)val}" in
            true|on|1|yes)   _save_pref "$key" "true" ;;
            false|off|0|no)  _save_pref "$key" "false" ;;
            *)
                _settings_msg err "expected true|false for ${label}, got '${val}'"
                return 1
                ;;
        esac
    else
        _toggle_pref "$key"
    fi
    _settings_msg ok "${label} -> ${(P)key-}"
    return 0
}

_settings_int_cli() {
    emulate -L zsh
    unsetopt xtrace
    local key="$1" label="$2" val="$3" min_v="${4:-0}" max_v="${5:-9999}" suffix="${6:-}"
    if [[ "$val" != <-> ]] || (( ${#val} > 6 )); then
        _settings_msg err "expected integer (${min_v}..${max_v}) for ${label}, got '${val}'"
        return 1
    fi
    local -i n=$(( 10#$val ))
    if (( n < min_v || n > max_v )); then
        _settings_msg err "out of range (${min_v}..${max_v}) for ${label}: ${n}"
        return 1
    fi
    _save_pref "$key" "$n"
    _settings_msg ok "${label} -> ${n}${suffix}"
    return 0
}

settings() {
    emulate -L zsh
    unsetopt xtrace

    local cmd="${1:-}"
    local arg="${2:-}"
    local dots_dir="${DOTFILES_DIR:-$HOME/.local/share/dotfiles}"
    local choice="" f_choice="" ed_choice="" s_choice="" k_choice="" sym_choice="" acc_choice=""
    local tmin_choice="" bmax_choice="" ascii_choice="" next_ed="" st="" ks=""
    local -a items=() reply=()
    local -i ri=1

    case "$cmd" in
        -h|--help|help)
            print -r -- "usage: settings [subcommand] [value]"
            print -r -- "  modules: dots | nvim | zsh | hypr | qs | nix | matugen | micro | btop | kitty"
            print -r -- "  prompt:  prompt | custom | presets | save-prompt | symbol | accent | kaomoji"
            print -r -- "  toggles: git | timer | blankline | shortpath | shlvl | nixshell | hideid | transient | sudoprompt | banter | clock | autols | fastfetch | checkin | critic | vicursor"
            print -r -- "  numbers: timermin | slowmin | branchmax | bantermin"
            print -r -- "  other:   ascii <auto|true|false> | editor [name] | fm [name] | focus | expressive | list | reset"
            return 0
            ;;
        dots)
            if [[ ! -d "$dots_dir" ]]; then
                _settings_msg err "dotfiles directory not found: ${dots_dir}"
                return 1
            fi
            if (( $+functions[c] )); then
                c "$dots_dir"
            else
                builtin cd -- "$dots_dir" && ls
            fi
            return 0
            ;;
        nvim|neovim)
            _settings_open_module "[neovim lua configs | choose module to edit]" "$dots_dir/nvim" "$arg" "lua/config:lua/plugins:lua/plugins/lsp" "lua" \
                "init|init root main|init.lua|init.lua root entrypoint" \
                "keybinds|keybinds keys bind binds|lua/config/keybinds.lua|custom IJKL home row binds, insert mode, shortcuts" \
                "options|options opt settings|lua/config/options.lua|tabs, line numbers, smoothscroll, split settings" \
                "roast|roast roasts|lua/config/roast.lua|neovim home-row critic" \
                "cheatsheet|cheatsheet cheat help|lua/config/cheatsheet.lua|interactive floating cheatsheet" \
                "theme|theme|lua/config/theme.lua|ANSI highlight overrides" \
                "colors|colors color|lua/config/colors.lua|matugen generated truecolor palette" \
                "color-plugin|color-plugin lualine|lua/plugins/color.lua|plugin color integration" \
                "lazy|lazy plugins pkg|lua/config/lazy.lua|lazy.lua package manager bootstrap" \
                "lsp|lsp|lua/plugins/lsp/lsp.lua|language server configurations" \
                "treesitter|treesitter ts tree|lua/plugins/treesitter.lua|syntax treesitter parsers & indent" \
                "telescope|telescope tele find|lua/plugins/telescope.lua|fuzzy finder & fzf native mappings" \
                "markdown|markdown render md|lua/plugins/render-markdown.lua|render-markdown & live preview" \
                "preview|preview mp|lua/plugins/markdown-preview.lua|markdown-preview plugin" \
                "gitsigns|gitsigns git diff|lua/plugins/gitsigns.lua|git diff hunks, blame, signs" \
                "directory|directory dir all|dir:$dots_dir/nvim|browse nvim dotfiles in file manager"
            return $?
            ;;
        zsh)
            _settings_open_module "[zsh configs | choose module to edit]" "$dots_dir/zsh" "$arg" "" "zsh" \
                "aliases|aliases alias|aliases.zsh|cli aliases, shorthand commands" \
                "prompt|prompt theme|prompt.zsh|two-line reactive kaomoji prompt engine" \
                "settings|settings config|settings.zsh|interactive configuration hub & user preferences" \
                "tools|tools tool|tools.zsh|modern cli tool enhancements" \
                "exports|exports export env|exports.zsh|environment variables, path, default pager" \
                "core|core|core.zsh|history, completion, directory options" \
                "functions|functions func|functions.zsh|custom utility functions & git helpers" \
                "critic|critic roast roasts|roast.zsh|command typo syntax critic & session check-in" \
                "help|help|help.zsh|quick cheatsheet & reference guide" \
                "prefs|prefs user|$PREFS_FILE|raw user_prefs.conf key-value pairs" \
                "directory|directory dir all|dir:$dots_dir/zsh|browse zsh dotfiles in file manager"
            return $?
            ;;
        hypr|hyprland)
            _settings_open_module "[hyprland lua configs | choose module to edit]" "$dots_dir/hypr" "$arg" "" "lua" \
                "binds|binds bind keys|binds.lua|keybindings, mouse binds, hardware toggles" \
                "anims|anims anim animations|anims.lua|window animations & bezier curves" \
                "config|config conf general|config.lua|general gaps, borders, layout, decoration" \
                "monitors|monitors monitor mon|monitors.lua|display resolution, refresh rate, position" \
                "rules|rules rule|rules.lua|window rules, float rules, layer rules" \
                "startup|startup start exec|startup.lua|autostart daemons, wallpaper, polkit" \
                "colors|colors color theme|colors.lua|matugen theme color mappings" \
                "gestures|gestures gesture swipe|gestures.lua|touchpad workspace swipes" \
                "main|main init root|hyprland.lua|hyprland.lua root loader" \
                "directory|directory dir all|dir:$dots_dir/hypr|browse hyprland dotfiles in file manager"
            return $?
            ;;
        qs|quickshell)
            _settings_open_module "[quickshell configs | choose module to edit]" "$dots_dir/quickshell" "$arg" "widgets" "" \
                "shell|shell main root|shell.qml|shell.qml root desktop composition" \
                "theme|theme colors|Theme.qml|Theme.qml matugen tokens & dimensions" \
                "settings|settings conf|settings.conf|settings.conf quickshell runtime state" \
                "widgets|widgets widget|dir:widgets|browse widgets folder" \
                "scripts|scripts script|dir:scripts|cli.py, wallpaper.py, etc." \
                "bar|bar|dir:bar|status bar components" \
                "directory|directory dir all|dir:$dots_dir/quickshell|browse quickshell dotfiles in file manager"
            return $?
            ;;
        nix|nixos)
            _settings_open_module "[nixos configs | choose file to edit]" "$dots_dir/nixos" "$arg" "" "" \
                "config|config configuration conf|configuration.nix|configuration.nix - system packages, tlp, fan daemon" \
                "hardware|hardware hw|hardware-configuration.nix|hardware-configuration.nix - mount points & cpu drivers" \
                "flake|flake|$dots_dir/flake.nix|flake.nix - inputs & system outputs" \
                "fan|fan fancontrol|$dots_dir/pkgs/fan-control/default.nix|pkgs/fan-control/default.nix - fan control derivation" \
                "directory|directory dir all|dir:$dots_dir/nixos|browse nixos dotfiles in file manager"
            return $?
            ;;
        matugen)
            _settings_open_module "[matugen configs & templates]" "$dots_dir/matugen" "$arg" "templates" "" \
                "config|config conf toml|config.toml|config.toml matugen targets & hooks" \
                "ptyxis|ptyxis|templates/ptyxis-colors.palette|templates/ptyxis-colors.palette" \
                "gnome-shell|gnome-shell gnome|templates/gnome-shell.css|templates/gnome-shell.css" \
                "gtk4|gtk4|templates/gtk4.css|templates/gtk4.css" \
                "gtk3|gtk3|templates/gtk3.css|templates/gtk3.css" \
                "kitty|kitty|templates/kitty-colors.conf|templates/kitty-colors.conf" \
                "zsh|zsh|templates/zsh-colors.zsh|templates/zsh-colors.zsh" \
                "nvim|nvim|templates/nvim-colors.lua|templates/nvim-colors.lua" \
                "hypr|hypr hyprland|templates/hyprland-colors.lua|templates/hyprland-colors.lua" \
                "palette|palette qs|templates/palette.css|templates/palette.css" \
                "hooks|hooks scripts|dir:post-hook-scripts|browse post-hook-scripts/ folder" \
                "directory|directory dir all|dir:$dots_dir/matugen|browse matugen dotfiles"
            return $?
            ;;
        micro)
            _settings_edit_file "$HOME/.config/micro/settings.json"
            return $?
            ;;
        btop)
            _settings_edit_file "$dots_dir/btop/btop.conf"
            return $?
            ;;
        kitty)
            _settings_edit_file "$dots_dir/kitty/kitty.conf"
            return $?
            ;;
        list|show)
            _settings_msg info "zsh preferences (${PREFS_FILE})"
            [[ -f "$PREFS_FILE" ]] && command cat -- "$PREFS_FILE"
            return 0
            ;;
        editor)
            if [[ -n "$arg" ]]; then
                _save_pref "PREFERRED_EDITOR" "$arg"
            else
                next_ed="nvim"
                [[ "${PREFERRED_EDITOR:-micro}" == nvim ]] && next_ed="micro"
                _save_pref "PREFERRED_EDITOR" "$next_ed"
            fi
            _settings_msg ok "default editor set -> ${PREFERRED_EDITOR-}"
            return 0
            ;;
        fm|files|filemanager)
            if [[ -n "$arg" ]]; then
                _save_pref "PREFERRED_FILE_MANAGER" "$arg"
            else
                _pick_file_manager || return $?
            fi
            _settings_msg ok "preferred file manager set -> ${PREFERRED_FILE_MANAGER-}"
            return 0
            ;;
        prompt|style)
            if [[ -n "$arg" ]]; then
                st="${(L)arg}"
                # normalize legacy aliases cleanly on direct cli set too
                case "$st" in
                    unhinged)  st="open-line" ;;
                    gremlin)   st="face-prompt" ;;
                    cyberpunk) st="schematic" ;;
                esac
                if [[ "$st" == custom ]]; then
                    _save_pref "PROMPT_STYLE" "custom"
                else
                    _save_prefs "PROMPT_STYLE" "$st" "PROMPT_CUSTOM_NAME" ""
                fi
                _settings_msg ok "prompt style set -> ${st}"
                return 0
            fi
            ;;
        custom|builder|prompt-edit)
            _custom_prompt_builder
            return $?
            ;;
        prompts|presets|load-prompt)
            if [[ -n "$arg" ]]; then
                _prompt_load_preset "$arg"
            else
                _prompt_presets_hub
            fi
            return $?
            ;;
        save-prompt)
            _prompt_save_preset "$arg"
            return $?
            ;;
        symbol)
            if [[ -n "$arg" ]]; then
                _save_pref "PROMPT_SYMBOL" "$arg"
                _settings_msg ok "prompt symbol set -> ${arg}"
                return 0
            fi
            ;;
        accent)
            if [[ -n "$arg" ]]; then
                _save_pref "PROMPT_ACCENT" "$arg"
                _settings_msg ok "prompt accent set -> ${arg}"
                return 0
            fi
            ;;
        timermin|timer-min)
            if [[ -n "$arg" ]]; then
                _settings_int_cli CMD_TIMER_MIN "command timer threshold" "$arg" 0 3600 "s"
                return $?
            fi
            ;;
        slowmin|slow-min)
            if [[ -n "$arg" ]]; then
                _settings_int_cli PROMPT_SLOW_MIN "slow command threshold" "$arg" 1 3600 "s"
                return $?
            fi
            ;;
        branchmax|branch-max)
            if [[ -n "$arg" ]]; then
                _settings_int_cli PROMPT_GIT_BRANCH_MAX "max git branch length (0 = unlimited)" "$arg" 0 256 ""
                return $?
            fi
            ;;
        bantermin|banter-min)
            if [[ -n "$arg" ]]; then
                _settings_int_cli PROMPT_BANTER_MIN_COLS "banter min terminal columns" "$arg" 0 500 " cols"
                return $?
            fi
            ;;
        ascii)
            if [[ -n "$arg" ]]; then
                case "${(L)arg}" in
                    auto|true|false)
                        _save_pref "PROMPT_ASCII" "${(L)arg}"
                        _settings_msg ok "ascii fallback mode -> ${(L)arg}"
                        return 0
                        ;;
                    *)
                        _settings_msg err "expected auto|true|false for ascii mode, got '${arg}'"
                        return 1
                        ;;
                esac
            fi
            ;;
        kaomoji|mood)
            if [[ -n "$arg" ]]; then
                ks="${(L)arg}"
                case "$ks" in
                    doom) ks="deadpan" ;;
                    rage) ks="angry" ;;
                esac
                _save_pref "KAOMOJI_SET" "$ks"
                _settings_msg ok "kaomoji mood set -> ${ks}"
                return 0
            fi
            ;;
        blankline|newline)           _settings_bool_cli PROMPT_BLANK_LINE "prompt blank spacer line" "$arg"; return $? ;;
        shortpath|pwdonly|pwd-only)  _settings_bool_cli SHOW_PWD_ONLY "short folder-only path" "$arg"; return $? ;;
        shlvl)                       _settings_bool_cli SHOW_SHLVL "nested shell badge ([lvl:N])" "$arg"; return $? ;;
        nixshell|nix-shell)          _settings_bool_cli SHOW_NIX_SHELL "nix shell badge ([nix])" "$arg"; return $? ;;
        hideid|hide-identity|opsec)  _settings_bool_cli PROMPT_HIDE_IDENTITY "hide user@host in prompt" "$arg"; return $? ;;
        vicursor|vi-cursor)          _settings_bool_cli VI_CURSOR_SHAPE "vi cursor shape (bar/block)" "$arg"; return $? ;;
        git)                         _settings_bool_cli SHOW_GIT_PROMPT "git prompt details" "$arg"; return $? ;;
        timer)                       _settings_bool_cli SHOW_CMD_TIMER "execution timer" "$arg"; return $? ;;
        critic|roasts|roast)         _settings_bool_cli ENABLE_SYNTAX_CRITIC "syntax critic" "$arg"; return $? ;;
        checkin|greeting)            _settings_bool_cli SHOW_SESSION_CHECKIN "session check-in on open" "$arg"; return $? ;;
        transient)                   _settings_bool_cli TRANSIENT_PROMPT "transient prompt collapse" "$arg"; return $? ;;
        sudoprompt|sudo-prompt)      _settings_bool_cli SYNC_SUDO_PROMPT "sync sudo prompt with zsh" "$arg"; return $? ;;
        fastfetch)                   _settings_bool_cli SHOW_FASTFETCH "fastfetch on open" "$arg"; return $? ;;
        autols|auto-ls)              _settings_bool_cli AUTO_LS "auto-ls on cd" "$arg"; return $? ;;
        banter)                      _settings_bool_cli SHOW_PROMPT_BANTER "prompt banter" "$arg"; return $? ;;
        clock|time)                  _settings_bool_cli SHOW_TIMESTAMP "right prompt clock" "$arg"; return $? ;;
        focus)
            _apply_focus_preset
            _settings_msg ok "focus mode enabled (zero distractions, transient prompt)"
            return 0
            ;;
        aesthetic|rice|expressive)
            _apply_expressive_preset
            _settings_msg info "expressive preset enabled (reactive kaomoji, banter, and timer)"
            return 0
            ;;
        reset)
            _init_prefs || return 1
            if _settings_parse_kv_file "$PREFS_FILE" "${_SETTINGS_ALLOWED_KEYS[@]}"; then
                ri=1
                while (( ri + 1 <= ${#reply} )); do
                    typeset -g "${reply[$ri]}=${reply[$(( ri + 1 ))]}"
                    (( ri += 2 ))
                done
            fi
            _reload_prompt
            _settings_msg ok "reset zsh settings to factory stock"
            return 0
            ;;
        "")
            ;;
        *)
            _settings_msg err "unknown settings command: '${cmd}' (run 'settings --help')"
            return 2
            ;;
    esac

    if ! (( $+commands[fzf] )); then
        _settings_msg info "zsh preferences (${PREFS_FILE})"
        [[ -f "$PREFS_FILE" ]] && command cat -- "$PREFS_FILE"
        _settings_msg dim "tip: install fzf for the interactive menu or run 'config --help'"
        return 0
    fi

    while true; do
        items=(
            "󰈙 edit config files (nvim / hypr / zsh / qs / btop / kitty / matugen)"
            "󰞷 prompt style: [${PROMPT_STYLE:-two-line}]"
            "󰏫 custom prompt builder (${PROMPT_CUSTOM_NAME:-edit template})"
            "󰉋 saved prompt presets (save / load / delete)"
            "󰊠 prompt symbol: [${PROMPT_SYMBOL:-❯}]"
            "󰏘 prompt symbol accent: [${PROMPT_ACCENT:-primary}]"
            "󰄛 kaomoji mood set: [${KAOMOJI_SET:-reactive}]"
            "󰁕 transient prompt collapse: [${TRANSIENT_PROMPT:-false}]"
            "󰌾 sync sudo prompt with zsh: [${SYNC_SUDO_PROMPT:-true}]"
            "󰌑 blank line before multi-line prompt: [${PROMPT_BLANK_LINE:-true}]"
            "󰉋 short folder-only path: [${SHOW_PWD_ONLY:-false}]"
            "󰆍 nested shell badge ([lvl:N]): [${SHOW_SHLVL:-true}]"
            "󱄅 nix shell badge ([nix]): [${SHOW_NIX_SHELL:-true}]"
            "󰈉 hide user@host (opsec/streaming): [${PROMPT_HIDE_IDENTITY:-false}]"
            "󰌌 ascii fallback mode: [${PROMPT_ASCII:-auto}]"
            "󰏘 default editor: [${PREFERRED_EDITOR:-micro}]"
            "󰉋 preferred file manager: [${PREFERRED_FILE_MANAGER:-yazi}]"
            " git details in prompt: [${SHOW_GIT_PROMPT:-true}]"
            " git branch max length: [${PROMPT_GIT_BRANCH_MAX:-36}]"
            "󰁕 execution timer in prompt: [${SHOW_CMD_TIMER:-true}]"
            "󰔟 timer min threshold: [${CMD_TIMER_MIN:-1}s]"
            "󰉋 auto-listing (ls) on cd: [${AUTO_LS:-false}]"
            "󰄛 fastfetch on open: [${SHOW_FASTFETCH:-false}]"
            "󰄛 session check-in on open: [${SHOW_SESSION_CHECKIN:-false}]"
            "󰅚 syntax critic on typo: [${ENABLE_SYNTAX_CRITIC:-true}]"
            "󰄲 prompt banter on wide screen: [${SHOW_PROMPT_BANTER:-true}]"
            "󰥔 prompt clock/time: [${SHOW_TIMESTAMP:-true}]"
            "󰌌 keybinding mode: [${KEY_BIND_MODE:-vi}]"
            "󰇀 vi cursor shape (bar/block): [${VI_CURSOR_SHAPE:-true}]"
            "󰄲 focus mode: distraction-free preset"
            "󰄛 expressive preset: reactive prompt & banter"
            "󰄲 view help cheatsheet"
            "󰚰 recompile zsh bytecode (.zwc speedup)"
            "󰀦 purge .zwc bytecode cache (reset)"
            "󰅚 exit settings"
        )

        choice=$(print -rl -- "${items[@]}" | command fzf --header="[󰄛 settings & config center | select to customize]" --reverse --height=60%)
        [[ -z "$choice" || "$choice" == *"exit settings"* ]] && break

        case "$choice" in
            *"edit config files"*)
                f_choice=$(printf "%s\n" \
                    "neovim       (${dots_dir}/nvim/ -> keys, options, lsp...)" \
                    "hyprland     (${dots_dir}/hypr/ -> binds, anims, rules...)" \
                    "zsh          (${dots_dir}/zsh/  -> aliases, prompt, tools...)" \
                    "quickshell   (${dots_dir}/quickshell/ -> shell.qml, Theme.qml...)" \
                    "btop         (${dots_dir}/btop/btop.conf)" \
                    "kitty        (${dots_dir}/kitty/kitty.conf)" \
                    "matugen      (${dots_dir}/matugen/config.toml & templates)" \
                    "nixos        (${dots_dir}/nixos/ -> configuration.nix, flake...)" \
                    "micro        (~/.config/micro/settings.json)" \
                    "dotfiles     (open ${dots_dir} in file manager)" \
                    | command fzf --header="[choose config category to navigate]" --reverse --height=50%)
                case "$f_choice" in
                    *"neovim"*)     settings nvim ;;
                    *"hyprland"*)   settings hypr ;;
                    *"zsh"*)        settings zsh ;;
                    *"quickshell"*) settings qs ;;
                    *"btop"*)       settings btop ;;
                    *"kitty"*)      settings kitty ;;
                    *"matugen"*)    settings matugen ;;
                    *"nixos"*)      settings nixos ;;
                    *"micro"*)      _settings_edit_file "$HOME/.config/micro/settings.json" ;;
                    *"dotfiles"*)   _open_file_manager "$dots_dir" ;;
                esac
                ;;
            *"default editor"*)
                ed_choice=$(printf "%s\n" \
                    "micro (quick & lightweight)" \
                    "nvim  (modal power editor)" \
                    "hx    (helix modal rust editor)" \
                    | command fzf --header="[choose default editor]" --reverse --height=30%)
                [[ -n "$ed_choice" ]] && _save_pref "PREFERRED_EDITOR" "${ed_choice%% *}"
                ;;
            *"preferred file manager"*)
                _pick_file_manager
                ;;
            *"prompt style"*)
                s_choice=$(printf "%s\n" \
                    "two-line       (╭─[ user@host in dir ] face + ╰─ ❯)" \
                    "open-line      (╭── face user@host in dir + ╰─── ❯)" \
                    "bash           ([user@host:~/dir]$ classic bash style)" \
                    "pure           (minimal two-line: ~/dir + ❯)" \
                    "robby          (➜ dir git:(branch) oh-my-zsh classic)" \
                    "lambda         (λ ~/dir (git) clean functional)" \
                    "face-prompt    (uses the active kaomoji directly as the prompt symbol)" \
                    "kaomoji-speech (face 「dir」 user@host + ╰─ ❯)" \
                    "schematic      (┌──[ user@host :: dir ] face + └──╼ ❯)" \
                    "capsule        (rounded pill segments)" \
                    "single-line    (compact user@host in dir ❯)" \
                    "minimal        (clean dir ❯)" \
                    "bracket        ([user@host dir] ❯)" \
                    "custom         (use your custom {token} template)" \
                    | command fzf --header="[choose your prompt layout style]" --reverse --height=55%)
                if [[ -n "$s_choice" ]]; then
                    if [[ "${s_choice%% *}" == custom ]]; then
                        _save_pref "PROMPT_STYLE" "custom"
                    else
                        _save_prefs "PROMPT_STYLE" "${s_choice%% *}" "PROMPT_CUSTOM_NAME" ""
                    fi
                fi
                ;;
            *"custom prompt builder"*)
                _custom_prompt_builder
                ;;
            *"saved prompt presets"*)
                _prompt_presets_hub
                ;;
            *"kaomoji mood set"*)
                k_choice=$(printf "%s\n" \
                    "none      (no kaomoji)" \
                    "reactive  (switches expression with exit code, git state, crash, and slow commands)" \
                    "cats      (cat expressions: ᓚᘏᗢ, (=^･ω･^=), (=；ェ；=))" \
                    "cute      (cute expressions: (◕‿◕✿), (｡♥‿♥｡), (╥﹏╥))" \
                    "deadpan   (deadpan / tired: (눈_눈), (¬_¬ ), (x_x))" \
                    "angry     (angry / table-flip: (╯°□°)╯︵ ┻━┻, (ノಠ益ಠ)ノ, (╬ಠ益ಠ))" \
                    "feral     (unhinged / feral: (◉‿◉), (つ◉益◉)つ, (҂‾ ▵‾)︻デ═一)" \
                    "void      (eldritch / dead-eyed: (◉_◉), (⏓_⏓), †(◉_◉)†)" \
                    "bear      (bears: ʕ•ᴥ•ʔ, ʕノ•ᴥ•ʔノ ︵ ┻━┻, ʕ ಠᴥಠ ʔ)" \
                    "ascii     (plain ascii faces: (^_^), (>_<), (?_?))" \
                    | command fzf --header="[choose your kaomoji expression set]" --reverse --height=45%)
                [[ -n "$k_choice" ]] && _save_pref "KAOMOJI_SET" "${k_choice%% *}"
                ;;
            *"prompt symbol:"*)
                sym_choice=$(printf "%s\n" \
                    "❯  (default sharp arrow)" \
                    "▲  (triangle)" \
                    "⚡ (high voltage)" \
                    "󰄛  (hypr cat)" \
                    "λ  (lambda)" \
                    "\$  (unix classic)" \
                    ">  (simple chevron)" \
                    "%  (zsh percent)" \
                    ">> (double chevron)" \
                    "󰊠  (diamond)" \
                    | command fzf --header="[choose your prompt symbol character]" --reverse --height=40%)
                [[ -n "$sym_choice" ]] && _save_pref "PROMPT_SYMBOL" "${sym_choice%% *}"
                ;;
            *"prompt symbol accent"*)
                acc_choice=$(printf "%s\n" \
                    "primary    (wallpaper matugen primary accent)" \
                    "secondary  (wallpaper matugen secondary accent)" \
                    "tertiary   (wallpaper matugen tertiary accent)" \
                    "cyan       (bright cyan accent)" \
                    "green      (neon green accent)" \
                    "magenta    (lavender magenta accent)" \
                    "yellow     (golden yellow accent)" \
                    "red        (alert red accent)" \
                    "blue       (cobalt blue accent)" \
                    "white      (crisp white)" \
                    | command fzf --header="[choose your prompt arrow color accent]" --reverse --height=45%)
                [[ -n "$acc_choice" ]] && _save_pref "PROMPT_ACCENT" "${acc_choice%% *}"
                ;;
            *"transient prompt"*)            _toggle_pref "TRANSIENT_PROMPT" ;;
            *"sync sudo prompt"*)            _toggle_pref "SYNC_SUDO_PROMPT" ;;
            *"blank line before"*)           _toggle_pref "PROMPT_BLANK_LINE" ;;
            *"short folder-only"*)           _toggle_pref "SHOW_PWD_ONLY" ;;
            *"nested shell badge"*)          _toggle_pref "SHOW_SHLVL" ;;
            *"nix shell badge"*)             _toggle_pref "SHOW_NIX_SHELL" ;;
            *"hide user@host"*)              _toggle_pref "PROMPT_HIDE_IDENTITY" ;;
            *"ascii fallback mode"*)
                ascii_choice=$(printf "%s\n" \
                    "auto   (ascii on linux vt/dumb terms, nerd fonts elsewhere)" \
                    "true   (always plain ascii)" \
                    "false  (always unicode/nerd fonts)" \
                    | command fzf --header="[ascii fallback mode]" --reverse --height=30%)
                [[ -n "$ascii_choice" ]] && _save_pref "PROMPT_ASCII" "${ascii_choice%% *}"
                ;;
            *"git details"*)                 _toggle_pref "SHOW_GIT_PROMPT" ;;
            *"git branch max length"*)
                bmax_choice=$(printf "%s\n" \
                    "24   (tight splits)" \
                    "36   (default)" \
                    "50   (wide screens)" \
                    "0    (never truncate)" \
                    | command fzf --header="[max git branch name length]" --reverse --height=30%)
                [[ -n "$bmax_choice" ]] && _save_pref "PROMPT_GIT_BRANCH_MAX" "${bmax_choice%% *}"
                ;;
            *"execution timer"*)             _toggle_pref "SHOW_CMD_TIMER" ;;
            *"timer min threshold"*)
                tmin_choice=$(printf "%s\n" \
                    "0s   (always show command timer)" \
                    "1s   (default: 1 second or longer)" \
                    "2s   (2 seconds or longer)" \
                    "5s   (only long commands >= 5s)" \
                    "10s  (only heavy commands >= 10s)" \
                    | command fzf --header="[minimum duration before timer shows]" --reverse --height=35%)
                [[ -n "$tmin_choice" ]] && _save_pref "CMD_TIMER_MIN" "${tmin_choice%%s*}"
                ;;
            *"auto-listing"*)                _toggle_pref "AUTO_LS" ;;
            *"fastfetch"*)                   _toggle_pref "SHOW_FASTFETCH" ;;
            *"session check-in"*)            _toggle_pref "SHOW_SESSION_CHECKIN" ;;
            *"syntax critic"*)               _toggle_pref "ENABLE_SYNTAX_CRITIC" ;;
            *"prompt banter"*)               _toggle_pref "SHOW_PROMPT_BANTER" ;;
            *"prompt clock"*)                _toggle_pref "SHOW_TIMESTAMP" ;;
            *"vi cursor shape"*)
                _toggle_pref "VI_CURSOR_SHAPE"
                (( $+functions[_vi_cursor_update] )) && _vi_cursor_update
                ;;
            *"focus mode"*)
                _apply_focus_preset
                print -r -- ""
                _settings_msg ok "focus mode enabled (zero distractions, transient prompt). press enter..."
                read -r </dev/tty 2>/dev/null || true
                ;;
            *"expressive preset"*)
                _apply_expressive_preset
                print -r -- ""
                _settings_msg info "expressive preset enabled. press enter..."
                read -r </dev/tty 2>/dev/null || true
                ;;
            *"keybinding mode"*)
                if [[ "${KEY_BIND_MODE:-vi}" == emacs ]]; then
                    _save_pref "KEY_BIND_MODE" "vi"
                else
                    _save_pref "KEY_BIND_MODE" "emacs"
                fi
                (( $+functions[_apply_key_binds] )) && _apply_key_binds
                ;;
            *"view help cheatsheet"*)
                if (( $+functions[dots_help] )); then
                    dots_help
                elif (( $+functions[help] )); then
                    help
                else
                    _settings_msg warn "help cheatsheet function not loaded"
                fi
                print -r -- ""
                _settings_msg dim "press enter to return to settings..."
                read -r </dev/tty 2>/dev/null || true
                ;;
            *"recompile zsh"*)
                if (( $+functions[zrecompile] )); then
                    zrecompile 2>/dev/null || true
                elif (( $+functions[compile-zsh] )); then
                    compile-zsh 2>/dev/null || true
                fi
                print -r -- ""
                _settings_msg ok "compiled. press enter to continue..."
                read -r </dev/tty 2>/dev/null || true
                ;;
            *"purge .zwc"*)
                (( $+functions[zclean] )) && zclean 2>/dev/null || true
                print -r -- ""
                _settings_msg warn "purged. press enter to continue..."
                read -r </dev/tty 2>/dev/null || true
                ;;
        esac
    done

    _settings_msg ok "zsh preferences synced -> ${PREFS_FILE}"
    return 0
}

alias config="settings"
