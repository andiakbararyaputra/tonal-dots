#!/usr/bin/env bash
# Zero-daemon Quick Hub powered by Noctalia's built-in dmenu launcher.
set -euo pipefail

runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
cache_home="${XDG_CACHE_HOME:-$HOME/.cache}"
state_home="${XDG_STATE_HOME:-$HOME/.local/state}"
look_preset_file="$state_home/noctalia/look-preset"
caffeine_file="$runtime_dir/tonal-caffeine-active"
eco_file="$runtime_dir/tonal-eco-active"
gamemode_file="$runtime_dir/tonal-gamemode-active"
glass_disabled_file="$runtime_dir/tonal-glass-disabled"

# Nerd Font icons (verified in JetBrainsMono Nerd Font).
readonly ICO_POWER=$'\uf0e7'
readonly ICO_HZ=$'\uf0e4'
readonly ICO_MONITOR=$'\uf108'
readonly ICO_MOON=$'\uf186'
readonly ICO_TEMP=$'\uf2c9'
readonly ICO_SUN=$'\uf185'
readonly ICO_ECO=$'\uf06c'
readonly ICO_EYE_OFF=$'\uf070'
readonly ICO_EYE=$'\uf06e'
readonly ICO_GAME=$'\uf11b'
readonly ICO_GLASS=$'\uf219'
readonly ICO_DND=$'\uf1f6'
readonly ICO_CAFFEINE=$'\uf0f4'
readonly ICO_TIMER=$'\uf017'
readonly ICO_HOUR_1=$'\uf251'
readonly ICO_HOUR_2=$'\uf252'
readonly ICO_HOUR_3=$'\uf253'
readonly ICO_PAUSE=$'\uf04c'
readonly ICO_PLAY=$'\uf04b'
readonly ICO_RESET=$'\uf0e2'
readonly ICO_OCR=$'\uf031'
readonly ICO_THEME=$'\uf042'
readonly ICO_PALETTE=$'\uf1fc'
readonly ICO_WALL=$'\uf03e'
readonly ICO_WIFI=$'\uf1eb'
readonly ICO_BT=$'\uf293'
readonly ICO_BT_DEV=$'\uf294'
readonly ICO_MIXER=$'\uf1de'
readonly ICO_VOL_UP=$'\uf028'
readonly ICO_VOL_DOWN=$'\uf027'
readonly ICO_VOL_OFF=$'\uf026'
readonly ICO_MIC=$'\uf130'
readonly ICO_TRASH=$'\uf1f8'
readonly ICO_SYNC=$'\uf021'
readonly ICO_KEYS=$'\uf11c'
readonly ICO_NEXT=$'\uf061'
readonly ICO_PREV=$'\uf060'
readonly ICO_SHUFFLE=$'\uf074'
readonly ICO_CHECK=$'\uf00c'
readonly ICO_PLUS=$'\uf067'
readonly ICO_MINUS=$'\uf068'
readonly ICO_MIRROR=$'\uf24d'
readonly ICO_EXTEND=$'\uf07e'

sync_status() {
    [[ -x "$config_home/noctalia/hooks/sync-status.sh" ]] && "$config_home/noctalia/hooks/sync-status.sh" >/dev/null 2>&1 || true
}

osd() {
    noctalia msg osd-show "$1" "$2" >/dev/null 2>&1 || true
}

toggle_caffeine() {
    if [[ -f "$caffeine_file" ]]; then
        rm -f "$caffeine_file"
        noctalia msg caffeine-disable >/dev/null 2>&1 || true
    else
        printf '1\n' > "$caffeine_file"
        noctalia msg caffeine-enable >/dev/null 2>&1 || true
    fi
    sync_status
}

toggle_dnd() {
    noctalia msg notification-dnd-toggle >/dev/null 2>&1 || true
    sync_status
}

battery_summary() {
    local bat cap="" status="" power_now="" w_str="" tag=""
    for bat in /sys/class/power_supply/BAT*; do
        [[ -d "$bat" ]] || continue
        [[ -r "$bat/capacity" ]] && cap="$(<"$bat/capacity")"
        [[ -r "$bat/status" ]] && status="$(<"$bat/status")"
        if [[ -r "$bat/power_now" ]]; then
            power_now="$(<"$bat/power_now")"
            if [[ "$power_now" =~ ^[0-9]+$ ]] && (( power_now > 0 )); then
                w_str=" $(( power_now / 1000000 )).$(( (power_now % 1000000) / 100000 ))W"
            fi
        fi
        case "$status" in
            Charging) tag=" +" ;;
            Full) tag=" =" ;;
        esac
        if [[ -n "$cap" ]]; then
            printf '%s%%%s%s\n' "$cap" "$tag" "$w_str"
            return 0
        fi
    done
    printf 'AC\n'
}

edp_refresh_label() {
    local hz
    hz="$(hyprctl monitors -j 2>/dev/null | jq -r '.[] | select(.name == "eDP-1") | (.refreshRate | round | tostring) + "Hz"' 2>/dev/null | head -n1 || true)"
    printf '%s\n' "${hz:-off}"
}

toggle_refresh_rate() {
    command -v jq >/dev/null || exit 0
    local info hz scale target label
    info="$(hyprctl monitors -j 2>/dev/null | jq -r '.[] | select(.name == "eDP-1") | "\(.refreshRate) \(.scale)"' 2>/dev/null | head -n1 || true)"
    [[ -n "$info" ]] || {
        noctalia msg notification-show "Display" "eDP-1 is not active" >/dev/null 2>&1 || true
        exit 0
    }
    hz="${info%% *}"
    scale="${info#* }"
    scale="${scale:-1.5}"
    if awk "BEGIN { exit !($hz < 54) }" 2>/dev/null; then
        target="1920x1080@60.02"
        label="60Hz"
    else
        target="1920x1080@48.03"
        label="48Hz (Battery Saver)"
    fi
    hyprctl keyword monitor "eDP-1,${target},auto,${scale}" >/dev/null 2>&1
    sync_status
    osd device-desktop "eDP-1 · ${label}"
}

switch_monitor_layout() {
    command -v jq >/dev/null || exit 0
    local edp ext menu choice
    edp="$(hyprctl monitors all -j 2>/dev/null | jq -r '[.[] | select(.name | startswith("eDP")) | .name][0] // "eDP-1"' 2>/dev/null || echo "eDP-1")"
    ext="$(hyprctl monitors all -j 2>/dev/null | jq -r '[.[] | select(.name | startswith("eDP") | not) | .name][0] // ""' 2>/dev/null || true)"

    if [[ -n "$ext" ]]; then
        menu=$(printf '%s\n' \
            "${ICO_MONITOR}  Laptop Only ($edp)" \
            "${ICO_MONITOR}  External Only ($ext)" \
            "${ICO_EXTEND}  Extend — External Right ($ext)" \
            "${ICO_MIRROR}  Mirror — $ext Mirrors $edp" \
            "${ICO_SYNC}  Auto / Reset Monitors")
    else
        menu=$(printf '%s\n' \
            "${ICO_MONITOR}  Laptop Only ($edp)" \
            "${ICO_SYNC}  Auto / Reset Monitors")
    fi

    choice="$(printf '%s\n' "$menu" | noctalia dmenu -p "Monitor Layout" || true)"
    [[ -n "$choice" ]] || exit 0

    case "$choice" in
        *"Laptop Only "*)
            hyprctl keyword monitor "${edp},preferred,auto,auto" >/dev/null 2>&1
            [[ -n "$ext" ]] && hyprctl keyword monitor "${ext},disable" >/dev/null 2>&1 || true
            ;;
        *"External Only "*)
            hyprctl keyword monitor "${ext},preferred,auto,auto" >/dev/null 2>&1
            hyprctl keyword monitor "${edp},disable" >/dev/null 2>&1
            ;;
        *"Extend "*)
            hyprctl keyword monitor "${edp},preferred,0x0,auto" >/dev/null 2>&1
            hyprctl keyword monitor "${ext},preferred,auto-right,auto" >/dev/null 2>&1
            ;;
        *"Mirror "*)
            hyprctl keyword monitor "${edp},preferred,0x0,auto" >/dev/null 2>&1
            hyprctl keyword monitor "${ext},preferred,auto,auto,mirror,${edp}" >/dev/null 2>&1
            ;;
        *"Auto / Reset Monitors"*)
            hyprctl reload >/dev/null 2>&1
            ;;
    esac
}

switch_wallpaper() {
    local choice
    choice="$(
        printf '%s\n' \
            "${ICO_NEXT}  Next Wallpaper" \
            "${ICO_SHUFFLE}  Random Wallpaper" \
            "${ICO_PREV}  Previous Wallpaper" \
            "${ICO_WALL}  Open Wallpaper Picker" |
            noctalia dmenu -p "Wallpaper" || true
    )"
    [[ -n "$choice" ]] || exit 0

    case "$choice" in
        *"Next Wallpaper"*)        noctalia msg wallpaper-next ;;
        *"Random Wallpaper"*)      noctalia msg wallpaper-random ;;
        *"Previous Wallpaper"*)    noctalia msg wallpaper-previous ;;
        *"Open Wallpaper Picker"*) noctalia msg panel-toggle wallpaper ;;
    esac
}

switch_bluetooth_device() {
    command -v bluetoothctl >/dev/null || exit 0
    local bt_state
    bt_state="$(noctalia msg bluetooth-status 2>/dev/null || echo unknown)"
    bt_state="${bt_state//[[:space:]]/}"
    if [[ "$bt_state" == "off" || "$bt_state" == "disabled" ]]; then
        local enable_choice
        enable_choice="$(printf '%s  Enable Bluetooth\n' "$ICO_BT" | noctalia dmenu -p "Bluetooth" || true)"
        if [[ "$enable_choice" == *"Enable Bluetooth"* ]]; then
            noctalia msg bluetooth-enable >/dev/null 2>&1 || true
        fi
        exit 0
    fi

    local paired connected entries="" line mac name mark selected
    paired="$(bluetoothctl devices 2>/dev/null || true)"
    if [[ -z "$paired" ]]; then
        noctalia msg notification-show "Bluetooth" "No paired devices found" >/dev/null 2>&1 || true
        exit 0
    fi
    connected="$(bluetoothctl devices Connected 2>/dev/null || true)"

    while IFS= read -r line; do
        [[ "$line" =~ ^Device[[:space:]]+([0-9A-Fa-f:]{17})[[:space:]]+(.*)$ ]] || continue
        mac="${BASH_REMATCH[1]}"
        name="${BASH_REMATCH[2]}"
        if [[ "$connected" == *"$mac"* ]]; then
            mark="${ICO_CHECK}  "
        else
            mark="${ICO_BT_DEV}  "
        fi
        entries+="${mark}${name}"$'\t'"${mac}"$'\n'
    done <<<"$paired"

    [[ -n "$entries" ]] || exit 0
    selected="$(printf '%s' "$entries" | noctalia dmenu -p "Bluetooth Devices" || true)"
    [[ -n "$selected" ]] || exit 0

    mac="${selected##*$'\t'}"
    name="${selected%$'\t'*}"
    name="${name#"${ICO_CHECK}  "}"
    name="${name#"${ICO_BT_DEV}  "}"

    if [[ "$connected" == *"$mac"* ]]; then
        if bluetoothctl disconnect "$mac" >/dev/null 2>&1; then
            noctalia msg notification-show "Bluetooth" "Disconnected from ${name}" >/dev/null 2>&1 || true
        else
            noctalia msg notification-show "Bluetooth" "Failed to disconnect ${name}" >/dev/null 2>&1 || true
        fi
    else
        if bluetoothctl connect "$mac" >/dev/null 2>&1; then
            noctalia msg notification-show "Bluetooth" "Connected to ${name}" >/dev/null 2>&1 || true
        else
            noctalia msg notification-show "Bluetooth" "Failed to connect to ${name}" >/dev/null 2>&1 || true
        fi
    fi
}

switch_color_scheme() {
    local current cur_src cur_name menu="" item src name mark choice target
    current="$(noctalia msg color-scheme-get 2>/dev/null || echo "wallpaper m3-tonal-spot")"
    cur_src="${current%% *}"
    cur_name="${current#* }"

    local wallpaper_schemes=(
        "m3-tonal-spot"
        "m3-content"
        "m3-fruit-salad"
        "m3-rainbow"
        "m3-monochrome"
        "vibrant"
        "faithful"
        "soft"
        "dysfunctional"
        "muted"
    )
    local builtin_schemes=(
        "Noctalia"
        "Catppuccin"
        "Nord"
        "Tokyo-Night"
        "Gruvbox"
        "Kanagawa"
        "Dracula"
        "Rosé Pine"
        "Ayu"
        "Eldritch"
    )

    for item in "${wallpaper_schemes[@]}"; do
        mark="   "
        [[ "$cur_src" == "wallpaper" && "$cur_name" == "$item" ]] && mark="${ICO_CHECK}  "
        menu+="${mark}[Wallpaper] ${item}"$'\n'
    done
    for item in "${builtin_schemes[@]}"; do
        mark="   "
        [[ "$cur_src" == "builtin" && "$cur_name" == "$item" ]] && mark="${ICO_CHECK}  "
        menu+="${mark}[Builtin]   ${item}"$'\n'
    done

    choice="$(printf '%s' "$menu" | noctalia dmenu -p "Color Scheme ($cur_name)" || true)"
    [[ -n "$choice" ]] || exit 0

    if [[ "$choice" == *"[Wallpaper]"* ]]; then
        src="wallpaper"
        target="${choice#*\[Wallpaper\] }"
    elif [[ "$choice" == *"[Builtin]"* ]]; then
        src="builtin"
        target="${choice#*\[Builtin\]}"
        target="${target#"${target%%[![:space:]]*}"}"
    else
        exit 0
    fi

    noctalia msg color-scheme-set "$src" "$target" >/dev/null 2>&1 || true
    osd palette "${target}"
}

switch_nightlight_warmth() {
    local choice
    choice="$(
        printf '%s\n' \
            "${ICO_TEMP}  Warm (3500K)" \
            "${ICO_TEMP}  Balanced (4000K)" \
            "${ICO_TEMP}  Mild (4800K)" \
            "${ICO_SUN}  Daylight / Reset" |
            noctalia dmenu -p "Night Light Warmth" || true
    )"
    [[ -n "$choice" ]] || exit 0

    case "$choice" in
        *"Warm (3500K)"*)
            noctalia msg nightlight-temperature-set 3500 >/dev/null 2>&1 || true
            osd temperature-sun "Night Light · 3500K"
            ;;
        *"Balanced (4000K)"*)
            noctalia msg nightlight-temperature-set 4000 >/dev/null 2>&1 || true
            osd temperature-sun "Night Light · 4000K"
            ;;
        *"Mild (4800K)"*)
            noctalia msg nightlight-temperature-set 4800 >/dev/null 2>&1 || true
            osd temperature-sun "Night Light · 4800K"
            ;;
        *"Daylight / Reset"*)
            noctalia msg nightlight-temperature-clear >/dev/null 2>&1 || true
            osd sun "Night Light · Default"
            ;;
    esac
}

focus_timer_menu() {
    local choice
    choice="$(
        printf '%s\n' \
            "${ICO_HOUR_1}  25m Pomodoro — Start" \
            "${ICO_HOUR_2}  15m Focus — Start" \
            "${ICO_HOUR_3}  5m Short Break — Start" \
            "${ICO_TIMER}  50m Deep Work — Start" \
            "${ICO_PAUSE}  Pause / Resume — Toggle Timer" \
            "${ICO_RESET}  Reset — Stop & Clear" |
            noctalia dmenu -p "Focus Timer" || true
    )"
    [[ -n "$choice" ]] || exit 0

    case "$choice" in
        *"25m Pomodoro"*)
            noctalia msg plugin andiakbar/deskclock:status all "pomo:start:25" >/dev/null 2>&1 || true
            osd clock "Focus Timer · 25m"
            ;;
        *"15m Focus"*)
            noctalia msg plugin andiakbar/deskclock:status all "pomo:start:15" >/dev/null 2>&1 || true
            osd clock "Focus Timer · 15m"
            ;;
        *"5m Short Break"*)
            noctalia msg plugin andiakbar/deskclock:status all "pomo:start:5" >/dev/null 2>&1 || true
            osd clock "Focus Timer · 5m"
            ;;
        *"50m Deep Work"*)
            noctalia msg plugin andiakbar/deskclock:status all "pomo:start:50" >/dev/null 2>&1 || true
            osd clock "Focus Timer · 50m"
            ;;
        *"Pause / Resume"*)
            noctalia msg plugin andiakbar/deskclock:status all "pomo:toggle" >/dev/null 2>&1 || true
            osd clock "Focus Timer · Toggled"
            ;;
        *"Reset"*)
            noctalia msg plugin andiakbar/deskclock:status all "pomo:reset" >/dev/null 2>&1 || true
            osd clock "Focus Timer · Reset"
            ;;
    esac
}

run_screen_ocr() {
    local ocr_script="$config_home/hypr/scripts/ocr-region.sh"
    if [[ -x "$ocr_script" ]]; then
        exec "$ocr_script"
    fi
    noctalia msg notification-show "Screen OCR" "ocr-region.sh not found or not executable" >/dev/null 2>&1 || true
}

stream_status_label() {
    local idx="$1"
    pactl -f json list sink-inputs 2>/dev/null | jq -r --argjson i "$idx" '
        .[] | select(.index == $i) |
        ([.volume[]? | .value_percent // "0%" | rtrimstr("%") | tonumber] |
            if length > 0 then (add / length | round) else 0 end) as $pct |
        if .mute then "Muted" else "\($pct)%" end
    ' 2>/dev/null | head -n1 || true
}

app_volume_mixer() {
    command -v pactl >/dev/null && command -v jq >/dev/null || exit 0
    local entries selected idx app_label action state
    entries="$(
        pactl -f json list sink-inputs 2>/dev/null |
            jq -r --arg vol "$ICO_VOL_UP" --arg mute "$ICO_VOL_OFF" '
                .[] |
                (.properties["application.name"] // .properties["node.name"] // ("Stream #" + (.index | tostring))) as $app |
                (.properties["media.name"] // "") as $media |
                (if ($media != "" and $media != $app and $media != "playback" and $media != "AudioStream")
                    then ($app + " (" + ($media | .[0:28]) + ")")
                    else $app end) as $label |
                ([.volume[]? | .value_percent // "0%" | rtrimstr("%") | tonumber] |
                    if length > 0 then (add / length | round) else 0 end) as $pct |
                (if .mute then $mute else $vol end) as $ico |
                (if .mute then " [MUTED]" else "" end) as $tag |
                "\($ico)  \($label) — \($pct)%\($tag)\t\(.index)"
            ' 2>/dev/null || true
    )"

    if [[ -z "$entries" ]]; then
        noctalia msg notification-show "Audio Mixer" "No active audio streams" >/dev/null 2>&1 || true
        exit 0
    fi

    selected="$(printf '%s\n' "$entries" | noctalia dmenu -p "App Volume Mixer" || true)"
    [[ -n "$selected" ]] || exit 0

    idx="${selected##*$'\t'}"
    [[ "$idx" =~ ^[0-9]+$ ]] || exit 0
    app_label="${selected%$'\t'*}"
    app_label="${app_label#"${ICO_VOL_UP}  "}"
    app_label="${app_label#"${ICO_VOL_OFF}  "}"
    app_label="${app_label% — *}"

    action="$(
        printf '%s\n' \
            "${ICO_VOL_OFF}  Toggle Mute" \
            "${ICO_PLUS}  +10%" \
            "${ICO_MINUS}  -10%" \
            "${ICO_VOL_UP}  100%" \
            "${ICO_VOL_DOWN}  75%" \
            "${ICO_VOL_DOWN}  50%" \
            "${ICO_VOL_DOWN}  25%" |
            noctalia dmenu -p "Mixer: ${app_label}" || true
    )"
    [[ -n "$action" ]] || exit 0

    case "$action" in
        *"Toggle Mute"*) pactl set-sink-input-mute "$idx" toggle >/dev/null 2>&1 || true ;;
        *"+10%"*)        pactl set-sink-input-volume "$idx" +10% >/dev/null 2>&1 || true ;;
        *"-10%"*)        pactl set-sink-input-volume "$idx" -10% >/dev/null 2>&1 || true ;;
        *"100%"*)        pactl set-sink-input-volume "$idx" 100% >/dev/null 2>&1 || true ;;
        *"75%"*)         pactl set-sink-input-volume "$idx" 75% >/dev/null 2>&1 || true ;;
        *"50%"*)         pactl set-sink-input-volume "$idx" 50% >/dev/null 2>&1 || true ;;
        *"25%"*)         pactl set-sink-input-volume "$idx" 25% >/dev/null 2>&1 || true ;;
        *) exit 0 ;;
    esac

    state="$(stream_status_label "$idx")"
    if [[ "$state" == "Muted" ]]; then
        osd volume-x "${app_label} · Muted"
    elif [[ -n "$state" ]]; then
        osd volume "${app_label} · ${state}"
    else
        osd volume "${app_label} updated"
    fi
}

toggle_focus_bar() {
    local was_visible="${1:-true}"
    noctalia msg bar-toggle >/dev/null 2>&1 || true
    if [[ "$was_visible" == "true" ]]; then
        osd eye-off "Focus Mode: Bar Hidden"
    else
        osd eye "Bar Visible"
    fi
}

look_preset_label() {
    case "$1" in
        editorial) printf 'Editorial Air' ;;
        zen)       printf 'Focus Zen' ;;
        ink)       printf 'Minimal Ink' ;;
        *)         printf 'Liquid Crystal' ;;
    esac
}

load_look_preset() {
    local raw=""
    preset_id="crystal"
    preset_label="Liquid Crystal"
    if [[ -r "$look_preset_file" ]]; then
        IFS= read -r raw < "$look_preset_file" || true
        raw="${raw//[[:space:]]/}"
        case "$raw" in
            crystal)   preset_id="crystal";   preset_label="Liquid Crystal" ;;
            editorial) preset_id="editorial"; preset_label="Editorial Air" ;;
            zen)       preset_id="zen";       preset_label="Focus Zen" ;;
            ink)       preset_id="ink";       preset_label="Minimal Ink" ;;
        esac
    fi
}

switch_look_preset() {
    local cur_id cur_label id label mark menu="" choice target=""
    load_look_preset
    cur_id="$preset_id"
    cur_label="$preset_label"

    local preset_ids=("crystal" "editorial" "zen" "ink")
    for id in "${preset_ids[@]}"; do
        label="$(look_preset_label "$id")"
        mark="   "
        [[ "$cur_id" == "$id" ]] && mark="${ICO_CHECK}  "
        menu+="${mark}${label}"$'\n'
    done

    choice="$(printf '%s' "$menu" | noctalia dmenu -p "Look Preset ($cur_label)" || true)"
    [[ -n "$choice" ]] || exit 0

    case "$choice" in
        *"Liquid Crystal"*) target="crystal" ;;
        *"Editorial Air"*)  target="editorial" ;;
        *"Focus Zen"*)      target="zen" ;;
        *"Minimal Ink"*)    target="ink" ;;
        *) exit 0 ;;
    esac

    hyprctl eval "require(\"config.glass\").set_preset(\"${target}\", true)" >/dev/null 2>&1 || true
}

readonly DEFAULT_DOCK_PINNED=("kitty" "org.kde.dolphin" "firefox" "code-oss" "antigravity")

toggle_dock() {
    local was_enabled="${1:-}"
    if [[ -z "$was_enabled" ]]; then
        was_enabled="$(noctalia msg config-get dock.enabled 2>/dev/null || echo false)"
        was_enabled="${was_enabled//[[:space:]]/}"
    fi
    noctalia msg dock-toggle >/dev/null 2>&1 || true
    if [[ "$was_enabled" == "true" ]]; then
        osd eye-off "Dock: Off"
    else
        osd eye "Dock: On"
    fi
}

dock_pinned_list() {
    local raw
    raw="$(noctalia msg config-get dock.pinned 2>/dev/null || echo "[]")"
    python3 - "$raw" <<'PY'
import sys, tomllib

raw = sys.argv[1].strip()
if not raw:
    sys.exit(0)
try:
    vals = tomllib.loads(f"v = {raw}").get("v", [])
except Exception:
    sys.exit(0)
if isinstance(vals, list):
    for item in vals:
        s = str(item).strip()
        if s:
            print(s)
PY
}

dock_set_pinned() {
    local toml_arr err=""
    toml_arr="$(python3 -c 'import json, sys; print(json.dumps(sys.argv[1:]))' "$@")"
    if ! err="$(noctalia msg config-set dock.pinned "$toml_arr" 2>&1)"; then
        noctalia msg notification-show "Dock" "Failed to update pinned apps: ${err:-config-set error}" >/dev/null 2>&1 || true
        return 1
    fi
    noctalia msg dock-reload >/dev/null 2>&1 || true
    return 0
}

dock_desktop_apps() {
    local mode="$1"
    shift
    python3 - "$mode" "$@" <<'PY'
import os, sys

mode = sys.argv[1]
pinned = sys.argv[2:]
pinned_set = set(pinned)

data_home = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
home = os.path.expanduser("~")
dirs = [
    os.path.join(data_home, "applications"),
    os.path.join(home, ".local/share/flatpak/exports/share/applications"),
    "/usr/local/share/applications",
    "/usr/share/applications",
    "/var/lib/flatpak/exports/share/applications",
]

apps: dict[str, str] = {}
seen_ids: set[str] = set()

for d in dirs:
    if not os.path.isdir(d):
        continue
    try:
        entries = sorted(os.listdir(d))
    except OSError:
        continue
    for fname in entries:
        if not fname.endswith(".desktop"):
            continue
        app_id = fname[:-8]
        if not app_id or app_id in seen_ids:
            continue
        path = os.path.join(d, fname)
        if not os.path.isfile(path):
            continue
        seen_ids.add(app_id)
        in_main = False
        app_type = ""
        name = ""
        no_display = False
        hidden = False
        try:
            with open(path, "r", encoding="utf-8", errors="ignore") as fh:
                for line in fh:
                    s = line.strip()
                    if not s or s.startswith("#"):
                        continue
                    if s.startswith("[") and s.endswith("]"):
                        if in_main:
                            break
                        in_main = (s == "[Desktop Entry]")
                        continue
                    if not in_main or "=" not in s:
                        continue
                    k, v = s.split("=", 1)
                    k = k.strip()
                    v = v.strip()
                    if k == "Type":
                        app_type = v
                    elif k == "Name":
                        name = v
                    elif k == "NoDisplay":
                        no_display = (v.lower() == "true")
                    elif k == "Hidden":
                        hidden = (v.lower() == "true")
        except OSError:
            continue
        if app_type != "Application" or no_display or hidden or not name:
            continue
        apps[app_id] = name

if mode == "resolve":
    for app_id in pinned:
        print(f"{apps.get(app_id, app_id)}\t{app_id}")
elif mode == "available":
    avail = [(name, app_id) for app_id, name in apps.items() if app_id not in pinned_set]
    avail.sort(key=lambda pair: (pair[0].lower(), pair[1].lower()))
    for name, app_id in avail:
        print(f"{name}\t{app_id}")
PY
}

manage_dock() {
    while true; do
        local dock_raw dock_enabled="false" dock_state="off"
        dock_raw="$(noctalia msg config-get dock.enabled 2>/dev/null || echo false)"
        dock_raw="${dock_raw//[[:space:]]/}"
        if [[ "$dock_raw" == "true" ]]; then
            dock_enabled="true"
            dock_state="on"
        fi

        local -a pinned_ids=() pinned_names=()
        local line app_id app_name
        while IFS= read -r line; do
            [[ -n "$line" ]] && pinned_ids+=("$line")
        done < <(dock_pinned_list)

        if (( ${#pinned_ids[@]} )); then
            while IFS=$'\t' read -r app_name app_id; do
                [[ -n "$app_id" ]] && pinned_names+=("${app_name:-$app_id}")
            done < <(dock_desktop_apps resolve "${pinned_ids[@]}")
        fi

        local menu="" i pos choice
        menu+="${ICO_MIRROR}  Toggle Dock [${dock_state}]"$'\n'
        menu+="${ICO_PLUS}  Pin App... — Add installed app to dock"$'\n'
        for i in "${!pinned_ids[@]}"; do
            pos=$((i + 1))
            menu+="  ${pos}. ${pinned_names[$i]:-${pinned_ids[$i]}}  ·  ${pinned_ids[$i]}"$'\t'"${pinned_ids[$i]}"$'\n'
        done
        menu+="${ICO_RESET}  Reset Pinned Apps to Defaults"$'\n'

        choice="$(printf '%s' "$menu" | noctalia dmenu -p "Dock (${#pinned_ids[@]} pinned)" || true)"
        [[ -n "$choice" ]] || return 0

        case "$choice" in
            *"Toggle Dock ["*)
                toggle_dock "$dock_enabled"
                ;;
            *"Pin App..."*)
                local avail_menu="" pin_choice sel_id sel_name
                while IFS=$'\t' read -r app_name app_id; do
                    [[ -n "$app_id" ]] || continue
                    avail_menu+="${ICO_PLUS}  ${app_name}  ·  ${app_id}"$'\t'"${app_id}"$'\n'
                done < <(dock_desktop_apps available ${pinned_ids[@]+"${pinned_ids[@]}"})

                if [[ -z "$avail_menu" ]]; then
                    noctalia msg notification-show "Dock" "No additional apps available to pin" >/dev/null 2>&1 || true
                    continue
                fi

                pin_choice="$(printf '%s' "$avail_menu" | noctalia dmenu -p "Pin App to Dock" || true)"
                [[ -n "$pin_choice" ]] || continue
                [[ "$pin_choice" == *$'\t'* ]] || continue

                sel_id="${pin_choice##*$'\t'}"
                sel_name="${pin_choice%$'\t'*}"
                sel_name="${sel_name#"${ICO_PLUS}  "}"
                sel_name="${sel_name%  ·  *}"
                if [[ -n "$sel_id" ]]; then
                    pinned_ids+=("$sel_id")
                    if dock_set_pinned "${pinned_ids[@]}"; then
                        osd check "Pinned: ${sel_name:-$sel_id}"
                    fi
                fi
                ;;
            *"Reset Pinned Apps to Defaults"*)
                if dock_set_pinned "${DEFAULT_DOCK_PINNED[@]}"; then
                    osd check "Dock: Defaults Restored"
                fi
                ;;
            *$'\t'*)
                local sel_id="${choice##*$'\t'}" idx=-1 count=${#pinned_ids[@]}
                for i in "${!pinned_ids[@]}"; do
                    if [[ "${pinned_ids[$i]}" == "$sel_id" ]]; then
                        idx=$i
                        break
                    fi
                done
                (( idx >= 0 )) || continue

                local item_name="${pinned_names[$idx]:-$sel_id}" act_menu="" action tmp_swap
                if (( idx > 0 )); then
                    act_menu+="${ICO_PREV}  Move Left"$'\n'
                fi
                if (( idx < count - 1 )); then
                    act_menu+="${ICO_NEXT}  Move Right"$'\n'
                fi
                act_menu+="${ICO_MINUS}  Unpin ${item_name}"$'\n'

                action="$(printf '%s' "$act_menu" | noctalia dmenu -p "$item_name" || true)"
                [[ -n "$action" ]] || continue

                case "$action" in
                    *"Move Left"*)
                        if (( idx > 0 )); then
                            tmp_swap="${pinned_ids[$((idx - 1))]}"
                            pinned_ids[$((idx - 1))]="${pinned_ids[$idx]}"
                            pinned_ids[$idx]="$tmp_swap"
                            if dock_set_pinned "${pinned_ids[@]}"; then
                                osd check "Moved: ${item_name}"
                            fi
                        fi
                        ;;
                    *"Move Right"*)
                        if (( idx < count - 1 )); then
                            tmp_swap="${pinned_ids[$((idx + 1))]}"
                            pinned_ids[$((idx + 1))]="${pinned_ids[$idx]}"
                            pinned_ids[$idx]="$tmp_swap"
                            if dock_set_pinned "${pinned_ids[@]}"; then
                                osd check "Moved: ${item_name}"
                            fi
                        fi
                        ;;
                    *"Unpin "*)
                        local -a new_ids=()
                        for i in "${!pinned_ids[@]}"; do
                            if (( i != idx )); then
                                new_ids+=("${pinned_ids[$i]}")
                            fi
                        done
                        if dock_set_pinned ${new_ids[@]+"${new_ids[@]}"}; then
                            osd check "Unpinned: ${item_name}"
                        fi
                        ;;
                esac
                ;;
        esac
    done
}

clear_clipboard() {
    noctalia msg clipboard-clear >/dev/null 2>&1 || true
    osd clipboard-x "Clipboard Cleared"
}

switch_audio_sink() {
    command -v pactl >/dev/null && command -v jq >/dev/null || exit 0
    local default_sink selected sink_name
    default_sink="$(pactl get-default-sink 2>/dev/null || true)"
    selected="$(
        pactl -f json list sinks 2>/dev/null |
            jq -r --arg def "$default_sink" --arg chk "$ICO_CHECK" --arg vol "$ICO_VOL_UP" \
                '.[] | (if .name == $def then $chk else $vol end) + "  " + (.description // .name) + "\t" + .name' |
            noctalia dmenu -p "Audio Output" || true
    )"
    [[ -n "$selected" ]] || exit 0
    sink_name="${selected##*$'\t'}"
    [[ -n "$sink_name" ]] && pactl set-default-sink "$sink_name"
}

switch_audio_source() {
    command -v pactl >/dev/null && command -v jq >/dev/null || exit 0
    local default_source selected source_name
    default_source="$(pactl get-default-source 2>/dev/null || true)"
    selected="$(
        pactl -f json list sources 2>/dev/null |
            jq -r --arg def "$default_source" --arg chk "$ICO_CHECK" --arg mic "$ICO_MIC" \
                '.[] | select((.monitor_source // "") == "" and (.name | endswith(".monitor") | not)) | (if .name == $def then $chk else $mic end) + "  " + (.description // .name) + "\t" + .name' |
            noctalia dmenu -p "Audio Input" || true
    )"
    [[ -n "$selected" ]] || exit 0
    source_name="${selected##*$'\t'}"
    [[ -n "$source_name" ]] && pactl set-default-source "$source_name"
}

reload_and_sync() {
    [[ -x "$config_home/noctalia/hooks/power-profile.sh" ]] && "$config_home/noctalia/hooks/power-profile.sh" >/dev/null 2>&1 || true
    [[ -x "$config_home/noctalia/hooks/sync-glass-colors.sh" ]] && "$config_home/noctalia/hooks/sync-glass-colors.sh" >/dev/null 2>&1 || true
    hyprctl reload >/dev/null 2>&1 || true
    [[ -x "$config_home/noctalia/hooks/sync-status.sh" ]] && "$config_home/noctalia/hooks/sync-status.sh" --force >/dev/null 2>&1 || true
    osd refresh "Desktop Synced"
}

format_keybinds() {
    local raw_json hash cached_hash="" cache_txt cache_sum
    cache_txt="$cache_home/tonal-keybinds.txt"
    cache_sum="$cache_home/tonal-keybinds.sha256"

    raw_json="$(hyprctl binds -j 2>/dev/null || echo "[]")"
    hash="$(printf '%s' "$raw_json" | sha256sum)"
    hash="${hash%% *}"
    [[ -r "$cache_sum" ]] && cached_hash="$(<"$cache_sum")"

    if [[ -n "$hash" && "$hash" == "$cached_hash" && -s "$cache_txt" ]]; then
        printf '%s\n' "$(<"$cache_txt")"
        return 0
    fi

    mkdir -p "$cache_home"
    python3 - <(printf '%s' "$raw_json") > "${cache_txt}.tmp" <<'PY'
import json
import re
import sys

MOD_BITS = [
    (64, "SUPER"),
    (4, "CTRL"),
    (8, "ALT"),
    (1, "SHIFT"),
    (2, "CAPS"),
    (128, "ALTGR"),
]

KEYCODE_NAMES = {
    82: "Numpad -",
    86: "Numpad +",
}

KEY_NAMES = {
    "Return": "Enter",
    "Escape": "Esc",
    "period": ".",
    "slash": "/",
    "Minus": "-",
    "Plus": "+",
    "mouse:272": "Left Drag",
    "mouse:273": "Right Drag",
    "mouse:274": "Middle Click",
    "mouse_up": "Scroll Up",
    "mouse_down": "Scroll Down",
    "XF86AudioRaiseVolume": "Volume Up",
    "XF86AudioLowerVolume": "Volume Down",
    "XF86AudioMute": "Mute",
    "XF86AudioMicMute": "Mic Mute",
    "XF86AudioPlay": "Media Play",
    "XF86AudioPause": "Media Pause",
    "XF86AudioNext": "Media Next",
    "XF86AudioPrev": "Media Prev",
    "XF86MonBrightnessUp": "Brightness Up",
    "XF86MonBrightnessDown": "Brightness Down",
    "XF86Calculator": "Calculator Key",
}

CATEGORIES = [
    "Window",
    "Resize",
    "Workspace",
    "PiP",
    "Launch",
    "Shell",
    "Capture",
    "Toggle",
    "Audio",
    "Media",
    "Display",
    "Zoom",
    "Session",
]
CAT_RANK = {cat: idx for idx, cat in enumerate(CATEGORIES)}
DIGIT_ORDER = "1234567890"


def format_mods(modmask: int) -> list[str]:
    return [name for bit, name in MOD_BITS if modmask & bit]


def format_key(raw_key: str, keycode: int) -> str:
    if not raw_key and keycode:
        return KEYCODE_NAMES.get(keycode, f"Key {keycode}")
    return KEY_NAMES.get(raw_key, raw_key)


def describe_bind(b: dict) -> str:
    desc = (b.get("description") or "").strip()
    if desc:
        return desc
    disp = (b.get("dispatcher") or "").strip()
    m = re.match(r"^HL\.Dispatcher\(([^)]+)\)$", disp)
    if m:
        disp = m.group(1)
    arg = (b.get("arg") or "").strip()
    return f"[Other] {disp} {arg}".strip()


def collapse_digits(digits: set[str]) -> str:
    if len(digits) == 10:
        return "1..0"
    ordered = sorted(digits, key=lambda d: DIGIT_ORDER.index(d))
    indices = [DIGIT_ORDER.index(d) for d in ordered]
    if indices == list(range(indices[0], indices[0] + len(indices))):
        return f"{ordered[0]}..{ordered[-1]}"
    return ",".join(ordered)


def split_category(desc: str) -> tuple[str, str]:
    m = re.match(r"^\[([^\]]+)\]\s*(.*)$", desc)
    if not m:
        return ("Other", desc)
    return (m.group(1), m.group(2))


def category_rank(cat: str) -> int:
    return CAT_RANK.get(cat, len(CATEGORIES))


with open(sys.argv[1], "r", encoding="utf-8") as fh:
    binds = json.loads(fh.read() or "[]")

digit_groups: dict[tuple[str, int, str], set[str]] = {}
for b in binds:
    raw_key = b.get("key") or ""
    keycode = b.get("keycode") or 0
    if keycode == 0 and len(raw_key) == 1 and raw_key.isdigit():
        group_key = (b.get("submap") or "", b.get("modmask") or 0, describe_bind(b))
        digit_groups.setdefault(group_key, set()).add(raw_key)

emitted_groups: set[tuple[str, int, str]] = set()
entries: list[tuple[int, int, str]] = []

for idx, b in enumerate(binds):
    submap = b.get("submap") or ""
    modmask = b.get("modmask") or 0
    raw_key = b.get("key") or ""
    keycode = b.get("keycode") or 0
    desc = describe_bind(b)
    cat, label = split_category(desc)

    if keycode == 0 and len(raw_key) == 1 and raw_key.isdigit():
        group_key = (submap, modmask, desc)
        digits = digit_groups.get(group_key, set())
        if len(digits) >= 2:
            if group_key in emitted_groups:
                continue
            emitted_groups.add(group_key)
            key_label = collapse_digits(digits)
        else:
            key_label = format_key(raw_key, keycode)
    else:
        key_label = format_key(raw_key, keycode)

    parts = format_mods(modmask) + [key_label]
    combo = " + ".join(p for p in parts if p)
    if submap:
        combo = f"({submap}) {combo}"

    entries.append((category_rank(cat), idx, f"[{cat}] {label}  ·  {combo}"))

entries.sort(key=lambda item: (item[0], item[1]))
print("\n".join(line for _, _, line in entries))
PY

    mv -f "${cache_txt}.tmp" "$cache_txt"
    printf '%s\n' "$hash" > "${cache_sum}.tmp" && mv -f "${cache_sum}.tmp" "$cache_sum"
    printf '%s\n' "$(<"$cache_txt")"
}

show_keybinds() {
    format_keybinds | noctalia dmenu -p "Keybinds" >/dev/null || true
}

case "${1:-}" in
    --keybinds)
        show_keybinds
        exit 0
        ;;
    --print-keybinds)
        format_keybinds
        exit 0
        ;;
    --toggle-caffeine)
        toggle_caffeine
        exit 0
        ;;
    --toggle-dnd)
        toggle_dnd
        exit 0
        ;;
    --cycle-preset)
        hyprctl eval 'require("config.glass").cycle_preset()' >/dev/null 2>&1 || true
        exit 0
        ;;
    --toggle-dock)
        toggle_dock
        exit 0
        ;;
    --dock-pins)
        manage_dock
        exit 0
        ;;
esac

tmp_dir="$(mktemp -d "${runtime_dir}/quick-hub.XXXXXX")"
trap 'rm -rf "$tmp_dir"' EXIT

cached_status_file="$runtime_dir/tonal-status-payload"
power_profile=""
edp_hz=""
gamemode_status=""
dnd_status=""
caffeine_status=""
eco_status=""

if [[ -r "$cached_status_file" ]]; then
    IFS=',' read -r -a cached_pairs < "$cached_status_file" || true
    if (( ${#cached_pairs[@]} )); then
        for pair in "${cached_pairs[@]}"; do
            case "$pair" in
                power=*)    power_profile="${pair#power=}" ;;
                lowhz=1)    edp_hz="48Hz" ;;
                lowhz=0)    edp_hz="60Hz" ;;
                gaming=1)   gamemode_status="on" ;;
                gaming=0)   gamemode_status="off" ;;
                dnd=1)      dnd_status="on" ;;
                dnd=0)      dnd_status="off" ;;
                caffeine=1) caffeine_status="on" ;;
                caffeine=0) caffeine_status="off" ;;
                eco=1)      eco_status="on" ;;
                eco=0)      eco_status="off" ;;
            esac
        done
    fi
fi

# Only fall back to live probes for fields missing from the cached payload.
[[ -z "$power_profile" ]] && (powerprofilesctl get 2>/dev/null || echo unknown) > "$tmp_dir/power" &
[[ -z "$edp_hz" ]] && edp_refresh_label > "$tmp_dir/edp_hz" &
[[ -z "$dnd_status" ]] && (noctalia msg notification-dnd-status 2>/dev/null || echo off) > "$tmp_dir/dnd" &

# Uncached live fields probed in parallel.
(noctalia msg theme-mode-get 2>/dev/null || echo dark) > "$tmp_dir/theme" &
(noctalia msg wifi-status 2>/dev/null || echo unknown) > "$tmp_dir/wifi" &
(noctalia msg bluetooth-status 2>/dev/null || echo unknown) > "$tmp_dir/bt" &
(noctalia msg config-get nightlight.force 2>/dev/null || echo false) > "$tmp_dir/nightlight" &
(noctalia msg color-scheme-get 2>/dev/null || echo "wallpaper m3-tonal-spot") > "$tmp_dir/scheme" &
(noctalia msg status 2>/dev/null || echo '{"barVisible":true}') > "$tmp_dir/status" &
(noctalia msg config-get dock.enabled 2>/dev/null || echo false) > "$tmp_dir/dock" &
wait

[[ -z "$power_profile" && -r "$tmp_dir/power" ]] && power_profile="$(<"$tmp_dir/power")"
[[ -z "$edp_hz" && -r "$tmp_dir/edp_hz" ]] && edp_hz="$(<"$tmp_dir/edp_hz")"
if [[ -z "$dnd_status" && -r "$tmp_dir/dnd" ]]; then
    dnd_status="$(<"$tmp_dir/dnd")"
    dnd_status="${dnd_status//[[:space:]]/}"
fi

bat_info="$(battery_summary)"
theme_mode="$(<"$tmp_dir/theme")"; theme_mode="${theme_mode//[[:space:]]/}"
wifi_status="$(<"$tmp_dir/wifi")"; wifi_status="${wifi_status//[[:space:]]/}"
bt_status="$(<"$tmp_dir/bt")"; bt_status="${bt_status//[[:space:]]/}"
nightlight_raw="$(<"$tmp_dir/nightlight")"; nightlight_raw="${nightlight_raw//[[:space:]]/}"
scheme_raw="$(<"$tmp_dir/scheme")"
status_raw="$(<"$tmp_dir/status")"
dock_raw="$(<"$tmp_dir/dock")"; dock_raw="${dock_raw//[[:space:]]/}"

dock_enabled="false"
dock_status="off"
if [[ "$dock_raw" == "true" ]]; then
    dock_enabled="true"
    dock_status="on"
fi

load_look_preset

bar_visible="true"
focus_status="off"
focus_icon="$ICO_EYE"
if [[ "$status_raw" == *'"barVisible": false'* || "$status_raw" == *'"barVisible":false'* ]]; then
    bar_visible="false"
    focus_status="on"
    focus_icon="$ICO_EYE_OFF"
fi

nightlight_status="off"
[[ "$nightlight_raw" == "true" ]] && nightlight_status="on"

if [[ -z "$caffeine_status" ]]; then
    [[ -f "$caffeine_file" ]] && caffeine_status="on" || caffeine_status="off"
fi
if [[ -z "$gamemode_status" ]]; then
    [[ -f "$gamemode_file" ]] && gamemode_status="on" || gamemode_status="off"
fi
if [[ -z "$eco_status" ]]; then
    [[ -f "$eco_file" ]] && eco_status="on" || eco_status="off"
fi

scheme_name="${scheme_raw#* }"
[[ -n "$scheme_name" ]] || scheme_name="m3-tonal-spot"

if [[ -f "$glass_disabled_file" ]]; then
    glass_status="off"
elif [[ "$gamemode_status" == "on" || "$eco_status" == "on" ]]; then
    glass_status="paused"
else
    glass_status="on"
fi

choice="$(
    printf '%s\n' \
        "${ICO_POWER}  [Power] Power Profile [$power_profile · $bat_info] — Cycle" \
        "${ICO_HZ}  [Display] Refresh Rate eDP-1 [$edp_hz] — Toggle 60/48Hz" \
        "${ICO_MONITOR}  [Display] Monitor Layout — Switch Display Mode" \
        "${ICO_MOON}  [Display] Night Light [$nightlight_status] — Toggle" \
        "${ICO_TEMP}  [Display] Night Light Warmth — 3500K / 4000K / 4800K / Reset" \
        "${ICO_ECO}  [Mode] Eco Mode [$eco_status] — Toggle (48Hz + Low GPU)" \
        "${focus_icon}  [Mode] Focus Mode [$focus_status] — Toggle Top Bar" \
        "${ICO_MIRROR}  [Mode] Dock [$dock_status] — Toggle / Pin & Reorder Apps" \
        "${ICO_GAME}  [Mode] Gaming Mode [$gamemode_status] — Toggle" \
        "${ICO_GLASS}  [Mode] Liquid Glass [$glass_status] — Toggle" \
        "${ICO_DND}  [Mode] Do Not Disturb [$dnd_status] — Toggle" \
        "${ICO_CAFFEINE}  [Mode] Caffeine [$caffeine_status] — Toggle" \
        "${ICO_TIMER}  [Focus] Focus Timer — 25m / 5m / 15m / Pause / Reset" \
        "${ICO_OCR}  [Capture] Screen OCR — Extract Text to Clipboard" \
        "${ICO_THEME}  [Theme] Theme Mode [$theme_mode] — Toggle Dark/Light" \
        "${ICO_GLASS}  [Theme] Look Preset [$preset_label] — Switch Preset" \
        "${ICO_PALETTE}  [Theme] Color Scheme [$scheme_name] — Switch Palette" \
        "${ICO_WALL}  [Theme] Wallpaper — Next / Random / Picker" \
        "${ICO_WIFI}  [Network] Wi-Fi [$wifi_status] — Toggle" \
        "${ICO_BT}  [Network] Bluetooth [$bt_status] — Toggle" \
        "${ICO_BT_DEV}  [Network] Bluetooth Devices — Connect / Disconnect" \
        "${ICO_MIXER}  [Audio] App Volume Mixer — Mute / Adjust App Streams" \
        "${ICO_VOL_UP}  [Audio] Audio Output — Switch Sink" \
        "${ICO_MIC}  [Audio] Audio Input (Mic) — Switch Source" \
        "${ICO_TRASH}  [System] Clear Clipboard — Wipe History" \
        "${ICO_SYNC}  [System] Reload & Sync Desktop — Re-apply Hooks & Hyprland" \
        "${ICO_KEYS}  [System] Keybind Cheatsheet — Browse Shortcuts" |
        noctalia dmenu -p "Quick Hub" || true
)"

[[ -n "$choice" ]] || exit 0

case "$choice" in
    *"[Power]"*"Power Profile "*)       noctalia msg power-cycle && sync_status ;;
    *"[Display]"*"Refresh Rate "*)      toggle_refresh_rate ;;
    *"[Display]"*"Monitor Layout "*)    switch_monitor_layout ;;
    *"[Display]"*"Night Light ["*)      noctalia msg nightlight-force-toggle ;;
    *"[Display]"*"Night Light Warmth"*) switch_nightlight_warmth ;;
    *"[Mode]"*"Eco Mode "*)             hyprctl eval 'require("config.ecomode").toggle()' >/dev/null ;;
    *"[Mode]"*"Focus Mode "*)           toggle_focus_bar "$bar_visible" ;;
    *"[Mode]"*"Dock ["*)                manage_dock ;;
    *"[Mode]"*"Gaming Mode "*)          hyprctl eval 'require("config.gamemode").toggle()' >/dev/null ;;
    *"[Mode]"*"Liquid Glass "*)         hyprctl eval 'require("config.glass").toggle()' >/dev/null ;;
    *"[Mode]"*"Do Not Disturb "*)       toggle_dnd ;;
    *"[Mode]"*"Caffeine "*)             toggle_caffeine ;;
    *"[Focus]"*"Focus Timer "*)         focus_timer_menu ;;
    *"[Capture]"*"Screen OCR "*)        run_screen_ocr ;;
    *"[Theme]"*"Theme Mode "*)          noctalia msg theme-mode-toggle ;;
    *"[Theme]"*"Look Preset "*)         switch_look_preset ;;
    *"[Theme]"*"Color Scheme "*)        switch_color_scheme ;;
    *"[Theme]"*"Wallpaper "*)           switch_wallpaper ;;
    *"[Network]"*"Wi-Fi "*)             noctalia msg wifi-toggle ;;
    *"[Network]"*"Bluetooth ["*)        noctalia msg bluetooth-toggle ;;
    *"[Network]"*"Bluetooth Devices "*) switch_bluetooth_device ;;
    *"[Audio]"*"App Volume Mixer "*)    app_volume_mixer ;;
    *"[Audio]"*"Audio Output "*)        switch_audio_sink ;;
    *"[Audio]"*"Audio Input "*)         switch_audio_source ;;
    *"[System]"*"Clear Clipboard "*)    clear_clipboard ;;
    *"[System]"*"Reload & Sync "*)      reload_and_sync ;;
    *"[System]"*"Keybind Cheatsheet "*) show_keybinds ;;
esac
