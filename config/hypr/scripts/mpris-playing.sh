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
    local media="${1:-}"
    if [[ -f "$out.media" && "$(<"$out.media")" == "$media" ]]; then
        return 0
    fi
    printf '%s' "$media" >"$out.media.tmp" && mv -f "$out.media.tmp" "$out.media"
    command -v noctalia >/dev/null 2>&1 &&
        noctalia msg plugin andiakbar/deskclock:barswap all "media:${media}" >/dev/null 2>&1 || true
}

format_media() {
    local player="$1" meta raw
    command -v jq >/dev/null 2>&1 || return 0
    meta=$(busctl --user get-property --json=short "$player" /org/mpris/MediaPlayer2 \
        org.mpris.MediaPlayer2.Player Metadata 2>/dev/null) || return 0
    raw=$(printf '%s' "$meta" | jq -r '
        .data |
        ((.["xesam:artist"].data | if type == "array" then map(select(length > 0)) | join(", ") elif type == "string" then . else "" end) // "") as $a |
        (.["xesam:title"].data // "") as $t |
        if $t != "" and $a != "" then "\($t) · \($a)"
        elif $t != "" then $t
        else "" end
    ' 2>/dev/null) || return 0
    raw="${raw//$'\r'/ }"
    raw="${raw//$'\n'/ }"
    raw="${raw//$'\t'/ }"
    raw="${raw#"${raw%%[![:space:]]*}"}"
    raw="${raw%"${raw##*[![:space:]]}"}"
    if (( ${#raw} > 46 )); then
        raw="${raw:0:45}…"
    fi
    printf '%s' "$raw"
}

mpris_scan() {
    local name status pid media=""
    while read -r name _; do
        [[ $name == org.mpris.MediaPlayer2.* ]] || continue
        status=$(busctl --user get-property "$name" /org/mpris/MediaPlayer2 \
            org.mpris.MediaPlayer2.Player PlaybackStatus 2>/dev/null) || continue
        [[ $status == 's "Playing"' ]] || continue
        if [[ -z "$media" ]]; then
            media="$(format_media "$name")"
        fi
        pid=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus \
            org.freedesktop.DBus GetConnectionUnixProcessID s "$name" 2>/dev/null) || continue
        echo "${pid#u }"
    done < <(busctl --user list --acquired --no-legend --no-pager 2>/dev/null) >"$out.mpris.tmp"
    mv -f "$out.mpris.tmp" "$out.mpris"
    push_media "$media"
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
