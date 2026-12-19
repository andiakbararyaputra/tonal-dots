#!/usr/bin/env bash
# Syncs contextual shell modes to the zero-polling deskclock:status bar widget.
set -euo pipefail

force=0
sync_eco=0
for arg in "$@"; do
    case "$arg" in
        --force) force=1 ;;
        --sync-eco) sync_eco=1 ;;
    esac
done

runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"
cache_file="$runtime_dir/tonal-status-payload"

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
power="${REPLY:-balanced}"

# Sync Hyprland Eco Mode before reading eco/lowhz state when triggered by power_profile_changed.
# ecomode.enter/leave call sync-status.sh without --sync-eco, preventing recursion.
if (( sync_eco == 1 )); then
    case "$power" in
        power-saver|balanced|performance)
            if command -v hyprctl >/dev/null 2>&1; then
                hyprctl eval 'local m = package.loaded["config.ecomode"]; if m and m.sync_from_power then m.sync_from_power("'"$power"'") end' >/dev/null 2>&1 || true
            fi
            ;;
    esac
fi

gaming=0
[[ -f "$runtime_dir/tonal-gamemode-active" ]] && gaming=1

caffeine=0
[[ -f "$runtime_dir/tonal-caffeine-active" ]] && caffeine=1

eco=0
[[ -f "$runtime_dir/tonal-eco-active" ]] && eco=1

dnd=0
if command -v noctalia >/dev/null 2>&1; then
    dnd_raw="$(noctalia msg notification-dnd-status 2>/dev/null || true)"
    [[ "${dnd_raw//[[:space:]]/}" == "on" ]] && dnd=1
fi

lowhz=0
if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    lowhz="$(hyprctl monitors -j 2>/dev/null | jq -r 'if any(.[]; .name == "eDP-1" and (.refreshRate < 54)) then "1" else "0" end' 2>/dev/null || echo 0)"
    [[ "$lowhz" == "1" ]] || lowhz=0
fi

payload="gaming=${gaming},dnd=${dnd},caffeine=${caffeine},lowhz=${lowhz},eco=${eco},power=${power}"

cached=""
[[ -r "$cache_file" ]] && { IFS= read -r cached < "$cache_file" || true; }
if (( force == 0 )) && [[ "$cached" == "$payload" ]]; then
    exit 0
fi

printf '%s\n' "$payload" > "${cache_file}.tmp" && mv -f "${cache_file}.tmp" "$cache_file"
if command -v noctalia >/dev/null 2>&1; then
    noctalia msg plugin andiakbar/deskclock:status all "set:${payload}" >/dev/null 2>&1 || true
fi
