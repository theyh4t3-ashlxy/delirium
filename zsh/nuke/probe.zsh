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
        zselect -t 10 2>/dev/null
        local -i rc=$?
        (( rc == 0 || rc == 1 )) && return 0
    fi
    command sleep 0.1 2>/dev/null || command sleep 1
    return 0
}
