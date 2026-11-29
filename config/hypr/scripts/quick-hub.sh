#!/usr/bin/env bash
# Zero-daemon Quick Hub powered by Noctalia's built-in dmenu launcher.
set -euo pipefail

runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"
hypr_dir="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/config"

power_profile="$(powerprofilesctl get 2>/dev/null || echo unknown)"
dnd_status="$(noctalia msg notification-dnd-status 2>/dev/null || echo off)"
theme_mode="$(noctalia msg theme-mode-get 2>/dev/null || echo dark)"
if [[ -f "$runtime_dir/tonal-gamemode-active" ]]; then
    gamemode_status="on"
else
    gamemode_status="off"
fi

choice="$(
    printf '%s\n' \
        "Power Profile [$power_profile] — Cycle" \
        "Gaming Mode [$gamemode_status] — Toggle" \
        "Do Not Disturb [$dnd_status] — Toggle" \
        "Caffeine — Toggle" \
        "Night Light — Toggle" \
        "Theme Mode [$theme_mode] — Toggle" \
        "Audio Output — Switch Sink" \
        "Keybind Cheatsheet — Browse Shortcuts" |
        noctalia dmenu -p "Quick Hub" || true
)"

[[ -n "$choice" ]] || exit 0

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

show_keybinds() {
    python3 - "$hypr_dir/binds.lua" "$hypr_dir/autopip.lua" <<'PY' | noctalia dmenu -p "Keybinds" >/dev/null || true
import pathlib, re, sys

vars_map = {
    "mainMod": "SUPER",
    "TERMINAL": "Terminal",
    "FILE_MANAGER": "File Manager",
    "BROWSER": "Browser",
    "EDITOR": "Editor",
    "CALCULATOR": "Calculator",
}

def clean_expr(expr: str) -> str:
    expr = expr.replace('mainMod .. " + ', '"SUPER + ')
    expr = re.sub(r'\s*\.\.\s*', '', expr)
    return expr.strip().strip('"')

def describe(action: str, comment: str) -> str:
    if comment:
        return comment.strip()
    m = re.search(r'panel-toggle\s+([a-z-]+(?:\s+[/a-z-]+)?)', action)
    if m:
        return "Toggle " + m.group(1)
    m = re.search(r'noctCall\s*\.\.\s*"([^"]+)"', action)
    if m:
        return m.group(1)
    m = re.search(r'launchPrefix\s*\.\.\s*([A-Z_]+)', action)
    if m:
        return "Launch " + vars_map.get(m.group(1), m.group(1))
    m = re.search(r'hl\.dsp\.([a-zA-Z0-9_.]+)\((.*)\)', action)
    if m:
        return f"{m.group(1)}({m.group(2).strip()})"
    return action.strip()

entries = []
for path_str in sys.argv[1:]:
    p = pathlib.Path(path_str)
    if not p.is_file():
        continue
    for raw in p.read_text(errors="replace").splitlines():
        line = raw.strip()
        if not line.startswith("hl.bind("):
            continue
        comment = ""
        if " -- " in line:
            code_part, comment = line.split(" -- ", 1)
        else:
            code_part = line
        m = re.match(r'^hl\.bind\(([^,]+),\s*(.+?)(?:,\s*\{.*\})?\)$', code_part.strip())
        if not m:
            continue
        keys = clean_expr(m.group(1))
        if "i % 10" in keys or "key" in keys:
            continue
        desc = describe(m.group(2), comment)
        entries.append(f"{keys:<28} — {desc}")

print("\n".join(entries))
PY
}

case "$choice" in
    "Power Profile "*)  noctalia msg power-cycle ;;
    "Gaming Mode "*)    hyprctl eval 'require("config.gamemode").toggle()' >/dev/null ;;
    "Do Not Disturb "*) noctalia msg notification-dnd-toggle ;;
    "Caffeine "*)       noctalia msg caffeine-toggle ;;
    "Night Light "*)    noctalia msg nightlight-force-toggle ;;
    "Theme Mode "*)     noctalia msg theme-mode-toggle ;;
    "Audio Output "*)   switch_audio_sink ;;
    "Keybind Cheatsheet "*) show_keybinds ;;
esac
