# git v2 status and merge/rebase action detection (zero forks on rebase/merge checks)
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
