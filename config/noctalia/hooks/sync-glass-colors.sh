#!/usr/bin/env bash
# Refreshes Hyprland's liquid glass tint & rim borders when Noctalia regenerates hypr/noctalia.lua.
set -euo pipefail
command -v hyprctl >/dev/null 2>&1 || exit 0
hyprctl eval 'require("config.glass").refresh()' >/dev/null 2>&1 || true
