# system, network, nixos, math, confirmation, and git snapshot helpers
zmodload -i zsh/datetime 2>/dev/null || true

# quick float/math expression evaluator in terminal
_calc() {
    emulate -L zsh
    unsetopt xtrace
    if [[ -z "${1:-}" ]]; then
        print -P "%F{3}󰀦 usage: calc <expression>  (e.g. calc '5/2', calc 'sqrt(144)')%f"
        return 1
    fi
    local expr="$*"
    if ! (( $+commands[python3] )); then
        print -P "%F{1}󰅚 python3 required for calc%f"
        return 1
    fi
    local out
    if out=$(python3 -c '
import ast, math, operator, sys

MAX_EXP = 1000
MAX_INT_BITS = 4096
BIN_OPS = {
    ast.Add: operator.add,
    ast.Sub: operator.sub,
    ast.Mult: operator.mul,
    ast.Div: operator.truediv,
    ast.FloorDiv: operator.floordiv,
    ast.Mod: operator.mod,
}
UNARY_OPS = {
    ast.UAdd: operator.pos,
    ast.USub: operator.neg,
}
CONSTS = {
    k: getattr(math, k)
    for k in dir(math)
    if not k.startswith("_")
    and isinstance(getattr(math, k), (int, float))
    and not isinstance(getattr(math, k), bool)
}
SAFE_MATH = (
    "sin", "cos", "tan", "asin", "acos", "atan", "atan2",
    "sinh", "cosh", "tanh", "asinh", "acosh", "atanh",
    "sqrt", "cbrt", "exp", "expm1", "log", "log1p", "log2", "log10",
    "ceil", "floor", "trunc", "fabs", "degrees", "radians",
    "hypot", "gcd", "lcm", "isqrt", "fmod", "remainder", "copysign",
    "erf", "erfc", "gamma", "lgamma", "isnan", "isinf", "isfinite",
)
FUNCS = {name: getattr(math, name) for name in SAFE_MATH if hasattr(math, name)}

def _check_num(v):
    if isinstance(v, bool) or not isinstance(v, (int, float)):
        raise ValueError("expected real number")
    return v

def _safe_pow(a, b):
    a, b = _check_num(a), _check_num(b)
    if not (abs(b) <= MAX_EXP):
        raise ValueError("exponent too large")
    if isinstance(a, int) and isinstance(b, int) and b > 0 and abs(a) > 1:
        if b * abs(a).bit_length() > MAX_INT_BITS:
            raise ValueError("result too large")
    return _check_num(a ** b)

def _safe_factorial(n):
    if isinstance(n, bool) or not isinstance(n, int) or n < 0 or n > MAX_EXP:
        raise ValueError("factorial argument out of range")
    return math.factorial(n)

def _safe_int_str(fn):
    def _wrap(n):
        if isinstance(n, bool) or not isinstance(n, int):
            raise ValueError("expected integer")
        return fn(n)
    return _wrap

FUNCS.update({
    "pow": _safe_pow,
    "factorial": _safe_factorial,
    "hex": _safe_int_str(hex),
    "bin": _safe_int_str(bin),
    "oct": _safe_int_str(oct),
    "round": round,
    "abs": abs,
    "min": min,
    "max": max,
})

def _eval(node):
    if isinstance(node, ast.Expression):
        return _eval(node.body)
    if isinstance(node, ast.Constant):
        return _check_num(node.value)
    if isinstance(node, ast.Name) and isinstance(node.ctx, ast.Load):
        if node.id in CONSTS:
            return CONSTS[node.id]
        raise ValueError(f"unknown name: {node.id}")
    if isinstance(node, ast.UnaryOp) and type(node.op) in UNARY_OPS:
        return UNARY_OPS[type(node.op)](_check_num(_eval(node.operand)))
    if isinstance(node, ast.BinOp):
        left = _check_num(_eval(node.left))
        right = _check_num(_eval(node.right))
        if isinstance(node.op, ast.Pow):
            return _safe_pow(left, right)
        op = BIN_OPS.get(type(node.op))
        if op is None:
            raise ValueError("operator not allowed")
        return _check_num(op(left, right))
    if isinstance(node, ast.Call) and isinstance(node.func, ast.Name) and not node.keywords:
        fn = FUNCS.get(node.func.id)
        if fn is None:
            raise ValueError(f"function not allowed: {node.func.id}")
        args = [_check_num(_eval(a)) for a in node.args]
        if node.func.id in ("min", "max") and not args:
            raise ValueError("expected at least one argument")
        return fn(*args)
    raise ValueError("unsupported expression")

try:
    tree = ast.parse(sys.argv[1], mode="eval")
    val = _eval(tree)
except (SyntaxError, ValueError, ZeroDivisionError, OverflowError, TypeError) as e:
    print(f"calc: {e}", file=sys.stderr)
    sys.exit(1)

if isinstance(val, float) and val.is_integer():
    print(int(val))
else:
    print(val)
' "$expr"); then
        print -Pn "%F{2}󰄲%f "
        print -r -- "$out"
        return 0
    fi
    return 1
}
alias calc="noglob _calc"

# inspect listening TCP/UDP ports & processes
ports() {
    emulate -L zsh
    unsetopt xtrace
    local filter="${1:-}"
    if (( $+commands[ss] )); then
        if [[ -n "$filter" ]]; then
            ss -tulnp 2>/dev/null | command grep -iE -- "(Netid|$filter)"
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
    emulate -L zsh
    unsetopt xtrace
    local port="${1:-8000}"
    if [[ "$port" != <-> ]] || (( 10#$port < 1 || 10#$port > 65535 )); then
        print -Pn "%F{1}󰅚 invalid port:%f "
        print -r -- "$port (expected 1-65535)"
        return 1
    fi
    print -Pn "%F{4}󰄛 serving "
    print -rn -- "$PWD"
    print -P " at %Bhttp://127.0.0.1:${port}%b%f"
    python3 -m http.server "$port" --bind 127.0.0.1
}

# nix search shortcut
nixs() {
    emulate -L zsh
    unsetopt xtrace
    if [[ -z "${1:-}" ]]; then
        print -P "%F{3}󰀦 usage: nixs <query>%f"
        return 1
    fi
    nix search nixpkgs "$@"
}

# ephemeral nix-shell environment
try() {
    emulate -L zsh
    unsetopt xtrace
    if [[ -z "${1:-}" ]]; then
        print -P "%F{3}󰀦 usage: try <package ...>%f"
        return 1
    fi
    print -Pn "%F{6}󰄛 entering ephemeral nix environment for: %F{2}"
    print -rn -- "$*"
    print -P "%f"
    nix-shell -p "$@"
}

# package removal reminder for declarative system
un() {
    print -P "%F{3}󰀦 nixos packages are declarative. remove the package from ~nix/configuration.nix and run 'rebuild'.%f"
}

# list nixos system generations
gens() {
    print -P "%F{6}󰋊 [nixos system generations]%f"
    nixos-rebuild list-generations
}

# command confirmation guard ([y]es / [n]o / [a]bort / [e]dit)
confirm() {
    emulate -L zsh
    unsetopt xtrace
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
        IFS= read -r -k 1 -u 0 key || { print ""; return 1; }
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
    emulate -L zsh
    unsetopt xtrace
    if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        print -P "%F{5}󰅚 not inside a git repository%f"
        return 1
    fi
    if ! git rev-parse --verify HEAD~1 >/dev/null 2>&1; then
        print -P "%F{3}󰀦 no parent commit to undo%f"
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
    emulate -L zsh
    unsetopt xtrace
    if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        print -P "%F{5}󰅚 not inside a git repository%f"
        return 1
    fi
    if git diff --quiet && git diff --cached --quiet && [[ -z "$(git ls-files --others --exclude-standard)" ]]; then
        print -P "%F{3}󰀦 working tree already clean%f"
        return 0
    fi
    local ts=""
    if (( $+EPOCHSECONDS )); then
        strftime -s ts '%Y-%m-%d_%H:%M' "$EPOCHSECONDS"
    else
        ts=$(command date +%Y-%m-%d_%H:%M)
    fi
    local msg="${*:-wip snapshot ${ts}}"
    git add -A && git commit -m "wip: ${msg}"
}

# copy git diff directly to clipboard with compact line count
diffcopy() {
    emulate -L zsh
    unsetopt xtrace
    if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        print -P "%F{5}󰅚 not inside a git repository%f"
        return 1
    fi
    if ! (( $+functions[copy] || $+commands[wl-copy] )); then
        print -P "%F{5}󰅚 no clipboard backend available%f"
        return 1
    fi
    local diff_out
    diff_out=$(git diff "$@")
    if [[ -z "$diff_out" && $# -eq 0 ]]; then
        diff_out=$(git diff --staged)
    fi
    if [[ -z "$diff_out" ]]; then
        print -P "%F{3}󰀦 empty diff, nothing copied%f"
        return 0
    fi
    if (( $+functions[copy] )); then
        print -rn -- "$diff_out" | copy || return $?
    else
        print -rn -- "$diff_out" | command wl-copy || return $?
    fi
    local -i lines=${#${(@f)diff_out}}
    print -P "%F{2}󰄲 copied diff (${lines} lines) -> clipboard%f"
}

# diff closures between previous and current nixos system generation (or two custom refs/paths)
nix-diff() {
    emulate -L zsh
    unsetopt xtrace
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
