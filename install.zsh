#!/usr/bin/env zsh
# Bootstrap and manage Quickshell dotfiles on NixOS without lighting anything on fire.
#
# Settings (persistent, in ~/.config/dotfiles-installer.conf; change with `--set KEY=VALUE`):
#   icons = auto | nerd | ascii     auto = Nerd Font glyphs unless TERM=linux/dumb or the locale isn't UTF-8
#   color = auto | never            auto = colour only on a terminal
# Precedence: --icons=/--ascii/--nerd  >  NO_NERD_FONT / NO_COLOR env  >  settings file  >  auto-detect.

REPO_URL="https://github.com/theyh4t3-ashlxy/delirium"

# This file is meant to be executed. Sourcing it would `exit` the caller's shell and leave
# ERR_EXIT/NO_UNSET enabled in it (DOTS_INSTALLER_ALLOW_SOURCE=1 exists purely for the test-suite).
if [[ "${ZSH_EVAL_CONTEXT:-}" == *:file* && -z "${DOTS_INSTALLER_ALLOW_SOURCE:-}" ]]; then
    builtin print -u2 -r -- "install.zsh must be executed (./install.zsh), not sourced."
    return 1
fi

# Nuke user aliases/functions first so someone's clever ~/.zshenv doesn't hijack basic commands.
unalias -m '*' 2>/dev/null || true
unalias -s -m '*' 2>/dev/null || true
unfunction -m '*' 2>/dev/null || true

show_clone_hint() {
    local reason="$1"
    builtin print -u2 -r -- "hold up, mr. robot — $reason"
    builtin print -u2 -r -- "this script symlinks live folders from disk; streaming it out of thin air leaves nothing to link to."
    builtin print -u2 -r -- ""
    builtin print -u2 -r -- "clone it into ~/.local/share/dotfiles and run it like a normal person:"
    builtin print -u2 -r -- "  mkdir -p ~/.local/share && git clone $REPO_URL ~/.local/share/dotfiles && ~/.local/share/dotfiles/install.zsh"
    builtin print -u2 -r -- ""
    builtin print -u2 -r -- "fresh nixos box without git yet? nix has your back:"
    builtin print -u2 -r -- "  nix-shell -p git --run 'mkdir -p ~/.local/share && git clone $REPO_URL ~/.local/share/dotfiles && ~/.local/share/dotfiles/install.zsh'"
}

# Check shinstdin before emulate resets the world; catches `curl | zsh` and `curl | /path/to/zsh`.
if [[ -o shinstdin ]]; then
    # Drain the rest of the piped script (capped so nobody trolls us with `yes | zsh`)
    # so curl finishes cleanly instead of vomiting "(23) Failure writing output".
    if (( $+commands[head] )); then
        command head -c 262144 >/dev/null 2>&1 || true
    fi
    builtin print -u2 -r -- ""
    show_clone_hint "you can't curl-pipe this into zsh!"
    exit 1
fi

emulate -R zsh
setopt ERR_EXIT NO_UNSET PIPE_FAIL EXTENDED_GLOB

if [[ -z "${HOME:-}" || ! -d "$HOME" ]]; then
    print -u2 -r -- "HOME is missing or not a directory. refusing to improvise."
    exit 1
fi

ORIG_PATH="${PATH:-}"
DOTS_DIR="${0:A:h}"
# The XDG spec says relative values must be ignored; a relative one would scatter files into $PWD.
CONFIG_DIR="${XDG_CONFIG_HOME:-}"; [[ "$CONFIG_DIR" == /* ]] || CONFIG_DIR="$HOME/.config"
CACHE_DIR="${XDG_CACHE_HOME:-}";   [[ "$CACHE_DIR" == /* ]]  || CACHE_DIR="$HOME/.cache"
DATA_DIR="${XDG_DATA_HOME:-}";     [[ "$DATA_DIR" == /* ]]   || DATA_DIR="$HOME/.local/share"
STATE_DIR="${XDG_STATE_HOME:-}";   [[ "$STATE_DIR" == /* ]]  || STATE_DIR="$HOME/.local/state"
WALLPAPER_DIR="$HOME/.wallpapers"
BACKUP_DIR="$CACHE_DIR/dotfiles-backups"
# separate from quickshell's own ~/.local/state/quickshell/settings.conf, which the QML reads
SETTINGS_FILE="$CONFIG_DIR/dotfiles-installer.conf"
TRUST_FILE="$DATA_DIR/dotfiles-installer/trusted-hosts"

# Catches `zsh -c "$(curl ...)"` or someone yeeting install.zsh straight into ~/.config.
if [[ ! -f "${0:A}" || "${DOTS_DIR:A}" == "${CONFIG_DIR:A}" ]] \
   || [[ ! -d "$DOTS_DIR/quickshell" && ! -d "$DOTS_DIR/gnome" && ! -d "$DOTS_DIR/zsh" && ! -f "$DOTS_DIR/flake.nix" ]]; then
    show_clone_hint "you have to run this directly from inside the cloned repo (not zsh -c or ~/.config)."
    exit 1
fi

# Keep ~/.local/bin usable during this run while preserving ORIG_PATH for doctor_check.
export PATH="$HOME/.local/bin:$ORIG_PATH"

DRY_RUN=false
FETCH_WP=false
APPLY_GNOME=false
OPT_HOST=""
OPT_ICONS=""          # set by --icons/--ascii/--nerd; beats the settings file
CFG_ICONS=auto
CFG_COLOR=auto
SETTINGS_WARN=""

# ── icons + colours ──────────────────────────────────────────────────────────
# Glyphs are written as UTF-8 byte escapes (not literal private-use characters) so editors,
# `git diff`, copy/paste and LLM tooling can't silently strip them. Codepoints were checked against
# Nerd Fonts v3.5 glyphnames.json. ICON[...] = nerd font glyph, or an ascii stand-in.
_read_setting_str() {
    local conf="$1" key="$2" fallback="$3"
    [[ -f "$conf" ]] || { print -r -- "$fallback"; return 0; }
    local line="" v=""
    while IFS= read -r line || [[ -n "$line" ]]; do
        (( ${#line} > 1024 )) && continue     # real settings lines are short; a huge one makes the globs below quadratic
        line="${line##[[:space:]]#}"
        [[ "$line" == (\#*|"") ]] && continue
        if [[ "$line" == ${key}[[:space:]]#=* ]]; then
            v="${line#*=}"
            v="${v##[[:space:]]#}"; v="${v%%[[:space:]]#}"
            v="${v#\"}"; v="${v%\"}"
            [[ -n "$v" ]] && { print -r -- "$v"; return 0; }
        fi
    done < "$conf"
    print -r -- "$fallback"
}

# Settings are parsed key by key and validated, never sourced: the file is data, not code.
_load_settings() {
    local v
    v="$(_read_setting_str "$SETTINGS_FILE" icons auto)"; v="${(L)v}"
    case "$v" in
        auto|nerd|ascii) CFG_ICONS="$v" ;;
        *) SETTINGS_WARN+="icons='$v' in $SETTINGS_FILE isn't auto|nerd|ascii; using auto."$'\n' ;;
    esac
    v="$(_read_setting_str "$SETTINGS_FILE" color auto)"; v="${(L)v}"
    case "$v" in
        auto|never) CFG_COLOR="$v" ;;
        *) SETTINGS_WARN+="color='$v' in $SETTINGS_FILE isn't auto|never; using auto."$'\n' ;;
    esac
}
_load_settings

typeset -gA ICON CO CE
_init_styling() {
    local nerd=true want_color=true k mode="$CFG_ICONS"
    [[ -n "${NO_NERD_FONT:-}" ]] && mode=ascii
    [[ -n "$OPT_ICONS" ]] && mode="$OPT_ICONS"
    case "$mode" in
        nerd)  nerd=true ;;       # forced: you know your terminal better than we do
        ascii) nerd=false ;;
        *)
            [[ "${TERM:-dumb}" == (linux|dumb) ]] && nerd=false
            case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
                *[Uu][Tt][Ff]-#8*) ;;
                *) nerd=false ;;
            esac
            ;;
    esac
    [[ -n "${NO_COLOR:-}" || "$CFG_COLOR" == never || "${TERM:-dumb}" == dumb ]] && want_color=false

    if [[ "$nerd" == "true" ]]; then
        ICON=(
            hdr        $'\xef\x8c\x93'   # U+F313 nf-linux-nixos
            info       $'\xf3\xb0\x8b\xbd'   # U+F02FD nf-md-information_outline
            ok         $'\xf3\xb0\x97\xa0'   # U+F05E0 nf-md-check_circle
            warn       $'\xf3\xb0\x80\xa6'   # U+F0026 nf-md-alert
            err        $'\xf3\xb0\x85\x99'   # U+F0159 nf-md-close_circle
            step       $'\xf3\xb0\x85\x82'   # U+F0142 nf-md-chevron_right
            ask        $'\xf3\xb0\x98\xa5'   # U+F0625 nf-md-help_circle_outline
            dry        $'\xf3\xb0\x82\x96'   # U+F0096 nf-md-flask_outline
            skip       $'\xf3\xb0\x8d\xb7'   # U+F0377 nf-md-minus_circle_outline
            nix        $'\xf3\xb0\x9c\x97'   # U+F0717 nf-md-snowflake
            m_custom   $'\xf3\xb1\x91\xb7'   # U+F1477 nf-md-wizard_hat
            m_all      $'\xf3\xb0\x93\xa6'   # U+F04E6 nf-md-sync
            m_links    $'\xf3\xb0\x8c\xb9'   # U+F0339 nf-md-link_variant
            m_gnome    $'\xf3\xb0\x8a\xac'   # U+F02AC nf-md-gnome
            m_rebuild  $'\xef\x8c\x93'   # U+F313 nf-linux-nixos
            m_update   $'\xf3\xb0\x93\x82'   # U+F04C2 nf-md-source_pull
            m_doctor   $'\xf3\xb0\x93\x99'   # U+F04D9 nf-md-stethoscope
            m_reload   $'\xf3\xb0\x91\x93'   # U+F0453 nf-md-reload
            m_wall     $'\xf3\xb0\x8b\xa9'   # U+F02E9 nf-md-image
            m_bail     $'\xf3\xb0\xa9\x88'   # U+F0A48 nf-md-exit_run
        )
    else
        ICON=(
            hdr '::'   info 'i'    ok '+'     warn '!'    err 'x'     step '>'
            ask '?'    dry '~'     skip '-'   nix '*'
            m_custom '1' m_all '2' m_links '3' m_gnome '4' m_rebuild '5'
            m_update '6' m_doctor '7' m_reload '8' m_wall '9' m_bail '0'
        )
    fi

    local -A pal=( info '%F{141}' ok '%F{120}' warn '%F{221}' err '%F{203}' dim '%F{244}' step '%F{117}' off '%f' b '%B' boff '%b' )
    CO=(); CE=()
    for k in ${(k)pal}; do
        if [[ "$want_color" == "true" && -t 1 ]]; then CO[$k]="${pal[$k]}"; else CO[$k]=""; fi
        if [[ "$want_color" == "true" && -t 2 ]]; then CE[$k]="${pal[$k]}"; else CE[$k]=""; fi
    done
}
_init_styling

# Replace (or append) one key in the settings file, keeping every other line and comment.
_write_setting() {
    local key="$1" val="$2" dest="${SETTINGS_FILE:A}" tmp line found=false
    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "set $key=$val in $SETTINGS_FILE"
        return 0
    fi
    mkdir -p "${dest:h}"
    tmp=$(mktemp "${dest:h}/.settings.XXXXXX")
    _TMP_PATHS+=( "$tmp" )
    if [[ -f "$dest" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            if [[ "${line##[[:space:]]#}" == ${key}[[:space:]]#=* ]]; then
                if [[ "$found" == "false" ]]; then print -r -- "$key=$val"; fi
                found=true
            else
                print -r -- "$line"
            fi
        done < "$dest" > "$tmp"
    fi
    if [[ "$found" == "false" ]]; then print -r -- "$key=$val" >> "$tmp"; fi
    chmod --reference="$dest" -- "$tmp" 2>/dev/null || chmod 644 -- "$tmp"
    mv -f -- "$tmp" "$dest"
}

apply_setting() {
    local kv="$1" key val
    if [[ "$kv" != *=* ]]; then
        log_err "--set wants KEY=VALUE (keys: icons, color)."
        return 1
    fi
    key="${kv%%=*}"; val="${(L)kv#*=}"
    case "$key" in
        icons) [[ "$val" == (auto|nerd|ascii) ]] || { log_err "icons must be auto, nerd or ascii (got '$val')."; return 1 } ;;
        color) [[ "$val" == (auto|never) ]] || { log_err "color must be auto or never (got '$val')."; return 1 } ;;
        *)     log_err "unknown setting '$key' (known: icons, color)."; return 1 ;;
    esac
    _write_setting "$key" "$val"
    log_did "saved $key=$val -> $SETTINGS_FILE"
}

# Track temp files so failed downloads don't linger like ghosts.
typeset -ga _TMP_PATHS=()
cleanup_tmp() {
    local p
    for p in "${_TMP_PATHS[@]}"; do
        [[ -e "$p" || -L "$p" ]] && rm -rf -- "$p" 2>/dev/null || true
    done
}

# 130/143/129 = the conventional 128+signal codes, so wrappers can tell Ctrl-C from `kill`.
on_signal() {
    local name="$1" code="$2"
    cleanup_tmp
    print -rP -- $'\n'"${CE[err]}${ICON[err]} aborted (${name}). nothing caught fire (probably).${CE[off]}" >&2
    exit "$code"
}

trap 'cleanup_tmp' EXIT
trap 'on_signal SIGINT 130' INT
trap 'on_signal SIGTERM 143' TERM
trap 'on_signal SIGHUP 129' HUP

# Grab repo folders, ignoring everything that doesn't belong in ~/.config.
ALL_DOTFILES=( "$DOTS_DIR"/*(/N:t) )
ALL_DOTFILES=( ${ALL_DOTFILES:#(gnome|nixos|pkgs|micro)} )

# Escape '%' because Material Symbols URLs have %5B/%2C and zsh prompt expansion loves leaking $PWD.
log_info() { print -rP -- "${CO[info]}${ICON[info]}${CO[off]} ${1//\%/%%}" }
log_ok()   { print -rP -- "${CO[ok]}${ICON[ok]}${CO[off]} ${1//\%/%%}" }
log_warn() { print -rP -- "${CO[warn]}${ICON[warn]}${CO[off]} ${1//\%/%%}" }
log_err()  { print -rP -- "${CE[err]}${ICON[err]}${CE[off]} ${1//\%/%%}" >&2 }
log_step() { print -rP -- $'\n'"${CO[step]}${ICON[step]}${CO[off]} ${CO[b]}${1//\%/%%}${CO[boff]}" }
log_dry()  { print -rP -- "${CO[dim]}${ICON[dry]} [dry-run]${CO[off]} ${CO[info]}${1//\%/%%}${CO[off]}" }
# "it worked" for things that mutate state: honest about being simulated under --dry-run.
log_did()  { if [[ "$DRY_RUN" == "true" ]]; then log_dry "(simulated) $1"; else log_ok "$1"; fi }

has_tty() {
    [[ -t 0 ]] || { : </dev/tty } 2>/dev/null
}

execute() {
    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "${(j: :)${(@q-)@}}"
        return 0
    fi
    "$@"
}

execute_bg() {
    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "${(j: :)${(@q-)@}} &"
        return 0
    fi
    # Detach for real (own session, no inherited terminal/stdin) so closing this terminal or
    # piping our output through `tee` can't hang on / kill what we started.
    if (( $+commands[setsid] )); then
        setsid -f "$@" </dev/null >/dev/null 2>&1
    else
        "$@" </dev/null >/dev/null 2>&1 &!
    fi
}

# Like `execute_q ...`, but the dry-run line is printed instead of being swallowed by the redirect.
execute_q() {
    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "${(j: :)${(@q-)@}}"
        return 0
    fi
    "$@" >/dev/null 2>&1
}

# Verify the Hyprland socket is actually alive so stale tmux/zellij env vars don't fool us.
hypr_socket_alive() {
    [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || return 1
    local rdir="${XDG_RUNTIME_DIR:-/run/user/$EUID}"
    [[ -S "$rdir/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket.sock" ]]
}

detect_desktop() {
    local desk="${(L)XDG_CURRENT_DESKTOP:-}"
    if hypr_socket_alive || [[ "$desk" == *hyprland* ]]; then
        print -r -- "hyprland"
    elif [[ "$desk" == *gnome* ]]; then
        print -r -- "gnome"
    # Nix wraps binaries so /proc/<pid>/comm gets truncated to 15 chars like .Hyprland-wrapp.
    # Also scope to $EUID so another user's session doesn't gaslight us.
    elif pgrep -u "$EUID" -x 'Hyprland|\.Hyprland-wrapp' >/dev/null 2>&1; then
        print -r -- "hyprland"
    elif pgrep -u "$EUID" -x 'gnome-shell|\.gnome-shell-wr' >/dev/null 2>&1; then
        print -r -- "gnome"
    else
        print -r -- "unknown"
    fi
}

ask_yn() {
    local prompt="$1"
    local default_ans="${2:-Y}"
    local ans=""
    local msg="${prompt//\%/%%}"

    if [[ "$default_ans" == "Y" ]]; then
        print -rnP -- "${CE[info]}${ICON[ask]}${CE[off]} ${msg} ${CE[dim]}[Y/n]:${CE[off]} " >&2
    else
        print -rnP -- "${CE[info]}${ICON[ask]}${CE[off]} ${msg} ${CE[dim]}[y/N]:${CE[off]} " >&2
    fi

    if [[ -t 0 ]]; then
        read -r ans || { print "" >&2; log_warn "got eof. bailing out before we guess wrong."; exit 130; }
    elif { : </dev/tty } 2>/dev/null; then
        read -r ans </dev/tty || { print "" >&2; log_warn "got eof on tty. bailing out cleanly."; exit 130; }
    else
        ans="$default_ans"
        print -r -- "$ans" >&2
    fi

    ans="${ans:-$default_ans}"
    [[ "$ans" == [yY]* ]]
}

verify_nixos() {
    if [[ -f /etc/NIXOS ]] || grep -qsE '^ID=["'\'']?nixos["'\'']?$' /etc/os-release 2>/dev/null; then
        log_ok "nixos verified. we're in the right universe."
    else
        log_warn "this doesn't look like nixos. bold move, proceed at your own risk."
    fi
}

# Lock downloads to HTTPS + cap total time/size so a slow mirror can't hang forever.
https_fetch_to() {
    local url="$1" dest_tmp="$2" max_time="${3:-25}" max_bytes="${4:-52428800}"

    [[ "$url" == https://* ]] || return 1

    if (( $+commands[curl] )); then
        curl -fsSL \
            --proto '=https' --proto-redir '=https' \
            --connect-timeout 8 --max-time "$max_time" \
            --max-filesize "$max_bytes" \
            "$url" -o "$dest_tmp" 2>/dev/null || return 1
    elif (( $+commands[wget] )); then
        # wget's --https-only only applies to recursive mode, so it would happily follow an
        # https -> http redirect. Refuse redirects outright instead (all our URLs are direct).
        local -a wget_cmd=( wget -q --max-redirect=0 --read-timeout="$max_time" --tries=2 -O "$dest_tmp" "$url" )
        (( $+commands[timeout] )) && wget_cmd=( timeout "$max_time" "${wget_cmd[@]}" )
        "${wget_cmd[@]}" 2>/dev/null || return 1
    else
        return 1
    fi

    # curl's --max-filesize can't see the size of chunked responses, so verify what landed on disk.
    local dl_sz=0
    dl_sz=$(wc -c < "$dest_tmp" 2>/dev/null || print 0)
    if (( dl_sz > max_bytes )); then
        rm -f -- "$dest_tmp"
        return 1
    fi
    return 0
}

is_valid_image() {
    local f="$1"
    [[ -s "$f" ]] || return 1

    # Make sure Cloudflare didn't serve us an HTML captcha disguised as a png.
    if (( $+commands[python3] )); then
        python3 - "$f" <<'PY' 2>/dev/null
import sys
with open(sys.argv[1], "rb") as fp:
    h = fp.read(16)
ok = (
    h.startswith(b"\x89PNG\r\n\x1a\n")
    or h.startswith(b"\xff\xd8\xff")
    or (len(h) >= 12 and h[:4] == b"RIFF" and h[8:12] == b"WEBP")
)
sys.exit(0 if ok else 1)
PY
    elif (( $+commands[file] )); then
        [[ "$(file -b --mime-type -- "$f" 2>/dev/null)" == image/(png|jpeg|webp) ]]
    else
        return 0
    fi
}

is_valid_font() {
    local f="$1"
    [[ -s "$f" ]] || return 1

    if (( $+commands[python3] )); then
        python3 - "$f" <<'PY' 2>/dev/null
import sys
with open(sys.argv[1], "rb") as fp:
    h = fp.read(4)
sys.exit(0 if h in (b"\x00\x01\x00\x00", b"OTTO", b"true", b"ttcf") else 1)
PY
    else
        return 0
    fi
}

# Verify a downloaded file against an expected lowercase/uppercase 64-hex SHA-256 digest.
# Returns 0 on match, 1 on invalid/missing digest or mismatch, 2 if no hasher is available.
verify_sha256() {
    local f="$1" expected="${(L)2}" actual=""
    [[ -f "$f" && "$expected" == [0-9a-f](#c64) ]] || return 1
    if (( $+commands[sha256sum] )); then
        actual="$(sha256sum -- "$f" 2>/dev/null | cut -d' ' -f1 || true)"
    elif (( $+commands[shasum] )); then
        actual="$(shasum -a 256 -- "$f" 2>/dev/null | cut -d' ' -f1 || true)"
    else
        return 2
    fi
    [[ "${(L)actual}" == "$expected" ]]
}

# Fetch a random SFW wallpaper from Wallhaven (only when explicitly requested) and return path in $REPLY.
fetch_wallhaven_wallpaper() {
    REPLY=""
    log_step "asking wallhaven for a fresh wallpaper..."
    execute mkdir -p "$WALLPAPER_DIR"/{live,wallhaven}

    local wh_dir="$WALLPAPER_DIR/wallhaven"
    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "query wallhaven api (https) -> download random wallpaper into $wh_dir"
        REPLY="$wh_dir/dry_run_wallpaper.png"
        return 0
    fi

    if ! (( $+commands[curl] || $+commands[wget] )); then
        log_warn "neither curl nor wget installed; falling back to local cache."
    elif ! (( $+commands[jq] || $+commands[python3] )); then
        log_warn "neither jq nor python3 installed to parse json; falling back to local cache."
    else
        log_info "pinging wallhaven api (categories=100, purity=100)..."
        # wallhaven documents the seed as exactly 6 alphanumerics.
        local seed="" seed_i
        local -a seed_chars=( {a..z} {A..Z} {0..9} )
        for seed_i in {1..6}; do seed+="${seed_chars[$(( RANDOM % ${#seed_chars} + 1 ))]}"; done
        local api_url="https://wallhaven.cc/api/v1/search?sorting=random&seed=${seed}&categories=100&purity=100"
        local api_max_bytes=2097152
        local json_payload=""

        if (( $+commands[curl] )); then
            json_payload=$(curl -fsSL --proto '=https' --proto-redir '=https' \
                --connect-timeout 8 --max-time 15 --max-filesize "$api_max_bytes" \
                "$api_url" 2>/dev/null | head -c $(( api_max_bytes + 1 )) || true)
        else
            json_payload=$(wget -q --https-only --max-redirect=0 --timeout=15 --tries=1 -O - "$api_url" 2>/dev/null | head -c $(( api_max_bytes + 1 )) || true)
        fi
        if (( ${#json_payload} > api_max_bytes )); then
            log_warn "wallhaven api response exceeded size limit; ignoring it."
            json_payload=""
        fi

        local -a img_urls=()
        if [[ -n "$json_payload" ]]; then
            if (( $+commands[jq] )); then
                img_urls=( ${(f)"$(print -r -- "$json_payload" | jq -r '.data[]?.path // empty' 2>/dev/null || true)"} )
            else
                img_urls=( ${(f)"$(print -r -- "$json_payload" | python3 -c '
import sys, json
try:
    for item in json.load(sys.stdin).get("data", []):
        p = item.get("path", "")
        if p:
            print(p)
except Exception:
    pass
' 2>/dev/null || true)"} )
            fi
        fi

        if (( ${#img_urls} > 0 )); then
            local pick_idx=$(( RANDOM % ${#img_urls} + 1 ))
            local img_url="${img_urls[$pick_idx]}"
            # NB: under EXTENDED_GLOB a bare '#' is a pattern operator, so it must be escaped here
            # (the unescaped form is a "bad pattern" error that aborted the whole installer).
            local clean_url="${img_url%%\?*}"
            clean_url="${clean_url%%\#*}"
            local img_name="${clean_url:t}"

            # Refuse weird hostnames or path-traversal filenames from API responses.
            if [[ "$img_url" == https://([A-Za-z0-9-]##.)#wallhaven.cc/* ]] \
               && [[ "$img_name" == [A-Za-z0-9._-]##.(#i)(png|jpg|jpeg|webp) ]] \
               && [[ "$img_name" != .* && "$img_url" != *..* ]]; then
                local target_file="$wh_dir/$img_name"

                if [[ -f "$target_file" ]] && is_valid_image "$target_file"; then
                    log_ok "already had that one cached -> $target_file"
                    REPLY="$target_file"
                    return 0
                fi

                log_info "grabbing $img_name..."
                local tmp_img
                tmp_img=$(mktemp "$wh_dir/.dl.XXXXXX")
                _TMP_PATHS+=( "$tmp_img" )

                if https_fetch_to "$img_url" "$tmp_img" 30 && is_valid_image "$tmp_img"; then
                    mv -f -- "$tmp_img" "$target_file"
                    log_did "saved wallpaper -> $target_file"
                    REPLY="$target_file"
                    return 0
                else
                    rm -f -- "$tmp_img" 2>/dev/null || true
                    log_warn "downloaded file wasn't actually a valid image. nice try, internet."
                fi
            else
                log_warn "api returned a sketchy image url; ignoring it."
            fi
        fi
    fi

    log_warn "wallhaven ghosted us (or rate-limited). digging through local cache..."
    local -a cached=( "$WALLPAPER_DIR"/**/*.(#i)(png|jpg|jpeg|webp)(N.) )
    if (( ${#cached} > 0 )); then
        local chosen_wp="${cached[$(( RANDOM % ${#cached} + 1 ))]}"
        log_info "using cached wallpaper -> $chosen_wp"
        REPLY="$chosen_wp"
        return 0
    fi

    log_err "no wallpapers from wallhaven or local cache. living in the void today."
    return 1
}

select_multi() {
    local header="$1"
    shift
    local -a items=( "$@" )
    local -aU chosen=()

    (( ${#items} == 0 )) && return 0

    if (( $+commands[fzf] )) && has_tty; then
        local raw="" rc=0
        if [[ -t 0 ]]; then
            raw=$(printf '%s\n' "${items[@]}" | fzf -m --header="[${header} | tab to toggle, enter to confirm]" --reverse --height=40%) || rc=$?
        else
            raw=$(printf '%s\n' "${items[@]}" | fzf -m --header="[${header} | tab to toggle, enter to confirm]" --reverse --height=40% </dev/tty) || rc=$?
        fi
        # Esc or Ctrl+C in fzf means cancel, not "proceed with nothing".
        (( rc == 130 )) && return 130
        [[ -n "$raw" ]] && chosen=( ${(f)raw} )
    elif has_tty; then
        print -rP -- "${CE[info]}${ICON[ask]}${CE[off]} ${CE[b]}${header//\%/%%}${CE[boff]}:" >&2
        local i=1 it
        for it in "${items[@]}"; do
            print -r -- "  $i) $it" >&2
            (( ++i ))
        done
        # (every `local` lives out here: zsh prints `name=value` for a re-declared local inside a loop)
        local inp="" tok="" lo=0 hi=0 idx=0 bad=false picked_ok=false
        local -a toks=()
        while [[ "$picked_ok" != "true" ]]; do
            print -rnP -- "${CE[dim]}numbers like 1,3 or 1-3 or 2 4; 'all' or 'none' [default: all]:${CE[off]} " >&2
            if [[ -t 0 ]]; then
                read -r inp || { print "" >&2; return 130; }
            else
                read -r inp </dev/tty || { print "" >&2; return 130; }
            fi
            inp="${inp:-all}"
            chosen=()
            case "${(L)inp}" in
                none|n|q) return 130 ;;
                all|a)    chosen=( "${items[@]}" ); picked_ok=true ;;
                *)
                    bad=false
                    toks=( ${(s:,:)${inp//[[:space:]]##/,}} )
                    for tok in "${toks[@]}"; do
                        if [[ "$tok" == [0-9](#c1,4) ]]; then
                            lo=$tok; hi=$tok
                        elif [[ "$tok" == [0-9](#c1,4)-[0-9](#c1,4) ]]; then
                            lo=${tok%-*}; hi=${tok#*-}
                        else
                            bad=true; continue
                        fi
                        if (( lo >= 1 && hi >= lo && hi <= ${#items} )); then
                            for (( idx = lo; idx <= hi; idx++ )); do chosen+=( "${items[$idx]}" ); done
                        else
                            bad=true
                        fi
                    done
                    if [[ "$bad" == "true" || ${#chosen} -eq 0 ]]; then
                        log_warn "didn't understand '$inp' (valid: 1-${#items}); try again." >&2
                    else
                        picked_ok=true
                    fi
                    ;;
            esac
        done
    else
        log_warn "no interactive tty found; can't show picker." >&2
        return 1
    fi

    if (( ${#chosen} > 0 )); then
        print -rl -- "${chosen[@]}"
    fi
}

select_one() {
    local header="$1"
    shift
    local -a items=( "$@" )
    (( ${#items} == 0 )) && return 1

    if (( $+commands[fzf] )) && has_tty; then
        local picked="" rc=0
        if [[ -t 0 ]]; then
            picked=$(printf '%s\n' "${items[@]}" | fzf --no-multi --header="[${header} | enter to select]" --reverse --height=40%) || rc=$?
        else
            picked=$(printf '%s\n' "${items[@]}" | fzf --no-multi --header="[${header} | enter to select]" --reverse --height=40% </dev/tty) || rc=$?
        fi
        (( rc != 0 )) && return 130
        [[ -n "$picked" ]] && { print -r -- "$picked"; return 0; }
        return 1
    elif has_tty; then
        print -rP -- "${CE[info]}${ICON[ask]}${CE[off]} ${CE[b]}${header//\%/%%}${CE[boff]}:" >&2
        local i=1 it
        for it in "${items[@]}"; do
            print -r -- "  $i) $it" >&2
            (( ++i ))
        done
        print -rnP -- "${CE[dim]}select a number (or 'q' to cancel) [1]:${CE[off]} " >&2
        local inp=""
        if [[ -t 0 ]]; then
            read -r inp || return 130
        else
            read -r inp </dev/tty || return 130
        fi
        inp="${inp:-1}"
        [[ "${(L)inp}" == (q|quit|n|none) ]] && return 130
        if [[ "$inp" == [0-9](#c1,4) ]] && (( inp >= 1 && inp <= ${#items} )); then
            print -r -- "${items[$inp]}"
            return 0
        fi
        return 1
    fi
    return 1
}

# Stop `--dots=..` from backing up and relocating someone's entire $HOME.
validate_dot_targets() {
    local d known found
    for d in "$@"; do
        found=false
        for known in "${ALL_DOTFILES[@]}"; do
            if [[ "$known" == "$d" ]]; then
                found=true
                break
            fi
        done
        if [[ "$found" != "true" ]]; then
            log_err "unknown or disallowed dotfile target: '$d' (not letting you link random paths)."
            return 1
        fi
    done
}

backup_selected() {
    local -a targets=( "$@" )
    if (( ${#targets} == 0 )); then
        targets=( "${ALL_DOTFILES[@]}" )
    fi

    log_info "checking $CONFIG_DIR for unmanaged configs before we bulldoze anything..."
    execute mkdir -p "$BACKUP_DIR"
    [[ "$DRY_RUN" == "true" ]] || chmod 700 "$BACKUP_DIR"

    local timestamp
    timestamp=$(date +%Y%m%d_%H%M%S)
    local target_archive="$BACKUP_DIR/backup_${timestamp}_$$.tar.gz"

    local -a existing_targets=()
    local t
    for t in "${targets[@]}"; do
        if [[ -e "$CONFIG_DIR/$t" && ! -L "$CONFIG_DIR/$t" ]]; then
            existing_targets+=( "$t" )
        fi
    done

    if (( ${#existing_targets} > 0 )); then
        if [[ "$DRY_RUN" == "true" ]]; then
            log_dry "tar -czf $target_archive -C $CONFIG_DIR -- ${existing_targets[*]}"
        else
            # Keep backups private; ~/.config has a habit of storing random app tokens.
            if ! ( umask 077 && tar -czf "$target_archive" -C "$CONFIG_DIR" -- "${existing_targets[@]}" ); then
                rm -f -- "$target_archive" 2>/dev/null || true
                log_err "backup tar failed! bailing before touching $CONFIG_DIR."
                return 1
            fi
            chmod 600 "$target_archive"
            log_did "stashed ${#existing_targets} folder(s) safely -> $target_archive"
        fi
    else
        log_info "no unlinked physical configs found. nothing to stash."
    fi
}

# Percent-encode a path for use inside a file:// URI (keeps / and unreserved chars).
_urlencode_path() {
    local b out=""
    for b in ${(s: :)"$(print -rn -- "$1" | od -An -v -tx1 | tr -s ' \n' '  ')"}; do
        case "$b" in
            2f|2d|2e|5f|7e|3[0-9]|4[1-9a-f]|5[0-9a]|6[1-9a-f]|7[0-9a]) out+="$(printf "\\x$b")" ;;
            *) out+="%${(U)b}" ;;
        esac
    done
    print -r -- "$out"
}

# Pure zsh rewrite instead of sed so paths with '&' or '|' don't silently wreck bookmarks.
rewrite_gtk_bookmarks() {
    local bm="$1"
    [[ -f "$bm" ]] || return 0

    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "rewrite file:///home/<user> bookmarks -> file://$HOME in $bm"
        return 0
    fi

    local tmp_bm
    tmp_bm=$(mktemp "${bm:h}/.bm.XXXXXX")
    _TMP_PATHS+=( "$tmp_bm" )

    local enc_home line rest rpath label who
    enc_home="$(_urlencode_path "$HOME")"
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" == file:///home/[^/[:space:]]##([[:space:]]*|/*|) ]]; then
            who="${${line#file:///home/}%%[/[:space:]]*}"
            if [[ -d "/home/$who" ]]; then
                # a real directory on *this* machine (another user, /home/shared, ...): not ours to rewrite
                print -r -- "$line"
                continue
            fi
            rest="${line##file:///home/[^/[:space:]]##}"
            rpath="${rest%%[[:space:]]*}"      # path part (already %-encoded in a valid bookmarks file)
            label="${rest#"$rpath"}"           # optional " Label"
            print -r -- "file://${enc_home}${rpath}${label}"
        else
            print -r -- "$line"
        fi
    done < "$bm" > "$tmp_bm"

    chmod u+w -- "$bm" 2>/dev/null || true
    mv -f -- "$tmp_bm" "$bm"
}

link_selected_configurations() {
    local -a targets=( "$@" )
    if (( ${#targets} == 0 )); then
        log_info "no configs selected; nothing to link."
        return 0
    fi

    validate_dot_targets "${targets[@]}"
    log_step "linking configurations (${#targets} modules)..."
    execute mkdir -p "$CONFIG_DIR"

    local folder src target raw_dest resolved_dest item backup
    for folder in "${targets[@]}"; do
        src="$DOTS_DIR/$folder"
        target="$CONFIG_DIR/$folder"

        if [[ ! -d "$src" ]]; then
            log_warn "source missing for $folder in $DOTS_DIR. skipping."
            continue
        fi

        if [[ -L "$target" ]]; then
            raw_dest=$(readlink "$target" 2>/dev/null || true)
            resolved_dest=$(readlink -f "$target" 2>/dev/null || true)
            if [[ "$raw_dest" == /nix/store/* || "$resolved_dest" == /nix/store/* ]]; then
                log_warn "$target is owned by nix (/nix/store)."
                if ! ask_yn "evict nix-managed symlink for $folder?" "N"; then
                    log_info "leaving $folder alone."
                    continue
                fi
            fi
        fi

        # Flatpak throws a fit over symlinks in gtk-3.0/gtk-4.0, so sync them as real folders.
        if [[ "$folder" == "gtk-3.0" || "$folder" == "gtk-4.0" ]]; then
            if [[ -L "$target" ]]; then
                log_warn "removing old symlink at $target before turning it into a real folder."
                execute rm -f -- "$target"
            elif [[ -e "$target" && ! -d "$target" ]]; then
                backup="${target}.stale.$(date +%s).$$"
                log_warn "moving non-directory $target -> $backup"
                execute mv -- "$target" "$backup"
            fi

            execute mkdir -p "$target"
            if (( $+commands[rsync] )); then
                execute rsync -a --chmod=Du=rwx,Dg=rx,Do=rx,Fu=rw,Fg=r,Fo=r \
                    --exclude='matugen.css' --exclude='servers' \
                    --exclude='gtk.css' --exclude='gtk-dark.css' \
                    --exclude='bookmarks' --exclude='settings.ini' \
                    --exclude='README.md' \
                    "$src/" "$target/"
            else
                for item in "$src"/*(ND); do
                    [[ "${item:t}" == (matugen.css|servers|gtk.css|gtk-dark.css|bookmarks|settings.ini|README.md) ]] && continue
                    execute cp -r -- "$item" "$target/"
                    if [[ "$DRY_RUN" != "true" ]]; then
                        if [[ -d "$target/${item:t}" ]]; then
                            find "$target/${item:t}" -type d -exec chmod 755 -- {} + 2>/dev/null || true
                            find "$target/${item:t}" -type f -exec chmod 644 -- {} + 2>/dev/null || true
                        else
                            chmod 644 -- "$target/${item:t}" 2>/dev/null || true
                        fi
                    fi
                done
            fi

            execute rm -f -- "$target/README.md"
            local cfg_file
            for cfg_file in gtk.css gtk-dark.css bookmarks settings.ini; do
                if [[ -f "$src/$cfg_file" && ! -f "$target/$cfg_file" ]]; then
                    execute cp -f -- "$src/$cfg_file" "$target/$cfg_file"
                    [[ "$DRY_RUN" == "true" ]] || chmod 644 -- "$target/$cfg_file" 2>/dev/null || true
                fi
            done

            rewrite_gtk_bookmarks "$target/bookmarks"
            if [[ "$folder" == "gtk-4.0" ]] && (( $+commands[flatpak] )); then
                execute flatpak override --user \
                    --filesystem=xdg-config/gtk-3.0:ro \
                    --filesystem=xdg-config/gtk-4.0:ro \
                    --filesystem=xdg-data/themes:ro \
                    --filesystem=~/.themes:ro \
                    --filesystem=xdg-data/icons:ro \
                    --filesystem=~/.icons:ro \
                    --filesystem=xdg-config/fontconfig:ro \
                    --filesystem=xdg-data/fonts:ro
                log_did "configured flatpak user overrides for gtk, themes, icons, and fonts."
            fi
            log_did "synced $folder as real folder (flatpak happy)."
            continue
        fi

        if [[ -L "$target" && "${target:A}" == "${src:A}" ]]; then
            log_ok "$folder already linked."
            continue
        fi

        if [[ -L "$target" ]]; then
            execute rm -f -- "$target"
        elif [[ -e "$target" ]]; then
            backup="${target}.stale.$(date +%s).$$"
            log_warn "moving existing entry $target -> $backup"
            execute mv -- "$target" "$backup"
        fi

        execute ln -sfn -- "$src" "$target"
        log_did "linked $folder -> $target"
    done

    # Hook zsh config if the zsh module was linked (respecting ZDOTDIR + compaudit permissions).
    if (( ${targets[(Ie)zsh]} )); then
        local z_real="${${:-$CONFIG_DIR/zsh}:A}"
        if [[ -d "$z_real" && "$z_real" != /nix/store/* && -w "$z_real" ]]; then
            # Prevent the classic "zsh compinit: insecure directories" gripe.
            execute chmod go-w -- "$z_real" 2>/dev/null || true
            [[ -d "$z_real/completions" ]] && execute chmod -R go-w -- "$z_real/completions" 2>/dev/null || true
        fi

        if [[ -f "$DOTS_DIR/zsh/sources.zsh" ]]; then
            local zdot="${ZDOTDIR:-$HOME}"
            local zshrc="$zdot/.zshrc"
            local source_line='[[ -f "${XDG_CONFIG_HOME:-$HOME/.config}/zsh/sources.zsh" ]] && source "${XDG_CONFIG_HOME:-$HOME/.config}/zsh/sources.zsh"'
            local can_hook=true

            if [[ "${zshrc:A}" == "${DOTS_DIR:A}/"* ]]; then
                log_info "$zshrc already lives inside the dotfiles repo; skipping auto-append."
                can_hook=false
            elif [[ -L "$zshrc" ]]; then
                local raw_z resolved_z
                raw_z=$(readlink "$zshrc" 2>/dev/null || true)
                resolved_z=$(readlink -f "$zshrc" 2>/dev/null || true)
                if [[ "$raw_z" == /nix/store/* || "$resolved_z" == /nix/store/* ]]; then
                    log_warn "$zshrc is a read-only nix store symlink. can't append safely."
                    log_info "drop this line into your nixos or home-manager zsh config instead:"
                    print -rP -- "      ${CO[step]}${source_line//\%/%%}${CO[off]}"
                    can_hook=false
                fi
            fi

            if [[ "$can_hook" == "true" ]]; then
                if [[ "$DRY_RUN" == "true" ]]; then
                    log_dry "append source hook to $zshrc"
                else
                    mkdir -p "$zdot"
                    if [[ -e "$zshrc" && ! -w "$zshrc" ]]; then
                        log_warn "$zshrc isn't writable; add this line to it yourself:"
                        print -rP -- "      ${CO[step]}${source_line//\%/%%}${CO[off]}"
                    else
                        touch "$zshrc"
                        # a *commented-out* mention (even indented) must not count as "already hooked"
                        if ! grep -qsE '^[[:space:]]*[^#[:space:]].*sources\.zsh' "$zshrc" 2>/dev/null; then
                            # Using printf because `print -r "\n"` writes literal '\n' and breaks ~/.zshrc.
                            printf '\n# dotfiles hook\n%s\n' "$source_line" >> "$zshrc"
                            log_did "hooked $zshrc into sources.zsh"
                        fi
                    fi
                fi
            fi
        fi

        compile_zsh_configs
    fi
}

# Link only tracked micro files so runtime backups/ and buffers/ stay outside git.
link_micro_config() {
    local src_root="$DOTS_DIR/micro"
    local dst_root="$CONFIG_DIR/micro"
    [[ -d "$src_root" ]] || return 0

    if [[ -L "$dst_root" ]]; then
        log_warn "$dst_root is a symlink (expected a real dir holding backups/ & buffers/); skipping targeted micro links."
        return 0
    fi

    log_step "linking micro config files..."
    execute mkdir -p "$dst_root/colorschemes"

    local -a micro_files=( settings.json bindings.json colorschemes/matugen.micro )
    local rel src dest raw_dest resolved_dest bak
    for rel in "${micro_files[@]}"; do
        src="$src_root/$rel"
        dest="$dst_root/$rel"

        if [[ ! -f "$src" ]]; then
            log_warn "missing micro source file: $src"
            continue
        fi

        if [[ -L "$dest" && "${dest:A}" == "${src:A}" ]]; then
            log_ok "micro/$rel already linked."
            continue
        fi

        if [[ -L "$dest" ]]; then
            raw_dest=$(readlink "$dest" 2>/dev/null || true)
            resolved_dest=$(readlink -f "$dest" 2>/dev/null || true)
            if [[ "$raw_dest" == /nix/store/* || "$resolved_dest" == /nix/store/* ]]; then
                log_warn "$dest is owned by nix (/nix/store)."
                if ! ask_yn "evict nix-managed symlink for micro/$rel?" "N"; then
                    log_info "leaving micro/$rel alone."
                    continue
                fi
            fi
            execute rm -f -- "$dest"
        elif [[ -e "$dest" ]]; then
            bak="$BACKUP_DIR/micro/${rel}.$(date +%Y%m%d_%H%M%S).$$"
            log_warn "backing up existing $dest -> $bak"
            execute mkdir -p "${bak:h}"
            [[ "$DRY_RUN" == "true" ]] || chmod 700 "$BACKUP_DIR" 2>/dev/null || true
            execute mv -- "$dest" "$bak"
        fi

        execute ln -sfn -- "$src" "$dest"
        log_did "linked micro/$rel -> $dest"
    done
}

compile_zsh_configs() {
    local zdir="$DOTS_DIR/zsh"
    [[ -d "$zdir" ]] || return 0
    if [[ ! -w "$zdir" ]]; then
        log_warn "$zdir is read-only; skipping .zwc bytecode."
        return 0
    fi

    if [[ -d "$DOTS_DIR/.git" ]] && (( $+commands[git] )); then
        if ! git -C "$DOTS_DIR" check-ignore -q "$zdir/_probe.zwc" 2>/dev/null; then
            log_warn "*.zwc isn't in .gitignore — nix flakes might complain that your git tree is dirty."
        fi
    fi

    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "zcompile -R $zdir/**/*.zsh"
        return 0
    fi

    # Prune orphaned .zwc files recursively so deleted modules don't resurrect as ghost bytecode.
    local zwc
    for zwc in "$zdir"/**/*.zwc(N.); do
        [[ -f "${zwc%.zwc}" ]] || rm -f -- "$zwc"
    done

    local f count=0
    for f in "$zdir"/**/*.zsh(N.); do
        [[ "$f" == *"/tests/"* || "$f" == *"/py/"* ]] && continue
        zcompile -R -- "$f" 2>/dev/null && (( ++count )) || true
    done
    log_did "compiled $count zsh modules into .zwc bytecode."
}

find_real_qs() {
    local bin_dir_real="${1:A}"
    local candidate me="${USER:-${LOGNAME:-$(id -un 2>/dev/null || true)}}"
    for candidate in \
        /run/current-system/sw/bin/qs \
        "/etc/profiles/per-user/${me}/bin/qs" \
        "$HOME/.nix-profile/bin/qs"; do
        if [[ -x "$candidate" && "${candidate:A}" != "$bin_dir_real/qs" ]]; then
            print -r -- "$candidate"
            return 0
        fi
    done

    local p
    for p in ${(s.:.)ORIG_PATH}; do
        [[ -z "$p" || "${p:A}" == "$bin_dir_real" ]] && continue
        if [[ -x "$p/qs" && "${${:-$p/qs}:A}" != "$bin_dir_real/qs" ]]; then
            print -r -- "$p/qs"
            return 0
        fi
    done
    return 1
}

install_cli_bins() {
    local bin_dir="$HOME/.local/bin"
    execute mkdir -p "$bin_dir"

    local -A cli_links=(
        "cli"                   "$DOTS_DIR/quickshell/scripts/cli.py"
        "wp"                    "$DOTS_DIR/quickshell/scripts/wallpaper.py"
        "shot"                  "$DOTS_DIR/quickshell/scripts/screenshot.py"
        "pick"                  "$DOTS_DIR/quickshell/scripts/colorpicker.py"
        "net"                   "$DOTS_DIR/quickshell/scripts/network.py"
        "pwr"                   "$DOTS_DIR/quickshell/scripts/battery.py"
        "session"               "$DOTS_DIR/quickshell/scripts/session.py"
        "wx"                    "$DOTS_DIR/quickshell/scripts/weather.py"
        "clip"                  "$DOTS_DIR/quickshell/scripts/clipboard.py"
        "settings"              "$DOTS_DIR/zsh/py/settings.py"
        "sync-gnome-wallpapers" "$DOTS_DIR/gnome/sync-gnome-wallpapers"
    )

    local cmd src linked=0 dest
    for cmd src in "${(@kv)cli_links}"; do
        if [[ -f "$src" ]]; then
            if [[ ! -x "$src" && -w "$src" ]]; then
                execute chmod +x -- "$src"
            fi
            dest="$bin_dir/$cmd"
            # `ln -sf` would silently destroy someone's own ~/.local/bin/pick, clip, net, ... so look first.
            if [[ -d "$dest" && ! -L "$dest" ]]; then
                log_warn "$dest is a directory; not touching it (skipping '$cmd')."
                continue
            elif [[ -e "$dest" && ! -L "$dest" ]]; then
                local bin_bak="$BACKUP_DIR/bin/${cmd}.$(date +%Y%m%d_%H%M%S)_$$"
                log_warn "$dest already exists and isn't ours; moving it to $bin_bak"
                execute mkdir -p "$BACKUP_DIR/bin"
                execute mv -- "$dest" "$bin_bak"
            elif [[ -L "$dest" && "${dest:A}" != "${src:A}" ]]; then
                log_warn "re-pointing $dest (was -> $(readlink "$dest" 2>/dev/null || print '?'))"
            fi
            execute ln -sfn -- "$src" "$dest"
            [[ "$DRY_RUN" == "true" ]] || (( ++linked )) || true
        else
            log_warn "missing cli target for $cmd ($src)"
        fi
    done

    local real_qs=""
    real_qs=$(find_real_qs "$bin_dir" || true)
    if [[ -n "$real_qs" ]]; then
        if [[ "$DRY_RUN" == "true" ]]; then
            log_dry "write quickshell env wrapper -> $bin_dir/qs (wrapping $real_qs)"
        else
            local tmp_qs
            tmp_qs=$(mktemp "$bin_dir/.qs.XXXXXX")
            _TMP_PATHS+=( "$tmp_qs" )
            # Let NixOS's /etc/localtime handle TZ without hardcoding anyone's timezone here.
            cat > "$tmp_qs" <<EOF
#!/usr/bin/env bash
if [ -z "\${TZDIR:-}" ] && [ -d /etc/zoneinfo ]; then export TZDIR=/etc/zoneinfo; fi
_qs_rules="quickshell.dbus.warning=false;quickshell.dbus.properties.warning=false;kf.iconthemes.warning=false;qt.svg.warning=false;qt.qpa.wayland.textinput.warning=false"
if [ -z "\${QT_LOGGING_RULES:-}" ]; then
    export QT_LOGGING_RULES="\$_qs_rules"
elif [[ "\$QT_LOGGING_RULES" != *"qt.qpa.wayland.textinput.warning=false"* ]]; then
    export QT_LOGGING_RULES="\$QT_LOGGING_RULES;\$_qs_rules"
fi
exec ${(qq)real_qs} "\$@"
EOF
            chmod 755 -- "$tmp_qs"
            mv -f -- "$tmp_qs" "$bin_dir/qs"
            if [[ ! -e "$bin_dir/quickshell" || -L "$bin_dir/quickshell" ]]; then
                ln -sfn -- qs "$bin_dir/quickshell"
            fi
        fi
    fi

    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "cli symlinks previewed -> $bin_dir"
    else
        log_did "installed $linked user cli commands -> $bin_dir"
    fi
}

setup_directories_and_permissions() {
    log_info "setting up runtime and cache directories..."
    execute mkdir -p "$WALLPAPER_DIR"/{live,wallhaven}
    execute mkdir -p "$CACHE_DIR"/quickshell/{thumbnails,wallpapers,clip_thumbs}
    execute mkdir -p "$CACHE_DIR/zsh"
    execute mkdir -p "$DATA_DIR"/{quickshell/scratch,quicknav/marks,fonts,themes/Matugen/gnome-shell,color-schemes,org.gnome.Ptyxis/palettes,backgrounds,gnome-background-properties,zsh/plugins}
    execute mkdir -p "$HOME/.local/bin" "$STATE_DIR/quickshell"
    [[ "$DRY_RUN" == "true" ]] || chmod 700 "$STATE_DIR/quickshell"
    execute mkdir -p "$BACKUP_DIR"
    [[ "$DRY_RUN" == "true" ]] || chmod 700 "$BACKUP_DIR"

    install_cli_bins

    # Nixpkgs already ships material-symbols & font-awesome declaratively; this is just a fallback.
    local font_dir="$DATA_DIR/fonts"
    local -A font_urls=(
        "MaterialSymbolsRounded.ttf"   "https://raw.githubusercontent.com/google/material-design-icons/10ecc14790612ca8fd164e3f4ffe9c16fc50d5b7/variablefont/MaterialSymbolsRounded%5BFILL%2CGRAD%2Copsz%2Cwght%5D.ttf"
        "MaterialSymbolsOutlined.ttf"  "https://raw.githubusercontent.com/google/material-design-icons/10ecc14790612ca8fd164e3f4ffe9c16fc50d5b7/variablefont/MaterialSymbolsOutlined%5BFILL%2CGRAD%2Copsz%2Cwght%5D.ttf"
        "MaterialSymbolsSharp.ttf"     "https://raw.githubusercontent.com/google/material-design-icons/10ecc14790612ca8fd164e3f4ffe9c16fc50d5b7/variablefont/MaterialSymbolsSharp%5BFILL%2CGRAD%2Copsz%2Cwght%5D.ttf"
        "FontAwesome6Free-Solid.ttf"   "https://raw.githubusercontent.com/FortAwesome/Font-Awesome/840c215f894f429b26b8c1402a65da835dc5a450/webfonts/fa-solid-900.ttf"
        "FontAwesome6Free-Regular.ttf" "https://raw.githubusercontent.com/FortAwesome/Font-Awesome/840c215f894f429b26b8c1402a65da835dc5a450/webfonts/fa-regular-400.ttf"
        "SegoeIcons.ttf"               "https://raw.githubusercontent.com/bdlukaa/fluent_ui/454bb139f0bb8b06f4deb2bb4c49503573ac0e0f/fonts/SegoeIcons.ttf"
    )

    local -A font_sha256=(
        "MaterialSymbolsRounded.ttf"   "7e74e36533ccee12c2b81e75bfcf3ccf123d3bb7e7e46d65d94445f23db0c97c"
        "MaterialSymbolsOutlined.ttf"  "f7837ba8573d9a7a74931618ced8307bc81f96d49af296bf6c8052c772ed5282"
        "MaterialSymbolsSharp.ttf"     "1fd72f99ec1f44ec461c74f99341c1dcfa8c140d7087a2902e747d4ee01e379b"
        "FontAwesome6Free-Solid.ttf"   "af19d135d3a935b3ebfbd80320716ffe1202052c5f68dc2c5f1abc57005ac605"
        "FontAwesome6Free-Regular.ttf" "557e6966ad8dba7352ac6d350c1546b685b13d68db26f09cba45cadd660d45db"
        "SegoeIcons.ttf"               "8174e92a5f9a19ada80827bb3536088438c683f0cd96cb382dc8b919191cd0d4"
    )

    local -A font_exact_families=(
        "MaterialSymbolsRounded.ttf"   "Material Symbols Rounded"
        "MaterialSymbolsOutlined.ttf"  "Material Symbols Outlined"
        "MaterialSymbolsSharp.ttf"     "Material Symbols Sharp"
        "FontAwesome6Free-Solid.ttf"   "Font Awesome 6 Free Solid"
        "FontAwesome6Free-Regular.ttf" "Font Awesome 6 Free"
        "SegoeIcons.ttf"               "Segoe Fluent Icons"
    )

    local -a sys_font_lines=()
    if (( $+commands[fc-list] )); then
        sys_font_lines=( ${(f)"$(fc-list : family style 2>/dev/null || true)"} )
    fi

    local fonts_updated=false font_file url fam expected_sha sha_rc line already_installed tmp_font
    for font_file url in "${(@kv)font_urls}"; do
        fam="${font_exact_families[$font_file]:-}"
        expected_sha="${font_sha256[$font_file]:-}"
        already_installed=false

        if [[ -n "$fam" ]]; then
            for line in "${sys_font_lines[@]}"; do
                if [[ "$font_file" == "FontAwesome6Free-Solid.ttf" ]]; then
                    [[ "$line" == *"Font Awesome 6 Free"* && "$line" == *Solid* ]] && { already_installed=true; break; }
                elif [[ "$font_file" == "FontAwesome6Free-Regular.ttf" ]]; then
                    [[ "$line" == *"Font Awesome 6 Free"* && "$line" == *Regular* ]] && { already_installed=true; break; }
                else
                    [[ "${line%%:*}" == "$fam" || "${line%%:*}" == *",$fam"* || "${line%%:*}" == *"$fam,"* ]] && { already_installed=true; break; }
                fi
            done
        fi

        [[ "$already_installed" == "true" ]] && continue
        [[ -s "$font_dir/$font_file" ]] && continue

        if [[ -z "$expected_sha" ]]; then
            log_err "no pinned sha256 recorded for $font_file; skipping download."
            continue
        fi

        log_info "fetching missing icon font $font_file..."
        if [[ "$DRY_RUN" == "true" ]]; then
            log_dry "https_fetch_to $url $font_dir/$font_file (sha256: $expected_sha)"
        elif (( $+commands[curl] || $+commands[wget] )); then
            tmp_font=$(mktemp "$font_dir/.font.XXXXXX")
            _TMP_PATHS+=( "$tmp_font" )
            if https_fetch_to "$url" "$tmp_font" 120 && is_valid_font "$tmp_font"; then
                sha_rc=0
                verify_sha256 "$tmp_font" "$expected_sha" || sha_rc=$?
                if (( sha_rc == 0 )); then
                    mv -f -- "$tmp_font" "$font_dir/$font_file"
                    fonts_updated=true
                elif (( sha_rc == 2 )); then
                    rm -f -- "$tmp_font" 2>/dev/null || true
                    log_err "neither sha256sum nor shasum found; refusing to install unverified $font_file."
                else
                    rm -f -- "$tmp_font" 2>/dev/null || true
                    log_err "sha256 mismatch for $font_file (expected $expected_sha); refusing to install."
                fi
            else
                rm -f -- "$tmp_font" 2>/dev/null || true
                log_warn "failed to download or validate $font_file"
            fi
        else
            log_warn "no curl/wget around to grab $font_file"
        fi
    done

    if [[ "$fonts_updated" == "true" ]] && (( $+commands[fc-cache] )); then
        execute_q fc-cache -f "$font_dir" || true
    fi

    if [[ -w "$DOTS_DIR" ]]; then
        local -a script_targets=(
            "$DOTS_DIR"/quickshell/scripts/*.(sh|zsh|py)(N.)
            "$DOTS_DIR"/matugen/post-hook-scripts/*.(zsh|sh)(N.)
            "$DOTS_DIR"/gnome/*.zsh(N.)
            "$DOTS_DIR"/gnome/sync-gnome-wallpapers(N.)
            "$DOTS_DIR"/install.zsh(N.)
        )
        local -a need_chmod=()
        local st
        for st in "${script_targets[@]}"; do
            [[ -x "$st" ]] || need_chmod+=( "$st" )
        done
        if (( ${#need_chmod} > 0 )); then
            execute chmod +x -- "${need_chmod[@]}"
            log_did "marked ${#need_chmod} helper scripts executable."
        fi
    fi
}

update_settings_wallpaper() {
    local cf="$1"
    local target_wp="$2"

    # Never scribble local /home/<user> paths back into the symlinked git repo.
    if [[ "${cf:A}" == "${DOTS_DIR:A}/"* ]]; then
        return 0
    fi

    if [[ -L "${cf:h}" || -L "$cf" ]]; then
        log_warn "refusing to update symlinked settings path: $cf"
        return 1
    fi

    mkdir -p "${cf:h}"
    chmod 700 "${cf:h}" 2>/dev/null || true
    local esc_wp="${target_wp//\\/\\\\}"
    esc_wp="${esc_wp//\"/\\\"}"

    local tmp_cf
    tmp_cf=$( umask 077; mktemp "${cf:h}/.conf.XXXXXX" ) || return 1
    _TMP_PATHS+=( "$tmp_cf" )

    if [[ ! -f "$cf" ]]; then
        print -r -- "currentWallpaper=\"${esc_wp}\"" > "$tmp_cf"
        chmod 600 -- "$tmp_cf"
        mv -f -- "$tmp_cf" "$cf"
        return 0
    fi

    local line found=false
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" == currentWallpaper=* ]]; then
            print -r -- "currentWallpaper=\"${esc_wp}\""
            found=true
        else
            print -r -- "$line"
        fi
    done < "$cf" > "$tmp_cf"

    [[ "$found" == "true" ]] || print -r -- "currentWallpaper=\"${esc_wp}\"" >> "$tmp_cf"
    chmod 600 -- "$tmp_cf"
    mv -f -- "$tmp_cf" "$cf"
}

run_gnome_apply() {
    local apply_script="$DOTS_DIR/gnome/apply.zsh"
    [[ -x "$apply_script" ]] && (( $+commands[dconf] )) || return 0

    log_info "applying gnome dconf profile & shell theme..."
    if [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
        if (( $+commands[dbus-run-session] )); then
            execute_q dbus-run-session -- "$apply_script" || log_warn "gnome dconf apply skipped or partial."
        else
            log_warn "no dbus session active (running from tty/ssh?) and dbus-run-session missing; skipping gnome dconf."
            return 0
        fi
    else
        execute_q "$apply_script" || log_warn "gnome dconf apply skipped or partial."
    fi
    log_did "gnome dconf profile applied."
}


initial_theming() {
    local preserve_existing="${1:-false}"
    log_step "initializing wallpaper and color scheme..."

    local -a repo_wps=()
    if [[ -d "$DOTS_DIR/wallpapers" ]]; then
        repo_wps=( "$DOTS_DIR"/wallpapers/*.(#i)(png|jpg|jpeg|webp)(N.) )
        local wp
        for wp in "${repo_wps[@]}"; do
            if [[ ! -e "$WALLPAPER_DIR/${wp:t}" ]]; then
                # Strip read-only bits in case the source came from a Nix store copy.
                execute cp --no-preserve=mode -- "$wp" "$WALLPAPER_DIR/${wp:t}"
            fi
        done
    fi

    local settings_conf="$STATE_DIR/quickshell/settings.conf"
    local cur_mode="dark" cur_scheme="scheme-smart"
    if [[ "$preserve_existing" == "true" ]]; then
        cur_mode="$(_read_setting_str "$settings_conf" "matugenMode" "dark")"
        cur_scheme="$(_read_setting_str "$settings_conf" "matugenScheme" "scheme-smart")"
    fi

    local target_wp=""
    if [[ "$FETCH_WP" != "true" && -e "$HOME/.curr_wall" ]]; then
        target_wp=$(readlink -f "$HOME/.curr_wall" 2>/dev/null || true)
    fi

    local -a existing_wps=( "$WALLPAPER_DIR"/**/*.(#i)(png|jpg|jpeg|webp)(N.) )
    if [[ "$FETCH_WP" == "true" ]]; then
        if fetch_wallhaven_wallpaper; then
            target_wp="$REPLY"
        fi
    elif [[ -z "$target_wp" || ! -f "$target_wp" ]]; then
        if (( ${#existing_wps} > 0 )); then
            target_wp="${existing_wps[$(( RANDOM % ${#existing_wps} + 1 ))]}"
        fi
    fi

    # --dry-run didn't really copy the repo wallpapers above, so pretend the first one is there.
    if [[ -z "$target_wp" && "$DRY_RUN" == "true" ]] && (( ${#repo_wps} > 0 )); then
        target_wp="$WALLPAPER_DIR/${repo_wps[1]:t}"
    fi

    if [[ "$preserve_existing" == "true" && "$FETCH_WP" != "true" ]] && [[ -f "$DOTS_DIR/quickshell/scripts/wallpaper.py" ]] && (( $+commands[python3] && $+commands[matugen] )) && [[ -f "$settings_conf" || -e "$HOME/.curr_wall" ]]; then
        log_info "preserving existing theme ($cur_mode • ${cur_scheme#scheme-})..."
        execute_q python3 "$DOTS_DIR/quickshell/scripts/wallpaper.py" scan || true
        if execute_q python3 "$DOTS_DIR/quickshell/scripts/wallpaper.py" reload; then
            log_did "re-applied existing wallpaper & matugen palette."
            if [[ -x "$HOME/.local/bin/sync-gnome-wallpapers" ]]; then
                execute_q "$HOME/.local/bin/sync-gnome-wallpapers" || true
            fi
            [[ "$APPLY_GNOME" == "true" ]] && run_gnome_apply
            return 0
        fi
    fi

    if [[ -z "$target_wp" ]] || [[ "$DRY_RUN" != "true" && ! -f "$target_wp" ]]; then
        log_warn "no local wallpaper found in $WALLPAPER_DIR (pass --fetch-wp if you want one from wallhaven). skipping theme."
        return 0
    fi

    log_info "active wallpaper -> $target_wp"

    local applied_via_wp=false
    if [[ -f "$DOTS_DIR/quickshell/scripts/wallpaper.py" ]] && (( $+commands[python3] && $+commands[matugen] )); then
        log_info "scanning wallpapers & generating unified matugen palette..."
        execute_q python3 "$DOTS_DIR/quickshell/scripts/wallpaper.py" scan || true
        if execute_q python3 "$DOTS_DIR/quickshell/scripts/wallpaper.py" set "$target_wp" --mode "$cur_mode" --scheme "$cur_scheme"; then
            applied_via_wp=true
            log_did "unified wallpaper & matugen palette applied."
        fi
    fi

    if [[ "$applied_via_wp" != "true" ]]; then
        local runtime_dir="${XDG_RUNTIME_DIR:-/run/user/$EUID}"
        if [[ -d "$runtime_dir" && -w "$runtime_dir" ]] || [[ -w "${runtime_dir:h}" ]]; then
            execute mkdir -p "$runtime_dir"
            if [[ "$DRY_RUN" == "true" ]]; then
                log_dry "write $target_wp -> $runtime_dir/qs_current_wallpaper.txt"
            else
                print -r -- "$target_wp" >| "$runtime_dir/qs_current_wallpaper.txt" 2>/dev/null || true
            fi
        fi

        if [[ "$DRY_RUN" == "true" ]]; then
            log_dry "update currentWallpaper in $settings_conf"
        else
            update_settings_wallpaper "$settings_conf" "$target_wp" || true
        fi

        # In pure TTY fallback, resolve a static frame before invoking matugen on video/gif/svg
        local matugen_wp="$target_wp" tmp_frame=""
        if [[ "${(L)target_wp}" == *.(mp4|webm|mkv|mov|gif|svg) ]]; then
            local static_link="$HOME/.curr_wall_static.jpg"
            if [[ -s "$static_link" ]]; then
                matugen_wp="$(readlink -f "$static_link" 2>/dev/null || print -r -- "$static_link")"
            elif [[ "$DRY_RUN" == "true" ]]; then
                log_dry "extract static frame with ffmpeg from $target_wp"
                matugen_wp=""
            elif (( $+commands[ffmpeg] )) && [[ "${(L)target_wp}" != *.svg ]]; then
                mkdir -p "$CACHE_DIR/quickshell" 2>/dev/null || true
                tmp_frame="$(mktemp "$CACHE_DIR/quickshell/.tty_matugen_XXXXXX.jpg" 2>/dev/null || true)"
                [[ -n "$tmp_frame" ]] && _TMP_PATHS+=( "$tmp_frame" )
                if [[ -n "$tmp_frame" ]] && ffmpeg -y -i "$target_wp" -vframes 1 -q:v 2 "$tmp_frame" >/dev/null 2>&1 && [[ -s "$tmp_frame" ]]; then
                    matugen_wp="$tmp_frame"
                else
                    [[ -n "$tmp_frame" ]] && rm -f -- "$tmp_frame"
                    matugen_wp=""
                fi
            else
                matugen_wp=""
            fi
        fi

        if (( $+commands[matugen] )) && [[ -n "$matugen_wp" ]]; then
            log_info "cooking material palette via matugen..."
            if execute matugen image "$matugen_wp" -m "$cur_mode" -t "$cur_scheme" --source-color-index 0; then
                log_did "matugen dynamic scheme applied."
            else
                log_warn "matugen grumbled with a non-zero exit; palette NOT applied."
            fi
            if [[ -n "$tmp_frame" ]]; then rm -f -- "$tmp_frame"; fi
        elif (( $+commands[matugen] )); then
            log_warn "active wallpaper is animated/vector and no static thumbnail or ffmpeg was found; skipping tty matugen."
        else
            log_warn "matugen missing. skipping palette generation."
        fi

        if hypr_socket_alive && (( $+commands[awww] )); then
            log_info "painting wallpaper via awww..."
            if ! awww query >/dev/null 2>&1; then
                if (( $+commands[awww-daemon] )); then
                    execute_bg awww-daemon --format argb
                    [[ "$DRY_RUN" == "true" ]] || sleep 0.5
                else
                    log_warn "awww-daemon missing; skipping wallpaper output."
                fi
            fi
            execute_q awww img "$target_wp" --transition-type wipe --transition-step 90 --transition-duration 2 || true
            log_did "wallpaper slapped onto display outputs."
        fi
    fi

    if [[ -x "$HOME/.local/bin/sync-gnome-wallpapers" ]]; then
        execute_q "$HOME/.local/bin/sync-gnome-wallpapers" || true
        log_did "synced gnome background picker xml."
    fi

    if [[ "$APPLY_GNOME" == "true" ]]; then
        run_gnome_apply
    fi
}

# PIDs of the *default-config* quickshell instance(s) we own. Instances pointed at another config
# (-c/--config/-p/--path/-m/--manifest: a lock screen, greeter, second bar...) aren't ours to restart.
_qs_default_pids() {
    local pid args
    for pid in ${(f)"$(pgrep -u "$EUID" -x 'qs|\.qs-wrapped|\.quickshell-wra|quickshell' 2>/dev/null || true)"}; do
        [[ -n "$pid" ]] || continue
        args="$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)"
        case " $args" in
            *" -c "*|*" --config"*|*" -p "*|*" --path"*|*" -m "*|*" --manifest"*) continue ;;
        esac
        print -r -- "$pid"
    done
}

reload_shell() {
    log_step "reloading active desktop shell & themes..."

    local desk qs_bin="" wait_i=0 up=false
    local -a stuck=()
    desk="$(detect_desktop)"
    if [[ -z "${WAYLAND_DISPLAY:-}" ]] && ! hypr_socket_alive && [[ "$desk" == "unknown" ]]; then
        log_info "no active wayland session detected. nothing to poke."
        return 0
    fi

    if [[ -x "$DOTS_DIR/matugen/post-hook-scripts/ptyxis-theme-reload.zsh" ]]; then
        execute_q "$DOTS_DIR/matugen/post-hook-scripts/ptyxis-theme-reload.zsh" || true
    fi

    if (( $+commands[hyprctl] )) && hypr_socket_alive; then
        if execute_q hyprctl reload; then
            log_did "hyprland config reloaded."
        else
            log_warn "hyprctl reload failed."
        fi

        # If systemd manages quickshell.service, restart it cleanly instead of racing `qs kill`.
        if (( $+commands[systemctl] )) && systemctl --user is-active --quiet quickshell.service 2>/dev/null; then
            if execute systemctl --user restart quickshell.service; then
                log_did "quickshell.service restarted via systemd."
            else
                log_warn "restarting quickshell.service failed; see: journalctl --user -u quickshell.service -e"
            fi
            return 0
        fi

        if [[ -x "$HOME/.local/bin/qs" ]]; then
            qs_bin="$HOME/.local/bin/qs"
        elif (( $+commands[qs] )); then
            qs_bin="$commands[qs]"
        fi

        if [[ -n "$qs_bin" ]]; then
            if [[ "$DRY_RUN" == "true" ]]; then
                log_dry "$qs_bin kill && wait for old instance to exit"
                if (( $+commands[uwsm] )); then
                    log_dry "uwsm app -- $qs_bin -d --no-duplicate"
                else
                    log_dry "$qs_bin -d --no-duplicate"
                fi
            elif [[ -z "${WAYLAND_DISPLAY:-}" ]]; then
                # hyprctl works over the socket alone, but a freshly started quickshell needs WAYLAND_DISPLAY.
                # Killing the bar and then failing to bring it back is much worse than not reloading it.
                log_warn "WAYLAND_DISPLAY isn't set (ssh/tty?); leaving the running quickshell alone. reload it from inside the session."
            else
                # Wait for old qs to actually die; git pull breaks QML file watches across inodes.
                "$qs_bin" kill >/dev/null 2>&1 || true
                while (( wait_i < 20 )) && [[ -n "$(_qs_default_pids)" ]]; do
                    sleep 0.1
                    (( ++wait_i ))
                done
                # Escalate gently and only against default-config instances (never a lock screen / 2nd config).
                stuck=( ${(f)"$(_qs_default_pids)"} )
                if (( ${#stuck} > 0 )); then
                    log_warn "old quickshell ignored 'qs kill'; sending SIGTERM to pid ${stuck[*]}"
                    kill -TERM "${stuck[@]}" 2>/dev/null || true
                    sleep 0.3
                fi

                if (( $+commands[uwsm] )); then
                    execute_bg uwsm app -- "$qs_bin" -d --no-duplicate
                else
                    execute_bg "$qs_bin" -d --no-duplicate
                fi

                wait_i=0
                while (( wait_i < 30 )); do
                    if [[ -n "$(_qs_default_pids)" ]]; then up=true; break; fi
                    sleep 0.1
                    (( ++wait_i ))
                done
                if [[ "$up" == "true" ]]; then
                    log_ok "quickshell reloaded."
                else
                    log_warn "quickshell did not come back. start it by hand and read the error:  $qs_bin -d ; qs log"
                fi
            fi
        fi
    elif [[ "$desk" == "gnome" ]]; then
        local hook
        for hook in gtk-themes-reload.zsh qt-kde-theme-reload.zsh gnome-theme-reload.zsh; do
            if [[ -x "$DOTS_DIR/matugen/post-hook-scripts/$hook" ]]; then
                execute_q "$DOTS_DIR/matugen/post-hook-scripts/$hook" || true
            fi
        done
        log_did "gnome shell, gtk, qt, and ptyxis themes reloaded."
    fi
}

# A hostname is not identity: any machine can be called 'lost' (a fresh NixOS install is called
# 'nixos'). Switching to somebody else's host config replaces bootloader, filesystems and users, so a
# name match alone never counts as consent. The user types the name once; we then remember it keyed on
# a hash of /etc/machine-id (never the raw id), so the trust follows the machine, not the name.
_machine_fingerprint() {
    local mid=""
    if [[ -r /etc/machine-id ]]; then mid="$(<"/etc/machine-id")"; fi
    [[ -n "$mid" ]] || return 1
    print -rn -- "dotfiles-installer:${mid}" | sha256sum | cut -d' ' -f1
}

_host_is_trusted() {
    local fp
    fp="$(_machine_fingerprint)" || return 1
    [[ -f "$TRUST_FILE" ]] && grep -qxF -- "$1 $fp" "$TRUST_FILE" 2>/dev/null
}

_trust_host() {
    local fp
    fp="$(_machine_fingerprint)" || return 1
    mkdir -p "${TRUST_FILE:h}"
    ( umask 077; print -r -- "$1 $fp" >> "$TRUST_FILE" )
}

# Answer lands in $REPLY. Fails (returns 1) when there is nobody to ask.
_prompt_line() {
    REPLY=""
    has_tty || return 1
    print -rnP -- "${CE[info]}${ICON[ask]}${CE[off]} ${1//\%/%%} " >&2
    if [[ -t 0 ]]; then
        read -r REPLY || { print "" >&2; return 1 }
    else
        read -r REPLY </dev/tty || { print "" >&2; return 1 }
    fi
}

confirm_host_match() {
    local host="$1"
    if _host_is_trusted "$host"; then
        log_info "host '$host' was confirmed for this machine earlier."
        return 0
    fi
    log_warn "this machine is named '$host', and so is a host in $DOTS_DIR/flake.nix."
    log_warn "that is only a name match. anyone's machine can carry that name, and switching to someone else's host config replaces the bootloader, filesystems and users (it can leave a machine unbootable)."
    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "would ask you to type '$host' to confirm (or pass --host=$host)"
        return 0
    fi
    if ! _prompt_line "type '$host' to confirm this really is that machine (anything else cancels):"; then
        log_err "no terminal to confirm on. pass --host=$host if you are sure."
        return 1
    fi
    if [[ "$REPLY" != "$host" ]]; then
        log_info "not confirmed; leaving this host alone."
        return 1
    fi
    if _trust_host "$host"; then
        log_ok "remembered for this machine (hash of its machine-id) in $TRUST_FILE"
    else
        log_warn "no /etc/machine-id to pin this to; you'll be asked again next time."
    fi
    return 0
}

# Sets $REPLY to the chosen flake target, or returns 1 if the user declines a mismatched host.
pick_flake_host() {
    REPLY=""
    if [[ -n "$OPT_HOST" ]]; then
        if [[ ! "$OPT_HOST" =~ '^[A-Za-z0-9._-]+$' ]]; then
            log_err "invalid --host value '$OPT_HOST' (allowed: letters, digits, ., _, -)."
            return 1
        fi
        REPLY="$OPT_HOST"      # verbatim: flake output names may legitimately contain dots
        return 0
    fi
    local guess="${HOST:-$(uname -n 2>/dev/null || true)}"
    guess="${guess%%.*}"

    local -a flake_hosts=()
    if (( $+commands[nix] )) && (( $+commands[jq] || $+commands[python3] )); then
        local hosts_json=""
        # Pass --extra-experimental-features so this still works on a fresh NixOS box without flakes enabled yet.
        hosts_json=$(nix --extra-experimental-features 'nix-command flakes' eval --json "$DOTS_DIR#nixosConfigurations" --apply builtins.attrNames 2>/dev/null || true)
        if [[ -n "$hosts_json" ]]; then
            if (( $+commands[jq] )); then
                flake_hosts=( ${(f)"$(print -r -- "$hosts_json" | jq -r '.[]' 2>/dev/null || true)"} )
            else
                flake_hosts=( ${(f)"$(print -r -- "$hosts_json" | python3 -c '
import sys, json
try:
    for h in json.load(sys.stdin):
        print(h)
except Exception:
    pass
' 2>/dev/null || true)"} )
            fi
        fi
    fi

    if (( ${#flake_hosts} > 0 )); then
        if (( ${flake_hosts[(ie)$guess]} <= ${#flake_hosts} )); then
            confirm_host_match "$guess" || return 1
            REPLY="$guess"
            return 0
        fi

        log_warn "this machine ('$guess') isn't defined in $DOTS_DIR/flake.nix (${flake_hosts[*]})."
        log_warn "blindly applying someone else's hardware/user config can bork nixos."

        if has_tty && ask_yn "pick a host from $DOTS_DIR/flake.nix anyway?" "N"; then
            local picked=""
            picked=$(select_one "pick flake host" "${flake_hosts[@]}" || true)
            if [[ -n "$picked" ]]; then
                REPLY="$picked"
                return 0
            fi
        fi

        return 1
    fi

    # Couldn't inspect flake.nix (e.g. nix/jq absent); only guess if hostname isn't generic.
    if [[ -z "$guess" || "$guess" == "localhost" ]]; then
        log_warn "hostname is generic ('$guess') and couldn't inspect flake.nix outputs."
        if has_tty && ask_yn "target flake output 'default' anyway?" "N"; then
            REPLY="default"
            return 0
        fi
        return 1
    fi

    # couldn't read the flake's host list, so this is a pure guess from the hostname: same rule applies
    confirm_host_match "$guess" || return 1
    REPLY="$guess"
    return 0
}

rebuild_nixos() {
    log_step "triggering nixos rebuild..."
    if ! (( $+commands[nixos-rebuild] )); then
        log_err "nixos-rebuild not found. did we wander onto arch by mistake?"
        return 1
    fi

    # Use nixos-rebuild --sudo so git flakes don't trip dubious-ownership errors.
    local -a rebuild_prefix=( nixos-rebuild switch )
    if (( $+commands[sudo] )); then
        rebuild_prefix=( nixos-rebuild switch --sudo )
    elif (( $+commands[doas] )); then
        rebuild_prefix=( doas nixos-rebuild switch )
    fi

    local -a rebuild_cmd=( "${rebuild_prefix[@]}" )

    local use_repo_flake=true
    if [[ -f "$DOTS_DIR/flake.nix" && "$DOTS_DIR" == *[\#\?%]* ]]; then
        log_warn "the repo path contains '#', '?' or '%', which a flake reference can't express; ignoring $DOTS_DIR/flake.nix."
        use_repo_flake=false
    fi

    if [[ -f "$DOTS_DIR/flake.nix" && "$use_repo_flake" == "true" ]]; then
        if pick_flake_host; then
            local host="$REPLY"
            # Catch the classic git-flake footgun where newly added .nix files silently don't exist to nix.
            if [[ -d "$DOTS_DIR/.git" ]] && (( $+commands[git] )); then
                local -a untracked_nix=()
                untracked_nix=( ${(f)"$(git -C "$DOTS_DIR" ls-files --others --exclude-standard -- '*.nix' 2>/dev/null || true)"} )
                if (( ${#untracked_nix} > 0 )); then
                    log_warn "untracked .nix files detected (git flakes completely ignore untracked files!):"
                    local nf
                    for nf in "${untracked_nix[@]}"; do
                        print -rP -- "  ${CO[warn]}${ICON[warn]}${CO[off]} ${nf//\%/%%}"
                    done
                    if has_tty && ! ask_yn "continue rebuild anyway without staging them first?" "N"; then
                        log_info "run 'git add -N ...' on those files and try again."
                        return 1
                    fi
                fi
            fi

            log_info "detected flake in $DOTS_DIR (target: ${host})"
            rebuild_cmd=( "${rebuild_prefix[@]}" --flake "$DOTS_DIR#${host}" )
        elif [[ -f /etc/nixos/flake.nix ]] && { ! has_tty || ask_yn "fall back to /etc/nixos/flake.nix instead?" "Y"; }; then
            log_info "using /etc/nixos/flake.nix instead"
            rebuild_cmd=( "${rebuild_prefix[@]}" --flake /etc/nixos )
        elif [[ -f /etc/nixos/configuration.nix ]] && { ! has_tty || ask_yn "fall back to /etc/nixos/configuration.nix instead?" "Y"; }; then
            log_info "using /etc/nixos/configuration.nix instead"
        else
            log_warn "skipping nixos-rebuild (no matching flake host chosen; pass --host=<name> to force one)."
            return 1
        fi
    elif [[ -f /etc/nixos/flake.nix ]]; then
        log_info "detected flake in /etc/nixos"
        rebuild_cmd=( "${rebuild_prefix[@]}" --flake /etc/nixos )
    elif [[ -f /etc/nixos/configuration.nix ]]; then
        log_info "detected /etc/nixos/configuration.nix"
    else
        log_warn "no flake.nix or /etc/nixos/configuration.nix found. winging it."
    fi

    log_info "running: ${rebuild_cmd[*]}"
    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "${rebuild_cmd[*]}"
        return 0
    fi

    if "${rebuild_cmd[@]}"; then
        rehash      # zsh's command hash is stale now: freshly installed matugen/qs/... must be visible to later steps
        log_did "nixos rebuild landed cleanly."
    else
        log_err "nixos-rebuild blew up."
        return 1
    fi
}

_d_ok()   { print -rP -- "  ${CO[ok]}${ICON[ok]}${CO[off]} ${1//\%/%%}${2:+ ${CO[dim]}${2//\%/%%}${CO[off]}}" }
_d_warn() { print -rP -- "  ${CO[warn]}${ICON[warn]}${CO[off]} ${1//\%/%%}${2:+ ${CO[dim]}${2//\%/%%}${CO[off]}}" }
_d_err()  { print -rP -- "  ${CO[err]}${ICON[err]}${CO[off]} ${1//\%/%%}${2:+ ${CO[b]}${2//\%/%%}${CO[boff]}}" }
_d_skip() { print -rP -- "  ${CO[dim]}${ICON[skip]} ${1//\%/%%}${2:+ ${2//\%/%%}}${CO[off]}" }

doctor_check() {
    log_step "running system diagnostics..."
    local desk
    desk="$(detect_desktop)"
    log_info "active desktop: $desk"

    local -a missing_bins=()
    local -a missing_cli=()
    local -a missing_fonts=()
    local -a core_bins=(
        matugen kitty zsh wl-copy brightnessctl playerctl
        python3 micro eza zoxide fzf bat rg fd curl jq ptyxis fanctl
    )
    local -a hypr_bins=(Hyprland uwsm awww mpvpaper hyprpicker cliphist)
    local -a gnome_bins=(gnome-shell dconf gsettings gnome-control-center)

    local b qs_bin
    for b in "${core_bins[@]}"; do
        if (( $+commands[$b] )); then
            _d_ok "${b}:" "${commands[$b]}"
        else
            _d_err "${b}:" "MISSING"
            missing_bins+=( "$b" )
        fi
    done

    print ""
    log_info "checking hyprland / quickshell stack..."
    for b in "${hypr_bins[@]}"; do
        if (( $+commands[$b] )); then
            _d_ok "${b}:" "${commands[$b]}"
        elif [[ "$desk" == "gnome" ]]; then
            _d_skip "${b}:" "absent (nap time on gnome)"
        else
            _d_err "${b}:" "MISSING"
            missing_bins+=( "$b" )
        fi
    done

    if (( $+commands[qs] || $+commands[quickshell] )); then
        qs_bin="${commands[qs]:-$commands[quickshell]}"
        _d_ok "quickshell:" "$qs_bin"
    elif [[ "$desk" == "gnome" ]]; then
        _d_skip "quickshell:" "absent (nap time on gnome)"
    else
        _d_err "quickshell:" "MISSING"
        missing_bins+=( "quickshell" )
    fi

    print ""
    log_info "checking gnome stack..."
    for b in "${gnome_bins[@]}"; do
        if (( $+commands[$b] )); then
            _d_ok "${b}:" "${commands[$b]}"
        elif [[ "$desk" == "hyprland" ]]; then
            _d_skip "${b}:" "absent (nap time on hyprland)"
        else
            _d_err "${b}:" "MISSING"
            missing_bins+=( "$b" )
        fi
    done

    print ""
    log_info "checking ~/.local/bin user clis & path..."
    local bin_dir="$HOME/.local/bin"
    local path_has_local=false
    if [[ ":$ORIG_PATH:" == *":$bin_dir:"* ]]; then
        path_has_local=true
        _d_ok "PATH includes" "$bin_dir"
    else
        _d_warn "$bin_dir is missing from your shell PATH" "(enable environment.localBinInPath = true on nixos)"
    fi

    local -a user_clis=(cli wp shot pick net pwr session wx clip settings sync-gnome-wallpapers)
    for b in "${user_clis[@]}"; do
        if [[ -L "$bin_dir/$b" && ! -e "$bin_dir/$b" ]]; then
            _d_err "${b}:" "BROKEN SYMLINK (repo moved?)"
            missing_cli+=( "$b" )
        elif [[ -x "$bin_dir/$b" ]]; then
            _d_ok "${b}:" "$bin_dir/${b}"
        else
            _d_warn "${b}:" "NOT LINKED"
            missing_cli+=( "$b" )
        fi
    done
    if [[ "$desk" != "gnome" ]] || [[ -e "$bin_dir/qs" || -L "$bin_dir/qs" ]]; then
        for b in qs quickshell; do
            if [[ -L "$bin_dir/$b" && ! -e "$bin_dir/$b" ]]; then
                _d_err "${b}:" "BROKEN SYMLINK (repo moved?)"
                missing_cli+=( "$b" )
            elif [[ -x "$bin_dir/$b" ]]; then
                _d_ok "${b}:" "$bin_dir/${b}"
            else
                _d_warn "${b}:" "NOT LINKED"
                missing_cli+=( "$b" )
            fi
        done
    fi

    print ""
    log_info "checking fonts..."
    if ! (( $+commands[fc-list] )); then
        log_warn "fc-list missing (fontconfig not installed yet); skipping font scan."
    else
        local -a font_lines=( ${(f)"$(fc-list : family 2>/dev/null || true)"} )
        local -A required_fonts=(
            "Google Sans Flex"          "Google Sans Flex"
            "JetBrainsMono Nerd Font"   "JetBrainsMono Nerd Font"
            "Noto Sans"                 "Noto Sans"
            "Material Symbols Rounded"  "Material Symbols Rounded"
            "Material Symbols Outlined" "Material Symbols Outlined"
            "Material Symbols Sharp"    "Material Symbols Sharp"
            "Font Awesome 6 Free"       "Font Awesome 6 Free"
            "Segoe Fluent Icons"        "Segoe Fluent Icons"
        )

        local label pattern fline matched
        for label pattern in "${(@kv)required_fonts}"; do
            matched=false
            for fline in "${font_lines[@]}"; do
                if [[ "$fline" == "$pattern" || "$fline" == *",$pattern"* || "$fline" == *"$pattern,"* ]]; then
                    matched=true
                    break
                fi
            done
            if [[ "$matched" == "true" ]]; then
                _d_ok "${label}" "detected"
            elif [[ "$label" == "Google Sans Flex" ]]; then
                _d_warn "${label} missing" "(manual font install — not in nixpkgs)"
                missing_fonts+=( "$label" )
            else
                _d_err "${label} missing"
                missing_fonts+=( "$label" )
            fi
        done
    fi

    print ""
    log_info "checking config links..."
    local l target dest broken_links=0
    for l in "${ALL_DOTFILES[@]}"; do
        target="$CONFIG_DIR/$l"
        if [[ -L "$target" ]]; then
            dest="$(readlink "$target" 2>/dev/null || true)"
            if [[ ! -e "$target" ]]; then
                _d_err "$target ->" "BROKEN ($dest)"
                (( ++broken_links ))
            elif [[ "$dest" == /nix/store/* ]]; then
                print -rP -- "  ${CO[warn]}${ICON[nix]}${CO[off]} ${target//\%/%%} -> ${CO[dim]}(nix store: ${dest//\%/%%})${CO[off]}"
            else
                _d_ok "$target ->" "$dest"
            fi
        elif [[ -d "$target" ]]; then
            if [[ "$l" == "gtk-3.0" || "$l" == "gtk-4.0" ]]; then
                _d_ok "$target" "(synced folder)"
            else
                _d_warn "$target" "(unlinked physical folder)"
            fi
        else
            _d_skip "$target" "absent"
        fi
    done

    local mrel
    for mrel in settings.json bindings.json colorschemes/matugen.micro; do
        target="$CONFIG_DIR/micro/$mrel"
        if [[ -L "$target" ]]; then
            dest="$(readlink "$target" 2>/dev/null || true)"
            if [[ ! -e "$target" ]]; then
                _d_err "$target ->" "BROKEN ($dest)"
                (( ++broken_links ))
            elif [[ "$dest" == /nix/store/* ]]; then
                print -rP -- "  ${CO[warn]}${ICON[nix]}${CO[off]} ${target//\%/%%} -> ${CO[dim]}(nix store: ${dest//\%/%%})${CO[off]}"
            else
                _d_ok "$target ->" "$dest"
            fi
        elif [[ -e "$target" ]]; then
            _d_warn "$target" "(unlinked physical file)"
        else
            _d_skip "$target" "absent"
        fi
    done

    local zcomp_dir="$CONFIG_DIR/zsh/completions"
    if [[ -d "$zcomp_dir" ]]; then
        local -a comp_files=( "$zcomp_dir"/_*(N.) )
        _d_ok "zsh completions:" "${#comp_files} entries"
    fi

    print ""
    local has_errors=false
    if (( ${#missing_bins} > 0 )); then
        log_warn "missing ${#missing_bins} packages: ${missing_bins[*]}"
        has_errors=true
    fi
    if [[ "$path_has_local" != "true" ]]; then
        log_warn "$bin_dir is missing from PATH; your cli shortcuts won't resolve by name."
        has_errors=true
    fi
    if (( ${#missing_cli} > 0 )); then
        log_warn "broken/unlinked ${#missing_cli} cli tools (run ./install.zsh --links): ${missing_cli[*]}"
        has_errors=true
    fi
    if (( ${#missing_fonts} > 0 )); then
        log_warn "missing ${#missing_fonts} fonts: ${missing_fonts[*]}"
        has_errors=true
    fi
    if (( broken_links > 0 )); then
        log_warn "spotted $broken_links broken config symlink(s)."
        has_errors=true
    fi

    if [[ "$has_errors" == "true" ]]; then
        return 1
    fi

    log_ok "clean bill of health! packages, path, clis, fonts, and links all check out."
    return 0
}

show_help() {
    cat <<'EOF'
usage: ./install.zsh [options]

modes:
  -i, --interactive, -c, --custom  guided configuration wizard (default)
  -a, --all                        full sync (rebuild + backup + links + theme)
  -l, --links                      symlink dotfiles, gtk dirs, and ~/.local/bin clis only
  -g, --gnome                      apply gnome dconf layout & reload shell theme
  -r, --rebuild                    run nixos-rebuild switch
  -u, --update                     git pull, relink configs, reload shell
      --doctor, --check            check packages, PATH, clis, fonts, and config links
      --reload                     reload active desktop shell (hyprland/qs or gnome)
      --fetch-wp                   fetch a random wallpaper from wallhaven & theme
  -h, --help                       show this message

flags:
  -n, --dry-run                    simulate actions without touching disk
  --backup                         force backup of unlinked directories
  --no-backup                      skip backup
  --dots=<d1,d2,...>               link specific dotfiles (also accepts: --dots d1,d2)
  --host=<name>                    override flake host target for nixos-rebuild
  --no-theme                       skip wallpaper and matugen step
  --no-reload                      skip compositor and shell reload
  --icons=auto|nerd|ascii          icon set for this run (--ascii / --nerd are shortcuts)
  --set KEY=VALUE                  save a default in ~/.config/dotfiles-installer.conf, then exit
                                     icons=auto|nerd|ascii   color=auto|never
                                   (env: NO_NERD_FONT=1, NO_COLOR=1)
EOF
}

main() {
    local opt_mode="menu"
    local opt_backup=""
    local opt_theme=""
    local opt_reload=""
    local opt_dots_set=false
    local -a opt_dots=()
    local -a opt_sets=()

    while (( $# > 0 )); do
        case "$1" in
            -a|--all)                     opt_mode="all"; APPLY_GNOME=true; shift ;;
            -u|--update)                  opt_mode="update"; shift ;;
            -l|--links)                   opt_mode="links"; shift ;;
            -g|--gnome)                   opt_mode="gnome"; APPLY_GNOME=true; shift ;;
            -r|--rebuild)                 opt_mode="rebuild"; shift ;;
            -i|--interactive|-c|--custom) opt_mode="custom"; shift ;;
            --doctor|--check)             opt_mode="doctor"; shift ;;
            --reload)                     opt_mode="reload"; shift ;;
            --fetch-wp)                   FETCH_WP=true; [[ "$opt_mode" == "menu" ]] && opt_mode="fetch_wp"; shift ;;
            -n|--dry-run)                 DRY_RUN=true; shift ;;
            --backup)                     opt_backup=true; shift ;;
            --no-backup)                  opt_backup=false; shift ;;
            --no-theme)                   opt_theme=false; shift ;;
            --no-reload)                  opt_reload=false; shift ;;
            --ascii)                      OPT_ICONS=ascii; shift ;;
            --nerd)                       OPT_ICONS=nerd; shift ;;
            --icons=*)                    OPT_ICONS="${(L)1#*=}"; shift ;;
            --set=*)                      opt_sets+=( "${1#*=}" ); shift ;;
            --set)
                if (( $# < 2 )); then log_err "--set needs KEY=VALUE."; exit 1; fi
                opt_sets+=( "$2" ); shift 2
                ;;
            --host=*)
                OPT_HOST="${1#*=}"
                if [[ ! "$OPT_HOST" =~ '^[A-Za-z0-9._-]+$' ]]; then
                    log_err "invalid --host value '$OPT_HOST'."
                    exit 1
                fi
                shift
                ;;
            --host)
                if (( $# < 2 )); then log_err "--host needs a hostname."; exit 1; fi
                OPT_HOST="$2"
                if [[ ! "$OPT_HOST" =~ '^[A-Za-z0-9._-]+$' ]]; then
                    log_err "invalid --host value '$OPT_HOST'."
                    exit 1
                fi
                shift 2
                ;;
            --dots=*)
                local val="${1#*=}"
                opt_dots_set=true
                opt_dots=( ${(s:,:)val} )
                shift
                ;;
            --dots)
                if (( $# < 2 )); then log_err "--dots needs an argument."; exit 1; fi
                opt_dots_set=true
                opt_dots=( ${(s:,:)2} )
                shift 2
                ;;
            -h|--help) show_help; exit 0 ;;
            *)
                log_err "never heard of '$1'."
                show_help
                exit 1
                ;;
        esac
    done

    case "$OPT_ICONS" in
        ""|auto|nerd|ascii) ;;
        *) OPT_ICONS=""; _init_styling; log_err "--icons must be auto, nerd or ascii."; exit 1 ;;
    esac
    _init_styling     # --icons/--ascii/--nerd may have changed the icon set
    if [[ -n "$SETTINGS_WARN" ]]; then log_warn "${SETTINGS_WARN%$'\n'}"; fi

    # checked after parsing so `--help` still works for everyone (including root)
    if (( EUID == 0 )); then
        log_err "put the root badge away — run this as your normal user (we'll ask for sudo only when nixos needs it)."
        exit 1
    fi

    if (( ${#opt_sets} > 0 )); then
        local kv
        for kv in "${opt_sets[@]}"; do
            apply_setting "$kv" || exit 1
        done
        if [[ "$opt_mode" == "menu" ]]; then exit 0; fi     # `--set` on its own just saves and leaves
    fi

    if [[ "$opt_dots_set" == "true" ]]; then
        # tolerate "--dots=zsh, hypr" and duplicates
        local -aU clean_dots=()
        local dd
        for dd in "${opt_dots[@]}"; do
            dd="${dd##[[:space:]]#}"; dd="${dd%%[[:space:]]#}"
            if [[ -n "$dd" ]]; then clean_dots+=( "$dd" ); fi
        done
        opt_dots=( "${clean_dots[@]}" )
        if (( ${#opt_dots} == 0 )); then
            log_err "--dots can't be empty."
            exit 1
        fi
        validate_dot_targets "${opt_dots[@]}"
    fi

    print -rP -- "${CO[info]}${ICON[hdr]} dotfiles installer (hyprland + gnome)${CO[off]}"
    if [[ "$DRY_RUN" == "true" ]]; then
        log_warn "dry-run mode enabled. strictly window shopping — nothing gets modified."
    fi
    verify_nixos

    if [[ "$opt_mode" == "menu" ]]; then
        print ""
        print "pick your poison:"
        print -rP -- "  1) ${CO[info]}${ICON[m_custom]}${CO[off]} custom wizard (pick dotfiles, backups, symlinks)"
        print -rP -- "  2) ${CO[info]}${ICON[m_all]}${CO[off]} full sync (nixos-rebuild + backup + symlinks + theme)"
        print -rP -- "  3) ${CO[info]}${ICON[m_links]}${CO[off]} symlink dotfiles & ~/.local/bin clis only"
        print -rP -- "  4) ${CO[info]}${ICON[m_gnome]}${CO[off]} apply gnome dconf profile & reload shell theme"
        print -rP -- "  5) ${CO[info]}${ICON[m_rebuild]}${CO[off]} rebuild nixos"
        print -rP -- "  6) ${CO[info]}${ICON[m_update]}${CO[off]} update dotfiles (git pull + sync + reload)"
        print -rP -- "  7) ${CO[info]}${ICON[m_doctor]}${CO[off]} doctor diagnostic check"
        print -rP -- "  8) ${CO[info]}${ICON[m_reload]}${CO[off]} reload active shell (hyprland/quickshell or gnome)"
        print -rP -- "  9) ${CO[info]}${ICON[m_wall]}${CO[off]} fetch wallhaven wallpaper & apply theme"
        print -rP -- " 10) ${CO[info]}${ICON[m_bail]}${CO[off]} bail"
        print -rn "choice [1-10, default 1]: "

        local choice=""
        if [[ -t 0 ]]; then
            read -r choice || { print ""; exit 0; }
        elif { : </dev/tty } 2>/dev/null; then
            read -r choice </dev/tty || { print ""; exit 0; }
        else
            choice="1"
        fi
        choice="${choice:-1}"

        case "$choice" in
            1) opt_mode="custom" ;;
            2) opt_mode="all"; APPLY_GNOME=true ;;
            3) opt_mode="links" ;;
            4) opt_mode="gnome"; APPLY_GNOME=true ;;
            5) opt_mode="rebuild" ;;
            6) opt_mode="update" ;;
            7) opt_mode="doctor" ;;
            8) opt_mode="reload" ;;
            9) opt_mode="fetch_wp"; FETCH_WP=true ;;
            10|q|Q) print "peace out."; exit 0 ;;
            *) log_warn "not on the menu; sending you to the custom wizard."; opt_mode="custom" ;;
        esac
    fi

    if [[ "$opt_mode" == "links" ]]; then
        opt_theme="${opt_theme:-false}"
        opt_reload="${opt_reload:-false}"
    else
        opt_theme="${opt_theme:-true}"
        opt_reload="${opt_reload:-true}"
    fi

    case "$opt_mode" in
        doctor)
            doctor_check
            ;;
        reload)
            reload_shell
            ;;
        rebuild)
            rebuild_nixos
            ;;
        gnome)
            setup_directories_and_permissions
            if [[ -x "$DOTS_DIR/gnome/apply.zsh" ]] && (( $+commands[dconf] )); then
                run_gnome_apply
                if [[ "$opt_reload" == "true" && -x "$DOTS_DIR/matugen/post-hook-scripts/ptyxis-theme-reload.zsh" ]]; then
                    execute_q "$DOTS_DIR/matugen/post-hook-scripts/ptyxis-theme-reload.zsh" || true
                fi
            else
                if [[ -x "$HOME/.local/bin/sync-gnome-wallpapers" ]]; then
                    execute_q "$HOME/.local/bin/sync-gnome-wallpapers" --clean || true
                fi
                [[ "$opt_reload" == "true" ]] && reload_shell
            fi
            ;;
        update)
            log_step "updating repository..."
            if [[ -d "$DOTS_DIR/.git" ]] && (( $+commands[git] )); then
                local -a pull_cmd=( git -C "$DOTS_DIR" pull --ff-only )
                # Check tracked files only so generated *.zwc bytecode doesn't lock us out.
                if [[ -n "$(git -C "$DOTS_DIR" -c core.fileMode=false status --porcelain --untracked-files=no 2>/dev/null)" ]]; then
                    log_warn "tracked files in $DOTS_DIR have uncommitted edits."
                    if has_tty && ask_yn "run git pull --rebase --autostash anyway?" "N"; then
                        pull_cmd=( git -C "$DOTS_DIR" pull --rebase --autostash )
                    else
                        log_err "commit or stash your edits before running --update."
                        exit 1
                    fi
                fi
                if ! execute "${pull_cmd[@]}"; then
                    log_err "git pull hit a wall. sort out git manually before syncing."
                    exit 1
                fi
            else
                log_warn "$DOTS_DIR isn't a git checkout (or git is missing); nothing to pull, relinking only."
            fi
            local -a update_targets=( "${ALL_DOTFILES[@]}" )
            (( ${#opt_dots} > 0 )) && update_targets=( "${opt_dots[@]}" )
            setup_directories_and_permissions
            link_selected_configurations "${update_targets[@]}"
            [[ "$opt_dots_set" != "true" ]] && link_micro_config
            [[ "$opt_theme" == "true" ]] && initial_theming true
            [[ "$opt_reload" == "true" ]] && reload_shell
            log_ok "update finished."
            ;;
        fetch_wp)
            setup_directories_and_permissions
            FETCH_WP=true
            [[ "$opt_theme" == "true" ]] && initial_theming
            [[ "$opt_reload" == "true" ]] && reload_shell
            ;;
        custom)
            log_step "interactive configuration wizard"

            local do_rebuild=false do_links=false
            if ask_yn "run nixos rebuild first?" "N"; then
                do_rebuild=true
            fi

            if [[ -z "$opt_backup" ]]; then
                if ask_yn "backup unlinked folders in ~/.config first?" "Y"; then
                    opt_backup=true
                else
                    opt_backup=false
                fi
            fi

            if (( ${#opt_dots} > 0 )); then
                do_links=true
            elif ask_yn "symlink dotfiles into ~/.config?" "Y"; then
                do_links=true
                print ""
                local chosen_raw="" pick_rc=0
                chosen_raw=$(select_multi "select config targets" "${ALL_DOTFILES[@]}") || pick_rc=$?
                if (( pick_rc == 130 )); then
                    log_warn "selection cancelled. skipping symlinks."
                    do_links=false
                elif [[ -n "$chosen_raw" ]]; then
                    opt_dots=( ${(f)chosen_raw} )
                else
                    log_info "nothing picked; skipping symlinks and backup."
                    do_links=false
                fi
            fi

            if [[ "$(detect_desktop)" == "gnome" ]]; then
                ask_yn "apply gnome dconf layout (backs up current dconf first)?" "Y" && APPLY_GNOME=true
            elif ask_yn "apply gnome dconf layout (gnome/apply.zsh)?" "N"; then
                APPLY_GNOME=true
            fi

            if [[ "$opt_theme" != "false" ]]; then
                if ask_yn "generate matugen palette from wallpaper?" "Y"; then
                    opt_theme=true
                    if [[ "$FETCH_WP" != "true" ]] && ask_yn "phone wallhaven for a random new wallpaper?" "N"; then
                        FETCH_WP=true
                    fi
                else
                    opt_theme=false
                fi
            fi

            if [[ "$opt_reload" != "false" ]]; then
                if ask_yn "reload active desktop shell when done?" "Y"; then
                    opt_reload=true
                else
                    opt_reload=false
                fi
            fi

            setup_directories_and_permissions
            if [[ "$do_rebuild" == "true" ]]; then
                rebuild_nixos || log_warn "rebuild skipped or stumbled, pushing forward anyway."
            fi
            if [[ "$opt_backup" == "true" && "$do_links" == "true" ]] && (( ${#opt_dots} > 0 )); then
                backup_selected "${opt_dots[@]}"
            fi
            if [[ "$do_links" == "true" ]] && (( ${#opt_dots} > 0 )); then
                link_selected_configurations "${opt_dots[@]}"
                [[ "$opt_dots_set" != "true" ]] && link_micro_config
            fi
            [[ "$opt_theme" == "true" ]] && initial_theming
            [[ "$opt_reload" == "true" ]] && reload_shell
            ;;
        all)
            local -a all_targets=( "${ALL_DOTFILES[@]}" )
            (( ${#opt_dots} > 0 )) && all_targets=( "${opt_dots[@]}" )
            setup_directories_and_permissions
            rebuild_nixos || log_warn "rebuild skipped or stumbled, pushing forward anyway."
            [[ "$opt_backup" != "false" ]] && backup_selected "${all_targets[@]}"
            link_selected_configurations "${all_targets[@]}"
            [[ "$opt_dots_set" != "true" ]] && link_micro_config
            [[ "$opt_theme" == "true" ]] && initial_theming
            [[ "$opt_reload" == "true" ]] && reload_shell
            ;;
        links)
            setup_directories_and_permissions
            if (( ${#opt_dots} == 0 )); then
                local chosen_raw="" pick_rc=0
                chosen_raw=$(select_multi "select config targets" "${ALL_DOTFILES[@]}") || pick_rc=$?
                if (( pick_rc == 130 )); then
                    log_warn "selection cancelled. skipping symlinks."
                elif [[ -n "$chosen_raw" ]]; then
                    opt_dots=( ${(f)chosen_raw} )
                else
                    log_info "nothing picked; skipping symlinks."
                fi
            fi
            if (( ${#opt_dots} > 0 )); then
                [[ "$opt_backup" == "true" ]] && backup_selected "${opt_dots[@]}"
                link_selected_configurations "${opt_dots[@]}"
            fi
            [[ "$opt_dots_set" != "true" ]] && link_micro_config
            [[ "$opt_theme" == "true" ]] && initial_theming
            [[ "$opt_reload" == "true" ]] && reload_shell
            ;;
    esac

    print ""
    log_ok "all done. nothing exploded."
}

main "$@"
exit $?
