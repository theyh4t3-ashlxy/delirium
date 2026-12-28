# truncate a plain string from the left to fit max display columns (pure zsh, zero forks)
_gp_trunc_left() {
    emulate -L zsh
    unsetopt xtrace
    local s="$1" ell="$3" out="" ch
    local -i max_w=$2 i=${#s} w=0 cw ell_w=${(m)#ell}

    if (( ${(m)#s} <= max_w )); then
        REPLY="$s"
        return 0
    fi
    if (( max_w <= ell_w )); then
        REPLY=""
        return 0
    fi
    local -i keep=$(( max_w - ell_w ))
    while (( i >= 1 )); do
        ch="${s[$i]}"
        cw=${(m)#ch}
        (( w + cw > keep )) && break
        out="${ch}${out}"
        (( w += cw ))
        (( i-- ))
    done
    REPLY="${ell}${out}"
    return 0
}

# render kaomoji-speech as a real speech bubble anchored to the active face (pure zsh, zero forks)
_gp_kaomoji_speech() {
    emulate -L zsh
    unsetopt xtrace
    local face="$1" raw_face="$2" identity="$3" dir_spec="$4"
    local git_tok="$5" venv_tok="$6" extras_tok="$7" banter="$8"
    local symbol="$9" nl="${10}"
    local -i cols=${11} banter_on=${12} banter_min_cols=${13}
    local vi_tag="${14}"
    local out="$_GP_OUT" ter="$_GP_TER" rst="$_GP_RST"
    local REPLY

    local tl='╭' tr='╮' bl='╰' br='╯' hz='─' vt='│' tail='◁' sep=' · ' ell='…'
    if (( _GP_ASCII )); then
        tl='.'; tr='.'; bl="'"; br="'"; hz='-'; vt='|'; tail='<'; sep=' : '; ell='~'
    fi

    local lead=""
    local -i has_face=0 face_w=0 chrome_w=4 max_inner
    if [[ -n "$raw_face" ]]; then
        has_face=1
        face_w=${(m)#raw_face}
        lead="${(l:$(( face_w + 2 )):: :)}"
        chrome_w=$(( face_w + 6 ))
    fi
    max_inner=$(( cols - chrome_w ))
    (( max_inner < 10 )) && max_inner=10

    local id_pref=""
    local -i id_w=0
    if [[ -n "$identity" ]]; then
        id_pref="${identity}${out}${sep}${rst}"
        _gp_vislen "$id_pref"
        id_w=$REPLY
    fi

    local raw_dir="${(%)dir_spec}"
    _gp_strip_ctrl "$raw_dir"
    raw_dir="$REPLY"
    local -i dir_budget=$(( max_inner - id_w ))
    if (( id_w + ${(m)#raw_dir} > max_inner )) && [[ "$dir_spec" != '%1~' ]]; then
        raw_dir="${(%):-%1~}"
        _gp_strip_ctrl "$raw_dir"
        raw_dir="$REPLY"
    fi

    local -i split_id=0
    if (( dir_budget >= 6 )); then
        _gp_trunc_left "$raw_dir" "$dir_budget" "$ell"
        raw_dir="$REPLY"
    elif (( has_face || id_w > 0 )); then
        split_id=1
        _gp_trunc_left "$raw_dir" "$max_inner" "$ell"
        raw_dir="$REPLY"
    fi

    _gp_literal "$raw_dir"
    local dir_tok="${ter}${REPLY}${rst}"
    local id_dir="${id_pref}${dir_tok}"
    local git_trim="${git_tok# }"
    local meta_trim="${venv_tok}${extras_tok}"
    meta_trim="${meta_trim# }"
    local ctx_trim="${git_tok}${venv_tok}${extras_tok}"
    ctx_trim="${ctx_trim# }"

    local -a lines=()
    local -i w_one=0 w_ctx=0
    if (( split_id )); then
        [[ -n "$identity" ]] && lines+=("$identity")
        lines+=("$dir_tok")
        if [[ -n "$ctx_trim" ]]; then
            _gp_vislen "$ctx_trim"
            if (( REPLY <= max_inner )); then
                lines+=("$ctx_trim")
            else
                [[ -n "$git_trim" ]] && lines+=("$git_trim")
                [[ -n "$meta_trim" ]] && lines+=("$meta_trim")
            fi
        fi
    else
        local header_one="${id_dir}${ctx_trim:+ ${ctx_trim}}"
        _gp_vislen "$header_one"
        w_one=$REPLY
        if (( w_one <= max_inner )); then
            lines+=("$header_one")
        else
            lines+=("$id_dir")
            if [[ -n "$ctx_trim" ]]; then
                _gp_vislen "$ctx_trim"
                w_ctx=$REPLY
                if (( w_ctx <= max_inner )); then
                    lines+=("$ctx_trim")
                else
                    [[ -n "$git_trim" ]] && lines+=("$git_trim")
                    [[ -n "$meta_trim" ]] && lines+=("$meta_trim")
                fi
            fi
        fi
    fi

    local -i used_banter=0
    if (( banter_on && cols >= banter_min_cols )) && [[ -n "$banter" ]]; then
        _gp_literal "$banter"
        local b_line="${out}${REPLY}${rst}"
        _gp_vislen "$b_line"
        if (( REPLY <= max_inner )); then
            lines+=("$b_line")
            used_banter=1
        fi
    fi

    local -a widths=()
    local -i idx inner_w=0
    for idx in {1..${#lines}}; do
        _gp_vislen "${lines[$idx]}"
        widths+=($REPLY)
        (( REPLY > inner_w )) && inner_w=$REPLY
    done

    local -i open_right=0 bar_len
    if (( inner_w > max_inner )); then
        open_right=1
        bar_len=$(( (max_inner > 8 ? max_inner : 8) + 2 ))
    else
        bar_len=$(( inner_w + 2 ))
    fi

    local bar="${(l:${bar_len}:: :)}"
    bar="${bar// /$hz}"

    local -i nlines=${#lines} tail_idx=1
    if (( nlines == 2 )); then
        tail_idx=2
    elif (( nlines >= 3 )); then
        tail_idx=$(( (nlines + 1) / 2 ))
    fi

    local built="${nl}${out}${lead}${tl}${bar}"
    (( ! open_right )) && built+="$tr"
    built+="${rst}"

    local pad rwall
    local -i pad_w
    for idx in {1..$nlines}; do
        pad=""
        rwall=""
        if (( ! open_right )); then
            pad_w=$(( inner_w - widths[idx] ))
            (( pad_w > 0 )) && pad="${(l:${pad_w}:: :)}"
            rwall=" ${out}${vt}${rst}"
        fi
        if (( has_face && idx == tail_idx )); then
            built+=$'\n'"${face} ${out}${tail}${rst}  ${lines[$idx]}${pad}${rwall}"
        elif (( has_face )); then
            built+=$'\n'"${out}${lead}${vt}${rst} ${lines[$idx]}${pad}${rwall}"
        else
            built+=$'\n'"${out}${vt}${rst} ${lines[$idx]}${pad}${rwall}"
        fi
    done

    built+=$'\n'"${out}${lead}${bl}${bar}"
    (( ! open_right )) && built+="$br"
    built+="${rst}"$'\n'"${vi_tag}${symbol} "

    reply=("$built" "$used_banter")
    return 0
}

# custom template renderer and multi-style prompt builder
_gp_render_custom() {
    emulate -L zsh
    unsetopt xtrace
    local s="$1" out="" pre tok rep
    local c_id="$2" c_dir="$3" c_pwd="$4" c_full="$5" c_branch="$6"
    local c_ctx="$7" c_face="$8" c_sym="$9" c_dollar="${10}"
    local c_venv="${11}" c_extras="${12}" c_exit="${13}" c_timer="${14}"
    local c_banter="${15}" c_time="${16}" c_acc="${17}" c_miss="${18}"
    local c_action="${19}" c_nix="${20}" c_stash="${21}" c_vi="${22}"
    local c_git_raw="${23}" c_git_short="${24}"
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
                nl)        rep=$'\n' ;;
                pri)       rep="$_GP_PRI" ;;
                sec)       rep="$_GP_SEC" ;;
                ter)       rep="$_GP_TER" ;;
                out)       rep="$_GP_OUT" ;;
                ok)        rep="$_GP_OK" ;;
                wrn)       rep="$_GP_WRN" ;;
                err)       rep="$_GP_ERR" ;;
                acc)       rep="$c_acc" ;;
                miss)      rep="$c_miss" ;;
                rst)       rep="$rst" ;;
                user)      rep="${_GP_PRI}%n${rst}" ;;
                host)      rep="${_GP_SEC}%m${rst}" ;;
                id)        rep="$c_id" ;;
                dir)       rep="$c_dir" ;;
                pwd)       rep="$c_pwd" ;;
                full)      rep="$c_full" ;;
                git)       rep="$_GP_GIT" ;;
                git_raw)   rep="$c_git_raw" ;;
                git_short) rep="$c_git_short" ;;
                branch)    rep="$c_branch" ;;
                action)    rep="$c_action" ;;
                stash)     rep="$c_stash" ;;
                vi)        rep="$c_vi" ;;
                venv)      rep="$c_venv" ;;
                nix)       rep="$c_nix" ;;
                extras)    rep="$c_extras" ;;
                context)   rep="$c_ctx" ;;
                face)      rep="$c_face" ;;
                sym)       rep="$c_sym" ;;
                dollar)    rep="$c_dollar" ;;
                exit)      rep="$c_exit" ;;
                timer)     rep="$c_timer" ;;
                banter)    rep="$c_banter" ;;
                time)      rep="$c_time" ;;
                time24)    rep="${_GP_OUT}%T${rst}" ;;
                time12)    rep="${_GP_OUT}%t${rst}" ;;
                date)      rep="${_GP_OUT}%D{%m/%d}${rst}" ;;
                *)         rep="{${tok}}" ;;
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

# build clean single-line prompt variant for tiered narrow-column fitting (pure zsh, zero forks)
_gp_single_variant() {
    emulate -L zsh
    unsetopt xtrace
    local st="$1" id_seg="$2" root_b="$3" dir_tok="$4" dir_short="$5"
    local git_tok="$6" git_min="$7" robby_g="$8" venv_tok="$9" extras_tok="${10}"
    local face="${11}" symbol="${12}" dollar="${13}" vi_tag="${14}" acc="${15}"
    local out="$_GP_OUT" sec="$_GP_SEC" rst="$_GP_RST"
    local meta=""

    case "$st" in
        single-line)
            local id_in="${id_seg:+${id_seg} ${out}in }"
            local ctx="${git_tok}${venv_tok}${extras_tok}"
            REPLY="${face:+${face} }${id_in}${dir_tok}${ctx} ${vi_tag}${symbol} "
            ;;
        minimal)
            local ctx="${git_min}${venv_tok}${extras_tok}"
            REPLY="${root_b}${face:+${face} }${dir_tok}${ctx} ${vi_tag}${symbol} "
            ;;
        bash)
            local id_col="${id_seg:+${id_seg}${out}:}"
            meta="${git_tok}${venv_tok}${extras_tok}${face:+ ${face}}"
            meta="${meta# }"
            REPLY="${out}[${id_col}${dir_tok}${out}]${rst}${meta:+ ${meta}} ${vi_tag}${dollar} "
            ;;
        robby)
            local r_arrow='➜'
            (( _GP_ASCII )) && r_arrow='->'
            REPLY="${root_b}${vi_tag}${acc}${r_arrow}${rst} ${sec}${dir_short}${rst}${robby_g}${venv_tok}${extras_tok}${face:+ ${face}} "
            ;;
        lambda)
            local l_sym='λ'
            (( _GP_ASCII )) && l_sym='\'
            local lg="${git_tok# }"
            meta="${lg}${venv_tok}${extras_tok}${face:+ ${face}}"
            meta="${meta# }"
            REPLY="${root_b}${vi_tag}${acc}${l_sym}${rst} ${dir_tok}${meta:+ ${meta}} "
            ;;
    esac
    return 0
}

_gp_build() {
    emulate -L zsh
    unsetopt xtrace
    setopt extended_glob

    local -i nosudo=${1:-0}
    local out="$_GP_OUT" pri="$_GP_PRI" sec="$_GP_SEC"
    local ter="$_GP_TER" err="$_GP_ERR" wrn="$_GP_WRN" ok="$_GP_OK" acc="$_GP_ACC"
    local miss="${_GP_MISS:-$_GP_TER}" rst="$_GP_RST"
    local REPLY symbol sym_normal face="" identity="" id_plain="" dir dir_spec
    local extras="" extras_nonix="" venv="" venv_raw="" nix_tok=""
    local elapsed="" vname="" vpath="" style="${(L)PROMPT_STYLE:-two-line}" nl=""
    local branch_tok="" action_tok="" stash_tok="" vi_badge="" vi_tag=""
    local robby_git="" robby_git_short="" pure_git="" pure_git_short=""
    local custom_dollar="" exit_tok="" timer_tok="" banter_tok="" time_tok=""
    local root_badge="" root_ico='󰀦 ' sep='·' ell='…'
    local -i timer_min=1 banter_min_cols=110 cols=80 custom_right_used=0 banter_in_bubble=0
    local -i is_nix=0 is_vicmd=0 hide_id=0
    local -a env_items reply

    if (( _GP_ASCII )); then
        root_ico='! '
        sep=':'
        ell='~'
    fi

    [[ "${(L)PROMPT_BLANK_LINE:-true}" == true ]] && nl=$'\n'
    [[ "${(L)PROMPT_HIDE_IDENTITY:-false}" == true ]] && hide_id=1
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
    local acc_base="$acc"

    local def_sym='❯'
    (( _GP_ASCII )) && def_sym='>'
    local raw_sym="${PROMPT_SYMBOL:-$def_sym}"
    # settings.zsh writes PROMPT_SYMBOL=❯ by default; treat it like unset for ascii fallback and vicmd flip
    local -i sym_is_default=0
    if [[ -z "${PROMPT_SYMBOL-}" || "$PROMPT_SYMBOL" == '❯' ]]; then
        sym_is_default=1
        raw_sym="$def_sym"
    fi
    _gp_literal "$raw_sym"
    local sym_esc="$REPLY"
    sym_normal="${acc_base}${sym_esc}${rst}"
    symbol="$sym_normal"
    custom_dollar="${acc_base}%(#.#.\$)${rst}"

    if [[ -n "$_GP_FACE" ]]; then
        _gp_literal "$_GP_FACE"
        face="${acc_base}${REPLY}${rst}"
    fi

    # vi-mode awareness: zero clutter in emacs/viins, unmistakable badge + flipped symbol in vicmd
    if [[ "${_GP_KEYMAP:-main}" == vicmd ]]; then
        is_vicmd=1
        acc="$wrn"
        local vi_sym="$sym_esc"
        if (( sym_is_default )); then
            (( _GP_ASCII )) && vi_sym='<' || vi_sym='❮'
        fi
        vi_badge="${wrn}[n]${rst}"
        vi_tag="${vi_badge} "
        symbol="${wrn}${vi_sym}${rst}"
        custom_dollar="${wrn}%(#.#.\$)${rst}"
    fi

    if (( EUID == 0 )); then
        if (( hide_id )); then
            identity="${err}${root_ico}root${rst}"
            id_plain="${root_ico}root"
        else
            identity="${err}${root_ico}%n@%m root${rst}"
            id_plain="${root_ico}%n@%m root"
        fi
        root_badge="${err}[root]${rst} "
    elif (( hide_id )); then
        identity=""
        id_plain=""
    else
        identity="${pri}%n${out}@${sec}%m${rst}"
        id_plain="%n@%m"
    fi

    if [[ "${(L)SHOW_PWD_ONLY:-false}" == true ]]; then
        dir_spec='%1~'
    else
        dir_spec='%~'
    fi
    dir="${ter}${dir_spec}${rst}"

    # catch unlinked or deleted-and-recreated ghost cwd ([[ -w . ]] lies on unlinked linux inodes)
    local ro_ico='' jobs_ico='⚙ ' py_ico='󰌠 ' conda_ico='󱔎 '
    local stash_ico='≡' up_sym='↑' dn_sym='↓' dirty_mk='*'
    local bang='!'
    (( _GP_OPT_PBANG )) && bang='!!'
    if (( _GP_ASCII )); then
        ro_ico='[ro]'
        jobs_ico='bg:'
        py_ico='py:'
        conda_ico='conda:'
        stash_ico='$'
        up_sym='^'
        dn_sym='v'
    fi

    local -a flag_items=()
    if [[ -n "${PWD-}" && ( ! -d "$PWD" || ! . -ef "$PWD" ) ]]; then
        extras_nonix+=" ${err}[gone]${rst}"
        flag_items+=("${err}[gone]${rst}")
    elif [[ ! -w . ]]; then
        extras_nonix+=" ${err}${ro_ico}${rst}"
        flag_items+=("${err}${ro_ico}${rst}")
    fi
    if (( ${#jobstates} )); then
        extras_nonix+=" ${wrn}${jobs_ico}${#jobstates}${rst}"
        flag_items+=("${wrn}${jobs_ico}${#jobstates}${rst}")
    fi
    if [[ -n "${SSH_CONNECTION-}${SSH_CLIENT-}${SSH_TTY-}" ]]; then
        extras_nonix+=" ${sec}[ssh]${rst}"
        flag_items+=("${sec}[ssh]${rst}")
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
            extras_nonix+=" ${out}[lvl:${SHLVL}]${rst}"
            flag_items+=("${out}[lvl:${SHLVL}]${rst}")
        fi
    fi

    if [[ "${(L)SHOW_NIX_SHELL:-true}" == true && -n "${IN_NIX_SHELL-}" ]]; then
        is_nix=1
        nix_tok=" ${sec}[nix]${rst}"
        env_items+=("${sec}nix${rst}")
    fi
    extras="${extras_nonix}${nix_tok}"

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
        venv_raw="${py_ico}${REPLY}"
        venv=" ${out}[${sec}${venv_raw}${out}]${rst}"
        env_items+=("${sec}${venv_raw}${rst}")
    elif [[ -n "${CONDA_DEFAULT_ENV-}" ]]; then
        _gp_literal "$CONDA_DEFAULT_ENV"
        venv_raw="${conda_ico}${REPLY}"
        venv=" ${out}[${sec}${venv_raw}${out}]${rst}"
        env_items+=("${sec}${venv_raw}${rst}")
    fi

    local context="${_GP_GIT}${venv}${extras}"

    if [[ -n "$_GP_BRANCH" ]]; then
        branch_tok="${ter}${_GP_BRANCH}${rst}"
        (( _GP_STASH )) && stash_tok="${ter}${stash_ico}${_GP_STASH}${rst}"

        local g_color="$_GP_TER"
        (( _GP_DIRTY )) && g_color="$_GP_WRN"
        (( _GP_CONFLICT || ${#_GP_ACTION} )) && g_color="$_GP_ERR"

        local rdirty='✗'
        (( _GP_ASCII )) && rdirty='*'
        robby_git=" ${pri}git:(${rst}${g_color}${_GP_BRANCH}${rst}${_GP_ACTION:+${err}|${_GP_ACTION}${rst}}${pri})${rst}"
        robby_git_short="$robby_git"
        if (( _GP_CONFLICT )); then
            robby_git+=" ${err}${bang}${rst}"
            robby_git_short+=" ${err}${bang}${rst}"
        elif (( _GP_DIRTY )); then
            robby_git+=" ${wrn}${rdirty}${rst}"
            robby_git_short+=" ${wrn}${rdirty}${rst}"
        fi
        (( _GP_STASH ))  && robby_git+=" ${ter}${stash_ico}${_GP_STASH}${rst}"
        (( _GP_AHEAD ))  && robby_git+=" ${pri}${up_sym}${_GP_AHEAD}${rst}"
        (( _GP_BEHIND )) && robby_git+=" ${sec}${dn_sym}${_GP_BEHIND}${rst}"

        # quiet un-parenthesized git string for pure and minimal
        pure_git=" ${g_color}${_GP_BRANCH}${rst}"
        (( _GP_CONFLICT )) && pure_git+="${err}${bang}${rst}"
        (( ! _GP_CONFLICT && _GP_DIRTY )) && pure_git+="${wrn}${dirty_mk}${rst}"
        [[ -n "$_GP_ACTION" ]] && pure_git+=" ${err}${_GP_ACTION}${rst}"
        pure_git_short="$pure_git"
        (( _GP_STASH ))  && pure_git+=" ${out}${stash_ico}${_GP_STASH}${rst}"
        (( _GP_AHEAD ))  && pure_git+=" ${sec}${up_sym}${_GP_AHEAD}${rst}"
        (( _GP_BEHIND )) && pure_git+=" ${sec}${dn_sym}${_GP_BEHIND}${rst}"
    fi
    [[ -n "$_GP_ACTION" ]] && action_tok="${err}${_GP_ACTION}${rst}"

    local x_ico='✘' pause_ico='∥'
    if (( _GP_ASCII )); then
        x_ico='x'
        pause_ico='||'
    fi

    if (( is_suspended )); then
        exit_tok="${wrn}${pause_ico} bg${rst}"
    elif (( _GP_EXIT == 130 )); then
        exit_tok="${wrn}${x_ico} ${_GP_EXIT}${rst}"
    elif (( _GP_EXIT != 0 )); then
        local exit_label="${_GP_EXIT}"
        if (( _GP_EXIT > 128 && _GP_EXIT < 192 )); then
            local -i sidx=$(( _GP_EXIT - 127 ))
            if (( sidx >= 2 && sidx <= ${#signals} )); then
                exit_label="${_GP_EXIT}/${signals[$sidx]}"
            fi
        fi
        exit_tok="${miss}${x_ico} ${exit_label}${rst}"
    fi

    if [[ "${(L)SHOW_PROMPT_BANTER:-true}" == true && -n "$_GP_BANTER" ]] &&
       (( cols >= banter_min_cols )); then
        _gp_literal "$_GP_BANTER"
        banter_tok="${out}${REPLY}${rst}"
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
    fi

    if [[ "${(L)SHOW_TIMESTAMP:-true}" == true ]]; then
        time_tok="${out}%T${rst}"
    fi

    # refined transient summary: keep timestamp (if enabled), exit status, and timer; strip vicmd badge
    local -a tparts=()
    [[ -n "$time_tok" ]] && tparts+=("${out}%D{%H:%M}${rst}")
    [[ -n "$exit_tok" ]] && tparts+=("$exit_tok")
    [[ -n "$timer_tok" ]] && tparts+=("$timer_tok")
    tparts+=("$sym_normal")
    _GP_TRANSIENT_LEFT="${(j: :)tparts} "

    local id_in="${identity:+${identity} ${out}in }"
    local id_dot="${identity:+${identity} ${out}${sep}${rst} }"

    case "$style" in
        single-line|minimal|bash|robby|lambda)
            local -i tier=0 left_w=0 dir_max=0
            local t_id t_dir t_dir_s t_git t_git_m t_rg t_face
            local raw_d
            for tier in 0 1 2 3 4 5; do
                t_id="$identity"
                t_dir="$dir"
                t_dir_s='%1~'
                t_face="$face"
                t_rg="$robby_git"
                case "$style" in
                    minimal) t_git="$pure_git"; t_git_m="$pure_git_short" ;;
                    lambda)  t_git="${_GP_GIT_RAW:+ ${_GP_GIT_RAW}}"; t_git_m="${_GP_GIT_SHORT:+ ${_GP_GIT_SHORT}}" ;;
                    *)       t_git="$_GP_GIT"; t_git_m="${_GP_GIT_SHORT:+ ${out}(${_GP_GIT_SHORT}${out})${rst}}" ;;
                esac

                (( tier >= 1 )) && t_face=""
                (( tier >= 2 )) && t_dir="${ter}%1~${rst}"
                if (( tier >= 3 && EUID != 0 )); then
                    t_id=""
                fi
                if (( tier >= 4 )); then
                    t_git="$t_git_m"
                    t_rg="$robby_git_short"
                fi
                if (( tier == 5 )); then
                    raw_d="${(%):-%1~}"
                    _gp_strip_ctrl "$raw_d"
                    raw_d="$REPLY"
                    _gp_single_variant "$style" "$t_id" "$root_badge" "" "" "$t_git" "$t_git" "$t_rg" \
                        "$venv" "$extras" "$t_face" "$symbol" "$custom_dollar" "$vi_tag" "$acc"
                    _gp_vislen "$REPLY"
                    dir_max=$(( cols - REPLY - 14 ))
                    (( dir_max < 6 )) && dir_max=6
                    _gp_trunc_left "$raw_d" "$dir_max" "$ell"
                    _gp_literal "$REPLY"
                    t_dir="${ter}${REPLY}${rst}"
                    t_dir_s="$REPLY"
                fi

                _gp_single_variant "$style" "$t_id" "$root_badge" "$t_dir" "$t_dir_s" "$t_git" "$t_git" "$t_rg" \
                    "$venv" "$extras" "$t_face" "$symbol" "$custom_dollar" "$vi_tag" "$acc"
                _GP_LEFT="$REPLY"
                _gp_vislen "$_GP_LEFT"
                left_w=$REPLY
                (( left_w + 16 <= cols )) && break
            done
            ;;
        pure)
            local p_line1="${root_badge}${dir}${pure_git}"
            local p_env=""
            if (( ${#env_items} )); then
                local p_ej=" · "
                (( _GP_ASCII )) && p_ej=" : "
                local p_ei
                for p_ei in "${env_items[@]}"; do
                    p_env+="${p_env:+${out}${p_ej}${rst}}${p_ei}"
                done
                p_line1+=" ${out}${sep}${rst} ${p_env}"
            fi
            [[ -n "$extras_nonix" ]] && p_line1+="${extras_nonix}"
            [[ -n "$face" ]] && p_line1+=" ${face}"
            _GP_LEFT="${nl}${p_line1}"$'\n'"${vi_tag}${symbol} "
            ;;
        face-prompt)
            local fp_bar='│' fp_dir="$dir"
            (( _GP_ASCII )) && fp_bar='|'
            local fp_ctx="${_GP_GIT}${venv}${extras}"
            if [[ -n "$_GP_FACE" ]]; then
                local -i fp_fw=${(m)#_GP_FACE}
                if (( cols >= fp_fw + 26 )); then
                    local fp_pad="${(l:${fp_fw}:: :)}"
                    local fp_line1="${face} ${out}${fp_bar}${rst} ${id_dot}${fp_dir}${fp_ctx}"
                    _gp_vislen "$fp_line1"
                    if (( REPLY > cols )); then
                        fp_dir="${ter}%1~${rst}"
                        fp_line1="${face} ${out}${fp_bar}${rst} ${id_dot}${fp_dir}${fp_ctx}"
                    fi
                    _GP_LEFT="${nl}${fp_line1}"
                    _GP_LEFT+=$'\n'"${fp_pad} ${out}${fp_bar}${rst} ${vi_tag}${symbol} "
                else
                    local fp_line1="${out}${fp_bar}${rst} ${id_dot}${fp_dir}${fp_ctx}"
                    _gp_vislen "$fp_line1"
                    if (( REPLY > cols )); then
                        fp_dir="${ter}%1~${rst}"
                        fp_line1="${out}${fp_bar}${rst} ${id_dot}${fp_dir}${fp_ctx}"
                    fi
                    _GP_LEFT="${nl}${face}"
                    _GP_LEFT+=$'\n'"${fp_line1}"
                    _GP_LEFT+=$'\n'"${acc}${fp_bar}${rst} ${vi_tag}${symbol} "
                fi
            else
                _GP_LEFT="${nl}${id_dot}${fp_dir}${fp_ctx}"
                _GP_LEFT+=$'\n'"${vi_tag}${symbol} "
            fi
            ;;
        kaomoji-speech)
            local -i banter_on=0
            [[ "${(L)SHOW_PROMPT_BANTER:-true}" == true ]] && banter_on=1
            _gp_kaomoji_speech "$face" "$_GP_FACE" "$identity" "$dir_spec" \
                "$_GP_GIT" "$venv" "$extras" "$_GP_BANTER" "$symbol" "$nl" \
                "$cols" "$banter_on" "$banter_min_cols" "$vi_tag"
            _GP_LEFT="${reply[1]}"
            banter_in_bubble=$(( 10#${reply[2]:-0} ))
            ;;
        schematic)
            local s_tl='┌' s_bl='└' s_vt='│' s_hz='─' s_tj='┬' s_lj='├' s_rj='┤' s_end='╼'
            local s_lb='[ ' s_rb=' ]' s_sep=' · '
            if (( _GP_ASCII )); then
                s_tl='+'; s_bl='+'; s_vt='|'; s_hz='-'; s_tj='+'; s_lj='+'; s_rj='-'; s_end='>'
                s_lb='[ '; s_rb=' ]'; s_sep=' : '
            fi
            local s_dir="$dir" s_face="$face" s_env_str="" s_bus_str="" s_item
            if (( ${#env_items} )); then
                for s_item in "${env_items[@]}"; do
                    s_env_str+="${s_env_str:+${out}${s_sep}${rst}}${s_item}"
                done
            fi
            local -a s_bus=()
            [[ -n "$_GP_GIT_RAW" ]] && s_bus+=("$_GP_GIT_RAW")
            [[ -n "$s_env_str" ]] && s_bus+=("$s_env_str")
            (( ${#flag_items} )) && s_bus+=("${(j: :)flag_items}")
            for s_item in "${s_bus[@]}"; do
                s_bus_str+="${s_bus_str:+${out}${s_sep}${rst}}${s_item}"
            done

            local s_head="${identity:+${identity} ${out}:: }${s_dir}"
            local s_line1
            if (( ${#s_bus} )); then
                s_line1="${out}${s_tl}${s_hz}${s_tj}${s_lb}${rst}${s_head}${out}${s_rb}${rst}${s_face:+ ${s_face}}"
                _gp_vislen "$s_line1"
                if (( REPLY > cols )); then
                    s_face=""
                    s_dir="${ter}%1~${rst}"
                    s_head="${identity:+${identity} ${out}:: }${s_dir}"
                    s_line1="${out}${s_tl}${s_hz}${s_tj}${s_lb}${rst}${s_head}${out}${s_rb}${rst}"
                fi
                _GP_LEFT="${nl}${s_line1}"
                _GP_LEFT+=$'\n'"${out}${s_vt} ${s_bl}${s_hz}${s_rj}${rst} ${s_bus_str}"
                _GP_LEFT+=$'\n'"${out}${s_bl}${s_hz}${s_hz}${s_end}${rst} ${vi_tag}${symbol} "
            else
                s_line1="${out}${s_tl}${s_hz}${s_hz}${s_lb}${rst}${s_head}${out}${s_rb}${rst}${s_face:+ ${s_face}}"
                _gp_vislen "$s_line1"
                if (( REPLY > cols )); then
                    s_face=""
                    s_dir="${ter}%1~${rst}"
                    s_head="${identity:+${identity} ${out}:: }${s_dir}"
                    s_line1="${out}${s_tl}${s_hz}${s_hz}${s_lb}${rst}${s_head}${out}${s_rb}${rst}"
                fi
                _GP_LEFT="${nl}${s_line1}"
                _GP_LEFT+=$'\n'"${out}${s_bl}${s_hz}${s_hz}${s_end}${rst} ${vi_tag}${symbol} "
            fi
            ;;
        capsule)
            if (( _GP_NO_COLOR || _GP_ASCII )); then
                local -a cpills=()
                [[ -n "$id_plain" ]] && cpills+=("[${id_plain}]")
                cpills+=("[${dir_spec}]")
                if [[ -n "$_GP_BRANCH" ]]; then
                    local cg_txt="git:${_GP_BRANCH}"
                    (( ! _GP_ASCII )) && cg_txt=" ${_GP_BRANCH}"
                    [[ -n "$_GP_ACTION" ]] && cg_txt+="|${_GP_ACTION}"
                    [[ -n "$_GP_GIT_DETAILS_PLAIN" ]] && cg_txt+=" ${_GP_GIT_DETAILS_PLAIN}"
                    cpills+=("[${cg_txt}]")
                fi
                (( is_nix )) && cpills+=("[nix]")
                [[ -n "$venv_raw" ]] && cpills+=("[${venv_raw}]")
                local c_line1="${(j: :)cpills}"
                (( ${#flag_items} )) && c_line1+=" ${(j: :)flag_items}"
                [[ -n "$face" ]] && c_line1+=" ${face}"
                _GP_LEFT="${nl}${c_line1}"
                _GP_LEFT+=$'\n'"${vi_tag}${symbol} "
            else
                local -a cpills=()
                local c_dir="$dir_spec" c_face="$face"
                local cap_fg="$pri" cap_bg="$_GP_BG_PRI"
                if (( EUID == 0 )); then
                    cap_fg="$err"
                    cap_bg="$_GP_BG_ERR"
                fi
                if [[ -n "$id_plain" ]]; then
                    cpills+=("${cap_fg}${cap_bg}${_GP_FG_INV}${_GP_BOLD}${id_plain}${_GP_NOBOLD}${rst}${_GP_BG_RST}${cap_fg}${rst}")
                fi
                (( cols < 60 )) && c_dir='%1~'
                cpills+=("${sec}${_GP_BG_SEC}${_GP_FG_INV}${c_dir}${rst}${_GP_BG_RST}${sec}${rst}")
                if [[ -n "$_GP_BRANCH" ]]; then
                    local gp_fg="$ok" gp_bg="$_GP_BG_OK"
                    if (( _GP_CONFLICT || ${#_GP_ACTION} )); then
                        gp_fg="$err"; gp_bg="$_GP_BG_ERR"
                    elif (( _GP_DIRTY )); then
                        gp_fg="$wrn"; gp_bg="$_GP_BG_WRN"
                    fi
                    local gp_txt=" ${_GP_BRANCH}"
                    [[ -n "$_GP_ACTION" ]] && gp_txt+="|${_GP_ACTION}"
                    [[ -n "$_GP_GIT_DETAILS_PLAIN" ]] && gp_txt+=" ${_GP_GIT_DETAILS_PLAIN}"
                    cpills+=("${gp_fg}${gp_bg}${_GP_FG_INV}${gp_txt}${rst}${_GP_BG_RST}${gp_fg}${rst}")
                fi
                if (( is_nix )); then
                    cpills+=("${ter}${_GP_BG_TER}${_GP_FG_INV}nix${rst}${_GP_BG_RST}${ter}${rst}")
                fi
                if [[ -n "$venv_raw" ]]; then
                    cpills+=("${pri}${_GP_BG_PRI}${_GP_FG_INV}${venv_raw}${rst}${_GP_BG_RST}${pri}${rst}")
                fi
                local c_line1="${(j: :)cpills}"
                (( ${#flag_items} )) && c_line1+=" ${(j: :)flag_items}"
                if [[ -n "$c_face" ]]; then
                    _gp_vislen "${c_line1} ${c_face}"
                    (( REPLY <= cols )) && c_line1+=" ${c_face}"
                fi
                local c_vi=""
                (( is_vicmd )) && c_vi="${wrn}${_GP_BG_WRN}${_GP_FG_INV}${_GP_BOLD}n${_GP_NOBOLD}${rst}${_GP_BG_RST}${wrn}${rst} "
                _GP_LEFT="${nl}${c_line1}"
                _GP_LEFT+=$'\n'"${c_vi}${symbol} "
            fi
            ;;
        open-line)
            local o_top='│' o_bot='┃'
            if (( _GP_ASCII )); then
                o_top='|'
                o_bot='|'
            fi
            local o_dir="$dir" o_face="$face"
            local o_line1="${out}${o_top}${rst} ${id_dot}${o_dir}${_GP_GIT}${venv}${extras}${o_face:+ ${o_face}}"
            _gp_vislen "$o_line1"
            if (( REPLY > cols )); then
                o_face=""
                o_dir="${ter}%1~${rst}"
                o_line1="${out}${o_top}${rst} ${id_dot}${o_dir}${_GP_GIT}${venv}${extras}"
            fi
            _GP_LEFT="${nl}${o_line1}"
            _GP_LEFT+=$'\n'"${acc}${o_bot}${rst} ${vi_tag}${symbol} "
            ;;
        custom)
            local c_left="${PROMPT_CUSTOM_LEFT-}"
            local c_right="${PROMPT_CUSTOM_RIGHT-}"
            if [[ -z "$c_left" ]]; then
                _GP_LEFT="${nl}${id_in}${dir}${context}${face:+ ${face}}"$'\n'"${vi_tag}${symbol} "
            else
                _gp_render_custom "$c_left" "$identity" "$dir" "${ter}%1~${rst}" "${ter}%~${rst}" \
                    "$branch_tok" "$context" "$face" "$symbol" "$custom_dollar" "$venv" "$extras" \
                    "$exit_tok" "$timer_tok" "$banter_tok" "$time_tok" "$acc" "$miss" \
                    "$action_tok" "$nix_tok" "$stash_tok" "$vi_badge" "$_GP_GIT_RAW" "$_GP_GIT_SHORT"
                _GP_LEFT="$REPLY"
            fi

            local c_right_low="${(L)c_right}"
            if [[ "$c_right_low" == (none|off|empty) ]]; then
                _GP_RIGHT=""
                custom_right_used=1
            elif [[ -n "$c_right" ]]; then
                _gp_render_custom "$c_right" "$identity" "$dir" "${ter}%1~${rst}" "${ter}%~${rst}" \
                    "$branch_tok" "$context" "$face" "$symbol" "$custom_dollar" "$venv" "$extras" \
                    "$exit_tok" "$timer_tok" "$banter_tok" "$time_tok" "$acc" "$miss" \
                    "$action_tok" "$nix_tok" "$stash_tok" "$vi_badge" "$_GP_GIT_RAW" "$_GP_GIT_SHORT"
                # collapse arbitrary whitespace runs cleanly (rprompt hates newlines too)
                REPLY="${REPLY//$'\n'/ }"
                REPLY="${REPLY//[[:space:]]##/ }"
                REPLY="${REPLY##[[:space:]]##}"
                REPLY="${REPLY%%[[:space:]]##}"
                _GP_RIGHT="$REPLY"
                custom_right_used=1
            fi
            ;;
        two-line|*)
            local t_tl='╭─' t_bl='╰─' t_conn='──' t_lb='[ ' t_rb=' ]' t_esep=' · '
            if (( _GP_ASCII )); then
                t_tl='+-'; t_bl='+-'; t_conn='--'; t_lb='[ '; t_rb=' ]'; t_esep=' '
            fi
            local t_env_str="" t_seg t_join t_line1="" t_face="$face"
            local -a t_segs=()
            if (( ${#env_items} )); then
                for t_seg in "${env_items[@]}"; do
                    t_env_str+="${t_env_str:+${out}${t_esep}${rst}}${t_seg}"
                done
            fi
            [[ -n "$identity" ]] && t_segs+=("${identity}")
            t_segs+=("${dir}")
            [[ -n "$_GP_GIT_RAW" ]] && t_segs+=("${_GP_GIT_RAW}")
            [[ -n "$t_env_str" ]] && t_segs+=("${t_env_str}")
            t_join="${out}${t_rb}${t_conn}${t_lb}${rst}"
            for t_seg in "${t_segs[@]}"; do
                t_line1+="${t_line1:+${t_join}}${t_seg}"
            done
            t_line1="${out}${t_tl}${t_lb}${rst}${t_line1}${out}${t_rb}${rst}"
            (( ${#flag_items} )) && t_line1+=" ${(j: :)flag_items}"
            [[ -n "$t_face" ]] && t_line1+=" ${t_face}"

            _gp_vislen "$t_line1"
            if (( REPLY > cols )); then
                t_face=""
                (( _GP_ASCII )) && t_conn='-' || t_conn='─'
                t_join="${out}${t_rb}${t_conn}${t_lb}${rst}"
                t_segs=()
                [[ -n "$identity" ]] && t_segs+=("${identity}")
                t_segs+=("${ter}%1~${rst}")
                [[ -n "$_GP_GIT_RAW" ]] && t_segs+=("${_GP_GIT_RAW}")
                [[ -n "$t_env_str" ]] && t_segs+=("${t_env_str}")
                t_line1=""
                for t_seg in "${t_segs[@]}"; do
                    t_line1+="${t_line1:+${t_join}}${t_seg}"
                done
                t_line1="${out}${t_tl}${t_lb}${rst}${t_line1}${out}${t_rb}${rst}"
                (( ${#flag_items} )) && t_line1+=" ${(j: :)flag_items}"
            fi

            _GP_LEFT="${nl}${t_line1}"
            _GP_LEFT+=$'\n'"${out}${t_bl}${rst}${vi_tag}${symbol} "
            ;;
    esac

    # track actual rendered multiline state so transient mode stays in sync even on custom defaults
    _GP_IS_MULTILINE=0
    [[ "$_GP_LEFT" == *$'\n'* ]] && _GP_IS_MULTILINE=1

    # tiered narrow-terminal rprompt degradation: drop banter -> time -> timer -> exit
    if (( ! custom_right_used )); then
        local -i lw=0 rw=0
        _gp_vislen "$_GP_LEFT"
        lw=$REPLY

        local -a rp_full=() rp_nobanter=() rp_notime=() rp_exitonly=()
        if [[ -n "$exit_tok" ]]; then
            rp_full+=("$exit_tok"); rp_nobanter+=("$exit_tok")
            rp_notime+=("$exit_tok"); rp_exitonly+=("$exit_tok")
        fi
        if (( ! banter_in_bubble )) && [[ -n "$banter_tok" ]]; then
            rp_full+=("$banter_tok")
        fi
        if [[ -n "$timer_tok" ]]; then
            rp_full+=("$timer_tok"); rp_nobanter+=("$timer_tok")
            rp_notime+=("$timer_tok")
        fi
        if [[ -n "$time_tok" ]]; then
            rp_full+=("$time_tok"); rp_nobanter+=("$time_tok")
        fi

        _GP_RIGHT=""
        if (( ${#rp_full} > ${#rp_nobanter} )); then
            local cand="${(j: :)rp_full}"
            _gp_vislen "$cand"; rw=$REPLY
            (( lw + rw + 18 <= cols )) && _GP_RIGHT="$cand"
        fi
        if [[ -z "$_GP_RIGHT" ]] && (( ${#rp_nobanter} > ${#rp_notime} )); then
            local cand="${(j: :)rp_nobanter}"
            _gp_vislen "$cand"; rw=$REPLY
            (( lw + rw + 8 <= cols )) && _GP_RIGHT="$cand"
        fi
        if [[ -z "$_GP_RIGHT" ]] && (( ${#rp_notime} )); then
            local cand="${(j: :)rp_notime}"
            _gp_vislen "$cand"; rw=$REPLY
            (( lw + rw + 4 <= cols )) && _GP_RIGHT="$cand"
        fi
        if [[ -z "$_GP_RIGHT" ]] && (( ${#rp_exitonly} )); then
            local cand="${(j: :)rp_exitonly}"
            _gp_vislen "$cand"; rw=$REPLY
            (( lw + rw + 2 <= cols )) && _GP_RIGHT="$cand"
        fi
    fi

    # newlines inside rprompt wreck zle cursor math
    _GP_RIGHT="${_GP_RIGHT//$'\n'/ }"

    (( ! nosudo )) && _gp_sync_sudo "$style" "$acc_base" "$raw_sym"
    return 0
}
