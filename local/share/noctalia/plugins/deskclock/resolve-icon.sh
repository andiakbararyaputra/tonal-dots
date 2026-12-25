#!/usr/bin/env bash
# Prints an icon file path for an app name / desktop id / icon name, or nothing.
set -uo pipefail

name="${1:-}"
name="${name#file://}"
[[ -n "$name" ]] || exit 0
[[ "$name" == /* && -f "$name" ]] && { printf '%s\n' "$name"; exit 0; }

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
[[ "$icon" == /* && -f "$icon" ]] && { printf '%s\n' "$icon"; exit 0; }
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
                [[ -f "$f" ]] && { printf '%s\n' "$f"; exit 0; }
            done
        done
    done
done

for f in "/usr/share/pixmaps/$icon.svg" "/usr/share/pixmaps/$icon.png"; do
    [[ -f "$f" ]] && { printf '%s\n' "$f"; exit 0; }
done
