#!/usr/bin/env bash
# Zero-daemon Quick Hub powered by Noctalia's built-in dmenu launcher.
set -euo pipefail

runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
cache_home="${XDG_CACHE_HOME:-$HOME/.cache}"
caffeine_file="$runtime_dir/tonal-caffeine-active"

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
            "Laptop Only ($edp)" \
            "External Only ($ext)" \
            "Extend — External Right ($ext)" \
            "Mirror — $ext Mirrors $edp" \
            "Auto / Reset Monitors")
    else
        menu=$(printf '%s\n' \
            "Laptop Only ($edp)" \
            "Auto / Reset Monitors")
    fi

    choice="$(printf '%s\n' "$menu" | noctalia dmenu -p "Monitor Layout" || true)"
    [[ -n "$choice" ]] || exit 0

    case "$choice" in
        "Laptop Only "*)
            hyprctl keyword monitor "${edp},preferred,auto,auto" >/dev/null 2>&1
            [[ -n "$ext" ]] && hyprctl keyword monitor "${ext},disable" >/dev/null 2>&1 || true
            ;;
        "External Only "*)
            hyprctl keyword monitor "${ext},preferred,auto,auto" >/dev/null 2>&1
            hyprctl keyword monitor "${edp},disable" >/dev/null 2>&1
            ;;
        "Extend "*)
            hyprctl keyword monitor "${edp},preferred,0x0,auto" >/dev/null 2>&1
            hyprctl keyword monitor "${ext},preferred,auto-right,auto" >/dev/null 2>&1
            ;;
        "Mirror "*)
            hyprctl keyword monitor "${edp},preferred,0x0,auto" >/dev/null 2>&1
            hyprctl keyword monitor "${ext},preferred,auto,auto,mirror,${edp}" >/dev/null 2>&1
            ;;
        "Auto / Reset Monitors")
            hyprctl reload >/dev/null 2>&1
            ;;
    esac
}

switch_wallpaper() {
    local choice
    choice="$(
        printf '%s\n' \
            "Next Wallpaper" \
            "Random Wallpaper" \
            "Previous Wallpaper" \
            "Open Wallpaper Picker" |
            noctalia dmenu -p "Wallpaper" || true
    )"
    [[ -n "$choice" ]] || exit 0

    case "$choice" in
        "Next Wallpaper")        noctalia msg wallpaper-next ;;
        "Random Wallpaper")      noctalia msg wallpaper-random ;;
        "Previous Wallpaper")    noctalia msg wallpaper-previous ;;
        "Open Wallpaper Picker") noctalia msg panel-toggle wallpaper ;;
    esac
}

switch_bluetooth_device() {
    command -v bluetoothctl >/dev/null || exit 0
    local bt_state
    bt_state="$(noctalia msg bluetooth-status 2>/dev/null | tr -d '[:space:]' || echo unknown)"
    if [[ "$bt_state" == "off" || "$bt_state" == "disabled" ]]; then
        local enable_choice
        enable_choice="$(printf 'Enable Bluetooth\n' | noctalia dmenu -p "Bluetooth" || true)"
        if [[ "$enable_choice" == "Enable Bluetooth" ]]; then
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
        if grep -qF "$mac" <<<"$connected"; then
            mark="* "
        else
            mark="  "
        fi
        entries+="${mark}${name}"$'\t'"${mac}"$'\n'
    done <<<"$paired"

    [[ -n "$entries" ]] || exit 0
    selected="$(printf '%s' "$entries" | noctalia dmenu -p "Bluetooth Devices" || true)"
    [[ -n "$selected" ]] || exit 0

    mac="${selected##*$'\t'}"
    name="${selected%$'\t'*}"
    name="${name#\* }"
    name="${name#  }"

    if grep -qF "$mac" <<<"$connected"; then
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
        mark="  "
        [[ "$cur_src" == "wallpaper" && "$cur_name" == "$item" ]] && mark="* "
        menu+="${mark}[Wallpaper] ${item}"$'\n'
    done
    for item in "${builtin_schemes[@]}"; do
        mark="  "
        [[ "$cur_src" == "builtin" && "$cur_name" == "$item" ]] && mark="* "
        menu+="${mark}[Builtin] ${item}"$'\n'
    done

    choice="$(printf '%s' "$menu" | noctalia dmenu -p "Color Scheme ($cur_name)" || true)"
    [[ -n "$choice" ]] || exit 0
    choice="${choice#\* }"
    choice="${choice#  }"

    if [[ "$choice" == "[Wallpaper] "* ]]; then
        src="wallpaper"
        target="${choice#\[Wallpaper\] }"
    elif [[ "$choice" == "[Builtin] "* ]]; then
        src="builtin"
        target="${choice#\[Builtin\] }"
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
            "Warm (3500K)" \
            "Balanced (4000K)" \
            "Mild (4800K)" \
            "Daylight / Reset" |
            noctalia dmenu -p "Night Light Warmth" || true
    )"
    [[ -n "$choice" ]] || exit 0

    case "$choice" in
        "Warm (3500K)")
            noctalia msg nightlight-temperature-set 3500 >/dev/null 2>&1 || true
            osd temperature-sun "Night Light · 3500K"
            ;;
        "Balanced (4000K)")
            noctalia msg nightlight-temperature-set 4000 >/dev/null 2>&1 || true
            osd temperature-sun "Night Light · 4000K"
            ;;
        "Mild (4800K)")
            noctalia msg nightlight-temperature-set 4800 >/dev/null 2>&1 || true
            osd temperature-sun "Night Light · 4800K"
            ;;
        "Daylight / Reset")
            noctalia msg nightlight-temperature-clear >/dev/null 2>&1 || true
            osd sun "Night Light · Default"
            ;;
    esac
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
            jq -r --arg def "$default_sink" \
                '.[] | (if .name == $def then "* " else "  " end) + (.description // .name) + "\t" + .name' |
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
            jq -r --arg def "$default_source" \
                '.[] | select((.monitor_source // "") == "" and (.name | endswith(".monitor") | not)) | (if .name == $def then "* " else "  " end) + (.description // .name) + "\t" + .name' |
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
    "$config_home/noctalia/hooks/sync-status.sh" --force >/dev/null 2>&1 || true
    osd refresh "Desktop Synced"
}

format_keybinds() {
    local raw_json hash cached_hash="" cache_txt cache_sum
    cache_txt="$cache_home/tonal-keybinds.txt"
    cache_sum="$cache_home/tonal-keybinds.sha256"

    raw_json="$(hyprctl binds -j 2>/dev/null || echo "[]")"
    hash="$(printf '%s' "$raw_json" | sha256sum | cut -d' ' -f1)"
    [[ -r "$cache_sum" ]] && cached_hash="$(<"$cache_sum")"

    if [[ -n "$hash" && "$hash" == "$cached_hash" && -s "$cache_txt" ]]; then
        cat "$cache_txt"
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


def category_rank(desc: str) -> int:
    m = re.match(r"^\[([^\]]+)\]", desc)
    if not m:
        return len(CATEGORIES)
    return CAT_RANK.get(m.group(1), len(CATEGORIES))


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

    entries.append((category_rank(desc), idx, f"{desc} — {combo}"))

entries.sort(key=lambda item: (item[0], item[1]))
print("\n".join(line for _, _, line in entries))
PY

    mv -f "${cache_txt}.tmp" "$cache_txt"
    printf '%s\n' "$hash" > "${cache_sum}.tmp" && mv -f "${cache_sum}.tmp" "$cache_sum"
    cat "$cache_txt"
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
esac

tmp_dir="$(mktemp -d "${runtime_dir}/quick-hub.XXXXXX")"
trap 'rm -rf "$tmp_dir"' EXIT

cached_status_file="$runtime_dir/tonal-status-payload"
power_profile=""
edp_hz=""
if [[ -r "$cached_status_file" ]]; then
    IFS=',' read -r -a cached_pairs < "$cached_status_file" || true
    for pair in "${cached_pairs[@]:-}"; do
        case "$pair" in
            power=*) power_profile="${pair#power=}" ;;
            lowhz=1) edp_hz="48Hz" ;;
            lowhz=0) edp_hz="60Hz" ;;
        esac
    done
fi

if [[ -z "$power_profile" ]]; then
    (powerprofilesctl get 2>/dev/null || echo unknown) > "$tmp_dir/power" &
fi
if [[ -z "$edp_hz" ]]; then
    edp_refresh_label > "$tmp_dir/edp_hz" &
fi
(noctalia msg notification-dnd-status 2>/dev/null | tr -d '[:space:]' || echo off) > "$tmp_dir/dnd" &
(noctalia msg theme-mode-get 2>/dev/null | tr -d '[:space:]' || echo dark) > "$tmp_dir/theme" &
(noctalia msg wifi-status 2>/dev/null | tr -d '[:space:]' || echo unknown) > "$tmp_dir/wifi" &
(noctalia msg bluetooth-status 2>/dev/null | tr -d '[:space:]' || echo unknown) > "$tmp_dir/bt" &
(noctalia msg config-get nightlight.force 2>/dev/null | tr -d '[:space:]' || echo false) > "$tmp_dir/nightlight" &
(noctalia msg color-scheme-get 2>/dev/null || echo "wallpaper m3-tonal-spot") > "$tmp_dir/scheme" &
(noctalia msg status 2>/dev/null || echo '{"barVisible":true}') > "$tmp_dir/status" &
wait

[[ -z "$power_profile" && -r "$tmp_dir/power" ]] && power_profile="$(<"$tmp_dir/power")"
[[ -z "$edp_hz" && -r "$tmp_dir/edp_hz" ]] && edp_hz="$(<"$tmp_dir/edp_hz")"
bat_info="$(battery_summary)"
dnd_status="$(<"$tmp_dir/dnd")"
theme_mode="$(<"$tmp_dir/theme")"
wifi_status="$(<"$tmp_dir/wifi")"
bt_status="$(<"$tmp_dir/bt")"
nightlight_raw="$(<"$tmp_dir/nightlight")"
scheme_raw="$(<"$tmp_dir/scheme")"
status_raw="$(<"$tmp_dir/status")"

bar_visible="true"
focus_status="off"
if [[ "$status_raw" == *'"barVisible": false'* || "$status_raw" == *'"barVisible":false'* ]]; then
    bar_visible="false"
    focus_status="on"
fi

nightlight_status="off"
[[ "$nightlight_raw" == "true" ]] && nightlight_status="on"

caffeine_status="off"
[[ -f "$caffeine_file" ]] && caffeine_status="on"

scheme_name="${scheme_raw#* }"
[[ -n "$scheme_name" ]] || scheme_name="m3-tonal-spot"

if [[ -f "$runtime_dir/tonal-gamemode-active" ]]; then
    gamemode_status="on"
else
    gamemode_status="off"
fi
if [[ -f "$runtime_dir/tonal-glass-disabled" ]]; then
    glass_status="off"
elif [[ -f "$runtime_dir/tonal-gamemode-active" ]]; then
    glass_status="paused"
else
    glass_status="on"
fi

choice="$(
    printf '%s\n' \
        "[Power] Power Profile [$power_profile · $bat_info] — Cycle" \
        "[Display] Refresh Rate eDP-1 [$edp_hz] — Toggle 60/48Hz" \
        "[Display] Monitor Layout — Switch Display Mode" \
        "[Display] Night Light [$nightlight_status] — Toggle" \
        "[Display] Night Light Warmth — 3500K / 4000K / 4800K / Reset" \
        "[Mode] Focus Mode [$focus_status] — Toggle Top Bar" \
        "[Mode] Gaming Mode [$gamemode_status] — Toggle" \
        "[Mode] Liquid Glass [$glass_status] — Toggle" \
        "[Mode] Do Not Disturb [$dnd_status] — Toggle" \
        "[Mode] Caffeine [$caffeine_status] — Toggle" \
        "[Theme] Theme Mode [$theme_mode] — Toggle Dark/Light" \
        "[Theme] Color Scheme [$scheme_name] — Switch Palette" \
        "[Theme] Wallpaper — Next / Random / Picker" \
        "[Network] Wi-Fi [$wifi_status] — Toggle" \
        "[Network] Bluetooth [$bt_status] — Toggle" \
        "[Network] Bluetooth Devices — Connect / Disconnect" \
        "[Audio] Audio Output — Switch Sink" \
        "[Audio] Audio Input (Mic) — Switch Source" \
        "[System] Clear Clipboard — Wipe History" \
        "[System] Reload & Sync Desktop — Re-apply Hooks & Hyprland" \
        "[System] Keybind Cheatsheet — Browse Shortcuts" |
        noctalia dmenu -p "Quick Hub" || true
)"

[[ -n "$choice" ]] || exit 0

case "$choice" in
    "[Power] Power Profile "*)       noctalia msg power-cycle && sync_status ;;
    "[Display] Refresh Rate "*)      toggle_refresh_rate ;;
    "[Display] Monitor Layout "*)    switch_monitor_layout ;;
    "[Display] Night Light ["*)      noctalia msg nightlight-force-toggle ;;
    "[Display] Night Light Warmth"*) switch_nightlight_warmth ;;
    "[Mode] Focus Mode "*)           toggle_focus_bar "$bar_visible" ;;
    "[Mode] Gaming Mode "*)          hyprctl eval 'require("config.gamemode").toggle()' >/dev/null ;;
    "[Mode] Liquid Glass "*)         hyprctl eval 'require("config.glass").toggle()' >/dev/null ;;
    "[Mode] Do Not Disturb "*)       toggle_dnd ;;
    "[Mode] Caffeine "*)             toggle_caffeine ;;
    "[Theme] Theme Mode "*)          noctalia msg theme-mode-toggle ;;
    "[Theme] Color Scheme "*)        switch_color_scheme ;;
    "[Theme] Wallpaper "*)           switch_wallpaper ;;
    "[Network] Wi-Fi "*)             noctalia msg wifi-toggle ;;
    "[Network] Bluetooth ["*)        noctalia msg bluetooth-toggle ;;
    "[Network] Bluetooth Devices "*) switch_bluetooth_device ;;
    "[Audio] Audio Output "*)        switch_audio_sink ;;
    "[Audio] Audio Input "*)         switch_audio_source ;;
    "[System] Clear Clipboard "*)    clear_clipboard ;;
    "[System] Reload & Sync "*)      reload_and_sync ;;
    "[System] Keybind Cheatsheet "*) show_keybinds ;;
esac
