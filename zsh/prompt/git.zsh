# git v2 status, stash count, and merge/rebase/bisect detection
# resolve gitdir and commondir in pure zsh (zero forks outside git repos)
_gp_git_dirs() {
    emulate -L zsh
    unsetopt xtrace
    reply=("" "")

    local gdir="" gcommon="" d="" gline="" cline="" ceil="${GIT_CEILING_DIRECTORIES-}"
    local -a roots=()
    local root

    if [[ -n "${GIT_DIR-}" ]]; then
        gdir="$GIT_DIR"
        [[ "$gdir" != /* && -n "${PWD-}" ]] && gdir="${PWD%/}/${gdir}"
    else
        [[ -n "${PWD-}" ]] && roots+=("$PWD")
        local phys="${PWD:A}"
        [[ -n "$phys" && "$phys" != "${PWD-}" ]] && roots+=("$phys")

        for root in "${roots[@]}"; do
            d="$root"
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
                [[ -n "$ceil" && ":$ceil:" == *":$d:"* ]] && break
                d="${d:h}"
            done
            [[ -n "$gdir" ]] && break
        done
    fi

    [[ -n "$gdir" && -d "$gdir" ]] || return 0

    gcommon="$gdir"
    if [[ -f "$gdir/commondir" && -r "$gdir/commondir" ]]; then
        IFS= read -r cline < "$gdir/commondir" 2>/dev/null || cline=""
        cline="${cline%$'\r'}"
        if [[ -n "$cline" ]]; then
            [[ "$cline" != /* ]] && cline="${gdir%/}/${cline}"
            [[ -d "$cline" ]] && gcommon="$cline"
        fi
    fi

    reply=("$gdir" "$gcommon")
    return 0
}

# read mid-rebase, am, merge, cherry-pick, revert, or bisect state (zero forks)
_gp_git_action() {
    emulate -L zsh
    unsetopt xtrace
    REPLY=""

    local gdir="$1" step="" total=""
    if [[ -z "$gdir" ]]; then
        local -a reply
        _gp_git_dirs
        gdir="${reply[1]}"
    fi
    [[ -n "$gdir" && -d "$gdir" ]] || return 0

    if [[ -d "$gdir/rebase-merge" ]]; then
        if [[ -f "$gdir/rebase-merge/msgnum" && -r "$gdir/rebase-merge/msgnum" &&
              -f "$gdir/rebase-merge/end" && -r "$gdir/rebase-merge/end" ]]; then
            IFS= read -r step < "$gdir/rebase-merge/msgnum" 2>/dev/null || step=""
            IFS= read -r total < "$gdir/rebase-merge/end" 2>/dev/null || total=""
            step="${step%$'\r'}"
            total="${total%$'\r'}"
        fi
        if [[ "$step" == <-> && "$total" == <-> ]]; then
            REPLY="rebase ${step}/${total}"
        else
            REPLY="rebase"
        fi
    elif [[ -d "$gdir/rebase-apply" ]]; then
        if [[ -f "$gdir/rebase-apply/next" && -r "$gdir/rebase-apply/next" &&
              -f "$gdir/rebase-apply/last" && -r "$gdir/rebase-apply/last" ]]; then
            IFS= read -r step < "$gdir/rebase-apply/next" 2>/dev/null || step=""
            IFS= read -r total < "$gdir/rebase-apply/last" 2>/dev/null || total=""
            step="${step%$'\r'}"
            total="${total%$'\r'}"
        fi
        local kind="am/rebase"
        if [[ -f "$gdir/rebase-apply/rebasing" ]]; then
            kind="rebase"
        elif [[ -f "$gdir/rebase-apply/applying" ]]; then
            kind="am"
        fi
        if [[ "$step" == <-> && "$total" == <-> ]]; then
            REPLY="${kind} ${step}/${total}"
        else
            REPLY="$kind"
        fi
    elif [[ -f "$gdir/MERGE_HEAD" ]]; then
        REPLY="merge"
    elif [[ -f "$gdir/CHERRY_PICK_HEAD" ]]; then
        REPLY="cherry"
    elif [[ -f "$gdir/REVERT_HEAD" ]]; then
        REPLY="revert"
    elif [[ -f "$gdir/BISECT_LOG" ]]; then
        REPLY="bisect"
    fi
    return 0
}

# count stash entries in pure zsh from common gitdir reflog (zero forks)
_gp_git_stash() {
    emulate -L zsh
    unsetopt xtrace
    REPLY=0

    local gcommon="$1" sline=""
    local -i count=0
    [[ -n "$gcommon" && -d "$gcommon" ]] || return 0

    if [[ -f "$gcommon/logs/refs/stash" && -r "$gcommon/logs/refs/stash" ]]; then
        while IFS= read -r sline || [[ -n "$sline" ]]; do
            [[ -n "$sline" ]] && (( ++count ))
            (( count >= 999 )) && break
        done < "$gcommon/logs/refs/stash" 2>/dev/null
    elif [[ -f "$gcommon/refs/stash" ]]; then
        count=1
    fi
    REPLY=$count
    return 0
}

_gp_git() {
    emulate -L zsh
    unsetopt xtrace
    _GP_GIT=""
    _GP_GIT_RAW=""
    _GP_GIT_SHORT=""
    _GP_GIT_DETAILS=""
    _GP_GIT_DETAILS_PLAIN=""
    _GP_BRANCH=""
    _GP_ACTION=""
    _GP_DIRTY=0
    _GP_CONFLICT=0
    _GP_STAGED=0
    _GP_UNSTAGED=0
    _GP_UNTRACKED=0
    _GP_CONFLICTS=0
    _GP_AHEAD=0
    _GP_BEHIND=0
    _GP_STASH=0

    [[ "${(L)SHOW_GIT_PROMPT:-true}" == true ]] || return 0
    (( $+commands[git] )) || return 0

    # if cwd got unlinked out from under us, skip forking git
    [[ -n "${PWD-}" && -d "$PWD" && . -ef "$PWD" ]] || return 0

    local -a reply
    _gp_git_dirs
    local gdir="${reply[1]}" gcommon="${reply[2]}"
    # skip forking git entirely outside repos unless GIT_WORK_TREE forces one
    [[ -n "$gdir" || -n "${GIT_WORK_TREE-}" ]] || return 0

    local raw line xy branch="" oid="" tracking REPLY
    local -i staged=0 unstaged=0 untracked=0 conflicts=0 ahead=0 behind=0 stash=0
    local -a counts details pdetails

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

    if [[ -n "$gdir" ]]; then
        _gp_git_action "$gdir"
        _GP_ACTION="$REPLY"
        _gp_git_stash "$gcommon"
        stash=$REPLY
    fi

    if (( ${#counts} == 2 )); then
        [[ "${counts[1]}" == +<-> && "${counts[1]}" != '+0' ]] && ahead=$(( 10#${counts[1]#+} ))
        [[ "${counts[2]}" == -<-> && "${counts[2]}" != '-0' ]] && behind=$(( 10#${counts[2]#-} ))
    fi

    _GP_STAGED=$staged
    _GP_UNSTAGED=$unstaged
    _GP_UNTRACKED=$untracked
    _GP_CONFLICTS=$conflicts
    _GP_AHEAD=$ahead
    _GP_BEHIND=$behind
    _GP_STASH=$stash

    (( staged + unstaged + untracked + conflicts )) && _GP_DIRTY=1
    (( conflicts )) && _GP_CONFLICT=1

    local rst="$_GP_RST"
    local bang='!' up_sym='↑' dn_sym='↓' stash_ico='≡' git_ico=' ' dirty_mk='*'
    (( _GP_OPT_PBANG )) && bang='!!'
    if (( _GP_ASCII )); then
        up_sym='^'
        dn_sym='v'
        stash_ico='$'
        git_ico='git:'
    fi

    if (( staged )); then
        details+=("${_GP_OK}+${staged}${rst}")
        pdetails+=("+${staged}")
    fi
    if (( unstaged )); then
        details+=("${_GP_WRN}~${unstaged}${rst}")
        pdetails+=("~${unstaged}")
    fi
    if (( untracked )); then
        details+=("${_GP_OUT}?${untracked}${rst}")
        pdetails+=("?${untracked}")
    fi
    if (( conflicts )); then
        details+=("${_GP_ERR}${bang}${conflicts}${rst}")
        pdetails+=("${bang}${conflicts}")
    fi
    if (( stash )); then
        details+=("${_GP_TER}${stash_ico}${stash}${rst}")
        pdetails+=("${stash_ico}${stash}")
    fi
    if (( ahead )); then
        details+=("${_GP_PRI}${up_sym}${ahead}${rst}")
        pdetails+=("${up_sym}${ahead}")
    fi
    if (( behind )); then
        details+=("${_GP_SEC}${dn_sym}${behind}${rst}")
        pdetails+=("${dn_sym}${behind}")
    fi

    _GP_GIT_DETAILS="${(j: :)details}"
    _GP_GIT_DETAILS_PLAIN="${(j: :)pdetails}"

    local color="$_GP_TER"
    (( _GP_DIRTY )) && color="$_GP_WRN"
    (( _GP_CONFLICT || ${#_GP_ACTION} )) && color="$_GP_ERR"

    _GP_GIT_RAW="${color}${git_ico}${branch}${rst}"
    [[ -n "$_GP_ACTION" ]] && _GP_GIT_RAW+="${_GP_ERR}|${_GP_ACTION}${rst}"
    [[ -n "$_GP_GIT_DETAILS" ]] && _GP_GIT_RAW+=" ${_GP_GIT_DETAILS}"

    _GP_GIT=" ${_GP_OUT}(${_GP_GIT_RAW}${_GP_OUT})${rst}"

    _GP_GIT_SHORT="${color}${git_ico}${branch}${rst}"
    [[ -n "$_GP_ACTION" ]] && _GP_GIT_SHORT+="${_GP_ERR}|${_GP_ACTION}${rst}"
    if (( _GP_CONFLICT )); then
        _GP_GIT_SHORT+="${_GP_ERR}${bang}${rst}"
    elif (( _GP_DIRTY )); then
        _GP_GIT_SHORT+="${_GP_WRN}${dirty_mk}${rst}"
    fi
    return 0
}
