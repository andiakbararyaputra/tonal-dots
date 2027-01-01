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

# Coalesce overlapping startup/hook runs without dropping explicit --force or --sync-eco syncs.
exec 8>"$runtime_dir/tonal-sync-status.lock"
if (( force == 1 || sync_eco == 1 )); then
    flock 8
else
    flock -n 8 || exit 0
fi

get_power_profile() {
    local out=""
    REPLY=""
    case "${NOCTALIA_POWER_PROFILE:-}" in
        power-saver|balanced|performance)
            REPLY="$NOCTALIA_POWER_PROFILE"
            return 0
            ;;
    esac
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

has_hyprctl=0
command -v hyprctl >/dev/null 2>&1 && has_hyprctl=1
has_noctalia=0
command -v noctalia >/dev/null 2>&1 && has_noctalia=1

# Sync Hyprland Eco Mode before reading eco/lowhz state when triggered by power_profile_changed.
# ecomode.enter/leave call sync-status.sh without --sync-eco, preventing recursion.
if (( sync_eco == 1 && has_hyprctl == 1 )); then
    case "$power" in
        power-saver|balanced|performance)
            hyprctl eval 'local m = package.loaded["config.ecomode"]; if m and m.sync_from_power then m.sync_from_power("'"$power"'") end' >/dev/null 2>&1 || true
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
if [[ "${TONAL_KNOWN_DND:-}" == "0" || "${TONAL_KNOWN_DND:-}" == "1" ]]; then
    dnd="$TONAL_KNOWN_DND"
elif (( has_noctalia == 1 )); then
    dnd_raw="$(noctalia msg notification-dnd-status 2>/dev/null || true)"
    [[ "${dnd_raw//[[:space:]]/}" == "on" ]] && dnd=1
fi

lowhz=0
if [[ "${TONAL_KNOWN_LOWHZ:-}" == "0" || "${TONAL_KNOWN_LOWHZ:-}" == "1" ]]; then
    lowhz="$TONAL_KNOWN_LOWHZ"
elif (( has_hyprctl == 1 )); then
    mon_out="$(hyprctl monitors 2>/dev/null || true)"
    in_edp=0
    while IFS= read -r line; do
        if [[ "$line" == "Monitor eDP-1 ("* ]]; then
            in_edp=1
        elif (( in_edp == 1 )); then
            if [[ "$line" =~ @([0-9]+)(\.[0-9]+)?[[:space:]]+at[[:space:]] ]]; then
                (( 10#${BASH_REMATCH[1]} < 54 )) && lowhz=1
                break
            elif [[ "$line" == "Monitor "* ]]; then
                break
            fi
        fi
    done <<< "$mon_out"
fi

payload="gaming=${gaming},dnd=${dnd},caffeine=${caffeine},lowhz=${lowhz},eco=${eco},power=${power}"

cached=""
[[ -r "$cache_file" ]] && { IFS= read -r cached < "$cache_file" || true; }
if (( force == 0 )) && [[ "$cached" == "$payload" ]]; then
    exit 0
fi

printf '%s\n' "$payload" > "${cache_file}.tmp" && mv -f "${cache_file}.tmp" "$cache_file"
if (( has_noctalia == 1 )); then
    noctalia msg plugin andiakbar/deskclock:status all "set:${payload}" >/dev/null 2>&1 || true
fi
