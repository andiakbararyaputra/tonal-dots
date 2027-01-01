#!/usr/bin/env bash
# Zero-daemon Quick Hub powered by Noctalia's built-in dmenu launcher.
set -euo pipefail

runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
cache_home="${XDG_CACHE_HOME:-$HOME/.cache}"
state_home="${XDG_STATE_HOME:-$HOME/.local/state}"
look_preset_file="$state_home/noctalia/look-preset"
presets_file="$state_home/noctalia/workspace-presets.json"
desktop_cache_file="$cache_home/tonal-desktop-apps.tsv"
desktop_cache_key_file="$cache_home/tonal-desktop-apps.key"
caffeine_file="$runtime_dir/tonal-caffeine-active"
eco_file="$runtime_dir/tonal-eco-active"
gamemode_file="$runtime_dir/tonal-gamemode-active"
glass_disabled_file="$runtime_dir/tonal-glass-disabled"
xwayland_disabled_file="$runtime_dir/tonal-xwayland-disabled"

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
readonly ICO_LAYOUT=$'\uf009'
readonly ICO_EDIT=$'\uf040'
readonly ICO_SAVE=$'\uf0c7'

declare -a cleanup_paths=()
cleanup_all() {
    local p
    for p in ${cleanup_paths[@]+"${cleanup_paths[@]}"}; do
        [[ -n "$p" ]] && rm -rf "$p"
    done
}
trap cleanup_all EXIT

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
    hz="$(hyprctl monitors -j 2>/dev/null | jq -r '(first(.[] | select(.name == "eDP-1")) // first(.[] | select(.name | startswith("eDP")))) | if . then (.refreshRate | round | tostring) + "Hz" else empty end' 2>/dev/null || true)"
    printf '%s\n' "${hz:-off}"
}

toggle_refresh_rate() {
    command -v jq >/dev/null || exit 0
    local info mon_name target label pos_x pos_y scale
    info="$(
        hyprctl monitors -j 2>/dev/null | jq -r '
            (first(.[] | select(.name == "eDP-1")) // first(.[] | select(.name | startswith("eDP")))) as $m |
            if $m == null then
                empty
            else
                ($m.width // 1920) as $w |
                ($m.height // 1080) as $h |
                ($m.x // 0) as $x |
                ($m.y // 0) as $y |
                ($m.scale // 1.5) as $scale |
                ($m.refreshRate // 60.02) as $cur |
                [
                    ($m.availableModes // [])[] |
                    capture("^(?<mw>[0-9]+)x(?<mh>[0-9]+)@(?<hz>[0-9]+(?:\\.[0-9]+)?)Hz$") |
                    { w: (.mw | tonumber), h: (.mh | tonumber), hz: (.hz | tonumber), mode: "\(.mw)x\(.mh)@\(.hz)" }
                ] as $all |
                ([ $all[] | select(.w == $w and .h == $h) ] | if length > 0 then . else $all end) as $same |
                ($same | unique_by(.hz) | sort_by(.hz)) as $sorted |
                (if ($sorted | length) >= 2 then
                    ($sorted | first) as $low |
                    ($sorted | last) as $high |
                    (($low.hz + $high.hz) / 2) as $mid |
                    if $cur <= $mid then
                        { mode: $high.mode, label: "\($high.hz | round)Hz" }
                    else
                        { mode: $low.mode, label: "\($low.hz | round)Hz (Battery Saver)" }
                    end
                else
                    (if $w > 0 and $h > 0 then "\($w)x\($h)" else "1920x1080" end) as $res |
                    if $cur < 54 then
                        { mode: "\($res)@60.02", label: "60Hz" }
                    else
                        { mode: "\($res)@48.03", label: "48Hz (Battery Saver)" }
                    end
                end) as $pick |
                "\($m.name)\t\($pick.mode)\t\($x)\t\($y)\t\($scale)\t\($pick.label)"
            end
        ' 2>/dev/null || true
    )"
    [[ -n "$info" ]] || {
        noctalia msg notification-show "Display" "eDP-1 is not active" >/dev/null 2>&1 || true
        exit 0
    }
    IFS=$'\t' read -r mon_name target pos_x pos_y scale label <<< "$info"
    mon_name="${mon_name:-eDP-1}"
    pos_x="${pos_x:-0}"
    pos_y="${pos_y:-0}"
    scale="${scale:-1.5}"
    hyprctl keyword monitor "${mon_name},${target},${pos_x}x${pos_y},${scale}" >/dev/null 2>&1
    sync_status
    osd device-desktop "${mon_name} · ${label}"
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

read_rfkill_status() {
    local dev t soft hard
    local wlan_seen=0 wlan_on=0 bt_seen=0 bt_on=0
    rfkill_wifi=""
    rfkill_bt=""
    for dev in /sys/class/rfkill/rfkill*; do
        [[ -r "$dev/type" ]] || continue
        IFS= read -r t < "$dev/type" || continue
        soft=0; hard=0
        [[ -r "$dev/soft" ]] && { IFS= read -r soft < "$dev/soft" || true; }
        [[ -r "$dev/hard" ]] && { IFS= read -r hard < "$dev/hard" || true; }
        case "$t" in
            wlan)
                wlan_seen=1
                [[ "$soft" == "0" && "$hard" == "0" ]] && wlan_on=1
                ;;
            bluetooth)
                bt_seen=1
                [[ "$soft" == "0" && "$hard" == "0" ]] && bt_on=1
                ;;
        esac
    done
    if (( wlan_seen == 1 )); then
        (( wlan_on == 1 )) && rfkill_wifi="on" || rfkill_wifi="off"
    fi
    if (( bt_seen == 1 )); then
        (( bt_on == 1 )) && rfkill_bt="on" || rfkill_bt="off"
    fi
}

parse_noctalia_toml_file() {
    local file="$1" line="" section="" val=""
    local -a _lines=()
    [[ -r "$file" ]] || return 0
    mapfile -t _lines < "$file"
    for line in "${_lines[@]}"; do
        [[ -z "$line" ]] && continue
        # Fast-skip lines outside target sections without regex or trim overhead.
        case "$line" in
            '['*']'*)
                section="${line#\[}"
                section="${section%%\]*}"
                continue
                ;;
            *'['*']'*)
                line="${line#"${line%%[![:space:]]*}"}"
                if [[ "${line:0:1}" == "[" ]]; then
                    section="${line#\[}"
                    section="${section%%\]*}"
                    continue
                fi
                ;;
        esac
        case "$section" in
            dock)
                case "$line" in
                    enabled*=*)
                        val="${line#*=}"
                        val="${val//[[:space:]]/}"
                        [[ "$val" == "true" || "$val" == "false" ]] && fast_dock_raw="$val"
                        ;;
                    pinned*=*)
                        val="${line#*=}"
                        val="${val#"${val%%[![:space:]]*}"}"
                        val="${val%"${val##*[![:space:]]}"}"
                        [[ "$val" == \[*\] ]] && fast_dock_pinned="$val"
                        ;;
                esac
                ;;
            nightlight)
                case "$line" in
                    force*=*)
                        val="${line#*=}"
                        val="${val//[[:space:]]/}"
                        [[ "$val" == "true" || "$val" == "false" ]] && fast_nightlight_force="$val"
                        ;;
                esac
                ;;
            theme)
                case "$line" in
                    mode*=*\"*\"*)
                        val="${line#*\"}"
                        fast_theme_mode="${val%%\"*}"
                        ;;
                    source*=*\"*\"*)
                        val="${line#*\"}"
                        fast_theme_src="${val%%\"*}"
                        ;;
                    wallpaper_scheme*=*\"*\"*)
                        val="${line#*\"}"
                        fast_theme_wp="${val%%\"*}"
                        ;;
                    builtin*=*\"*\"*)
                        val="${line#*\"}"
                        fast_theme_builtin="${val%%\"*}"
                        ;;
                    community_palette*=*\"*\"*)
                        val="${line#*\"}"
                        fast_theme_community="${val%%\"*}"
                        ;;
                    custom_scheme*=*\"*\"*)
                        val="${line#*\"}"
                        fast_theme_custom="${val%%\"*}"
                        ;;
                esac
                ;;
        esac
    done
}

read_noctalia_settings_fast() {
    fast_dock_raw=""
    fast_dock_pinned=""
    fast_nightlight_force="false"
    fast_theme_mode=""
    fast_theme_src=""
    fast_theme_wp=""
    fast_theme_builtin=""
    fast_theme_community=""
    fast_theme_custom=""
    fast_scheme_raw=""

    parse_noctalia_toml_file "$config_home/noctalia/config.toml"
    parse_noctalia_toml_file "$state_home/noctalia/settings.toml"

    case "$fast_theme_src" in
        wallpaper) [[ -n "$fast_theme_wp" ]]        && fast_scheme_raw="wallpaper $fast_theme_wp" ;;
        builtin)   [[ -n "$fast_theme_builtin" ]]   && fast_scheme_raw="builtin $fast_theme_builtin" ;;
        community) [[ -n "$fast_theme_community" ]] && fast_scheme_raw="community $fast_theme_community" ;;
        custom)    [[ -n "$fast_theme_custom" ]]    && fast_scheme_raw="custom $fast_theme_custom" ;;
    esac
}

switch_bluetooth_device() {
    command -v bluetoothctl >/dev/null || exit 0
    local bt_state=""
    read_rfkill_status
    bt_state="$rfkill_bt"
    if [[ -z "$bt_state" ]]; then
        bt_state="$(noctalia msg bluetooth-status 2>/dev/null || echo unknown)"
        bt_state="${bt_state//[[:space:]]/}"
    fi
    if [[ "$bt_state" == "off" || "$bt_state" == "disabled" ]]; then
        local enable_choice
        enable_choice="$(printf '%s  Enable Bluetooth\n' "$ICO_BT" | noctalia dmenu -p "Bluetooth" || true)"
        if [[ "$enable_choice" == *"Enable Bluetooth"* ]]; then
            noctalia msg bluetooth-enable >/dev/null 2>&1 || true
        fi
        exit 0
    fi

    local bt_tmp paired="" connected="" entries="" line mac name mark selected
    bt_tmp="$(mktemp -d "${runtime_dir}/quick-hub-bt.XXXXXX")"
    cleanup_paths+=("$bt_tmp")
    bluetoothctl devices > "$bt_tmp/paired" 2>/dev/null &
    bluetoothctl devices Connected > "$bt_tmp/connected" 2>/dev/null &
    wait
    read_all "$bt_tmp/paired"; paired="$REPLY"
    read_all "$bt_tmp/connected"; connected="$REPLY"
    rm -rf "$bt_tmp"

    if [[ -z "$paired" ]]; then
        noctalia msg notification-show "Bluetooth" "No paired devices found" >/dev/null 2>&1 || true
        exit 0
    fi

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
    read_noctalia_settings_fast
    current="$fast_scheme_raw"
    if [[ -z "$current" ]]; then
        current="$(noctalia msg color-scheme-get 2>/dev/null || echo "wallpaper m3-tonal-spot")"
    fi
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
    local raw="${1:-}" s="" inner="" rest="" item="" ok=1
    local -a items=()
    local re_sq="^'([^']*)'[[:space:]]*(,[[:space:]]*(.*)|)$"
    local re_dq='^"([^"]*)"[[:space:]]*(,[[:space:]]*(.*)|)$'
    if [[ -z "$raw" ]]; then
        raw="$(noctalia msg config-get dock.pinned 2>/dev/null || echo "[]")"
    fi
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

desktop_apps_cache_key() {
    local data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
    local -a dirs=(
        "$data_home/applications"
        "$HOME/.local/share/flatpak/exports/share/applications"
        "/usr/local/share/applications"
        "/usr/share/applications"
        "/var/lib/flatpak/exports/share/applications"
    )
    local -a existing=()
    local d
    for d in "${dirs[@]}"; do
        [[ -d "$d" ]] && existing+=("$d")
    done
    REPLY=""
    if (( ${#existing[@]} )); then
        REPLY="$(stat -c '%n=%Y' "${existing[@]}" 2>/dev/null || true)"
    fi
}

ensure_desktop_apps_cache() {
    local cur_key="" cached_key=""
    desktop_apps_cache_key
    cur_key="$REPLY"
    if [[ -r "$desktop_cache_key_file" && -s "$desktop_cache_file" ]]; then
        read_all "$desktop_cache_key_file"
        cached_key="${REPLY%$'\n'}"
        if [[ -n "$cur_key" && "$cur_key" == "$cached_key" ]]; then
            return 0
        fi
    fi

    mkdir -p "$cache_home"
    local tmp_tsv="${desktop_cache_file}.tmp.$$"
    local tmp_key="${desktop_cache_key_file}.tmp.$$"
    python3 - > "$tmp_tsv" <<'PY'
import os

data_home = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
home = os.path.expanduser("~")
dirs = [
    os.path.join(data_home, "applications"),
    os.path.join(home, ".local/share/flatpak/exports/share/applications"),
    "/usr/local/share/applications",
    "/usr/share/applications",
    "/var/lib/flatpak/exports/share/applications",
]

def read_desktop_entry(path: str):
    in_main = False
    app_type = ""
    name = ""
    exec_val = ""
    wm_class = ""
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
                elif k == "Exec":
                    exec_val = v
                elif k == "StartupWMClass":
                    wm_class = v
                elif k == "NoDisplay":
                    no_display = (v.lower() == "true")
                elif k == "Hidden":
                    hidden = (v.lower() == "true")
    except OSError:
        return None
    if app_type != "Application" or hidden or (not name and not exec_val):
        return None
    visible = "0" if (no_display or not name) else "1"
    clean = lambda x: x.replace("\t", " ").replace("\n", " ").replace("\r", " ")
    return (visible, clean(name), clean(wm_class), clean(exec_val))

rows = []
seen_ids = set()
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
        parsed = read_desktop_entry(path)
        if parsed:
            visible, name, wm_class, exec_val = parsed
            rows.append((visible, name, app_id, wm_class, exec_val))

rows.sort(key=lambda r: ((r[1] or r[2]).lower(), r[2].lower()))
for vis, name, app_id, wm_class, exec_val in rows:
    print(f"{vis}\t{name}\t{app_id}\t{wm_class}\t{exec_val}")
PY
    mv -f "$tmp_tsv" "$desktop_cache_file"
    printf '%s\n' "$cur_key" > "$tmp_key" && mv -f "$tmp_key" "$desktop_cache_key_file"
}

dock_desktop_apps() {
    local mode="$1"
    shift
    ensure_desktop_apps_cache

    local vis name app_id _wm _exec arg
    if [[ "$mode" == "resolve" ]]; then
        local -A name_map=()
        while IFS=$'\t' read -r vis name app_id _wm _exec; do
            [[ "$vis" == "1" && -n "$app_id" && -n "$name" ]] && name_map["$app_id"]="$name"
        done < "$desktop_cache_file"
        for arg in "$@"; do
            printf '%s\t%s\n' "${name_map[$arg]:-$arg}" "$arg"
        done
        return 0
    fi

    if [[ "$mode" == "available" ]]; then
        local -A pinned_map=()
        for arg in "$@"; do
            [[ -n "$arg" ]] && pinned_map["$arg"]=1
        done
        while IFS=$'\t' read -r vis name app_id _wm _exec; do
            [[ "$vis" == "1" && -n "$app_id" && -n "$name" ]] || continue
            [[ -n "${pinned_map[$app_id]:-}" ]] && continue
            printf '%s\t%s\n' "$name" "$app_id"
        done < "$desktop_cache_file"
        return 0
    fi
}

manage_dock() {
    local dock_tmp=""
    while true; do
        local dock_raw="" pinned_raw="" dock_enabled="false" dock_state="off"
        read_noctalia_settings_fast
        dock_raw="$fast_dock_raw"
        pinned_raw="$fast_dock_pinned"
        if [[ -z "$dock_raw" || -z "$pinned_raw" ]]; then
            if [[ -z "$dock_tmp" ]]; then
                dock_tmp="$(mktemp -d "${runtime_dir}/quick-hub-dock.XXXXXX")"
                cleanup_paths+=("$dock_tmp")
            fi
            [[ -z "$dock_raw" ]] && noctalia msg config-get dock.enabled > "$dock_tmp/enabled" 2>/dev/null &
            [[ -z "$pinned_raw" ]] && noctalia msg config-get dock.pinned > "$dock_tmp/pinned" 2>/dev/null &
            wait
            if [[ -z "$dock_raw" ]]; then
                read_trimmed "$dock_tmp/enabled"; dock_raw="${REPLY:-false}"
            fi
            if [[ -z "$pinned_raw" ]]; then
                read_all "$dock_tmp/pinned"; pinned_raw="${REPLY:-[]}"
            fi
        fi
        if [[ "$dock_raw" == "true" ]]; then
            dock_enabled="true"
            dock_state="on"
        fi

        local -a pinned_ids=() pinned_names=()
        local line app_id app_name
        while IFS= read -r line; do
            [[ -n "$line" ]] && pinned_ids+=("$line")
        done < <(dock_pinned_list "$pinned_raw")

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

toggle_xwayland() {
    if [[ -f "$xwayland_disabled_file" ]]; then
        rm -f "$xwayland_disabled_file"
        hyprctl reload >/dev/null 2>&1 || true
        osd device-desktop "XWayland: On"
    else
        printf '1\n' > "$xwayland_disabled_file"
        hyprctl reload >/dev/null 2>&1 || true
        [[ ! -f "$gamemode_file" ]] && pkill -INT -x Xwayland 2>/dev/null || true
        osd device-desktop "XWayland: Off (~71 MiB Saved)"
    fi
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

lua_escape() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    s="${s//$'\n'/ }"
    s="${s//$'\r'/}"
    REPLY="$s"
}

count_workspace_presets() {
    local count=0 line=""
    REPLY=0
    [[ -r "$presets_file" ]] || return 0
    while IFS= read -r line; do
        [[ "$line" == '      "saved_at": '* ]] && (( count += 1 ))
    done < "$presets_file"
    REPLY="$count"
}

list_workspace_presets_tsv() {
    [[ -s "$presets_file" ]] || return 0
    command -v jq >/dev/null || return 0
    jq -r '
        (.presets // {}) | to_entries |
        sort_by(-(.value.saved_at // 0), (.key | ascii_downcase)) |
        .[] |
        (.value.windows // []) as $wins |
        ($wins | length) as $n |
        (.value.workspace_name // (.value.workspace_id | tostring) // "?") as $ws |
        ([$wins[] | (.class // .initial_class // "") | select(. != "")] | unique | .[0:4] | join(", ")) as $apps |
        "\(.key)\t\($n)\t\($ws)\t\($apps)"
    ' "$presets_file" 2>/dev/null || true
}

prompt_preset_name() {
    local prompt="$1"
    local mode="${2:-save}"
    shift 2
    local -a existing=("$@")
    local suggestions="" ws_cur="" item choice name=""

    suggestions+="${ICO_KEYS}  Custom Name (type in terminal)..."$'\n'
    if [[ "$mode" == "save" ]]; then
        ws_cur="$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.name // .id // empty' 2>/dev/null || true)"
        [[ -n "$ws_cur" ]] && suggestions+="Workspace ${ws_cur}"$'\n'
    fi

    local -a defaults=("Coding" "Work" "Research" "Writing" "Media" "Chat" "Focus")
    local -A seen_map=()
    [[ -n "$ws_cur" ]] && seen_map["Workspace ${ws_cur}"]=1

    if [[ "$mode" == "save" ]]; then
        for item in ${existing[@]+"${existing[@]}"}; do
            [[ -n "$item" ]] || continue
            seen_map["$item"]=1
            suggestions+="${item}  [overwrite]"$'\n'
        done
    else
        for item in ${existing[@]+"${existing[@]}"}; do
            [[ -n "$item" ]] && seen_map["$item"]=1
        done
    fi

    for item in "${defaults[@]}"; do
        [[ -n "${seen_map[$item]:-}" ]] && continue
        suggestions+="${item}"$'\n'
    done

    choice="$(printf '%s' "$suggestions" | noctalia dmenu -p "$prompt" || true)"
    [[ -n "$choice" ]] || { REPLY=""; return 1; }

    if [[ "$choice" == *"Custom Name (type in terminal)..."* ]]; then
        local out_file
        out_file="$(mktemp "${runtime_dir}/quick-hub-preset-name.XXXXXX")"
        cleanup_paths+=("$out_file")
        if command -v kitty >/dev/null 2>&1; then
            kitty --class tonal-preset-prompt --title "$prompt" \
                -o remember_window_size=no -o initial_window_width=52c -o initial_window_height=5c \
                sh -c 'printf "\n  %s: " "$1"; IFS= read -r val || val=""; printf "%s" "$val" > "$2"' _ "$prompt" "$out_file" >/dev/null 2>&1 || true
            read_all "$out_file"
            name="$REPLY"
        fi
        rm -f "$out_file"
    else
        name="${choice%  \[overwrite\]}"
    fi

    name="${name#"${name%%[![:space:]]*}"}"
    name="${name%"${name##*[![:space:]]}"}"
    REPLY="$name"
    [[ -n "$name" ]]
}

manage_workspace_presets() {
    # Warm .desktop cache in the background if missing/stale so presets.lua fallback is instant
    ensure_desktop_apps_cache >/dev/null 2>&1 &

    while true; do
        local -a names=() counts=() workspaces=() apps_list=()
        local pname pcount pws papps
        while IFS=$'\t' read -r pname pcount pws papps; do
            [[ -n "$pname" ]] || continue
            names+=("$pname")
            counts+=("$pcount")
            workspaces+=("$pws")
            apps_list+=("$papps")
        done < <(list_workspace_presets_tsv)

        local menu="" i win_label summary choice
        menu+="${ICO_SAVE}  Save Current Workspace... — Capture Active Layout"$'\n'
        for i in "${!names[@]}"; do
            win_label="win"
            summary="${counts[$i]} ${win_label} · WS ${workspaces[$i]}"
            [[ -n "${apps_list[$i]}" ]] && summary+=" · ${apps_list[$i]}"
            menu+="${ICO_LAYOUT}  ${names[$i]}  (${summary})"$'\t'"${names[$i]}"$'\n'
        done
        if (( ${#names[@]} > 0 )); then
            menu+="${ICO_EDIT}  Rename Preset..."$'\n'
            menu+="${ICO_TRASH}  Delete Preset..."$'\n'
        fi

        choice="$(printf '%s' "$menu" | noctalia dmenu -p "Workspace Presets (${#names[@]} saved)" || true)"
        [[ -n "$choice" ]] || return 0

        case "$choice" in
            *"Save Current Workspace..."*)
                if prompt_preset_name "Save Preset Name" save ${names[@]+"${names[@]}"}; then
                    local new_name="$REPLY" esc_name
                    lua_escape "$new_name"; esc_name="$REPLY"
                    hyprctl eval "require(\"config.presets\").save(\"${esc_name}\")" >/dev/null 2>&1 || true
                fi
                ;;
            *"Rename Preset..."*)
                local pick_menu="" pick sel_old
                for i in "${!names[@]}"; do
                    pick_menu+="${ICO_EDIT}  ${names[$i]}"$'\t'"${names[$i]}"$'\n'
                done
                pick="$(printf '%s' "$pick_menu" | noctalia dmenu -p "Rename Which Preset?" || true)"
                [[ "$pick" == *$'\t'* ]] || continue
                sel_old="${pick##*$'\t'}"
                if prompt_preset_name "New Name for ${sel_old}" rename ${names[@]+"${names[@]}"}; then
                    local new_name="$REPLY" esc_old esc_new
                    lua_escape "$sel_old"; esc_old="$REPLY"
                    lua_escape "$new_name"; esc_new="$REPLY"
                    hyprctl eval "require(\"config.presets\").rename(\"${esc_old}\", \"${esc_new}\")" >/dev/null 2>&1 || true
                fi
                ;;
            *"Delete Preset..."*)
                local pick_menu="" pick sel_del esc_del
                for i in "${!names[@]}"; do
                    pick_menu+="${ICO_TRASH}  ${names[$i]}"$'\t'"${names[$i]}"$'\n'
                done
                pick="$(printf '%s' "$pick_menu" | noctalia dmenu -p "Delete Which Preset?" || true)"
                [[ "$pick" == *$'\t'* ]] || continue
                sel_del="${pick##*$'\t'}"
                lua_escape "$sel_del"; esc_del="$REPLY"
                hyprctl eval "require(\"config.presets\").delete(\"${esc_del}\")" >/dev/null 2>&1 || true
                ;;
            *$'\t'*)
                local sel_name="${choice##*$'\t'}" sel_ws="?" act_menu="" action esc_name
                for i in "${!names[@]}"; do
                    if [[ "${names[$i]}" == "$sel_name" ]]; then
                        sel_ws="${workspaces[$i]}"
                        break
                    fi
                done
                act_menu+="${ICO_PLAY}  Restore on Current Workspace"$'\n'
                act_menu+="${ICO_NEXT}  Restore on Saved Workspace (WS ${sel_ws})"$'\n'
                act_menu+="${ICO_SAVE}  Overwrite with Current Workspace"$'\n'
                act_menu+="${ICO_EDIT}  Rename Preset"$'\n'
                act_menu+="${ICO_TRASH}  Delete Preset"$'\n'

                action="$(printf '%s' "$act_menu" | noctalia dmenu -p "Preset: ${sel_name}" || true)"
                [[ -n "$action" ]] || continue

                lua_escape "$sel_name"; esc_name="$REPLY"
                case "$action" in
                    *"Restore on Current Workspace"*)
                        hyprctl eval "require(\"config.presets\").restore(\"${esc_name}\", { mode = \"current\" })" >/dev/null 2>&1 || true
                        return 0
                        ;;
                    *"Restore on Saved Workspace"*)
                        hyprctl eval "require(\"config.presets\").restore(\"${esc_name}\", { mode = \"saved\" })" >/dev/null 2>&1 || true
                        return 0
                        ;;
                    *"Overwrite with Current Workspace"*)
                        hyprctl eval "require(\"config.presets\").save(\"${esc_name}\")" >/dev/null 2>&1 || true
                        ;;
                    *"Rename Preset"*)
                        if prompt_preset_name "New Name for ${sel_name}" rename ${names[@]+"${names[@]}"}; then
                            local new_name="$REPLY" esc_new
                            lua_escape "$new_name"; esc_new="$REPLY"
                            hyprctl eval "require(\"config.presets\").rename(\"${esc_name}\", \"${esc_new}\")" >/dev/null 2>&1 || true
                        fi
                        ;;
                    *"Delete Preset"*)
                        hyprctl eval "require(\"config.presets\").delete(\"${esc_name}\")" >/dev/null 2>&1 || true
                        ;;
                esac
                ;;
        esac
    done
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
    --presets)
        manage_workspace_presets
        exit 0
        ;;
esac

tmp_dir=""
has_bg_jobs=0
ensure_tmp_dir() {
    if [[ -z "$tmp_dir" ]]; then
        tmp_dir="$(mktemp -d "${runtime_dir}/quick-hub.XXXXXX")"
        cleanup_paths+=("$tmp_dir")
    fi
    has_bg_jobs=1
}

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

# Zero-fork local reads for persisted Noctalia config, radio states, battery, and preset count.
read_noctalia_settings_fast
read_rfkill_status
battery_summary
bat_info="$REPLY"
count_workspace_presets
preset_count="$REPLY"

theme_mode="$fast_theme_mode"
scheme_raw="$fast_scheme_raw"
dock_raw="$fast_dock_raw"
nightlight_raw="$fast_nightlight_force"
wifi_status="$rfkill_wifi"
bt_status="$rfkill_bt"

# Only probe fields missing from local caches/sysfs in parallel (zero temp dirs / noctalia msg on warm path).
if [[ -z "$power_profile" ]]; then
    ensure_tmp_dir
    { get_power_profile; printf '%s' "${REPLY:-unknown}" > "$tmp_dir/power"; } &
fi
if [[ -z "$edp_hz" ]]; then
    ensure_tmp_dir
    edp_refresh_label > "$tmp_dir/edp_hz" &
fi
if [[ -z "$dnd_status" ]]; then
    ensure_tmp_dir
    noctalia msg notification-dnd-status > "$tmp_dir/dnd" 2>/dev/null &
fi
if [[ -z "$theme_mode" ]]; then
    ensure_tmp_dir
    noctalia msg theme-mode-get > "$tmp_dir/theme" 2>/dev/null &
fi
if [[ -z "$wifi_status" ]]; then
    ensure_tmp_dir
    noctalia msg wifi-status > "$tmp_dir/wifi" 2>/dev/null &
fi
if [[ -z "$bt_status" ]]; then
    ensure_tmp_dir
    noctalia msg bluetooth-status > "$tmp_dir/bt" 2>/dev/null &
fi
if [[ -z "$scheme_raw" ]]; then
    ensure_tmp_dir
    noctalia msg color-scheme-get > "$tmp_dir/scheme" 2>/dev/null &
fi
if [[ -z "$dock_raw" ]]; then
    ensure_tmp_dir
    noctalia msg config-get dock.enabled > "$tmp_dir/dock" 2>/dev/null &
fi

# Detect top bar visibility via fast hyprctl layers (~9ms) instead of noctalia msg status (~113ms).
bar_visible="true"
focus_status="off"
focus_icon="$ICO_EYE"
if command -v hyprctl >/dev/null 2>&1; then
    layers_out="$(hyprctl layers 2>/dev/null || true)"
    if [[ -n "$layers_out" && "$layers_out" != *"namespace: noctalia-bar-default"* ]]; then
        bar_visible="false"
        focus_status="on"
        focus_icon="$ICO_EYE_OFF"
    fi
fi

if (( has_bg_jobs == 1 )); then
    wait
fi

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
if [[ -z "$theme_mode" ]]; then
    read_trimmed "$tmp_dir/theme"
    theme_mode="${REPLY:-dark}"
fi
if [[ -z "$wifi_status" ]]; then
    read_trimmed "$tmp_dir/wifi"
    wifi_status="${REPLY:-unknown}"
fi
if [[ -z "$bt_status" ]]; then
    read_trimmed "$tmp_dir/bt"
    bt_status="${REPLY:-unknown}"
fi
if [[ -z "$scheme_raw" ]]; then
    read_all "$tmp_dir/scheme"
    scheme_raw="${REPLY%$'\n'}"
    scheme_raw="${scheme_raw:-wallpaper m3-tonal-spot}"
fi
if [[ -z "$dock_raw" ]]; then
    read_trimmed "$tmp_dir/dock"
    dock_raw="${REPLY:-false}"
fi

dock_enabled="false"
dock_status="off"
if [[ "$dock_raw" == "true" ]]; then
    dock_enabled="true"
    dock_status="on"
fi

load_look_preset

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

[[ -f "$xwayland_disabled_file" ]] && xwayland_status="off" || xwayland_status="on"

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
        "${ICO_LAYOUT}  [Workspace] Workspace Presets [$preset_count saved] — Save / Restore / Manage" \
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
        "${ICO_MONITOR}  [System] XWayland [$xwayland_status] — Toggle (~71 MiB RAM)" \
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
    *"[Workspace]"*"Workspace Presets"*) manage_workspace_presets ;;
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
    *"[System]"*"XWayland ["*)          toggle_xwayland ;;
    *"[System]"*"Clear Clipboard "*)    clear_clipboard ;;
    *"[System]"*"Reload & Sync "*)      reload_and_sync ;;
    *"[System]"*"Keybind Cheatsheet "*) show_keybinds ;;
esac
