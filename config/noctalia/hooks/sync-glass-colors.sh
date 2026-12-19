#!/usr/bin/env bash
# Syncs Hyprland liquid glass, GTK glass CSS, Kvantum theme, terminal variants,
# and the live Neovim M3 palette whenever Noctalia updates colors or switches
# between dark and light mode.
set -euo pipefail

config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/noctalia"

[[ -d "$state_dir" ]] || mkdir -p "$state_dir"

read_all() {
    REPLY=""
    if [[ -r "$1" ]]; then
        IFS= read -r -d '' REPLY < "$1" || true
    fi
    return 0
}

write_atomic() {
    local target="$1"
    local content="$2"
    local tmp="${target}.tmp"
    printf '%s\n' "$content" > "$tmp" && mv -f "$tmp" "$target"
}

detect_mode() {
    mode=""
    if command -v noctalia >/dev/null 2>&1; then
        mode="$(noctalia msg theme-mode-get 2>/dev/null || true)"
        mode="${mode//[[:space:]]/}"
        mode="${mode,,}"
    fi
    if [[ "$mode" == "dark" || "$mode" == "light" ]]; then
        return 0
    fi

    local hypr_colors="$config_home/hypr/noctalia.lua"
    if [[ -r "$hypr_colors" ]]; then
        local hex="" line=""
        while IFS= read -r line || [[ -n "$line" ]]; do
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
                mode="light"
            else
                mode="dark"
            fi
            return 0
        fi
    fi

    mode="dark"
}

detect_mode

# 1. Sync GTK3 & GTK4 glass selector files
expected_import="@import url(\"glass-${mode}.css\");"
for gtk_ver in gtk-3.0 gtk-4.0; do
    gtk_dir="$config_home/$gtk_ver"
    variant_file="$gtk_dir/glass-${mode}.css"
    selector_file="$gtk_dir/glass.css"
    if [[ -f "$variant_file" ]]; then
        has_import=0
        if [[ -r "$selector_file" ]]; then
            while IFS= read -r line || [[ -n "$line" ]]; do
                if [[ "$line" == "$expected_import" ]]; then
                    has_import=1
                    break
                fi
            done < "$selector_file"
        fi
        if (( has_import == 0 )); then
            write_atomic "$selector_file" $'/* Managed by sync-glass-colors.sh */\n'"$expected_import"
        fi
    fi
done

# 2. Sync Kvantum theme (KvMojave# <-> KvMojaveLight#)
kv_dir="$config_home/Kvantum"
kv_conf="$kv_dir/kvantum.kvconfig"
kv_theme="KvMojave#"
[[ "$mode" == "light" ]] && kv_theme="KvMojaveLight#"
if [[ -d "$kv_dir/$kv_theme" ]]; then
    if [[ ! -f "$kv_conf" ]]; then
        write_atomic "$kv_conf" $'[General]\ntheme='"$kv_theme"
    elif [[ -w "$kv_conf" ]]; then
        kv_has_exact=0
        kv_has_key=0
        kv_updated=""
        while IFS= read -r line || [[ -n "$line" ]]; do
            if [[ "$line" == "theme=${kv_theme}" ]]; then
                kv_has_exact=1
                break
            elif [[ "$line" == theme=* ]]; then
                kv_has_key=1
                kv_updated+="theme=${kv_theme}"$'\n'
            else
                kv_updated+="${line}"$'\n'
            fi
        done < "$kv_conf"
        if (( kv_has_exact == 0 )); then
            if (( kv_has_key == 0 )); then
                kv_updated+="theme=${kv_theme}"$'\n'
            fi
            printf '%s' "$kv_updated" > "${kv_conf}.tmp" && mv -f "${kv_conf}.tmp" "$kv_conf"
        fi
    fi
fi

# 3. Sync Foot initial-color-theme in state dir (included by foot.ini)
foot_state="$state_dir/foot-mode.ini"
foot_content="initial-color-theme=$mode"
read_all "$foot_state"
if [[ "$REPLY" != "${foot_content}"$'\n' ]]; then
    write_atomic "$foot_state" "$foot_content"
fi

# 4. Sync Alacritty decorations_theme_variant in state dir (imported by alacritty.toml)
alacritty_state="$state_dir/alacritty-mode.toml"
alacritty_variant="Dark"
[[ "$mode" == "light" ]] && alacritty_variant="Light"
alacritty_content=$'[window]\ndecorations_theme_variant = "'"$alacritty_variant"$'"'
read_all "$alacritty_state"
if [[ "$REPLY" != "${alacritty_content}"$'\n' ]]; then
    write_atomic "$alacritty_state" "$alacritty_content"
fi

# 5. Sync live M3 Neovim palette in state dir (loaded by colors/tonal.lua)
if [[ "$mode" == "light" ]]; then
    fb_primary="#8f4c30"
    fb_on_primary="#ffffff"
    fb_secondary="#77574b"
    fb_on_secondary="#ffffff"
    fb_surface="#fff8f6"
    fb_surface_container="#f7ebe6"
    fb_on_surface="#231916"
    fb_error="#ba1a1a"
    fb_on_error="#ffffff"
else
    fb_primary="#ffb596"
    fb_on_primary="#552106"
    fb_secondary="#e6beae"
    fb_on_secondary="#442a1f"
    fb_surface="#1a110e"
    fb_surface_container="#271e1a"
    fb_on_surface="#f1dfd9"
    fb_error="#ffb4ab"
    fb_on_error="#690005"
fi

nvim_primary=""
nvim_on_primary=""
nvim_secondary=""
nvim_on_secondary=""
nvim_surface=""
nvim_surface_container=""
nvim_on_surface=""
nvim_error=""
nvim_on_error=""
gtk_window_bg=""
gtk_window_fg=""

hypr_palette_file="$config_home/hypr/noctalia.lua"
if [[ -r "$hypr_palette_file" ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" =~ ^local[[:space:]]+(primary|surface|on_surface|secondary|on_secondary|error|on_error)[[:space:]]*=[[:space:]]*\"rgb\(([0-9a-fA-F]{6})\)\" ]]; then
            key="${BASH_REMATCH[1]}"
            val="#${BASH_REMATCH[2],,}"
            case "$key" in
                primary) nvim_primary="$val" ;;
                surface) nvim_surface="$val" ;;
                on_surface) nvim_on_surface="$val" ;;
                secondary) nvim_secondary="$val" ;;
                on_secondary) nvim_on_secondary="$val" ;;
                error) nvim_error="$val" ;;
                on_error) nvim_on_error="$val" ;;
            esac
        fi
    done < "$hypr_palette_file"
fi

gtk_palette_file="$config_home/gtk-3.0/noctalia.css"
if [[ -r "$gtk_palette_file" ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" =~ ^@define-color[[:space:]]+(accent_fg_color|headerbar_bg_color|window_bg_color|window_fg_color)[[:space:]]+#([0-9a-fA-F]{6})[[:space:]]*\; ]]; then
            key="${BASH_REMATCH[1]}"
            val="#${BASH_REMATCH[2],,}"
            case "$key" in
                accent_fg_color) nvim_on_primary="$val" ;;
                headerbar_bg_color) nvim_surface_container="$val" ;;
                window_bg_color) gtk_window_bg="$val" ;;
                window_fg_color) gtk_window_fg="$val" ;;
            esac
        fi
    done < "$gtk_palette_file"
fi

nvim_primary="${nvim_primary:-$fb_primary}"
nvim_on_primary="${nvim_on_primary:-$fb_on_primary}"
nvim_secondary="${nvim_secondary:-$fb_secondary}"
nvim_on_secondary="${nvim_on_secondary:-$fb_on_secondary}"
nvim_surface="${nvim_surface:-${gtk_window_bg:-$fb_surface}}"
nvim_surface_container="${nvim_surface_container:-$fb_surface_container}"
nvim_on_surface="${nvim_on_surface:-${gtk_window_fg:-$fb_on_surface}}"
nvim_error="${nvim_error:-$fb_error}"
nvim_on_error="${nvim_on_error:-$fb_on_error}"

nvim_state="$state_dir/nvim-palette.lua"
printf -v nvim_content '%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s' \
    "-- Generated by sync-glass-colors.sh" \
    "return {" \
    "    mode = \"${mode}\"," \
    "    primary = \"${nvim_primary}\"," \
    "    on_primary = \"${nvim_on_primary}\"," \
    "    secondary = \"${nvim_secondary}\"," \
    "    on_secondary = \"${nvim_on_secondary}\"," \
    "    surface = \"${nvim_surface}\"," \
    "    surface_container = \"${nvim_surface_container}\"," \
    "    on_surface = \"${nvim_on_surface}\"," \
    "    error = \"${nvim_error}\"," \
    "    on_error = \"${nvim_on_error}\"," \
    "}"

read_all "$nvim_state"
if [[ "$REPLY" != "${nvim_content}"$'\n' ]]; then
    write_atomic "$nvim_state" "$nvim_content"
    pkill -USR1 -x nvim >/dev/null 2>&1 || true
fi

# 6. Refresh Hyprland liquid glass shader, tint, rim borders, and inner glow
if command -v hyprctl >/dev/null 2>&1; then
    hyprctl eval 'require("config.glass").refresh()' >/dev/null 2>&1 || true
fi

# 7. Restart xdg-desktop-portal-gtk when idle so GTK3 file dialogs pick up updated colors/CSS
if command -v systemctl >/dev/null 2>&1 \
    && systemctl --user is-active --quiet xdg-desktop-portal-gtk.service 2>/dev/null; then
    portal_open=0
    if command -v hyprctl >/dev/null 2>&1; then
        clients="$(hyprctl clients 2>/dev/null || true)"
        while IFS= read -r line; do
            line_lc="${line,,}"
            if [[ "$line_lc" == *class:*xdg-desktop-portal-gtk* ]]; then
                portal_open=1
                break
            fi
        done <<< "$clients"
    fi
    if (( portal_open == 0 )); then
        systemctl --user restart xdg-desktop-portal-gtk.service >/dev/null 2>&1 || true
    fi
fi
