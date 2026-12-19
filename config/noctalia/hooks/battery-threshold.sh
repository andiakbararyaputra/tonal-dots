#!/usr/bin/env bash
# Run by Noctalia's battery_percentage_changed hook; warns once per threshold crossing.
set -euo pipefail

state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/noctalia"
state_file="$state_dir/battery-percent"
percent="${NOCTALIA_BATTERY_PERCENT:-}"
battery_state="${NOCTALIA_BATTERY_STATE:-unknown}"

[[ "$percent" =~ ^[0-9]+$ ]] || exit 0
[[ -d "$state_dir" ]] || mkdir -p "$state_dir"

previous=""
[[ -r "$state_file" ]] && { IFS= read -r previous < "$state_file" || true; }
if [[ "$previous" != "$percent" ]]; then
    printf '%s\n' "$percent" > "${state_file}.tmp" && mv -f "${state_file}.tmp" "$state_file"
fi

[[ "$previous" =~ ^[0-9]+$ ]] || exit 0

script_dir="${BASH_SOURCE[0]%/*}"
[[ "$script_dir" == "${BASH_SOURCE[0]}" ]] && script_dir="."
power_hook="${script_dir}/power-profile.sh"

send_notify() {
    command -v notify-send >/dev/null 2>&1 || return 0
    notify-send "$@" >/dev/null 2>&1 || true
}

case "$battery_state" in
    discharging)
        if (( previous > 20 && percent <= 20 )) && [[ -x "$power_hook" ]]; then
            "$power_hook" >/dev/null 2>&1 || true
        fi
        if (( previous >= 5 && percent < 5 )); then
            send_notify -u critical -i battery-empty "Battery critically low" "Battery is at ${percent}%. Save your work and plug in now."
        elif (( previous >= 10 && percent < 10 )); then
            send_notify -u critical -i battery-caution "Battery critical" "Battery is at ${percent}%. Plug in now."
        elif (( previous >= 20 && percent < 20 )); then
            send_notify -u normal -i battery-low "Battery low" "Battery is at ${percent}%."
        fi
        ;;
    charging|full|fully-charged)
        if (( previous <= 20 && percent > 20 )) && [[ -x "$power_hook" ]]; then
            "$power_hook" >/dev/null 2>&1 || true
        fi
        if (( previous < 100 && percent == 100 )); then
            send_notify -u low -i battery-full-charged "Battery full" "Battery reached 100%. You can unplug the charger."
        fi
        ;;
esac
