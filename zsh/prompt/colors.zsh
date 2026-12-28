# prompt setup; keep top-level resilient to set -e, set -u, and weird shell options
autoload -Uz add-zsh-hook 2>/dev/null || true
zmodload -i zsh/datetime 2>/dev/null || true
zmodload -i zsh/terminfo 2>/dev/null || true

typeset -gi _GP_EXIT=0 _GP_RAN=0 _GP_LAST_RAN=0 _GP_ELAPSED=0
typeset -gi _GP_DIRTY=0 _GP_CONFLICT=0 _GP_IS_MULTILINE=0
typeset -gi _GP_STAGED=0 _GP_UNSTAGED=0 _GP_UNTRACKED=0 _GP_CONFLICTS=0
typeset -gi _GP_AHEAD=0 _GP_BEHIND=0 _GP_STASH=0
typeset -gi _GP_ACCEPTED=0 _GP_ZLE_HOOKED=0 _GP_LAST_WAS_130=0 _GP_SUDO_OWNED=0
typeset -gi _GP_OPT_PSUBST=0 _GP_OPT_PBANG=0
typeset -gi _GP_NO_COLOR=0 _GP_COLORS_8=0 _GP_ASCII=0
typeset -gi _GP_TSTP_EXIT=0
typeset -g  _GP_START="" _GP_MOOD_KEY="" _GP_ACTION="" _GP_KEYMAP="main"
typeset -g  _GP_FACE="" _GP_BANTER=""
typeset -g  _GP_LAST_FACE="" _GP_LAST_BANTER=""
typeset -ga _GP_BANTER_RECENT=()
typeset -g  _GP_LEFT="" _GP_RIGHT="" _GP_BRANCH=""
typeset -g  _GP_GIT="" _GP_GIT_RAW="" _GP_GIT_SHORT=""
typeset -g  _GP_GIT_DETAILS="" _GP_GIT_DETAILS_PLAIN=""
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

    local sep='·'
    (( _GP_ASCII )) && sep='|'

    case "$style" in
        single-line)
            s_prompt="${s_face:+${s_face} }${sudo_tag}${s_tgt:+ ${a_out}${sep} ${s_tgt}} ${s_sym} password:${rst} "
            ;;
        minimal)
            local min_tgt=""
            (( ! hide_id )) && min_tgt=" ${a_out}(${s_tgt}${a_out})${f_rst}"
            s_prompt="${s_face:+${s_face} }${sudo_tag}${min_tgt} ${s_sym} password:${rst} "
            ;;
        pure)
            local pure_tgt=""
            (( ! hide_id )) && pure_tgt=" ${a_out}${sep} ${s_tgt}"
            s_prompt="${sudo_tag}${pure_tgt}${s_face:+ ${s_face}}${nl}${s_sym} password:${rst} "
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
        face-prompt)
            if [[ -n "$_GP_FACE" ]]; then
                local -i fp_fw=${(m)#_GP_FACE}
                local fp_pad="${(l:${fp_fw}:: :)}"
                local fp_bar='│'
                (( _GP_ASCII )) && fp_bar='|'
                s_prompt="${s_face} ${a_out}${fp_bar}${f_rst} ${sudo_tag}${s_tgt:+ ${a_out}${sep} ${s_tgt}}${nl}${fp_pad} ${a_out}${fp_bar}${f_rst} ${s_sym} password:${rst} "
            else
                s_prompt="${sudo_tag}${s_tgt:+ ${a_out}${sep} ${s_tgt}}${nl}${s_sym} password:${rst} "
            fi
            ;;
        kaomoji-speech)
            local ks_tl='╭' ks_bl='╰' ks_hz='─' ks_vt='│' ks_tail='◁'
            if (( _GP_ASCII )); then
                ks_tl='.'; ks_bl="'"; ks_hz='-'; ks_vt='|'; ks_tail='<'
            fi
            local ks_bar="${(l:14:: :)}"
            ks_bar="${ks_bar// /$ks_hz}"
            local ks_body="${sudo_tag}${s_tgt:+ ${a_out}${sep} ${s_tgt}}"
            if [[ -n "$_GP_FACE" ]]; then
                local -i ks_fw=${(m)#_GP_FACE}
                local ks_lead="${(l:$(( ks_fw + 2 )):: :)}"
                s_prompt="${a_out}${ks_lead}${ks_tl}${ks_bar}${f_rst}${nl}"
                s_prompt+="${s_face} ${a_out}${ks_tail}${f_rst}  ${ks_body}${nl}"
                s_prompt+="${a_out}${ks_lead}${ks_bl}${ks_bar}${f_rst}${nl}"
                s_prompt+="${s_sym} password:${rst} "
            else
                s_prompt="${a_out}${ks_tl}${ks_bar}${f_rst}${nl}"
                s_prompt+="${a_out}${ks_vt}${f_rst} ${ks_body}${nl}"
                s_prompt+="${a_out}${ks_bl}${ks_bar}${f_rst}${nl}"
                s_prompt+="${s_sym} password:${rst} "
            fi
            ;;
        schematic)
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
        open-line)
            if (( _GP_ASCII )); then
                s_prompt="${a_out}|${f_rst} ${sudo_tag}${s_tgt:+ ${a_out}: ${s_tgt}}${s_face:+ ${s_face}}${nl}${a_acc}|${f_rst} ${s_sym} password:${rst} "
            else
                s_prompt="${a_out}│${f_rst} ${sudo_tag}${s_tgt:+ ${a_out}· ${s_tgt}}${s_face:+ ${s_face}}${nl}${a_acc}┃${f_rst} ${s_sym} password:${rst} "
            fi
            ;;
        custom)
            local c_left="${PROMPT_CUSTOM_LEFT-}"
            [[ -z "$c_left" ]] && c_left='{nl}{id} {out}in {dir}{context} {face}{nl}{sym} '
            local c_face="$s_face"
            [[ "$c_left" == *'{face}'* ]] || c_face=""
            if [[ "${c_left#\{nl\}}" == *'{nl}'* ]]; then
                s_prompt="${sudo_tag}${s_tgt:+ ${a_out}${sep} ${s_tgt}}${c_face:+ ${c_face}}${nl}${s_sym} password:${rst} "
            else
                s_prompt="${c_face:+${c_face} }${sudo_tag}${s_tgt:+ ${a_out}${sep} ${s_tgt}} ${s_sym} password:${rst} "
            fi
            ;;
        two-line|*)
            if (( _GP_ASCII )); then
                s_prompt="${a_out}+-[ ${sudo_tag} ${a_out}]${s_tgt:+--[ ${s_tgt} ${a_out}]}${f_rst}${s_face:+ ${s_face}}${nl}${a_out}+-${f_rst}${s_sym} password:${rst} "
            else
                s_prompt="${a_out}╭─[ ${sudo_tag} ${a_out}]${s_tgt:+──[ ${s_tgt} ${a_out}]}${f_rst}${s_face:+ ${s_face}}${nl}${a_out}╰─${f_rst}${s_sym} password:${rst} "
            fi
            ;;
    esac

    export SUDO_PROMPT="$s_prompt"
    _GP_SUDO_OWNED=1
    return 0
}

# estimate visible display width of the last line of a prompt string (pure zsh, zero forks)
_gp_vislen() {
    emulate -L zsh
    unsetopt xtrace
    setopt extended_glob
    local s="$1" pre rest

    # swap literal double-percent for a single char so escaped percent sequences do not fool the stripper
    s="${s//\%\%/X}"
    (( _GP_OPT_PBANG )) && s="${s//!!/!}"

    # drop %{...%} zero-width prompt escape blocks
    while [[ "$s" == *'%{'*'%}'* ]]; do
        pre="${s%%\%\{*}"
        rest="${s#*\%\{}"
        if [[ "$rest" == *'%}'* ]]; then
            s="${pre}${rest#*\%\}}"
        else
            break
        fi
    done

    local zero='%([BSUbfksuG]|[FK]{[^}]#})'
    s="${s//$~zero/}"

    # single (%) expands percent codes only; emulate keeps prompt_subst off so nothing executes
    s="${(%)s}"

    # strip ansi csi and charset escapes (like xterm sgr0) in case custom templates snuck them in
    s="${s//$'\x1b'\[[0-9;?]#[@-~]/}"
    s="${s//$'\x1b'\([0-9A-Za-z]/}"

    s="${s##*$'\n'}"
    REPLY=${(m)#s}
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
        typeset -g _GP_BG_PRI='' _GP_BG_SEC='' _GP_BG_TER=''
        typeset -g _GP_BG_ERR='' _GP_BG_WRN='' _GP_BG_OK='' _GP_BG_RST=''
        typeset -g _GP_FG_INV='' _GP_BOLD='' _GP_NOBOLD=''
        typeset -g _GP_ACC='' _GP_MISS=''
        return 0
    fi

    typeset -g _GP_RST='%f'
    typeset -g _GP_BG_PRI='%K{4}'
    typeset -g _GP_BG_SEC='%K{6}'
    typeset -g _GP_BG_TER='%K{5}'
    typeset -g _GP_BG_ERR='%K{1}'
    typeset -g _GP_BG_WRN='%K{3}'
    typeset -g _GP_BG_OK='%K{2}'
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
