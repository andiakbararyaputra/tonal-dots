#!/usr/bin/env bash
# Run by Noctalia's battery_percentage_changed hook; warns once per threshold crossing.
set -euo pipefail

state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/noctalia"
state_file="$state_dir/battery-percent"
percent="${NOCTALIA_BATTERY_PERCENT:-}"
battery_state="${NOCTALIA_BATTERY_STATE:-unknown}"

[[ "$percent" =~ ^[0-9]+$ ]] || exit 0
mkdir -p "$state_dir"

previous=""
[[ -r "$state_file" ]] && previous="$(<"$state_file")"
printf '%s\n' "$percent" > "$state_file"

[[ "$previous" =~ ^[0-9]+$ ]] || exit 0

power_hook="$(dirname -- "${BASH_SOURCE[0]}")/power-profile.sh"

case "$battery_state" in
    discharging)
        if (( previous > 20 && percent <= 20 )) && [[ -x "$power_hook" ]]; then
            "$power_hook" >/dev/null 2>&1 || true
        fi
        if (( previous >= 5 && percent < 5 )); then
            notify-send -u critical -i battery-empty "Battery critically low" "Battery is at ${percent}%. Save your work and plug in now."
        elif (( previous >= 10 && percent < 10 )); then
            notify-send -u critical -i battery-caution "Battery critical" "Battery is at ${percent}%. Plug in now."
        elif (( previous >= 20 && percent < 20 )); then
            notify-send -u normal -i battery-low "Battery low" "Battery is at ${percent}%."
        fi
        ;;
    charging|full|fully-charged)
        if (( previous <= 20 && percent > 20 )) && [[ -x "$power_hook" ]]; then
            "$power_hook" >/dev/null 2>&1 || true
        fi
        if (( previous < 100 && percent == 100 )); then
            notify-send -u low -i battery-full-charged "Battery full" "Battery reached 100%. You can unplug the charger."
        fi
        ;;
esac
