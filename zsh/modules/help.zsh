# cheatsheet: dots, shell shortcuts, and desktop controls
(( $+aliases[run-help] )) && unalias run-help

dots_help() {
    emulate -L zsh
    unsetopt xtrace
    local c_pri="%F{4}" c_sec="%F{6}" c_ter="%F{5}"
    local c_cmd="%F{2}" c_dim="%F{8}" c_rst="%f"

    print -P "${c_pri}󰄛 hyprland + quickshell + zsh cheat sheet${c_rst}"
    print -P "${c_dim}modular zsh + python controls. ansi-synced across light and dark mode.${c_rst}\n"

    local -a entries=(
        "HEADER:󰞷 zsh & terminal"
        "settings / config        | 13 prompt styles, presets, & shell configs"
        "prompt-edit/save/load    | custom builder ({stash}, {vi}, {git_short}/{git_raw})"
        "alt+s / alt+h / ctrl+x e | toggle sudo / run-help / edit line ('v' in vicmd)"
        "magic-space / up+down    | space expands !! !$ !* · history substring search"
        "confirm / safe-rm        | interactive [y]es/[n]o/[a]bort/[e]dit guard ('safe-push' too)"
        "mark / jump / marks      | quick folder bookmarks (fzf preview jump)"
        "scratch / wip / undo     | temp markdown note / quick wip commit / soft-reset last commit"
        "topcpu / topmem / recent | heaviest processes / newest modified files in directory"
        "bak <path>               | create timestamped backup copy (.bak.yyyymmdd_hhmmss)"
        "copyfile / copydir / diff| copy file, cwd, or git diff ('diffcopy') to wayland clipboard"
        "dots_help / cheatsheet   | display this cheat sheet ('help' uses run-help too)"
        "c <dir> / up / .. [arg]  | smart cd with auto-ls / jump up n levels, ancestor, or ..."
        "ls / l / la / ll / tree  | eza grid, long git table, recursive tree"
        "take <dir|url>           | mkdir & cd, or git clone (supports github.com/...)"
        "mkfile <path>            | create file & missing parent directories"
        "extract / ex <archive>   | unpack .tar.*, .zip, .7z, .rar, .zst automatically"
        "ports [filter] / serve   | listening sockets (ss) / quick local http server"
        "fif [query] / fe [dir]   | live ripgrep finder / fd file open (kitty image preview)"
        "ctrl+t / alt+c           | fd fuzzy jumper with kitty image / bat preview"
        "calc <expr>              | float & math evaluator (e.g. calc '5/2')"
        "why [code]               | decode last exit code cleanly"
        "sysup / nixup [msg]      | update flake, rebuild nixos, commit lockfile & push"
        "nix-diff [old] [new]     | diff packages across nixos system generations"
        "critic / banter          | unified developer check, live prompt banter & check-in"
        "yz / yazi / mc / nvim    | yazi cwd sync, micro, neovim"
        "cleanup [Nd|--settings]  | gc nix generations (none/-d or Nd, remembers default)"
        "zwc / unzwc              | compile .zwc bytecode cache / reset cache"
        "GAP:"
        "HEADER:󰏘 wallpaper, clipboard & theme"
        "wp / wp random [cat]     | fzf picker w/ kitty preview, or roll + reload theme"
        "wp preview / toggle      | inline kitty wallpaper thumb / toggle dark or light mode"
        "wp scheme [name] / wh    | change matugen scheme / random wallhaven pull"
        "wp gnome-sync            | sync ~/.wallpapers xml entries for gnome settings"
        "clip / clip snippet / ttl| fzf clipboard, labeled snippets, or auto-expire ttl"
        "pick / ocr / qr / dnd    | eyedropper, screen ocr/qr decode, or silence toasts"
        "GAP:"
        "HEADER:󰄲 cli & system scripts"
        "cli                      | interactive python control hub (hyprland & gnome)"
        "cli doctor [--fix]       | health check (shell/gnome, matugen, ptyxis, ansi, btop, zsh)"
        "cli theme / logs [n]     | palette blocks + kitty wallpaper thumb / tail shell logs"
        "cli shell [qs|bs|toggle] | switch between quickshell and brain_shell (hyprland)"
        "cli vol [status|sink|app]| pipewire volume, default devices & per-app stream routing"
        "cli reload / status      | reload active shell or gnome themes / print session status"
        "cli capture / wp [...]   | screenshot/recording popup / forward wp commands"
        "cli lock / stats / power | lock session, btop, or power controls (hyprland & gnome)"
        "pwr [ac|dgpu|fan]        | battery, profile/epp/turbo/thresholds, dgpu & fanctl"
        "net [qr] / wx / session  | network + wi-fi qr / open-meteo / lock, suspend, caffeine"
        "shot [ocr|qr] / fanctl   | screen capture + ocr/qr decode / thinkpad fan & ac policy"
        "nuke                     | interactive process sniper & auto-sudo kill"
        "GAP:"
        "HEADER:󰌌 hyprland hotkeys (binds.lua)"
        "win + t / q / f          | kitty terminal / close window / fullscreen"
        "win + space / shift+spc  | toggle float / float + pin sticky window"
        "win + d / e / s / c      | app launcher / files / dashboard / shell config"
        "win + v / w / z / n      | clipboard / wallpaper / quick notes / notifications"
        "win + a / m / b / esc    | audio popup / mixer / focus dnd / power menu"
        "win + alt + w/b/g/h/i    | wifi / bluetooth / vpn / hotspot / mic input"
        "win + i / j / k / l      | focus direction (win + shift + ijkl swaps window)"
        "win + end / x / shift+end| lock screen / exit uwsm session"
        "print / alt + f9         | screenshot studio / screen recorder"
        "ctrl + shift + esc       | system stats / btop"
    )

    local line cmd desc
    for line in "${entries[@]}"; do
        if [[ "$line" == "GAP:" ]]; then
            print ""
            continue
        fi

        if [[ "$line" == HEADER:* ]]; then
            print -P "${c_sec}${line#HEADER:}${c_rst}"
            continue
        fi

        cmd="${line%% | *}"
        desc="${line#* | }"

        if [[ "$cmd" == "win "* || "$cmd" == "print"* || "$cmd" == "ctrl "* ]]; then
            print -P "  ${c_ter}${(r:24:)cmd}${c_rst} ${c_dim}${desc}${c_rst}"
        else
            print -P "  ${c_cmd}${(r:24:)cmd}${c_rst} ${c_dim}${desc}${c_rst}"
        fi
    done

    print -P "\n${c_dim}type 'settings' to tweak prompt styles, critic, transient mode (exit+timer+time), or configs.${c_rst}"
}

help() {
    emulate -L zsh
    unsetopt xtrace
    local out=""
    if (( $# == 0 )); then
        dots_help
    elif (( $+commands[bat] )) && out=$("$@" --help 2>&1); then
        local color_opt="--color=auto"
        [[ -n "${NO_COLOR-}" || "${TERM-}" == dumb ]] && color_opt="--color=never"
        print -r -- "$out" | command bat --plain --language=help "$color_opt"
    else
        (( $+aliases[run-help] )) && unalias run-help
        autoload -Uz run-help 2>/dev/null || true
        if (( $+functions[run-help] )); then
            \run-help "$@"
        else
            man -- "$@"
        fi
    fi
}

alias dots-help="dots_help"
alias cheatsheet="dots_help"
