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

read_all() {
    REPLY=""
    if [[ -r "$1" ]]; then
        IFS= read -r -d '' REPLY < "$1" || true
    fi
    return 0
}

read_trimmed() {
    read_all "$1"
    REPLY="${REPLY//[[:space:]]/}"
}

get_power_profile() {
    local out=""
    REPLY=""
    if command -v busctl >/dev/null 2>&1; then
        out="$(busctl get-property org.freedesktop.UPower.PowerProfiles /org/freedesktop/UPower/PowerProfiles org.freedesktop.UPower.PowerProfiles ActiveProfile 2>/dev/null || true)"
        if [[ "$out" =~ ^s[[:space:]]+\"([^\"]+)\" ]]; then
            REPLY="${BASH_REMATCH[1]}"
            return 0
        fi
        out="$(busctl get-property net.hadess.PowerProfiles /net/hadess/PowerProfiles net.hadess.PowerProfiles ActiveProfile 2>/dev/null || true)"
        if [[ "$out" =~ ^s[[:space:]]+\"([^\"]+)\" ]]; then
            REPLY="${BASH_REMATCH[1]}"
            return 0
        fi
    fi
    if command -v powerprofilesctl >/dev/null 2>&1; then
        out="$(powerprofilesctl get 2>/dev/null || true)"
        out="${out//[[:space:]]/}"
        [[ -n "$out" ]] && REPLY="$out"
    fi
    return 0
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
    REPLY="AC"
    for bat in /sys/class/power_supply/BAT*; do
        [[ -d "$bat" ]] || continue
        cap=""; status=""; power_now=""; w_str=""; tag=""
        [[ -r "$bat/capacity" ]] && { IFS= read -r cap < "$bat/capacity" || true; }
        [[ -r "$bat/status" ]] && { IFS= read -r status < "$bat/status" || true; }
        if [[ -r "$bat/power_now" ]]; then
            IFS= read -r power_now < "$bat/power_now" || true
            if [[ "$power_now" =~ ^[0-9]+$ ]] && (( power_now > 0 )); then
                w_str=" $(( power_now / 1000000 )).$(( (power_now % 1000000) / 100000 ))W"
            fi
        fi
        case "$status" in
            Charging) tag=" +" ;;
            Full) tag=" =" ;;
        esac
        if [[ -n "$cap" ]]; then
            REPLY="${cap}%${tag}${w_str}"
            return 0
        fi
    done
}

edp_refresh_label() {
    local hz=""
    hz="$(hyprctl monitors -j 2>/dev/null | jq -r 'first(.[] | select(.name == "eDP-1") | (.refreshRate | round | tostring) + "Hz") // empty' 2>/dev/null || true)"
    printf '%s\n' "${hz:-off}"
}

toggle_refresh_rate() {
    command -v jq >/dev/null || exit 0
    local info is_low scale target label
    info="$(hyprctl monitors -j 2>/dev/null | jq -r 'first(.[] | select(.name == "eDP-1") | "\(if .refreshRate < 54 then 1 else 0 end) \(.scale)") // empty' 2>/dev/null || true)"
    [[ -n "$info" ]] || {
        noctalia msg notification-show "Display" "eDP-1 is not active" >/dev/null 2>&1 || true
        exit 0
    }
    is_low="${info%% *}"
    scale="${info#* }"
    scale="${scale:-1.5}"
    if [[ "$is_low" == "1" ]]; then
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
    local edp="" ext="" parsed="" menu="" choice=""
    parsed="$(hyprctl monitors all -j 2>/dev/null | jq -r '([.[] | select(.name | startswith("eDP")) | .name][0] // "eDP-1"), ([.[] | select(.name | startswith("eDP") | not) | .name][0] // "")' 2>/dev/null || true)"
    {
        IFS= read -r edp || true
        IFS= read -r ext || true
    } <<< "$parsed"
    [[ -n "$edp" ]] || edp="eDP-1"

    if [[ -n "$ext" ]]; then
        printf -v menu '%s\n%s\n%s\n%s\n%s' \
            "${ICO_MONITOR}  Laptop Only ($edp)" \
            "${ICO_MONITOR}  External Only ($ext)" \
            "${ICO_EXTEND}  Extend — External Right ($ext)" \
            "${ICO_MIRROR}  Mirror — $ext Mirrors $edp" \
            "${ICO_SYNC}  Auto / Reset Monitors"
    else
        printf -v menu '%s\n%s' \
            "${ICO_MONITOR}  Laptop Only ($edp)" \
            "${ICO_SYNC}  Auto / Reset Monitors"
    fi

    choice="$(printf '%s\n' "$menu" | noctalia dmenu -p "Monitor Layout" || true)"
    [[ -n "$choice" ]] || exit 0

    case "$choice" in
        *"Laptop Only "*)
            if [[ -n "$ext" ]]; then
                hyprctl --batch "keyword monitor ${edp},preferred,auto,auto ; keyword monitor ${ext},disable" >/dev/null 2>&1 || true
            else
                hyprctl keyword monitor "${edp},preferred,auto,auto" >/dev/null 2>&1 || true
            fi
            ;;
        *"External Only "*)
            hyprctl --batch "keyword monitor ${ext},preferred,auto,auto ; keyword monitor ${edp},disable" >/dev/null 2>&1 || true
            ;;
        *"Extend "*)
            hyprctl --batch "keyword monitor ${edp},preferred,0x0,auto ; keyword monitor ${ext},preferred,auto-right,auto" >/dev/null 2>&1 || true
            ;;
        *"Mirror "*)
            hyprctl --batch "keyword monitor ${edp},preferred,0x0,auto ; keyword monitor ${ext},preferred,auto,auto,mirror,${edp}" >/dev/null 2>&1 || true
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
        first(.[] | select(.index == $i) |
        ([.volume[]? | .value_percent // "0%" | rtrimstr("%") | tonumber] |
            if length > 0 then (add / length | round) else 0 end) as $pct |
        if .mute then "Muted" else "\($pct)%" end) // empty
    ' 2>/dev/null || true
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
        editorial) REPLY='Editorial Air' ;;
        zen)       REPLY='Focus Zen' ;;
        ink)       REPLY='Minimal Ink' ;;
        *)         REPLY='Liquid Crystal' ;;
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
        look_preset_label "$id"
        label="$REPLY"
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
    local raw="" s="" inner="" rest="" item="" ok=1
    local -a items=()
    local re_sq="^'([^']*)'[[:space:]]*(,[[:space:]]*(.*)|)$"
    local re_dq='^"([^"]*)"[[:space:]]*(,[[:space:]]*(.*)|)$'
    raw="$(noctalia msg config-get dock.pinned 2>/dev/null || echo "[]")"
    s="${raw#"${raw%%[![:space:]]*}"}"
    s="${s%"${s##*[![:space:]]}"}"
    [[ -n "$s" ]] || return 0

    if [[ "$s" == \[*\] ]]; then
        inner="${s:1:${#s}-2}"
        if [[ "$inner" != *\\* && "$inner" != *$'\n'* ]]; then
            rest="${inner#"${inner%%[![:space:]]*}"}"
            rest="${rest%"${rest##*[![:space:]]}"}"
            while [[ -n "$rest" ]]; do
                rest="${rest#"${rest%%[![:space:]]*}"}"
                [[ -z "$rest" ]] && break
                if [[ "$rest" =~ $re_sq ]]; then
                    item="${BASH_REMATCH[1]}"
                    rest="${BASH_REMATCH[3]}"
                elif [[ "$rest" =~ $re_dq ]]; then
                    item="${BASH_REMATCH[1]}"
                    rest="${BASH_REMATCH[3]}"
                else
                    ok=0
                    break
                fi
                item="${item#"${item%%[![:space:]]*}"}"
                item="${item%"${item##*[![:space:]]}"}"
                [[ -n "$item" ]] && items+=("$item")
            done
            if (( ok == 1 )); then
                (( ${#items[@]} )) && printf '%s\n' "${items[@]}"
                return 0
            fi
        fi
    fi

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
    local toml_arr="[" err="" arg="" first=1 simple=1
    for arg in "$@"; do
        if [[ "$arg" == *[[:cntrl:]]* ]]; then
            simple=0
            break
        fi
        arg="${arg//\\/\\\\}"
        arg="${arg//\"/\\\"}"
        if (( first == 1 )); then
            first=0
            toml_arr+="\"${arg}\""
        else
            toml_arr+=", \"${arg}\""
        fi
    done
    toml_arr+="]"
    if (( simple == 0 )); then
        toml_arr="$(python3 -c 'import json, sys; print(json.dumps(sys.argv[1:]))' "$@")"
    fi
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

def read_desktop_name(path: str) -> str:
    in_main = False
    app_type = ""
    name = ""
    no_display = False
    hidden = False
    try:
        with open(path, "r", encoding="utf-8", errors="ignore") as fh:
            for line in fh:
                s = line.strip()
                if not s or s[0] == "#":
                    continue
                if s[0] == "[" and s[-1] == "]":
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
        return ""
    if app_type != "Application" or no_display or hidden or not name:
        return ""
    return name

if mode == "resolve":
    for app_id in pinned:
        resolved = ""
        for d in dirs:
            path = os.path.join(d, app_id + ".desktop")
            if os.path.isfile(path):
                resolved = read_desktop_name(path)
                break
        print(f"{resolved or app_id}\t{app_id}")
    sys.exit(0)

apps: dict[str, str] = {}
seen_ids: set[str] = set()

for d in dirs:
    try:
        it = os.scandir(d)
    except OSError:
        continue
    with it:
        entries = sorted(e.name for e in it if e.name.endswith(".desktop"))
    for fname in entries:
        app_id = fname[:-8]
        if not app_id or app_id in seen_ids:
            continue
        path = os.path.join(d, fname)
        if not os.path.isfile(path):
            continue
        seen_ids.add(app_id)
        if app_id in pinned_set:
            continue
        name = read_desktop_name(path)
        if name:
            apps[app_id] = name

if mode == "available":
    avail = [(name, app_id) for app_id, name in apps.items()]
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
        read_all "$cache_txt"
        printf '%s' "$REPLY"
        return 0
    fi

    mkdir -p "$cache_home"
    python3 -c '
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


binds = json.loads(sys.stdin.read().strip() or "[]")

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
' <<< "$raw_json" > "${cache_txt}.tmp"

    mv -f "${cache_txt}.tmp" "$cache_txt"
    printf '%s\n' "$hash" > "${cache_sum}.tmp" && mv -f "${cache_sum}.tmp" "$cache_sum"
    read_all "$cache_txt"
    printf '%s' "$REPLY"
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
if [[ -z "$power_profile" ]]; then
    { get_power_profile; printf '%s' "${REPLY:-unknown}" > "$tmp_dir/power"; } &
fi
if [[ -z "$edp_hz" ]]; then
    edp_refresh_label > "$tmp_dir/edp_hz" &
fi
if [[ -z "$dnd_status" ]]; then
    noctalia msg notification-dnd-status > "$tmp_dir/dnd" 2>/dev/null &
fi

# Uncached live fields probed in parallel without extra subshell wrappers.
noctalia msg theme-mode-get > "$tmp_dir/theme" 2>/dev/null &
noctalia msg wifi-status > "$tmp_dir/wifi" 2>/dev/null &
noctalia msg bluetooth-status > "$tmp_dir/bt" 2>/dev/null &
noctalia msg config-get nightlight.force > "$tmp_dir/nightlight" 2>/dev/null &
noctalia msg color-scheme-get > "$tmp_dir/scheme" 2>/dev/null &
noctalia msg status > "$tmp_dir/status" 2>/dev/null &
noctalia msg config-get dock.enabled > "$tmp_dir/dock" 2>/dev/null &
wait

if [[ -z "$power_profile" ]]; then
    read_trimmed "$tmp_dir/power"
    power_profile="${REPLY:-unknown}"
fi
if [[ -z "$edp_hz" ]]; then
    read_trimmed "$tmp_dir/edp_hz"
    edp_hz="${REPLY:-off}"
fi
if [[ -z "$dnd_status" ]]; then
    read_trimmed "$tmp_dir/dnd"
    dnd_status="${REPLY:-off}"
fi

battery_summary
bat_info="$REPLY"
read_trimmed "$tmp_dir/theme";      theme_mode="${REPLY:-dark}"
read_trimmed "$tmp_dir/wifi";       wifi_status="${REPLY:-unknown}"
read_trimmed "$tmp_dir/bt";         bt_status="${REPLY:-unknown}"
read_trimmed "$tmp_dir/nightlight"; nightlight_raw="${REPLY:-false}"
read_all "$tmp_dir/scheme";         scheme_raw="${REPLY%$'\n'}"; scheme_raw="${scheme_raw:-wallpaper m3-tonal-spot}"
read_all "$tmp_dir/status";         status_raw="${REPLY:-{\"barVisible\":true\}}"
read_trimmed "$tmp_dir/dock";       dock_raw="${REPLY:-false}"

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
