# prompt setup; keep top-level resilient to set -e, set -u, and weird shell options
autoload -Uz add-zsh-hook 2>/dev/null || true
zmodload -i zsh/datetime 2>/dev/null || true
zmodload -i zsh/terminfo 2>/dev/null || true

typeset -gi _GP_EXIT=0 _GP_RAN=0 _GP_LAST_RAN=0 _GP_ELAPSED=0
typeset -gi _GP_DIRTY=0 _GP_CONFLICT=0 _GP_IS_MULTILINE=0
typeset -gi _GP_ACCEPTED=0 _GP_ZLE_HOOKED=0 _GP_LAST_WAS_130=0 _GP_SUDO_OWNED=0
typeset -gi _GP_OPT_PSUBST=0 _GP_OPT_PBANG=0
typeset -gi _GP_NO_COLOR=0 _GP_COLORS_8=0 _GP_ASCII=0
typeset -gi _GP_TSTP_EXIT=0
typeset -g  _GP_START="" _GP_MOOD_KEY="" _GP_ACTION=""
typeset -g  _GP_FACE="" _GP_BANTER=""
typeset -g  _GP_LAST_FACE="" _GP_LAST_BANTER=""
typeset -ga _GP_BANTER_RECENT=()
typeset -g  _GP_LEFT="" _GP_RIGHT="" _GP_GIT="" _GP_BRANCH=""
typeset -g  _GP_TRANSIENT_LEFT=""

# portable sigtstp exit code (148 on linux, 146 on macos/bsd, no hardcoded magic numbers)
() {
    emulate -L zsh
    unsetopt xtrace
    local -i idx=${signals[(Ie)TSTP]}
    (( idx > 1 )) && _GP_TSTP_EXIT=$(( 128 + idx - 1 ))
}

# read global prompt options before emulate resets them to zsh defaults
_gp_sync_opts() {
    _GP_OPT_PSUBST=0
    _GP_OPT_PBANG=0
    if [[ -o prompt_subst ]]; then
        _GP_OPT_PSUBST=1
    fi
    if [[ -o prompt_bang ]]; then
        _GP_OPT_PBANG=1
    fi
    return 0
}

# assign prompts safely whether prompt_subst is enabled or disabled
# when on, single-quoted indirection stops $(cmd), backticks, and $vars in branch names from running
# when off, direct assignment stops zsh from printing a literal dollar-brace variable name
_gp_set_prompts() {
    emulate -L zsh
    unsetopt xtrace
    if (( _GP_OPT_PSUBST )); then
        PROMPT='${_GP_LEFT-}'
        RPROMPT='${_GP_RIGHT-}'
    else
        PROMPT="$_GP_LEFT"
        RPROMPT="$_GP_RIGHT"
    fi
    return 0
}

# strip c0/del controls, 8-bit c1 controls, and unicode bidi overrides
_gp_strip_ctrl() {
    emulate -L zsh
    unsetopt xtrace
    local s="$1"

    # strip c0 controls (esc, cr, lf, bel, bs, nul) and del
    s="${s//[[:cntrl:]]/}"

    # under utf-8 locales, also drop 8-bit c1 controls (csi/osc) and unicode bidi overrides
    # raw hex bytes instead of \u escapes so sourcing under c locale never blows up the lexer
    local loc="${LC_ALL:-${LC_CTYPE:-${LANG:-}}}"
    if [[ "${(L)loc}" == *(utf-8|utf8)* ]]; then
        local c1_lo=$'\xc2\x80' c1_hi=$'\xc2\x9f'
        local b1_lo=$'\xe2\x80\xaa' b1_hi=$'\xe2\x80\xae'
        local b2_lo=$'\xe2\x81\xa6' b2_hi=$'\xe2\x81\xa9'
        s="${s//[${c1_lo}-${c1_hi}${b1_lo}-${b1_hi}${b2_lo}-${b2_hi}]/}"
    fi

    REPLY="$s"
    return 0
}

# sanitize untrusted text (git branches, venv names, user symbols, banter) before prompt interpolation
_gp_literal() {
    emulate -L zsh
    unsetopt xtrace
    _gp_strip_ctrl "$1"
    local s="${REPLY//\%/%%}"
    (( _GP_OPT_PBANG )) && s="${s//!/!!}"
    REPLY="$s"
    return 0
}

# sanitize dynamic text for SUDO_PROMPT (% must be doubled so sudo does not expand it)
_gp_sudo_esc() {
    emulate -L zsh
    unsetopt xtrace
    _gp_strip_ctrl "$1"
    REPLY="${REPLY//\%/%%}"
    return 0
}

# translate zsh %F/%K/%B prompt tokens into raw ANSI SGR sequences (zero forks)
_gp_to_ansi() {
    emulate -L zsh
    unsetopt xtrace
    (( _GP_NO_COLOR )) && { REPLY=""; return 0; }

    local s="$1" out="" rest body
    local -i i=0 len=${#s} cnum rr gg bb is_bg=0
    local esc=$'\x1b'

    while (( i < len )); do
        if [[ "${s:$i:2}" == '%B' ]]; then
            out+="${esc}[1m"
            (( i += 2 ))
        elif [[ "${s:$i:2}" == '%b' ]]; then
            out+="${esc}[22m"
            (( i += 2 ))
        elif [[ "${s:$i:2}" == '%f' ]]; then
            out+="${esc}[39m"
            (( i += 2 ))
        elif [[ "${s:$i:2}" == '%k' ]]; then
            out+="${esc}[49m"
            (( i += 2 ))
        elif [[ "${s:$i:3}" == '%F{' || "${s:$i:3}" == '%K{' ]]; then
            is_bg=0
            [[ "${s:$i:3}" == '%K{' ]] && is_bg=1
            rest="${s:$(( i + 3 ))}"
            if [[ "$rest" == *'}'* ]]; then
                body="${rest%%\}*}"
                (( i += 3 + ${#body} + 1 ))
                if [[ "$body" == <-> ]]; then
                    cnum=$(( 10#$body ))
                    if (( cnum >= 0 && cnum <= 7 )); then
                        out+="${esc}[$(( is_bg ? 40 + cnum : 30 + cnum ))m"
                    elif (( cnum >= 8 && cnum <= 15 )); then
                        out+="${esc}[$(( is_bg ? 100 + cnum - 8 : 90 + cnum - 8 ))m"
                    elif (( cnum >= 16 && cnum <= 255 )); then
                        out+="${esc}[$(( is_bg ? 48 : 38 ));5;${cnum}m"
                    fi
                elif [[ "${(L)body}" == \#[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f] ]]; then
                    rr=$(( 16#${body:1:2} ))
                    gg=$(( 16#${body:3:2} ))
                    bb=$(( 16#${body:5:2} ))
                    out+="${esc}[$(( is_bg ? 48 : 38 ));2;${rr};${gg};${bb}m"
                fi
            else
                out+="${s:$i:1}"
                (( i++ ))
            fi
        else
            out+="${s:$i:1}"
            (( i++ ))
        fi
    done

    REPLY="$out"
    return 0
}

# export SUDO_PROMPT synced with active prompt style, matugen/accent palette, kaomoji, symbol, and opsec hide-id
_gp_sync_sudo() {
    emulate -L zsh
    unsetopt xtrace
    local style="$1" acc_spec="$2" raw_sym="$3"

    if [[ "${(L)SYNC_SUDO_PROMPT:-true}" != true ]]; then
        if (( _GP_SUDO_OWNED )); then
            unset SUDO_PROMPT 2>/dev/null || true
            _GP_SUDO_OWNED=0
        fi
        return 0
    fi

    local REPLY
    _gp_to_ansi "$_GP_OUT";    local a_out="$REPLY"
    _gp_to_ansi "$_GP_PRI";    local a_pri="$REPLY"
    _gp_to_ansi "$_GP_SEC";    local a_sec="$REPLY"
    _gp_to_ansi "$_GP_ERR";    local a_err="$REPLY"
    _gp_to_ansi "$acc_spec";   local a_acc="$REPLY"
    _gp_to_ansi "$_GP_BG_PRI"; local a_bg_pri="$REPLY"
    _gp_to_ansi "$_GP_BG_SEC"; local a_bg_sec="$REPLY"
    _gp_to_ansi "$_GP_BG_ERR"; local a_bg_err="$REPLY"
    _gp_to_ansi "$_GP_FG_INV"; local a_fg_inv="$REPLY"
    _gp_to_ansi "$_GP_BOLD";   local a_bold="$REPLY"
    _gp_to_ansi "$_GP_NOBOLD"; local a_nobold="$REPLY"

    local rst="" f_rst="" k_rst=""
    if (( ! _GP_NO_COLOR )); then
        rst=$'\x1b[0m'
        f_rst=$'\x1b[39m'
        k_rst=$'\x1b[49m'
    fi

    _gp_sudo_esc "$raw_sym"
    local s_sym="${a_acc}${REPLY}${f_rst}"

    local s_face=""
    if [[ -n "$_GP_FACE" ]]; then
        _gp_sudo_esc "$_GP_FACE"
        s_face="${a_acc}${REPLY}${f_rst}"
    fi

    local -i hide_id=0
    [[ "${(L)PROMPT_HIDE_IDENTITY:-false}" == true ]] && hide_id=1

    local s_tgt=""
    if (( ! hide_id )); then
        if (( EUID == 0 )); then
            s_tgt="${a_err}%U${f_rst}"
        else
            s_tgt="${a_sec}%U${f_rst}"
        fi
    fi

    local sudo_tag="${a_acc}sudo${f_rst}"
    local nl=$'\n'
    local s_prompt=""

    case "$style" in
        single-line)
            s_prompt="${s_face:+${s_face} }${sudo_tag}${s_tgt:+ ${a_out}· ${s_tgt}} ${s_sym} password:${rst} "
            ;;
        minimal)
            local min_tgt=""
            (( ! hide_id )) && min_tgt=" ${a_out}(${s_tgt}${a_out})${f_rst}"
            s_prompt="${s_face:+${s_face} }${sudo_tag}${min_tgt} ${s_sym} password:${rst} "
            ;;
        pure)
            local pure_tgt=""
            (( ! hide_id )) && pure_tgt=" ${a_out}· ${s_tgt}"
            s_prompt="${sudo_tag}${pure_tgt}${s_face:+ ${s_face}}${nl}${s_sym} password:${rst} "
            ;;
        bracket)
            s_prompt="${a_out}[${sudo_tag}${s_tgt:+ ${a_out}· ${s_tgt}}${a_out}]${f_rst}${s_face:+ ${s_face}} ${s_sym} password:${rst} "
            ;;
        bash)
            local b_dol='$'
            (( EUID == 0 )) && b_dol='#'
            s_prompt="${a_out}[${sudo_tag}${s_tgt:+${a_out}:${s_tgt}}${a_out}]${f_rst}${s_face:+ ${s_face}} ${a_acc}${b_dol}${f_rst} password:${rst} "
            ;;
        robby)
            local r_arrow='➜'
            (( _GP_ASCII )) && r_arrow='->'
            s_prompt="${a_acc}${r_arrow}${f_rst} ${a_sec}sudo${f_rst}${s_tgt:+ ${a_out}(${s_tgt}${a_out})${f_rst}}${s_face:+ ${s_face}} password:${rst} "
            ;;
        lambda)
            local l_sym='λ'
            (( _GP_ASCII )) && l_sym='\'
            s_prompt="${a_acc}${l_sym}${f_rst} ${a_sec}sudo${f_rst}${s_tgt:+ ${s_tgt}}${s_face:+ ${s_face}} password:${rst} "
            ;;
        face-prompt|gremlin)
            s_prompt="${sudo_tag}${s_tgt:+ ${a_out}· ${s_tgt}}${nl}${s_face:-${s_sym}} password:${rst} "
            ;;
        kaomoji-speech)
            if (( _GP_ASCII )); then
                s_prompt="${s_face:+${s_face} }${a_out}[${sudo_tag}${a_out}]${f_rst}${s_tgt:+ ${s_tgt}}${nl}${a_out}|-${f_rst} ${s_sym} password:${rst} "
            else
                s_prompt="${s_face:+${s_face} }${a_out}「${sudo_tag}${a_out}」${f_rst}${s_tgt:+ ${s_tgt}}${nl}${a_out}╰─${f_rst} ${s_sym} password:${rst} "
            fi
            ;;
        schematic|cyberpunk)
            if (( _GP_ASCII )); then
                s_prompt="${a_out}+--[ ${sudo_tag}${s_tgt:+ ${a_out}:: ${s_tgt}} ${a_out}]${f_rst}${s_face:+ ${s_face}}${nl}${a_out}+-->${f_rst} ${s_sym} password:${rst} "
            else
                s_prompt="${a_out}┌──[ ${sudo_tag}${s_tgt:+ ${a_out}:: ${s_tgt}} ${a_out}]${f_rst}${s_face:+ ${s_face}}${nl}${a_out}└──╼${f_rst} ${s_sym} password:${rst} "
            fi
            ;;
        capsule)
            if (( _GP_NO_COLOR || _GP_ASCII )); then
                s_prompt="[sudo]${s_tgt:+ [${s_tgt}]}${s_face:+ ${s_face}}${nl}${s_sym} password:${rst} "
            else
                local cap_fg="$a_pri" cap_bg="$a_bg_pri"
                (( EUID == 0 )) && { cap_fg="$a_err"; cap_bg="$a_bg_err"; }
                local cap_tgt=""
                (( ! hide_id )) && cap_tgt=" ${a_sec}${a_bg_sec}${a_fg_inv}%U${f_rst}${k_rst}${a_sec}${f_rst}"
                s_prompt="${cap_fg}${cap_bg}${a_fg_inv}${a_bold}sudo${a_nobold}${f_rst}${k_rst}${cap_fg}${f_rst}${cap_tgt}${s_face:+ ${s_face}}${nl}${s_sym} password:${rst} "
            fi
            ;;
        two-line)
            if (( _GP_ASCII )); then
                s_prompt="${a_out}+-[ ${sudo_tag}${s_tgt:+ ${a_out}| ${s_tgt}} ${a_out}]${f_rst}${s_face:+ ${s_face}}${nl}${a_out}+-${f_rst} ${s_sym} password:${rst} "
            else
                s_prompt="${a_out}╭─[ ${sudo_tag}${s_tgt:+ ${a_out}· ${s_tgt}} ${a_out}]${f_rst}${s_face:+ ${s_face}}${nl}${a_out}╰─${f_rst} ${s_sym} password:${rst} "
            fi
            ;;
        custom)
            local c_face="$s_face"
            [[ "${PROMPT_CUSTOM_LEFT-}" == *'{face}'* ]] || c_face=""
            if [[ "${PROMPT_CUSTOM_LEFT#\{nl\}}" == *'{nl}'* ]]; then
                s_prompt="${sudo_tag}${s_tgt:+ ${a_out}· ${s_tgt}}${c_face:+ ${c_face}}${nl}${s_sym} password:${rst} "
            else
                s_prompt="${c_face:+${c_face} }${sudo_tag}${s_tgt:+ ${a_out}· ${s_tgt}} ${s_sym} password:${rst} "
            fi
            ;;
        open-line|unhinged|*)
            if (( _GP_ASCII )); then
                s_prompt="${a_out}+-- ${s_face:+${s_face} }${sudo_tag}${s_tgt:+ ${a_out}| ${s_tgt}}${nl}${a_out}+---${f_rst} ${s_sym} password:${rst} "
            else
                s_prompt="${a_out}╭── ${s_face:+${s_face} }${sudo_tag}${s_tgt:+ ${a_out}· ${s_tgt}}${nl}${a_out}╰───${f_rst} ${s_sym} password:${rst} "
            fi
            ;;
    esac

    export SUDO_PROMPT="$s_prompt"
    _GP_SUDO_OWNED=1
    return 0
}

# estimate visible width of the last line of a prompt string (pure zsh, zero forks)
_gp_vislen() {
    emulate -L zsh
    unsetopt xtrace
    setopt extended_glob
    local s="$1"

    # swap literal double-percent for a single char so escaped percent sequences do not fool the stripper
    s="${s//\%\%/X}"
    local zero='%([BSUbfksu]|[FK]{[^}]#})'
    s="${s//$~zero/}"

    # single (%) expands percent codes only; emulate keeps prompt_subst off so nothing executes
    s="${(%)s}"

    # strip ansi csi and charset escapes (like xterm sgr0) in case custom templates snuck them in
    s="${s//$'\x1b'\[[0-9;?]#[@-~]/}"
    s="${s//$'\x1b'\([0-9A-Za-z]/}"

    s="${s##*$'\n'}"
    REPLY=${#s}
    return 0
}

_gp_colors() {
    emulate -L zsh
    unsetopt xtrace

    _GP_NO_COLOR=0
    _GP_COLORS_8=0
    _GP_ASCII=0

    local term="${TERM-}"
    if [[ -n "${NO_COLOR-}" || "$term" == dumb ]]; then
        _GP_NO_COLOR=1
    fi

    # catch 8-color linux vt and serial consoles so colors 8..15 do not vanish into black ink
    if (( ! _GP_NO_COLOR )); then
        if [[ "$term" == (linux|vt100|vt220|cons25) ]]; then
            _GP_COLORS_8=1
        elif (( $+terminfo[colors] )) && [[ "${terminfo[colors]}" == <-> ]] &&
             (( terminfo[colors] > 0 && terminfo[colors] < 16 )); then
            _GP_COLORS_8=1
        fi
    fi

    local ascii_mode="${(L)PROMPT_ASCII:-auto}"
    case "$ascii_mode" in
        true|1|yes|on)  _GP_ASCII=1 ;;
        false|0|no|off) _GP_ASCII=0 ;;
        *)
            [[ "$term" == (linux|dumb|vt100|vt220|cons25) ]] && _GP_ASCII=1
            ;;
    esac

    if (( _GP_NO_COLOR )); then
        typeset -g _GP_OUT='' _GP_PRI='' _GP_SEC='' _GP_TER=''
        typeset -g _GP_ERR='' _GP_WRN='' _GP_OK='' _GP_RST=''
        typeset -g _GP_BG_PRI='' _GP_BG_SEC='' _GP_BG_ERR='' _GP_BG_RST=''
        typeset -g _GP_FG_INV='' _GP_BOLD='' _GP_NOBOLD=''
        typeset -g _GP_ACC='' _GP_MISS=''
        return 0
    fi

    typeset -g _GP_RST='%f'
    typeset -g _GP_BG_PRI='%K{4}'
    typeset -g _GP_BG_SEC='%K{6}'
    typeset -g _GP_BG_ERR='%K{1}'
    typeset -g _GP_BG_RST='%k'
    typeset -g _GP_FG_INV='%F{0}'
    typeset -g _GP_BOLD='%B'
    typeset -g _GP_NOBOLD='%b'

    if (( _GP_COLORS_8 )); then
        typeset -g _GP_OUT='%F{7}'
        typeset -g _GP_PRI='%F{4}'
        typeset -g _GP_SEC='%F{6}'
        typeset -g _GP_TER='%F{5}'
        typeset -g _GP_ERR='%F{1}'
        typeset -g _GP_WRN='%F{3}'
        typeset -g _GP_OK='%F{2}'
    else
        typeset -g _GP_OUT='%F{8}'
        typeset -g _GP_PRI='%F{4}'
        typeset -g _GP_SEC='%F{6}'
        typeset -g _GP_TER='%F{5}'
        typeset -g _GP_ERR='%F{9}'
        typeset -g _GP_WRN='%F{3}'
        typeset -g _GP_OK='%F{2}'
    fi

    typeset -g _GP_ACC="$_GP_PRI"
    typeset -g _GP_MISS="$_GP_TER"

    local accent="${(L)PROMPT_ACCENT:-primary}"
    case "$accent" in
        primary)   _GP_ACC="$_GP_PRI"; _GP_MISS="$_GP_TER" ;;
        secondary) _GP_ACC="$_GP_SEC"; _GP_MISS="$_GP_TER" ;;
        tertiary)  _GP_ACC="$_GP_TER"; _GP_MISS="$_GP_SEC" ;;
        cyan)
            (( _GP_COLORS_8 )) && _GP_ACC='%F{6}' || _GP_ACC='%F{14}'
            _GP_MISS="$_GP_TER"
            ;;
        green)     _GP_ACC='%F{2}'; _GP_MISS="$_GP_TER" ;;
        magenta)   _GP_ACC='%F{5}'; _GP_MISS="$_GP_SEC" ;;
        yellow)    _GP_ACC='%F{3}'; _GP_MISS="$_GP_TER" ;;
        red)       _GP_ACC="$_GP_ERR"; _GP_MISS="$_GP_WRN" ;;
        blue)      _GP_ACC='%F{4}'; _GP_MISS="$_GP_TER" ;;
        white)
            (( _GP_COLORS_8 )) && _GP_ACC='%F{7}' || _GP_ACC='%F{15}'
            _GP_MISS="$_GP_TER"
            ;;
        *)
            # accept 256-color index or #rrggbb hex when the terminal supports it
            if [[ "$accent" == <-> ]]; then
                local -i cnum=$(( 10#$accent ))
                if (( _GP_COLORS_8 && cnum >= 0 && cnum <= 7 )); then
                    _GP_ACC="%F{${cnum}}"
                elif (( ! _GP_COLORS_8 && cnum >= 0 && cnum <= 255 )); then
                    _GP_ACC="%F{${cnum}}"
                fi
            elif (( ! _GP_COLORS_8 )) &&
                 [[ "$accent" == \#[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f] ]]; then
                _GP_ACC="%F{${accent}}"
            fi
            ;;
    esac
    return 0
}

# walk up pwd in pure zsh (zero forks) to spot mid-rebase, merge, cherry-pick, revert, or bisect
_gp_git_action() {
    emulate -L zsh
    unsetopt xtrace
    REPLY=""

    local gdir="" d="${PWD-}" gline=""
    if [[ -n "${GIT_DIR-}" ]]; then
        gdir="$GIT_DIR"
        [[ "$gdir" != /* && -n "$d" ]] && gdir="${d%/}/${gdir}"
    else
        local -i depth=0
        while [[ -n "$d" ]] && (( ++depth <= 64 )); do
            if [[ -d "$d/.git" ]]; then
                gdir="$d/.git"
                break
            elif [[ -f "$d/.git" && -r "$d/.git" ]]; then
                # -f rejects fifos and sockets so a cursed .git pipe cannot wedge the shell
                IFS= read -r gline < "$d/.git" 2>/dev/null || gline=""
                gline="${gline%$'\r'}"
                if [[ "$gline" == 'gitdir: '* ]]; then
                    gdir="${gline#gitdir: }"
                    [[ "$gdir" != /* ]] && gdir="${d%/}/${gdir}"
                fi
                break
            fi
            [[ "$d" == / ]] && break
            d="${d:h}"
        done
    fi

    [[ -n "$gdir" && -d "$gdir" ]] || return 0

    if [[ -d "$gdir/rebase-merge" ]]; then
        local step="" total=""
        if [[ -f "$gdir/rebase-merge/msgnum" && -r "$gdir/rebase-merge/msgnum" &&
              -f "$gdir/rebase-merge/end" && -r "$gdir/rebase-merge/end" ]]; then
            IFS= read -r step < "$gdir/rebase-merge/msgnum" 2>/dev/null || step=""
            IFS= read -r total < "$gdir/rebase-merge/end" 2>/dev/null || total=""
            step="${step%$'\r'}"
            total="${total%$'\r'}"
        fi
        if [[ "$step" == <-> && "$total" == <-> ]]; then
            REPLY="REBASE ${step}/${total}"
        else
            REPLY="REBASE"
        fi
    elif [[ -d "$gdir/rebase-apply" ]]; then
        if [[ -f "$gdir/rebase-apply/rebasing" ]]; then
            REPLY="REBASE"
        elif [[ -f "$gdir/rebase-apply/applying" ]]; then
            REPLY="AM"
        else
            REPLY="AM/REBASE"
        fi
    elif [[ -f "$gdir/MERGE_HEAD" ]]; then
        REPLY="MERGE"
    elif [[ -f "$gdir/CHERRY_PICK_HEAD" ]]; then
        REPLY="CHERRY"
    elif [[ -f "$gdir/REVERT_HEAD" ]]; then
        REPLY="REVERT"
    elif [[ -f "$gdir/BISECT_LOG" ]]; then
        REPLY="BISECT"
    fi
    return 0
}

_gp_git() {
    emulate -L zsh
    unsetopt xtrace
    _GP_GIT=""
    _GP_BRANCH=""
    _GP_ACTION=""
    _GP_DIRTY=0
    _GP_CONFLICT=0

    [[ "${(L)SHOW_GIT_PROMPT:-true}" == true ]] || return 0
    (( $+commands[git] )) || return 0

    # if cwd got unlinked out from under us, skip forking git
    [[ -n "${PWD-}" && -d "$PWD" && . -ef "$PWD" ]] || return 0

    local raw line xy branch="" oid="" tracking REPLY
    local -i staged=0 unstaged=0 untracked=0 conflicts=0
    local -a counts details

    # whitelist untracked mode so nothing can sneak git flags in via env
    local untracked_mode="${(L)PROMPT_GIT_UNTRACKED:-normal}"
    [[ "$untracked_mode" == (no|normal|all) ]] || untracked_mode="normal"

    # env vars instead of --no-optional-locks so older git (<2.15) still works and never prompts tty
    raw=$(GIT_OPTIONAL_LOCKS=0 GIT_TERMINAL_PROMPT=0 command git status \
        --porcelain=v2 --branch "--untracked-files=${untracked_mode}" \
        --ignore-submodules=dirty 2>/dev/null) || return 0

    for line in "${(@f)raw}"; do
        case "$line" in
            '# branch.head '*) branch="${line#\# branch.head }" ;;
            '# branch.oid '*)  oid="${line#\# branch.oid }" ;;
            '# branch.ab '*)
                tracking="${line#\# branch.ab }"
                counts=(${(s: :)tracking})
                ;;
            '1 '*|'2 '*)
                xy="${line[3,4]}"
                if (( ${#xy} == 2 )); then
                    [[ "${xy[1]}" != '.' ]] && (( ++staged ))
                    [[ "${xy[2]}" != '.' ]] && (( ++unstaged ))
                fi
                ;;
            'u '*) (( ++conflicts )) ;;
            '? '*) (( ++untracked )) ;;
        esac
    done

    [[ -n "$branch" ]] || return 0
    if [[ "$branch" == '(detached)' ]]; then
        if [[ -n "$oid" && "$oid" != '(initial)' ]]; then
            branch="@${oid[1,8]}"
        else
            branch='@detached'
        fi
    fi

    # clip dependabot and jira branch novels before escaping
    local -i bmax=36
    if [[ "${PROMPT_GIT_BRANCH_MAX-}" == <-> ]]; then
        bmax=$(( 10#$PROMPT_GIT_BRANCH_MAX ))
    fi
    if (( bmax >= 4 && ${#branch} > bmax )); then
        local ell='…'
        (( _GP_ASCII )) && ell='~'
        branch="${branch[1,$(( bmax - 1 ))]}${ell}"
    fi

    _gp_literal "$branch"
    branch="$REPLY"
    _GP_BRANCH="$branch"

    _gp_git_action
    _GP_ACTION="$REPLY"

    local rst="$_GP_RST"
    local bang='!'
    (( _GP_OPT_PBANG )) && bang='!!'

    (( staged ))    && details+=("${_GP_TER}+${staged}${rst}")
    (( unstaged ))  && details+=("${_GP_SEC}~${unstaged}${rst}")
    (( untracked )) && details+=("${_GP_OUT}?${untracked}${rst}")
    (( conflicts )) && details+=("${_GP_ERR}${bang}${conflicts}${rst}")

    local up_sym='↑' dn_sym='↓' git_ico=' '
    if (( _GP_ASCII )); then
        up_sym='^'
        dn_sym='v'
        git_ico='git:'
    fi

    if (( ${#counts} == 2 )); then
        [[ "${counts[1]}" == +<-> && "${counts[1]}" != '+0' ]] &&
            details+=("${_GP_PRI}${up_sym}${counts[1]#+}${rst}")
        [[ "${counts[2]}" == -<-> && "${counts[2]}" != '-0' ]] &&
            details+=("${_GP_SEC}${dn_sym}${counts[2]#-}${rst}")
    fi

    (( staged + unstaged + untracked + conflicts )) && _GP_DIRTY=1
    (( conflicts )) && _GP_CONFLICT=1

    local color="$_GP_TER"
    (( _GP_DIRTY )) && color="$_GP_PRI"
    (( _GP_CONFLICT || ${#_GP_ACTION} )) && color="$_GP_ERR"

    _GP_GIT=" ${_GP_OUT}(${color}${git_ico}${branch}${rst}"
    [[ -n "$_GP_ACTION" ]] && _GP_GIT+="${_GP_ERR}|${_GP_ACTION}${rst}"
    (( ${#details} )) && _GP_GIT+=" ${(j: :)details}"
    _GP_GIT+="${_GP_OUT})${rst}"
    return 0
}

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

_gp_mood() {
    emulate -L zsh
    unsetopt xtrace
    local set="${(L)KAOMOJI_SET:-reactive}"
    (( _GP_ASCII )) && [[ -z "${KAOMOJI_SET-}" ]] && set="ascii"

    local -i slow_min=5
    if [[ "${PROMPT_SLOW_MIN-}" == <-> ]]; then
        slow_min=$(( 10#$PROMPT_SLOW_MIN ))
        (( slow_min < 1 )) && slow_min=1
    fi

    # resolve signal name portably across linux/macos/bsd via zsh's 1-indexed signals array
    local sig_name=""
    if (( _GP_EXIT > 128 && _GP_EXIT < 192 )); then
        local -i sig_idx=$(( _GP_EXIT - 127 ))
        if (( sig_idx >= 2 && sig_idx <= ${#signals} )); then
            sig_name="${signals[$sig_idx]}"
        fi
    fi

    local state=happy key
    local -a faces words

    if (( EUID == 0 )); then
        state=root
    elif (( _GP_EXIT == 130 )) || [[ "$sig_name" == INT ]]; then
        state=cancelled
    elif (( _GP_TSTP_EXIT > 0 && _GP_EXIT == _GP_TSTP_EXIT && ${#jobstates} > 0 )); then
        state=suspended
    elif (( _GP_EXIT == 127 )); then
        state=notfound
    elif [[ "$sig_name" == (KILL|SEGV|ABRT|BUS|FPE|ILL) ]]; then
        state=crash
    elif (( _GP_EXIT != 0 )); then
        state=error
    elif (( _GP_CONFLICT )); then
        state=conflict
    elif (( _GP_ELAPSED >= slow_min )); then
        state=slow
    elif (( _GP_DIRTY )); then
        state=dirty
    fi

    key="${set}:${state}"
    if [[ "$key" == "$_GP_MOOD_KEY" && ( -n "$_GP_FACE" || -n "$_GP_BANTER" ) ]] &&
       (( ! _GP_RAN )); then
        return 0
    fi
    _GP_MOOD_KEY="$key"

    case "$state" in
        root)
            faces=(
                '(ಠ_ಠ)' '(눈_눈)' '(¬_¬ )' '(⚆_⚆)'
                '(◉_◉)' '(‡▼益▼)' '(◎_◎;)' '(⊙_◎)'
            )
            words=(
                'files do not have plot armor'
                'god mode. mortal judgment.'
                'one typo away from a fresh install'
                'no guardrails, just vibes'
                'the kernel is sweating'
                'uid 0: even rm -I is squinting'
                'everything works cleanly until /etc catches fire'
                'sudo failed? no, you just went straight root'
                'handle with oven mitts'
                'zero permission prompts, maximum regret potential'
                'chroot energy'
                'one stray space away from reinstalling on tmpfs'
                'one misplaced slash and this box becomes a warm paperweight'
                'nothing between your muscle memory and /dev/nvme0n1'
                'the filesystem is naked and you have shaky hands'
                'uid 0: your last backup was a lie you told yourself in march'
                'rm does not ask if you are emotionally stable right now'
                'every keystroke carries the weight of a live grenade'
                'one fat-fingered glob away from staring at grub rescue'
                'root shell open. nobody is coming to save /var.'
                'the partition table can smell your confidence slipping'
                'one wrong redirect and /etc/passwd is 0 bytes of silence'
            )
            ;;
        cancelled)
            faces=(
                '(￣▽￣)ゞ' '( ._.)' '(；￣Д￣)'
                '(・_・;)' '(;° ロ°)' 'ヽ(°〇°)ﾉ'
            )
            words=(
                'tactical retreat'
                'we saw nothing'
                'actually never mind'
                'changed my mind, valid'
                'pretend that never happened'
                'sigint saved the day'
                'bailed cleanly before it ran'
                'aborted mission at the last millisecond'
                'ctrl+c reflexes still undefeated'
                'rethinking my life choices mid-prompt'
                'canceled cleanly, zero casualties'
                'pulled the cord before it could finish the sentence'
                'killed it mid-breath. good. it knew too much.'
                'finger hit ctrl+c faster than your brain formed the thought'
                'choked the process out in the hallway before anyone noticed'
                'aborted. whatever that was about to overwrite lives today.'
                'panicked at the exact right millisecond'
                'yanked the leash before it bit something expensive'
                'murdered a child process and kept walking'
                'you flinched. probably saved the disk.'
                'strangled in userspace, no body left behind'
            )
            ;;
        suspended)
            faces=(
                '(－_－) zzZ' '(￣ω￣;)' '( ˘_˘ )' '(・_・)ノ'
            )
            words=(
                'frozen in carbonite until you remember it in four hours'
                'shoved into the background closet with the forgotten jobs'
                'stopped mid-sentence. it will sit there rotting in RAM.'
                'ctrl+z: emotional avoidance for unix processes'
                'left hanging in job control purgatory'
                'you will forget to fg this and wonder why the lockfile is held'
                'paused the bleeding, did not close the wound'
                'tucked in the basement until zsh yells about stopped jobs'
            )
            ;;
        notfound)
            faces=(
                '(・_・?)' '(⊙_⊙?)' '(・・?)'
                '(o_O?)' '(°ロ°)?' '(ﾟДﾟ;)?'
            )
            words=(
                'never heard of her'
                'typo or hallucination?'
                'bestie that is not a command'
                'you just made that up'
                'keyboard smash detected'
                'nixpkgs probably does not have that either'
                '127: pure wishful thinking'
                'fast fingers, wrong keys'
                'is that an alias you forgot to write?'
                'phantom binary strikes again'
                'zsh checked $PATH twice and shrugged'
                'your fingers typed a word that never existed in any epoch'
                'that binary died years ago or never left your skull'
                'stroke-grade spelling. $PATH is filing a restraining order.'
                'searched every bin dir and found only your hubris'
                'is this command in the room with us right now'
                'muscle memory from a machine you wiped three years ago'
                '127: pure phonetic sludge'
                'not a builtin, not an alias, not a cry for help either'
                'your keyboard is translating wet static into argv[0]'
                'tried to exec a hallucination and the kernel laughed'
            )
            ;;
        crash)
            faces=(
                '(✖_✖)' '(×_×;)' '(╯°益°)╯彡┻━┻' '(☉_☉)'
                '((;ﾟДﾟ))' '(ᗒᗣᗕ)' '＼(º □ º l|l)/'
            )
            words=(
                'the kernel took it behind the shed and put a bullet in it'
                'dereferenced the void and the void bit back'
                'oom killer walked in, picked a favorite, snapped its neck'
                'invalid memory access. your pointers are feral.'
                'dumped core all over the floor like a sick dog'
                'killed by signal. not even allowed to flush stdout first.'
                'the MMU watched you step off the cliff and did not blink'
                'signal death. no cleanup, no goodbye, just a chalk outline.'
                'memory corruption with the integrity of wet drywall'
                'executed an illegal instruction and got vaporized on sight'
            )
            ;;
        error)
            faces=(
                '(╯°□°)╯︵ ┻━┻' '(ಥ_ಥ)' '(╥﹏╥)' '(ノಠ益ಠ)ノ'
                '(╬°益°)' '(✖╭╮✖)' '(つ◉益◉)つ' 'ʕノ•ᴥ•ʔノ ︵ ┻━┻'
            )
            words=(
                'that was character development'
                'computer says no'
                'the plot thickens'
                'well shit'
                'skill issue (affectionate)'
                'certified oopsie'
                'bold move. did not pay off.'
                'the audacity of this exit code'
                'run it again with the exact same args, surely it changes'
                'non-zero exit, zero accountability'
                'something somewhere dropped a trace'
                'broken cleanly enough to look intentional'
                'it compiled in my head'
                'time to run why and pretend this was planned'
                'it bled out on stderr and left you holding the exit code'
                'failed with the dignity of a wet cardboard box'
                'somewhere a C programmer in 1994 is laughing at that trace'
                'your assumptions were wrong and the machine took it personally'
                'that command died face down in the dirt'
                'stderr is a crime scene and your prints are on every line'
                'maybe stare at the exact same error another forty minutes'
                'broken in a way that suggests personal malice'
                'nothing learned, nothing fixed, exit status still bleeding'
                'the machine rejected your offering and spat on your shoes'
                'you are negotiating with a brick wall that returns 1'
                'the logs know what you did and they are not forgiving you'
            )
            ;;
        conflict)
            faces=(
                '(ง •̀_•́)ง' '(⊙_⊙;)' '(ಠ益ಠ)'
                '(ﾟДﾟ;≡;ﾟДﾟ)' '(҂‾ ▵‾)︻デ═一' '(⊙言⊙)'
            )
            words=(
                'git chose violence'
                'pick a timeline'
                'both sides brought receipts'
                'merge drama'
                'reality has forked'
                'two branches enter, one survives'
                '<<<<<<< HEAD is starring back'
                'rebase looked friendly until five seconds ago'
                'nobody leaves until every marker is resolved'
                'three-way merge, zero winners'
                'two histories collided at 90mph and left parts in the diff'
                'git handed you a hacksaw and asked which half gets to live'
                'the merge markers are multiplying like mold in drywall'
                'both branches think they are the real one. kill one.'
                'blood on the index. resolve it or nuke it from orbit.'
                'touched the same four lines twice and tore spacetime open'
                'git status smells like burnt copper and bad decisions'
                'accept ours, accept theirs, accept that you caused this'
                'unmerged paths staring back like teeth in the dark'
                'the rebase stalled in the middle of the intersection'
            )
            ;;
        slow)
            faces=(
                '(－_－) zzZ' '(눈_눈)' '(∪｡∪)｡｡｡zzZ'
                '(；一ω一)' '( ˘_˘ ) zzZ' '(－_ლ)'
            )
            words=(
                'finally'
                'a geological event'
                'took three business days'
                'did it walk there?'
                'thought we froze ngl'
                'welcome back from the void'
                'half of nix eval time right there'
                'watched paint dry waiting on stdout'
                'longest command since the last rebuild'
                'glad you survived the loading screen'
                'my grandchildren asked when it would exit'
                'you aged visibly waiting for a child process to return'
                'silicon got noticeably closer to electromigration on that'
                'your finite lifespan ticked down waiting on disk I/O'
                'fans spun up like a jet engine for twelve lines of text'
                'watched the cursor blink while my bones turned to dust'
                'a whole geological era passed while that held the tty'
                'CPU boiled a cup of water just to hand you exit 0'
                'thought the kernel deadlocked and left us in the dark'
                'every second that hung is a second you are not getting back'
                'could have rewritten it in assembly before that finished'
            )
            ;;
        dirty)
            faces=(
                '(・_・;)' '(¬_¬ )' '(；・∀・)'
                '(◎_◎;)' '(￣▽￣;)' '(o_O;)'
            )
            words=(
                'little crimes, uncommitted'
                'the worktree has lore'
                'nothing to see here'
                'commit issues, literally'
                'chaos in the working tree'
                'future you will hate this diff'
                'git status is quietly judging'
                'just one quick tweak turns into twelve files'
                'floating cleanly on staged vibes'
                'wip and pray still counts as version control'
                'all modified, none pushed'
                'saving diff for later (forgets until tomorrow)'
                '300 lines of uncommitted hubris one power flicker from ash'
                'working tree is a hoarder house and nobody takes the trash'
                'staged half a crime, left the other half bleeding on disk'
                'one accidental git checkout -- . away from a breakdown'
                'you have been saying almost ready to commit for six hours'
                'dirty worktree held together by spit and amnesia'
                'none of this is backed up and SSDs have finite write cycles'
                'the diff is growing teeth in the dark'
                'untracked files breeding in the corners like silverfish'
                'future you will read git blame and wish you stayed in bed'
            )
            ;;
        *)
            faces=(
                '(◕‿◕✿)' 'ᓚᘏᗢ' '(⌐■_■)' '( ˘▽˘)っ旦' '(｡•̀ᴗ-)✧'
                '(◉‿◉)' '( ﾟヮﾟ)' 'ʕ•ᴥ•ʔ' '༼ つ ◕_◕ ༽つ'
            )
            words=(
                'professionally unserious'
                'it works. suspicious.'
                'certified terminal creature'
                'tiny wins count'
                'zero errors, suspiciously peaceful'
                'brain empty, shell ready'
                'suspiciously competent today'
                'running on vibes and caffeine'
                'clean slate, go break something'
                'exit 0 feels weirdly fake'
                'prompt green, impulse control optional'
                'nothing caught fire on that command'
                'still running inside tmpfs cleanly'
                'declared clean, chaos pending'
                'minimal latency, maximum side quests'
                'typing fast fixes half of nothing'
                'exit 0. the rot is hiding somewhere deeper.'
                'worked on the first try. check your pulse, something broke.'
                'suspiciously quiet. the real bug is waiting for friday.'
                'no errors printed. that does not mean it did what you think.'
                'silently succeeded. the worst kind of silent.'
                'green prompt, empty skull, fluorescent lighting buzzing'
                'nothing died on screen. check dmesg anyway.'
                'all tests passed because you forgot to assert anything real'
                'calm before the segfault'
                'the shell is pleased. do not ask what it ate.'
                'working as intended (nobody remembers what was intended)'
                'zero exit code, non-zero psychic damage'
            )
            if (( $+EPOCHSECONDS )); then
                # posix 24-hour format instead of gnu strip-zero flag so bsd, macos, and musl never feed junk into math
                local _hr_raw=""
                builtin strftime -s _hr_raw "%H" "$EPOCHSECONDS" 2>/dev/null || _hr_raw=""
                if [[ "$_hr_raw" == [0-9][0-9] ]]; then
                    local -i _hr=$(( 10#$_hr_raw ))
                    if (( _hr >= 0 && _hr < 5 )); then
                        words+=(
                            '2am refactoring energy detected'
                            'this edit can definitely wait until morning'
                            "clean exit code at ${_hr}am? go sleep"
                            'night-owl mode unlocked, judgment halved'
                            'the birds will start screaming before you fix this'
                            'circadian rhythm is a crater and you are still editing'
                            'nothing good has ever been committed at this hour'
                            'blue light cooking retinas while judgment dissolves'
                            'go to bed before you force-push something unexplainable'
                            'your brain is running on swap space right now'
                        )
                    fi
                fi
            fi
            ;;
    esac

    case "$set" in
        none|off|disabled|false)
            faces=()
            ;;
        cats)
            case "$state" in
                error|conflict|crash) faces=('(=；ェ；=)' '(=ＴェＴ=)' '(=｀ェ´=)' 'ฅ(•ㅅ•;)ฅ' '(=✖ェ✖=)' '/ᐠ｡ꞈ｡ᐟ\╬') ;;
                notfound)             faces=('(=・ω・=?)' '/ᐠ｡ꞈ｡ᐟ\?' '(=^･ｪ･^=)?' '(=⊙ω⊙=)?') ;;
                cancelled|suspended)  faces=('(=￣ω￣=)' '(=´∇｀=;)' '(=・ｪ・=;)') ;;
                slow)                 faces=('(=‐ω‐=) zzZ' '(=˘ω˘=)' '(=－ω－=) zzZ') ;;
                dirty)                faces=('(=｀ω´=)' '(=^･ω･^;)' '(=¬ω¬=)') ;;
                root)                 faces=('(=｀ェ´=)' 'ฅ(•̀_•́ฅ)' '(=◉ω◉=)' '(=ಠ_ಠ=)') ;;
                *)                    faces=('ᓚᘏᗢ' '(=^･ω･^=)' '(=^･ｪ･^=)' '/ᐠ｡ꞈ｡ᐟ\' 'ฅ(^･ω･^)ฅ' '(=◕ω◕=)' '(=^‥^=)') ;;
            esac
            ;;
        cute)
            case "$state" in
                error|conflict|crash) faces=('(╥﹏╥)' '(｡•́︿•̀｡)' '(っ- ‸ - ς)' '(｡>﹏<｡)' '(｡✖﹏✖｡)' '(ಥ﹏ಥ)') ;;
                notfound)             faces=('(・_・?)' '(｡•́︿•̀｡)' '(✿´・_・`)?' '(｡・ω・｡)?') ;;
                cancelled|suspended)  faces=('(✿˘･_･˘)' '(っ˘̩╭╮˘̩)っ' '(；￣Д￣)' '(✿-ω-)') ;;
                slow)                 faces=('(✿◡‿◡)' '(∪｡∪)｡｡｡zzZ' '(｡- ω -)') ;;
                dirty)                faces=('(；・∀・)' '(✿・_・;)' '(｡•_•｡;)') ;;
                root)                 faces=('(｡•̀_•́｡)' '(✿ಠ_ಠ)' '(✿◉_◉)') ;;
                *)                    faces=('(◕‿◕✿)' '(✿◠‿◠)' '(｡♥‿♥｡)' '(≧◡≦)' '(｡•̀ᴗ-)✧' '(✿╹◡╹)' '(ﾉ◕ヮ◕)ﾉ*:･ﾟ✧') ;;
            esac
            ;;
        angry|rage)
            case "$state" in
                error|conflict|crash) faces=('(╯°□°)╯︵ ┻━┻' '(ノಠ益ಠ)ノ' '(╬ಠ益ಠ)' '(ﾒ｀ﾛ´)' '(╯°益°)╯彡┻━┻' '(╬°益°)') ;;
                notfound)             faces=('(╬ Ò﹏Ó)?' '(ノಠ益ಠ)ノ?' '(ﾒ｀ﾛ´)?') ;;
                cancelled|suspended)  faces=('┬─┬ノ( º _ ºノ)' '(눈_눈)' '(╬¬_¬)') ;;
                slow)                 faces=('(ﾒ｀ﾛ´)' '(╬ಠ益ಠ)' '(╬ಠ_ಠ)') ;;
                dirty)                faces=('(ಠ益ಠ)' '(ﾒ｀ﾛ´)' '(╬`益´)') ;;
                root)                 faces=('(╬ಠ益ಠ)' '(ノಠ益ಠ)ノ' '(‡▼益▼)' 'Ψ(｀∀´#)ﾉ') ;;
                *)                    faces=('(ง •̀_•́)ง' '┻━┻ ︵ヽ(`Д´)ﾉ︵ ┻━┻' '(•̀_•́)' 'ᕙ(⇀‸↼‶)ᕗ') ;;
            esac
            ;;
        deadpan|doom)
            case "$state" in
                error|conflict|crash) faces=('(x_x)' '(ಥ_ಥ)' '(－_ლ)' '(✖_✖)' '(×_×;)') ;;
                notfound)             faces=('(⊙_⊙?)' '(¬_¬;)' '(・_・?)' '(◎_◎?)') ;;
                cancelled|suspended)  faces=('( ._.)' '(¬_¬ )' '(－_－)') ;;
                slow)                 faces=('(눈_눈)' '(－_－) zzZ' '(；一ω一)') ;;
                dirty)                faces=('(¬_¬ )' '(；一_一)' '(￣_￣)') ;;
                root)                 faces=('(ಠ_ಠ)' '(⚆_⚆)' '(◉_◉)' '(◎_◎)') ;;
                *)                    faces=('(눈_눈)' '(¬_¬ )' '(；一_一)' '(⚆_⚆)' '(￣_￣)') ;;
            esac
            ;;
        feral|unhinged)
            case "$state" in
                error|crash)          faces=('(つ◉益◉)つ' '(╯°益°)╯彡┻━┻' '(✖╭╮✖)' '＼(º □ º l|l)/' '((;ﾟДﾟ))') ;;
                conflict)             faces=('(҂‾ ▵‾)︻デ═一' '(⊙言⊙)' '(ﾟДﾟ;≡;ﾟДﾟ)' '(‡▼益▼)') ;;
                notfound)             faces=('(°ロ°)?' '(⊙_◎)?' '(◉_◉)?') ;;
                cancelled|suspended)  faces=('(;° ロ°)' 'ヽ(°〇°)ﾉ' '(￣ω￣;)') ;;
                slow)                 faces=('(；一ω一)' '(✖_✖) zzZ' '(☉_☉)') ;;
                dirty)                faces=('(◎_◎;)' '(o_O;)' '(⊙_⊙;)') ;;
                root)                 faces=('(◉_◉)' 'Ψ(｀∀´#)ﾉ' '(‡▼益▼)' '( ◉ 益 ◉ )') ;;
                *)                    faces=('(◉‿◉)' '(⊙_◎)' '༼ つ ◕_◕ ༽つ' '( ﾟヮﾟ)' 'Ψ(◉‿◉)Ψ') ;;
            esac
            ;;
        void|eldritch)
            case "$state" in
                error|conflict|crash) faces=('(✖_✖)' '(⏓_⏓)' '(☉_☉)' '((;ﾟДﾟ))' '(ᗒᗣᗕ)') ;;
                notfound)             faces=('(◎_◎)?' '(⊙_◎)?' '(⏓_⏓)?') ;;
                cancelled|suspended)  faces=('(._.)' '(－_－)' '(◎_◎)') ;;
                slow)                 faces=('(⏓_⏓) ...' '(◎_◎) zzZ' '(눈_눈)') ;;
                dirty)                faces=('(⊙_◎)' '(◎_◎;)' '(◉_◉;)') ;;
                root)                 faces=('(◉_◉)' '(‡▼益▼)' '†(◉_◉)†' '(◎_◎)') ;;
                *)                    faces=('(◉_◉)' '(◎_◎)' '(⊙_◎)' '(⏓_⏓)' '†(•_•)†') ;;
            esac
            ;;
        bear|bears)
            case "$state" in
                error|conflict|crash) faces=('ʕノ•ᴥ•ʔノ ︵ ┻━┻' 'ʕ´• ᴥ•`ʔ' 'ʕ✖ᴥ✖ʔ' 'ʕノಠᴥಠʔノ') ;;
                notfound)             faces=('ʕ º ᴥ ºʔ?' 'ʕ •ᴥ•ʔ?' 'ʕ⊙ᴥ⊙ʔ?') ;;
                cancelled|suspended)  faces=('ʕ – ᴥ – ʔ' 'ʕ´•ᴥ•`ʔ' 'ʕ ˘ᴥ˘ ʔ') ;;
                slow)                 faces=('ʕ – ᴥ – ʔ zzZ' 'ʕ - ᴥ - ʔ') ;;
                dirty)                faces=('ʕ •ᴥ•;ʔ' 'ʕ º ᴥ º;ʔ') ;;
                root)                 faces=('ʕ •`ᴥ•´ʔ' 'ʕ ಠᴥಠ ʔ' 'ʕ◉ᴥ◉ʔ') ;;
                *)                    faces=('ʕ•ᴥ•ʔ' 'ʕ ᵔᴥᵔ ʔ' 'ʕ´•ᴥ•`ʔ' 'ʕ •ᴥ• ʔ') ;;
            esac
            ;;
        ascii)
            case "$state" in
                error|conflict|crash) faces=('(>_<)' '(x_x)' 'D:' '(X_X)' '(;_;)' '>_<') ;;
                notfound)             faces=('(?_?)' '(o_O)' '(?_o)' '(O_o?)') ;;
                slow)                 faces=('(-_-) zzz' '(-.-)' '(=_=) zzz') ;;
                dirty)                faces=('(o_o;)' '(^_^;)' '(-_-;)' '(>_>;)') ;;
                root)                 faces=('(-_-)' '(O_O)' '(!_!)' '(>_>)') ;;
                cancelled|suspended)  faces=('(._.)' '(-_-;)' '(o_o)') ;;
                *)                    faces=('(^_^)' '(=^.^=)' '(^o^)' '(:3)' '(-_-)') ;;
            esac
            ;;
    esac

    if (( ${#faces} )); then
        local -i fidx=$(( RANDOM % ${#faces} + 1 ))
        if (( ${#faces} > 1 )) && [[ "${faces[$fidx]}" == "$_GP_LAST_FACE" ]]; then
            fidx=$(( (fidx % ${#faces}) + 1 ))
        fi
        _GP_FACE="${faces[$fidx]}"
        _GP_LAST_FACE="$_GP_FACE"
    else
        _GP_FACE=""
        _GP_LAST_FACE=""
    fi

    # guard against someone clobbering the recent banter array into a scalar
    if [[ "${(t)_GP_BANTER_RECENT}" != *array* ]]; then
        typeset -ga _GP_BANTER_RECENT=()
    fi

    if (( ${#words} )); then
        local -a candidates=()
        local w
        for w in "${words[@]}"; do
            (( ${_GP_BANTER_RECENT[(Ie)$w]} == 0 )) && candidates+=("$w")
        done
        if (( ${#candidates} == 0 )); then
            _GP_BANTER_RECENT=( "${_GP_LAST_BANTER}" )
            for w in "${words[@]}"; do
                [[ "$w" != "$_GP_LAST_BANTER" ]] && candidates+=("$w")
            done
        fi
        (( ${#candidates} == 0 )) && candidates=("${words[@]}")
        _GP_BANTER="${candidates[$(( RANDOM % ${#candidates} + 1 ))]}"
        _GP_LAST_BANTER="$_GP_BANTER"
        _GP_BANTER_RECENT+=("$_GP_BANTER")
        if (( ${#_GP_BANTER_RECENT} > 8 )); then
            _GP_BANTER_RECENT=( "${_GP_BANTER_RECENT[@]: -8}" )
        fi
    else
        _GP_BANTER=""
    fi
    return 0
}

_gp_render_custom() {
    emulate -L zsh
    unsetopt xtrace
    local s="$1" out="" pre tok rep
    local c_id="$2" c_dir="$3" c_pwd="$4" c_full="$5" c_branch="$6"
    local c_ctx="$7" c_face="$8" c_sym="$9" c_dollar="${10}"
    local c_venv="${11}" c_extras="${12}" c_exit="${13}" c_timer="${14}"
    local c_banter="${15}" c_time="${16}" c_acc="${17}" c_miss="${18}"
    local c_action="${19}" c_nix="${20}"
    local rst="$_GP_RST"

    while [[ "$s" == *'{'*'}'* ]]; do
        pre="${s%%\{*}"
        out+="$pre"
        s="${s#*\{}"
        if [[ "$s" == *'}'* ]]; then
            tok="${s%%\}*}"
            s="${s#*\}}"
            if [[ "$tok" == *'{'* ]]; then
                out+="{${tok%%\{*}"
                s="{${tok#*\{}}${s}"
                continue
            fi
            case "$tok" in
                nl)      rep=$'\n' ;;
                pri)     rep="$_GP_PRI" ;;
                sec)     rep="$_GP_SEC" ;;
                ter)     rep="$_GP_TER" ;;
                out)     rep="$_GP_OUT" ;;
                ok)      rep="$_GP_OK" ;;
                wrn)     rep="$_GP_WRN" ;;
                err)     rep="$_GP_ERR" ;;
                acc)     rep="$c_acc" ;;
                miss)    rep="$c_miss" ;;
                rst)     rep="$rst" ;;
                user)    rep="${_GP_PRI}%n${rst}" ;;
                host)    rep="${_GP_SEC}%m${rst}" ;;
                id)      rep="$c_id" ;;
                dir)     rep="$c_dir" ;;
                pwd)     rep="$c_pwd" ;;
                full)    rep="$c_full" ;;
                git)     rep="$_GP_GIT" ;;
                branch)  rep="$c_branch" ;;
                action)  rep="$c_action" ;;
                venv)    rep="$c_venv" ;;
                nix)     rep="$c_nix" ;;
                extras)  rep="$c_extras" ;;
                context) rep="$c_ctx" ;;
                face)    rep="$c_face" ;;
                sym)     rep="$c_sym" ;;
                dollar)  rep="$c_dollar" ;;
                exit)    rep="$c_exit" ;;
                timer)   rep="$c_timer" ;;
                banter)  rep="$c_banter" ;;
                time)    rep="$c_time" ;;
                time24)  rep="${_GP_OUT}%T${rst}" ;;
                time12)  rep="${_GP_OUT}%t${rst}" ;;
                date)    rep="${_GP_OUT}%D{%m/%d}${rst}" ;;
                *)       rep="{${tok}}" ;;
            esac
            out+="$rep"
        else
            out+="{${s}"
            s=""
        fi
    done

    REPLY="${out}${s}"
    return 0
}

_gp_build() {
    emulate -L zsh
    unsetopt xtrace
    setopt extended_glob

    local out="$_GP_OUT" pri="$_GP_PRI" sec="$_GP_SEC"
    local ter="$_GP_TER" err="$_GP_ERR" wrn="$_GP_WRN" ok="$_GP_OK" acc="$_GP_ACC"
    local miss="${_GP_MISS:-$_GP_TER}" rst="$_GP_RST"
    local REPLY symbol face="" identity dir dir_spec extras="" venv="" nix_tok=""
    local elapsed="" vname vpath style="${(L)PROMPT_STYLE:-two-line}" nl=""
    local branch_tok="" action_tok="" robby_git="" custom_dollar=""
    local exit_tok="" timer_tok="" banter_tok="" time_tok="" root_badge=""
    local -i timer_min=1 banter_min_cols=110 cols=80 custom_right_used=0
    local -a rparts rparts_nobanter

    [[ "${(L)PROMPT_BLANK_LINE:-true}" == true ]] && nl=$'\n'
    if [[ "${CMD_TIMER_MIN-}" == <-> ]]; then
        timer_min=$(( 10#$CMD_TIMER_MIN ))
    fi
    if [[ "${PROMPT_BANTER_MIN_COLS-}" == <-> ]]; then
        banter_min_cols=$(( 10#$PROMPT_BANTER_MIN_COLS ))
    fi
    if [[ "${COLUMNS-}" == <-> ]] && (( COLUMNS > 0 )); then
        cols=$COLUMNS
    fi

    # treat ctrl-z suspension separately from actual errors
    local -i is_suspended=0
    if (( _GP_TSTP_EXIT > 0 && _GP_EXIT == _GP_TSTP_EXIT && ${#jobstates} > 0 )); then
        is_suspended=1
    fi

    (( _GP_EXIT == 130 || is_suspended )) && acc="$wrn"
    (( _GP_EXIT != 0 && _GP_EXIT != 130 && ! is_suspended )) && acc="$miss"
    (( EUID == 0 )) && acc="$err"

    local def_sym='❯'
    (( _GP_ASCII )) && def_sym='>'
    _gp_literal "${PROMPT_SYMBOL:-$def_sym}"
    symbol="${acc}${REPLY}${rst}"
    custom_dollar="${acc}%(#.#.\$)${rst}"
    _GP_TRANSIENT_LEFT="${out}%D{%H:%M}${rst} ${symbol} "

    if [[ -n "$_GP_FACE" ]]; then
        _gp_literal "$_GP_FACE"
        face="${acc}${REPLY}${rst}"
    fi

    if (( EUID == 0 )); then
        local root_ico='󰀦 '
        (( _GP_ASCII )) && root_ico='[!] '
        if [[ "${(L)PROMPT_HIDE_IDENTITY:-false}" == true ]]; then
            identity="${err}${root_ico}[root]${rst}"
        else
            identity="${err}${root_ico}%n@%m [root]${rst}"
        fi
        root_badge="${err}[root]${rst} "
    elif [[ "${(L)PROMPT_HIDE_IDENTITY:-false}" == true ]]; then
        identity=""
    else
        identity="${pri}%n${out}@${sec}%m${rst}"
    fi

    if [[ "${(L)SHOW_PWD_ONLY:-false}" == true ]]; then
        dir_spec='%1~'
    else
        dir_spec='%~'
    fi
    dir="${ter}${dir_spec}${rst}"

    # catch unlinked or deleted-and-recreated ghost cwd ([[ -w . ]] lies on unlinked linux inodes)
    local ro_ico='' jobs_ico='⚙ ' py_ico='󰌠 ' conda_ico='󱔎 '
    if (( _GP_ASCII )); then
        ro_ico='[ro]'
        jobs_ico='bg:'
        py_ico='py:'
        conda_ico='conda:'
    fi

    if [[ -n "${PWD-}" && ( ! -d "$PWD" || ! . -ef "$PWD" ) ]]; then
        extras+=" ${err}[gone]${rst}"
    elif [[ ! -w . ]]; then
        extras+=" ${err}${ro_ico}${rst}"
    fi
    (( ${#jobstates} )) && extras+=" ${wrn}${jobs_ico}${#jobstates}${rst}"

    if [[ -n "${SSH_CONNECTION-}${SSH_CLIENT-}${SSH_TTY-}" ]]; then
        extras+=" ${sec}[ssh]${rst}"
    fi

    # inside tmux or vscode baseline shlvl is 2, so still flag deeper nested shells (3+)
    if [[ "${(L)SHOW_SHLVL:-true}" == true ]]; then
        local -i shlvl_base=1
        if [[ "${PROMPT_SHLVL_MIN-}" == <-> ]]; then
            shlvl_base=$(( 10#$PROMPT_SHLVL_MIN ))
        fi
        if [[ -n "${TMUX-}" || "${TERM_PROGRAM-}" == vscode ]] && (( shlvl_base < 2 )); then
            shlvl_base=2
        fi
        if (( SHLVL > shlvl_base )); then
            extras+=" ${out}[lvl:${SHLVL}]${rst}"
        fi
    fi

    if [[ "${(L)SHOW_NIX_SHELL:-true}" == true && -n "${IN_NIX_SHELL-}" ]]; then
        nix_tok=" ${sec}[nix]${rst}"
        extras+="$nix_tok"
    fi

    if [[ -n "${VIRTUAL_ENV-}" ]]; then
        vname=""
        if [[ -n "${VIRTUAL_ENV_PROMPT-}" ]]; then
            vname="${VIRTUAL_ENV_PROMPT}"
            vname="${vname##[[:space:]]##}"
            vname="${vname%%[[:space:]]##}"
            if [[ "$vname" == \(*\) ]]; then
                vname="${vname#\(}"
                vname="${vname%\)}"
            fi
        fi
        if [[ -z "$vname" ]]; then
            vpath="$VIRTUAL_ENV"
            while [[ "$vpath" == */ && "$vpath" != / ]]; do
                vpath="${vpath%/}"
            done
            vname="${vpath:t}"
            if [[ "$vname" == (.venv|venv|.env|env) ]]; then
                local vparent="${vpath:h}"
                if [[ -n "$vparent" && "$vparent" != / && "$vparent" != "$vpath" ]]; then
                    vname="${vparent:t}"
                fi
            fi
        fi
        [[ -z "$vname" || "$vname" == / ]] && vname="venv"
        _gp_literal "$vname"
        venv=" ${out}[${sec}${py_ico}${REPLY}${out}]${rst}"
    elif [[ -n "${CONDA_DEFAULT_ENV-}" ]]; then
        _gp_literal "$CONDA_DEFAULT_ENV"
        venv=" ${out}[${sec}${conda_ico}${REPLY}${out}]${rst}"
    fi

    local context="${_GP_GIT}${venv}${extras}"

    if [[ -n "$_GP_BRANCH" ]]; then
        branch_tok="${ter}${_GP_BRANCH}${rst}"
        robby_git=" ${pri}git:(${rst}${ter}${_GP_BRANCH}${pri})${rst}"
        if (( _GP_CONFLICT )); then
            local rbang='!'
            (( _GP_OPT_PBANG )) && rbang='!!'
            robby_git+=" ${err}${rbang}${rst}"
        elif (( _GP_DIRTY )); then
            local rdirty='✗'
            (( _GP_ASCII )) && rdirty='*'
            robby_git+=" ${wrn}${rdirty}${rst}"
        fi
    fi
    if [[ -n "$_GP_ACTION" ]]; then
        action_tok="${err}${_GP_ACTION}${rst}"
    fi

    local x_ico='✘' pause_ico='∥'
    if (( _GP_ASCII )); then
        x_ico='x'
        pause_ico='||'
    fi

    if (( is_suspended )); then
        exit_tok="${wrn}${pause_ico} bg${rst}"
        rparts+=("$exit_tok")
        rparts_nobanter+=("$exit_tok")
    elif (( _GP_EXIT == 130 )); then
        exit_tok="${wrn}${x_ico} ${_GP_EXIT}${rst}"
        rparts+=("$exit_tok")
        rparts_nobanter+=("$exit_tok")
    elif (( _GP_EXIT != 0 )); then
        local exit_label="${_GP_EXIT}"
        if (( _GP_EXIT > 128 && _GP_EXIT < 192 )); then
            local -i sidx=$(( _GP_EXIT - 127 ))
            if (( sidx >= 2 && sidx <= ${#signals} )); then
                exit_label="${_GP_EXIT}/${signals[$sidx]}"
            fi
        fi
        exit_tok="${miss}${x_ico} ${exit_label}${rst}"
        rparts+=("$exit_tok")
        rparts_nobanter+=("$exit_tok")
    fi

    if [[ "${(L)SHOW_PROMPT_BANTER:-true}" == true && -n "$_GP_BANTER" ]] &&
       (( cols >= banter_min_cols )); then
        _gp_literal "$_GP_BANTER"
        banter_tok="${out}${REPLY}${rst}"
        rparts+=("$banter_tok")
    fi

    # gate timer on last_ran so timer_min=0 does not print 0s on startup or empty enter
    if [[ "${(L)SHOW_CMD_TIMER:-true}" == true ]] && (( _GP_LAST_RAN && _GP_ELAPSED >= timer_min )); then
        local -i hours=$(( _GP_ELAPSED / 3600 ))
        local -i mins=$(( _GP_ELAPSED / 60 % 60 ))
        local -i secs=$(( _GP_ELAPSED % 60 ))

        (( hours )) && elapsed+="${hours}h"
        (( hours || mins )) && elapsed+="${mins}m"
        elapsed+="${secs}s"
        timer_tok="${sec}${elapsed}${rst}"
        rparts+=("$timer_tok")
        rparts_nobanter+=("$timer_tok")
    fi

    if [[ "${(L)SHOW_TIMESTAMP:-true}" == true ]]; then
        time_tok="${out}%T${rst}"
        rparts+=("$time_tok")
        rparts_nobanter+=("$time_tok")
    fi

    # identity prefix collapses cleanly when hide_identity is enabled
    local id_in="${identity:+${identity} ${out}in }"
    local id_sp="${identity:+${identity} }"
    local id_colon="${identity:+${identity}${out}:}"

    case "$style" in
        single-line)
            _GP_LEFT="${face:+${face} }${id_in}${dir}${context} ${symbol} "
            ;;
        minimal)
            _GP_LEFT="${root_badge}${face:+${face} }${dir}${context} ${symbol} "
            ;;
        bracket)
            _GP_LEFT="${out}[${id_sp}${dir}${out}]${rst}${face:+ ${face}}${context} ${symbol} "
            ;;
        bash)
            local bash_meta="${context}${face:+ ${face}}"
            _GP_LEFT="${out}[${id_colon}${dir}${out}]${rst}${bash_meta:+${bash_meta} }${custom_dollar} "
            ;;
        pure)
            _GP_LEFT="${nl}${root_badge}${dir}${context}${face:+ ${face}}"
            _GP_LEFT+=$'\n'"${symbol} "
            ;;
        robby)
            local r_arrow='➜'
            (( _GP_ASCII )) && r_arrow='->'
            _GP_LEFT="${root_badge}${acc}${r_arrow}${rst} ${sec}%1~${rst}${robby_git}${venv}${extras}${face:+ ${face}} "
            ;;
        lambda)
            local l_sym='λ'
            (( _GP_ASCII )) && l_sym='\'
            _GP_LEFT="${root_badge}${acc}${l_sym}${rst} ${dir}${context}${face:+ ${face}} "
            ;;
        face-prompt|gremlin)
            _GP_LEFT="${nl}${id_in}${dir}${context}"
            _GP_LEFT+=$'\n'"${face:-${symbol}} "
            ;;
        kaomoji-speech)
            if (( _GP_ASCII )); then
                _GP_LEFT="${nl}${face:+${face} }${out}[${dir}${out}]${rst}${identity:+ ${identity}}${context}"
                _GP_LEFT+=$'\n'"${out}|-${rst} ${symbol} "
            else
                _GP_LEFT="${nl}${face:+${face} }${out}「${dir}${out}」${rst}${identity:+ ${identity}}${context}"
                _GP_LEFT+=$'\n'"${out}╰─${rst} ${symbol} "
            fi
            ;;
        schematic|cyberpunk)
            if (( _GP_ASCII )); then
                _GP_LEFT="${nl}${out}+--[ ${identity:+${identity} ${out}:: }${dir} ${out}]${rst}${face:+ ${face}}${context}"
                _GP_LEFT+=$'\n'"${out}+-->${rst} ${symbol} "
            else
                _GP_LEFT="${nl}${out}┌──[ ${identity:+${identity} ${out}:: }${dir} ${out}]${rst}${face:+ ${face}}${context}"
                _GP_LEFT+=$'\n'"${out}└──╼${rst} ${symbol} "
            fi
            ;;
        capsule)
            if (( _GP_NO_COLOR || _GP_ASCII )); then
                local cap_id="${identity:+[${identity}] }"
                _GP_LEFT="${nl}${cap_id}[${dir_spec}]${face:+ ${face}}${context}"
                _GP_LEFT+=$'\n'"${symbol} "
            else
                local cap_fg="$pri" cap_bg="$_GP_BG_PRI" cap_txt="%n@%m"
                if (( EUID == 0 )); then
                    cap_fg="$err"
                    cap_bg="$_GP_BG_ERR"
                    if [[ "${(L)PROMPT_HIDE_IDENTITY:-false}" == true ]]; then
                        cap_txt='󰀦 [root]'
                    else
                        cap_txt='󰀦 %n@%m [root]'
                    fi
                fi
                if [[ "${(L)PROMPT_HIDE_IDENTITY:-false}" == true && EUID != 0 ]]; then
                    _GP_LEFT="${nl}${sec}${_GP_BG_SEC}${_GP_FG_INV}${dir_spec}${rst}${_GP_BG_RST}${sec}${rst}${face:+ ${face}}${context}"
                else
                    _GP_LEFT="${nl}${cap_fg}${cap_bg}${_GP_FG_INV}${_GP_BOLD}${cap_txt}${_GP_NOBOLD}${rst}${_GP_BG_RST}${cap_fg} ${sec}${_GP_BG_SEC}${_GP_FG_INV}${dir_spec}${rst}${_GP_BG_RST}${sec}${rst}${face:+ ${face}}${context}"
                fi
                _GP_LEFT+=$'\n'"${symbol} "
            fi
            ;;
        custom)
            local c_left="${PROMPT_CUSTOM_LEFT-}"
            [[ -z "$c_left" ]] && c_left='{nl}{id} {out}in {dir}{context} {face}{nl}{sym} '
            local c_right="${PROMPT_CUSTOM_RIGHT-}"
            _gp_render_custom "$c_left" "$identity" "$dir" "${ter}%1~${rst}" "${ter}%~${rst}" \
                "$branch_tok" "$context" "$face" "$symbol" "$custom_dollar" "$venv" "$extras" \
                "$exit_tok" "$timer_tok" "$banter_tok" "$time_tok" "$acc" "$miss" \
                "$action_tok" "$nix_tok"
            _GP_LEFT="$REPLY"

            local c_right_low="${(L)c_right}"
            if [[ "$c_right_low" == (none|off|empty) ]]; then
                _GP_RIGHT=""
                custom_right_used=1
            elif [[ -n "$c_right" ]]; then
                _gp_render_custom "$c_right" "$identity" "$dir" "${ter}%1~${rst}" "${ter}%~${rst}" \
                    "$branch_tok" "$context" "$face" "$symbol" "$custom_dollar" "$venv" "$extras" \
                    "$exit_tok" "$timer_tok" "$banter_tok" "$time_tok" "$acc" "$miss" \
                    "$action_tok" "$nix_tok"
                # collapse arbitrary whitespace runs cleanly (rprompt hates newlines too)
                REPLY="${REPLY//$'\n'/ }"
                REPLY="${REPLY//[[:space:]]##/ }"
                REPLY="${REPLY##[[:space:]]##}"
                REPLY="${REPLY%%[[:space:]]##}"
                _GP_RIGHT="$REPLY"
                custom_right_used=1
            fi
            ;;
        two-line)
            if (( _GP_ASCII )); then
                _GP_LEFT="${nl}${out}+-[ ${id_in}${dir}${out}]${rst}${face:+ ${face}}${context}"
                _GP_LEFT+=$'\n'"${out}+-${rst} ${symbol} "
            else
                _GP_LEFT="${nl}${out}╭─[ ${id_in}${dir}${out}]${rst}${face:+ ${face}}${context}"
                _GP_LEFT+=$'\n'"${out}╰─${rst} ${symbol} "
            fi
            ;;
        open-line|unhinged|*)
            if (( _GP_ASCII )); then
                _GP_LEFT="${nl}${out}+-- ${face:+${face} }${id_in}${dir}${context}"
                _GP_LEFT+=$'\n'"${out}+---${rst} ${symbol} "
            else
                _GP_LEFT="${nl}${out}╭── ${face:+${face} }${id_in}${dir}${context}"
                _GP_LEFT+=$'\n'"${out}╰───${rst} ${symbol} "
            fi
            ;;
    esac

    # track actual rendered multiline state so transient mode stays in sync even on custom defaults
    _GP_IS_MULTILINE=0
    [[ "$_GP_LEFT" == *$'\n'* ]] && _GP_IS_MULTILINE=1

    if (( ! custom_right_used )); then
        _GP_RIGHT="${(j: :)rparts}"

        # drop only banter if last line + right prompt would overflow columns
        # otherwise zsh silently hides the whole rprompt (nuking exit code, timer, and clock)
        if [[ -n "$banter_tok" ]]; then
            local -i left_w=0 right_w=0
            _gp_vislen "$_GP_LEFT"
            left_w=$REPLY
            _gp_vislen "$_GP_RIGHT"
            right_w=$REPLY
            if (( left_w + right_w + 20 >= cols )); then
                _GP_RIGHT="${(j: :)rparts_nobanter}"
            fi
        fi
    fi

    # zero-trust invariant: newlines inside rprompt wreck zle cursor math
    _GP_RIGHT="${_GP_RIGHT//$'\n'/ }"

    _gp_sync_sudo "$style" "$acc" "${PROMPT_SYMBOL:-$def_sym}"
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

    add-zsh-hook -d preexec _cmd_timer_start 2>/dev/null || true
    add-zsh-hook -d precmd _prompt_precmd 2>/dev/null || true
    add-zsh-hook -d preexec _gp_preexec 2>/dev/null || true
    add-zsh-hook -d precmd _gp_precmd 2>/dev/null || true

    # load zsh/zle first so add-zle-hook-widget does not silently no-op in minimal zshrcs
    if [[ -o zle ]] && zmodload -i zsh/zle 2>/dev/null; then
        _GP_ZLE_HOOKED=0
        zle -N _gp_zle_line_finish 2>/dev/null || true
        if autoload -Uz add-zle-hook-widget 2>/dev/null; then
            add-zle-hook-widget -d zle-line-finish _gp_zle_line_finish 2>/dev/null || true
            if add-zle-hook-widget zle-line-finish _gp_zle_line_finish 2>/dev/null; then
                _GP_ZLE_HOOKED=1
            fi
        fi
        if (( ! _GP_ZLE_HOOKED )); then
            zle -N zle-line-finish _gp_zle_line_finish 2>/dev/null && _GP_ZLE_HOOKED=1
        fi
    fi

    add-zsh-hook preexec _gp_preexec
    add-zsh-hook precmd _gp_precmd
    _gp_precmd
fi
