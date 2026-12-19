#!/usr/bin/env bash
# Zero-daemon region OCR: select region -> grim -> tesseract -> wl-copy + Noctalia OSD.
set -euo pipefail

osd() {
    local msg="$1"
    if command -v noctalia >/dev/null 2>&1; then
        noctalia msg osd-show clipboard-text "$msg" >/dev/null 2>&1 || true
    fi
}

for cmd in slurp grim tesseract wl-copy; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        osd "OCR: Missing ${cmd}"
        exit 1
    fi
done

if ! region="$(slurp 2>/dev/null)" || [[ -z "$region" ]]; then
    exit 0
fi

lang="eng"
if tesseract --list-langs 2>/dev/null | grep -qx 'ind'; then
    lang="eng+ind"
fi

raw="$(grim -g "$region" - 2>/dev/null | tesseract stdin stdout -l "$lang" --psm 6 2>/dev/null || true)"

# Strip trailing whitespace/blank lines while preserving internal line breaks.
text="$(printf '%s' "$raw" | sed -e 's/[[:space:]]*$//' | awk '{ lines[NR]=$0; if ($0 != "") last=NR } END { for (i=1; i<=last; i++) print lines[i] }')"

if [[ -z "$text" ]]; then
    osd "OCR: No text found"
    exit 0
fi

printf '%s' "$text" | wl-copy

words="$(printf '%s\n' "$text" | wc -w | tr -d ' ')"
chars="$(printf '%s' "$text" | wc -m | tr -d ' ')"
word_label="words"
[[ "$words" == "1" ]] && word_label="word"

osd "OCR: ${words} ${word_label} (${chars} chars)"
