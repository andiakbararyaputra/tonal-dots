#!/usr/bin/env bash
# Prints an icon file path for an app name / desktop id / icon name, or nothing.
set -uo pipefail

name="${1:-}"
name="${name#file://}"
[[ -n "$name" ]] || exit 0
[[ "$name" == /* && -f "$name" ]] && { printf '%s\n' "$name"; exit 0; }

cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}"
cache_file="$cache_dir/tonal-icon-cache.tsv"

# Fast-path persistent lookup (self-healing if a cached icon file disappears).
if [[ "$name" != *$'\t'* && "$name" != *$'\n'* && -r "$cache_file" ]]; then
    while IFS=$'\t' read -r ck cp; do
        if [[ "$ck" == "$name" ]]; then
            if [[ -n "$cp" && -f "$cp" ]]; then
                printf '%s\n' "$cp"
                exit 0
            fi
            break
        fi
    done < "$cache_file"
fi

emit_and_cache() {
    local resolved="$1"
    printf '%s\n' "$resolved"
    if [[ "$name" != *$'\t'* && "$name" != *$'\n'* && "$resolved" != *$'\t'* && "$resolved" != *$'\n'* ]]; then
        [[ -d "$cache_dir" ]] || mkdir -p "$cache_dir" 2>/dev/null || true
        if [[ -d "$cache_dir" ]]; then
            local -a kept=()
            local ck cp
            if [[ -r "$cache_file" ]]; then
                while IFS=$'\t' read -r ck cp; do
                    [[ -n "$ck" && "$ck" != "$name" && -n "$cp" ]] && kept+=("${ck}"$'\t'"${cp}")
                done < "$cache_file"
            fi
            local count=${#kept[@]}
            local start=0
            (( count >= 256 )) && start=$(( count - 255 ))
            {
                for ((i = start; i < count; i++)); do
                    printf '%s\n' "${kept[i]}"
                done
                printf '%s\t%s\n' "$name" "$resolved"
            } > "${cache_file}.tmp.$$" 2>/dev/null && mv -f "${cache_file}.tmp.$$" "$cache_file" 2>/dev/null || rm -f "${cache_file}.tmp.$$" 2>/dev/null
        fi
    fi
    exit 0
}

lower="${name,,}"
icon="$lower"
appdirs=()
for d in "$HOME/.local/share/applications" /usr/share/applications /var/lib/flatpak/exports/share/applications "$HOME/.local/share/flatpak/exports/share/applications"; do
    [[ -d "$d" ]] && appdirs+=("$d")
done

desktop=""
for d in "${appdirs[@]}"; do
    if [[ -f "$d/$name.desktop" ]]; then
        desktop="$d/$name.desktop"
        break
    fi
    if [[ "$lower" != "$name" && -f "$d/$lower.desktop" ]]; then
        desktop="$d/$lower.desktop"
        break
    fi
done
if [[ -z "$desktop" ]] && ((${#appdirs[@]} > 0)); then
    wm_match="startupwmclass=$lower"
    nm_match="name=$lower"
    while IFS= read -r candidate; do
        [[ -r "$candidate" ]] || continue
        matched=0
        cand_icon=""
        while IFS= read -r line || [[ -n "$line" ]]; do
            if [[ -z "$cand_icon" && "$line" == Icon=* ]]; then
                cand_icon="${line#Icon=}"
            fi
            if ((matched == 0)); then
                lc="${line,,}"
                if [[ "$lc" == "$wm_match" || "$lc" == "$nm_match" ]]; then
                    matched=1
                fi
            fi
            if ((matched == 1)) && [[ -n "$cand_icon" ]]; then
                break
            fi
        done < "$candidate"
        if ((matched == 1)); then
            desktop="$candidate"
            [[ -n "$cand_icon" ]] && icon="$cand_icon"
            break
        fi
    done < <(grep -rilF --include='*.desktop' -e "StartupWMClass=$name" -e "Name=$name" "${appdirs[@]}" 2>/dev/null)
elif [[ -n "$desktop" ]]; then
    found=""
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" == Icon=* ]]; then
            found="${line#Icon=}"
            break
        fi
    done < "$desktop"
    [[ -n "$found" ]] && icon="$found"
fi

icon="${icon%$'\r'}"
[[ "$icon" == /* && -f "$icon" ]] && emit_and_cache "$icon"
icon="${icon%.png}"
icon="${icon%.svg}"

for theme in Papirus-Dark Papirus hicolor breeze Adwaita; do
    for base in "$HOME/.local/share/icons" /usr/share/icons; do
        dir="$base/$theme"
        [[ -d "$dir" ]] || continue
        for size in 48x48 64x64 scalable 32x32 128x128 256x256; do
            appsdir="$dir/$size/apps"
            [[ -d "$appsdir" ]] || continue
            for f in "$appsdir/$icon.svg" "$appsdir/$icon.png"; do
                [[ -f "$f" ]] && emit_and_cache "$f"
            done
        done
    done
done

for f in "/usr/share/pixmaps/$icon.svg" "/usr/share/pixmaps/$icon.png"; do
    [[ -f "$f" ]] && emit_and_cache "$f"
done
