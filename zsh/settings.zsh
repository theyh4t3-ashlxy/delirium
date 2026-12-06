# settings: interactive zsh, prompt, and terminal customizer

PREFS_FILE="${PREFS_FILE:-${ZDOTDIR:-$HOME/.config/zsh}/user_prefs.conf}"

# single source of truth for stock defaults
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
    "PROMPT_CUSTOM_LEFT=\$'{nl}{id} {out}in {dir}{context} {face}{nl}{sym} '"
    "PROMPT_CUSTOM_RIGHT=''"
    "PROMPT_CUSTOM_NAME=''"
)

_open_file_manager() {
    local target="${1:-$HOME}"
    local fm="${PREFERRED_FILE_MANAGER:-yazi}"
    case "$fm" in
        yazi)
            if [[ -n "$TMUX" || -n "$KITTY_WINDOW_ID" || -t 1 ]]; then
                command yazi "$target"
            else
                uwsm app -- kitty -e yazi "$target" 2>/dev/null || kitty -e yazi "$target" 2>/dev/null || true
            fi
            ;;
        dolphin|nautilus|thunar)
            uwsm app -- "$fm" "$target" 2>/dev/null || "$fm" "$target" 2>/dev/null || xdg-open "$target" 2>/dev/null || true
            ;;
        *)
            if command -v "$fm" >/dev/null 2>&1; then
                "$fm" "$target" 2>/dev/null || true
            elif command -v yazi >/dev/null 2>&1; then
                command yazi "$target"
            else
                xdg-open "$target" 2>/dev/null || true
            fi
            ;;
    esac
}

_init_prefs() {
    mkdir -p -- "${PREFS_FILE:h}" 2>/dev/null || true
    print -rl -- "${DEFAULT_PREFS[@]}" > "$PREFS_FILE"
}

# initialize if missing; skip double-sourcing user_prefs.conf when sources.zsh already loaded it
local -i _prefs_created=0
if [[ ! -f "$PREFS_FILE" ]]; then
    _init_prefs
    _prefs_created=1
fi
if (( _prefs_created )) || [[ "${PREFS_FILE:A}" != "${0:A:h}/user_prefs.conf" ]]; then
    source "$PREFS_FILE" 2>/dev/null || true
fi
unset _prefs_created

if [[ -n "${SHOW_GREETING_ROAST:-}" && -z "${SHOW_SESSION_CHECKIN:-}" ]]; then
    SHOW_SESSION_CHECKIN="$SHOW_GREETING_ROAST"
    sed -i 's|^SHOW_GREETING_ROAST=|SHOW_SESSION_CHECKIN=|' "$PREFS_FILE" 2>/dev/null || true
fi
if [[ -n "${ENABLE_PSYCHO_ROASTS:-}" && -z "${ENABLE_SYNTAX_CRITIC:-}" ]]; then
    ENABLE_SYNTAX_CRITIC="$ENABLE_PSYCHO_ROASTS"
    sed -i 's|^ENABLE_PSYCHO_ROASTS=|ENABLE_SYNTAX_CRITIC=|' "$PREFS_FILE" 2>/dev/null || true
fi
case "${PROMPT_STYLE:-}" in
    unhinged) PROMPT_STYLE="open-line"; sed -i 's|^PROMPT_STYLE=unhinged|PROMPT_STYLE=open-line|' "$PREFS_FILE" 2>/dev/null || true ;;
    gremlin) PROMPT_STYLE="face-prompt"; sed -i 's|^PROMPT_STYLE=gremlin|PROMPT_STYLE=face-prompt|' "$PREFS_FILE" 2>/dev/null || true ;;
    cyberpunk) PROMPT_STYLE="schematic"; sed -i 's|^PROMPT_STYLE=cyberpunk|PROMPT_STYLE=schematic|' "$PREFS_FILE" 2>/dev/null || true ;;
esac
case "${KAOMOJI_SET:-}" in
    doom) KAOMOJI_SET="deadpan"; sed -i 's|^KAOMOJI_SET=doom|KAOMOJI_SET=deadpan|' "$PREFS_FILE" 2>/dev/null || true ;;
    rage) KAOMOJI_SET="angry"; sed -i 's|^KAOMOJI_SET=rage|KAOMOJI_SET=angry|' "$PREFS_FILE" 2>/dev/null || true ;;
esac

_reload_prompt() {
    (( $+functions[_gp_reload] )) && _gp_reload 2>/dev/null || true
}

_quote_pref_val() {
    emulate -L zsh
    local val="$1"
    if [[ -z "$val" || "$val" == *[[:space:]\'\"\\$\`\{\}\(\)\[\]\|\&\;\<\>\?\*#%~]* ]]; then
        REPLY="${(qqqq)val}"
    else
        REPLY="$val"
    fi
}

# batch-update key/value pairs in $PREFS_FILE in a single pass and reload prompt once
_save_prefs() {
    emulate -L zsh
    local -A updates=()
    local -a order=()
    local k val line entry REPLY
    while (( $# >= 2 )); do
        k="$1"; val="$2"; shift 2
        if (( ! ${+updates[$k]} )); then
            order+=("$k")
        fi
        updates[$k]="$val"
    done
    (( ${#order} )) || return 0

    local -a lines=()
    local -A seen=()
    if [[ -f "$PREFS_FILE" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            k="${line%%=*}"
            if [[ "$line" == *=* && ${+updates[$k]} -eq 1 ]]; then
                if (( ! ${+seen[$k]} )); then
                    _quote_pref_val "${updates[$k]}"
                    lines+=("${k}=${REPLY}")
                    seen[$k]=1
                fi
            else
                lines+=("$line")
            fi
        done < "$PREFS_FILE"
    fi
    for k in "${order[@]}"; do
        if (( ! ${+seen[$k]} )); then
            _quote_pref_val "${updates[$k]}"
            lines+=("${k}=${REPLY}")
        fi
    done

    mkdir -p -- "${PREFS_FILE:h}" 2>/dev/null || true
    local tmpfile
    tmpfile=$(mktemp -- "${PREFS_FILE:h}/.prefs.XXXXXX") || {
        print -r -- "${(F)lines}" >| "$PREFS_FILE"
        tmpfile=""
    }
    if [[ -n "$tmpfile" ]]; then
        if print -r -- "${(F)lines}" >| "$tmpfile"; then
            mv -f -- "$tmpfile" "$PREFS_FILE"
        else
            rm -f -- "$tmpfile" 2>/dev/null || true
            return 1
        fi
    fi

    for k in "${order[@]}"; do
        val="${updates[$k]}"
        typeset -g "${k}=${val}"
        if [[ "$k" == "PREFERRED_EDITOR" ]]; then
            export EDITOR="$val"
            export VISUAL="$val"
        fi
    done

    _reload_prompt
}

_save_pref() {
    _save_prefs "$1" "$2"
}

# generic boolean toggle using zsh indirect parameter expansion
_toggle_pref() {
    local key="$1"
    local cur="${(P)key}"
    local next="true"
    [[ "$cur" == "true" ]] && next="false"
    _save_prefs "$key" "$next"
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
    print -r -- "${XDG_STATE_HOME:-$HOME/.local/state}/zsh/prompts"
}

_prompt_preview() {
    (
        PROMPT_STYLE="${1:-custom}"
        PROMPT_CUSTOM_LEFT="${2-${PROMPT_CUSTOM_LEFT-}}"
        PROMPT_CUSTOM_RIGHT="${3-${PROMPT_CUSTOM_RIGHT-}}"
        _GP_EXIT="${4:-0}"
        if (( $+functions[_gp_colors] )); then
            _gp_colors
            _gp_git
            _gp_mood
            _gp_build
            print -P -- "${_GP_LEFT}ls -la"
            [[ -n "$_GP_RIGHT" ]] && print -P -- "%F{8}rprompt:%f ${_GP_RIGHT}"
        fi
    )
}

_prompt_save_preset() {
    emulate -L zsh
    local name="${1:-}" dir REPLY
    dir="$(_prompt_presets_dir)"

    if [[ -z "$name" ]]; then
        vared -p "preset name (e.g. chill-bar): " name || return 0
    fi
    name="${name//[^[:alnum:]_.-]/-}"
    name="${name##[-.]}"
    [[ -z "$name" ]] && { print -P "%F{red}󰅚 invalid preset name%f"; return 1; }

    mkdir -p "$dir"
    local target="$dir/${name}.prompt"
    local -a keys=(
        PROMPT_STYLE PROMPT_SYMBOL PROMPT_ACCENT PROMPT_BLANK_LINE
        SHOW_PWD_ONLY KAOMOJI_SET TRANSIENT_PROMPT
        PROMPT_CUSTOM_LEFT PROMPT_CUSTOM_RIGHT
    )
    local -a lines=("# saved prompt preset: ${name}")
    local k val
    for k in "${keys[@]}"; do
        val="${(P)k-}"
        _quote_pref_val "$val"
        lines+=("${k}=${REPLY}")
    done
    _quote_pref_val "$name"
    lines+=("PROMPT_CUSTOM_NAME=${REPLY}")

    print -r -- "${(F)lines}" > "$target"
    _save_pref "PROMPT_CUSTOM_NAME" "$name"
    print -P "%F{green}󰄲 saved prompt preset -> %B${name}%b (%F{8}${target}%f)"
}

_prompt_load_preset() {
    emulate -L zsh
    local name="${1:-}" dir target=""
    dir="$(_prompt_presets_dir)"
    [[ -d "$dir" ]] || { print -P "%F{yellow}󰀦 no saved prompt presets yet%f"; return 0; }

    if [[ -z "$name" ]]; then
        local -a files=("$dir"/*.prompt(N:t:r))
        (( ${#files} )) || { print -P "%F{yellow}󰀦 no saved prompt presets yet%f"; return 0; }
        name=$(printf "%s\n" "${files[@]}" | FZF_PDIR="$dir" fzf \
            --header="[saved prompt presets - select to load]" \
            --preview='cat "$FZF_PDIR"/{}.prompt' \
            --preview-window=right:55%:wrap \
            --reverse --height=45%)
        [[ -z "$name" ]] && return 0
    fi

    if [[ "$name" == */* || "$name" == *..* ]]; then
        print -P "%F{red}󰅚 invalid preset name: ${name}%f"
        return 1
    fi
    target="$dir/${name%.prompt}.prompt"
    [[ -f "$target" ]] || { print -P "%F{red}󰅚 preset not found: ${name}%f"; return 1; }

    local raw_data k v
    raw_data=$(
        unset PROMPT_STYLE PROMPT_SYMBOL PROMPT_ACCENT PROMPT_BLANK_LINE \
            SHOW_PWD_ONLY KAOMOJI_SET TRANSIENT_PROMPT \
            PROMPT_CUSTOM_LEFT PROMPT_CUSTOM_RIGHT PROMPT_CUSTOM_NAME
        source "$target" 2>/dev/null || exit 1
        for k in PROMPT_STYLE PROMPT_SYMBOL PROMPT_ACCENT PROMPT_BLANK_LINE \
            SHOW_PWD_ONLY KAOMOJI_SET TRANSIENT_PROMPT \
            PROMPT_CUSTOM_LEFT PROMPT_CUSTOM_RIGHT PROMPT_CUSTOM_NAME; do
            if (( ${+parameters[$k]} )); then
                printf '%s\0%s\0' "$k" "${(P)k}"
            fi
        done
    ) || { print -P "%F{red}󰅚 failed to read preset: ${target}%f"; return 1; }

    local -a kv=("${(@0)raw_data}")
    local -a batch=()
    local -i idx=1 loaded_name=0
    while (( idx + 1 <= ${#kv} )); do
        k="${kv[$idx]}"
        v="${kv[$((idx + 1))]}"
        [[ "$k" == "PROMPT_CUSTOM_NAME" ]] && loaded_name=1
        batch+=("$k" "$v")
        (( idx += 2 ))
    done
    (( ! loaded_name )) && batch+=("PROMPT_CUSTOM_NAME" "${name%.prompt}")
    (( ${#batch} )) && _save_prefs "${batch[@]}"

    print -P "%F{green}󰄲 loaded prompt preset -> %B${name%.prompt}%b%f"
    _prompt_preview "${PROMPT_STYLE:-two-line}"
}

_prompt_presets_hub() {
    emulate -L zsh
    local dir choice del_name
    dir="$(_prompt_presets_dir)"

    while true; do
        local -i pcount=0
        if [[ -d "$dir" ]]; then
            local -a pfiles=("$dir"/*.prompt(N))
            pcount=${#pfiles}
        fi
        choice=$(printf "%s\n" \
            "󰉋 load saved preset (${pcount} available)" \
            "󰆓 save current prompt as new preset" \
            "󰆴 delete a saved preset" \
            "󰈙 open presets folder (${dir})" \
            "󰁍 back" \
            | fzf --header="[saved prompt profiles - active: ${PROMPT_CUSTOM_NAME:-none}]" --reverse --height=35%)
        [[ -z "$choice" || "$choice" == *"back"* ]] && break

        case "$choice" in
            *"load saved"*)    _prompt_load_preset ;;
            *"save current"*)  _prompt_save_preset ;;
            *"open presets"*)  mkdir -p "$dir"; _open_file_manager "$dir" ;;
            *"delete a saved"*)
                if [[ -d "$dir" ]]; then
                    local -a files=("$dir"/*.prompt(N:t:r))
                    (( ${#files} )) || continue
                    del_name=$(printf "%s\n" "${files[@]}" | fzf --header="[choose preset to delete]" --reverse --height=35%)
                    if [[ -n "$del_name" && -f "$dir/${del_name}.prompt" ]]; then
                        command rm -f -- "$dir/${del_name}.prompt"
                        [[ "${PROMPT_CUSTOM_NAME:-}" == "$del_name" ]] && _save_pref "PROMPT_CUSTOM_NAME" ""
                        print -P "%F{yellow}󰆴 deleted preset: ${del_name}%f"
                    fi
                fi
                ;;
        esac
    done
}

_custom_prompt_builder() {
    emulate -L zsh
    local choice tok_choice tpl_choice edited=""
    local -a left_tokens=(
        "{nl}      newline (for multi-line prompt)"
        "{id}      user@host"
        "{user}    username only"
        "{host}    hostname only"
        "{dir}     working dir (respects shortpath setting)"
        "{pwd}     current folder name only"
        "{full}    full ~/... path"
        "{git}     git branch badge + counts"
        "{branch}  plain branch name only"
        "{venv}    python/conda env badge"
        "{extras}  lock / jobs / ssh / shlvl"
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
        "{exit}    non-zero exit code badge"
        "{timer}   last command duration"
        "{banter}  wide-screen banter line"
        "{time}    timestamp (respects clock toggle)"
        "{time24}  24h clock always"
        "{time12}  12h clock always"
        "{date}    mm/dd date"
        "{git}     git badge"
        "{face}    active kaomoji"
    )

    while true; do
        local d_left="${PROMPT_CUSTOM_LEFT-}"
        [[ -z "$d_left" ]] && d_left='{nl}{id} {out}in {dir}{context} {face}{nl}{sym} '
        print ""
        print -P "%F{4}󰞷 live custom prompt preview:%f"
        _prompt_preview "custom"
        print -Pn "%F{8}left:%f  "
        print -r -- "${d_left}"
        print -Pn "%F{8}right:%f "
        print -r -- "${PROMPT_CUSTOM_RIGHT:-<auto default right prompt>}"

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
            | fzf --header="[custom prompt builder - tokens + zsh % codes supported]" --reverse --height=45%)
        [[ -z "$choice" || "$choice" == *"back"* ]] && break

        case "$choice" in
            *"edit left template"*)
                print -P "%F{8}tokens: {nl} {id} {user} {host} {dir} {pwd} {full} {git} {branch} {venv} {extras} {face} {sym} {dollar} {pri} {sec} {ter} {out} {acc} {rst}%f"
                edited="$d_left"
                if vared -p "left> " edited; then
                    _save_pref "PROMPT_CUSTOM_LEFT" "$edited"
                    _save_pref "PROMPT_STYLE" "custom"
                    _save_pref "PROMPT_CUSTOM_NAME" ""
                fi
                ;;
            *"edit right template"*)
                print -P "%F{8}tokens: {exit} {timer} {banter} {time} {time24} {time12} {date} (blank = default smart right prompt, 'none' = empty)%f"
                edited="${PROMPT_CUSTOM_RIGHT-}"
                if vared -p "right> " edited; then
                    _save_pref "PROMPT_CUSTOM_RIGHT" "$edited"
                    _save_pref "PROMPT_STYLE" "custom"
                    _save_pref "PROMPT_CUSTOM_NAME" ""
                fi
                ;;
            *"append token to left"*)
                tok_choice=$(printf "%s\n" "${left_tokens[@]}" | fzf --header="[choose token to append to left template]" --reverse --height=55%)
                if [[ -n "$tok_choice" ]]; then
                    local tok="${tok_choice%% *}"
                    local cur="$d_left"
                    local sep=""
                    [[ -n "$cur" && "$cur" != *" " && "$cur" != *"{nl}" && "$tok" != "{nl}" && "$tok" != "{git}" && "$tok" != "{venv}" && "$tok" != "{extras}" && "$tok" != "{context}" && "$tok" != "{rst}" ]] && sep=" "
                    _save_pref "PROMPT_CUSTOM_LEFT" "${cur}${sep}${tok}"
                    _save_pref "PROMPT_STYLE" "custom"
                    _save_pref "PROMPT_CUSTOM_NAME" ""
                fi
                ;;
            *"append token to right"*)
                tok_choice=$(printf "%s\n" "${right_tokens[@]}" | fzf --header="[choose token to append to right template]" --reverse --height=45%)
                if [[ -n "$tok_choice" ]]; then
                    local tok="${tok_choice%% *}"
                    local cur="${PROMPT_CUSTOM_RIGHT-}"
                    [[ "$cur" == "none" ]] && cur=""
                    local sep=""
                    [[ -n "$cur" && "$cur" != *" " ]] && sep=" "
                    _save_pref "PROMPT_CUSTOM_RIGHT" "${cur}${sep}${tok}"
                    _save_pref "PROMPT_STYLE" "custom"
                    _save_pref "PROMPT_CUSTOM_NAME" ""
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
                    | fzf --header="[choose a custom starter template]" --reverse --height=40%)
                if [[ -n "$tpl_choice" ]]; then
                    _save_pref "PROMPT_CUSTOM_LEFT" "${tpl_choice#* :: }"
                    _save_pref "PROMPT_STYLE" "custom"
                    _save_pref "PROMPT_CUSTOM_NAME" ""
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
}

_settings_resolve_spec_path() {
    local base_dir="$1" p="$2"
    if [[ "$p" == dir:* ]]; then
        local sub="${p#dir:}"
        [[ "$sub" == /* ]] && REPLY="dir:$sub" || REPLY="dir:${base_dir}/${sub}"
    elif [[ "$p" == /* ]]; then
        REPLY="$p"
    else
        REPLY="${base_dir}/${p}"
    fi
}

_settings_open_module() {
    emulate -L zsh
    local header="$1" base_dir="$2" arg="$3" subdirs="$4" ext="$5"
    shift 5
    local -a specs=("$@")
    local target_file="" spec s_id s_al s_path s_desc al REPLY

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
            local -a probes=("$base_dir/$arg")
            [[ -n "$ext" ]] && probes+=("$base_dir/${arg}.${ext}")
            local sd
            for sd in ${(s.:.)subdirs}; do
                [[ -z "$sd" ]] && continue
                probes+=("$base_dir/$sd/$arg")
                [[ -n "$ext" ]] && probes+=("$base_dir/$sd/${arg}.${ext}")
            done
            local cand
            for cand in "${probes[@]}"; do
                if [[ -f "$cand" ]]; then
                    target_file="$cand"
                    break
                fi
            done
        fi
    fi

    if [[ -z "$target_file" ]]; then
        local -a menu_rows=()
        for spec in "${specs[@]}"; do
            IFS='|' read -r s_id s_al s_path s_desc <<< "$spec"
            menu_rows+=("$(printf '%-12s(%s)' "$s_id" "$s_desc")")
        done
        local pick
        pick=$(printf "%s\n" "${menu_rows[@]}" | fzf --header="$header" --reverse --height=50%)
        [[ -z "$pick" ]] && return 0
        local sel="${pick%% *}"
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
        print -P "%F{red}󰅚 file not found: ${target_file}%f"
    fi
    return 0
}

_settings_edit_file() {
    emulate -L zsh
    local target_file="$1"
    local -a ed_cmd=(${=${EDITOR:-micro}})
    "${ed_cmd[@]}" "$target_file"
}

_pick_file_manager() {
    emulate -L zsh
    local fm_pick
    fm_pick=$(printf "%s\n" \
        "yazi      (terminal file manager with image previews & vim keybinds)" \
        "dolphin   (kde plasma powerhouse gui)" \
        "nautilus  (gnome modern minimal gui)" \
        "thunar    (xfce classic lightweight gui)" \
        | fzf --header="[choose your preferred file manager]" --reverse --height=35%)
    [[ -n "$fm_pick" ]] && _save_pref "PREFERRED_FILE_MANAGER" "${fm_pick%% *}"
}

_settings_bool_cli() {
    local key="$1" label="$2" val="$3"
    if [[ -n "$val" ]]; then
        case "${val:l}" in
            true|on|1|yes)   _save_pref "$key" "true" ;;
            false|off|0|no)  _save_pref "$key" "false" ;;
            *)
                print -P "%F{red}error:%f expected true|false for ${label}, got '${val}'"
                return 1
                ;;
        esac
    else
        _toggle_pref "$key"
    fi
    print -P "%F{green}󰄲 ${label} -> %B${(P)key}%b%f"
}

settings() {
    local cmd="${1:-}"
    local arg="${2:-}"
    local dots_dir="$HOME/.local/share/dotfiles"
    local choice="" f_choice="" ed_choice="" s_choice="" k_choice="" sym_choice="" acc_choice=""
    local -a items

    case "$cmd" in
        dots)
            builtin cd "$dots_dir" && ls
            return 0
            ;;
        nvim|neovim)
            _settings_open_module "[neovim lua configs - choose module to edit]" "$dots_dir/nvim" "$arg" "lua/config:lua/plugins:lua/plugins/lsp" "lua" \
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
                "directory|directory dir all|dir:$dots_dir/nvim|browse ~/.local/share/dotfiles/nvim in file manager"
            return 0
            ;;
        zsh)
            _settings_open_module "[zsh configs - choose module to edit]" "$dots_dir/zsh" "$arg" "" "zsh" \
                "aliases|aliases alias|aliases.zsh|cli aliases, shorthand commands" \
                "prompt|prompt theme|prompt.zsh|two-line reactive kaomoji prompt engine" \
                "settings|settings config|settings.zsh|interactive configuration hub & user preferences" \
                "tools|tools tool|tools.zsh|modern cli tool enhancements - bat, eza, fzf" \
                "exports|exports export env|exports.zsh|environment variables, path, default pager" \
                "core|core|core.zsh|history, completion, directory options" \
                "functions|functions func|functions.zsh|custom utility functions & git helpers" \
                "critic|critic roast roasts|roast.zsh|command typo syntax critic & session check-in" \
                "help|help|help.zsh|quick cheatsheet & reference guide" \
                "prefs|prefs user|$PREFS_FILE|raw user_prefs.conf key-value pairs" \
                "directory|directory dir all|dir:$dots_dir/zsh|browse ~/.local/share/dotfiles/zsh in file manager"
            return 0
            ;;
        hypr|hyprland)
            _settings_open_module "[hyprland lua configs - choose module to edit]" "$dots_dir/hypr" "$arg" "" "lua" \
                "binds|binds bind keys|binds.lua|keybindings, mouse binds, hardware toggles" \
                "anims|anims anim animations|anims.lua|window animations & bezier curves" \
                "config|config conf general|config.lua|general gaps, borders, layout, decoration" \
                "monitors|monitors monitor mon|monitors.lua|display resolution, refresh rate, position" \
                "rules|rules rule|rules.lua|window rules, float rules, layer rules" \
                "startup|startup start exec|startup.lua|autostart daemons, wallpaper, polkit" \
                "colors|colors color theme|colors.lua|matugen theme color mappings" \
                "gestures|gestures gesture swipe|gestures.lua|touchpad workspace swipes" \
                "main|main init root|hyprland.lua|hyprland.lua root loader" \
                "directory|directory dir all|dir:$dots_dir/hypr|browse ~/.local/share/dotfiles/hypr in file manager"
            return 0
            ;;
        qs|quickshell)
            _settings_open_module "[quickshell configs - choose module to edit]" "$dots_dir/quickshell" "$arg" "widgets" "" \
                "shell|shell main root|shell.qml|shell.qml root desktop composition" \
                "theme|theme colors|Theme.qml|Theme.qml matugen tokens & dimensions" \
                "settings|settings conf|settings.conf|settings.conf quickshell runtime state" \
                "widgets|widgets widget|dir:widgets|browse widgets folder" \
                "scripts|scripts script|dir:scripts|cli.py, wallpaper.py, etc." \
                "bar|bar|dir:bar|status bar components" \
                "directory|directory dir all|dir:$dots_dir/quickshell|browse ~/.local/share/dotfiles/quickshell in file manager"
            return 0
            ;;
        nix|nixos)
            _settings_open_module "[nixos configs - choose file to edit]" "$dots_dir/nixos" "$arg" "" "" \
                "config|config configuration conf|configuration.nix|configuration.nix - system packages, tlp, fan daemon" \
                "hardware|hardware hw|hardware-configuration.nix|hardware-configuration.nix - mount points & cpu drivers" \
                "flake|flake|$dots_dir/flake.nix|flake.nix - inputs & system outputs" \
                "fan|fan fancontrol|$dots_dir/pkgs/fan-control/default.nix|pkgs/fan-control/default.nix - fan control derivation" \
                "directory|directory dir all|dir:$dots_dir/nixos|browse ~/.local/share/dotfiles/nixos in file manager"
            return 0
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
                "directory|directory dir all|dir:$dots_dir/matugen|browse ~/.local/share/dotfiles/matugen"
            return 0
            ;;
        micro)
            _settings_edit_file "$HOME/.config/micro/settings.json"
            return 0
            ;;
        btop)
            _settings_edit_file "$dots_dir/btop/btop.conf"
            return 0
            ;;
        kitty)
            _settings_edit_file "$dots_dir/kitty/kitty.conf"
            return 0
            ;;
        list|show)
            print -P "%F{141}󰄛 zsh preferences (%B${PREFS_FILE}%b)%f"
            command cat "$PREFS_FILE"
            return 0
            ;;
        editor)
            if [[ -n "$arg" ]]; then
                _save_pref "PREFERRED_EDITOR" "$arg"
            else
                local next="nvim"
                [[ "${PREFERRED_EDITOR:-micro}" == "nvim" ]] && next="micro"
                _save_pref "PREFERRED_EDITOR" "$next"
            fi
            print -P "%F{green}󰄲 default editor set -> %B${PREFERRED_EDITOR}%b%f"
            return 0
            ;;
        fm|files|filemanager)
            if [[ -n "$arg" ]]; then
                _save_pref "PREFERRED_FILE_MANAGER" "$arg"
            else
                _pick_file_manager || return 0
            fi
            print -P "%F{green}󰄲 preferred file manager set -> %B${PREFERRED_FILE_MANAGER}%b%f"
            return 0
            ;;
        prompt|style)
            if [[ -n "$arg" ]]; then
                _save_prefs "PROMPT_STYLE" "$arg" "PROMPT_CUSTOM_NAME" ""
                print -P "%F{green}󰄲 prompt style set -> %B$arg%b%f"
                return 0
            fi
            ;;
        custom|builder|prompt-edit)
            _custom_prompt_builder
            return 0
            ;;
        prompts|presets|load-prompt)
            if [[ -n "$arg" ]]; then
                _prompt_load_preset "$arg"
            else
                _prompt_presets_hub
            fi
            return 0
            ;;
        save-prompt)
            _prompt_save_preset "$arg"
            return 0
            ;;
        symbol)
            if [[ -n "$arg" ]]; then
                _save_pref "PROMPT_SYMBOL" "$arg"
                print -P "%F{green}󰄲 prompt symbol set -> %B$arg%b%f"
                return 0
            fi
            ;;
        accent)
            if [[ -n "$arg" ]]; then
                _save_pref "PROMPT_ACCENT" "$arg"
                print -P "%F{green}󰄲 prompt accent set -> %B$arg%b%f"
                return 0
            fi
            ;;
        timermin|timer-min)
            if [[ -n "$arg" ]]; then
                _save_pref "CMD_TIMER_MIN" "$arg"
                print -P "%F{green}󰄲 command timer threshold -> %B${CMD_TIMER_MIN}s%b%f"
                return 0
            fi
            ;;
        kaomoji|mood)
            if [[ -n "$arg" ]]; then
                _save_pref "KAOMOJI_SET" "$arg"
                print -P "%F{green}󰄲 kaomoji mood set -> %B$arg%b%f"
                return 0
            fi
            ;;
        blankline|newline)      _settings_bool_cli PROMPT_BLANK_LINE "prompt blank spacer line" "$arg"; return ;;
        shortpath|pwdonly|pwd-only) _settings_bool_cli SHOW_PWD_ONLY "short folder-only path" "$arg"; return ;;
        shlvl)                  _settings_bool_cli SHOW_SHLVL "nested shell badge ([lvl:N])" "$arg"; return ;;
        vicursor|vi-cursor)     _settings_bool_cli VI_CURSOR_SHAPE "vi cursor shape (bar/block)" "$arg"; return ;;
        git)                    _settings_bool_cli SHOW_GIT_PROMPT "git prompt details" "$arg"; return ;;
        timer)                  _settings_bool_cli SHOW_CMD_TIMER "execution timer" "$arg"; return ;;
        critic|roasts|roast)    _settings_bool_cli ENABLE_SYNTAX_CRITIC "syntax critic" "$arg"; return ;;
        checkin|greeting)       _settings_bool_cli SHOW_SESSION_CHECKIN "session check-in on open" "$arg"; return ;;
        transient)              _settings_bool_cli TRANSIENT_PROMPT "transient prompt collapse" "$arg"; return ;;
        fastfetch)              _settings_bool_cli SHOW_FASTFETCH "fastfetch on open" "$arg"; return ;;
        autols|auto-ls)         _settings_bool_cli AUTO_LS "auto-ls on cd" "$arg"; return ;;
        banter)                 _settings_bool_cli SHOW_PROMPT_BANTER "prompt banter" "$arg"; return ;;
        clock|time)             _settings_bool_cli SHOW_TIMESTAMP "right prompt clock" "$arg"; return ;;
        focus)
            _apply_focus_preset
            print -P "%F{green}󰄲 focus mode enabled (zero distractions, transient prompt)%f"
            return 0
            ;;
        aesthetic|rice|expressive)
            _apply_expressive_preset
            print -P "%F{magenta}󰄛 expressive preset enabled (reactive kaomoji, banter, and timer)%f"
            return 0
            ;;
        reset)
            _init_prefs
            source "$PREFS_FILE"
            _reload_prompt
            print -P "%F{green}󰄲 reset zsh settings to factory stock%f"
            return 0
            ;;
    esac

    if ! (( $+commands[fzf] )); then
        print -P "%F{141}󰄛 zsh preferences%f"
        command cat "$PREFS_FILE"
        print -P "%F{244}tip: install fzf for the interactive menu or use 'config <key> <val>'%f"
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
            "󰌑 blank line before multi-line prompt: [${PROMPT_BLANK_LINE:-true}]"
            "󰉋 short folder-only path: [${SHOW_PWD_ONLY:-false}]"
            "󰆍 nested shell badge ([lvl:N]): [${SHOW_SHLVL:-true}]"
            "󰏘 default editor: [${PREFERRED_EDITOR:-micro}]"
            "󰉋 preferred file manager: [${PREFERRED_FILE_MANAGER:-yazi}]"
            " git details in prompt: [${SHOW_GIT_PROMPT:-true}]"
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

        choice=$(printf "%s\n" "${items[@]}" | fzf --header="[󰄛 settings & config center - select to customize]" --reverse --height=60%)
        [[ -z "$choice" || "$choice" == *"exit settings"* ]] && break

        case "$choice" in
            *"edit config files"*)
                f_choice=$(printf "%s\n" \
                    "neovim       (~/.local/share/dotfiles/nvim/ -> keys, options, lsp...)" \
                    "hyprland     (~/.local/share/dotfiles/hypr/ -> binds, anims, rules...)" \
                    "zsh          (~/.local/share/dotfiles/zsh/  -> aliases, prompt, tools...)" \
                    "quickshell   (~/.local/share/dotfiles/quickshell/ -> shell.qml, Theme.qml...)" \
                    "btop         (~/.local/share/dotfiles/btop/btop.conf)" \
                    "kitty        (~/.local/share/dotfiles/kitty/kitty.conf)" \
                    "matugen      (~/.local/share/dotfiles/matugen/config.toml & templates)" \
                    "nixos        (~/.local/share/dotfiles/nixos/ -> configuration.nix, flake...)" \
                    "micro        (~/.config/micro/settings.json)" \
                    "dotfiles     (open ~/.local/share/dotfiles in file manager)" \
                    | fzf --header="[choose config category to navigate]" --reverse --height=50%)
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
                ed_choice=$(printf "%s\n" "micro (quick & lightweight)" "nvim  (modal power editor)" | fzf --header="[choose default editor]" --reverse --height=30%)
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
                    | fzf --header="[choose your prompt layout style]" --reverse --height=55%)
                if [[ -n "$s_choice" ]]; then
                    if [[ "${s_choice%% *}" == "custom" ]]; then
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
                    "reactive  (switches expression with exit code, git state, and slow commands)" \
                    "cats      (cat expressions: ᓚᘏᗢ, (=^･ω･^=), (=；ェ；=))" \
                    "cute      (cute expressions: (◕‿◕✿), (｡♥‿♥｡), (╥﹏╥))" \
                    "deadpan   (deadpan / tired: (눈_눈), (¬_¬ ), (x_x))" \
                    "angry     (angry / table-flip: (╯°□°)╯︵ ┻━┻, (ノಠ益ಠ)ノ, (╬ಠ益ಠ))" \
                    "ascii     (plain ascii faces: (^_^), (>_<), (?_?))" \
                    | fzf --header="[choose your kaomoji expression set]" --reverse --height=40%)
                [[ -n "$k_choice" ]] && _save_pref "KAOMOJI_SET" "${k_choice%% *}"
                ;;
            *"prompt symbol:"*)
                sym_choice=$(printf "%s\n" \
                    "❯  (default sharp arrow)" \
                    "▲  (triangle)" \
                    "⚡ (high voltage)" \
                    "󰄛  (hypr cat)" \
                    "λ  (lambda)" \
                    "$  (unix classic)" \
                    ">  (simple chevron)" \
                    "%  (zsh percent)" \
                    ">> (double chevron)" \
                    "󰊠 (diamond)" \
                    | fzf --header="[choose your prompt symbol character]" --reverse --height=40%)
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
                    "white      (crisp white)" \
                    | fzf --header="[choose your prompt arrow color accent]" --reverse --height=40%)
                [[ -n "$acc_choice" ]] && _save_pref "PROMPT_ACCENT" "${acc_choice%% *}"
                ;;
            *"transient prompt"*)            _toggle_pref "TRANSIENT_PROMPT" ;;
            *"blank line before"*)           _toggle_pref "PROMPT_BLANK_LINE" ;;
            *"short folder-only"*)           _toggle_pref "SHOW_PWD_ONLY" ;;
            *"nested shell badge"*)          _toggle_pref "SHOW_SHLVL" ;;
            *"git details"*)                 _toggle_pref "SHOW_GIT_PROMPT" ;;
            *"execution timer"*)             _toggle_pref "SHOW_CMD_TIMER" ;;
            *"timer min threshold"*)
                local tmin_choice
                tmin_choice=$(printf "%s\n" \
                    "0s   (always show command timer)" \
                    "1s   (default: 1 second or longer)" \
                    "2s   (2 seconds or longer)" \
                    "5s   (only long commands >= 5s)" \
                    "10s  (only heavy commands >= 10s)" \
                    | fzf --header="[minimum duration before timer shows]" --reverse --height=35%)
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
                print -Pn "\n%F{green}󰄲 focus mode enabled (zero distractions, transient prompt). press enter...%f"
                read -r </dev/tty 2>/dev/null || true
                ;;
            *"expressive preset"*)
                _apply_expressive_preset
                print -Pn "\n%F{magenta}󰄛 expressive preset enabled. press enter...%f"
                read -r </dev/tty 2>/dev/null || true
                ;;
            *"keybinding mode"*)
                if [[ "$KEY_BIND_MODE" == "emacs" ]]; then
                    _save_pref "KEY_BIND_MODE" "vi"
                else
                    _save_pref "KEY_BIND_MODE" "emacs"
                fi
                (( $+functions[_apply_key_binds] )) && _apply_key_binds
                ;;
            *"view help cheatsheet"*)
                (( $+functions[dots_help] )) && dots_help || (( $+functions[help] )) && help
                print -Pn "\n%F{244}press enter to return to settings...%f"
                read -r </dev/tty 2>/dev/null || true
                ;;
            *"recompile zsh"*)
                (( $+functions[zrecompile] )) && zrecompile 2>/dev/null || (( $+functions[compile-zsh] )) && compile-zsh 2>/dev/null || true
                print -Pn "\n%F{green}󰄲 compiled. press enter to continue...%f"
                read -r </dev/tty 2>/dev/null || true
                ;;
            *"purge .zwc"*)
                (( $+functions[zclean] )) && zclean 2>/dev/null || true
                print -Pn "\n%F{yellow}󰀦 purged. press enter to continue...%f"
                read -r </dev/tty 2>/dev/null || true
                ;;
        esac
    done

    print -P "%F{green}󰄲 zsh preferences synced -> ${PREFS_FILE}%f"
}

alias config="settings"
