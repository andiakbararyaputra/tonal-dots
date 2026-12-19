#!/usr/bin/env bash
# Keeps a list of PIDs that are playing media (MPRIS "Playing" or an uncorked audio stream),
# read by config/autopip.lua, which is notified through hyprctl whenever the list changes.
set -u

out="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr-pip-playing"

exec 9>"$out.lock"
flock -n 9 || exit 0

# Only rewrite and notify when the combined list actually changes
merge() {
    {
        flock 8
        local new
        new=$(cat "$out.mpris" "$out.audio" 2>/dev/null | sort -un)
        [[ -f $out && $new == "$(<"$out")" ]] && return
        printf '%s\n' "$new" >"$out.tmp" && mv -f "$out.tmp" "$out"
        hyprctl eval 'local m = package.loaded["config.autopip"]; if m and m.playing_changed then m.playing_changed() end' \
            >/dev/null 2>&1
    } 8>"$out.merge.lock"
}

push_media() {
    local media="${1:-}" media_info="${2:-}"
    if [[ ! -f "$out.media" || "$(<"$out.media")" != "$media" ]]; then
        printf '%s' "$media" >"$out.media.tmp" && mv -f "$out.media.tmp" "$out.media"
        command -v noctalia >/dev/null 2>&1 &&
            noctalia msg plugin andiakbar/deskclock:barswap all "media:${media}" >/dev/null 2>&1 || true
    fi
    if [[ ! -f "$out.media_info" || "$(<"$out.media_info")" != "$media_info" ]]; then
        printf '%s' "$media_info" >"$out.media_info.tmp" && mv -f "$out.media_info.tmp" "$out.media_info"
        command -v noctalia >/dev/null 2>&1 &&
            noctalia msg plugin andiakbar/deskclock:barswap all "media_info:${media_info}" >/dev/null 2>&1 || true
    fi
}

resolve_art() {
    local art_url="${1:-}" art_path=""
    [[ -n "$art_url" ]] || return 0
    if [[ "$art_url" == file://* ]]; then
        art_path="${art_url#file://}"
        if [[ "$art_path" == localhost/* ]]; then
            art_path="${art_path#localhost}"
        fi
        if [[ "$art_path" == *%* ]] && command -v python3 >/dev/null 2>&1; then
            art_path=$(python3 -c 'import sys, urllib.parse; print(urllib.parse.unquote(sys.argv[1]), end="")' "$art_path" 2>/dev/null) || return 0
        fi
        [[ -r "$art_path" ]] && printf '%s' "$art_path"
    elif [[ "$art_url" == http://* || "$art_url" == https://* ]]; then
        command -v curl >/dev/null 2>&1 || return 0
        if [[ -f "$out.art.url" && -s "$out.art" && "$(<"$out.art.url")" == "$art_url" ]]; then
            printf '%s' "$out.art"
            return 0
        fi
        rm -f "$out.art.tmp"
        if curl -fsSL --max-time 3 --max-filesize 2097152 -o "$out.art.tmp" "$art_url" 2>/dev/null && [[ -s "$out.art.tmp" ]]; then
            mv -f "$out.art.tmp" "$out.art"
            printf '%s' "$art_url" >"$out.art.url.tmp" && mv -f "$out.art.url.tmp" "$out.art.url"
            printf '%s' "$out.art"
        else
            rm -f "$out.art.tmp" "$out.art.url"
        fi
    fi
}

extract_media() {
    local player="$1" meta parsed legacy title artist art_url art_path="" info=""
    command -v jq >/dev/null 2>&1 || return 0
    meta=$(busctl --user get-property --json=short "$player" /org/mpris/MediaPlayer2 \
        org.mpris.MediaPlayer2.Player Metadata 2>/dev/null) || return 0
    parsed=$(printf '%s' "$meta" | jq -r '
        def clean: tostring | gsub("[\\r\\n\\t]+"; " ") | sub("^ +"; "") | sub(" +$"; "");
        def trunc($n): if length > $n then .[:($n - 1)] + "…" else . end;
        .data as $d |
        ((($d["xesam:artist"].data) | if type == "array" then map(select(length > 0)) | join(", ") elif type == "string" then . else "" end) // "" | clean) as $a |
        (($d["xesam:title"].data // "") | clean) as $t |
        (($d["mpris:artUrl"].data // "") | clean) as $u |
        (if $t != "" and $a != "" then "\($t) · \($a)" elif $t != "" then $t else "" end | trunc(46)) as $legacy |
        $legacy, ($t | trunc(46)), ($a | trunc(42)), $u
    ' 2>/dev/null) || return 0
    {
        IFS= read -r legacy || true
        IFS= read -r title || true
        IFS= read -r artist || true
        IFS= read -r art_url || true
    } <<<"$parsed"
    if [[ -n "$title" ]]; then
        art_path=$(resolve_art "$art_url")
        info=$(jq -cn --arg title "$title" --arg artist "$artist" --arg art "$art_path" \
            '{title: $title, artist: $artist, art: $art}' 2>/dev/null) || info=""
    fi
    printf '%s\n%s' "$legacy" "$info"
}

mpris_scan() {
    local name status pid media="" media_info="" extracted
    while read -r name _; do
        [[ $name == org.mpris.MediaPlayer2.* ]] || continue
        status=$(busctl --user get-property "$name" /org/mpris/MediaPlayer2 \
            org.mpris.MediaPlayer2.Player PlaybackStatus 2>/dev/null) || continue
        [[ $status == 's "Playing"' ]] || continue
        if [[ -z "$media_info" ]]; then
            extracted=$(extract_media "$name")
            {
                IFS= read -r media || true
                IFS= read -r media_info || true
            } <<<"$extracted"
        fi
        pid=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus \
            org.freedesktop.DBus GetConnectionUnixProcessID s "$name" 2>/dev/null) || continue
        echo "${pid#u }"
    done < <(busctl --user list --acquired --no-legend --no-pager 2>/dev/null) >"$out.mpris.tmp"
    mv -f "$out.mpris.tmp" "$out.mpris"
    push_media "$media" "$media_info"
}

# Chromium/Electron play audio from a helper process; also report its ancestors running the same binary
with_parents() {
    local pid=$1 exe k v ppid
    exe=$(readlink "/proc/$pid/exe" 2>/dev/null) || return
    while ((pid > 1)); do
        echo "$pid"
        [[ -r "/proc/$pid/status" ]] || break
        ppid=
        while read -r k v; do [[ $k == PPid: ]] && ppid=$v && break; done <"/proc/$pid/status"
        [[ -n $ppid && $(readlink "/proc/$ppid/exe" 2>/dev/null) == "$exe" ]] || break
        pid=$ppid
    done
}

audio_scan() {
    local pid
    for pid in $(jq -rn \
        --argjson s "$(pactl -f json list sink-inputs 2>/dev/null || echo '[]')" \
        --argjson c "$(pactl -f json list clients 2>/dev/null || echo '[]')" \
        '($c | map({ key: (.index | tostring), value: (.properties["application.process.id"] // .properties["pipewire.sec.pid"]) })
          | from_entries) as $pids
         | $s[] | select(.corked == false) | $pids[.client | tostring] // empty' 2>/dev/null); do
        with_parents "$pid"
    done >"$out.audio.tmp"
    mv -f "$out.audio.tmp" "$out.audio"
}

# Players without MPRIS (Nuvio, plain mpv) still cork their audio stream when paused
audio_watch() {
    local line
    while true; do
        audio_scan
        merge
        while read -r line; do
            [[ $line == *"Event 'new' on sink-input"* || $line == *"Event 'remove' on sink-input"* || $line == *"Event 'change' on sink-input"* ]] || continue
            # Coalesce bursts of events into one scan
            while read -r -t 0.2 _; do :; done
            audio_scan
            merge
        done < <(pactl subscribe 2>/dev/null)
        sleep 2
    done
}

mpris_watch() {
    while true; do
        mpris_scan
        merge
        while read -r _; do
            while read -r -t 0.2 _; do :; done
            mpris_scan
            merge
        done < <(busctl --user monitor --json=short \
            --match "type='signal',interface='org.freedesktop.DBus.Properties',member='PropertiesChanged',path='/org/mpris/MediaPlayer2',arg0='org.mpris.MediaPlayer2.Player'" \
            --match "type='signal',sender='org.freedesktop.DBus',member='NameOwnerChanged',arg0namespace='org.mpris.MediaPlayer2'" \
            2>/dev/null)
        sleep 2
    done
}

rm -f "$out.audio"
# Watchers run in the background so the trap fires immediately (bash defers it during foreground jobs)
trap 'trap - TERM INT HUP; kill 0 2>/dev/null' TERM INT HUP
if command -v pactl >/dev/null && command -v jq >/dev/null; then
    audio_watch &
fi
mpris_watch &
wait
