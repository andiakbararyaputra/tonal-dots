#!/usr/bin/env bash
# Symlink static tonal-dots configs into place and seed dynamic/state files once,
# backing up anything already there so runtime theme/wallpaper changes keep git clean.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
printf -v _backup_ts '%(%Y%m%d-%H%M%S)T' -1
BACKUP="$CONFIG_HOME/tonal-dots-backup-$_backup_ts"

# name|source (relative to repo)|target
LINKS=(
    "hypr|config/hypr/hyprland.lua|$CONFIG_HOME/hypr/hyprland.lua"
    "hypr|config/hypr/hyprland-gui.lua|$CONFIG_HOME/hypr/hyprland-gui.lua"
    "hypr|config/hypr/xdph.conf|$CONFIG_HOME/hypr/xdph.conf"
    "hypr|config/hypr/config|$CONFIG_HOME/hypr/config"
    "hypr|config/hypr/scripts|$CONFIG_HOME/hypr/scripts"
    "noctalia|config/noctalia|$CONFIG_HOME/noctalia"
    "deskclock|local/share/noctalia/plugins/deskclock|$DATA_HOME/noctalia/plugins/deskclock"
    "kitty|config/kitty/kitty.conf|$CONFIG_HOME/kitty/kitty.conf"
    "kitty|config/kitty/scrollback-pager.sh|$CONFIG_HOME/kitty/scrollback-pager.sh"
    "foot|config/foot/foot.ini|$CONFIG_HOME/foot/foot.ini"
    "alacritty|config/alacritty/alacritty.toml|$CONFIG_HOME/alacritty/alacritty.toml"
    "fish|config/fish/config.fish|$CONFIG_HOME/fish/config.fish"
    "fish|config/fish/conf.d|$CONFIG_HOME/fish/conf.d"
    "fish|config/fish/functions|$CONFIG_HOME/fish/functions"
    "fish|config/fish/completions|$CONFIG_HOME/fish/completions"
    "tonal|local/bin/tonal|$HOME/.local/bin/tonal"
    "starship|config/starship.toml|$CONFIG_HOME/starship.toml"
    "btop|config/btop/btop.conf|$CONFIG_HOME/btop/btop.conf"
    "nvim|config/nvim|$CONFIG_HOME/nvim"
    "fastfetch|config/fastfetch|$CONFIG_HOME/fastfetch"
    "uwsm|config/uwsm|$CONFIG_HOME/uwsm"
    "kvantum|config/Kvantum/KvMojave#|$CONFIG_HOME/Kvantum/KvMojave#"
    "kvantum|config/Kvantum/KvMojaveLight#|$CONFIG_HOME/Kvantum/KvMojaveLight#"
    "kvantum|config/Kvantum/KvArcDark#|$CONFIG_HOME/Kvantum/KvArcDark#"
    "dolphin|local/share/kxmlgui5/dolphin|$DATA_HOME/kxmlgui5/dolphin"
    "gtk3-glass|config/gtk-3.0/glass-dark.css|$CONFIG_HOME/gtk-3.0/glass-dark.css"
    "gtk3-glass|config/gtk-3.0/glass-light.css|$CONFIG_HOME/gtk-3.0/glass-light.css"
    "gtk4-glass|config/gtk-4.0/glass-dark.css|$CONFIG_HOME/gtk-4.0/glass-dark.css"
    "gtk4-glass|config/gtk-4.0/glass-light.css|$CONFIG_HOME/gtk-4.0/glass-light.css"
    "autostart|config/autostart/print-applet.desktop|$CONFIG_HOME/autostart/print-applet.desktop"
    "autostart|config/autostart/limine-snapper-notify.desktop|$CONFIG_HOME/autostart/limine-snapper-notify.desktop"
    "autostart|config/autostart/at-spi-dbus-bus.desktop|$CONFIG_HOME/autostart/at-spi-dbus-bus.desktop"
)

# Runtime-mutated files: copied once if missing (or replaced if previously symlinked into $REPO).
SEEDS=(
    "hypr|config/hypr/noctalia.lua|$CONFIG_HOME/hypr/noctalia.lua"
    "kitty|config/kitty/themes/noctalia.conf|$CONFIG_HOME/kitty/themes/noctalia.conf"
    "alacritty|config/alacritty/themes/noctalia.toml|$CONFIG_HOME/alacritty/themes/noctalia.toml"
    "btop|config/btop/themes/noctalia.theme|$CONFIG_HOME/btop/themes/noctalia.theme"
    "kvantum|config/Kvantum/kvantum.kvconfig|$CONFIG_HOME/Kvantum/kvantum.kvconfig"
    "gtk3-glass|config/gtk-3.0/glass.css|$CONFIG_HOME/gtk-3.0/glass.css"
    "gtk4-glass|config/gtk-4.0/glass.css|$CONFIG_HOME/gtk-4.0/glass.css"
)

COMPONENTS=()
declare -A _SEEN_COMP=()
for l in "${LINKS[@]}" "${SEEDS[@]}"; do
    comp="${l%%|*}"
    if [[ -z ${_SEEN_COMP[$comp]+x} ]]; then
        _SEEN_COMP[$comp]=1
        COMPONENTS+=("$comp")
    fi
done

DRY_RUN=0
DOCTOR=0
ONLY=()

usage() {
    cat <<EOF
Usage: ./install.sh [--dry-run] [--doctor] [--only NAME...]

Symlinks static configs in this repo into your home directory and seeds dynamic files.
Existing files are moved to $CONFIG_HOME/tonal-dots-backup-<timestamp>/.

Options:
  -n, --dry-run     Show what would happen without changing anything
  -d, --doctor      Verify symlinks, seeds, GTK imports, script permissions, deps, and RAM budget
  -o, --only NAME   Install (or check) only the given components (repeatable)
  -l, --list        List available components
  -h, --help        Show this help

Components: ${COMPONENTS[*]}
EOF
}

while (($#)); do
    case "$1" in
        -n|--dry-run) DRY_RUN=1 ;;
        -d|--doctor) DOCTOR=1 ;;
        -o|--only)
            shift
            while (($#)) && [[ $1 != -* ]]; do ONLY+=("$1"); shift; done
            continue
            ;;
        -l|--list) printf '%s\n' "${COMPONENTS[@]}"; exit 0 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
    esac
    shift
done

for name in "${ONLY[@]:-}"; do
    [[ -n $name ]] || continue
    [[ -n ${_SEEN_COMP[$name]+x} ]] || { echo "Unknown component: $name (see --list)" >&2; exit 1; }
done

parent_dir() {
    local p="${1%/}"
    local d="${p%/*}"
    if [[ $d == "$p" ]]; then
        PARENT_DIR='.'
    elif [[ -z $d ]]; then
        PARENT_DIR='/'
    else
        PARENT_DIR="$d"
    fi
}

is_same_link() {
    local target="$1" src="$2"
    [[ -L $target ]] || return 1
    # Fast zero-fork path: inode match handles valid symlinks directly.
    [[ $target -ef $src ]] && return 0
    # Fallback for dangling symlinks where -ef returns false.
    local rt rs
    rt="$(readlink -f "$target" 2>/dev/null || true)"
    rs="$(readlink -f "$src" 2>/dev/null || true)"
    [[ $rt == "$rs" ]]
}

run() {
    if ((DRY_RUN)); then echo "  [dry-run] $*"; else "$@"; fi
}

selected() {
    ((${#ONLY[@]} == 0)) && return 0
    local n
    for n in "${ONLY[@]}"; do [[ $n == "$1" ]] && return 0; done
    return 1
}

run_doctor() {
    local ok=0 warn=0 fail=0
    local entry rest name src target resolved gtk_file script_file dep dep_path

    doc_ok()   { printf '  [OK]   %s\n' "$1"; ok=$((ok + 1)); }
    doc_warn() { printf '  [WARN] %s\n' "$1"; warn=$((warn + 1)); }
    doc_fail() { printf '  [FAIL] %s\n' "$1"; fail=$((fail + 1)); }

    echo "Symlinks (LINKS):"
    for entry in "${LINKS[@]}"; do
        name="${entry%%|*}"
        selected "$name" || continue
        rest="${entry#*|}"
        src="$REPO/${rest%%|*}"
        target="${rest#*|}"
        if is_same_link "$target" "$src"; then
            doc_ok "$name: $target"
        elif [[ -L $target || -e $target ]]; then
            doc_fail "$name: $target does not point to $src"
        else
            doc_fail "$name: missing symlink $target -> $src"
        fi
    done
    if selected "hypr"; then
        local had_lua_nullglob=0
        shopt -q nullglob && had_lua_nullglob=1
        shopt -s nullglob
        local lua_files=()
        [[ -f "$REPO/config/hypr/hyprland.lua" ]] && lua_files+=("$REPO/config/hypr/hyprland.lua")
        lua_files+=("$REPO/config/hypr/config/"*.lua)
        ((had_lua_nullglob)) || shopt -u nullglob
        if [[ ! -f "$REPO/config/hypr/hyprland.lua" ]]; then
            doc_fail "hypr: missing config/hypr/hyprland.lua"
        elif ((${#lua_files[@]} <= 1)); then
            doc_fail "hypr: no Lua config files found under config/hypr/config/"
        elif command -v luac >/dev/null 2>&1; then
            local lua_file lua_checked=0 lua_failed=0
            for lua_file in "${lua_files[@]}"; do
                if luac -p "$lua_file" >/dev/null 2>&1; then
                    lua_checked=$((lua_checked + 1))
                else
                    doc_fail "hypr: ${lua_file#"$REPO/"} has Lua syntax errors"
                    lua_failed=$((lua_failed + 1))
                fi
            done
            if ((lua_failed == 0)); then
                doc_ok "hypr: Lua syntax OK ($lua_checked files validated)"
            fi
        else
            doc_warn "hypr: luac not found in PATH (skipping Lua syntax check)"
        fi
    fi

    echo
    echo "Dynamic seeds (SEEDS):"
    for entry in "${SEEDS[@]}"; do
        name="${entry%%|*}"
        selected "$name" || continue
        rest="${entry#*|}"
        target="${rest#*|}"
        if [[ -L $target ]]; then
            resolved="$(readlink -f "$target" 2>/dev/null || true)"
            if [[ $resolved == "$REPO/"* ]]; then
                doc_warn "$name: $target is symlinked to repo (should be a local copy)"
                continue
            fi
        fi
        if [[ -e $target ]]; then
            doc_ok "$name: $target"
        else
            doc_fail "$name: missing local seed $target"
        fi
    done
    if selected "foot" || selected "alacritty" || selected "noctalia"; then
        for sf in "$STATE_HOME/noctalia/foot-mode.ini" "$STATE_HOME/noctalia/alacritty-mode.toml"; do
            if [[ -f $sf ]]; then
                doc_ok "state: $sf"
            else
                doc_warn "state: missing $sf (run ./install.sh to seed)"
            fi
        done
    fi
    if selected "hypr" || selected "noctalia"; then
        if [[ -f "$STATE_HOME/noctalia/look-preset" ]]; then
            doc_ok "state: $STATE_HOME/noctalia/look-preset"
        else
            doc_warn "state: missing $STATE_HOME/noctalia/look-preset (run ./install.sh to seed)"
        fi
    fi
    if selected "nvim" || selected "noctalia"; then
        if [[ -f "$STATE_HOME/noctalia/nvim-palette.lua" ]]; then
            doc_ok "state: $STATE_HOME/noctalia/nvim-palette.lua"
        else
            doc_warn "state: missing $STATE_HOME/noctalia/nvim-palette.lua (run ./install.sh to seed)"
        fi
        if [[ -f "$REPO/config/nvim/colors/tonal.lua" ]]; then
            doc_ok "nvim: $REPO/config/nvim/colors/tonal.lua"
        else
            doc_fail "nvim: missing $REPO/config/nvim/colors/tonal.lua"
        fi
    fi

    echo
    echo "GTK glass imports:"
    for gtk_file in "$CONFIG_HOME/gtk-3.0/gtk.css" "$CONFIG_HOME/gtk-4.0/gtk.css"; do
        if [[ ! -f $gtk_file ]]; then
            doc_warn "$gtk_file missing (add @import url(\"glass.css\"); for GTK glass)"
        elif grep -Eq '^[[:space:]]*@import[[:space:]]+(url\()?["'\'']?glass\.css["'\'']?\)?[[:space:]]*;' "$gtk_file"; then
            doc_ok "$gtk_file imports glass.css"
        else
            doc_warn "$gtk_file does not import glass.css"
        fi
    done

    echo
    echo "Script permissions:"
    local had_nullglob=0
    shopt -q nullglob && had_nullglob=1
    shopt -s nullglob
    for script_file in "$REPO/config/hypr/scripts/"*.sh "$REPO/config/noctalia/hooks/"*.sh; do
        if [[ -x $script_file ]]; then
            doc_ok "${script_file#"$REPO/"}"
        else
            doc_fail "${script_file#"$REPO/"} is not executable (run chmod +x)"
        fi
    done
    for script_file in "$REPO/local/share/noctalia/plugins/deskclock/"*.sh; do
        if [[ -x $script_file ]]; then
            doc_ok "${script_file#"$REPO/"}"
        else
            doc_warn "${script_file#"$REPO/"} is not executable (invoked via bash; chmod +x recommended)"
        fi
    done
    if selected "kitty"; then
        script_file="$REPO/config/kitty/scrollback-pager.sh"
        if [[ -x $script_file ]]; then
            doc_ok "${script_file#"$REPO/"}"
        elif [[ -e $script_file ]]; then
            doc_fail "${script_file#"$REPO/"} is not executable (run chmod +x)"
        else
            doc_fail "${script_file#"$REPO/"} missing"
        fi
    fi
    if selected "tonal"; then
        script_file="$REPO/local/bin/tonal"
        if [[ -x $script_file ]]; then
            doc_ok "${script_file#"$REPO/"}"
        elif [[ -e $script_file ]]; then
            doc_fail "${script_file#"$REPO/"} is not executable (run chmod +x)"
        else
            doc_fail "${script_file#"$REPO/"} missing"
        fi
    fi
    ((had_nullglob)) || shopt -u nullglob

    echo
    echo "Required dependencies:"
    for dep in hyprland noctalia jq python3; do
        if dep_path="$(command -v "$dep" 2>/dev/null)"; then
            doc_ok "$dep ($dep_path)"
        else
            doc_fail "$dep not found in PATH"
        fi
    done

    echo
    echo "Optional dependencies:"
    for dep in pactl powerprofilesctl tesseract grim slurp wl-copy wl-paste cliphist satty hyprpicker dbus-monitor qrencode zbarimg nmcli; do
        if dep_path="$(command -v "$dep" 2>/dev/null)"; then
            doc_ok "$dep ($dep_path)"
        else
            doc_warn "$dep not found in PATH"
        fi
    done
    local rec_dep rec_path=""
    for rec_dep in wl-screenrec gpu-screen-recorder wf-recorder; do
        if rec_path="$(command -v "$rec_dep" 2>/dev/null)"; then
            break
        fi
    done
    if [[ -n $rec_path ]]; then
        doc_ok "screen-recorder ($rec_path)"
    else
        doc_warn "screen-recorder (install wl-screenrec, gpu-screen-recorder, or wf-recorder for SUPER+SHIFT+R)"
    fi

    echo
    echo "Idle RAM budget (< 1.2 GiB / 1228 MiB):"
    local ram_budget_mib=1228
    local ram_user="${USER:-$(id -un)}"
    if command -v ps >/dev/null 2>&1 && command -v awk >/dev/null 2>&1; then
        local ram_report=""
        ram_report="$(ps -u "$ram_user" -o pid=,rss=,comm=,args= 2>/dev/null | awk -v self="$$" '
        {
            pid = $1; rss = $2; comm = $3;
            args = "";
            for (i = 4; i <= NF; i++) args = args (i > 4 ? " " : "") $i;
            if (pid == self || comm == "ps" || comm == "awk" || index(args, "install.sh") > 0) next;
            if (comm == "Hyprland" || comm == "start-hyprland") {
                hypr += rss; core += rss;
            } else if (comm == "noctalia") {
                noct += rss; core += rss;
            } else if (comm == "Xwayland") {
                xway += rss; core += rss;
            } else if (comm ~ /^(xdg-desktop-por|xdg-document-po|xdg-permission-)/) {
                portals += rss; core += rss;
            } else if (comm ~ /^(pipewire|pipewire-pulse|wireplumber|dbus-broker|dbus-broker-laun|dbus-daemon|dbus-monitor|dconf-service|gnome-keyring-d|at-spi-bus-laun|at-spi2-registr|systemd|\(sd-pam\)|polkit|hypridle|hyprlock|hyprpaper|waitpid|limine-snapper)/ ||
                       args ~ /(mpris-playing\.sh|pactl subscribe|busctl --user monitor|\/usr\/lib\/uwsm\/|limine-snapper-notify|wayland-session-envelope)/) {
                other += rss; core += rss;
            }
        }
        END {
            printf "%d %d %d %d %d %d\n", core+0, hypr+0, noct+0, portals+0, xway+0, other+0;
        }')" || ram_report=""

        local core_kb=0 hypr_kb=0 noct_kb=0 portals_kb=0 xway_kb=0 other_kb=0
        if [[ -n $ram_report ]]; then
            read -r core_kb hypr_kb noct_kb portals_kb xway_kb other_kb <<<"$ram_report"
        fi
        if ((core_kb == 0)); then
            doc_warn "desktop session not active (cannot measure live session RSS)"
        else
            local core_mib=$(( (core_kb + 512) / 1024 ))
            local hypr_mib=$(( (hypr_kb + 512) / 1024 ))
            local noct_mib=$(( (noct_kb + 512) / 1024 ))
            local portals_mib=$(( (portals_kb + 512) / 1024 ))
            local xway_mib=$(( (xway_kb + 512) / 1024 ))
            local other_mib=$(( (other_kb + 512) / 1024 ))
            local core_gib
            core_gib="$(awk -v m="$core_mib" 'BEGIN { printf "%.2f", m / 1024 }')"
            local breakdown="Hyprland ${hypr_mib}M, noctalia ${noct_mib}M, portals ${portals_mib}M, Xwayland ${xway_mib}M, audio/session ${other_mib}M"
            if ((core_mib < ram_budget_mib)); then
                doc_ok "desktop session RSS: ${core_mib} MiB (${core_gib} GiB) < ${ram_budget_mib} MiB budget [${breakdown}]"
            else
                doc_warn "desktop session RSS: ${core_mib} MiB (${core_gib} GiB) exceeds ${ram_budget_mib} MiB budget [${breakdown}]"
            fi
        fi
    else
        doc_warn "ps/awk unavailable (cannot measure desktop session RSS)"
    fi

    if [[ -r /proc/meminfo ]]; then
        local mem_total_kb=0 mem_avail_kb=0 mk mv mu
        while read -r mk mv mu; do
            case "$mk" in
                MemTotal:)     mem_total_kb="$mv" ;;
                MemAvailable:) mem_avail_kb="$mv" ;;
            esac
            ((mem_total_kb > 0 && mem_avail_kb > 0)) && break
        done < /proc/meminfo
        if ((mem_total_kb > 0)); then
            local sys_total_mib=$(( (mem_total_kb + 512) / 1024 ))
            local sys_used_mib=$(( (mem_total_kb - mem_avail_kb + 512) / 1024 ))
            printf '  [INFO] system RAM used (incl. foreground apps): %d MiB / %d MiB\n' "$sys_used_mib" "$sys_total_mib"
        fi
    fi

    echo
    echo "Doctor summary: $ok OK, $warn WARN, $fail FAIL"
    ((fail == 0))
}

if ((DOCTOR)); then
    run_doctor
    exit $?
fi

backup_rel() {
    local target="$1"
    if [[ $target == "$CONFIG_HOME/"* ]]; then
        printf 'config/%s' "${target#"$CONFIG_HOME/"}"
    elif [[ $target == "$DATA_HOME/"* ]]; then
        printf 'local/share/%s' "${target#"$DATA_HOME/"}"
    elif [[ $target == "$HOME/.local/bin/"* ]]; then
        printf 'local/bin/%s' "${target#"$HOME/.local/bin/"}"
    else
        printf '%s' "${target##*/}"
    fi
}

# If a parent directory is an old directory-level symlink into $REPO, convert it to a real directory
# preserving any untracked local files (e.g. fish_variables, gtk.css) before linking children.
unwrap_parent_symlink() {
    local PARENT_DIR
    parent_dir "$1"
    if [[ -L $PARENT_DIR ]]; then
        local resolved
        resolved="$(readlink -f "$PARENT_DIR" 2>/dev/null || true)"
        if [[ $resolved == "$REPO/"* ]]; then
            echo "~ unwrap symlinked dir: $PARENT_DIR"
            run rm "$PARENT_DIR"
            run mkdir -p "$PARENT_DIR"
        fi
    fi
}

linked=0 skipped=0 backed_up=0 seeded=0

for entry in "${LINKS[@]}"; do
    name="${entry%%|*}"
    selected "$name" || continue
    rest="${entry#*|}"
    src="$REPO/${rest%%|*}"
    target="${rest#*|}"

    unwrap_parent_symlink "$target"

    if is_same_link "$target" "$src"; then
        echo "= $name ($target): already linked"
        skipped=$((skipped + 1))
        continue
    fi

    if [[ -e $target || -L $target ]]; then
        bpath="$BACKUP/$(backup_rel "$target")"
        echo "~ $name: backing up $target"
        parent_dir "$bpath"
        run mkdir -p "$PARENT_DIR"
        run mv "$target" "$bpath"
        backed_up=$((backed_up + 1))
    fi

    echo "+ $name: $target -> $src"
    parent_dir "$target"
    run mkdir -p "$PARENT_DIR"
    run ln -s "$src" "$target"
    linked=$((linked + 1))
done

for entry in "${SEEDS[@]}"; do
    name="${entry%%|*}"
    selected "$name" || continue
    rest="${entry#*|}"
    src="$REPO/${rest%%|*}"
    target="${rest#*|}"

    unwrap_parent_symlink "$target"

    if [[ -L $target ]]; then
        resolved="$(readlink -f "$target" 2>/dev/null || true)"
        if [[ $resolved == "$REPO/"* ]]; then
            echo "~ $name: replacing repo symlink with local copy at $target"
            run rm "$target"
            parent_dir "$target"
            run mkdir -p "$PARENT_DIR"
            run cp -f "$src" "$target"
            seeded=$((seeded + 1))
            continue
        fi
    fi

    if [[ -e $target ]]; then
        echo "= $name ($target): local dynamic file kept"
        skipped=$((skipped + 1))
        continue
    fi

    echo "+ $name: seeding $target"
    parent_dir "$target"
    run mkdir -p "$PARENT_DIR"
    run cp "$src" "$target"
    seeded=$((seeded + 1))
done

# Ensure Noctalia glass/terminal/preset state files exist
if selected "foot" || selected "alacritty" || selected "noctalia" || selected "hypr" || selected "nvim"; then
    noct_state="$STATE_HOME/noctalia"
    run mkdir -p "$noct_state"
    if selected "foot" || selected "alacritty" || selected "noctalia"; then
        if [[ ! -f "$noct_state/foot-mode.ini" ]]; then
            echo "+ state: seeding $noct_state/foot-mode.ini"
            if ((DRY_RUN)); then
                echo "  [dry-run] write initial-color-theme=dark -> $noct_state/foot-mode.ini"
            else
                printf 'initial-color-theme=dark\n' > "$noct_state/foot-mode.ini"
            fi
        fi
        if [[ ! -f "$noct_state/alacritty-mode.toml" ]]; then
            echo "+ state: seeding $noct_state/alacritty-mode.toml"
            if ((DRY_RUN)); then
                echo "  [dry-run] write decorations_theme_variant = \"Dark\" -> $noct_state/alacritty-mode.toml"
            else
                printf '[window]\ndecorations_theme_variant = "Dark"\n' > "$noct_state/alacritty-mode.toml"
            fi
        fi
    fi
    if selected "hypr" || selected "noctalia"; then
        if [[ ! -f "$noct_state/look-preset" ]]; then
            echo "+ state: seeding $noct_state/look-preset"
            if ((DRY_RUN)); then
                echo "  [dry-run] write crystal -> $noct_state/look-preset"
            else
                printf 'crystal\n' > "$noct_state/look-preset"
            fi
        fi
    fi
    if selected "foot" || selected "alacritty" || selected "noctalia" || selected "nvim"; then
        if ! ((DRY_RUN)) && [[ -x "$CONFIG_HOME/noctalia/hooks/sync-glass-colors.sh" ]]; then
            "$CONFIG_HOME/noctalia/hooks/sync-glass-colors.sh" >/dev/null 2>&1 || true
        fi
    fi
fi

echo
echo "Linked: $linked  Seeded: $seeded  Kept/Skipped: $skipped  Backed up: $backed_up"
if ((backed_up)) && ! ((DRY_RUN)); then
    echo "Backups saved in: $BACKUP"
fi
if ((linked)) && ! ((DRY_RUN)); then
    echo "Reload Hyprland (hyprctl reload) and restart Noctalia to apply."
fi
