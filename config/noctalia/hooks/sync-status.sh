#!/usr/bin/env bash
# Syncs contextual shell modes to the zero-polling deskclock:status bar widget.
set -euo pipefail

force=0
[[ "${1:-}" == "--force" ]] && force=1

runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"
cache_file="$runtime_dir/tonal-status-payload"

gaming=0
[[ -f "$runtime_dir/tonal-gamemode-active" ]] && gaming=1

caffeine=0
[[ -f "$runtime_dir/tonal-caffeine-active" ]] && caffeine=1

power="balanced"
if command -v powerprofilesctl >/dev/null 2>&1; then
    power="$(powerprofilesctl get 2>/dev/null || echo balanced)"
    [[ -n "$power" ]] || power="balanced"
fi

dnd=0
if command -v noctalia >/dev/null 2>&1; then
    dnd_raw="$(noctalia msg notification-dnd-status 2>/dev/null | tr -d '[:space:]' || true)"
    [[ "$dnd_raw" == "on" ]] && dnd=1
fi

lowhz=0
if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    lowhz="$(hyprctl monitors -j 2>/dev/null | jq -r 'if any(.[]; .name == "eDP-1" and (.refreshRate < 54)) then "1" else "0" end' 2>/dev/null || echo 0)"
    [[ "$lowhz" == "1" ]] || lowhz=0
fi

payload="gaming=${gaming},dnd=${dnd},caffeine=${caffeine},lowhz=${lowhz},power=${power}"

if (( force == 0 )) && [[ -r "$cache_file" ]] && [[ "$(<"$cache_file")" == "$payload" ]]; then
    exit 0
fi

printf '%s\n' "$payload" > "${cache_file}.tmp" && mv -f "${cache_file}.tmp" "$cache_file"
if command -v noctalia >/dev/null 2>&1; then
    noctalia msg plugin andiakbar/deskclock:status all "set:${payload}" >/dev/null 2>&1 || true
fi
