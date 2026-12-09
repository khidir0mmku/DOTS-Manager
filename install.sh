#!/usr/bin/env bash
# [PATCHED by patch-dots-manager.sh at 20261209-115248]
# ============================================================================
# DOTS! Manager
# Full System Installer / Updater
# v1.2.0
# ----------------------------------------------------------------------------
# Run as a NORMAL USER. sudo is used only for pacman and session file.
# ============================================================================
set -eEuo pipefail

DOTS_VERSION="1.9.1"
DOTS_OS_RELEASE_FILE="${DOTS_OS_RELEASE_FILE:-/etc/os-release}"

# -- Paths (XDG) -------------------------------------------------------------
DOTS_DATA="${DOTS_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/DOTS!}"
DOTS_CONF="${DOTS_CONF:-${XDG_CONFIG_HOME:-$HOME/.config}/DOTS!}"
DOTS_BIN="$DOTS_DATA/bin"
DOTS_CORE="$DOTS_DATA/core"
DOTS_DIR="$DOTS_DATA/dots"
DOTS_BACKUPS="$DOTS_DATA/backups"
DOTS_LOGS="$DOTS_DATA/logs"
DOTS_CACHE="$DOTS_DATA/cache"
DOTS_SETTINGS="$DOTS_DATA/settings"
DOTS_STATE="$DOTS_DATA/state"
DOTS_REGISTRY="$DOTS_DATA/registry.json"
DOTS_USER_BIN="$HOME/.local/bin"

# Session file: SDDM scans these directories reliably
DOTS_SESSION_DIRS=(
    "/usr/share/wayland-sessions"
    "/usr/local/share/wayland-sessions"
)
DOTS_OLD_USER_SESSION="$HOME/.local/share/wayland-sessions/dots.desktop"

REQUIRED_PKGS=(hyprland rofi foot jq)
OPTIONAL_PKGS=(rsync)

# -- Output helpers ----------------------------------------------------------
if [[ -t 1 ]]; then
    R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; B=$'\e[34m'
    C=$'\e[36m'; D=$'\e[2m';  X=$'\e[0m';  BOLD=$'\e[1m'
else
    R=; G=; Y=; B=; C=; D=; X=; BOLD=
fi

say()  { printf '%s\n' "$*"; }
info() { printf '%s•%s %s\n' "$C" "$X" "$*"; }
ok()   { printf '%s✓%s %s\n' "$G" "$X" "$*"; }
warn() { printf '%s!%s %s\n' "$Y" "$X" "$*" >&2; }
err()  { printf '%s✗%s %s\n' "$R" "$X" "$*" >&2; }
die()  { err "$*"; exit 1; }
step() { printf '\n%s[%s]%s %s%s%s\n' "$D" "$1" "$X" "$BOLD" "$2" "$X"; }
hr()   { printf '%s%s%s\n' "$D" "$(printf '─%.0s' {1..70})" "$X"; }

banner() {
    cat <<EOF
${BOLD}${C}
 ██████╗  ██████╗ ████████╗███████╗██╗
 ██╔══██╗██╔═══██╗╚══██╔══╝██╔════╝██║
 ██║  ██║██║   ██║   ██║   ███████╗██║
 ██║  ██║██║   ██║   ██║   ╚════██║╚═╝
 ██████╔╝╚██████╔╝   ██║   ███████║██╗
 ╚═════╝  ╚═════╝    ╚═╝   ╚══════╝╚═╝${X}
${BOLD}DOTS! MANAGER${X}
Dot Management System for Arch Linux + Hyprland
Full System Installer  ${D}v${DOTS_VERSION}${X}
EOF
}

confirm() {
    local prompt="$1" reply
    printf '%s [y/N] ' "$prompt" >&2
    read -r reply || return 1
    [[ $reply =~ ^[yY]([eE][sS])?$ ]]
}

# ============================================================================
# -- Fatal error handler -----------------------------------------------------
_kds_err_handler() {
    local rc=$1 line=${2:-?} cmd=${3:-?}
    printf '\n%s✗ FATAL ERROR%s\n' "$R" "$X" >&2
    printf '  Line %s: %s\n' "$line" "$cmd" >&2
    printf '  Exit code: %s\n' "$rc" >&2
    printf '\n  Installer aborted. See the message above.\n' >&2
    printf '  To retry: ./install.sh → [2] Repair / Update\n' >&2
    exit "$rc"
}
trap '_kds_err_handler $? $LINENO "$BASH_COMMAND"' ERR

# OS DETECTION (Arch Linux + derivatives)
# ============================================================================
DISTRO_ID=""
DISTRO_LIKE=""
DISTRO_NAME=""

detect_arch_family() {
    local file="${DOTS_OS_RELEASE_FILE:-/etc/os-release}"
    [[ -r $file ]] || return 2
    # shellcheck disable=SC1090
    . "$file"
    DISTRO_ID="${ID:-unknown}"
    DISTRO_LIKE="${ID_LIKE:-}"
    DISTRO_NAME="${PRETTY_NAME:-${NAME:-$DISTRO_ID}}"
    [[ $DISTRO_ID == arch ]] && return 0
    local token
    for token in $DISTRO_LIKE; do
        [[ $token == arch ]] && return 1
    done
    return 2
}

require_arch() {
    [[ ${_KDS_ARCH_CHECKED:-0} == 1 ]] && return 0
    local kind=0
    detect_arch_family || kind=$?
    case $kind in
        0) ok "Officially recommended distribution detected: ${DISTRO_NAME}." ;;
        1) ok "Arch-based distribution detected: ${DISTRO_NAME}"
           say ""
           printf '%s⚠️  WARNING:%s\n' "$Y" "$X"
           say "DOTS! is primarily designed and recommended for vanilla Arch Linux."
           say ""
           say "You are running a derivative distribution. Some packages,"
           say "configurations, or system behaviors may differ."
           say ""
           say "Installation can continue, but compatibility is not guaranteed."
           say ""
           confirm "Continue on ${DISTRO_NAME}?" || die "Installation cancelled by user."
           ;;
        *) err "Unsupported distribution detected: ${DISTRO_NAME}"
           err "  ID      : ${DISTRO_ID}"
           err "  ID_LIKE : ${DISTRO_LIKE:-<empty>}"
           err ""
           err "DOTS! supports Arch Linux and Arch-based distributions only:"
           err "  Arch Linux, CachyOS, EndeavourOS, Manjaro, and other Arch derivatives."
           die "Aborting installation."
           ;;
    esac
    command -v pacman >/dev/null 2>&1 \
        || die "pacman not found — required on Arch-based systems (${DISTRO_NAME})"
    _KDS_ARCH_CHECKED=1
}

require_user() {
    if [[ $EUID -eq 0 ]]; then
        die "Do NOT run this installer as root. Run as your normal user."
    fi
    command -v sudo >/dev/null 2>&1 \
        || die "sudo is required for package installation and session file"
}

require_tools() {
    local t missing=()
    for t in pacman jq curl; do
        command -v "$t" >/dev/null 2>&1 || missing+=("$t")
    done
    if ((${#missing[@]})); then
        die "Missing base tools: ${missing[*]}. Install with: sudo pacman -S --needed ${missing[*]}"
    fi
    ok "Base tools present (pacman, jq, curl)"
}

# -- Package management ------------------------------------------------------
pkg_installed() { pacman -Q "$1" >/dev/null 2>&1; }

ensure_packages() {
    local -a to_install=()
    local p
    for p in "$@"; do
        if pkg_installed "$p"; then
            info "Already installed: $p"
        else
            info "Will install: $p"
            to_install+=("$p")
        fi
    done
    if ((${#to_install[@]})); then
        step "PKG" "Installing ${#to_install[@]} missing package(s)"
        sudo pacman -S --needed --noconfirm "${to_install[@]}" \
            || die "Package installation failed: ${to_install[*]}"
        ok "Packages installed: ${to_install[*]}"
    else
        ok "All packages already present"
    fi
}

# ============================================================================
# RUNTIME FILE WRITERS
# ============================================================================
write_file() {
    local dst="$1" mode="${2:-644}"
    mkdir -p "$(dirname "$dst")"
    cat >"$dst"
    chmod "$mode" "$dst"
}

mkdir_tree() {
    mkdir -p \
        "$DOTS_CORE"/{lib,selector,manager,protection,config} \
        "$DOTS_DIR" "$DOTS_BACKUPS" "$DOTS_LOGS" "$DOTS_CACHE" \
        "$DOTS_SETTINGS" "$DOTS_STATE" "$DOTS_BIN" "$DOTS_CONF"
    chmod 700 "$DOTS_STATE" "$DOTS_BACKUPS" "$DOTS_LOGS"
    chmod 755 "$DOTS_CORE" "$DOTS_DIR" "$DOTS_CACHE" "$DOTS_SETTINGS" \
              "$DOTS_BIN" "$DOTS_CONF"
}

write_core_lib() {
    write_file "$DOTS_CORE/lib/core.sh" 644 <<'RUNTIME_EOF'
#!/usr/bin/env bash
[[ -n ${DOTS_CORE_SH:-} ]] && return 0
DOTS_CORE_SH=1

DOTS_DATA="${DOTS_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/DOTS!}"
DOTS_CONF="${DOTS_CONF:-${XDG_CONFIG_HOME:-$HOME/.config}/DOTS!}"
DOTS_CORE="$DOTS_DATA/core"
DOTS_DIR="$DOTS_DATA/dots"
DOTS_BACKUPS="$DOTS_DATA/backups"
DOTS_LOGS="$DOTS_DATA/logs"
DOTS_CACHE="$DOTS_DATA/cache"
DOTS_SETTINGS="$DOTS_DATA/settings"
DOTS_STATE="$DOTS_DATA/state"
DOTS_REGISTRY="$DOTS_DATA/registry.json"
DOTS_LOG_FILE="$DOTS_LOGS/dots.log"
DOTS_PROTECTION_FILE="$DOTS_CORE/protection/protected.conf"
DOTS_VERSION="$(tr -d '\n' <"$DOTS_DATA/VERSION" 2>/dev/null || printf 'unknown')"

if [[ -t 1 ]]; then
    R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; C=$'\e[36m'
    D=$'\e[2m';  X=$'\e[0m';  BOLD=$'\e[1m'
else
    R=; G=; Y=; C=; D=; X=; BOLD=
fi

_kds_log() {
    mkdir -p "$DOTS_LOGS" 2>/dev/null || return 0
    printf '%s [%s] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" "$2" \
        >>"$DOTS_LOG_FILE" 2>/dev/null || true
}
info() { _kds_log INFO "$*"; printf '%s•%s %s\n' "$C" "$X" "$*"; }
ok()   { _kds_log OK   "$*"; printf '%s✓%s %s\n' "$G" "$X" "$*"; }
warn() { _kds_log WARN "$*"; printf '%s!%s %s\n' "$Y" "$X" "$*" >&2; }
err()  { _kds_log ERR  "$*"; printf '%s✗%s %s\n' "$R" "$X" "$*" >&2; }
die()  { err "$*"; exit 1; }

confirm() {
    local prompt="$1" reply
    [[ ${DOTS_ASSUME_YES:-0} == 1 ]] && return 0
    printf '%s [y/N] ' "$prompt" >&2
    read -r reply || return 1
    [[ $reply =~ ^[yY]([eE][sS])?$ ]]
}

kds_valid_name() {
    local n="${1:-}"
    [[ -z $n || $n == .* || $n == *..* || $n == _* ]] && return 1
    [[ $n =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$ ]]
}

registry_init() {
    mkdir -p "$(dirname "$DOTS_REGISTRY")"
    [[ -s $DOTS_REGISTRY ]] || printf '{"schema":1,"dots":{}}\n' >"$DOTS_REGISTRY"
    jq empty "$DOTS_REGISTRY" 2>/dev/null \
        || die "Registry is not valid JSON: $DOTS_REGISTRY"
}
registry_has() {
    jq -e --arg n "$1" '.dots | has($n)' "$DOTS_REGISTRY" >/dev/null 2>&1
}
registry_names() {
    jq -r '.dots | to_entries[] | select(.value.internal != true) | .key' \
        "$DOTS_REGISTRY" 2>/dev/null | LC_ALL=C sort
}
registry_field() {
    jq -r --arg n "$1" --arg f "$2" '.dots[$n][$f] // empty' \
        "$DOTS_REGISTRY" 2>/dev/null | tr -d '\n'
}
registry_put() {
    local name="$1" obj="$2" tmp
    tmp="$(mktemp "${DOTS_REGISTRY}.tmp.XXXXXX")"
    if ! jq --arg n "$name" --argjson o "$obj" '.dots[$n]=$o' \
            "$DOTS_REGISTRY" >"$tmp"; then
        rm -f -- "$tmp"; die "Failed to update registry"
    fi
    mv -f -- "$tmp" "$DOTS_REGISTRY"
}
registry_del() {
    local tmp
    tmp="$(mktemp "${DOTS_REGISTRY}.tmp.XXXXXX")"
    if ! jq --arg n "$1" 'del(.dots[$n])' "$DOTS_REGISTRY" >"$tmp"; then
        rm -f -- "$tmp"; die "Failed to update registry"
    fi
    mv -f -- "$tmp" "$DOTS_REGISTRY"
}
registry_tsv() {
    jq -r '.dots | to_entries[]
          | select(.value.internal != true)
          | [.key, (.value.version // "-"),
             ((.value.description // "") | gsub("\n";" "))] | @tsv' \
        "$DOTS_REGISTRY" 2>/dev/null
}

kds_protect_load() {
    DOTS_PROTECTED_PATHS=()
    [[ -r $DOTS_PROTECTION_FILE ]] || return 0
    local line
    while IFS= read -r line; do
        line="${line%%#*}"
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [[ -z $line ]] && continue
        DOTS_PROTECTED_PATHS+=("$line")
    done <"$DOTS_PROTECTION_FILE"
    local uf="$DOTS_CONF/protected.paths"
    if [[ -r $uf ]]; then
        while IFS= read -r line; do
            line="${line%%#*}"
            line="${line#"${line%%[![:space:]]*}"}"
            line="${line%"${line##*[![:space:]]}"}"
            [[ -z $line ]] && continue
            DOTS_PROTECTED_PATHS+=("$line")
        done <"$uf"
    fi
}

kds_protect_check() {
    local p="${1:-}" norm prot
    [[ -z $p ]] && return 1
    norm="$(realpath -m -- "$p" 2>/dev/null || printf '%s' "$p")"
    if [[ -n ${HOME:-} ]]; then
        local -a user_guard=(
            "$HOME/.config" "$HOME/.themes" "$HOME/.icons"
            "$HOME/.local/share/themes" "$HOME/.local/share/icons"
            "$HOME/.local/share/fonts" "$HOME/.local/share/applications"
        )
        for prot in "${user_guard[@]}"; do
            [[ $norm == "$prot" || $norm == "$prot"/* ]] || continue
            [[ $norm == "$DOTS_CONF" || $norm == "$DOTS_CONF"/* ]] && return 1
            DOTS_PROTECT_REASON="user-shared ($prot)"
            return 0
        done
    fi
    for prot in "${DOTS_PROTECTED_PATHS[@]}"; do
        [[ $norm == "$prot" || $norm == "$prot"/* ]] || continue
        DOTS_PROTECT_REASON="$prot"
        return 0
    done
    return 1
}

kds_ui_rofi() {
    [[ ${DOTS_UI:-auto} == cli ]] && return 1
    command -v rofi >/dev/null 2>&1 || return 1
    [[ -n ${WAYLAND_DISPLAY:-}${DISPLAY:-} ]] || return 1
}

kds_ui_menu() {
    local prompt="$1"; shift
    local -a entries=("$@")
    ((${#entries[@]})) || return 1

    if kds_ui_rofi; then
        local -a rofi_args=(-dmenu -i -no-custom -p "$prompt" -format i)
        [[ ${DOTS_UI_BOOT:-0} == 1 ]] && rofi_args+=(-kb-cancel "")
        local out
        out="$(printf '%s\n' "${entries[@]}" | rofi "${rofi_args[@]}" 2>/dev/null)" \
            || return 1
        [[ -z $out ]] && return 1
        printf '%s' "$out"; return 0
    fi

    local i choice
    printf '%s\n' "$prompt" >&2
    for i in "${!entries[@]}"; do
        printf '  %2d) %s\n' "$((i+1))" "${entries[$i]}" >&2
    done
    printf 'Choice (empty = cancel): ' >&2
    read -r choice || return 1
    [[ -z $choice ]] && return 1
    [[ $choice =~ ^[0-9]+$ ]] || return 1
    (( choice >= 1 && choice <= ${#entries[@]} )) || return 1
    printf '%s' "$((choice-1))"
}

kds_ui_input() {
    local prompt="$1"
    if kds_ui_rofi; then
        rofi -dmenu -p "$prompt" -l 0 </dev/null 2>/dev/null || return 1
        return 0
    fi
    local v
    printf '%s: ' "$prompt" >&2
    read -r v || return 1
    printf '%s' "$v"
}

kds_ui_info() {
    local msg="$1"
    if kds_ui_rofi && rofi -e "$msg" 2>/dev/null; then
        return 0
    fi
    printf '%s\n' "$msg" >&2
}
RUNTIME_EOF
}

write_env_lib() {
    write_file "$DOTS_CORE/lib/env.sh" 644 <<'RUNTIME_EOF'
#!/usr/bin/env bash
[[ -n ${DOTS_ENV_SH:-} ]] && return 0
DOTS_ENV_SH=1

kds_env_snippet() {
    local name="${1:?}"
    registry_has "$name" || { err "DOTS '$name' not installed"; return 1; }
    local root="$DOTS_DIR/$name"
    local manifest="$root/dots.json"
    local iso_data="false"
    if [[ -r $manifest ]]; then
        iso_data="$(jq -r '.isolation.data // false' "$manifest" 2>/dev/null)"
    fi
    printf 'export XDG_CONFIG_HOME=%q\n'  "$root/config"
    printf 'export XDG_STATE_HOME=%q\n'   "$root/state"
    printf 'export XDG_CACHE_HOME=%q\n'   "$root/cache"
    printf 'export DOTS_DOT_NAME=%q\n'     "$name"
    printf 'export DOTS_DOT_ROOT=%q\n'     "$root"
    if [[ $iso_data == true ]]; then
        printf 'export XDG_DATA_HOME=%q\n' "$root/data"
    else
        printf 'export XDG_DATA_DIRS=%q:"${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"\n' \
               "$root/data"
    fi
    [[ -d $root/bin ]] && printf 'export PATH=%q:"$PATH"\n' "$root/bin"
    if [[ -r $manifest ]]; then
        local k v
        while IFS=$'\t' read -r k v; do
            [[ -z $k ]] && continue
            v="${v//\{root\}/$root}"
            v="${v//\{config\}/$root/config}"
            v="${v//\{data\}/$root/data}"
            v="${v//\{state\}/$root/state}"
            v="${v//\{cache\}/$root/cache}"
            printf 'export %s=%q\n' "$k" "$v"
        done < <(jq -r '.env // {} | to_entries[] | [.key, (.value|tostring)] | @tsv' \
                    "$manifest" 2>/dev/null)
    fi
}
RUNTIME_EOF
}

write_dots_lib() {
    write_file "$DOTS_CORE/lib/dots.sh" 644 <<'RUNTIME_EOF'
#!/usr/bin/env bash
[[ -n ${DOTS_DOTS_SH:-} ]] && return 0
DOTS_DOTS_SH=1

dots_current() {
    [[ -r $DOTS_STATE/current ]] && tr -d '\n' <"$DOTS_STATE/current" || true
}
dots_set_target() {
    mkdir -p "$DOTS_STATE"
    printf '%s\n' "$1" >"$DOTS_STATE/target"
    chmod 600 "$DOTS_STATE/target"
}

dots_install_local() {
    local src="${1:-}"
    [[ -n $src ]]   || die "Usage: dots install-local <directory>"
    [[ -d $src ]]   || die "Not a directory: $src"
    src="$(realpath -- "$src")"

    local manifest="$src/dots.json"
    if [[ ! -f $manifest ]]; then
        die "Missing dots.json in $src

Options:
  A) Auto-generate:  dots adopt $src
     Then retry:     dots install-local $src
  B) Write one manually (see examples)."
    fi
    jq empty "$manifest" 2>/dev/null || die "dots.json is not valid JSON"

    local name
    name="$(jq -r '.name // empty' "$manifest")"
    [[ -n $name ]]     || die "dots.json must define \"name\""
    kds_valid_name "$name" || die "Invalid DOTS name: '$name'"
    registry_has "$name" && die "DOTS '$name' is already installed — remove it first"

    kds_protect_load
    local files_json
    files_json="$(jq -c '.files // []' "$manifest" 2>/dev/null)"
    local -a skipped=()
    local i n
    n="$(jq 'length' <<<"$files_json")"
    for ((i=0; i<n; i++)); do
        local tgt
        tgt="$(jq -r --argjson i "$i" '.[$i].target // empty' <<<"$files_json")"
        [[ -z $tgt ]] && continue
        local abs="$tgt"
        [[ $abs != /* ]] && abs="$src/$abs"
        local norm_src norm_abs
        norm_src="$(realpath -m -- "$src")"
        norm_abs="$(realpath -m -- "$abs")"
        if [[ $norm_abs != "$norm_src" && $norm_abs != "$norm_src"/* ]]; then
            skipped+=("$tgt (outside DOTS root)")
            warn "Skipping file outside DOTS root: $tgt"
            continue
        fi
        if kds_protect_check "$norm_abs"; then
            skipped+=("$tgt (protected: $DOTS_PROTECT_REASON)")
            warn "Protected global change detected: $tgt"
            warn "  → skipped by DOTS! protection (rule: $DOTS_PROTECT_REASON)"
        fi
    done

    local dest="$DOTS_DIR/$name"
    mkdir -p -- "$dest"/{config,data,state,cache}
    if command -v rsync >/dev/null 2>&1; then
        rsync -a --exclude '.git/' -- "$src"/ "$dest"/
    else
        cp -a -- "$src"/. "$dest"/
        rm -rf -- "$dest/.git"
    fi
    chmod 700 -- "$dest/state" "$dest/cache"

    local dep
    while IFS= read -r dep; do
        [[ -z $dep ]] && continue
        command -v "$dep" >/dev/null 2>&1 \
            || warn "Dependency not found: $dep (install via pacman)"
    done < <(jq -r '(.dependencies // [])[]' "$manifest")

    local obj
    obj="$(jq -c --arg installed "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
                 --arg path "$dest" --arg src "$src" '
        {
            name:         .name,
            version:      (.version // "0.0.0"),
            description:  (.description // ""),
            internal:     (.internal // false),
            isolation:    (.isolation // {data:false}),
            env:          (.env // {}),
            dependencies: (.dependencies // []),
            update:       (.update // null),
            installed_at: $installed,
            path:         $path,
            source:       $src
        }' "$manifest")"
    registry_put "$name" "$obj"

    ok "Installed '$name' → $dest"
    if ((${#skipped[@]})); then
        warn "${#skipped[@]} protected/outside-root change(s) skipped:"
        local s; for s in "${skipped[@]}"; do warn "    • $s"; done
    fi
}

dots_adopt() {
    local src="${1:-}"
    [[ -n $src ]]   || die "Usage: dots adopt <directory>"
    [[ -d $src ]]   || die "Not a directory: $src"
    src="$(realpath -- "$src")"
    local manifest="$src/dots.json"
    if [[ -f $manifest ]]; then
        warn "dots.json already exists at $manifest"
        return 0
    fi
    local name
    name="$(basename -- "$src")"
    kds_valid_name "$name" \
        || die "Folder name '$name' is not a valid DOTS name (rename the folder)."

    local cfg_root=""
    if [[ -d $src/config ]]; then
        cfg_root="config"
    else
        local -a xdg_dirs=(hypr waybar rofi foot starship gtk-3.0 gtk-4.0 gtk-2.0 \
                           kitty alacritty quickshell mako dunst swaync Kvantum qt5ct qt6ct)
        local d found=()
        for d in "${xdg_dirs[@]}"; do
            [[ -e $src/$d ]] && found+=("$d")
        done
        if ((${#found[@]} == 0)); then
            die "Cannot find configuration in $src.
Expected either:
  - a 'config/' subfolder, OR
  - XDG-style folders (hypr/, waybar/, rofi/, ...) at the root."
        fi
        info "Moving ${#found[@]} config folder(s) into 'config/': ${found[*]}"
        mkdir -p -- "$src/config"
        for d in "${found[@]}"; do
            mv -- "$src/$d" "$src/config/$d"
        done
        cfg_root="config"
    fi

    local -a deps=()
    [[ -d $src/$cfg_root/hypr       ]] && deps+=("hyprland")
    [[ -d $src/$cfg_root/waybar     ]] && deps+=("waybar")
    [[ -d $src/$cfg_root/rofi       ]] && deps+=("rofi")
    [[ -d $src/$cfg_root/foot       ]] && deps+=("foot")
    [[ -d $src/$cfg_root/starship   ]] && deps+=("starship")
    [[ -d $src/$cfg_root/quickshell ]] && deps+=("quickshell")
    [[ -d $src/$cfg_root/kitty      ]] && deps+=("kitty")
    [[ -d $src/$cfg_root/alacritty  ]] && deps+=("alacritty")

    local env_json="{}"
    if [[ -f $src/$cfg_root/starship/starship.toml ]]; then
        env_json="$(jq -c '. + {STARSHIP_CONFIG: "{config}/starship/starship.toml"}' <<<"$env_json")"
    fi
    if [[ -f $src/$cfg_root/gtk-2.0/gtkrc ]]; then
        env_json="$(jq -c '. + {GTK2_RC_FILES: "{config}/gtk-2.0/gtkrc"}' <<<"$env_json")"
    fi

    local desc=""
    if [[ -f $src/README.md ]]; then
        desc="$(grep -vE '^\s*(#|$)' "$src/README.md" | head -n1 | cut -c1-120 || true)"
    fi
    [[ -z $desc ]] && desc="Imported from $name"

    local deps_json="[]"
    if ((${#deps[@]})); then
        deps_json="$(printf '%s\n' "${deps[@]}" | jq -R . | jq -s .)"
    fi

    jq -n \
        --arg name    "$name" \
        --arg version "0.1.0" \
        --arg desc    "$desc" \
        --argjson deps "$deps_json" \
        --argjson env  "$env_json" \
        '{
            schema:      1,
            name:        $name,
            version:     $version,
            description: $desc,
            isolation:   { data: false },
            dependencies: $deps,
            env:         $env,
            files:       [],
            update:      { type: "local", source: "" }
        }' >"$manifest"

    ok "Generated manifest: $manifest"
    say ""
    say "  Next steps:"
    say "    1. Inspect:  cat $manifest"
    say "    2. Install:  dots install-local $src"
    say ""
}

dots_remove() {
    local name="${1:-}"
    [[ -n $name ]]       || die "Usage: dots remove <name>"
    registry_has "$name" || die "DOTS '$name' is not installed"
    [[ $(jq -r --arg n "$name" '.dots[$n].internal // false' "$DOTS_REGISTRY") == true ]] \
        && die "Refusing to remove internal DOTS: $name"
    local dir="$DOTS_DIR/$name"
    confirm "Remove DOTS '$name' and its isolated configuration at $dir?" \
        || { warn "Cancelled"; return 1; }
    case "$(realpath -m -- "$dir")" in
        "$(realpath -m -- "$DOTS_DIR")"/*) : ;;
        *) die "Refusing to remove unexpected path: $dir" ;;
    esac
    rm -rf -- "$dir"
    registry_del "$name"
    [[ $(dots_current) == "$name" ]] && rm -f -- "$DOTS_STATE/current" "$DOTS_STATE/target"
    ok "Removed '$name'"
}

dots_launch() {
    local name="${1:-}" dry="${2:-}"
    [[ -n $name ]]       || die "Usage: dots launch <name> [--dry-run]"
    registry_has "$name" || die "DOTS '$name' is not installed"
    local root="$DOTS_DIR/$name"
    [[ -d $root/config ]] || die "Missing isolated config dir: $root/config"
    if [[ $dry == "--dry-run" ]]; then
        printf '# DOTS       : %s\n# Anchor     : %s\n' "$name" "$root"
        kds_env_snippet "$name" | sed 's/^/  /'
        return 0
    fi
    dots_set_target "$name"
    ok "Target set to '$name'."
    info "Log out and back in to apply."
}

dots_reset() {
    rm -f -- "$DOTS_STATE/target" "$DOTS_STATE/current"
    ok "Session state reset. Next login will show the selector."
}

dots_run() {
    local name="${1:?}"; shift
    (($#)) || die "Usage: dots run <name> -- <command...>"
    registry_has "$name" || die "DOTS '$name' is not installed"
    eval "$(kds_env_snippet "$name")"
    exec "$@"
}

dots_backup() {
    local name="${1:-$(dots_current)}"
    [[ -n $name ]]       || die "Usage: dots backup [<name>]  (no current DOTS set)"
    registry_has "$name" || die "DOTS '$name' is not installed"
    local src="$DOTS_DIR/$name/config"
    [[ -d $src ]] || die "No config to back up at $src"
    mkdir -p "$DOTS_BACKUPS"
    local ts file
    ts="$(date +%Y%m%d-%H%M%S)"
    file="$DOTS_BACKUPS/${name}-${ts}.tar.gz"
    tar -C "$DOTS_DIR/$name" -czf "$file" config 2>/dev/null \
        || { rm -f -- "$file"; die "Backup failed"; }
    ok "Backup: $file"
}

dots_restore() {
    local file="${1:-}"
    [[ -n $file && -f $file ]] || die "Usage: dots restore <backup.tar.gz>"
    local base name
    base="$(basename "$file")"
    name="${base%%-[0-9]*}"
    [[ -n $name ]] || die "Cannot infer DOTS name from $base"
    registry_has "$name" || die "DOTS '$name' is not installed"
    confirm "Restore $base over DOTS '$name'? This replaces current config." \
        || { warn "Cancelled"; return 1; }
    local tmp; tmp="$(mktemp -d)"
    trap 'rm -rf -- "$tmp"' RETURN
    tar -C "$tmp" -xzf "$file" || die "Failed to extract $file"
    local old="$DOTS_DIR/$name/config"
    [[ -d $old ]] && mv "$old" "$old.bak-$(date +%s)"
    mv "$tmp/config" "$old"
    ok "Restored '$name' from $base"
}
RUNTIME_EOF
}

write_protection_conf() {
    write_file "$DOTS_CORE/protection/protected.conf" 644 <<'RUNTIME_EOF'
# DOTS! — Protected Paths
/etc/sddm.conf
/etc/sddm.conf.d
/usr/share/sddm
/usr/lib/sddm
/usr/share/wayland-sessions
/usr/share/xsessions
/etc/systemd
/usr/lib/systemd
/usr/lib/modules
/boot
/etc/fstab
/etc/default/grub
/etc/mkinitcpio.conf
/etc/mkinitcpio.d
/etc/pacman.conf
/etc/pacman.d
/etc/passwd
/etc/shadow
/etc/group
/etc/sudoers
/etc/sudoers.d
/etc/profile.d
/etc/environment
/etc/X11/xorg.conf.d
RUNTIME_EOF
}

write_kds_conf() {
    write_file "$DOTS_CORE/config/dots.conf" 644 <<'RUNTIME_EOF'
# DOTS! user settings (sourced as shell)
DOTS_UI=auto
DOTS_DEFAULT_DOTS=""
RUNTIME_EOF
}

write_app_isolation_lib() {
write_file "$DOTS_CORE/lib/app_isolation.sh" 644 <<'RUNTIME_EOF'
#!/usr/bin/env bash
[[ -n ${DOTS_APP_ISOLATION_SH:-} ]] && return 0
DOTS_APP_ISOLATION_SH=1

dots_gui_theme() {
local f="$DOTS_CACHE/dots-gui.rasi"
mkdir -p "$DOTS_CACHE"
cat >"$f" <<'RASI'
* {
bg:      #1e1e2e;
bg-alt:  #313244;
fg:      #cdd6f4;
sub:     #a6adc8;
accent:  #89b4fa;
font:    "JetBrainsMono Nerd Font 11";
background-color: transparent;
text-color: @fg;
border: 0;
margin: 0;
padding: 0;
spacing: 0;
}
window {
width: 780px;
location: center;
anchor: center;
background-color: @bg;
border: 2px;
border-color: @accent;
border-radius: 16px;
padding: 16px;
}
mainbox {
spacing: 12px;
children: [ inputbar, listview ];
}
inputbar {
background-color: @bg-alt;
border-radius: 10px;
padding: 10px 14px;
spacing: 10px;
children: [ prompt, entry ];
}
prompt {
text-color: @accent;
}
entry {
text-color: @fg;
placeholder: "Filter...";
placeholder-color: @sub;
}
listview {
columns: 1;
lines: 7;
spacing: 8px;
scrollbar: false;
dynamic: false;
}
element {
padding: 13px 15px;
border-radius: 10px;
background-color: @bg-alt;
text-color: @fg;
}
element selected {
background-color: @accent;
text-color: @bg;
}
element-text {
vertical-align: 0.5;
horizontal-align: 0.0;
}
RASI
printf '%s' "$f"
}

dots_gui_menu() {
local prompt="$1"; shift
local -a entries=("$@")
((${#entries[@]})) || return 1
if kds_ui_rofi; then
local theme out rc=0
theme="$(dots_gui_theme)"
out="$(printf '%s\n' "${entries[@]}" | rofi -dmenu -i -no-custom -format i -p "$prompt" -theme "$theme" 2>/dev/null)" || rc=$?
if (( rc != 0 )); then
return 1
fi
[[ -z $out ]] && return 1
printf '%s' "$out"
return 0
fi
kds_ui_menu "$prompt" "${entries[@]}"
}

app_isolation_file() {
printf '%s\n' "$DOTS_SETTINGS/app-isolation.json"
}

app_isolation_init() {
mkdir -p "$DOTS_SETTINGS"
local f
f="$(app_isolation_file)"
if [[ ! -s $f ]]; then
printf '{"default":false,"apps":{}}\n' >"$f"
chmod 644 "$f" 2>/dev/null || true
fi
if ! jq empty "$f" 2>/dev/null; then
warn "App isolation settings are invalid; resetting to defaults."
printf '{"default":false,"apps":{}}\n' >"$f"
chmod 644 "$f" 2>/dev/null || true
fi
}

app_isolation_default() {
app_isolation_init
jq -r '.default // false' "$(app_isolation_file)" 2>/dev/null | tr -d '\n'
}

app_isolation_explicit() {
app_isolation_init
jq -r --arg a "${1:?}" '.apps[$a] // empty' "$(app_isolation_file)" 2>/dev/null | tr -d '\n'
}

app_isolation_get() {
local a="${1:?}" v
v="$(app_isolation_explicit "$a")"
if [[ -z $v ]]; then
app_isolation_default
else
printf '%s\n' "$v"
fi
}

app_isolation_state_label() {
if [[ ${1:-false} == true ]]; then
printf 'Separated'
else
printf 'Combined'
fi
}

app_isolation_summary() {
app_isolation_init
local def overrides
def="$(app_isolation_default)"
overrides="$(jq -r '.apps | length' "$(app_isolation_file)" 2>/dev/null || printf 0)"
printf 'default: %s, overrides: %s' "$(app_isolation_state_label "$def")" "$overrides"
}

app_isolation_set_default() {
local v="${1:?}" f tmp
case "$v" in
true|false) : ;;
*) die "Expected true or false" ;;
esac
app_isolation_init
f="$(app_isolation_file)"
tmp="$(mktemp "${f}.tmp.XXXXXX")"
if ! jq --argjson v "$v" '.default=$v' "$f" >"$tmp"; then
rm -f -- "$tmp"
die "Failed to update app isolation defaults"
fi
mv -f -- "$tmp" "$f"
ok "Default app config isolation: $(app_isolation_state_label "$v")"
}

app_isolation_set() {
local a="${1:?}" v="${2:?}" f tmp
if [[ -z $a || $a == .* || $a == */* ]]; then
die "Invalid app name: $a"
fi
app_isolation_init
f="$(app_isolation_file)"
if [[ $v == default || $v == inherit ]]; then
tmp="$(mktemp "${f}.tmp.XXXXXX")"
if ! jq --arg a "$a" 'del(.apps[$a])' "$f" >"$tmp"; then
rm -f -- "$tmp"
die "Failed to update app isolation override"
fi
mv -f -- "$tmp" "$f"
ok "App '$a' now uses default"
return 0
fi
case "$v" in
true|false) : ;;
*) die "Expected true, false, or default" ;;
esac
tmp="$(mktemp "${f}.tmp.XXXXXX")"
if ! jq --arg a "$a" --argjson v "$v" '.apps[$a]=$v' "$f" >"$tmp"; then
rm -f -- "$tmp"
die "Failed to update app isolation override"
fi
mv -f -- "$tmp" "$f"
ok "App '$a': $(app_isolation_state_label "$v")"
}

app_isolation_icon() {
local a="${1:-}"
case "$a" in
hypr|hyprland) printf '🌊' ;;
quickshell) printf '🐚' ;;
foot) printf '🦶' ;;
waybar) printf '📊' ;;
rofi) printf '🚀' ;;
kitty) printf '🐱' ;;
alacritty) printf '⚡' ;;
starship) printf '✨' ;;
gtk-2.0|gtk-3.0|gtk-4.0|gtk) printf '🎨' ;;
mako|dunst|swaync|notifications) printf '🔔' ;;
qt5ct|qt6ct|qt) printf '⚙️' ;;
Kvantum|kvantum) printf '🧩' ;;
*) printf '📁' ;;
esac
}

app_isolation_dot_apps() {
local name="${1:?}" cfg d
cfg="$DOTS_DIR/$name/config"
[[ -d $cfg ]] || return 0
shopt -s nullglob dotglob
for d in "$cfg"/*; do
[[ -d $d || -L $d ]] || continue
basename -- "$d"
done
shopt -u nullglob dotglob
}

app_isolation_known_apps() {
local d
{
for d in "$DOTS_DIR"/*; do
[[ -d $d ]] || continue
app_isolation_dot_apps "$(basename -- "$d")"
done
app_isolation_init
jq -r '.apps | keys[]' "$(app_isolation_file)" 2>/dev/null
} | grep -v '^$' | LC_ALL=C sort -u
}

app_isolation_apply_to_dot() {
local name="${1:?}"
registry_has "$name" 2>/dev/null || return 0
local root cfg shared_root
root="$DOTS_DIR/$name"
cfg="$root/config"
[[ -d $cfg ]] || return 0
case "$(realpath -m -- "$cfg")" in
"$(realpath -m -- "$DOTS_DIR")"/*) : ;;
*) die "Refusing to manage unexpected path: $cfg" ;;
esac
app_isolation_init
shared_root="$DOTS_DATA/shared-config"
mkdir -p "$shared_root"

local -a apps=()
local a
while IFS= read -r a; do
[[ -n $a ]] && apps+=("$a")
done < <(app_isolation_dot_apps "$name")

while IFS= read -r a; do
[[ -n $a ]] && apps+=("$a")
done < <(jq -r '.apps | keys[]' "$(app_isolation_file)" 2>/dev/null)

local -A seen=()
for a in "${apps[@]}"; do
[[ -z $a || -n ${seen[$a]:-} ]] && continue
seen[$a]=1
[[ $a == .* || $a == */* ]] && continue

local mode target shared
mode="$(app_isolation_get "$a")"
target="$cfg/$a"
shared="$shared_root/$a"

if [[ $mode == true ]]; then
if [[ -L $target ]]; then
rm -f -- "$target"
if [[ -d $shared ]]; then
cp -a -- "$shared" "$target"
else
mkdir -p -- "$target"
fi
elif [[ ! -d $target ]]; then
mkdir -p -- "$target"
fi
else
if [[ -L $target ]]; then
mkdir -p -- "$shared"
local resolved
resolved="$(readlink -f -- "$target" 2>/dev/null || true)"
if [[ "$resolved" != "$(realpath -m -- "$shared")" ]]; then
rm -f -- "$target"
ln -s -- "$shared" "$target"
fi
elif [[ -d $target ]]; then
mkdir -p -- "$shared"
if [[ -n $(ls -A -- "$target" 2>/dev/null) ]]; then
cp -a -- "$target"/. "$shared"/ 2>/dev/null || true
fi
rm -rf -- "$target"
ln -s -- "$shared" "$target"
elif [[ -e $target ]]; then
warn "Skipping app '$a': $target is not a directory or symlink."
else
if [[ -n $(app_isolation_explicit "$a") ]]; then
mkdir -p -- "$shared"
ln -s -- "$shared" "$target"
fi
fi
fi
done
}

app_isolation_cmd() {
local sub="${1:-help}"
shift || true
case "$sub" in
list|status)
app_isolation_init
printf 'Default: %s\n' "$(app_isolation_state_label "$(app_isolation_default)")"
printf 'Overrides:\n'
local out
out="$(jq -r '.apps | to_entries[] | "  " + .key + ": " + (if .value == true then "Separated" else "Combined" end)' "$(app_isolation_file)" 2>/dev/null)"
if [[ -z $out ]]; then
printf '  none\n'
else
printf '%s\n' "$out"
fi
;;
default)
app_isolation_set_default "${1:?Usage: dots app-isolation default true|false}"
;;
set)
app_isolation_set "${1:?Usage: dots app-isolation set <app> true|false|default}" "${2:?Usage: dots app-isolation set <app> true|false|default}"
;;
apply)
app_isolation_apply_to_dot "${1:?Usage: dots app-isolation apply <dots-name>}"
ok "Applied app isolation to '${1:-}'"
;;
apps)
app_isolation_apps_cmd "${1:-}"
;;
manager|menu|gui)
app_isolation_manager
;;
help|--help|-h|*)
cat <<EOF
Usage: dots app-isolation <command>

Commands:
  list                       Show default and per-app overrides
  default true|false         Set default isolation
  set <app> true|false       Override an app
  set <app> default          Remove an app override
  apply <dots>               Apply isolation symlinks/directories to a DOTS
  apps [<dots>]              List app config folders and isolation mode
  manager                    Open interactive GUI manager
EOF
;;
esac
}

app_isolation_apps_cmd() {
local name="${1:-$(dots_current)}"
if [[ -z $name ]]; then
die "Usage: dots apps <dots-name>"
fi
registry_has "$name" || die "DOTS '$name' is not installed"
local root a mode path
root="$DOTS_DIR/$name"
printf 'DOTS: %s\n' "$name"
printf 'Config root: %s\n' "$root/config"
printf '%-22s %-10s %s\n' APP MODE PATH
while IFS= read -r a; do
[[ -z $a ]] && continue
mode="$(app_isolation_state_label "$(app_isolation_get "$a")")"
path="$root/config/$a"
if [[ -L $path ]]; then
path="$path -> $(readlink -f -- "$path" 2>/dev/null || true)"
fi
printf '%-22s %-10s %s\n' "$a" "$mode" "$path"
done < <(app_isolation_dot_apps "$name")
}

app_isolation_edit_app() {
local app="${1:?}"
app_isolation_init
while true; do
local def current explicit current_label icon
def="$(app_isolation_default)"
current="$(app_isolation_get "$app")"
explicit="$(app_isolation_explicit "$app")"
icon="$(app_isolation_icon "$app")"
if [[ -z $explicit ]]; then
current_label="default • $(app_isolation_state_label "$current")"
else
current_label="$(app_isolation_state_label "$current")"
fi
local -a opts=(
"🗂  Separated (per-DOTS)"
"🔗 Combined (shared)"
"🧭 Use default ($(app_isolation_state_label "$def"))"
"←  Back"
)
local idx rc=0
idx="$(dots_gui_menu "$icon  $app • current: $current_label" "${opts[@]}")" || rc=$?
if (( rc != 0 )); then
return 0
fi
[[ -z $idx ]] && return 0
case "$idx" in
0) app_isolation_set "$app" true ;;
1) app_isolation_set "$app" false ;;
2) app_isolation_set "$app" default ;;
3) return 0 ;;
*) return 0 ;;
esac
done
}

app_isolation_manager() {
app_isolation_init
while true; do
local def def_label a
def="$(app_isolation_default)"
def_label="$(app_isolation_state_label "$def")"
local -a apps=()
while IFS= read -r a; do
[[ -n $a ]] && apps+=("$a")
done < <(app_isolation_known_apps)

local -a items=("⚙️  Default isolation: $def_label  •  toggle")
for a in "${apps[@]}"; do
local val explicit label icon
val="$(app_isolation_get "$a")"
explicit="$(app_isolation_explicit "$a")"
icon="$(app_isolation_icon "$a")"
if [[ -z $explicit ]]; then
label="default • $(app_isolation_state_label "$val")"
else
label="$(app_isolation_state_label "$val")"
fi
items+=("$icon  $a  •  $label")
done
items+=("←  Back")

local idx rc=0
idx="$(dots_gui_menu "App config isolation" "${items[@]}")" || rc=$?
if (( rc != 0 )); then
return 0
fi
[[ -z $idx ]] && return 0

if (( idx == ${#items[@]} - 1 )); then
return 0
fi

if (( idx == 0 )); then
if [[ $def == true ]]; then
app_isolation_set_default false
else
app_isolation_set_default true
fi
continue
fi

a="${apps[$((idx-1))]}"
app_isolation_edit_app "$a"
done
}

app_isolation_guard_apply() {
app_isolation_init
local summary idx
summary="$(app_isolation_summary)"
local -a opts=(
"✅ Continue to DOTS"
"🧱 Check app config separation"
"🚫 Cancel"
)
idx="$(dots_gui_menu "WARNING: $summary. Choose before entering DOTS." "${opts[@]}")" || return 1
[[ -z $idx ]] && return 1
case "$idx" in
0) return 0 ;;
1) app_isolation_manager; return 1 ;;
*) return 1 ;;
esac
}
RUNTIME_EOF
}


write_selector_sh() {
    write_file "$DOTS_CORE/selector/selector.sh" 755 <<'RUNTIME_EOF'
#!/usr/bin/env bash
# DOTS! Manager — unified selector & settings UI
set -eEuo pipefail

DOTS_DATA="${DOTS_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/DOTS!}"
DOTS_CONF="${DOTS_CONF:-${XDG_CONFIG_HOME:-$HOME/.config}/DOTS!}"
export DOTS_DATA DOTS_CONF

. "$DOTS_DATA/core/lib/core.sh"
. "$DOTS_DATA/core/lib/env.sh"
. "$DOTS_DATA/core/lib/dots.sh"
. "$DOTS_DATA/core/lib/app_isolation.sh"

BOOT_MODE=false
[[ ${1:-} == "--boot" ]] && BOOT_MODE=true
$BOOT_MODE && export DOTS_UI_BOOT=1

registry_init

# ---- Rofi grid theme (big tiles) -----------------------------------------
write_manager_theme() {
    local cols="$1"
    local f="$DOTS_CACHE/manager.rasi"
    mkdir -p "$DOTS_CACHE"
    cat >"$f" <<RASI
* {
    bg:      #1e1e2e;
    bg-alt:  #313244;
    fg:      #cdd6f4;
    sub:     #a6adc8;
    accent:  #89b4fa;
    font:    "JetBrainsMono Nerd Font 12";
    background-color: transparent;
    text-color: @fg;
    border: 0;
    margin: 0;
    padding: 0;
    spacing: 0;
}
window {
    width: 980px;
    location: center;
    anchor: center;
    background-color: @bg;
    border: 2px;
    border-color: @accent;
    border-radius: 18px;
    padding: 18px;
}
mainbox { spacing: 14px; children: [ inputbar, listview ]; }
inputbar {
    background-color: @bg-alt;
    border-radius: 10px;
    padding: 10px 14px;
    spacing: 10px;
    children: [ prompt, entry ];
}
prompt { text-color: @accent; }
entry  { text-color: @fg; placeholder: "Search DOTS..."; placeholder-color: @sub; }
listview {
    columns: ${cols};
    lines: ${cols};
    spacing: 10px;
    fixed-height: true;
    fixed-columns: true;
    scrollbar: false;
    dynamic: false;
}
element {
    padding: 22px 18px;
    border-radius: 12px;
    background-color: @bg-alt;
    text-color: @fg;
}
element selected {
    background-color: @accent;
    text-color: @bg;
}
element-text {
    vertical-align: 0.5;
    horizontal-align: 0.5;
}
RASI
    printf '%s' "$f"
}

# ---- Terminal helper ------------------------------------------------------
open_term() {
    local title="$1"; shift
    local cmd="$*"
    local t
    if command -v foot >/dev/null 2>&1; then
        foot -T "$title" -e bash -c "$cmd; echo; echo 'Press Enter to close'; read" &
        return 0
    fi
    for t in alacritty kitty ghostty wezterm konsole xterm; do
        command -v "$t" >/dev/null 2>&1 || continue
        "$t" -e bash -c "$cmd; echo; echo 'Press Enter to close'; read" &
        return 0
    done
    kds_ui_info "No terminal emulator available (install foot)."
    return 1
}

# ---- Settings submenu -----------------------------------------------------
settings_import() {
    local p
    p="$(kds_ui_input "Path to DOTS directory (empty = cancel)")" || return 0
    [[ -z $p ]] && return 0
    [[ -d $p ]] || { kds_ui_info "Not a directory: $p"; return 0; }
    if [[ ! -f $p/dots.json ]]; then
        if confirm "No dots.json found. Run 'dots adopt' first?"; then
            open_term "DOTS! Adopt" "dots adopt '$p'" || true
        fi
        [[ -f $p/dots.json ]] || return 0
    fi
    open_term "DOTS! Import" "dots install-local '$p'" || true
}

settings_adopt() {
    local p
    p="$(kds_ui_input "Path to DOTS directory (empty = cancel)")" || return 0
    [[ -z $p ]] && return 0
    open_term "DOTS! Adopt" "dots adopt '$p'" || true
}

settings_remove() {
    local -a names=()
    mapfile -t names < <(registry_names)
    ((${#names[@]})) || { kds_ui_info "No DOTS installed."; return 0; }
    local idx
    idx="$(kds_ui_menu "Remove which DOTS?" "${names[@]}")" || return 0
    dots_remove "${names[$idx]}" || true
}

settings_restore() {
    local -a bks=()
    shopt -s nullglob
    local f
    for f in "$DOTS_BACKUPS"/*.tar.gz; do bks+=("$(basename "$f")"); done
    shopt -u nullglob
    ((${#bks[@]})) || { kds_ui_info "No backups found."; return 0; }
    local idx
    idx="$(kds_ui_menu "Restore which backup?" "${bks[@]}")" || return 0
    dots_restore "$DOTS_BACKUPS/${bks[$idx]}" || true
}

settings_dots_management() {
local menu_cmd="kds_ui_menu"
if declare -F dots_gui_menu >/dev/null 2>&1; then
menu_cmd="dots_gui_menu"
fi
while true; do
local -a items=(
"📥  Import DOTS from directory"
"🧩  Adopt DOTS (generate dots.json)"
"📋  List installed DOTS"
"💾  Backup current DOTS"
"♻   Restore from backup"
"🗑   Remove DOTS"
"←  Back"
)
local idx rc=0
idx="$($menu_cmd "DOTS management" "${items[@]}")" || rc=$?
if (( rc != 0 )); then
return 0
fi
[[ -z $idx ]] && return 0
case $idx in
0) settings_import ;;
1) settings_adopt ;;
2) if ! open_term "DOTS! List" "\"$DOTS_DATA/bin/dots\" list"; then
local out
out="$("$DOTS_DATA/bin/dots" list 2>&1 || true)"
kds_ui_info "$out"
fi ;;
3) if "$DOTS_DATA/bin/dots" backup >/dev/null 2>&1; then
kds_ui_info "Backup created."
else
kds_ui_info "Backup failed or no current DOTS set."
fi ;;
4) settings_restore ;;
5) settings_remove ;;
6) return 0 ;;
*) return 0 ;;
esac
done
}

manager_settings() {
local menu_cmd="kds_ui_menu"
if declare -F dots_gui_menu >/dev/null 2>&1; then
menu_cmd="dots_gui_menu"
fi
while true; do
local -a items=(
"🧱  App config isolation"
"📦  DOTS management"
"🩺  Check (doctor)"
"🛡  Protection policy"
"📖  Command cheat sheet"
"⟳  Reset session state"
"←  Back"
)
local idx rc=0
idx="$($menu_cmd "Settings" "${items[@]}")" || rc=$?
if (( rc != 0 )); then
return 0
fi
[[ -z $idx ]] && return 0
case $idx in
0) if declare -F app_isolation_manager >/dev/null 2>&1; then
app_isolation_manager
else
kds_ui_info "App isolation library not available."
fi ;;
1) settings_dots_management ;;
2) if ! open_term "DOTS! Doctor" "\"$DOTS_DATA/bin/dots\" doctor"; then
local out
out="$("$DOTS_DATA/bin/dots" doctor 2>&1 || true)"
kds_ui_info "$out"
fi ;;
3) if ! open_term "DOTS! Protection" "\"$DOTS_DATA/bin/dots\" protect list"; then
local out
out="$("$DOTS_DATA/bin/dots" protect list 2>&1 || true)"
kds_ui_info "$out"
fi ;;
4) if ! open_term "DOTS! Commands" "\"$DOTS_DATA/bin/dots\" help"; then
local out
out="$("$DOTS_DATA/bin/dots" help 2>&1 || true)"
kds_ui_info "$out"
fi ;;
5) if confirm "Reset session state?"; then
dots_reset
kds_ui_info "Session reset."
fi ;;
6) return 0 ;;
*) return 0 ;;
esac
done
}


# ---- Terminal fallback (boot rescue) -------------------------------------
boot_terminal_fallback() {
    local t
    if command -v foot >/dev/null 2>&1; then
        exec foot -T "DOTS! Manager" -e "$DOTS_DATA/core/selector/selector-cli.sh"
    fi
    for t in alacritty kitty ghostty wezterm konsole xterm; do
        command -v "$t" >/dev/null 2>&1 || continue
        exec "$t" -e "$DOTS_DATA/core/selector/selector-cli.sh"
    done
    kds_ui_info "No rofi and no terminal available.
Install:  sudo pacman -S rofi foot"
    exit 1
}

# ---- Main grid ------------------------------------------------------------
manager_main() {
    while true; do
        local -a names=()
        mapfile -t names < <(registry_names)

        local PENDING=""
        [[ -r $DOTS_STATE/target ]] && \
            PENDING="$(tr -d '\n' <"$DOTS_STATE/target" | head -c 64)"

        local cur
        cur="$(dots_current)"

        local -a entries=() actions=()
        if [[ -n $PENDING ]]; then
            entries+=("⚡  APPLY  →  ${PENDING}")
            actions+=("apply")
        fi

        local n desc
        for n in "${names[@]}"; do
            desc="$(registry_field "$n" description)"
            if   [[ $n == "$cur"     ]]; then
                entries+=("★ ${n}${desc:+ — $desc}")
            elif [[ $n == "$PENDING" ]]; then
                entries+=("◉ ${n}${desc:+ — $desc}")
            else
                entries+=("${n}${desc:+ — $desc}")
            fi
            actions+=("dot:$n")
        done

        if ((${#names[@]} == 0)); then
            entries+=("∅  No DOTS installed")
            actions+=("noop")
        fi

        entries+=("⚙  Settings")
        actions+=("settings")
        if [[ -n $PENDING ]]; then
            entries+=("✗  Cancel pending")
            actions+=("cancel")
        fi
        entries+=("⏻  Exit to SDDM")
        actions+=("exit")

        # columns: fit dots nicely (4 dots = 4 cols, >4 = 4 cols x N rows)
        local dot_count=${#names[@]} cols=1
        if   (( dot_count == 0 )); then cols=2
        elif (( dot_count <= 4 )); then cols=$dot_count
        else                            cols=4
        fi

        local theme
        theme="$(write_manager_theme "$cols")"

        local idx rc=0
        idx="$(printf '%s\n' "${entries[@]}" | \
            rofi -dmenu -i -no-custom -format i \
                 -p "DOTS! Manager" -theme "$theme" 2>/dev/null)" || rc=$?

        if [[ $rc -ne 0 || -z ${idx:-} ]]; then
            $BOOT_MODE && boot_terminal_fallback
            exit 0
        fi

        local action="${actions[$idx]}"
        case "$action" in
            apply)
                info "Applying '${PENDING}' — logging out..."
                hyprctl dispatch exit 2>/dev/null \
                    || pkill -TERM -x Hyprland 2>/dev/null || exit 0
                exit 0 ;;
            dot:*)
                local choice="${action#dot:}"
                printf '%s\n' "$choice" >"$DOTS_STATE/target"
                chmod 600 "$DOTS_STATE/target"
                info "Selected '$choice' — click APPLY to logout." ;;
            settings) manager_settings ;;
            cancel)
                rm -f "$DOTS_STATE/target"
                info "Pending selection cancelled." ;;
            exit)
                rm -f "$DOTS_STATE/target"
                hyprctl dispatch exit 2>/dev/null || exit 0
                exit 0 ;;
            noop) : ;;
        esac
    done
}

manager_main
RUNTIME_EOF
}

write_selector_cli_sh() {
    write_file "$DOTS_CORE/selector/selector-cli.sh" 755 <<'RUNTIME_EOF'
#!/usr/bin/env bash
# DOTS! Manager — terminal fallback
set -eEuo pipefail

DOTS_DATA="${DOTS_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/DOTS!}"
DOTS_CONF="${DOTS_CONF:-${XDG_CONFIG_HOME:-$HOME/.config}/DOTS!}"
export DOTS_DATA DOTS_CONF
. "$DOTS_DATA/core/lib/core.sh"
. "$DOTS_DATA/core/lib/env.sh"
. "$DOTS_DATA/core/lib/dots.sh"
. "$DOTS_DATA/core/lib/app_isolation.sh"
export DOTS_UI=cli
registry_init

while true; do
    clear 2>/dev/null || true
    echo "════════════════════════════════════════════"
    echo "  DOTS! Manager (terminal fallback)"
    echo "════════════════════════════════════════════"
    echo ""
    mapfile -t names < <(registry_names)
    PENDING=""
    [[ -r $DOTS_STATE/target ]] && PENDING="$(tr -d '\n' <"$DOTS_STATE/target")"
    cur="$(dots_current)"

    if ((${#names[@]} == 0)); then
        echo "  No DOTS installed."
        echo ""
        printf "  [i] Import  [s] Settings  [q] Exit: "
        read -r ans || continue
        case "$ans" in
            q|quit|exit) hyprctl dispatch exit 2>/dev/null || exit 0 ;;
            i|import)
                printf "Path to DOTS directory: "
                read -r p || continue
                [[ -n $p && -d $p ]] && "$DOTS_DATA/bin/dots" install-local "$p"
                ;;
            s|settings) "$DOTS_DATA/bin/dots" manager ;;
        esac
        continue
    fi

    local_i=0
    for n in "${names[@]}"; do
        local_i=$((local_i + 1))
        d="$(registry_field "$n" description)"
        mark=" "
        [[ $n == "$cur"     ]] && mark="*"
        [[ $n == "$PENDING" ]] && mark="◉"
        printf " %s %2d) %-22s %s\n" "$mark" "$local_i" "$n" "$d"
    done
    echo ""
    [[ -n $PENDING ]] && echo "  Pending: $PENDING (press 'a' to apply)"
    printf "  [1-9] Select  [a] Apply  [s] Settings  [q] Exit: "
    read -r ans || continue

    case "$ans" in
        q|quit|exit) hyprctl dispatch exit 2>/dev/null || exit 0 ;;
        a|apply)
            if [[ -n $PENDING ]]; then
                hyprctl dispatch exit 2>/dev/null || exit 0
            fi
            ;;
        s|settings) "$DOTS_DATA/bin/dots" manager ;;
        "")
            continue
            ;;
        *)
            if [[ $ans =~ ^[0-9]+$ ]] && (( ans >= 1 && ans <= ${#names[@]} )); then
                choice="${names[$((ans-1))]}"
                printf '%s\n' "$choice" >"$DOTS_STATE/target"
                chmod 600 "$DOTS_STATE/target"
                echo "✓ Selected: $choice"
                sleep 0.3
                hyprctl dispatch exit 2>/dev/null || exit 0
                exit 0
            fi
            echo "  Invalid choice."
            sleep 1
            ;;
    esac
done
RUNTIME_EOF
}

write_manager_sh() {
    write_file "$DOTS_CORE/manager/manager.sh" 755 <<'RUNTIME_EOF'
#!/usr/bin/env bash
# DOTS! Manager — alias to unified selector (backward compat)
exec "$(dirname -- "$(readlink -f -- "$0")")/../selector/selector.sh" "$@"
RUNTIME_EOF
}

write_kds_bin() {
    write_file "$DOTS_BIN/dots" 755 <<'RUNTIME_EOF'
#!/usr/bin/env bash
set -eEuo pipefail
DOTS_DATA="${DOTS_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/DOTS!}"
export DOTS_DATA
. "$DOTS_DATA/core/lib/core.sh"
. "$DOTS_DATA/core/lib/env.sh"
. "$DOTS_DATA/core/lib/dots.sh"
. "$DOTS_DATA/core/lib/app_isolation.sh"

usage() {
    cat <<EOF
DOTS! Manager  v$(tr -d '\n' <"$DOTS_DATA/VERSION")

Usage: dots <command> [args]

  list | ls                   List installed DOTS
  adopt <dir>                 Auto-generate dots.json for a DOTS without one
  install-local|import <dir>  Install a DOTS from a local directory
  remove <name> | rm          Remove a DOTS and its configuration
  launch <name>               Set the target DOTS (logout to apply)
  reset                       Reset session state
  run <name> -- <cmd...>      Run a command inside a DOTS environment
  env <name>                  Print the environment that activates a DOTS
  backup [<name>]             Create a local tar.gz backup
  restore <file.tar.gz>       Restore a backup
  selector                    Launch DOTS! Manager (grid)
  manager                     Launch DOTS! Manager (alias)
  protect list                Show protected global paths
  protect check <path>        Exit 0 if protected, 1 otherwise
  doctor                      Check runtime dependencies
  version | --version         Print version
  help | --help               This text
EOF
}

cmd_list() {
    registry_init
    if [[ $(jq -r '.dots | to_entries[] | select(.value.internal != true) | .key' \
             "$DOTS_REGISTRY" | wc -l) -eq 0 ]]; then
        printf 'No DOTS installed.\n'
        printf 'Install one:  dots adopt <dir>  then  dots install-local <dir>\n'
        return 0
    fi
    local cur; cur="$(dots_current)"
    printf '   %-22s %-10s %s\n' NAME VERSION DESCRIPTION
    printf '   %-22s %-10s %s\n' ---- ------- -----------
    local n v d mark
    while IFS=$'\t' read -r n v d; do
        [[ -z $n ]] && continue
        [[ $n == "$cur" ]] && mark='*' || mark=' '
        printf '%s  %-22s %-10s %s\n' "$mark" "$n" "$v" "$d"
    done < <(registry_tsv)
    [[ -n $cur ]] && printf '\n   * = current DOTS\n'
}

cmd_doctor() {
    local -a required=(pacman jq rofi foot Hyprland)
    local -a optional=(rsync hyprctl)
    local b fail=0
    for b in "${required[@]}"; do
        if command -v "$b" >/dev/null 2>&1; then
            printf '  ok      %s\n' "$b"
        else
            printf '  MISSING %s (required)\n' "$b"; fail=1
        fi
    done
    for b in "${optional[@]}"; do
        if command -v "$b" >/dev/null 2>&1; then
            printf '  ok      %s\n' "$b"
        else
            printf '  warn    %s (optional)\n' "$b"
        fi
    done
    printf '\n  DOTS_DATA : %s\n  DOTS_CONF : %s\n' "$DOTS_DATA" "$DOTS_CONF"
    local session_found=0 f
    for f in /usr/share/wayland-sessions/dots.desktop \
             /usr/local/share/wayland-sessions/dots.desktop \
             "$HOME/.local/share/wayland-sessions/dots.desktop"; do
        [[ -f $f ]] && { printf '  session  : %s\n' "$f"; session_found=1; }
    done
    [[ $session_found == 0 ]] && printf '  session  : MISSING (SDDM will not show DOTS!)\n'
    (( fail )) && return 1 || return 0
}

cmd_protect() {
    kds_protect_load
    case "${1:-list}" in
        list)
            printf 'Protected global paths:\n'
            printf '  %s\n' "${DOTS_PROTECTED_PATHS[@]}" ;;
        check)
            [[ -n ${2:-} ]] || die "Usage: dots protect check <path>"
            if kds_protect_check "$2"; then
                printf 'PROTECTED (%s): %s\n' "$DOTS_PROTECT_REASON" "$2"
            else
                printf 'NOT protected: %s\n' "$2"; return 1
            fi ;;
        *) die "Unknown protect subcommand: $1" ;;
    esac
}

[[ -d $DOTS_DATA ]] || die "DOTS! is not installed at $DOTS_DATA"

cmd="${1:-help}"; shift || true
case "$cmd" in
    list|ls)        registry_init; cmd_list ;;
    adopt)          registry_init; dots_adopt "${1:-}" ;;
    install-local|import) registry_init; dots_install_local "${1:-}" ;;
    remove|rm)      registry_init; dots_remove "${1:-}" ;;
    launch)         registry_init; dots_launch "${1:-}" "${2:-}" ;;
    reset)          registry_init; dots_reset ;;
    run)            registry_init; dots_run "$@" ;;
    env)            registry_init; kds_env_snippet "${1:?DOTS name required}" ;;
    backup)         registry_init; dots_backup "${1:-}" ;;
    restore)        registry_init; dots_restore "${1:-}" ;;
    selector)       exec "$DOTS_CORE/selector/selector.sh" ;;
    manager)        exec "$DOTS_CORE/manager/manager.sh" ;;
    protect)        cmd_protect "$@" ;;
    doctor)         cmd_doctor ;;
    version|--version|-v) printf 'DOTS! %s\n' "$(tr -d '\n' <"$DOTS_DATA/VERSION")" ;;
    help|--help|-h) usage ;;
    "") exec "$DOTS_CORE/selector/selector.sh" ;;
    *) err "Unknown command: $cmd"; usage; exit 2 ;;
esac
RUNTIME_EOF
}

write_kds_launch() {
    write_file "$DOTS_BIN/dots-launch" 755 <<'RUNTIME_EOF'
#!/usr/bin/env bash
# DOTS! session launcher v1.9.1
# Stage 1: spawn Hyprland with explicit -c config, spawn selector from bash
# Stage 2: read state/target, relaunch with that DOTS
set -Eeuo pipefail

DOTS_DATA="${DOTS_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/DOTS!}"
STATE="$DOTS_DATA/state"
DOTS="$DOTS_DATA/dots"
BASE_DOT="_dots-base"
LOG="$DOTS_DATA/logs/dots.log"

mkdir -p "$STATE" "$DOTS_DATA/logs"
log() { printf '%s [LAUNCH] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >>"$LOG" 2>/dev/null || true; }

log "=== dots-launch v1.9.1"
log "DOTS_DATA=$DOTS_DATA"

BASE_DIR="$DOTS/$BASE_DOT"
BASE_CFG_DIR="$BASE_DIR/config/hypr"
[[ -d $BASE_CFG_DIR ]] || { log "FATAL: $BASE_CFG_DIR missing"; exit 1; }

BASE_CFG=""
[[ -f $BASE_CFG_DIR/hyprland.lua  ]] && BASE_CFG="$BASE_CFG_DIR/hyprland.lua"
[[ -z $BASE_CFG && -f $BASE_CFG_DIR/hyprland.conf ]] && BASE_CFG="$BASE_CFG_DIR/hyprland.conf"
[[ -n $BASE_CFG ]] || { log "FATAL: no base config"; exit 1; }
log "Base config: $BASE_CFG"

if ! Hyprland --verify-config -c "$BASE_CFG" >/dev/null 2>&1; then
    log "FATAL: verify-config failed"
    exit 1
fi

rm -f "$STATE/target"

# Stop any stale systemd-managed Hyprland from a previous session
if command -v systemctl >/dev/null 2>&1; then
    if systemctl --user is-active 'wayland-wm@hyprland.desktop.service' >/dev/null 2>&1; then
        log "Stopping stale wayland-wm@hyprland.desktop.service"
        systemctl --user stop 'wayland-wm@hyprland.desktop.service' 2>/dev/null || true
        sleep 1
    fi
fi

# Snapshot existing wayland sockets to detect the new one
BEFORE_SOCKETS="$(ls "$XDG_RUNTIME_DIR"/wayland-* 2>/dev/null | sort || true)"

# Launch Hyprland (bare binary, explicit -c)
log "Stage 1: spawning Hyprland -c $BASE_CFG"
env \
    XDG_CONFIG_HOME="$BASE_DIR/config" \
    XDG_STATE_HOME="$BASE_DIR/state" \
    XDG_CACHE_HOME="$BASE_DIR/cache" \
    XDG_DATA_DIRS="$BASE_DIR/data:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" \
    XDG_CURRENT_DESKTOP="Hyprland" \
    XDG_SESSION_DESKTOP="Hyprland" \
    DESKTOP_SESSION="dots" \
    DOTS_DOT_NAME="$BASE_DOT" \
    DOTS_DOT_ROOT="$BASE_DIR" \
    Hyprland -c "$BASE_CFG" &
HYPR_PID=$!
log "Hyprland PID=$HYPR_PID"

# Wait for new wayland socket
WL_DISPLAY=""
for i in $(seq 1 100); do
    if ! kill -0 $HYPR_PID 2>/dev/null; then
        log "Hyprland exited early (iter $i)"
        break
    fi
    AFTER_SOCKETS="$(ls "$XDG_RUNTIME_DIR"/wayland-* 2>/dev/null | sort || true)"
    NEW="$(comm -13 <(echo "$BEFORE_SOCKETS") <(echo "$AFTER_SOCKETS") 2>/dev/null | grep -v '^$' || true)"
    if [[ -n $NEW ]]; then
        WL_DISPLAY="$(echo "$NEW" | head -1 | xargs -r basename)"
        log "New Wayland socket: $WL_DISPLAY (iter $i)"
        break
    fi
    sleep 0.1
done

if [[ -n $WL_DISPLAY ]]; then
    export WAYLAND_DISPLAY="$WL_DISPLAY"
else
    WL_DISPLAY="$(ls -t "$XDG_RUNTIME_DIR"/wayland-[0-9]* 2>/dev/null | head -1 | xargs -r basename || echo 'wayland-1')"
    export WAYLAND_DISPLAY="$WL_DISPLAY"
    log "WARN: guessing WAYLAND_DISPLAY=$WL_DISPLAY"
fi

sleep 2  # let compositor stabilize

log "Spawning dots-selector --boot"
env PATH="$DOTS_DATA/bin:$HOME/.local/bin:$PATH" DOTS_DATA="$DOTS_DATA" \
    "$DOTS_DATA/bin/dots-selector" --boot \
    >>"$DOTS_DATA/logs/selector-boot.log" 2>&1 &
SEL_PID=$!
log "Selector PID=$SEL_PID"

# Emergency fallback: kalau selector mati <1s, buka foot
sleep 1
if ! kill -0 $SEL_PID 2>/dev/null; then
    log "Selector died within 1s - spawning emergency foot"
    env XDG_CONFIG_HOME="$BASE_DIR/config" \
        XDG_STATE_HOME="$BASE_DIR/state" \
        XDG_CACHE_HOME="$BASE_DIR/cache" \
        WAYLAND_DISPLAY="$WL_DISPLAY" \
        DOTS_DATA="$DOTS_DATA" \
        DOTS_DOT_NAME="$BASE_DOT" \
        DOTS_DOT_ROOT="$BASE_DIR" \
        foot -T "DOTS! Emergency" -e bash &
fi

wait $HYPR_PID
HYPR_EXIT=$?
log "Hyprland exited code=$HYPR_EXIT"

if kill -0 $SEL_PID 2>/dev/null; then
    log "Killing leftover selector"
    kill $SEL_PID 2>/dev/null || true
    wait $SEL_PID 2>/dev/null || true
fi

target=""
[[ -r $STATE/target ]] && target="$(tr -d '\n' <"$STATE/target" | head -c 64)"
if [[ -z $target ]]; then
    log "No target after Stage 1. Exiting."
    exit 0
fi
[[ -d "$DOTS/$target/config" ]] || { log "Target '$target' no config"; exit 1; }

log "Stage 2: launching '$target'"
printf '%s\n' "$target" >"$STATE/current"
rm -f "$STATE/target"
chmod 600 "$STATE/current" 2>/dev/null || true

dot_dir="$DOTS/$target"
DOT_CFG=""
[[ -f $dot_dir/config/hypr/hyprland.lua  ]] && DOT_CFG="$dot_dir/config/hypr/hyprland.lua"
[[ -z $DOT_CFG && -f $dot_dir/config/hypr/hyprland.conf ]] && DOT_CFG="$dot_dir/config/hypr/hyprland.conf"

declare -a DOT_ARGS=()
[[ -n $DOT_CFG ]] && DOT_ARGS=(-c "$DOT_CFG")

systemctl --user stop 'wayland-wm@hyprland.desktop.service' 2>/dev/null || true

if [[ -n $DOT_CFG ]]; then
    log "Stage 2: Hyprland -c $DOT_CFG"
    env \
        XDG_CONFIG_HOME="$dot_dir/config" \
        XDG_STATE_HOME="$dot_dir/state" \
        XDG_CACHE_HOME="$dot_dir/cache" \
        XDG_DATA_DIRS="$dot_dir/data:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" \
        XDG_CURRENT_DESKTOP="Hyprland" \
        XDG_SESSION_DESKTOP="Hyprland" \
        DESKTOP_SESSION="$target" \
        DOTS_DOT_NAME="$target" \
        DOTS_DOT_ROOT="$dot_dir" \
        Hyprland "${DOT_ARGS[@]}"
else
    log "Stage 2: Hyprland (auto-detect config)"
    env \
        XDG_CONFIG_HOME="$dot_dir/config" \
        XDG_STATE_HOME="$dot_dir/state" \
        XDG_CACHE_HOME="$dot_dir/cache" \
        XDG_DATA_DIRS="$dot_dir/data:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" \
        XDG_CURRENT_DESKTOP="Hyprland" \
        XDG_SESSION_DESKTOP="Hyprland" \
        DESKTOP_SESSION="$target" \
        DOTS_DOT_NAME="$target" \
        DOTS_DOT_ROOT="$dot_dir" \
        Hyprland
fi
RUNTIME_EOF
}

write_wrappers() {
    write_file "$DOTS_BIN/dots-selector" 755 <<'RUNTIME_EOF'
#!/usr/bin/env bash
exec "$(dirname -- "$(readlink -f -- "$0")")/dots" selector
RUNTIME_EOF
    write_file "$DOTS_BIN/dots-manager" 755 <<'RUNTIME_EOF'
#!/usr/bin/env bash
exec "$(dirname -- "$(readlink -f -- "$0")")/dots" manager
RUNTIME_EOF
}

write_base_dots() {
    mkdir -p "$DOTS_DIR/_dots-base"/{config/hypr,data,state,cache}
    chmod 700 "$DOTS_DIR/_dots-base/state" "$DOTS_DIR/_dots-base/cache"

    local hypr_format="conf"
    local pl pc
    pl="$(mktemp --suffix=.lua)"; pc="$(mktemp --suffix=.conf)"
    printf -- '-- probe\n' >"$pl"
    printf 'monitor=,preferred,auto,1\n' >"$pc"
    if Hyprland --verify-config -c "$pl" >/dev/null 2>&1; then hypr_format="lua"
    elif Hyprland --verify-config -c "$pc" >/dev/null 2>&1; then hypr_format="conf"
    fi
    rm -f "$pl" "$pc"
    info "Hyprland config format: $hypr_format"

    write_file "$DOTS_DIR/_dots-base/dots.json" 644 <<JSONEOF
{
  "schema": 1,
  "name": "_dots-base",
  "version": "$DOTS_VERSION",
  "description": "DOTS! boot session (blank + selector spawned by dots-launch)",
  "internal": true,
  "isolation": { "data": false },
  "dependencies": ["hyprland"],
  "env": {},
  "files": [],
  "hypr_format": "$hypr_format"
}
JSONEOF

    if [[ $hypr_format == lua ]]; then
        rm -f "$DOTS_DIR/_dots-base/config/hypr/hyprland.conf"
        write_file "$DOTS_DIR/_dots-base/config/hypr/hyprland.lua" 644 <<'LUAEOF'
-- DOTS! boot session - intentionally blank.
-- dots-launch spawns the selector; this file only needs to parse.
LUAEOF
        ok "Base config: hyprland.lua (blank, selector spawned externally)"
    else
        rm -f "$DOTS_DIR/_dots-base/config/hypr/hyprland.lua"
        write_file "$DOTS_DIR/_dots-base/config/hypr/hyprland.conf" 644 <<'CONFEOF'
monitor=,preferred,auto,1
CONFEOF
        ok "Base config: hyprland.conf (blank)"
    fi
}

write_registry() {
    printf '{"schema":1,"dots":{}}\n' >"$DOTS_REGISTRY"
    jq empty "$DOTS_REGISTRY" || die "Registry JSON invalid after init"
}

# ============================================================================
# SESSION FILE
# ============================================================================
write_session_file() {
    step "SDDM" "Installing DOTS! session entry (SDDM config untouched)"

    local content
    content="[Desktop Entry]
Name=DOTS! (Hyprland)
Comment=Hyprland via DOTS! Manager
Exec=$DOTS_BIN/dots-launch
Type=Application
DesktopNames=Hyprland"

    local installed=""
    local dir
    for dir in "${DOTS_SESSION_DIRS[@]}"; do
        local target="$dir/dots.desktop"
        if [[ -f $target ]]; then
            local bak="$target.bak-$(date +%s)"
            if sudo cp -a "$target" "$bak" 2>/dev/null; then
                info "Existing session backed up: $bak"
            fi
        fi
        if sudo mkdir -p "$dir" 2>/dev/null \
           && printf '%s\n' "$content" | sudo tee "$target" >/dev/null 2>&1 \
           && sudo chmod 644 "$target"; then
            ok "Session installed: $target"
            installed="$target"
            break
        fi
    done

    if [[ -z $installed ]]; then
        warn "Could not write to any system session directory."
        warn "Falling back to user directory — SDDM may NOT show DOTS!."
        local user_dir="$HOME/.local/share/wayland-sessions"
        mkdir -p "$user_dir"
        printf '%s\n' "$content" >"$user_dir/dots.desktop"
        chmod 644 "$user_dir/dots.desktop"
        installed="$user_dir/dots.desktop"
        warn "Session installed: $installed"
        warn "If DOTS! does not appear in SDDM, run:"
        warn "  sudo cp $installed /usr/share/wayland-sessions/"
    fi

    if [[ $installed != "$DOTS_OLD_USER_SESSION" ]] \
       && [[ -f $DOTS_OLD_USER_SESSION ]]; then
        rm -f "$DOTS_OLD_USER_SESSION"
        info "Removed obsolete user-level session: $DOTS_OLD_USER_SESSION"
    fi
}

link_bins() {
    mkdir -p "$DOTS_USER_BIN"
    local e
    for e in dots dots-selector dots-manager dots-launch; do
        ln -sfn "$DOTS_BIN/$e" "$DOTS_USER_BIN/$e"
    done
}

write_all_runtime() {
    step "CORE" "Writing DOTS! runtime modules"
    write_core_lib
    write_env_lib
    write_dots_lib
    write_app_isolation_lib
    write_protection_conf
    write_kds_conf
    write_selector_sh
    write_selector_cli_sh
    write_manager_sh
    write_kds_bin
    write_kds_launch
    write_wrappers
    printf '%s\n' "$DOTS_VERSION" >"$DOTS_DATA/VERSION"
    chmod 644 "$DOTS_DATA/VERSION"
    ok "Runtime modules written"
}

# ============================================================================
# REGISTRY MIGRATION
# ============================================================================
migrate_registry() {
    [[ -f $DOTS_REGISTRY ]] || return 0
    local tmp; tmp="$(mktemp "${DOTS_REGISTRY}.mig.XXXXXX")"
    if jq '
        .schema = 1
        | .dots = (.dots // {})
        | .dots |= with_entries(
            .value |= (
                .internal     = (.internal // false)
                | .isolation  = (.isolation // {data:false})
                | .env        = (.env // {})
                | .dependencies = (.dependencies // [])
            )
        )
    ' "$DOTS_REGISTRY" >"$tmp"; then
        mv -f "$tmp" "$DOTS_REGISTRY"
        ok "Registry migrated to current schema"
    else
        rm -f "$tmp"
        warn "Registry migration skipped (unexpected structure)"
    fi
}

# ============================================================================
# VALIDATION
# ============================================================================
validate_install() {
    local failed=0
    step "CHK" "Validating installation"

    local p
    for p in "${REQUIRED_PKGS[@]}"; do
        if pkg_installed "$p"; then ok "Package: $p"
        else err "Package missing: $p"; failed=1; fi
    done

    local d
    for d in "$DOTS_CORE/lib" "$DOTS_CORE/selector" "$DOTS_CORE/manager" \
             "$DOTS_CORE/protection" "$DOTS_CORE/config" \
             "$DOTS_DIR" "$DOTS_BACKUPS" "$DOTS_LOGS" "$DOTS_CACHE" \
             "$DOTS_SETTINGS" "$DOTS_STATE" "$DOTS_BIN"; do
        if [[ -d $d ]]; then ok "Dir: $d"
        else err "Missing dir: $d"; failed=1; fi
    done

    local e
    for e in dots dots-selector dots-manager dots-launch; do
        if [[ -x $DOTS_BIN/$e ]]; then ok "Exec: $DOTS_BIN/$e"
        else err "Missing exec: $DOTS_BIN/$e"; failed=1; fi
    done

    if [[ -x $DOTS_CORE/selector/selector-cli.sh ]]; then
        ok "Exec: $DOTS_CORE/selector/selector-cli.sh"
    else err "Missing selector-cli.sh"; failed=1; fi

    if jq empty "$DOTS_REGISTRY" 2>/dev/null; then ok "Registry is valid JSON"
    else err "Registry JSON invalid"; failed=1; fi

    local base_conf="$DOTS_DIR/_dots-base/config/hypr/hyprland.conf"
    local base_lua="$DOTS_DIR/_dots-base/config/hypr/hyprland.lua"
    local base_file=""
    [[ -f $base_lua  ]] && base_file="$base_lua"
    [[ -z $base_file && -f $base_conf ]] && base_file="$base_conf"
    if [[ -n $base_file ]]; then
        ok "Base DOTS present ($base_file)"
    local launch_script="$DOTS_BIN/dots-launch"
    if [[ -x $launch_script ]]; then
        if grep -q 'dots-selector --boot' "$launch_script"; then
            ok "dots-launch spawns boot selector"
        else
            err "dots-launch does not spawn boot selector"; failed=1
        fi
        if grep -q 'Hyprland -c' "$launch_script"; then
            ok "dots-launch passes explicit config to Hyprland"
        else
            err "dots-launch does not pass explicit config"; failed=1
        fi
    else
        err "dots-launch missing"; failed=1
    fi
    else
        err "Base DOTS missing (no hyprland.lua or hyprland.conf)"; failed=1
    fi

    local sf found=0
    for sf in /usr/share/wayland-sessions/dots.desktop \
              /usr/local/share/wayland-sessions/dots.desktop \
              "$HOME/.local/share/wayland-sessions/dots.desktop"; do
        [[ -f $sf ]] && { ok "Session entry: $sf"; found=1; }
    done
    [[ $found == 0 ]] && { err "No session file — DOTS! will NOT appear in SDDM"; failed=1; }

    if "$DOTS_BIN/dots" --version >/dev/null 2>&1; then ok "dots --version works"
    else err "dots --version failed"; failed=1; fi

    command -v rofi >/dev/null 2>&1 && ok "rofi available" || { err "rofi missing"; failed=1; }
    command -v foot >/dev/null 2>&1 && ok "foot available" || { err "foot missing"; failed=1; }

    if pkg_installed sddm; then
        if pacman -Qkk sddm >/dev/null 2>&1; then
            ok "SDDM package files intact (untouched by DOTS!)"
        else
            warn "SDDM files may have been modified outside DOTS! — review manually."
        fi
    fi

    if (( failed )); then
        err "Validation failed — see above."
        return 1
    fi
    ok "All validation checks passed."
}

# ============================================================================
# HIGH-LEVEL ACTIONS
# ============================================================================
do_install() {
    banner
    require_arch
    require_user
    require_tools

    local is_update=false old_version=""
    if [[ -f $DOTS_DATA/VERSION ]]; then
        is_update=true
        old_version="$(tr -d '\n' <"$DOTS_DATA/VERSION" 2>/dev/null || echo '?')"
        step "UPD" "Existing DOTS! detected: v$old_version"
        info "New version   : v$DOTS_VERSION"
        info "Preserved     : dots/, backups/, registry.json, state/, logs/"
        info "Overwritten   : bin/, core/"
        say ""
        if [[ ${DOTS_SKIP_UPDATE_CONFIRM:-0} != 1 ]]; then
            confirm "Continue with update/reinstall?" \
                || { info "Aborted."; return 1; }
        fi
        if [[ -f $DOTS_REGISTRY ]]; then
            mkdir -p "$DOTS_BACKUPS"
            local bak="$DOTS_BACKUPS/registry-$(date +%Y%m%d-%H%M%S).json"
            cp -a "$DOTS_REGISTRY" "$bak"
            ok "Registry backed up: $bak"
        fi
    fi

    step "DIR" "Creating DOTS! directory structure"
    mkdir_tree
    ok "Directories ready at $DOTS_DATA"

    step "PKG" "Checking and installing dependencies"
    ensure_packages "${REQUIRED_PKGS[@]}"

    write_all_runtime

    step "DOTS" "Preparing base session and DOTS registry"
    write_base_dots
    if [[ ! -f $DOTS_REGISTRY ]]; then
        write_registry
    else
        migrate_registry
        # _dots-base is infrastructure, not a DOTS — drop any legacy entry
        local tmp; tmp="$(mktemp)"
        jq 'del(.dots["_dots-base"])' "$DOTS_REGISTRY" >"$tmp" \
            && mv -f "$tmp" "$DOTS_REGISTRY"
        jq empty "$DOTS_REGISTRY" || die "Registry JSON invalid after cleanup"
    fi
    ok "Registry ready (v$DOTS_VERSION) — _dots-base hidden"

    write_session_file

    step "BIN" "Creating command symlinks"
    link_bins
    case ":$PATH:" in
        *":$DOTS_USER_BIN:"*) : ;;
        *) warn "$DOTS_USER_BIN is not in PATH — add it to your shell rc." ;;
    esac
    ok "Commands linked in $DOTS_USER_BIN"

    if ! validate_install; then
        err "Installation did NOT pass validation."
        return 1
    fi

    hr
    ok "DOTS! $DOTS_VERSION installed successfully"
    say ""
    say "  ${BOLD}Behaviour${X}"
    say "  Each login shows a blank screen, then the DOTS! selector."
    say "  Pick a DOTS; nothing auto-launches on its own."
    say ""
    say "  ${BOLD}Install a DOTS${X}"
    say "  If the DOTS has dots.json:"
    say "    ${C}dots install-local /path/to/Dots${X}"
    say "  If it doesn't:"
    say "    ${C}dots adopt /path/to/Dots${X}"
    say "    ${C}dots install-local /path/to/Dots${X}"
    say ""
    say "  ${BOLD}Escape hatch${X}"
    say "  If a DOTS breaks login:"
    say "    Ctrl+Alt+F2 → ${C}dots reset${X} → back to boot selector"
    hr
    return 0
}

do_repair() {
    banner
    require_arch; require_user; require_tools
    [[ -d $DOTS_DATA ]] || die "No DOTS! installation found at $DOTS_DATA"
    info "Repair / Update mode: rewrites runtime, keeps DOTS and registry."
    DOTS_SKIP_UPDATE_CONFIRM=1 do_install
}

do_check() {
    banner
    local kind=0
    detect_arch_family || kind=$?
    case $kind in
        0) ok "Officially recommended distribution: ${DISTRO_NAME}" ;;
        1) ok "Arch-based distribution: ${DISTRO_NAME}"
           say "  (derivative — some behaviour may differ from vanilla Arch Linux)" ;;
        *) err "Unsupported distribution: ${DISTRO_NAME}" ;;
    esac
    say "  ${BOLD}System${X}"
    say "  OS             : ${DISTRO_NAME}"
    say "  Kernel         : $(uname -r)"
    say "  User           : $USER (uid $EUID)"
    say "  DOTS_DATA       : $DOTS_DATA"
    say ""
    say "  ${BOLD}Packages${X}"
    local p
    for p in "${REQUIRED_PKGS[@]}"; do
        if pkg_installed "$p"; then ok "$p"; else err "$p (MISSING)"; fi
    done
    say ""
    say "  ${BOLD}Filesystem${X}"
    local d
    for d in "$DOTS_DATA" "$DOTS_CORE" "$DOTS_DIR"; do
        [[ -e $d ]] && ok "$d" || err "$d (missing)"
    done
    say ""
    say "  ${BOLD}Session entry${X}"
    local sf found=0
    for sf in /usr/share/wayland-sessions/dots.desktop \
              /usr/local/share/wayland-sessions/dots.desktop \
              "$HOME/.local/share/wayland-sessions/dots.desktop"; do
        [[ -f $sf ]] && { ok "$sf"; found=1; }
    done
    [[ $found == 0 ]] && err "No session file — DOTS! will NOT appear in SDDM"
    say ""
    if [[ -x $DOTS_BIN/dots ]]; then
        say "  ${BOLD}DOTS! self-check${X}"
        "$DOTS_BIN/dots" doctor || true
    fi
}

do_uninstall() {
    banner
    require_user
    [[ -d $DOTS_DATA ]] || { info "No DOTS! installation at $DOTS_DATA"; return 0; }

    warn "This will remove:"
    say  "    • $DOTS_DATA"
    say  "    • session files in /usr/share/wayland-sessions/ or /usr/local/"
    say  "    • $DOTS_USER_BIN/{dots,dots-selector,dots-manager,dots-launch}"
    say  ""
    confirm "Continue with uninstallation?" || { info "Cancelled."; return 0; }

    local keep_dots=true keep_backups=true
    (ls -1 "$DOTS_DIR" 2>/dev/null | grep -v '^_dots-base$' | grep -q .) \
        && confirm "DELETE all user DOTS?" && keep_dots=false
    (ls -1 "$DOTS_BACKUPS" 2>/dev/null | grep -q .) \
        && confirm "DELETE all backups?" && keep_backups=false

    local preserve_tmp=""
    if [[ $keep_dots == true ]] || [[ $keep_backups == true ]]; then
        preserve_tmp="$(mktemp -d)"
        [[ $keep_dots == true    && -d $DOTS_DIR    ]] && cp -a "$DOTS_DIR"    "$preserve_tmp/"
        [[ $keep_backups == true && -d $DOTS_BACKUPS ]] && cp -a "$DOTS_BACKUPS" "$preserve_tmp/"
    fi

    rm -rf -- "$DOTS_DATA"
    sudo rm -f /usr/share/wayland-sessions/dots.desktop 2>/dev/null || true
    sudo rm -f /usr/local/share/wayland-sessions/dots.desktop 2>/dev/null || true
    rm -f "$DOTS_OLD_USER_SESSION"
    rm -f "$DOTS_USER_BIN/dots" "$DOTS_USER_BIN/dots-selector" \
          "$DOTS_USER_BIN/dots-manager" "$DOTS_USER_BIN/dots-launch"

    if [[ -n $preserve_tmp ]]; then
        mkdir -p "$DOTS_DATA"
        [[ -d $preserve_tmp/dots    ]] && mv "$preserve_tmp/dots"    "$DOTS_DATA/"
        [[ -d $preserve_tmp/backups ]] && mv "$preserve_tmp/backups" "$DOTS_DATA/"
        rm -rf -- "$preserve_tmp"
        info "Preserved: $DOTS_DATA/dots and $DOTS_DATA/backups (if any)"
    fi

    ok "DOTS! Manager uninstalled. SDDM and your ~/.config were never modified."
}

# ============================================================================
# MENU
# ============================================================================
# -- Self-check: verify installer integrity before doing anything -----------
self_check() {
    local -a required=(
        detect_arch_family require_arch require_user require_tools
        pkg_installed ensure_packages write_file mkdir_tree
        write_core_lib write_env_lib write_dots_lib write_app_isolation_lib
        write_protection_conf write_kds_conf
        write_selector_sh write_selector_cli_sh write_manager_sh
        write_kds_bin write_kds_launch write_wrappers
        write_base_dots write_registry write_session_file
        link_bins write_all_runtime migrate_registry
        validate_install do_install do_repair do_check do_uninstall
        main_menu
    )
    local -a missing=()
    local fn
    for fn in "${required[@]}"; do
        declare -F "$fn" >/dev/null 2>&1 || missing+=("$fn")
    done
    if ((${#missing[@]})); then
        printf '\n%s✗ Installer is incomplete.%s\n' "$R" "$X" >&2
        printf '  Missing function(s):\n' >&2
        printf '    %s\n' "${missing[@]}" >&2
        printf '\n  This install.sh is corrupted or partially patched.\n' >&2
        printf '  Restore from a backup:\n' >&2
        printf '    ls install.sh.bak.*\n' >&2
        printf '    cp install.sh.bak.<timestamp> install.sh\n' >&2
        exit 1
    fi
}

main_menu() {
    self_check
    banner
    say ""
    local label="Install DOTS!"
    [[ -d $DOTS_DATA ]] && label="Install / Update DOTS!"
    say "  ${BOLD}[1]${X} $label"
    say "  ${BOLD}[2]${X} Repair / Update DOTS!"
    say "  ${BOLD}[3]${X} Check System"
    say "  ${BOLD}[4]${X} Uninstall DOTS!"
    say "  ${BOLD}[5]${X} Exit"
    say ""
    local choice
    printf 'Choice [1-5]: '
    read -r choice || true
    case "${choice:-5}" in
        1) do_install ;;
        2) do_repair ;;
        3) do_check ;;
        4) do_uninstall ;;
        5|"") info "Exiting."; exit 0 ;;
        *) err "Invalid choice: $choice"; exit 2 ;;
    esac
}

main_menu
