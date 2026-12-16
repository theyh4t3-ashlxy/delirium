# custom template renderer and multi-style prompt builder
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
