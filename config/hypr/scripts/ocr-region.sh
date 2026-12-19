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
langs="$(tesseract --list-langs 2>/dev/null || true)"
if [[ $'\n'"$langs"$'\n' == *$'\nind\n'* ]]; then
    lang="eng+ind"
fi

raw="$(grim -g "$region" - 2>/dev/null | tesseract stdin stdout -l "$lang" --psm 6 2>/dev/null || true)"

# Strip trailing whitespace/blank lines while preserving internal line breaks.
text=""
if [[ -n "$raw" ]]; then
    lines=()
    last_nonempty=0
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%"${line##*[![:space:]]}"}"
        lines+=("$line")
        [[ -n "$line" ]] && last_nonempty=${#lines[@]}
    done <<< "$raw"
    for (( i = 0; i < last_nonempty; i++ )); do
        (( i > 0 )) && text+=$'\n'
        text+="${lines[$i]}"
    done
fi

if [[ -z "$text" ]]; then
    osd "OCR: No text found"
    exit 0
fi

printf '%s' "$text" | wl-copy

word_arr=()
IFS=$' \t\n\r\f\v' read -r -d '' -a word_arr <<< "$text" || true
words=${#word_arr[@]}
chars=${#text}
word_label="words"
[[ "$words" == "1" ]] && word_label="word"

osd "OCR: ${words} ${word_label} (${chars} chars)"
