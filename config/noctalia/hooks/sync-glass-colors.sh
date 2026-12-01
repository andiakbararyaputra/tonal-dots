#!/usr/bin/env bash
# Syncs Hyprland liquid glass, GTK glass CSS, Kvantum theme, and terminal variants
# whenever Noctalia updates colors or switches between dark and light mode.
set -euo pipefail

config_home="${XDG_CONFIG_HOME:-$HOME/.config}"

detect_mode() {
    local mode=""
    if command -v noctalia >/dev/null 2>&1; then
        mode="$(noctalia msg theme-mode-get 2>/dev/null | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]' || true)"
    fi
    if [[ "$mode" == "dark" || "$mode" == "light" ]]; then
        printf '%s\n' "$mode"
        return 0
    fi

    local hypr_colors="$config_home/hypr/noctalia.lua"
    if [[ -r "$hypr_colors" ]]; then
        local hex=""
        while IFS= read -r line; do
            if [[ "$line" =~ ^local[[:space:]]+surface[[:space:]]*=[[:space:]]*\"rgb\(([0-9a-fA-F]{6})\)\" ]]; then
                hex="${BASH_REMATCH[1]}"
                break
            fi
        done < "$hypr_colors"
        if [[ -n "$hex" ]]; then
            local r=$((16#${hex:0:2}))
            local g=$((16#${hex:2:2}))
            local b=$((16#${hex:4:2}))
            # 0.2126*r + 0.7152*g + 0.0722*b >= 0.5 * 255 * 10000
            if (( 2126 * r + 7152 * g + 722 * b >= 1275000 )); then
                printf 'light\n'
            else
                printf 'dark\n'
            fi
            return 0
        fi
    fi

    printf 'dark\n'
}

mode="$(detect_mode)"

# 1. Sync GTK3 & GTK4 glass selector files
for gtk_ver in gtk-3.0 gtk-4.0; do
    gtk_dir="$config_home/$gtk_ver"
    variant_file="$gtk_dir/glass-${mode}.css"
    selector_file="$gtk_dir/glass.css"
    if [[ -f "$variant_file" ]]; then
        if [[ ! -f "$selector_file" ]] || ! grep -qxF "@import url(\"glass-${mode}.css\");" "$selector_file"; then
            printf '/* Managed by sync-glass-colors.sh */\n@import url("glass-%s.css");\n' "$mode" > "$selector_file"
        fi
    fi
done

# 2. Sync Kvantum theme (KvMojave# <-> KvMojaveLight#)
kv_dir="$config_home/Kvantum"
kv_conf="$kv_dir/kvantum.kvconfig"
kv_theme="KvMojave#"
[[ "$mode" == "light" ]] && kv_theme="KvMojaveLight#"
if [[ -d "$kv_dir/$kv_theme" && -w "$kv_conf" ]]; then
    if ! grep -qxF "theme=$kv_theme" "$kv_conf"; then
        if grep -q '^theme=' "$kv_conf"; then
            sed "s|^theme=.*|theme=$kv_theme|" "$kv_conf" > "${kv_conf}.tmp" && cat "${kv_conf}.tmp" > "$kv_conf" && rm -f "${kv_conf}.tmp"
        else
            printf 'theme=%s\n' "$kv_theme" >> "$kv_conf"
        fi
    fi
fi

# 3. Sync Foot initial-color-theme
foot_ini="$config_home/foot/foot.ini"
if [[ -w "$foot_ini" ]] && grep -q '^initial-color-theme=' "$foot_ini"; then
    if ! grep -qxF "initial-color-theme=$mode" "$foot_ini"; then
        sed "s|^initial-color-theme=.*|initial-color-theme=$mode|" "$foot_ini" > "${foot_ini}.tmp" && cat "${foot_ini}.tmp" > "$foot_ini" && rm -f "${foot_ini}.tmp"
    fi
fi

# 4. Sync Alacritty decorations_theme_variant (live_config_reload = true)
alacritty_toml="$config_home/alacritty/alacritty.toml"
alacritty_variant="Dark"
[[ "$mode" == "light" ]] && alacritty_variant="Light"
if [[ -w "$alacritty_toml" ]] && grep -q '^decorations_theme_variant = ' "$alacritty_toml"; then
    if ! grep -qxF "decorations_theme_variant = \"$alacritty_variant\"" "$alacritty_toml"; then
        sed "s|^decorations_theme_variant = .*|decorations_theme_variant = \"$alacritty_variant\"|" "$alacritty_toml" > "${alacritty_toml}.tmp" && cat "${alacritty_toml}.tmp" > "$alacritty_toml" && rm -f "${alacritty_toml}.tmp"
    fi
fi

# 5. Refresh Hyprland liquid glass shader, tint, rim borders, and inner glow
if command -v hyprctl >/dev/null 2>&1; then
    hyprctl eval 'require("config.glass").refresh()' >/dev/null 2>&1 || true
fi
