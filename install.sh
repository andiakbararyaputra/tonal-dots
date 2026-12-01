#!/usr/bin/env bash
# Symlink static tonal-dots configs into place and seed dynamic/state files once,
# backing up anything already there so runtime theme/wallpaper changes keep git clean.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
BACKUP="$CONFIG_HOME/tonal-dots-backup-$(date +%Y%m%d-%H%M%S)"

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
    "foot|config/foot/foot.ini|$CONFIG_HOME/foot/foot.ini"
    "alacritty|config/alacritty/alacritty.toml|$CONFIG_HOME/alacritty/alacritty.toml"
    "fish|config/fish/config.fish|$CONFIG_HOME/fish/config.fish"
    "fish|config/fish/conf.d|$CONFIG_HOME/fish/conf.d"
    "fish|config/fish/functions|$CONFIG_HOME/fish/functions"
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
for l in "${LINKS[@]}" "${SEEDS[@]}"; do
    comp="${l%%|*}"
    seen=0
    for c in "${COMPONENTS[@]:-}"; do
        [[ $c == "$comp" ]] && { seen=1; break; }
    done
    ((seen)) || COMPONENTS+=("$comp")
done

DRY_RUN=0
ONLY=()

usage() {
    cat <<EOF
Usage: ./install.sh [--dry-run] [--only NAME...]

Symlinks static configs in this repo into your home directory and seeds dynamic files.
Existing files are moved to $CONFIG_HOME/tonal-dots-backup-<timestamp>/.

Options:
  -n, --dry-run     Show what would happen without changing anything
  -o, --only NAME   Install only the given components (repeatable)
  -l, --list        List available components
  -h, --help        Show this help

Components: ${COMPONENTS[*]}
EOF
}

while (($#)); do
    case "$1" in
        -n|--dry-run) DRY_RUN=1 ;;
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
    found=0
    for c in "${COMPONENTS[@]}"; do [[ $c == "$name" ]] && found=1; done
    ((found)) || { echo "Unknown component: $name (see --list)" >&2; exit 1; }
done

run() {
    if ((DRY_RUN)); then echo "  [dry-run] $*"; else "$@"; fi
}

selected() {
    ((${#ONLY[@]} == 0)) && return 0
    local n
    for n in "${ONLY[@]}"; do [[ $n == "$1" ]] && return 0; done
    return 1
}

backup_rel() {
    local target="$1"
    if [[ $target == "$CONFIG_HOME/"* ]]; then
        printf 'config/%s' "${target#"$CONFIG_HOME/"}"
    elif [[ $target == "$DATA_HOME/"* ]]; then
        printf 'local/share/%s' "${target#"$DATA_HOME/"}"
    else
        basename "$target"
    fi
}

# If a parent directory is an old directory-level symlink into $REPO, convert it to a real directory
# preserving any untracked local files (e.g. fish_variables, gtk.css) before linking children.
unwrap_parent_symlink() {
    local parent
    parent="$(dirname "$1")"
    if [[ -L $parent ]]; then
        local resolved
        resolved="$(readlink -f "$parent" 2>/dev/null || true)"
        if [[ $resolved == "$REPO/"* ]]; then
            echo "~ unwrap symlinked dir: $parent"
            run rm "$parent"
            run mkdir -p "$parent"
        fi
    fi
}

linked=0 skipped=0 backed_up=0 seeded=0

for entry in "${LINKS[@]}"; do
    IFS='|' read -r name src target <<<"$entry"
    selected "$name" || continue
    src="$REPO/$src"

    unwrap_parent_symlink "$target"

    if [[ -L $target && "$(readlink -f "$target" 2>/dev/null || true)" == "$(readlink -f "$src")" ]]; then
        echo "= $name ($target): already linked"
        skipped=$((skipped + 1))
        continue
    fi

    if [[ -e $target || -L $target ]]; then
        bpath="$BACKUP/$(backup_rel "$target")"
        echo "~ $name: backing up $target"
        run mkdir -p "$(dirname "$bpath")"
        run mv "$target" "$bpath"
        backed_up=$((backed_up + 1))
    fi

    echo "+ $name: $target -> $src"
    run mkdir -p "$(dirname "$target")"
    run ln -s "$src" "$target"
    linked=$((linked + 1))
done

for entry in "${SEEDS[@]}"; do
    IFS='|' read -r name src target <<<"$entry"
    selected "$name" || continue
    src="$REPO/$src"

    unwrap_parent_symlink "$target"

    if [[ -L $target ]]; then
        resolved="$(readlink -f "$target" 2>/dev/null || true)"
        if [[ $resolved == "$REPO/"* ]]; then
            echo "~ $name: replacing repo symlink with local copy at $target"
            run rm "$target"
            run mkdir -p "$(dirname "$target")"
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
    run mkdir -p "$(dirname "$target")"
    run cp "$src" "$target"
    seeded=$((seeded + 1))
done

# Ensure Noctalia glass/terminal state files exist
if selected "foot" || selected "alacritty" || selected "noctalia"; then
    noct_state="$STATE_HOME/noctalia"
    run mkdir -p "$noct_state"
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
    if ! ((DRY_RUN)) && [[ -x "$CONFIG_HOME/noctalia/hooks/sync-glass-colors.sh" ]]; then
        "$CONFIG_HOME/noctalia/hooks/sync-glass-colors.sh" >/dev/null 2>&1 || true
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
