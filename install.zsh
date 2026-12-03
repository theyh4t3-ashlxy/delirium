#!/usr/bin/env zsh
# Bootstrap and manage Quickshell dotfiles on NixOS without lighting anything on fire.

# Sanitize environment before parsing functions so ~/.zshenv can't prank us
unalias -m '*' 2>/dev/null || true
emulate -R zsh
setopt ERR_EXIT NO_UNSET PIPE_FAIL EXTENDED_GLOB

if [[ -z "${HOME:-}" || ! -d "$HOME" ]]; then
    print -u2 "HOME is missing or invalid. Refusing to improvise."
    exit 1
fi

ORIG_PATH="${PATH:-}"
DOTS_DIR="${0:A:h}"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}"
WALLPAPER_DIR="$HOME/.wallpapers"
BACKUP_DIR="$CACHE_DIR/dotfiles-backups"

# Make sure ~/.local/bin takes precedence inside this run
export PATH="$HOME/.local/bin:$ORIG_PATH"

DRY_RUN=false
FETCH_WP=false
APPLY_GNOME=false

# Clean up temporary downloads on exit or interruption
typeset -ga _TMP_PATHS=()
cleanup_tmp() {
    local p
    for p in "${_TMP_PATHS[@]}"; do
        [[ -e "$p" || -L "$p" ]] && rm -rf -- "$p" 2>/dev/null || true
    done
}
trap 'cleanup_tmp' EXIT
trap 'cleanup_tmp; print -rP -- $'\''\n'\''"%F{203}󰅚 Aborted by user. Nothing caught fire.%f" >&2; exit 130' INT TERM

if [[ ! -f "${0:A}" || "${DOTS_DIR:A}" == "${CONFIG_DIR:A}" ]]; then
    print -u2 "Run this script directly from the dotfiles repo (not piped, and not inside ~/.config itself)."
    exit 1
fi

# Discover repo config folders, skipping non-~/.config directories
ALL_DOTFILES=( "$DOTS_DIR"/*(/N:t) )
ALL_DOTFILES=( ${ALL_DOTFILES:#(wallpapers|gnome|nixos|pkgs|scripts|docs|modules|hosts|assets|nix)} )

# Logging helpers escape '%' so URLs or weird filenames can't inject prompt escapes
log_info() { print -rP -- "%F{141}󰄛%f ${1//\%/%%}" }
log_ok()   { print -rP -- "%F{120}󰄲%f ${1//\%/%%}" }
log_warn() { print -rP -- "%F{221}󰀦%f ${1//\%/%%}" }
log_err()  { print -rP -- "%F{203}󰅚%f ${1//\%/%%}" >&2 }
log_step() { print -rP -- $'\n'"%F{117}󰁕%f %B${1//\%/%%}%b" }
log_dry()  { print -rP -- "%F{244}[dry-run]%f %F{141}${1//\%/%%}%f" }

has_tty() {
    [[ -t 0 ]] || { : </dev/tty } 2>/dev/null
}

read_line_tty() {
    local var_name="$1"
    local val=""
    if [[ -t 0 ]]; then
        read -r val || return 1
    elif { : </dev/tty } 2>/dev/null; then
        read -r val </dev/tty || return 1
    else
        return 2
    fi
    typeset -g "$var_name=$val"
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
    "$@" >/dev/null 2>&1 &!
}

detect_desktop() {
    local desk="${(L)XDG_CURRENT_DESKTOP:-}"
    if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || [[ "$desk" == *hyprland* ]]; then
        print -r -- "hyprland"
    elif [[ "$desk" == *gnome* ]]; then
        print -r -- "gnome"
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
        print -rnP -- "%F{141}󰄛%f ${msg} %F{244}[Y/n]:%f "
    else
        print -rnP -- "%F{141}󰄛%f ${msg} %F{244}[y/N]:%f "
    fi

    if [[ -t 0 ]]; then
        read -r ans || { print ""; return 1; }
    elif { : </dev/tty } 2>/dev/null; then
        read -r ans </dev/tty || { print ""; return 1; }
    else
        ans="$default_ans"
        print -r -- "$ans"
    fi

    ans="${ans:-$default_ans}"
    [[ "$ans" == [yY]* ]]
}

verify_nixos() {
    if [[ -f /etc/NIXOS ]] || grep -qsE '^ID=["'\'']?nixos["'\'']?$' /etc/os-release 2>/dev/null; then
        log_ok "NixOS environment verified."
    else
        log_warn "This system is not NixOS. Proceed at your own risk."
    fi
}

# Fetch via HTTPS only, writing to a temp file we can validate before moving
https_fetch_to() {
    local url="$1"
    local dest_tmp="$2"
    local max_time="${3:-25}"

    [[ "$url" == https://* ]] || return 1

    if (( $+commands[curl] )); then
        curl -fsSL \
            --proto '=https' --proto-redir '=https' \
            --connect-timeout 8 --max-time "$max_time" \
            --max-filesize 52428800 \
            "$url" -o "$dest_tmp" 2>/dev/null
    elif (( $+commands[wget] )); then
        wget -q --https-only --timeout="$max_time" --tries=2 \
            -O "$dest_tmp" "$url" 2>/dev/null
    else
        return 1
    fi
}

is_valid_image() {
    local f="$1"
    [[ -s "$f" ]] || return 1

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

# Fetch a random SFW wallpaper from Wallhaven and return its path in $REPLY
fetch_wallhaven_wallpaper() {
    REPLY=""
    log_step "Fetching wallpaper from Wallhaven..."
    execute mkdir -p "$WALLPAPER_DIR"/{live,wallhaven}

    local wh_dir="$WALLPAPER_DIR/wallhaven"
    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "Query Wallhaven API (HTTPS) -> download random wallpaper to $wh_dir"
        REPLY="$wh_dir/dry_run_wallpaper.png"
        return 0
    fi

    if ! (( $+commands[curl] || $+commands[wget] )); then
        log_warn "Neither curl nor wget found; checking local cache..."
    elif ! (( $+commands[jq] || $+commands[python3] )); then
        log_warn "Neither jq nor python3 found to parse API JSON; checking local cache..."
    else
        log_info "Querying Wallhaven API (categories=100, purity=100)..."
        local seed="${RANDOM}${RANDOM}"
        local api_url="https://wallhaven.cc/api/v1/search?sorting=random&seed=${seed}&categories=100&purity=100"
        local json_payload=""

        if (( $+commands[curl] )); then
            json_payload=$(curl -fsSL --proto '=https' --proto-redir '=https' \
                --connect-timeout 8 --max-time 15 "$api_url" 2>/dev/null || true)
        else
            json_payload=$(wget -q --https-only --timeout=15 --tries=1 -O - "$api_url" 2>/dev/null || true)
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
            local clean_url="${${img_url%%\?*}%%#*}"
            local img_name="${clean_url:t}"

            # Only trust Wallhaven HTTPS URLs and clean image filenames
            if [[ "$img_url" == https://([A-Za-z0-9-]##.)#wallhaven.cc/* ]] \
               && [[ "$img_name" == [A-Za-z0-9._-]##.(#i)(png|jpg|jpeg|webp) ]] \
               && [[ "$img_name" != .* ]]; then
                local target_file="$wh_dir/$img_name"

                if [[ -f "$target_file" ]] && is_valid_image "$target_file"; then
                    log_ok "Wallhaven wallpaper already cached -> $target_file"
                    REPLY="$target_file"
                    return 0
                fi

                log_info "Downloading Wallhaven wallpaper ($img_name)..."
                local tmp_img
                tmp_img=$(mktemp "$wh_dir/.dl.XXXXXX")
                _TMP_PATHS+=( "$tmp_img" )

                if https_fetch_to "$img_url" "$tmp_img" 30 && is_valid_image "$tmp_img"; then
                    mv -f -- "$tmp_img" "$target_file"
                    log_ok "Saved Wallhaven wallpaper -> $target_file"
                    REPLY="$target_file"
                    return 0
                else
                    rm -f -- "$tmp_img" 2>/dev/null || true
                    log_warn "Downloaded file failed image validation."
                fi
            else
                log_warn "Rejected unexpected Wallhaven image URL."
            fi
        fi
    fi

    log_warn "Wallhaven unreachable, rate-limited, or rejected. Checking local cache..."
    local -a cached=( "$WALLPAPER_DIR"/**/*.(#i)(png|jpg|jpeg|webp)(N.) )
    if (( ${#cached} > 0 )); then
        local chosen_wp="${cached[$(( RANDOM % ${#cached} + 1 ))]}"
        log_info "Using cached wallpaper -> $chosen_wp"
        REPLY="$chosen_wp"
        return 0
    fi

    log_err "Failed to acquire any wallpaper from Wallhaven or local cache."
    return 1
}

select_multi() {
    local header="$1"
    shift
    local -a items=( "$@" )
    local -aU chosen=()

    (( ${#items} == 0 )) && return 0

    if (( $+commands[fzf] )) && has_tty; then
        local raw=""
        if [[ -t 0 ]]; then
            raw=$(printf '%s\n' "${items[@]}" | fzf -m --header="[${header} | tab to toggle, enter to confirm]" --reverse --height=40% || true)
        else
            raw=$(printf '%s\n' "${items[@]}" | fzf -m --header="[${header} | tab to toggle, enter to confirm]" --reverse --height=40% </dev/tty || true)
        fi
        [[ -n "$raw" ]] && chosen=( ${(f)raw} )
    elif has_tty; then
        print -rP -- "%F{141}󰄛%f %B${header//\%/%%}%b:" >&2
        local i=1 it
        for it in "${items[@]}"; do
            print -r -- "  $i) $it" >&2
            (( ++i ))
        done
        print -rnP -- "%F{244}Enter comma-separated indices, 'all', or 'none' [default: all]:%f " >&2
        local inp=""
        if [[ -t 0 ]]; then
            read -r inp || { print "" >&2; return 0; }
        else
            read -r inp </dev/tty || { print "" >&2; return 0; }
        fi
        inp="${inp:-all}"
        case "${(L)inp}" in
            none|n|q) return 0 ;;
            all)      chosen=( "${items[@]}" ) ;;
            *)
                local -a indices=( ${(s:,:)inp} )
                local idx
                for idx in "${indices[@]}"; do
                    idx="${idx//[[:space:]]/}"
                    if [[ "$idx" == [0-9]## ]] && (( idx >= 1 && idx <= ${#items} )); then
                        chosen+=( "${items[$idx]}" )
                    fi
                done
                ;;
        esac
    else
        log_warn "No interactive TTY available for selection."
        return 1
    fi

    if (( ${#chosen} > 0 )); then
        print -rl -- "${chosen[@]}"
    fi
}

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
            log_err "Unknown or disallowed dotfile target: $d"
            return 1
        fi
    done
}

backup_selected() {
    local -a targets=( "$@" )
    if (( ${#targets} == 0 )); then
        targets=( "${ALL_DOTFILES[@]}" )
    fi

    log_info "Inspecting $CONFIG_DIR for unmanaged files to backup..."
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
            log_dry "tar -czf $target_archive -C $CONFIG_DIR ${existing_targets[*]}"
        else
            # Keep config backups private since tools sometimes leave tokens/URLs in ~/.config
            if ! ( umask 077 && tar -czf "$target_archive" -C "$CONFIG_DIR" -- "${existing_targets[@]}" ); then
                rm -f -- "$target_archive" 2>/dev/null || true
                log_err "Backup archive failed; aborting before modifying $CONFIG_DIR."
                return 1
            fi
            chmod 600 "$target_archive"
            log_ok "Archived ${#existing_targets} folder(s) -> $target_archive"
        fi
    else
        log_info "No unlinked physical configs found. Skipping backup."
    fi
}

rewrite_gtk_bookmarks() {
    local bm="$1"
    [[ -f "$bm" ]] || return 0

    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "rewrite file:///home/<user> entries -> file://$HOME in $bm"
        return 0
    fi

    local tmp_bm
    tmp_bm=$(mktemp "${bm:h}/.bm.XXXXXX")
    _TMP_PATHS+=( "$tmp_bm" )

    local line rest
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" == file:///home/[^/[:space:]]##([[:space:]]*|/*|) ]]; then
            rest="${line##file:///home/[^/[:space:]]##}"
            print -r -- "file://${HOME}${rest}"
        else
            print -r -- "$line"
        fi
    done < "$bm" > "$tmp_bm"

    chmod u+w "$bm" 2>/dev/null || true
    mv -f -- "$tmp_bm" "$bm"
}

link_selected_configurations() {
    local -a targets=( "$@" )
    if (( ${#targets} == 0 )); then
        log_info "No configs selected for symlinking."
        return 0
    fi

    validate_dot_targets "${targets[@]}"
    log_step "Symlinking configurations (${#targets} modules)..."
    execute mkdir -p "$CONFIG_DIR"

    local folder src target raw_dest resolved_dest item backup
    for folder in "${targets[@]}"; do
        src="$DOTS_DIR/$folder"
        target="$CONFIG_DIR/$folder"

        if [[ ! -d "$src" ]]; then
            log_warn "Source missing for $folder in $DOTS_DIR. Skipping."
            continue
        fi

        if [[ -L "$target" ]]; then
            raw_dest=$(readlink "$target" 2>/dev/null || true)
            resolved_dest=$(readlink -f "$target" 2>/dev/null || true)
            if [[ "$raw_dest" == /nix/store/* || "$resolved_dest" == /nix/store/* ]]; then
                log_warn "$target is managed by Nix (/nix/store)."
                if ! ask_yn "Force replace Nix-managed symlink for $folder?" "N"; then
                    log_info "Skipping $folder."
                    continue
                fi
            fi
        fi

        # Sync GTK directories as real folders for Flatpak compatibility
        if [[ "$folder" == "gtk-3.0" || "$folder" == "gtk-4.0" ]]; then
            if [[ -L "$target" ]]; then
                log_warn "Removing existing symlink at $target before creating real directory."
                execute rm -f -- "$target"
            elif [[ -e "$target" && ! -d "$target" ]]; then
                backup="${target}.stale.$(date +%s)"
                log_warn "Moving existing non-directory $target -> $backup"
                execute mv -- "$target" "$backup"
            fi

            execute mkdir -p "$target"
            if (( $+commands[rsync] )); then
                execute rsync -a --chmod=u+w \
                    --exclude='matugen.css' --exclude='colors.css' \
                    --exclude='servers' --exclude='gtk.css' --exclude='README.md' \
                    "$src/" "$target/"
            else
                for item in "$src"/*(N); do
                    [[ "${item:t}" == (matugen.css|colors.css|servers|gtk.css|README.md) ]] && continue
                    execute cp -r -- "$item" "$target/"
                    [[ "$DRY_RUN" == "true" ]] || chmod -R u+w -- "$target/${item:t}" 2>/dev/null || true
                done
            fi

            execute rm -f -- "$target/README.md"
            if [[ -f "$src/gtk.css" && ! -f "$target/gtk.css" ]]; then
                execute cp -f -- "$src/gtk.css" "$target/gtk.css"
                [[ "$DRY_RUN" == "true" ]] || chmod u+w -- "$target/gtk.css" 2>/dev/null || true
            fi

            rewrite_gtk_bookmarks "$target/bookmarks"
            log_ok "Synced $folder as real directory (Flatpak compatibility)."
            continue
        fi

        if [[ -L "$target" && "${target:A}" == "${src:A}" ]]; then
            log_ok "$folder already linked."
            continue
        fi

        if [[ -L "$target" ]]; then
            execute rm -f -- "$target"
        elif [[ -e "$target" ]]; then
            backup="${target}.stale.$(date +%s)"
            log_warn "Moving existing entry $target -> $backup"
            execute mv -- "$target" "$backup"
        fi

        execute ln -sfn -- "$src" "$target"
        log_ok "Linked $folder -> $target"
    done

    # Hook zsh config if the zsh module was linked
    if (( ${targets[(Ie)zsh]} )) && [[ -f "$DOTS_DIR/zsh/sources.zsh" ]]; then
        local zdot="${ZDOTDIR:-$HOME}"
        local zshrc="$zdot/.zshrc"
        local source_line='[[ -f "${XDG_CONFIG_HOME:-$HOME/.config}/zsh/sources.zsh" ]] && source "${XDG_CONFIG_HOME:-$HOME/.config}/zsh/sources.zsh"'
        local can_hook=true

        if [[ -L "$zshrc" ]]; then
            local raw_z resolved_z
            raw_z=$(readlink "$zshrc" 2>/dev/null || true)
            resolved_z=$(readlink -f "$zshrc" 2>/dev/null || true)
            if [[ "$raw_z" == /nix/store/* || "$resolved_z" == /nix/store/* ]]; then
                log_warn "$zshrc is a read-only Nix store symlink. Cannot append safely."
                log_info "Add this manually to your NixOS or Home Manager zsh config:"
                print -rP -- "      %F{117}${source_line//\%/%%}%f"
                can_hook=false
            fi
        fi

        if [[ "$can_hook" == "true" ]]; then
            if [[ "$DRY_RUN" == "true" ]]; then
                log_dry "append source hook to $zshrc"
            else
                mkdir -p "$zdot"
                touch "$zshrc"
                if ! grep -qsE '^[[:space:]]*[^#].*sources\.zsh' "$zshrc" 2>/dev/null; then
                    printf '\n# dotfiles hook\n%s\n' "$source_line" >> "$zshrc"
                    log_ok "Hooked $zshrc into sources.zsh"
                fi
            fi
        fi

        compile_zsh_configs
    fi
}

compile_zsh_configs() {
    local zdir="$DOTS_DIR/zsh"
    [[ -d "$zdir" ]] || return 0
    if [[ ! -w "$zdir" ]]; then
        log_warn "$zdir is read-only; skipping .zwc compilation."
        return 0
    fi
    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "zcompile -R $zdir/*.zsh"
        return 0
    fi

    # Prune orphaned .zwc files so deleted configs don't ghost-load
    local zwc
    for zwc in "$zdir"/*.zwc(N.); do
        [[ -f "${zwc%.zwc}" ]] || rm -f -- "$zwc"
    done

    local f count=0
    for f in "$zdir"/*.zsh(N.); do
        zcompile -R -- "$f" 2>/dev/null && (( ++count )) || true
    done
    log_ok "Compiled $count zsh modules into .zwc bytecode."
}

find_real_qs() {
    local bin_dir="$1"
    local candidate
    for candidate in \
        /run/current-system/sw/bin/qs \
        "/etc/profiles/per-user/${USER:-}/bin/qs" \
        "$HOME/.nix-profile/bin/qs"; do
        if [[ -x "$candidate" && "$candidate" != "$bin_dir/qs" ]]; then
            print -r -- "$candidate"
            return 0
        fi
    done

    local p
    for p in ${(s.:.)ORIG_PATH}; do
        [[ -z "$p" || "$p" == "$bin_dir" ]] && continue
        if [[ -x "$p/qs" ]]; then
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
        "sync-gnome-wallpapers" "$DOTS_DIR/gnome/sync-gnome-wallpapers"
    )

    local cmd src linked=0
    for cmd src in "${(@kv)cli_links}"; do
        if [[ -f "$src" ]]; then
            if [[ ! -x "$src" && -w "$src" ]]; then
                execute chmod +x -- "$src"
            fi
            execute ln -sfn -- "$src" "$bin_dir/$cmd"
            [[ "$DRY_RUN" == "true" ]] || (( ++linked )) || true
        else
            log_warn "Missing CLI target for $cmd ($src)"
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
            cat > "$tmp_qs" <<EOF
#!/usr/bin/env bash
export TZDIR="\${TZDIR:-/etc/zoneinfo}"
_qs_rules="quickshell.dbus.warning=false;quickshell.service.powerprofiles.warning=false;kf.iconthemes.warning=false;qt.svg.warning=false;qt.qpa.wayland.textinput.warning=false"
if [ -z "\${QT_LOGGING_RULES:-}" ]; then
    export QT_LOGGING_RULES="\$_qs_rules"
elif [[ "\$QT_LOGGING_RULES" != *"qt.qpa.wayland.textinput.warning=false"* ]]; then
    export QT_LOGGING_RULES="\$QT_LOGGING_RULES;\$_qs_rules"
fi
exec ${(q)real_qs} "\$@"
EOF
            chmod 755 -- "$tmp_qs"
            mv -f -- "$tmp_qs" "$bin_dir/qs"
        fi
    fi

    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "CLI symlinks previewed -> $bin_dir"
    else
        log_ok "Installed $linked user CLI commands -> $bin_dir"
    fi
}

setup_directories_and_permissions() {
    log_info "Setting up runtime and cache directories..."
    execute mkdir -p "$WALLPAPER_DIR"/{live,wallhaven}
    execute mkdir -p "$CACHE_DIR"/quickshell/{thumbnails,wallpapers,clip_thumbs}
    execute mkdir -p "$CACHE_DIR/zsh"
    execute mkdir -p "$DATA_DIR"/{quickshell/scratch,quicknav/marks,fonts,themes/Matugen/gnome-shell,color-schemes,org.gnome.Ptyxis/palettes,backgrounds,gnome-background-properties,zsh/plugins}
    execute mkdir -p "$HOME/.local/bin" "$HOME/.local/state/quickshell"
    execute mkdir -p "$BACKUP_DIR"
    [[ "$DRY_RUN" == "true" ]] || chmod 700 "$BACKUP_DIR"

    install_cli_bins

    # Prefer NixOS fonts.packages (material-symbols, font-awesome, etc.).
    # If falling back to curl, consider pinning commit SHAs + verifying SHA-256s.
    local font_dir="$DATA_DIR/fonts"
    local -A font_urls=(
        "MaterialSymbolsRounded.ttf"   "https://raw.githubusercontent.com/google/material-design-icons/master/variablefont/MaterialSymbolsRounded%5BFILL%2CGRAD%2Copsz%2Cwght%5D.ttf"
        "MaterialSymbolsOutlined.ttf"  "https://raw.githubusercontent.com/google/material-design-icons/master/variablefont/MaterialSymbolsOutlined%5BFILL%2CGRAD%2Copsz%2Cwght%5D.ttf"
        "MaterialSymbolsSharp.ttf"     "https://raw.githubusercontent.com/google/material-design-icons/master/variablefont/MaterialSymbolsSharp%5BFILL%2CGRAD%2Copsz%2Cwght%5D.ttf"
        "FontAwesome6Free-Solid.ttf"   "https://raw.githubusercontent.com/FortAwesome/Font-Awesome/6.x/webfonts/fa-solid-900.ttf"
        "FontAwesome6Free-Regular.ttf" "https://raw.githubusercontent.com/FortAwesome/Font-Awesome/6.x/webfonts/fa-regular-400.ttf"
        "SegoeIcons.ttf"               "https://github.com/bdlukaa/fluent_ui/raw/master/fonts/SegoeIcons.ttf"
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

    local fonts_updated=false font_file url fam line already_installed
    for font_file url in "${(@kv)font_urls}"; do
        fam="${font_exact_families[$font_file]:-}"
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

        log_info "Fetching $font_file..."
        if [[ "$DRY_RUN" == "true" ]]; then
            log_dry "https_fetch_to $url $font_dir/$font_file"
        elif (( $+commands[curl] || $+commands[wget] )); then
            local tmp_font
            tmp_font=$(mktemp "$font_dir/.font.XXXXXX")
            _TMP_PATHS+=( "$tmp_font" )
            if https_fetch_to "$url" "$tmp_font" 30 && is_valid_font "$tmp_font"; then
                mv -f -- "$tmp_font" "$font_dir/$font_file"
                fonts_updated=true
            else
                rm -f -- "$tmp_font" 2>/dev/null || true
                log_warn "Failed to download or validate $font_file"
            fi
        else
            log_warn "No curl/wget available to fetch $font_file"
        fi
    done

    if [[ "$fonts_updated" == "true" ]] && (( $+commands[fc-cache] )); then
        execute fc-cache -f "$font_dir" >/dev/null 2>&1 || true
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
            log_ok "Marked ${#need_chmod} helper scripts executable."
        fi
    fi
}

update_settings_wallpaper() {
    local cf="$1"
    local target_wp="$2"

    # Never mutate tracked files inside the git repo with local machine paths
    if [[ "${cf:A}" == "${DOTS_DIR:A}/"* ]]; then
        return 0
    fi

    mkdir -p "${cf:h}"
    local esc_wp="${target_wp//\\/\\\\}"
    esc_wp="${esc_wp//\"/\\\"}"

    if [[ ! -f "$cf" ]]; then
        print -r -- "currentWallpaper=\"${esc_wp}\"" > "$cf"
        return 0
    fi

    local tmp_cf
    tmp_cf=$(mktemp "${cf:h}/.conf.XXXXXX")
    _TMP_PATHS+=( "$tmp_cf" )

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
    mv -f -- "$tmp_cf" "$cf"
}

initial_theming() {
    log_step "Initializing wallpaper and color scheme..."

    if [[ -d "$DOTS_DIR/wallpapers" ]]; then
        local -a repo_wps=( "$DOTS_DIR"/wallpapers/*.(#i)(png|jpg|jpeg|webp)(N.) )
        local wp
        for wp in "${repo_wps[@]}"; do
            if [[ ! -e "$WALLPAPER_DIR/${wp:t}" ]]; then
                execute cp -- "$wp" "$WALLPAPER_DIR/${wp:t}"
            fi
        done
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

    if [[ -z "$target_wp" ]] || [[ "$DRY_RUN" != "true" && ! -f "$target_wp" ]]; then
        log_warn "No local wallpaper found in $WALLPAPER_DIR (pass --fetch-wp to pull one online). Skipping theme generation."
        return 0
    fi

    log_info "Active wallpaper -> $target_wp"

    local applied_via_wp=false
    if [[ -f "$DOTS_DIR/quickshell/scripts/wallpaper.py" ]] && (( $+commands[python3] && $+commands[matugen] )); then
        log_info "Scanning wallpapers & applying unified matugen theme..."
        execute python3 "$DOTS_DIR/quickshell/scripts/wallpaper.py" scan >/dev/null 2>&1 || true
        if execute python3 "$DOTS_DIR/quickshell/scripts/wallpaper.py" set "$target_wp" --mode dark --scheme scheme-smart >/dev/null 2>&1; then
            applied_via_wp=true
            log_ok "Unified wallpaper & matugen palette applied."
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
            log_dry "update currentWallpaper in $HOME/.local/state/quickshell/settings.conf"
        else
            update_settings_wallpaper "$HOME/.local/state/quickshell/settings.conf" "$target_wp" || true
        fi

        if (( $+commands[matugen] )); then
            log_info "Generating Material palette via matugen..."
            execute matugen image "$target_wp" -m "dark" -t "scheme-smart" --source-color-index 0 || log_warn "matugen exited with non-zero status."
            log_ok "Matugen dynamic scheme applied."
        else
            log_warn "matugen not found. Skipping palette generation."
        fi

        if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && (( $+commands[awww] )); then
            log_info "Applying wallpaper via awww..."
            if ! awww query >/dev/null 2>&1; then
                if (( $+commands[awww-daemon] )); then
                    execute_bg awww-daemon --format argb
                    [[ "$DRY_RUN" == "true" ]] || sleep 0.5
                else
                    log_warn "awww-daemon not found; skipping wallpaper output."
                fi
            fi
            execute awww img "$target_wp" --transition-type wipe --transition-step 90 --transition-duration 2 >/dev/null 2>&1 || true
            log_ok "Wallpaper applied to display outputs."
        fi
    fi

    if [[ -x "$HOME/.local/bin/sync-gnome-wallpapers" ]]; then
        execute "$HOME/.local/bin/sync-gnome-wallpapers" >/dev/null 2>&1 || true
        log_ok "Synced GNOME background picker XML."
    fi

    if [[ "$APPLY_GNOME" == "true" ]] && [[ -x "$DOTS_DIR/gnome/apply.zsh" ]] && (( $+commands[dconf] )); then
        log_info "Applying GNOME dconf profile & shell theme..."
        execute "$DOTS_DIR/gnome/apply.zsh" >/dev/null 2>&1 || log_warn "GNOME dconf apply skipped or partial."
        log_ok "GNOME dconf profile applied."
    fi
}

reload_shell() {
    log_step "Reloading active desktop shell & themes..."

    local desk
    desk="$(detect_desktop)"
    if [[ -z "${WAYLAND_DISPLAY:-}" && -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" && "$desk" == "unknown" ]]; then
        log_info "No active Wayland session detected. Skipping reload."
        return 0
    fi

    if [[ -x "$DOTS_DIR/matugen/post-hook-scripts/ptyxis-theme-reload.zsh" ]]; then
        execute "$DOTS_DIR/matugen/post-hook-scripts/ptyxis-theme-reload.zsh" >/dev/null 2>&1 || true
    fi

    if (( $+commands[hyprctl] )) && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
        execute hyprctl reload >/dev/null 2>&1 || true
        log_ok "Hyprland config reloaded."

        local qs_bin=""
        if [[ -x "$HOME/.local/bin/qs" ]]; then
            qs_bin="$HOME/.local/bin/qs"
        elif (( $+commands[qs] )); then
            qs_bin="$commands[qs]"
        fi

        if [[ -n "$qs_bin" ]]; then
            if [[ "$DRY_RUN" == "true" ]]; then
                log_dry "$qs_bin kill && wait for exit"
                if (( $+commands[uwsm] )); then
                    log_dry "uwsm app -- $qs_bin -d --no-duplicate"
                else
                    log_dry "$qs_bin -d --no-duplicate"
                fi
            else
                "$qs_bin" kill >/dev/null 2>&1 || true
                local wait_i=0
                while (( wait_i < 20 )) && pgrep -u "$EUID" -x 'qs|\.qs-wrapped|\.quickshell-wra|quickshell' >/dev/null 2>&1; do
                    sleep 0.1
                    (( ++wait_i ))
                done
                pkill -u "$EUID" -x 'qs|\.qs-wrapped|\.quickshell-wra|quickshell' 2>/dev/null || true
                sleep 0.1

                if (( $+commands[uwsm] )); then
                    execute_bg uwsm app -- "$qs_bin" -d --no-duplicate
                    log_ok "Quickshell reloaded (uwsm app -- qs -d)."
                else
                    execute_bg "$qs_bin" -d --no-duplicate
                    log_ok "Quickshell reloaded."
                fi
            fi
        fi
    elif [[ "$desk" == "gnome" ]]; then
        local hook
        for hook in gnome-theme-reload.zsh gtk-themes-reload.zsh qt-kde-theme-reload.zsh; do
            if [[ -x "$DOTS_DIR/matugen/post-hook-scripts/$hook" ]]; then
                execute "$DOTS_DIR/matugen/post-hook-scripts/$hook" >/dev/null 2>&1 || true
            fi
        done
        log_ok "GNOME Shell, GTK, Qt, and Ptyxis themes reloaded."
    fi
}

rebuild_nixos() {
    log_step "Triggering NixOS rebuild..."
    if ! (( $+commands[nixos-rebuild] )); then
        log_err "nixos-rebuild not found."
        return 1
    fi

    local sudo_flag="--sudo"
    local nr_help
    nr_help=$(nixos-rebuild --help 2>&1 || true)
    if [[ "$nr_help" != *"--sudo"* ]] && [[ "$nr_help" == *"--use-remote-sudo"* ]]; then
        sudo_flag="--use-remote-sudo"
    fi

    local -a rebuild_cmd=( nixos-rebuild switch "$sudo_flag" )

    if [[ -f "$DOTS_DIR/flake.nix" ]]; then
        local host="${HOST:-$(uname -n 2>/dev/null || true)}"
        if [[ -z "$host" || "$host" == "localhost" ]]; then
            log_warn "Generic localhost detected; using flake 'default' output."
            host="default"
        fi
        log_info "Detected flake in $DOTS_DIR (target: ${host})"
        rebuild_cmd=( nixos-rebuild switch "$sudo_flag" --flake "$DOTS_DIR#${host}" )
    elif [[ -f /etc/nixos/flake.nix ]]; then
        log_info "Detected flake in /etc/nixos"
        rebuild_cmd=( nixos-rebuild switch "$sudo_flag" --flake /etc/nixos )
    elif [[ -f /etc/nixos/configuration.nix ]]; then
        log_info "Detected /etc/nixos/configuration.nix"
    else
        log_warn "No flake.nix or /etc/nixos/configuration.nix found."
    fi

    log_info "Executing: ${rebuild_cmd[*]}"
    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "${rebuild_cmd[*]}"
        return 0
    fi

    if "${rebuild_cmd[@]}"; then
        log_ok "NixOS rebuild completed."
    else
        log_err "nixos-rebuild failed."
        return 1
    fi
}

doctor_check() {
    log_step "Running system diagnostics..."
    local desk
    desk="$(detect_desktop)"
    log_info "Active desktop: $desk"

    local -a missing_bins=()
    local -a missing_cli=()
    local -a missing_fonts=()
    local -a core_bins=(
        matugen kitty zsh wl-copy brightnessctl playerctl
        python3 micro eza zoxide fzf bat rg fd curl jq ptyxis fanctl
    )
    local -a hypr_bins=(Hyprland uwsm awww mpvpaper hyprpicker cliphist)
    local -a gnome_bins=(gnome-shell dconf gsettings gnome-control-center)

    local b
    for b in "${core_bins[@]}"; do
        if (( $+commands[$b] )); then
            print -rP -- "  %F{120}󰄲%f ${b}: %F{244}${commands[$b]//\%/%%}%f"
        else
            print -rP -- "  %F{203}󰅚%f ${b}: %BMISSING%b"
            missing_bins+=( "$b" )
        fi
    done

    print ""
    log_info "Checking Hyprland / Quickshell stack..."
    for b in "${hypr_bins[@]}"; do
        if (( $+commands[$b] )); then
            print -rP -- "  %F{120}󰄲%f ${b}: %F{244}${commands[$b]//\%/%%}%f"
        elif [[ "$desk" == "gnome" ]]; then
            print -rP -- "  %F{244}󰄲 ${b}: absent (inactive on GNOME)%f"
        else
            print -rP -- "  %F{203}󰅚%f ${b}: %BMISSING%b"
            missing_bins+=( "$b" )
        fi
    done

    if (( $+commands[qs] || $+commands[quickshell] )); then
        local qs_bin="${commands[qs]:-$commands[quickshell]}"
        print -rP -- "  %F{120}󰄲%f quickshell: %F{244}${qs_bin//\%/%%}%f"
    elif [[ "$desk" == "gnome" ]]; then
        print -rP -- "  %F{244}󰄲 quickshell: absent (inactive on GNOME)%f"
    else
        print -rP -- "  %F{203}󰅚%f quickshell: %BMISSING%b"
        missing_bins+=( "quickshell" )
    fi

    print ""
    log_info "Checking GNOME stack..."
    for b in "${gnome_bins[@]}"; do
        if (( $+commands[$b] )); then
            print -rP -- "  %F{120}󰄲%f ${b}: %F{244}${commands[$b]//\%/%%}%f"
        elif [[ "$desk" == "hyprland" ]]; then
            print -rP -- "  %F{244}󰄲 ${b}: absent (inactive on Hyprland)%f"
        else
            print -rP -- "  %F{203}󰅚%f ${b}: %BMISSING%b"
            missing_bins+=( "$b" )
        fi
    done

    print ""
    log_info "Checking ~/.local/bin user CLIs & PATH..."
    local bin_dir="$HOME/.local/bin"
    local path_has_local=false
    if [[ ":$ORIG_PATH:" == *":$bin_dir:"* ]]; then
        path_has_local=true
        print -rP -- "  %F{120}󰄲%f PATH includes ${bin_dir//\%/%%}"
    else
        print -rP -- "  %F{221}󰀦%f ${bin_dir//\%/%%} is NOT in your shell PATH (set environment.localBinInPath = true on NixOS)"
    fi

    local -a user_clis=(cli wp shot pick net pwr session wx clip sync-gnome-wallpapers)
    for b in "${user_clis[@]}"; do
        if [[ -x "$bin_dir/$b" ]]; then
            print -rP -- "  %F{120}󰄲%f ${b}: %F{244}${bin_dir//\%/%%}/${b}%f"
        else
            print -rP -- "  %F{221}󰀦%f ${b}: %BNOT LINKED%b"
            missing_cli+=( "$b" )
        fi
    done

    print ""
    log_info "Checking fonts..."
    local -a font_lines=()
    if (( $+commands[fc-list] )); then
        font_lines=( ${(f)"$(fc-list : family 2>/dev/null || true)"} )
    fi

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
            print -rP -- "  %F{120}󰄲%f ${label} detected"
        else
            print -rP -- "  %F{203}󰅚%f ${label} missing"
            missing_fonts+=( "$label" )
        fi
    done

    print ""
    log_info "Checking config links..."
    local l target dest broken_links=0
    for l in "${ALL_DOTFILES[@]}"; do
        target="$CONFIG_DIR/$l"
        if [[ -L "$target" ]]; then
            dest="$(readlink "$target" 2>/dev/null || true)"
            if [[ ! -e "$target" ]]; then
                print -rP -- "  %F{203}󰅚%f ${target//\%/%%} -> %F{203}BROKEN (${dest//\%/%%})%f"
                (( ++broken_links ))
            elif [[ "$dest" == /nix/store/* ]]; then
                print -rP -- "  %F{221}󰄲%f ${target//\%/%%} -> %F{244}(Nix store: ${dest//\%/%%})%f"
            else
                print -rP -- "  %F{120}󰄲%f ${target//\%/%%} -> %F{244}${dest//\%/%%}%f"
            fi
        elif [[ -d "$target" ]]; then
            if [[ "$l" == "gtk-3.0" || "$l" == "gtk-4.0" ]]; then
                print -rP -- "  %F{120}󰄲%f ${target//\%/%%} (synced directory)"
            else
                print -rP -- "  %F{221}󰀦%f ${target//\%/%%} (unlinked physical directory)"
            fi
        else
            print -rP -- "  %F{244}󰅚%f ${target//\%/%%} absent"
        fi
    done

    local zcomp_dir="${ZDOTDIR:-$CONFIG_DIR/zsh}/completions"
    if [[ -d "$zcomp_dir" ]]; then
        local -a comp_files=( "$zcomp_dir"/_*(N.) )
        print -rP -- "  %F{120}󰄲%f zsh completions: ${#comp_files} entries"
    fi

    print ""
    local has_errors=false
    if (( ${#missing_bins} > 0 )); then
        log_warn "Missing ${#missing_bins} packages: ${missing_bins[*]}"
        has_errors=true
    fi
    if [[ "$path_has_local" != "true" ]]; then
        log_warn "$bin_dir is missing from PATH; CLI tools won't resolve by name."
        has_errors=true
    fi
    if (( ${#missing_cli} > 0 )); then
        log_warn "Unlinked ${#missing_cli} CLI tools (run ./install.zsh --links): ${missing_cli[*]}"
        has_errors=true
    fi
    if (( ${#missing_fonts} > 0 )); then
        log_warn "Missing ${#missing_fonts} fonts: ${missing_fonts[*]}"
        has_errors=true
    fi
    if (( broken_links > 0 )); then
        log_warn "Found $broken_links broken config symlink(s)."
        has_errors=true
    fi

    if [[ "$has_errors" == "true" ]]; then
        return 1
    fi

    log_ok "All core packages, CLI links, PATH, fonts, and configs verified."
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
  -u, --update                     git pull (--ff-only), relink configs, reload shell
      --doctor                     check packages, PATH, clis, fonts, and config links
      --reload                     reload active desktop shell (hyprland/qs or gnome)
      --fetch-wp                   fetch a random wallpaper from wallhaven & theme
  -h, --help                       show this message

flags:
  -n, --dry-run                    simulate actions without modifying files
  --backup                         force backup of unlinked directories
  --no-backup                      skip backup
  --dots=<d1,d2,...>               link specific dotfiles (also accepts: --dots d1,d2)
  --no-theme                       skip wallpaper and matugen step
  --no-reload                      skip compositor and shell reload
EOF
}

main() {
    if (( EUID == 0 )); then
        log_err "Do not run this script as root. Run it as your regular user."
        exit 1
    fi

    local opt_mode="menu"
    local opt_backup=""
    local opt_theme=""
    local opt_reload=""
    local opt_dots_set=false
    local -a opt_dots=()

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
            --dots=*)
                local val="${1#*=}"
                opt_dots_set=true
                opt_dots=( ${(s:,:)val} )
                shift
                ;;
            --dots)
                if (( $# < 2 )); then
                    log_err "--dots requires an argument."
                    exit 1
                fi
                opt_dots_set=true
                opt_dots=( ${(s:,:)2} )
                shift 2
                ;;
            -h|--help) show_help; exit 0 ;;
            *)
                log_err "Unrecognized option: $1"
                show_help
                exit 1
                ;;
        esac
    done

    if [[ "$opt_dots_set" == "true" ]]; then
        if (( ${#opt_dots} == 0 )); then
            log_err "--dots cannot be empty."
            exit 1
        fi
        validate_dot_targets "${opt_dots[@]}"
    fi

    print -rP -- "%F{141}󰄛 Dotfiles Installer (Hyprland + GNOME)%f"
    if [[ "$DRY_RUN" == "true" ]]; then
        log_warn "Dry-run mode enabled. Filesystem will not be modified."
    fi
    verify_nixos

    if [[ "$opt_mode" == "menu" ]]; then
        print ""
        print "Select an action:"
        print "  1) 󰚰 custom wizard (pick dotfiles, backups, symlinks)"
        print "  2) 󰏤 full sync (nixos-rebuild + backup + symlinks + theme)"
        print "  3) 󰌢 symlink dotfiles & ~/.local/bin clis only"
        print "  4) 󰍹 apply gnome dconf profile & reload shell theme"
        print "  5) 󰏖 rebuild nixos"
        print "  6) 󰑐 update dotfiles (git pull + sync + reload)"
        print "  7) 󰄲 doctor diagnostic check"
        print "  8) 󰁕 reload active shell (hyprland/quickshell or gnome)"
        print "  9) 󰋩 fetch wallhaven wallpaper & apply theme"
        print " 10) 󰅚 quit"
        print -rn "Choice [1-10, default 1]: "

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
            10|q|Q) print "Aborting."; exit 0 ;;
            *) log_warn "Invalid input. Defaulting to custom wizard."; opt_mode="custom" ;;
        esac
    fi

    # Set per-mode defaults only if user didn't pass --no-theme / --no-reload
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
            if [[ -x "$HOME/.local/bin/sync-gnome-wallpapers" ]]; then
                execute "$HOME/.local/bin/sync-gnome-wallpapers" >/dev/null 2>&1 || true
            fi
            if [[ -x "$DOTS_DIR/gnome/apply.zsh" ]] && (( $+commands[dconf] )); then
                execute "$DOTS_DIR/gnome/apply.zsh" || log_warn "GNOME dconf apply skipped or partial."
            fi
            [[ "$opt_reload" == "true" ]] && reload_shell
            ;;
        update)
            log_step "Updating repository..."
            if [[ -d "$DOTS_DIR/.git" ]] && (( $+commands[git] )); then
                if [[ -n "$(git -C "$DOTS_DIR" status --porcelain 2>/dev/null)" ]]; then
                    log_err "Working tree in $DOTS_DIR has uncommitted changes. Commit/stash before --update."
                    exit 1
                fi
                if ! execute git -C "$DOTS_DIR" pull --ff-only; then
                    log_err "Fast-forward git pull failed. Resolve manually before syncing."
                    exit 1
                fi
            fi
            local -a update_targets=( "${ALL_DOTFILES[@]}" )
            (( ${#opt_dots} > 0 )) && update_targets=( "${opt_dots[@]}" )
            setup_directories_and_permissions
            link_selected_configurations "${update_targets[@]}"
            [[ "$opt_theme" == "true" ]] && initial_theming
            [[ "$opt_reload" == "true" ]] && reload_shell
            log_ok "Update finished."
            ;;
        fetch_wp)
            setup_directories_and_permissions
            FETCH_WP=true
            [[ "$opt_theme" == "true" ]] && initial_theming
            [[ "$opt_reload" == "true" ]] && reload_shell
            ;;
        custom)
            log_step "Interactive configuration wizard"

            local do_rebuild=false do_links=false
            if ask_yn "Run NixOS rebuild first?" "N"; then
                do_rebuild=true
            fi

            if [[ -z "$opt_backup" ]]; then
                if ask_yn "Backup unlinked folders in ~/.config?" "Y"; then
                    opt_backup=true
                else
                    opt_backup=false
                fi
            fi

            if (( ${#opt_dots} > 0 )); then
                do_links=true
            elif ask_yn "Symlink dotfiles into ~/.config?" "Y"; then
                do_links=true
                print ""
                local chosen_raw
                chosen_raw=$(select_multi "select config targets" "${ALL_DOTFILES[@]}" || true)
                [[ -n "$chosen_raw" ]] && opt_dots=( ${(f)chosen_raw} )
            fi

            if [[ "$(detect_desktop)" == "gnome" ]]; then
                ask_yn "Apply GNOME dconf layout (backs up current dconf first)?" "Y" && APPLY_GNOME=true
            elif ask_yn "Apply GNOME dconf layout (gnome/apply.zsh)?" "N"; then
                APPLY_GNOME=true
            fi

            if [[ "$opt_theme" != "false" ]]; then
                if ask_yn "Generate matugen palette from wallpaper?" "Y"; then
                    opt_theme=true
                    if [[ "$FETCH_WP" != "true" ]] && ask_yn "Fetch a new random wallpaper from Wallhaven?" "N"; then
                        FETCH_WP=true
                    fi
                else
                    opt_theme=false
                fi
            fi

            if [[ "$opt_reload" != "false" ]]; then
                if ask_yn "Reload active desktop shell when done?" "Y"; then
                    opt_reload=true
                else
                    opt_reload=false
                fi
            fi

            setup_directories_and_permissions
            if [[ "$do_rebuild" == "true" ]]; then
                rebuild_nixos || log_warn "Rebuild failed. Continuing setup."
            fi
            if [[ "$opt_backup" == "true" ]]; then
                backup_selected "${opt_dots[@]}"
            fi
            if [[ "$do_links" == "true" ]] && (( ${#opt_dots} > 0 )); then
                link_selected_configurations "${opt_dots[@]}"
            fi
            [[ "$opt_theme" == "true" ]] && initial_theming
            [[ "$opt_reload" == "true" ]] && reload_shell
            ;;
        all)
            local -a all_targets=( "${ALL_DOTFILES[@]}" )
            (( ${#opt_dots} > 0 )) && all_targets=( "${opt_dots[@]}" )
            setup_directories_and_permissions
            rebuild_nixos || log_warn "Rebuild failed. Continuing setup."
            [[ "$opt_backup" != "false" ]] && backup_selected "${all_targets[@]}"
            link_selected_configurations "${all_targets[@]}"
            [[ "$opt_theme" == "true" ]] && initial_theming
            [[ "$opt_reload" == "true" ]] && reload_shell
            ;;
        links)
            setup_directories_and_permissions
            if (( ${#opt_dots} == 0 )); then
                local chosen_raw
                chosen_raw=$(select_multi "select config targets" "${ALL_DOTFILES[@]}" || true)
                if [[ -n "$chosen_raw" ]]; then
                    opt_dots=( ${(f)chosen_raw} )
                else
                    log_info "No configs selected. Skipping symlink step."
                fi
            fi
            if (( ${#opt_dots} > 0 )); then
                [[ "$opt_backup" == "true" ]] && backup_selected "${opt_dots[@]}"
                link_selected_configurations "${opt_dots[@]}"
            fi
            [[ "$opt_theme" == "true" ]] && initial_theming
            [[ "$opt_reload" == "true" ]] && reload_shell
            ;;
    esac

    print ""
    log_ok "All tasks complete."
}

main "$@"
