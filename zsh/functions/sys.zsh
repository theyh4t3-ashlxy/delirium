# system, network, nixos, math, confirmation, and git snapshot helpers

# quick float/math expression evaluator in terminal
_calc() {
    if [[ -z "$1" ]]; then
        print -P "%F{3}󰀦 usage: calc <expression>  (e.g. calc '5/2', calc 'sqrt(144)')%f"
        return 1
    fi
    local expr="$*"
    if (( $+commands[python3] )); then
        local out
        if out=$(python3 -c "import math, sys
from math import *
val = eval(sys.argv[1], {'__builtins__': {}}, {k: getattr(math, k) for k in dir(math) if not k.startswith('_')} | {'hex': hex, 'bin': bin, 'oct': oct, 'round': round, 'abs': abs, 'min': min, 'max': max})
if isinstance(val, float) and val.is_integer():
    print(int(val))
else:
    print(val)
" "$expr" 2>/dev/null); then
            print -Pn "%F{2}󰄲%f "
            print -r -- "$out"
            return 0
        fi
    fi
    zmodload -i zsh/mathfunc 2>/dev/null
    print -Pn "%F{2}󰄲%f "
    print -r -- $(( $expr ))
}
alias calc="noglob _calc"

# inspect listening TCP/UDP ports & processes
ports() {
    local filter="${1:-}"
    if (( $+commands[ss] )); then
        if [[ -n "$filter" ]]; then
            ss -tulnp 2>/dev/null | grep -iE "(Netid|$filter)"
        else
            ss -tulnp 2>/dev/null
        fi
    else
        print -P "%F{1}󰅚 'ss' utility unavailable%f"
        return 1
    fi
}

# quick local static web server
serve() {
    local port="${1:-8000}"
    print -P "%F{4}󰄛 serving $(pwd) at %Bhttp://127.0.0.1:${port}%b%f"
    python3 -m http.server "$port"
}

# nix search shortcut
nixs() {
    if [[ -z "$1" ]]; then
        print -P "%F{3}󰀦 usage: nixs <query>%f"
        return 1
    fi
    nix search nixpkgs "$@"
}

# ephemeral nix-shell environment
try() {
    if [[ -z "$1" ]]; then
        print -P "%F{3}󰀦 usage: try <package ...>%f"
        return 1
    fi
    print -P "%F{6}󰄛 entering ephemeral nix environment for: %F{2}$*%f"
    nix-shell -p "$@"
}
alias in="try"
alias fin="try"

# package removal reminder for declarative system
un() {
    print -P "%F{3}󰀦 NixOS packages are declarative! Remove the package from ~nix/configuration.nix and run 'rebuild'.%f"
}
alias fun="un"

# list nixos system generations
gens() {
    print -P "%F{6}󰋊 [nixos system generations]%f"
    nixos-rebuild list-generations
}
alias generations="gens"
alias snaps="gens"

# command confirmation guard ([y]es / [n]o / [a]bort / [e]dit)
confirm() {
    if (( $# == 0 )); then
        print -P "%F{5}󰄛 confirm%f - ask before running risky commands ([y]es / [n]o / [a]bort / [e]dit)"
        print -P "  usage: %F{6}confirm <command ...>%f"
        print -P "  also:  %F{6}safe-rm <paths...>%f  ·  %F{6}safe-push [args...]%f"
        return 0
    fi

    local -a cmd_args=("$@")
    local cmd_str="${(j: :)cmd_args}"

    while true; do
        print -Pn "%F{5}󰄛 confirm:%f "
        print -r -- "$cmd_str"
        print -Pn "  [%F{2}%By%f]es  [%F{3}%Bn%f]o  [%F{5}%Ba%f]bort  [%F{6}%Be%f]dit ❯ "

        local key=""
        IFS= read -r -k 1 -u 0 key
        print ""

        case "$key" in
            y|Y)
                if (( $#cmd_args == 1 )) && [[ "${cmd_args[1]}" == *[[:space:]\|\&\;\<\>\$\`]* ]]; then
                    eval "${cmd_args[1]}"
                else
                    "${cmd_args[@]}"
                fi
                return $?
                ;;
            n|N|$'\n'|$'\r')
                print -P "  %F{3}󰀦 skipped.%f"
                return 0
                ;;
            a|A|q|Q|$'\e')
                print -P "  %F{5}󰅚 aborted.%f"
                return 1
                ;;
            e|E)
                local edited="$cmd_str"
                if vared -p "  edit❯ " edited; then
                    [[ -z "$edited" ]] && return 0
                    cmd_str="$edited"
                    cmd_args=("$edited")
                fi
                ;;
            *)
                print -P "  %F{5}󰅚 press y, n, a, or e%f"
                ;;
        esac
    done
}

safe-rm() {
    (( $# > 0 )) || { print -P "%F{3}󰀦 usage: safe-rm <path...>%f"; return 1; }
    confirm rm -rf -- "$@"
}

safe-push() {
    confirm git push "$@"
}

topcpu() { ps -eo pid,comm,%cpu,%mem --sort=-%cpu | head -n "${1:-11}"; }
topmem() { ps -eo pid,comm,%mem,%cpu --sort=-%mem | head -n "${1:-11}"; }

undo() {
    if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        print -P "%F{5}󰅚 not inside a git repository%f"
        return 1
    fi
    local msg
    msg=$(git log -1 --oneline 2>/dev/null)
    print -Pn "%F{3}󰀦 soft-undoing commit:%f "
    print -r -- "$msg"
    git reset --soft HEAD~1
}

# stage all working-tree changes into a quick timestamped wip commit (pair with 'undo')
wip() {
    if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        print -P "%F{5}󰅚 not inside a git repository%f"
        return 1
    fi
    if git diff --quiet && git diff --cached --quiet && [[ -z "$(git ls-files --others --exclude-standard)" ]]; then
        print -P "%F{3}󰀦 working tree already clean%f"
        return 0
    fi
    local msg="${*:-wip snapshot $(date +%Y-%m-%d_%H:%M)}"
    git add -A && git commit -m "wip: ${msg}"
}

# copy git diff directly to wayland clipboard with compact line count
diffcopy() {
    if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        print -P "%F{5}󰅚 not inside a git repository%f"
        return 1
    fi
    (( $+commands[wl-copy] )) || { print -P "%F{5}󰅚 wl-copy not found%f"; return 1; }
    local diff_out
    diff_out=$(git diff "$@")
    if [[ -z "$diff_out" && $# -eq 0 ]]; then
        diff_out=$(git diff --staged)
    fi
    if [[ -z "$diff_out" ]]; then
        print -P "%F{3}󰀦 empty diff, nothing copied%f"
        return 0
    fi
    print -rn -- "$diff_out" | wl-copy
    local -i lines=${#${(f)diff_out}}
    print -P "%F{2}󰄲 copied diff (${lines} lines) -> clipboard%f"
}

# diff closures between previous and current nixos system generation (or two custom refs/paths)
nix-diff() {
    (( $+commands[nix] )) || { print -P "%F{5}󰅚 nix binary not found%f"; return 1; }
    local old_ref="${1:-}" new_ref="${2:-/run/current-system}"
    if [[ -z "$old_ref" ]]; then
        local -a profs=(/nix/var/nix/profiles/system-*-link(Nn))
        if (( ${#profs} < 2 )); then
            print -P "%F{3}󰀦 fewer than two system generations found to diff%f"
            return 1
        fi
        old_ref="${profs[-2]:A}"
    elif [[ "$old_ref" == <-> ]]; then
        old_ref="/nix/var/nix/profiles/system-${old_ref}-link"
    fi
    [[ "$new_ref" == <-> ]] && new_ref="/nix/var/nix/profiles/system-${new_ref}-link"
    nix store diff-closures "$old_ref" "$new_ref"
}
