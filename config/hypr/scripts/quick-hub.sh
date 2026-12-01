#!/usr/bin/env bash
# Zero-daemon Quick Hub powered by Noctalia's built-in dmenu launcher.
set -euo pipefail

runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"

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

format_keybinds() {
    python3 - <<'PY'
import json
import re
import subprocess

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


raw_json = subprocess.check_output(["hyprctl", "binds", "-j"], text=True)
binds = json.loads(raw_json)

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
esac

power_profile="$(powerprofilesctl get 2>/dev/null || echo unknown)"
dnd_status="$(noctalia msg notification-dnd-status 2>/dev/null || echo off)"
theme_mode="$(noctalia msg theme-mode-get 2>/dev/null || echo dark)"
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
        "Power Profile [$power_profile] — Cycle" \
        "Gaming Mode [$gamemode_status] — Toggle" \
        "Liquid Glass [$glass_status] — Toggle" \
        "Do Not Disturb [$dnd_status] — Toggle" \
        "Caffeine — Toggle" \
        "Night Light — Toggle" \
        "Theme Mode [$theme_mode] — Toggle" \
        "Audio Output — Switch Sink" \
        "Keybind Cheatsheet — Browse Shortcuts" |
        noctalia dmenu -p "Quick Hub" || true
)"

[[ -n "$choice" ]] || exit 0

case "$choice" in
    "Power Profile "*)  noctalia msg power-cycle ;;
    "Gaming Mode "*)    hyprctl eval 'require("config.gamemode").toggle()' >/dev/null ;;
    "Liquid Glass "*)   hyprctl eval 'require("config.glass").toggle()' >/dev/null ;;
    "Do Not Disturb "*) noctalia msg notification-dnd-toggle ;;
    "Caffeine "*)       noctalia msg caffeine-toggle ;;
    "Night Light "*)    noctalia msg nightlight-force-toggle ;;
    "Theme Mode "*)     noctalia msg theme-mode-toggle ;;
    "Audio Output "*)   switch_audio_sink ;;
    "Keybind Cheatsheet "*) show_keybinds ;;
esac
