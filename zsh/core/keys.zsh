# vi/emacs keybindings, cursor shapes, run-help, and inline sudo line toggle
KEYTIMEOUT=5

_vi_cursor_update() {
    emulate -L zsh
    unsetopt xtrace
    [[ -t 1 ]] || return 0
    if [[ "${KEY_BIND_MODE:-vi}" != "vi" || "${VI_CURSOR_SHAPE:-true}" != "true" ]]; then
        print -rn -- $'\e[0 q'
        return 0
    fi
    case "${1:-${KEYMAP:-main}}" in
        vicmd)      print -rn -- $'\e[2 q' ;;
        viins|main) print -rn -- $'\e[6 q' ;;
    esac
}

_vi_cursor_keymap_select() { _vi_cursor_update "${KEYMAP:-main}" }
_vi_cursor_line_init()     { _vi_cursor_update viins }
_vi_cursor_preexec() {
    emulate -L zsh
    unsetopt xtrace
    [[ -t 1 && "${KEY_BIND_MODE:-vi}" == "vi" && "${VI_CURSOR_SHAPE:-true}" == "true" ]] && print -rn -- $'\e[0 q'
}

_toggle_sudo_line() {
    emulate -L zsh
    unsetopt xtrace
    [[ -z "$BUFFER" ]] && zle up-history
    local lead="${BUFFER%%[![:space:]]*}"
    local body="${BUFFER#"$lead"}"
    if [[ "$body" == sudo\ * ]]; then
        BUFFER="${lead}${body#sudo }"
        (( CURSOR = CURSOR > 5 ? CURSOR - 5 : 0 ))
    else
        BUFFER="${lead}sudo ${body}"
        (( CURSOR += 5 ))
    fi
}

_expand_dots_accept_line() {
    emulate -L zsh
    unsetopt xtrace
    setopt extended_glob
    local trimmed="${BUFFER#"${BUFFER%%[![:space:]]*}"}"
    trimmed="${trimmed%"${trimmed##*[![:space:]]}"}"
    if [[ -z "${PREBUFFER-}" && "$trimmed" == ..## ]]; then
        BUFFER="up $(( ${#trimmed} - 1 ))"
    fi
    zle .accept-line
}

if [[ -o interactive ]]; then
    # replace default run-help=man alias with zsh's real run-help + subcommand helpers
    (( $+aliases[run-help] )) && unalias run-help
    autoload -Uz run-help run-help-git run-help-sudo run-help-ip run-help-ssh run-help-docker run-help-podman run-help-btrfs run-help-openssl

    autoload -Uz add-zsh-hook
    add-zsh-hook -d preexec _vi_cursor_preexec 2>/dev/null
    add-zsh-hook preexec _vi_cursor_preexec

    autoload -Uz bracketed-paste-magic && zle -N bracketed-paste bracketed-paste-magic
    autoload -Uz url-quote-magic && zle -N self-insert url-quote-magic
    autoload -Uz select-word-style && select-word-style bash
    autoload -Uz edit-command-line && zle -N edit-command-line
    autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
    zle -N up-line-or-beginning-search
    zle -N down-line-or-beginning-search
    zle -N _toggle_sudo_line
    zle -N accept-line _expand_dots_accept_line
    zle -N _vi_cursor_keymap_select
    zle -N _vi_cursor_line_init

    # hook zle events without clobbering widgets registered by plugins or prompt hooks
    # note: options[zle] is off during .zshrc startup even on a real tty, so check zmodload instead
    local _keys_zle_hooked=0
    if zmodload -i zsh/zle 2>/dev/null && autoload -Uz add-zle-hook-widget 2>/dev/null; then
        add-zle-hook-widget -d zle-keymap-select _vi_cursor_keymap_select 2>/dev/null || true
        add-zle-hook-widget -d zle-line-init _vi_cursor_line_init 2>/dev/null || true
        if add-zle-hook-widget zle-keymap-select _vi_cursor_keymap_select 2>/dev/null &&
           add-zle-hook-widget zle-line-init _vi_cursor_line_init 2>/dev/null; then
            _keys_zle_hooked=1
        fi
    fi
    if (( ! _keys_zle_hooked )); then
        zle -N zle-keymap-select _vi_cursor_keymap_select
        zle -N zle-line-init _vi_cursor_line_init
    fi
    unset _keys_zle_hooked

    _apply_key_binds() {
        emulate -L zsh
        unsetopt xtrace
        if [[ "${KEY_BIND_MODE:-vi}" == "vi" ]]; then
            bindkey -v
        else
            bindkey -e
        fi

        local _km
        local _up_w="up-line-or-beginning-search" _dn_w="down-line-or-beginning-search"
        if (( $+functions[history-substring-search-up] && $+functions[history-substring-search-down] )); then
            _up_w="history-substring-search-up"
            _dn_w="history-substring-search-down"
        fi

        for _km in emacs viins; do
            bindkey -M "$_km" '^[[H'    beginning-of-line
            bindkey -M "$_km" '^[OH'    beginning-of-line
            bindkey -M "$_km" '^[[F'    end-of-line
            bindkey -M "$_km" '^[OF'    end-of-line
            bindkey -M "$_km" '^[[3~'   delete-char
            bindkey -M "$_km" '^[[3;5~' kill-word
            bindkey -M "$_km" '^?'      backward-delete-char
            bindkey -M "$_km" '^[[1;5D' backward-word
            bindkey -M "$_km" '^[[1;5C' forward-word
            bindkey -M "$_km" '^[[Z'    reverse-menu-complete
            bindkey -M "$_km" '^[[A'    "$_up_w"
            bindkey -M "$_km" '^[OA'    "$_up_w"
            bindkey -M "$_km" '^[[B'    "$_dn_w"
            bindkey -M "$_km" '^[OB'    "$_dn_w"
            bindkey -M "$_km" '^X^E'    edit-command-line
            bindkey -M "$_km" '^[s'     _toggle_sudo_line
            bindkey -M "$_km" '^[h'     run-help
            bindkey -M "$_km" ' '       magic-space
        done
        bindkey -M emacs '\e\e'  _toggle_sudo_line
        bindkey -M vicmd '^[s'   _toggle_sudo_line
        bindkey -M vicmd '^[h'   run-help
        bindkey -M vicmd 'v'     edit-command-line
        bindkey -M vicmd '^[[3~' delete-char
        bindkey -M vicmd '^[[H'  beginning-of-line
        bindkey -M vicmd '^[OH'  beginning-of-line
        bindkey -M vicmd '^[[F'  end-of-line
        bindkey -M vicmd '^[OF'  end-of-line
        bindkey -M vicmd 'k'     "$_up_w"
        bindkey -M vicmd 'j'     "$_dn_w"
        [[ -n "${WIDGET-}" ]] && _vi_cursor_update
        return 0
    }

    _apply_key_binds
fi
