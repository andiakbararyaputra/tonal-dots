#!/usr/bin/env bash
set -euo pipefail
command -v noctalia >/dev/null 2>&1 || exit 0
noctalia msg plugin andiakbar/deskclock:barswap all lock:1 >/dev/null 2>&1 || true
