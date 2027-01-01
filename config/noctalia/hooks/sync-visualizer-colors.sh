#!/usr/bin/env bash
# Syncs desktop audio_visualizer colors with Noctalia's generated hypr/noctalia.lua palette.
set -euo pipefail

force=0
[[ "${1:-}" == "--force" ]] && force=1

hypr_colors="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/noctalia.lua"
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/noctalia"
cache_file="$state_dir/visualizer-colors"

[[ -r "$hypr_colors" ]] || exit 0

primary=""
secondary=""
while IFS= read -r line; do
    if [[ "$line" =~ ^local[[:space:]]+primary[[:space:]]*=[[:space:]]*\"rgb\(([0-9a-fA-F]{6})\)\" ]]; then
        primary="${BASH_REMATCH[1]}"
        [[ -n "$secondary" ]] && break
    elif [[ "$line" =~ ^local[[:space:]]+secondary[[:space:]]*=[[:space:]]*\"rgb\(([0-9a-fA-F]{6})\)\" ]]; then
        secondary="${BASH_REMATCH[1]}"
        [[ -n "$primary" ]] && break
    fi
done < "$hypr_colors"

[[ -n "$primary" && -n "$secondary" ]] || exit 0

c1="#${primary,,}54"
c2="#${secondary,,}45"
pair="${c1}:${c2}"

[[ -d "$state_dir" ]] || mkdir -p "$state_dir"
cached=""
[[ -r "$cache_file" ]] && { IFS= read -r cached < "$cache_file" || true; }
if (( force == 0 )) && [[ "$cached" == "$pair" ]]; then
    exit 0
fi

# Overlap Noctalia CLI client startups in parallel while daemon handles IPC sequentially.
for widget in audio_wave_edp audio_wave_hdmi; do
    noctalia msg config-set "desktop_widgets.widget.${widget}.settings.color_1" "$c1" >/dev/null 2>&1 &
    noctalia msg config-set "desktop_widgets.widget.${widget}.settings.color_2" "$c2" >/dev/null 2>&1 &
    if (( force == 1 )); then
        noctalia msg config-set "desktop_widgets.widget.${widget}.settings.show_wave" true >/dev/null 2>&1 &
    fi
done
wait || true

printf '%s\n' "$pair" > "${cache_file}.tmp" && mv -f "${cache_file}.tmp" "$cache_file"
