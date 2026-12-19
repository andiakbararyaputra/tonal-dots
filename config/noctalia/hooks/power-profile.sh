#!/usr/bin/env bash
# Run by Noctalia hooks (battery_discharging, battery_plugged), battery-threshold.sh, autostart.lua, and gamemode.lua.
# Selects a power profile from AC status, battery threshold, and gaming mode, skipping redundant changes.
set -euo pipefail

LOW_BATTERY_THRESHOLD=20
runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"
gamemode_file="$runtime_dir/tonal-gamemode-active"

read_sysfs() {
    REPLY=""
    [[ -r "$1" ]] && { IFS= read -r REPLY < "$1" || true; }
    return 0
}

sync_eco_mode() {
    local profile="$1"
    case "$profile" in
        power-saver|balanced|performance) ;;
        *) return 0 ;;
    esac
    if command -v hyprctl >/dev/null 2>&1; then
        hyprctl eval 'local m = package.loaded["config.ecomode"]; if m and m.sync_from_power then m.sync_from_power("'"$profile"'") end' >/dev/null 2>&1 || true
    fi
}

on_ac=""
bat_ac=""
battery_percent=""
if [[ "${NOCTALIA_BATTERY_PERCENT:-}" =~ ^[0-9]+$ ]]; then
    battery_percent="$NOCTALIA_BATTERY_PERCENT"
fi

for supply in /sys/class/power_supply/*; do
    [[ -d "$supply" ]] || continue
    read_sysfs "$supply/type"; stype="$REPLY"
    case "$stype" in
        Mains)
            read_sysfs "$supply/online"; online="$REPLY"
            if [[ "$online" == "1" ]]; then
                on_ac=1
            else
                on_ac="${on_ac:-0}"
            fi
            ;;
        USB*)
            read_sysfs "$supply/online"; online="$REPLY"
            read_sysfs "$supply/status"; status="$REPLY"
            if [[ "$online" == "1" && "$status" != "Not charging" ]]; then
                on_ac=1
            fi
            ;;
        Battery)
            if [[ "$bat_ac" != "1" ]]; then
                read_sysfs "$supply/status"; bstatus="$REPLY"
                case "$bstatus" in
                    Charging|Full) bat_ac=1 ;;
                    Discharging) bat_ac="${bat_ac:-0}" ;;
                esac
            fi
            if [[ -z "$battery_percent" ]]; then
                read_sysfs "$supply/capacity"; cap="$REPLY"
                [[ "$cap" =~ ^[0-9]+$ ]] && battery_percent="$cap"
            fi
            ;;
    esac
    [[ "$on_ac" == "1" || "$bat_ac" == "1" ]] && break
done

[[ "$on_ac" != "1" && -n "$bat_ac" ]] && on_ac="$bat_ac"

if [[ -z "$on_ac" ]]; then
    case "${NOCTALIA_BATTERY_STATE:-}" in
        charging|full|fully-charged|pending-charge) on_ac=1 ;;
        discharging) on_ac=0 ;;
        *) exit 0 ;;
    esac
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

get_power_profile
current="$REPLY"
if [[ "$current" != "$target" ]]; then
    noctalia msg power-set "$target" >/dev/null 2>&1 || powerprofilesctl set "$target" >/dev/null 2>&1 || true
fi

sync_eco_mode "$target"
