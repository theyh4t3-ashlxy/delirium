# nuke: process sniper with guardrails, graceful term->kill escalation, and working auto-sudo

# sanitize untrusted text (process args, comm, user targets) before printing to terminal
_nuke_clean() {
    emulate -L zsh
    unsetopt xtrace
    local s="$1"
    s="${s//[[:cntrl:]]/ }"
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

# escape all 14 posix ere metacharacters so literal searches like "node.js" or "." do not go nuclear
_nuke_escape_ere() {
    emulate -L zsh
    unsetopt xtrace
    local s="$1" out="" ch
    local -i i
    for (( i = 1; i <= ${#s}; i++ )); do
        ch="${s[$i]}"
        case "$ch" in
            \\|.|\[|\]|\^|\$|\(|\)|\*|\+|\?|\{|\}|\|) out+="\\${ch}" ;;
            *) out+="$ch" ;;
        esac
    done
    REPLY="$out"
    return 0
}

# read kernel pid_max ceiling (blocks 32-bit signed pid_t wraparound like 4294967295 -> -1)
_nuke_pid_max() {
    emulate -L zsh
    unsetopt xtrace
    local val=""
    if [[ -r /proc/sys/kernel/pid_max ]]; then
        IFS= read -r val < /proc/sys/kernel/pid_max 2>/dev/null || val=""
    fi
    if [[ "$val" == <-> ]] && (( ${#val} <= 10 )) && (( 10#$val > 1 && 10#$val <= 4194304 )); then
        REPLY=$(( 10#$val ))
    else
        # linux 64-bit pid max ceiling; still way below signed 32-bit overflow
        REPLY=4194304
    fi
    return 0
}

# fetch process metadata: state, ppid, and immutable start token (for pid reuse detection)
# writes state, ppid, start token, and kthread flag into caller locals
_nuke_probe() {
    emulate -L zsh
    unsetopt xtrace
    local p="$1"
    _NUKE_STAT=""
    _NUKE_PPID=""
    _NUKE_START=""
    _NUKE_KTHREAD=0

    if [[ -r "/proc/${p}/stat" ]]; then
        local raw=""
        IFS= read -r raw < "/proc/${p}/stat" 2>/dev/null || raw=""
        if [[ -n "$raw" && "$raw" == *')'* ]]; then
            # split after last ')' because comm can contain spaces and literal parens
            local after="${raw##*\)}"
            local -a f=( ${=after} )
            if (( ${#f} >= 20 )); then
                _NUKE_STAT="${f[1]}"
                _NUKE_PPID="${f[2]}"
                _NUKE_START="${f[20]}"
                if (( p == 2 )) || [[ "$_NUKE_PPID" == 2 ]]; then
                    _NUKE_KTHREAD=1
                fi
                return 0
            fi
        fi
    fi

    # portable fallback for macos, bsd, or restricted /proc
    local line=""
    line=$(LC_ALL=C command ps -o ppid=,stat=,lstart= -p "$p" 2>/dev/null) || return 1
    [[ -n "${line//[[:space:]]/}" ]] || return 1
    local -a parts=( ${=line} )
    (( ${#parts} >= 2 )) || return 1
    _NUKE_PPID="${parts[1]}"
    _NUKE_STAT="${parts[2]}"
    _NUKE_START="${parts[3,-1]}"
    return 0
}

# classify whether a pid is alive and signalable: returns "ok", "eperm", or "esrch" in reply
_nuke_check_pid() {
    emulate -L zsh
    unsetopt xtrace
    local p="$1" err=""

    if builtin kill -0 -- "$p" 2>/dev/null; then
        REPLY="ok"
        return 0
    fi

    # kill -0 fails for both esrch and eperm, which is how the original script made auto-sudo dead code
    err=$(LC_ALL=C builtin kill -0 -- "$p" 2>&1)
    if [[ "${(L)err}" == *(not permitted|permission denied)* ]]; then
        REPLY="eperm"
    elif [[ -d "/proc/${p}" ]] || command ps -p "$p" >/dev/null 2>&1; then
        REPLY="eperm"
    else
        REPLY="esrch"
    fi
    return 0
}

# verify pid still belongs to the exact process we selected (stops pid reuse kills)
_nuke_same_proc() {
    emulate -L zsh
    unsetopt xtrace
    local p="$1" expected_start="$2"
    [[ -z "$expected_start" ]] && return 0

    local _NUKE_STAT _NUKE_PPID _NUKE_START
    local -i _NUKE_KTHREAD
    _nuke_probe "$p" || return 1
    [[ "$_NUKE_START" == "$expected_start" ]]
}

_nuke_sleep_short() {
    emulate -L zsh
    unsetopt xtrace
    if (( $+builtins[zselect] )); then
        zselect -t 10 2>/dev/null && return 0
    fi
    command sleep 0.1 2>/dev/null || command sleep 1
    return 0
}

nuke() {
    emulate -L zsh
    unsetopt xtrace
    setopt extended_glob

    zmodload -i zsh/system 2>/dev/null || true
    zmodload -i zsh/zselect 2>/dev/null || true

    # color and icon handling (respects no_color, dumb terms, pipes, and linux vt)
    local c_red="" c_grn="" c_ylw="" c_dim="" c_rst=""
    if [[ -z "${NO_COLOR-}" && -t 1 && "${TERM-}" != dumb ]]; then
        c_red=$'\x1b[31m'
        c_grn=$'\x1b[32m'
        c_ylw=$'\x1b[33m'
        c_dim=$'\x1b[90m'
        c_rst=$'\x1b[0m'
    fi

    local ico_kill='󰅚' ico_warn='󰀦' ico_ok='󰄲' sym_prompt='❯'
    local ascii_mode="${(L)PROMPT_ASCII:-auto}"
    if [[ "$ascii_mode" == (true|1|yes|on) ]] ||
       [[ "$ascii_mode" == auto && "${TERM-}" == (linux|dumb|vt100|vt220|cons25) ]]; then
        ico_kill='[x]'
        ico_warn='[!]'
        ico_ok='[ok]'
        sym_prompt='>'
    fi

    local -i interactive=0 hard=0 auto_yes=0 dry_run=0 exact=0 use_regex=0
    local custom_sig=""
    local -a raw_targets=()

    while (( $# > 0 )); do
        case "$1" in
            -h|--help)
                print -r -- "usage: nuke [options] [pid | pattern ...]"
                print -r -- "  -i, --interactive    pick processes with fzf (optional initial query)"
                print -r -- "  -9, --hard           send SIGKILL immediately (default: TERM then KILL)"
                print -r -- "  -s, --signal <sig>   send a specific signal without escalating"
                print -r -- "  -x, --exact          match exact process name instead of full command line"
                print -r -- "  -r, --regex          treat patterns as extended regex instead of literal text"
                print -r -- "  -y, --yes, --force   skip confirmation prompt"
                print -r -- "  -n, --dry-run        show matched processes without killing anything"
                print -r -- "  --                   end of options"
                return 0
                ;;
            -i|--interactive)    interactive=1; shift ;;
            -9|--hard)           hard=1; custom_sig=""; shift ;;
            -x|--exact)          exact=1; shift ;;
            -r|--regex)          use_regex=1; shift ;;
            -y|--yes|-f|--force) auto_yes=1; shift ;;
            -n|--dry-run)        dry_run=1; shift ;;
            -s|--signal)
                if (( $# < 2 )) || [[ -z "$2" ]]; then
                    print -r -u2 -- "${c_red}${ico_kill} missing signal name after $1${c_rst}"
                    return 2
                fi
                custom_sig="${(U)2#SIG}"
                custom_sig="${custom_sig#-}"
                hard=0
                shift 2
                ;;
            --)
                shift
                raw_targets+=( "$@" )
                break
                ;;
            -*)
                print -r -u2 -- "${c_red}${ico_kill} unknown option: $1 (use -- to match patterns starting with -)${c_rst}"
                return 2
                ;;
            *)
                raw_targets+=( "$1" )
                shift
                ;;
        esac
    done

    # validate explicit signal name against zsh's portable signals array (reject pseudo-signals)
    if [[ -n "$custom_sig" ]]; then
        if [[ "$custom_sig" == <-> ]]; then
            if (( ${#custom_sig} > 4 )); then
                print -r -u2 -- "${c_red}${ico_kill} invalid signal number: ${custom_sig}${c_rst}"
                return 2
            fi
            local -i snum=$(( 10#$custom_sig ))
            if (( snum < 1 || snum >= ${#signals} )); then
                print -r -u2 -- "${c_red}${ico_kill} invalid signal number: ${custom_sig}${c_rst}"
                return 2
            fi
            custom_sig="${signals[$(( snum + 1 ))]}"
        fi
        if [[ "$custom_sig" == (EXIT|ZERR|DEBUG) ]] || (( ${signals[(Ie)$custom_sig]} <= 1 )); then
            print -r -u2 -- "${c_red}${ico_kill} unknown signal: ${custom_sig}${c_rst}"
            return 2
        fi
    fi

    local REPLY
    _nuke_pid_max
    local -i pid_max=$REPLY

    # build ancestor protection map (this subshell, current shell, tmux/terminal/sshd, up to pid 1)
    local -A protected=()
    local -i cur=${sysparams[pid]:-$$} hops=0
    protected[1]=1
    protected[$$]=1
    local _NUKE_STAT _NUKE_PPID _NUKE_START
    local -i _NUKE_KTHREAD
    while (( cur > 1 && ++hops <= 64 )); do
        protected[$cur]=1
        _nuke_probe "$cur" || break
        [[ "$_NUKE_PPID" == <-> ]] || break
        local -i next_p=$(( 10#$_NUKE_PPID ))
        (( next_p == cur || next_p < 1 )) && break
        cur=$next_p
    done

    local -aU pids=()
    local -i skip_single_confirm=0

    if (( interactive || ${#raw_targets} == 0 )); then
        skip_single_confirm=1
        if ! (( $+commands[fzf] )); then
            print -r -u2 -- "usage: nuke [options] <pattern | pid ...> (install fzf for interactive mode)"
            return 1
        fi
        if [[ ! -t 0 || ! -t 1 ]]; then
            print -r -u2 -- "${c_red}${ico_kill} interactive mode requires a tty${c_rst}"
            return 1
        fi

        local fzf_query=""
        if (( ${#raw_targets} > 0 )); then
            fzf_query="${(j: :)raw_targets}"
        fi

        # grab sorted process list without header (gnu --sort first, bsd/macos -r fallback)
        local ps_raw=""
        ps_raw=$(LC_ALL=C command ps -eo pid=,ppid=,user:16=,stat=,%cpu=,%mem=,comm=,args= --sort=-%cpu 2>/dev/null) ||
            ps_raw=$(LC_ALL=C command ps -axo pid=,ppid=,user=,stat=,%cpu=,%mem=,comm=,args= -r 2>/dev/null) || {
                print -r -u2 -- "${c_red}${ico_kill} failed to list processes${c_rst}"
                return 1
            }

        # filter out pid 1, kernel threads, and our own ancestor chain before feeding fzf
        local -a filtered_lines=()
        local pline p1 p2
        local -a pcols
        for pline in "${(@f)ps_raw}"; do
            [[ -n "${pline//[[:space:]]/}" ]] || continue
            pcols=( ${=pline} )
            p1="${pcols[1]-}"
            p2="${pcols[2]-}"
            [[ "$p1" == <-> ]] || continue
            (( ${+protected[$p1]} )) && continue
            (( p1 == 2 )) && continue
            [[ "$p2" == 2 ]] && continue
            _nuke_clean "$pline"
            filtered_lines+=( "$REPLY" )
        done

        if (( ${#filtered_lines} == 0 )); then
            print -r -- "${c_ylw}${ico_warn} no selectable processes found${c_rst}"
            return 0
        fi

        local selected=""
        local -a fzf_args=(
            -m
            --header="[${ico_kill} nuke process | tab: multi-select, enter: kill, esc: abort]"
            --header-first
            --prompt="nuke ${sym_prompt} "
            --preview='ps -ww -o pid,ppid,user,stat,%cpu,%mem,etime,args -p {1} 2>/dev/null || printf "%s\n" {7..}'
            --preview-window=down:4:wrap
            --reverse
            --height=50%
        )
        [[ -n "$fzf_query" ]] && fzf_args+=( --query="$fzf_query" )

        selected=$(print -rl -- "${filtered_lines[@]}" | command fzf "${fzf_args[@]}")
        local -i fzf_rc=$?
        (( fzf_rc == 130 || fzf_rc == 1 )) && return 0
        (( fzf_rc != 0 )) && return $fzf_rc
        [[ -z "$selected" ]] && return 0

        local sline spid
        for sline in "${(@f)selected}"; do
            pcols=( ${=sline} )
            spid="${pcols[1]-}"
            [[ "$spid" == <-> ]] && pids+=( $(( 10#$spid )) )
        done
    else
        skip_single_confirm=1
        local t pat pmatch
        local -a found=()
        for t in "${raw_targets[@]}"; do
            if [[ -z "$t" ]]; then
                print -r -u2 -- "${c_red}${ico_kill} refusing empty target${c_rst}"
                return 2
            fi

            if [[ "$t" == <-> ]]; then
                # guard length before int cast to block 64-bit and 32-bit signed pid_t wraparound
                if (( ${#t} > 10 )); then
                    print -r -u2 -- "${c_red}${ico_kill} invalid pid (out of range): ${t}${c_rst}"
                    return 2
                fi
                local -i pnum=$(( 10#$t ))
                if (( pnum <= 1 || pnum > pid_max )); then
                    print -r -u2 -- "${c_red}${ico_kill} refusing unsafe pid: ${t} (valid range: 2..${pid_max})${c_rst}"
                    return 2
                fi
                if (( ${+protected[$pnum]} )); then
                    print -r -u2 -- "${c_red}${ico_kill} refusing to kill protected shell/ancestor pid ${pnum}${c_rst}"
                    return 2
                fi
                pids+=( "$pnum" )
            else
                skip_single_confirm=0
                if ! (( $+commands[pgrep] )); then
                    print -r -u2 -- "${c_red}${ico_kill} pgrep is required for pattern matching${c_rst}"
                    return 1
                fi

                if (( use_regex )); then
                    pat="$t"
                else
                    _nuke_escape_ere "$t"
                    pat="$REPLY"
                fi

                local -a pgrep_flags=()
                if (( exact )); then
                    pgrep_flags+=( -x )
                else
                    pgrep_flags+=( -f )
                fi

                local pg_out=""
                pg_out=$(command pgrep "${pgrep_flags[@]}" -- "$pat" 2>/dev/null)
                local -i pg_rc=$?
                if (( pg_rc > 1 )); then
                    _nuke_clean "$t"
                    print -r -u2 -- "${c_red}${ico_kill} invalid pattern: '${REPLY}'${c_rst}"
                    return 2
                fi

                found=( ${(f)pg_out} )
                found=( ${found:#} )
                local -i kept=0
                for pmatch in "${found[@]}"; do
                    [[ "$pmatch" == <-> ]] || continue
                    (( ${#pmatch} > 10 )) && continue
                    local -i mp=$(( 10#$pmatch ))
                    (( mp <= 1 || mp > pid_max )) && continue
                    (( ${+protected[$mp]} )) && continue
                    _nuke_probe "$mp" || continue
                    (( _NUKE_KTHREAD )) && continue
                    pids+=( "$mp" )
                    (( ++kept ))
                done

                if (( kept == 0 )); then
                    _nuke_clean "$t"
                    print -r -- "${c_ylw}${ico_warn} no killable processes found matching '${REPLY}'${c_rst}"
                fi
            fi
        done

        if (( ${#pids} == 0 )); then
            return 1
        fi
    fi

    (( ${#pids} == 0 )) && return 0

    # snapshot start timestamps and inspect live process state before showing confirmation
    local -A snap_start=() snap_state=() snap_ppid=() snap_perm=()
    local -a live_pids=()
    local p desc

    for p in "${pids[@]}"; do
        _nuke_check_pid "$p"
        if [[ "$REPLY" == esrch ]]; then
            print -r -- "  ${c_ylw}${ico_warn} pid ${p} does not exist${c_rst}"
            continue
        fi
        snap_perm[$p]="$REPLY"

        if _nuke_probe "$p"; then
            if (( _NUKE_KTHREAD )); then
                print -r -- "  ${c_ylw}${ico_warn} skipping kernel thread pid ${p} (cannot be killed)${c_rst}"
                continue
            fi
            snap_start[$p]="$_NUKE_START"
            snap_state[$p]="$_NUKE_STAT"
            snap_ppid[$p]="$_NUKE_PPID"
        fi
        live_pids+=( "$p" )
    done

    if (( ${#live_pids} == 0 )); then
        return 1
    fi

    local action_label="TERM -> KILL"
    (( hard )) && action_label="SIGKILL"
    [[ -n "$custom_sig" ]] && action_label="SIG${custom_sig}"
    (( dry_run )) && action_label="DRY-RUN (${action_label})"

    print -r -- "${c_red}${ico_kill} targeting ${#live_pids} process(es) [${action_label}]:${c_rst}"
    for p in "${live_pids[@]}"; do
        desc=$(LC_ALL=C command ps -ww -o user=,%cpu=,%mem=,stat=,args= -p "$p" 2>/dev/null)
        if [[ -n "$desc" ]]; then
            _nuke_clean "$desc"
            desc="$REPLY"
            (( ${#desc} > 110 )) && desc="${desc[1,107]}..."
        else
            desc="(hidden by hidepid or exited)"
        fi
        local perm_tag=""
        [[ "${snap_perm[$p]}" == eperm ]] && perm_tag=" ${c_ylw}[needs root]${c_rst}"
        local st_tag=""
        [[ "${snap_state[$p]-}" == Z* ]] && st_tag=" ${c_ylw}[zombie, ppid ${snap_ppid[$p]-?}]${c_rst}"
        [[ "${snap_state[$p]-}" == D* ]] && st_tag=" ${c_ylw}[uninterruptible I/O]${c_rst}"
        print -r -- "  ${c_dim}${p}${c_rst}  ${desc}${perm_tag}${st_tag}"
    done

    (( dry_run )) && return 0

    # confirm pattern matches, multi-pid kills, and root kills unless -y was passed
    local -i need_confirm=1
    if (( auto_yes )); then
        need_confirm=0
    elif (( skip_single_confirm && ${#live_pids} == 1 )) && [[ "${snap_perm[${live_pids[1]}]}" == ok ]]; then
        need_confirm=0
    fi

    if (( need_confirm )); then
        if [[ ! -t 0 ]]; then
            print -r -u2 -- "${c_red}${ico_kill} non-interactive stdin; pass -y/--yes to confirm${c_rst}"
            return 1
        fi
        local ans=""
        printf 'proceed? [y/N] '
        IFS= read -r ans || { print -r -- ""; return 1; }
        if [[ "${(L)ans}" != (y|yes) ]]; then
            print -r -- "${c_ylw}${ico_warn} aborted${c_rst}"
            return 0
        fi
    fi

    # pick privilege elevator if non-root (supports sudo and doas)
    local priv=""
    if (( EUID != 0 )); then
        if (( $+commands[sudo] )); then
            priv="sudo"
        elif (( $+commands[doas] )); then
            priv="doas"
        fi
    fi

    local first_sig="TERM"
    (( hard )) && first_sig="KILL"
    [[ -n "$custom_sig" ]] && first_sig="$custom_sig"

    local -a survivors=()
    local -a need_priv=()
    local -i had_failure=0 priv_failed=0

    for p in "${live_pids[@]}"; do
        if [[ "${snap_state[$p]-}" == Z* ]]; then
            print -r -- "  ${c_ylw}${ico_warn} pid ${p} is already a zombie; kill or reap its parent (ppid ${snap_ppid[$p]-?})${c_rst}"
            continue
        fi
        if ! _nuke_same_proc "$p" "${snap_start[$p]-}"; then
            print -r -- "  ${c_ylw}${ico_warn} pid ${p} exited or was reused; skipping${c_rst}"
            continue
        fi
        if [[ "${snap_perm[$p]}" == eperm ]]; then
            need_priv+=( "$p" )
            continue
        fi
        if builtin kill -s "$first_sig" -- "$p" 2>/dev/null; then
            survivors+=( "$p" )
        else
            _nuke_check_pid "$p"
            if [[ "$REPLY" == esrch ]]; then
                print -r -- "  ${c_ylw}${ico_warn} pid ${p} already exited${c_rst}"
            else
                need_priv+=( "$p" )
            fi
        fi
    done

    if (( ${#need_priv} > 0 )); then
        if [[ -z "$priv" ]]; then
            print -r -u2 -- "  ${c_red}${ico_kill} permission denied for pid(s): ${need_priv[*]} (no sudo/doas found)${c_rst}"
            had_failure=1
            priv_failed=1
        else
            # re-verify start timestamps right before elevating
            local -a verified_priv=()
            for p in "${need_priv[@]}"; do
                if _nuke_same_proc "$p" "${snap_start[$p]-}"; then
                    verified_priv+=( "$p" )
                else
                    print -r -- "  ${c_ylw}${ico_warn} pid ${p} exited or was reused before ${priv}; skipping${c_rst}"
                fi
            done

            if (( ${#verified_priv} > 0 )); then
                print -r -- "  ${c_ylw}${ico_warn} escalating ${#verified_priv} pid(s) via ${priv} (SIG${first_sig})...${c_rst}"
                command "$priv" kill -s "$first_sig" -- "${verified_priv[@]}"
                local -i priv_rc=$?
                if (( priv_rc == 130 )); then
                    print -r -- "${c_ylw}${ico_warn} aborted during ${priv}${c_rst}"
                    return 130
                fi
                if (( priv_rc != 0 )); then
                    # distinguish sudo auth failure from a single pid exiting mid-batch
                    local -i any_gone=0
                    for p in "${verified_priv[@]}"; do
                        _nuke_check_pid "$p"
                        [[ "$REPLY" == esrch ]] && any_gone=1
                    done
                    if (( ! any_gone )); then
                        priv_failed=1
                        had_failure=1
                    fi
                fi
                if (( priv_failed )); then
                    print -r -u2 -- "  ${c_red}${ico_kill} ${priv} failed for pid(s): ${verified_priv[*]}${c_rst}"
                else
                    survivors+=( "${verified_priv[@]}" )
                fi
            fi
        fi
    fi

    # if caller requested a custom non-kill signal, report delivery and stop here
    if [[ -n "$custom_sig" && "$custom_sig" != KILL ]]; then
        for p in "${survivors[@]}"; do
            print -r -- "  ${c_grn}${ico_ok} sent SIG${custom_sig} to pid ${p}${c_rst}"
        done
        return $had_failure
    fi

    # wait briefly for graceful sigterm exit before escalating stragglers to sigkill
    local -a still_alive=()
    if [[ "$first_sig" == TERM ]] && (( ${#survivors} > 0 )); then
        local -i tick
        for (( tick = 1; tick <= 15; tick++ )); do
            still_alive=()
            for p in "${survivors[@]}"; do
                _nuke_check_pid "$p"
                if [[ "$REPLY" != esrch ]] && _nuke_same_proc "$p" "${snap_start[$p]-}"; then
                    # zombies are already dead processes waiting on parent waitpid
                    _nuke_probe "$p" 2>/dev/null
                    [[ "${_NUKE_STAT-}" == Z* ]] || still_alive+=( "$p" )
                fi
            done
            (( ${#still_alive} == 0 )) && break
            _nuke_sleep_short
        done

        # report everyone who exited cleanly on sigterm
        local -A alive_map=()
        for p in "${still_alive[@]}"; do alive_map[$p]=1; done
        for p in "${survivors[@]}"; do
            if (( ! ${+alive_map[$p]} )); then
                print -r -- "  ${c_grn}${ico_ok} terminated pid ${p} (SIGTERM)${c_rst}"
            fi
        done

        # escalate stubborn stragglers to sigkill
        if (( ${#still_alive} > 0 )); then
            local -a kill_priv=()
            for p in "${still_alive[@]}"; do
                _nuke_same_proc "$p" "${snap_start[$p]-}" || continue
                if builtin kill -s KILL -- "$p" 2>/dev/null; then
                    :
                else
                    _nuke_check_pid "$p"
                    [[ "$REPLY" == eperm ]] && kill_priv+=( "$p" )
                fi
            done
            if (( ${#kill_priv} > 0 && ! priv_failed )) && [[ -n "$priv" ]]; then
                print -r -- "  ${c_ylw}${ico_warn} escalating ${#kill_priv} straggler(s) via ${priv} (SIGKILL)...${c_rst}"
                command "$priv" kill -s KILL -- "${kill_priv[@]}" || true
            fi
            _nuke_sleep_short
            survivors=( "${still_alive[@]}" )
        else
            return $had_failure
        fi
    elif (( ${#survivors} > 0 )); then
        _nuke_sleep_short
    fi

    # final ground-truth verification per pid (never blindly trust batch kill exit code)
    for p in "${survivors[@]}"; do
        _nuke_check_pid "$p"
        if [[ "$REPLY" == esrch ]] || ! _nuke_same_proc "$p" "${snap_start[$p]-}"; then
            print -r -- "  ${c_grn}${ico_ok} killed pid ${p} (SIGKILL)${c_rst}"
        else
            _nuke_probe "$p" 2>/dev/null
            if [[ "${_NUKE_STAT-}" == Z* ]]; then
                print -r -- "  ${c_ylw}${ico_warn} pid ${p} died into zombie state (waiting on ppid ${_NUKE_PPID-?})${c_rst}"
            elif [[ "${_NUKE_STAT-}" == D* ]]; then
                print -r -- "  ${c_ylw}${ico_warn} pid ${p} is stuck in uninterruptible sleep (D state); SIGKILL is queued${c_rst}"
                had_failure=1
            else
                print -r -- "  ${c_red}${ico_kill} failed to kill pid ${p}${c_rst}"
                had_failure=1
            fi
        fi
    done

    return $had_failure
}
