#!/usr/bin/env bash
# Run by Noctalia hooks (battery_discharging, battery_plugged), battery-threshold.sh, autostart.lua, and gamemode.lua.
# Selects a power profile from AC status, battery threshold, and gaming mode, skipping redundant changes.
set -euo pipefail

LOW_BATTERY_THRESHOLD=20
runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"
gamemode_file="$runtime_dir/tonal-gamemode-active"

on_ac=""
for supply in /sys/class/power_supply/*; do
    [[ -d "$supply" ]] || continue
    stype="$(cat "$supply/type" 2>/dev/null || true)"
    online="$(cat "$supply/online" 2>/dev/null || true)"
    status="$(cat "$supply/status" 2>/dev/null || true)"

    if [[ "$stype" == "Mains" ]]; then
        if [[ "$online" == "1" ]]; then
            on_ac=1
            break
        fi
        on_ac="${on_ac:-0}"
    elif [[ "$stype" == USB* && "$online" == "1" && "$status" != "Not charging" ]]; then
        on_ac=1
        break
    fi
done

if [[ "$on_ac" != "1" ]]; then
    for supply in /sys/class/power_supply/*; do
        [[ -d "$supply" ]] || continue
        [[ "$(cat "$supply/type" 2>/dev/null || true)" == "Battery" ]] || continue
        bstatus="$(cat "$supply/status" 2>/dev/null || true)"
        case "$bstatus" in
            Charging|Full)
                on_ac=1
                break
                ;;
            Discharging)
                on_ac=0
                ;;
        esac
    done
fi

if [[ -z "$on_ac" ]]; then
    case "${NOCTALIA_BATTERY_STATE:-}" in
        charging|full|fully-charged|pending-charge) on_ac=1 ;;
        discharging) on_ac=0 ;;
        *) exit 0 ;;
    esac
fi

battery_percent=""
if [[ "${NOCTALIA_BATTERY_PERCENT:-}" =~ ^[0-9]+$ ]]; then
    battery_percent="$NOCTALIA_BATTERY_PERCENT"
else
    for supply in /sys/class/power_supply/*; do
        [[ -d "$supply" ]] || continue
        [[ "$(cat "$supply/type" 2>/dev/null || true)" == "Battery" ]] || continue
        cap="$(cat "$supply/capacity" 2>/dev/null || true)"
        if [[ "$cap" =~ ^[0-9]+$ ]]; then
            battery_percent="$cap"
            break
        fi
    done
fi

if [[ -f "$gamemode_file" ]]; then
    if [[ "$on_ac" == "1" ]]; then
        target="performance"
    else
        target="balanced"
    fi
else
    if [[ "$on_ac" == "1" ]]; then
        target="balanced"
    elif [[ "$battery_percent" =~ ^[0-9]+$ ]] && (( battery_percent <= LOW_BATTERY_THRESHOLD )); then
        target="power-saver"
    else
        target="balanced"
    fi
fi

current="$(powerprofilesctl get 2>/dev/null || true)"
[[ "$current" == "$target" ]] && exit 0

noctalia msg power-set "$target" >/dev/null 2>&1 || powerprofilesctl set "$target" >/dev/null 2>&1 || true
