#!/usr/bin/env bash
# ============================================================================
# KDS — Khidir DOTS System
# Full System Installer / Updater
# v1.2.0
# ----------------------------------------------------------------------------
# Run as a NORMAL USER. sudo is used only for pacman and session file.
# ============================================================================
set -eEuo pipefail

KDS_VERSION="1.6.1"
KDS_OS_RELEASE_FILE="${KDS_OS_RELEASE_FILE:-/etc/os-release}"

# -- Paths (XDG) -------------------------------------------------------------
KDS_DATA="${KDS_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/KDS}"
KDS_CONF="${KDS_CONF:-${XDG_CONFIG_HOME:-$HOME/.config}/KDS}"
KDS_BIN="$KDS_DATA/bin"
KDS_CORE="$KDS_DATA/core"
KDS_DOTS="$KDS_DATA/dots"
KDS_BACKUPS="$KDS_DATA/backups"
KDS_LOGS="$KDS_DATA/logs"
KDS_CACHE="$KDS_DATA/cache"
KDS_SETTINGS="$KDS_DATA/settings"
KDS_STATE="$KDS_DATA/state"
KDS_REGISTRY="$KDS_DATA/registry.json"
KDS_USER_BIN="$HOME/.local/bin"

# Session file: SDDM scans these directories reliably
KDS_SESSION_DIRS=(
    "/usr/share/wayland-sessions"
    "/usr/local/share/wayland-sessions"
)
KDS_OLD_USER_SESSION="$HOME/.local/share/wayland-sessions/kds.desktop"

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
 ██╗  ██╗██████╗ ███████╗
 ██║ ██╔╝██╔══██╗██╔════╝
 █████╔╝ ██║  ██║███████╗
 ██╔═██╗ ██║  ██║╚════██║
 ██║  ██╗██████╔╝███████║
 ╚═╝  ╚═╝╚═════╝ ╚══════╝${X}
${BOLD}KDS — KHIDIR DOTS SYSTEM${X}
Full System Installer / Updater  ${D}v${KDS_VERSION}${X}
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
    local file="${KDS_OS_RELEASE_FILE:-/etc/os-release}"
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
           say "KDS is primarily designed and recommended for vanilla Arch Linux."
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
           err "KDS supports Arch Linux and Arch-based distributions only:"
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
        "$KDS_CORE"/{lib,selector,manager,protection,config} \
        "$KDS_DOTS" "$KDS_BACKUPS" "$KDS_LOGS" "$KDS_CACHE" \
        "$KDS_SETTINGS" "$KDS_STATE" "$KDS_BIN" "$KDS_CONF"
    chmod 700 "$KDS_STATE" "$KDS_BACKUPS" "$KDS_LOGS"
    chmod 755 "$KDS_CORE" "$KDS_DOTS" "$KDS_CACHE" "$KDS_SETTINGS" \
              "$KDS_BIN" "$KDS_CONF"
}

write_core_lib() {
    write_file "$KDS_CORE/lib/core.sh" 644 <<'RUNTIME_EOF'
#!/usr/bin/env bash
[[ -n ${KDS_CORE_SH:-} ]] && return 0
KDS_CORE_SH=1

KDS_DATA="${KDS_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/KDS}"
KDS_CONF="${KDS_CONF:-${XDG_CONFIG_HOME:-$HOME/.config}/KDS}"
KDS_CORE="$KDS_DATA/core"
KDS_DOTS="$KDS_DATA/dots"
KDS_BACKUPS="$KDS_DATA/backups"
KDS_LOGS="$KDS_DATA/logs"
KDS_CACHE="$KDS_DATA/cache"
KDS_SETTINGS="$KDS_DATA/settings"
KDS_STATE="$KDS_DATA/state"
KDS_REGISTRY="$KDS_DATA/registry.json"
KDS_LOG_FILE="$KDS_LOGS/kds.log"
KDS_PROTECTION_FILE="$KDS_CORE/protection/protected.conf"
KDS_VERSION="$(tr -d '\n' <"$KDS_DATA/VERSION" 2>/dev/null || printf 'unknown')"

if [[ -t 1 ]]; then
    R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; C=$'\e[36m'
    D=$'\e[2m';  X=$'\e[0m';  BOLD=$'\e[1m'
else
    R=; G=; Y=; C=; D=; X=; BOLD=
fi

_kds_log() {
    mkdir -p "$KDS_LOGS" 2>/dev/null || return 0
    printf '%s [%s] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" "$2" \
        >>"$KDS_LOG_FILE" 2>/dev/null || true
}
info() { _kds_log INFO "$*"; printf '%s•%s %s\n' "$C" "$X" "$*"; }
ok()   { _kds_log OK   "$*"; printf '%s✓%s %s\n' "$G" "$X" "$*"; }
warn() { _kds_log WARN "$*"; printf '%s!%s %s\n' "$Y" "$X" "$*" >&2; }
err()  { _kds_log ERR  "$*"; printf '%s✗%s %s\n' "$R" "$X" "$*" >&2; }
die()  { err "$*"; exit 1; }

confirm() {
    local prompt="$1" reply
    [[ ${KDS_ASSUME_YES:-0} == 1 ]] && return 0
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
    mkdir -p "$(dirname "$KDS_REGISTRY")"
    [[ -s $KDS_REGISTRY ]] || printf '{"schema":1,"dots":{}}\n' >"$KDS_REGISTRY"
    jq empty "$KDS_REGISTRY" 2>/dev/null \
        || die "Registry is not valid JSON: $KDS_REGISTRY"
}
registry_has() {
    jq -e --arg n "$1" '.dots | has($n)' "$KDS_REGISTRY" >/dev/null 2>&1
}
registry_names() {
    jq -r '.dots | to_entries[] | select(.value.internal != true) | .key' \
        "$KDS_REGISTRY" 2>/dev/null | LC_ALL=C sort
}
registry_field() {
    jq -r --arg n "$1" --arg f "$2" '.dots[$n][$f] // empty' \
        "$KDS_REGISTRY" 2>/dev/null | tr -d '\n'
}
registry_put() {
    local name="$1" obj="$2" tmp
    tmp="$(mktemp "${KDS_REGISTRY}.tmp.XXXXXX")"
    if ! jq --arg n "$name" --argjson o "$obj" '.dots[$n]=$o' \
            "$KDS_REGISTRY" >"$tmp"; then
        rm -f -- "$tmp"; die "Failed to update registry"
    fi
    mv -f -- "$tmp" "$KDS_REGISTRY"
}
registry_del() {
    local tmp
    tmp="$(mktemp "${KDS_REGISTRY}.tmp.XXXXXX")"
    if ! jq --arg n "$1" 'del(.dots[$n])' "$KDS_REGISTRY" >"$tmp"; then
        rm -f -- "$tmp"; die "Failed to update registry"
    fi
    mv -f -- "$tmp" "$KDS_REGISTRY"
}
registry_tsv() {
    jq -r '.dots | to_entries[]
          | select(.value.internal != true)
          | [.key, (.value.version // "-"),
             ((.value.description // "") | gsub("\n";" "))] | @tsv' \
        "$KDS_REGISTRY" 2>/dev/null
}

kds_protect_load() {
    KDS_PROTECTED_PATHS=()
    [[ -r $KDS_PROTECTION_FILE ]] || return 0
    local line
    while IFS= read -r line; do
        line="${line%%#*}"
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [[ -z $line ]] && continue
        KDS_PROTECTED_PATHS+=("$line")
    done <"$KDS_PROTECTION_FILE"
    local uf="$KDS_CONF/protected.paths"
    if [[ -r $uf ]]; then
        while IFS= read -r line; do
            line="${line%%#*}"
            line="${line#"${line%%[![:space:]]*}"}"
            line="${line%"${line##*[![:space:]]}"}"
            [[ -z $line ]] && continue
            KDS_PROTECTED_PATHS+=("$line")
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
            [[ $norm == "$KDS_CONF" || $norm == "$KDS_CONF"/* ]] && return 1
            KDS_PROTECT_REASON="user-shared ($prot)"
            return 0
        done
    fi
    for prot in "${KDS_PROTECTED_PATHS[@]}"; do
        [[ $norm == "$prot" || $norm == "$prot"/* ]] || continue
        KDS_PROTECT_REASON="$prot"
        return 0
    done
    return 1
}

kds_ui_rofi() {
    [[ ${KDS_UI:-auto} == cli ]] && return 1
    command -v rofi >/dev/null 2>&1 || return 1
    [[ -n ${WAYLAND_DISPLAY:-}${DISPLAY:-} ]] || return 1
}

kds_ui_menu() {
    local prompt="$1"; shift
    local -a entries=("$@")
    ((${#entries[@]})) || return 1

    if kds_ui_rofi; then
        local -a rofi_args=(-dmenu -i -no-custom -p "$prompt" -format i)
        [[ ${KDS_UI_BOOT:-0} == 1 ]] && rofi_args+=(-kb-cancel "")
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
    write_file "$KDS_CORE/lib/env.sh" 644 <<'RUNTIME_EOF'
#!/usr/bin/env bash
[[ -n ${KDS_ENV_SH:-} ]] && return 0
KDS_ENV_SH=1

kds_env_snippet() {
    local name="${1:?}"
    registry_has "$name" || { err "DOTS '$name' not installed"; return 1; }
    local root="$KDS_DOTS/$name"
    local manifest="$root/kds.json"
    local iso_data="false"
    if [[ -r $manifest ]]; then
        iso_data="$(jq -r '.isolation.data // false' "$manifest" 2>/dev/null)"
    fi
    printf 'export XDG_CONFIG_HOME=%q\n'  "$root/config"
    printf 'export XDG_STATE_HOME=%q\n'   "$root/state"
    printf 'export XDG_CACHE_HOME=%q\n'   "$root/cache"
    printf 'export KDS_DOT_NAME=%q\n'     "$name"
    printf 'export KDS_DOT_ROOT=%q\n'     "$root"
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
    write_file "$KDS_CORE/lib/dots.sh" 644 <<'RUNTIME_EOF'
#!/usr/bin/env bash
[[ -n ${KDS_DOTS_SH:-} ]] && return 0
KDS_DOTS_SH=1

dots_current() {
    [[ -r $KDS_STATE/current ]] && tr -d '\n' <"$KDS_STATE/current" || true
}
dots_set_target() {
    mkdir -p "$KDS_STATE"
    printf '%s\n' "$1" >"$KDS_STATE/target"
    chmod 600 "$KDS_STATE/target"
}

dots_install_local() {
    local src="${1:-}"
    [[ -n $src ]]   || die "Usage: kds install-local <directory>"
    [[ -d $src ]]   || die "Not a directory: $src"
    src="$(realpath -- "$src")"

    local manifest="$src/kds.json"
    if [[ ! -f $manifest ]]; then
        die "Missing kds.json in $src

Options:
  A) Auto-generate:  kds adopt $src
     Then retry:     kds install-local $src
  B) Write one manually (see examples)."
    fi
    jq empty "$manifest" 2>/dev/null || die "kds.json is not valid JSON"

    local name
    name="$(jq -r '.name // empty' "$manifest")"
    [[ -n $name ]]     || die "kds.json must define \"name\""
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
            skipped+=("$tgt (protected: $KDS_PROTECT_REASON)")
            warn "Protected global change detected: $tgt"
            warn "  → skipped by KDS protection (rule: $KDS_PROTECT_REASON)"
        fi
    done

    local dest="$KDS_DOTS/$name"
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
    [[ -n $src ]]   || die "Usage: kds adopt <directory>"
    [[ -d $src ]]   || die "Not a directory: $src"
    src="$(realpath -- "$src")"
    local manifest="$src/kds.json"
    if [[ -f $manifest ]]; then
        warn "kds.json already exists at $manifest"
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
    say "    2. Install:  kds install-local $src"
    say ""
}

dots_remove() {
    local name="${1:-}"
    [[ -n $name ]]       || die "Usage: kds remove <name>"
    registry_has "$name" || die "DOTS '$name' is not installed"
    [[ $(jq -r --arg n "$name" '.dots[$n].internal // false' "$KDS_REGISTRY") == true ]] \
        && die "Refusing to remove internal DOTS: $name"
    local dir="$KDS_DOTS/$name"
    confirm "Remove DOTS '$name' and its isolated configuration at $dir?" \
        || { warn "Cancelled"; return 1; }
    case "$(realpath -m -- "$dir")" in
        "$(realpath -m -- "$KDS_DOTS")"/*) : ;;
        *) die "Refusing to remove unexpected path: $dir" ;;
    esac
    rm -rf -- "$dir"
    registry_del "$name"
    [[ $(dots_current) == "$name" ]] && rm -f -- "$KDS_STATE/current" "$KDS_STATE/target"
    ok "Removed '$name'"
}

dots_launch() {
    local name="${1:-}" dry="${2:-}"
    [[ -n $name ]]       || die "Usage: kds launch <name> [--dry-run]"
    registry_has "$name" || die "DOTS '$name' is not installed"
    local root="$KDS_DOTS/$name"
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
    rm -f -- "$KDS_STATE/target" "$KDS_STATE/current"
    ok "Session state reset. Next login will show the selector."
}

dots_run() {
    local name="${1:?}"; shift
    (($#)) || die "Usage: kds run <name> -- <command...>"
    registry_has "$name" || die "DOTS '$name' is not installed"
    eval "$(kds_env_snippet "$name")"
    exec "$@"
}

dots_backup() {
    local name="${1:-$(dots_current)}"
    [[ -n $name ]]       || die "Usage: kds backup [<name>]  (no current DOTS set)"
    registry_has "$name" || die "DOTS '$name' is not installed"
    local src="$KDS_DOTS/$name/config"
    [[ -d $src ]] || die "No config to back up at $src"
    mkdir -p "$KDS_BACKUPS"
    local ts file
    ts="$(date +%Y%m%d-%H%M%S)"
    file="$KDS_BACKUPS/${name}-${ts}.tar.gz"
    tar -C "$KDS_DOTS/$name" -czf "$file" config 2>/dev/null \
        || { rm -f -- "$file"; die "Backup failed"; }
    ok "Backup: $file"
}

dots_restore() {
    local file="${1:-}"
    [[ -n $file && -f $file ]] || die "Usage: kds restore <backup.tar.gz>"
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
    local old="$KDS_DOTS/$name/config"
    [[ -d $old ]] && mv "$old" "$old.bak-$(date +%s)"
    mv "$tmp/config" "$old"
    ok "Restored '$name' from $base"
}
RUNTIME_EOF
}

write_protection_conf() {
    write_file "$KDS_CORE/protection/protected.conf" 644 <<'RUNTIME_EOF'
# KDS — Protected Paths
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
    write_file "$KDS_CORE/config/kds.conf" 644 <<'RUNTIME_EOF'
# KDS user settings (sourced as shell)
KDS_UI=auto
KDS_DEFAULT_DOTS=""
RUNTIME_EOF
}

write_selector_sh() {
    write_file "$KDS_CORE/selector/selector.sh" 755 <<'RUNTIME_EOF'
#!/usr/bin/env bash
set -eEuo pipefail

KDS_DATA="${KDS_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/KDS}"
KDS_CONF="${KDS_CONF:-${XDG_CONFIG_HOME:-$HOME/.config}/KDS}"
export KDS_DATA KDS_CONF

. "$KDS_DATA/core/lib/core.sh"
. "$KDS_DATA/core/lib/env.sh"
. "$KDS_DATA/core/lib/dots.sh"

BOOT_MODE=false
[[ ${1:-} == "--boot" ]] && BOOT_MODE=true
if $BOOT_MODE; then
    export KDS_UI_BOOT=1
fi

_terminal_fallback() {
    warn "Rofi unavailable - launching terminal selector"
    if command -v foot >/dev/null 2>&1; then
        exec foot --title "KDS Selector" \
             -e "$KDS_DATA/core/selector/selector-cli.sh"
    fi
    local t
    for t in alacritty kitty ghostty wezterm konsole xterm; do
        command -v "$t" >/dev/null 2>&1 || continue
        exec "$t" -e "$KDS_DATA/core/selector/selector-cli.sh"
    done
    kds_ui_info "No rofi and no terminal available.
Install:  sudo pacman -S rofi foot"
    exit 1
}

if $BOOT_MODE && ! command -v rofi >/dev/null 2>&1; then
    _terminal_fallback
fi

registry_init

ACT_APPLY="__kds_apply__"
ACT_CANCEL="__kds_cancel__"
ACT_INSTALL="__kds_install__"
ACT_ADOPT="__kds_adopt__"
ACT_MANAGER="__kds_manager__"
ACT_TERMINAL="__kds_terminal__"
ACT_RELOAD="__kds_reload__"
ACT_EXIT="__kds_exit__"

open_terminal_action() {
    if command -v foot >/dev/null 2>&1; then
        foot -T "KDS Terminal" &
        return 0
    fi
    local t
    for t in alacritty kitty ghostty wezterm konsole xterm; do
        command -v "$t" >/dev/null 2>&1 || continue
        "$t" &
        return 0
    done
    kds_ui_info "No terminal emulator available.
Install:  sudo pacman -S foot"
    return 1
}

install_action() {
    local p
    p="$(kds_ui_input "Path to DOTS directory (empty = cancel)")" || return 1
    [[ -z $p ]] && return 1
    if [[ ! -d $p ]]; then
        kds_ui_info "Not a directory: $p"
        return 1
    fi
    if [[ ! -f $p/kds.json ]]; then
        if confirm "No kds.json found. Run 'kds adopt' first?"; then
            if command -v foot >/dev/null 2>&1; then
                foot -T "KDS Adopt" -e bash -c \
                    "kds adopt '$p'; echo; echo 'Press Enter to close'; read"
            else
                kds adopt "$p" 2>&1 | head -40
            fi
        fi
        [[ -f $p/kds.json ]] || return 1
    fi
    if command -v foot >/dev/null 2>&1; then
        foot -T "KDS Install" -e bash -c \
            "kds install-local '$p'; echo; echo 'Press Enter to close'; read"
    else
        kds install-local "$p" 2>&1 | head -40
    fi
}

manager_action() {
    if command -v foot >/dev/null 2>&1; then
        foot -T "KDS Manager" -e bash -c \
            'kds manager; echo; echo "Press Enter to close"; read'
    else
        kds manager 2>/dev/null || true
    fi
}

while true; do
    mapfile -t names < <(registry_names)

    PENDING=""
    [[ -r $KDS_STATE/target ]] && PENDING="$(tr -d '\n' <"$KDS_STATE/target" | head -c 64)"

    entries=()
    actions=()

    if [[ -n $PENDING ]]; then
        entries+=("⚡  APPLY: switch to '$PENDING' (logout now)")
        actions+=("$ACT_APPLY")
        entries+=("────────────────────────────────────────────")
        actions+=("$ACT_RELOAD")
    fi

    for n in "${names[@]}"; do
        desc="$(registry_field "$n" description)"
        if [[ $n == "$PENDING" ]]; then
            entries+=("  ✓ $n  —  ${desc:-no description}")
        else
            entries+=("  $n  —  ${desc:-no description}")
        fi
        actions+=("dot:$n")
    done

    if ((${#names[@]} == 0)); then
        entries+=("⊕  Install DOTS from local directory")
        actions+=("$ACT_INSTALL")
        entries+=("⊕  Adopt DOTS (auto-generate kds.json)")
        actions+=("$ACT_ADOPT")
    fi

    if [[ -n $PENDING ]]; then
        entries+=("✗  Cancel selection")
        actions+=("$ACT_CANCEL")
    fi

    entries+=("▣  Open Terminal")
    actions+=("$ACT_TERMINAL")
    entries+=("⚙  KDS Manager")
    actions+=("$ACT_MANAGER")
    entries+=("↻  Reload list")
    actions+=("$ACT_RELOAD")

    if [[ -n $PENDING ]]; then
        entries+=("⏻  Exit to SDDM (discard pending)")
    else
        entries+=("⏻  Exit to SDDM")
    fi
    actions+=("$ACT_EXIT")

    rc=0
    idx="$(kds_ui_menu "KDS — Select DOTS" "${entries[@]}")" || rc=$?

    if [[ $rc -ne 0 || -z ${idx:-} ]]; then
        if $BOOT_MODE; then
            open_terminal_action || true
        fi
        info "Cancelled."
        exit 0
    fi

    if [[ $idx -lt 0 || $idx -ge ${#actions[@]} ]]; then
        warn "Unexpected menu index: $idx"
        continue
    fi

    action="${actions[$idx]}"

    case "$action" in
        dot:*)
            choice="${action#dot:}"
            printf '%s\n' "$choice" >"$KDS_STATE/target"
            chmod 600 "$KDS_STATE/target"
            info "Selected: $choice (pending)"
            info "Click '⚡ APPLY' to logout, or '✗ Cancel' to discard."
            continue
            ;;
        "$ACT_APPLY")
            info "Applying '$PENDING' — logging out..."
            hyprctl dispatch exit 2>/dev/null \
                || pkill -TERM -x Hyprland 2>/dev/null \
                || exit 0
            exit 0
            ;;
        "$ACT_CANCEL")
            rm -f "$KDS_STATE/target"
            info "Selection cancelled."
            continue
            ;;
        "$ACT_INSTALL")
            install_action || true
            continue
            ;;
        "$ACT_ADOPT")
            p="$(kds_ui_input "Path to DOTS directory")" || continue
            [[ -z $p ]] && continue
            if command -v foot >/dev/null 2>&1; then
                foot -T "KDS Adopt" -e bash -c \
                    "kds adopt '$p'; echo; echo 'Press Enter to close'; read"
            else
                kds adopt "$p" 2>&1 | head -40
            fi
            continue
            ;;
        "$ACT_TERMINAL")
            open_terminal_action || true
            continue
            ;;
        "$ACT_MANAGER")
            manager_action || true
            continue
            ;;
        "$ACT_RELOAD")
            continue
            ;;
        "$ACT_EXIT")
            rm -f "$KDS_STATE/target"
            info "Exit to SDDM"
            hyprctl dispatch exit 2>/dev/null || exit 0
            exit 0
            ;;
        *)
            warn "Unknown action: $action"
            continue
            ;;
    esac
done
RUNTIME_EOF
}

write_selector_cli_sh() {
    write_file "$KDS_CORE/selector/selector-cli.sh" 755 <<'RUNTIME_EOF'
#!/usr/bin/env bash
set -eEuo pipefail

KDS_DATA="${KDS_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/KDS}"
KDS_CONF="${KDS_CONF:-${XDG_CONFIG_HOME:-$HOME/.config}/KDS}"
export KDS_DATA KDS_CONF

. "$KDS_DATA/core/lib/core.sh"
. "$KDS_DATA/core/lib/env.sh"
. "$KDS_DATA/core/lib/dots.sh"

export KDS_UI=cli
registry_init

while true; do
    clear 2>/dev/null || true
    echo "════════════════════════════════════════════"
    echo "  KDS — Select DOTS (terminal fallback)"
    echo "════════════════════════════════════════════"
    echo ""

    mapfile -t names < <(registry_names)
    if ((${#names[@]} == 0)); then
        echo "  No DOTS installed."
        echo ""
        echo "  From another TTY (Ctrl+Alt+F2):"
        echo "    kds install-local <dir>"
        echo ""
        printf "  r = retry, q = exit session: "
        read -r ans || continue
        case "$ans" in
            q|quit|exit) hyprctl dispatch exit 2>/dev/null || exit 0 ;;
        esac
        continue
    fi

    for i in "${!names[@]}"; do
        n="${names[$i]}"
        d="$(registry_field "$n" description)"
        printf "  %2d) %-22s %s\n" "$((i+1))" "$n" "$d"
    done
    echo ""
    printf "  Choice (number), r = refresh, q = exit session: "
    read -r ans || continue

    case "$ans" in
        q|quit|exit)
            hyprctl dispatch exit 2>/dev/null || exit 0
            ;;
        r|refresh|"")
            continue
            ;;
    esac

    if [[ $ans =~ ^[0-9]+$ ]] && (( ans >= 1 && ans <= ${#names[@]} )); then
        choice="${names[$((ans-1))]}"
        printf '%s\n' "$choice" >"$KDS_STATE/target"
        echo "✓ Selected: $choice"
        sleep 0.5
        hyprctl dispatch exit 2>/dev/null || exit 0
        exit 0
    fi
    echo "  Invalid choice."
    sleep 1
done
RUNTIME_EOF
}

write_manager_sh() {
    write_file "$KDS_CORE/manager/manager.sh" 755 <<'RUNTIME_EOF'
#!/usr/bin/env bash
set -eEuo pipefail

KDS_DATA="${KDS_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/KDS}"
KDS_CONF="${KDS_CONF:-${XDG_CONFIG_HOME:-$HOME/.config}/KDS}"
export KDS_DATA KDS_CONF

. "$KDS_DATA/core/lib/core.sh"
. "$KDS_DATA/core/lib/env.sh"
. "$KDS_DATA/core/lib/dots.sh"

registry_init

pick_dot() {
    mapfile -t names < <(registry_names)
    ((${#names[@]})) || { kds_ui_info "No DOTS installed."; return 1; }
    local entries=() n
    for n in "${names[@]}"; do
        entries+=("$n — $(registry_field "$n" description)")
    done
    local idx; idx="$(kds_ui_menu "$1" "${entries[@]}")" || return 1
    printf '%s' "${names[$idx]}"
}

pause() { kds_ui_input "Press Enter to continue" >/dev/null || true; }

manager_loop() {
    local -a menu=(
        "Launch DOTS (switch session)"
        "Install DOTS from local directory"
        "Adopt DOTS (auto-generate kds.json)"
        "Remove DOTS"
        "Backup current DOTS"
        "Restore from backup"
        "List installed DOTS"
        "Reset session (escape hatch)"
        "Doctor (check dependencies)"
        "Show DOTS environment"
        "Protection policy"
        "Exit"
    )
    local idx choice name path
    while true; do
        idx="$(kds_ui_menu "KDS Manager" "${menu[@]}")" || return 0
        choice="${menu[$idx]}"
        case "$choice" in
            "Launch DOTS (switch session)")
                name="$(pick_dot "Which DOTS?")" || continue
                dots_launch "$name"
                if command -v hyprctl >/dev/null 2>&1 && confirm "Log out now to apply?"; then
                    hyprctl dispatch exit 2>/dev/null || true
                    return 0
                fi
                pause ;;
            "Install DOTS from local directory")
                path="$(kds_ui_input "Path to DOTS directory")" || continue
                [[ -n $path ]] && dots_install_local "$path" || true
                pause ;;
            "Adopt DOTS (auto-generate kds.json)")
                path="$(kds_ui_input "Path to DOTS directory")" || continue
                [[ -n $path ]] && dots_adopt "$path" || true
                pause ;;
            "Remove DOTS")
                name="$(pick_dot "Remove which DOTS?")" || continue
                dots_remove "$name" || true
                pause ;;
            "Backup current DOTS")
                dots_backup || true; pause ;;
            "Restore from backup")
                local -a bks=()
                shopt -s nullglob
                for f in "$KDS_BACKUPS"/*.tar.gz; do bks+=("$(basename "$f")"); done
                shopt -u nullglob
                ((${#bks[@]})) || { kds_ui_info "No backups found."; continue; }
                idx="$(kds_ui_menu "Restore which backup?" "${bks[@]}")" || continue
                dots_restore "$KDS_BACKUPS/${bks[$idx]}" || true
                pause ;;
            "List installed DOTS")
                "$KDS_DATA/bin/kds" list; pause ;;
            "Reset session (escape hatch)")
                confirm "Reset session state to boot selector?" && dots_reset
                pause ;;
            "Doctor (check dependencies)")
                "$KDS_DATA/bin/kds" doctor; pause ;;
            "Show DOTS environment")
                name="$(pick_dot "Environment for which DOTS?")" || continue
                kds_env_snippet "$name" | sed 's/^/  /'; pause ;;
            "Protection policy")
                "$KDS_DATA/bin/kds" protect list; pause ;;
            "Exit") return 0 ;;
        esac
    done
}

manager_loop
RUNTIME_EOF
}

write_kds_bin() {
    write_file "$KDS_BIN/kds" 755 <<'RUNTIME_EOF'
#!/usr/bin/env bash
set -eEuo pipefail
KDS_DATA="${KDS_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/KDS}"
export KDS_DATA
. "$KDS_DATA/core/lib/core.sh"
. "$KDS_DATA/core/lib/env.sh"
. "$KDS_DATA/core/lib/dots.sh"

usage() {
    cat <<EOF
KDS — Khidir DOTS System  v$(tr -d '\n' <"$KDS_DATA/VERSION")

Usage: kds <command> [args]

  list | ls                   List installed DOTS
  adopt <dir>                 Auto-generate kds.json for a DOTS without one
  install-local <dir>         Install a DOTS from a local directory
  remove <name> | rm          Remove a DOTS and its configuration
  launch <name>               Set the target DOTS (logout to apply)
  reset                       Reset session state
  run <name> -- <cmd...>      Run a command inside a DOTS environment
  env <name>                  Print the environment that activates a DOTS
  backup [<name>]             Create a local tar.gz backup
  restore <file.tar.gz>       Restore a backup
  selector                    Launch the Rofi DOTS selector
  manager                     Launch the KDS Manager menu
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
             "$KDS_REGISTRY" | wc -l) -eq 0 ]]; then
        printf 'No DOTS installed.\n'
        printf 'Install one:  kds adopt <dir>  then  kds install-local <dir>\n'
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
    printf '\n  KDS_DATA : %s\n  KDS_CONF : %s\n' "$KDS_DATA" "$KDS_CONF"
    local session_found=0 f
    for f in /usr/share/wayland-sessions/kds.desktop \
             /usr/local/share/wayland-sessions/kds.desktop \
             "$HOME/.local/share/wayland-sessions/kds.desktop"; do
        [[ -f $f ]] && { printf '  session  : %s\n' "$f"; session_found=1; }
    done
    [[ $session_found == 0 ]] && printf '  session  : MISSING (SDDM will not show KDS)\n'
    (( fail )) && return 1 || return 0
}

cmd_protect() {
    kds_protect_load
    case "${1:-list}" in
        list)
            printf 'Protected global paths:\n'
            printf '  %s\n' "${KDS_PROTECTED_PATHS[@]}" ;;
        check)
            [[ -n ${2:-} ]] || die "Usage: kds protect check <path>"
            if kds_protect_check "$2"; then
                printf 'PROTECTED (%s): %s\n' "$KDS_PROTECT_REASON" "$2"
            else
                printf 'NOT protected: %s\n' "$2"; return 1
            fi ;;
        *) die "Unknown protect subcommand: $1" ;;
    esac
}

[[ -d $KDS_DATA ]] || die "KDS is not installed at $KDS_DATA"

cmd="${1:-help}"; shift || true
case "$cmd" in
    list|ls)        registry_init; cmd_list ;;
    adopt)          registry_init; dots_adopt "${1:-}" ;;
    install-local)  registry_init; dots_install_local "${1:-}" ;;
    remove|rm)      registry_init; dots_remove "${1:-}" ;;
    launch)         registry_init; dots_launch "${1:-}" "${2:-}" ;;
    reset)          registry_init; dots_reset ;;
    run)            registry_init; dots_run "$@" ;;
    env)            registry_init; kds_env_snippet "${1:?DOTS name required}" ;;
    backup)         registry_init; dots_backup "${1:-}" ;;
    restore)        registry_init; dots_restore "${1:-}" ;;
    selector)       exec "$KDS_CORE/selector/selector.sh" ;;
    manager)        exec "$KDS_CORE/manager/manager.sh" ;;
    protect)        cmd_protect "$@" ;;
    doctor)         cmd_doctor ;;
    version|--version|-v) printf 'KDS %s\n' "$(tr -d '\n' <"$KDS_DATA/VERSION")" ;;
    help|--help|-h|"") usage ;;
    *) err "Unknown command: $cmd"; usage; exit 2 ;;
esac
RUNTIME_EOF
}

write_kds_launch() {
    write_file "$KDS_BIN/kds-launch" 755 <<'RUNTIME_EOF'
#!/usr/bin/env bash
# KDS session launcher v1.5.0
# Stage 1: spawn Hyprland with explicit -c config, spawn selector from bash
# Stage 2: read state/target, relaunch with that DOTS
set -Eeuo pipefail

KDS_DATA="${KDS_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/KDS}"
STATE="$KDS_DATA/state"
DOTS="$KDS_DATA/dots"
BASE_DOT="_kds-base"
LOG="$KDS_DATA/logs/kds.log"

mkdir -p "$STATE" "$KDS_DATA/logs"
log() { printf '%s [LAUNCH] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >>"$LOG" 2>/dev/null || true; }

log "=== kds-launch v1.5.0 ==="
log "KDS_DATA=$KDS_DATA"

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
    DESKTOP_SESSION="kds" \
    KDS_DOT_NAME="$BASE_DOT" \
    KDS_DOT_ROOT="$BASE_DIR" \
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

log "Spawning kds-selector --boot"
env PATH="$KDS_DATA/bin:$HOME/.local/bin:$PATH" KDS_DATA="$KDS_DATA" \
    "$KDS_DATA/bin/kds-selector" --boot \
    >>"$KDS_DATA/logs/selector-boot.log" 2>&1 &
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
        KDS_DATA="$KDS_DATA" \
        KDS_DOT_NAME="$BASE_DOT" \
        KDS_DOT_ROOT="$BASE_DIR" \
        foot -T "KDS Emergency" -e bash &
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
        KDS_DOT_NAME="$target" \
        KDS_DOT_ROOT="$dot_dir" \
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
        KDS_DOT_NAME="$target" \
        KDS_DOT_ROOT="$dot_dir" \
        Hyprland
fi
RUNTIME_EOF
}

write_wrappers() {
    write_file "$KDS_BIN/kds-selector" 755 <<'RUNTIME_EOF'
#!/usr/bin/env bash
exec "$(dirname -- "$(readlink -f -- "$0")")/kds" selector
RUNTIME_EOF
    write_file "$KDS_BIN/kds-manager" 755 <<'RUNTIME_EOF'
#!/usr/bin/env bash
exec "$(dirname -- "$(readlink -f -- "$0")")/kds" manager
RUNTIME_EOF
}

write_base_dots() {
    mkdir -p "$KDS_DOTS/_kds-base"/{config/hypr,data,state,cache}
    chmod 700 "$KDS_DOTS/_kds-base/state" "$KDS_DOTS/_kds-base/cache"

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

    write_file "$KDS_DOTS/_kds-base/kds.json" 644 <<JSONEOF
{
  "schema": 1,
  "name": "_kds-base",
  "version": "$KDS_VERSION",
  "description": "KDS boot session (blank + selector spawned by kds-launch)",
  "internal": true,
  "isolation": { "data": false },
  "dependencies": ["hyprland"],
  "env": {},
  "files": [],
  "hypr_format": "$hypr_format"
}
JSONEOF

    if [[ $hypr_format == lua ]]; then
        rm -f "$KDS_DOTS/_kds-base/config/hypr/hyprland.conf"
        write_file "$KDS_DOTS/_kds-base/config/hypr/hyprland.lua" 644 <<'LUAEOF'
-- KDS boot session - intentionally blank.
-- kds-launch spawns the selector; this file only needs to parse.
LUAEOF
        ok "Base config: hyprland.lua (blank, selector spawned externally)"
    else
        rm -f "$KDS_DOTS/_kds-base/config/hypr/hyprland.lua"
        write_file "$KDS_DOTS/_kds-base/config/hypr/hyprland.conf" 644 <<'CONFEOF'
monitor=,preferred,auto,1
CONFEOF
        ok "Base config: hyprland.conf (blank)"
    fi
}

write_registry() {
    local installed_at; installed_at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    local base_json
    base_json="$(jq -nc \
        --arg installed "$installed_at" \
        --arg path "$KDS_DOTS/_kds-base" \
        --arg ver "$KDS_VERSION" '
        {
            "_kds-base": {
                name:         "_kds-base",
                version:      $ver,
                description:  "KDS base session",
                internal:     true,
                path:         $path,
                installed_at: $installed
            }
        }')"
    printf '{"schema":1,"dots":%s}\n' "$base_json" >"$KDS_REGISTRY"
    jq empty "$KDS_REGISTRY" || die "Registry JSON invalid after init"
}

# ============================================================================
# SESSION FILE
# ============================================================================
write_session_file() {
    step "SDDM" "Installing KDS session entry (SDDM config untouched)"

    local content
    content="[Desktop Entry]
Name=KDS (Hyprland)
Comment=Hyprland via Khidir DOTS System
Exec=$KDS_BIN/kds-launch
Type=Application
DesktopNames=Hyprland"

    local installed=""
    local dir
    for dir in "${KDS_SESSION_DIRS[@]}"; do
        local target="$dir/kds.desktop"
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
        warn "Falling back to user directory — SDDM may NOT show KDS."
        local user_dir="$HOME/.local/share/wayland-sessions"
        mkdir -p "$user_dir"
        printf '%s\n' "$content" >"$user_dir/kds.desktop"
        chmod 644 "$user_dir/kds.desktop"
        installed="$user_dir/kds.desktop"
        warn "Session installed: $installed"
        warn "If KDS does not appear in SDDM, run:"
        warn "  sudo cp $installed /usr/share/wayland-sessions/"
    fi

    if [[ $installed != "$KDS_OLD_USER_SESSION" ]] \
       && [[ -f $KDS_OLD_USER_SESSION ]]; then
        rm -f "$KDS_OLD_USER_SESSION"
        info "Removed obsolete user-level session: $KDS_OLD_USER_SESSION"
    fi
}

link_bins() {
    mkdir -p "$KDS_USER_BIN"
    local e
    for e in kds kds-selector kds-manager kds-launch; do
        ln -sfn "$KDS_BIN/$e" "$KDS_USER_BIN/$e"
    done
}

write_all_runtime() {
    step "CORE" "Writing KDS runtime modules"
    write_core_lib
    write_env_lib
    write_dots_lib
    write_protection_conf
    write_kds_conf
    write_selector_sh
    write_selector_cli_sh
    write_manager_sh
    write_kds_bin
    write_kds_launch
    write_wrappers
    printf '%s\n' "$KDS_VERSION" >"$KDS_DATA/VERSION"
    chmod 644 "$KDS_DATA/VERSION"
    ok "Runtime modules written"
}

# ============================================================================
# REGISTRY MIGRATION
# ============================================================================
migrate_registry() {
    [[ -f $KDS_REGISTRY ]] || return 0
    local tmp; tmp="$(mktemp "${KDS_REGISTRY}.mig.XXXXXX")"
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
    ' "$KDS_REGISTRY" >"$tmp"; then
        mv -f "$tmp" "$KDS_REGISTRY"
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
    for d in "$KDS_CORE/lib" "$KDS_CORE/selector" "$KDS_CORE/manager" \
             "$KDS_CORE/protection" "$KDS_CORE/config" \
             "$KDS_DOTS" "$KDS_BACKUPS" "$KDS_LOGS" "$KDS_CACHE" \
             "$KDS_SETTINGS" "$KDS_STATE" "$KDS_BIN"; do
        if [[ -d $d ]]; then ok "Dir: $d"
        else err "Missing dir: $d"; failed=1; fi
    done

    local e
    for e in kds kds-selector kds-manager kds-launch; do
        if [[ -x $KDS_BIN/$e ]]; then ok "Exec: $KDS_BIN/$e"
        else err "Missing exec: $KDS_BIN/$e"; failed=1; fi
    done

    if [[ -x $KDS_CORE/selector/selector-cli.sh ]]; then
        ok "Exec: $KDS_CORE/selector/selector-cli.sh"
    else err "Missing selector-cli.sh"; failed=1; fi

    if jq empty "$KDS_REGISTRY" 2>/dev/null; then ok "Registry is valid JSON"
    else err "Registry JSON invalid"; failed=1; fi

    local base_conf="$KDS_DOTS/_kds-base/config/hypr/hyprland.conf"
    local base_lua="$KDS_DOTS/_kds-base/config/hypr/hyprland.lua"
    local base_file=""
    [[ -f $base_lua  ]] && base_file="$base_lua"
    [[ -z $base_file && -f $base_conf ]] && base_file="$base_conf"
    if [[ -n $base_file ]]; then
        ok "Base DOTS present ($base_file)"
    local launch_script="$KDS_BIN/kds-launch"
    if [[ -x $launch_script ]]; then
        if grep -q 'kds-selector --boot' "$launch_script"; then
            ok "kds-launch spawns boot selector"
        else
            err "kds-launch does not spawn boot selector"; failed=1
        fi
        if grep -q 'Hyprland -c' "$launch_script"; then
            ok "kds-launch passes explicit config to Hyprland"
        else
            err "kds-launch does not pass explicit config"; failed=1
        fi
    else
        err "kds-launch missing"; failed=1
    fi
    else
        err "Base DOTS missing (no hyprland.lua or hyprland.conf)"; failed=1
    fi

    local sf found=0
    for sf in /usr/share/wayland-sessions/kds.desktop \
              /usr/local/share/wayland-sessions/kds.desktop \
              "$HOME/.local/share/wayland-sessions/kds.desktop"; do
        [[ -f $sf ]] && { ok "Session entry: $sf"; found=1; }
    done
    [[ $found == 0 ]] && { err "No session file — KDS will NOT appear in SDDM"; failed=1; }

    if "$KDS_BIN/kds" --version >/dev/null 2>&1; then ok "kds --version works"
    else err "kds --version failed"; failed=1; fi

    command -v rofi >/dev/null 2>&1 && ok "rofi available" || { err "rofi missing"; failed=1; }
    command -v foot >/dev/null 2>&1 && ok "foot available" || { err "foot missing"; failed=1; }

    if pkg_installed sddm; then
        if pacman -Qkk sddm >/dev/null 2>&1; then
            ok "SDDM package files intact (untouched by KDS)"
        else
            warn "SDDM files may have been modified outside KDS — review manually."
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
    if [[ -f $KDS_DATA/VERSION ]]; then
        is_update=true
        old_version="$(tr -d '\n' <"$KDS_DATA/VERSION" 2>/dev/null || echo '?')"
        step "UPD" "Existing KDS detected: v$old_version"
        info "New version   : v$KDS_VERSION"
        info "Preserved     : dots/, backups/, registry.json, state/, logs/"
        info "Overwritten   : bin/, core/"
        say ""
        if [[ ${KDS_SKIP_UPDATE_CONFIRM:-0} != 1 ]]; then
            confirm "Continue with update/reinstall?" \
                || { info "Aborted."; return 1; }
        fi
        if [[ -f $KDS_REGISTRY ]]; then
            mkdir -p "$KDS_BACKUPS"
            local bak="$KDS_BACKUPS/registry-$(date +%Y%m%d-%H%M%S).json"
            cp -a "$KDS_REGISTRY" "$bak"
            ok "Registry backed up: $bak"
        fi
    fi

    step "DIR" "Creating KDS directory structure"
    mkdir_tree
    ok "Directories ready at $KDS_DATA"

    step "PKG" "Checking and installing dependencies"
    ensure_packages "${REQUIRED_PKGS[@]}"

    write_all_runtime

    step "DOTS" "Preparing base session and DOTS registry"
    write_base_dots
    if [[ ! -f $KDS_REGISTRY ]]; then
        write_registry
    else
        migrate_registry
        # Always refresh _kds-base entry to current version
        local tmp; tmp="$(mktemp)"
        jq --arg installed "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
           --arg path "$KDS_DOTS/_kds-base" \
           --arg ver "$KDS_VERSION" \
           '.dots["_kds-base"] = {
              name:"_kds-base", version:$ver,
              description:"KDS base session", internal:true,
              path:$path, installed_at:$installed
           }' "$KDS_REGISTRY" >"$tmp" \
            && mv -f "$tmp" "$KDS_REGISTRY"
        jq empty "$KDS_REGISTRY" || die "Registry JSON invalid after _kds-base update"
    fi
    ok "Base DOTS registered (v$KDS_VERSION)"

    write_session_file

    step "BIN" "Creating command symlinks"
    link_bins
    case ":$PATH:" in
        *":$KDS_USER_BIN:"*) : ;;
        *) warn "$KDS_USER_BIN is not in PATH — add it to your shell rc." ;;
    esac
    ok "Commands linked in $KDS_USER_BIN"

    if ! validate_install; then
        err "Installation did NOT pass validation."
        return 1
    fi

    hr
    ok "KDS $KDS_VERSION installed successfully"
    say ""
    say "  ${BOLD}Behaviour${X}"
    say "  Each login shows a blank screen, then the KDS selector."
    say "  Pick a DOTS; nothing auto-launches on its own."
    say ""
    say "  ${BOLD}Install a DOTS${X}"
    say "  If the DOTS has kds.json:"
    say "    ${C}kds install-local /path/to/Dots${X}"
    say "  If it doesn't:"
    say "    ${C}kds adopt /path/to/Dots${X}"
    say "    ${C}kds install-local /path/to/Dots${X}"
    say ""
    say "  ${BOLD}Escape hatch${X}"
    say "  If a DOTS breaks login:"
    say "    Ctrl+Alt+F2 → ${C}kds reset${X} → back to boot selector"
    hr
    return 0
}

do_repair() {
    banner
    require_arch; require_user; require_tools
    [[ -d $KDS_DATA ]] || die "No KDS installation found at $KDS_DATA"
    info "Repair / Update mode: rewrites runtime, keeps DOTS and registry."
    KDS_SKIP_UPDATE_CONFIRM=1 do_install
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
    say "  KDS_DATA       : $KDS_DATA"
    say ""
    say "  ${BOLD}Packages${X}"
    local p
    for p in "${REQUIRED_PKGS[@]}"; do
        if pkg_installed "$p"; then ok "$p"; else err "$p (MISSING)"; fi
    done
    say ""
    say "  ${BOLD}Filesystem${X}"
    local d
    for d in "$KDS_DATA" "$KDS_CORE" "$KDS_DOTS"; do
        [[ -e $d ]] && ok "$d" || err "$d (missing)"
    done
    say ""
    say "  ${BOLD}Session entry${X}"
    local sf found=0
    for sf in /usr/share/wayland-sessions/kds.desktop \
              /usr/local/share/wayland-sessions/kds.desktop \
              "$HOME/.local/share/wayland-sessions/kds.desktop"; do
        [[ -f $sf ]] && { ok "$sf"; found=1; }
    done
    [[ $found == 0 ]] && err "No session file — KDS will NOT appear in SDDM"
    say ""
    if [[ -x $KDS_BIN/kds ]]; then
        say "  ${BOLD}KDS self-check${X}"
        "$KDS_BIN/kds" doctor || true
    fi
}

do_uninstall() {
    banner
    require_user
    [[ -d $KDS_DATA ]] || { info "No KDS installation at $KDS_DATA"; return 0; }

    warn "This will remove:"
    say  "    • $KDS_DATA"
    say  "    • session files in /usr/share/wayland-sessions/ or /usr/local/"
    say  "    • $KDS_USER_BIN/{kds,kds-selector,kds-manager,kds-launch}"
    say  ""
    confirm "Continue with uninstallation?" || { info "Cancelled."; return 0; }

    local keep_dots=true keep_backups=true
    (ls -1 "$KDS_DOTS" 2>/dev/null | grep -v '^_kds-base$' | grep -q .) \
        && confirm "DELETE all user DOTS?" && keep_dots=false
    (ls -1 "$KDS_BACKUPS" 2>/dev/null | grep -q .) \
        && confirm "DELETE all backups?" && keep_backups=false

    local preserve_tmp=""
    if [[ $keep_dots == true ]] || [[ $keep_backups == true ]]; then
        preserve_tmp="$(mktemp -d)"
        [[ $keep_dots == true    && -d $KDS_DOTS    ]] && cp -a "$KDS_DOTS"    "$preserve_tmp/"
        [[ $keep_backups == true && -d $KDS_BACKUPS ]] && cp -a "$KDS_BACKUPS" "$preserve_tmp/"
    fi

    rm -rf -- "$KDS_DATA"
    sudo rm -f /usr/share/wayland-sessions/kds.desktop 2>/dev/null || true
    sudo rm -f /usr/local/share/wayland-sessions/kds.desktop 2>/dev/null || true
    rm -f "$KDS_OLD_USER_SESSION"
    rm -f "$KDS_USER_BIN/kds" "$KDS_USER_BIN/kds-selector" \
          "$KDS_USER_BIN/kds-manager" "$KDS_USER_BIN/kds-launch"

    if [[ -n $preserve_tmp ]]; then
        mkdir -p "$KDS_DATA"
        [[ -d $preserve_tmp/dots    ]] && mv "$preserve_tmp/dots"    "$KDS_DATA/"
        [[ -d $preserve_tmp/backups ]] && mv "$preserve_tmp/backups" "$KDS_DATA/"
        rm -rf -- "$preserve_tmp"
        info "Preserved: $KDS_DATA/dots and $KDS_DATA/backups (if any)"
    fi

    ok "KDS uninstalled. SDDM and your ~/.config were never modified."
}

# ============================================================================
# MENU
# ============================================================================
# -- Self-check: verify installer integrity before doing anything -----------
self_check() {
    local -a required=(
        detect_arch_family require_arch require_user require_tools
        pkg_installed ensure_packages write_file mkdir_tree
        write_core_lib write_env_lib write_dots_lib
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
    local label="Install KDS"
    [[ -d $KDS_DATA ]] && label="Install / Update KDS"
    say "  ${BOLD}[1]${X} $label"
    say "  ${BOLD}[2]${X} Repair / Update KDS"
    say "  ${BOLD}[3]${X} Check System"
    say "  ${BOLD}[4]${X} Uninstall KDS"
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