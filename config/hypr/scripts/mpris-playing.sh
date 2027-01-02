#!/usr/bin/env bash
# Keeps a list of PIDs that are playing media (MPRIS "Playing" or an uncorked audio stream),
# read by config/autopip.lua, which is notified through hyprctl whenever the list changes.
set -u

out="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr-pip-playing"

exec 9>"$out.lock"
flock -n 9 || exit 0

HAS_NOCTALIA=0; command -v noctalia >/dev/null 2>&1 && HAS_NOCTALIA=1
HAS_JQ=0;       command -v jq       >/dev/null 2>&1 && HAS_JQ=1
HAS_CURL=0;     command -v curl     >/dev/null 2>&1 && HAS_CURL=1
HAS_PACTL=0;    command -v pactl    >/dev/null 2>&1 && HAS_PACTL=1
HAS_BUSCTL=0;   command -v busctl   >/dev/null 2>&1 && HAS_BUSCTL=1

read_all() {
    REPLY=""
    if [[ -r "$1" ]]; then
        IFS= read -r -d '' REPLY < "$1" || true
    fi
    return 0
}

sorted_keys_into() {
    local -n _sk_dst="$1"
    local -n _sk_map="$2"
    local -a _arr=("${!_sk_map[@]}")
    local _n=${#_arr[@]} _i _j _key
    if ((_n == 0)); then
        _sk_dst=""
        return 0
    fi
    # Numeric insertion sort (typically 1-5 PIDs); zero external forks.
    for ((_i = 1; _i < _n; _i++)); do
        _key="${_arr[_i]}"
        _j=$((_i - 1))
        while ((_j >= 0 && _arr[_j] > _key)); do
            _arr[_j + 1]="${_arr[_j]}"
            _j=$((_j - 1))
        done
        _arr[_j + 1]="$_key"
    done
    local IFS=$'\n'
    _sk_dst="${_arr[*]}"
}

# Only rewrite and notify when the combined list actually changes
merge() {
    local -A combined=()
    local f line new="" cur=""
    for f in "$out.mpris" "$out.audio"; do
        [[ -s "$f" ]] || continue
        while IFS= read -r line || [[ -n "$line" ]]; do
            [[ "$line" =~ ^[0-9]+$ ]] && combined["$line"]=1
        done < "$f"
    done
    sorted_keys_into new combined
    if [[ -f "$out" ]]; then
        read_all "$out"
        cur="${REPLY%$'\n'}"
        [[ "$new" == "$cur" ]] && return 0
    fi
    if [[ -n "$new" ]]; then
        printf '%s\n' "$new" >"$out.tmp"
    else
        : >"$out.tmp"
    fi
    mv -f "$out.tmp" "$out"
    hyprctl eval 'local m = package.loaded["config.autopip"]; if m and m.playing_changed then m.playing_changed() end' \
        >/dev/null 2>&1 || true
}

push_media() {
    local media="${1:-}" media_info="${2:-}" need_ipc=0
    if ((media_initialized == 0)) || [[ "$media" != "$last_media" ]]; then
        read_all "$out.media"
        if [[ ! -f "$out.media" || "$REPLY" != "$media" ]]; then
            printf '%s' "$media" >"$out.media.tmp" && mv -f "$out.media.tmp" "$out.media"
            need_ipc=1
        fi
        last_media="$media"
    fi
    if ((media_initialized == 0)) || [[ "$media_info" != "$last_media_info" ]]; then
        read_all "$out.media_info"
        if [[ ! -f "$out.media_info" || "$REPLY" != "$media_info" ]]; then
            printf '%s' "$media_info" >"$out.media_info.tmp" && mv -f "$out.media_info.tmp" "$out.media_info"
            need_ipc=1
        fi
        last_media_info="$media_info"
    fi
    if ((need_ipc == 1 && HAS_NOCTALIA)); then
        # Single IPC updates both deskclock.mediaInfo and deskclock.media in barswap.luau.
        noctalia msg plugin andiakbar/deskclock:barswap all media_info "$media_info" >/dev/null 2>&1 || true
    fi
    media_initialized=1
}

urldecode() {
    local rest="$1" out_str="" hex=""
    local re_pct='^([^%]*)%([0-9A-Fa-f]{2})(.*)$'
    while [[ "$rest" =~ $re_pct ]]; do
        if [[ "${BASH_REMATCH[2]}" == "00" ]]; then
            out_str+="${BASH_REMATCH[1]}%00"
        else
            printf -v hex '\\x%s' "${BASH_REMATCH[2]}"
            printf -v hex '%b' "$hex"
            out_str+="${BASH_REMATCH[1]}${hex}"
        fi
        rest="${BASH_REMATCH[3]}"
    done
    REPLY="${out_str}${rest}"
}

json_escape_simple() {
    local s="$1"
    if [[ "$s" == *[[:cntrl:]]* ]]; then
        return 1
    fi
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    REPLY="$s"
    return 0
}

resolve_art() {
    local art_url="${1:-}" art_path=""
    REPLY=""
    [[ -n "$art_url" ]] || return 0
    if [[ "$art_url" == file://* ]]; then
        art_path="${art_url#file://}"
        if [[ "$art_path" == localhost/* ]]; then
            art_path="${art_path#localhost}"
        fi
        if [[ "$art_path" == *%* ]]; then
            urldecode "$art_path"
            art_path="$REPLY"
        fi
        [[ -r "$art_path" ]] && REPLY="$art_path"
    elif [[ "$art_url" == http://* || "$art_url" == https://* ]]; then
        ((HAS_CURL)) || return 0
        read_all "$out.art.url"
        if [[ -f "$out.art.url" && -s "$out.art" && "$REPLY" == "$art_url" ]]; then
            REPLY="$out.art"
            return 0
        fi
        rm -f "$out.art.tmp"
        if curl -fsSL --max-time 3 --max-filesize 2097152 -o "$out.art.tmp" "$art_url" 2>/dev/null && [[ -s "$out.art.tmp" ]]; then
            mv -f "$out.art.tmp" "$out.art"
            printf '%s' "$art_url" >"$out.art.url.tmp" && mv -f "$out.art.url.tmp" "$out.art.url"
            REPLY="$out.art"
        else
            rm -f "$out.art.tmp" "$out.art.url"
        fi
    fi
}

extract_media() {
    local player="$1" parsed legacy="" title="" artist="" art_url="" art_path="" info=""
    local length_us=0 position_us=0 pos_raw="" app="" rt="" ts_sec="" ts_frac="" ts_ms=0
    local j_title="" j_artist="" j_art="" j_legacy="" j_app="" j_player=""
    EXTRACTED_MEDIA=""
    EXTRACTED_INFO=""
    ((HAS_JQ)) || return 0
    parsed=$(busctl --user get-property --json=short "$player" /org/mpris/MediaPlayer2 \
        org.mpris.MediaPlayer2.Player Metadata 2>/dev/null | jq -r '
        def clean: tostring | gsub("[\\r\\n\\t]+"; " ") | sub("^ +"; "") | sub(" +$"; "");
        def trunc($n): if length > $n then .[:($n - 1)] + "…" else . end;
        .data as $d |
        ((($d["xesam:artist"].data) | if type == "array" then map(select(length > 0)) | join(", ") elif type == "string" then . else "" end) // "" | clean) as $a |
        (($d["xesam:title"].data // "") | clean) as $t |
        (($d["mpris:artUrl"].data // "") | clean) as $u |
        (($d["mpris:length"].data // 0) | if type == "number" and . > 0 then floor else 0 end) as $len |
        (if $t != "" and $a != "" then "\($t) · \($a)" elif $t != "" then $t else "" end | trunc(46)) as $legacy |
        $legacy, ($t | trunc(46)), ($a | trunc(42)), $u, $len
    ' 2>/dev/null) || return 0
    {
        IFS= read -r legacy || true
        IFS= read -r title || true
        IFS= read -r artist || true
        IFS= read -r art_url || true
        IFS= read -r length_us || true
    } <<<"$parsed"
    [[ "$length_us" =~ ^[0-9]+$ ]] || length_us=0
    if [[ -n "$title" ]]; then
        resolve_art "$art_url"
        art_path="$REPLY"
        pos_raw=$(busctl --user get-property "$player" /org/mpris/MediaPlayer2 \
            org.mpris.MediaPlayer2.Player Position 2>/dev/null || true)
        if [[ "$pos_raw" =~ ^[xt][[:space:]]+([0-9]+)$ ]]; then
            position_us="${BASH_REMATCH[1]}"
        else
            position_us=0
        fi
        app="${player#org.mpris.MediaPlayer2.}"
        app="${app%%.instance*}"
        rt="${EPOCHREALTIME:-}"
        if [[ "$rt" == *.* ]]; then
            ts_sec="${rt%%.*}"
            ts_frac="${rt#*.}"
        elif [[ "$rt" == *,* ]]; then
            ts_sec="${rt%%,*}"
            ts_frac="${rt#*,}"
        else
            ts_sec="${EPOCHSECONDS:-0}"
            ts_frac="000"
        fi
        ts_frac="${ts_frac}000"
        ts_ms="${ts_sec}${ts_frac:0:3}"
        [[ "$ts_ms" =~ ^[0-9]+$ ]] || ts_ms=0

        if json_escape_simple "$title"; then
            j_title="$REPLY"
            if json_escape_simple "$artist"; then
                j_artist="$REPLY"
                if json_escape_simple "$art_path"; then
                    j_art="$REPLY"
                    if json_escape_simple "$legacy"; then
                        j_legacy="$REPLY"
                        if json_escape_simple "$app"; then
                            j_app="$REPLY"
                            if json_escape_simple "$player"; then
                                j_player="$REPLY"
                                info="{\"title\":\"${j_title}\",\"artist\":\"${j_artist}\",\"art\":\"${j_art}\",\"text\":\"${j_legacy}\",\"app\":\"${j_app}\",\"player\":\"${j_player}\",\"lengthUs\":${length_us},\"positionUs\":${position_us},\"tsMs\":${ts_ms}}"
                            fi
                        fi
                    fi
                fi
            fi
        fi
        if [[ -z "$info" ]]; then
            info=$(jq -cn \
                --arg title "$title" \
                --arg artist "$artist" \
                --arg art "$art_path" \
                --arg text "$legacy" \
                --arg app "$app" \
                --arg player "$player" \
                --argjson lengthUs "$length_us" \
                --argjson positionUs "$position_us" \
                --argjson tsMs "$ts_ms" \
                '{title: $title, artist: $artist, art: $art, text: $text, app: $app, player: $player, lengthUs: $lengthUs, positionUs: $positionUs, tsMs: $tsMs}' 2>/dev/null) || info=""
        fi
    fi
    EXTRACTED_MEDIA="$legacy"
    EXTRACTED_INFO="$info"
}

# Returns 0 if $out.mpris changed, 1 if unchanged (caller skips merge).
mpris_scan() {
    local name pid status media="" media_info="" new_mpris=""
    local -A pids_map=()
    while read -r name pid _; do
        [[ $name == org.mpris.MediaPlayer2.* ]] || continue
        status=$(busctl --user get-property "$name" /org/mpris/MediaPlayer2 \
            org.mpris.MediaPlayer2.Player PlaybackStatus 2>/dev/null) || continue
        [[ $status == 's "Playing"' ]] || continue
        if [[ -z "$media_info" ]]; then
            extract_media "$name"
            media="$EXTRACTED_MEDIA"
            media_info="$EXTRACTED_INFO"
        fi
        if [[ "$pid" =~ ^[0-9]+$ ]]; then
            pids_map["$pid"]=1
        else
            pid=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus \
                org.freedesktop.DBus GetConnectionUnixProcessID s "$name" 2>/dev/null) || continue
            pid="${pid#u }"
            [[ "$pid" =~ ^[0-9]+$ ]] && pids_map["$pid"]=1
        fi
    done < <(busctl --user list --acquired --no-legend --no-pager 2>/dev/null)

    push_media "$media" "$media_info"
    sorted_keys_into new_mpris pids_map

    if ((mpris_initialized == 1)) && [[ "$new_mpris" == "$last_mpris" ]]; then
        return 1
    fi
    mpris_initialized=1
    last_mpris="$new_mpris"
    if [[ -n "$new_mpris" ]]; then
        printf '%s\n' "$new_mpris" >"$out.mpris.tmp"
    else
        : >"$out.mpris.tmp"
    fi
    mv -f "$out.mpris.tmp" "$out.mpris"
    return 0
}

# Chromium/Electron play audio from a helper process; also report its ancestors running the same binary
with_parents_into() {
    local -n _wp_map="$1"
    local pid="$2" exe k v ppid pexe
    exe=$(readlink "/proc/$pid/exe" 2>/dev/null) || return 0
    while ((pid > 1)); do
        _wp_map["$pid"]=1
        [[ -r "/proc/$pid/status" ]] || break
        ppid=""
        while read -r k v; do [[ $k == PPid: ]] && { ppid="$v"; break; }; done <"/proc/$pid/status"
        [[ "$ppid" =~ ^[0-9]+$ ]] || break
        pexe=$(readlink "/proc/$ppid/exe" 2>/dev/null) || break
        [[ "$pexe" == "$exe" ]] || break
        pid="$ppid"
    done
}

# Returns 0 if $out.audio changed, 1 if unchanged (caller skips merge).
audio_scan() {
    local sink_inputs="" raw="" pid="" new_audio=""
    local -A seen_pids=() expanded=()
    local -a pids=() missing_clients=()

    sink_inputs="$(pactl -f json list sink-inputs 2>/dev/null)" || sink_inputs="[]"
    if [[ -n "$sink_inputs" && "$sink_inputs" != "[]" && ( "$sink_inputs" == *'"corked":false'* || "$sink_inputs" == *'"corked": false'* ) ]]; then
        # Single jq pass: read PIDs directly from uncorked sink-inputs, falling back to clients only when missing.
        raw="$(jq -r '
            .[] | select(.corked == false) |
            ((.properties["application.process.id"] // .properties["pipewire.sec.pid"]) // "") as $p |
            if ($p | length) > 0 then "P\t\($p)"
            elif .client != null then "C\t\(.client)"
            else empty end
        ' <<<"$sink_inputs" 2>/dev/null || true)"
        if [[ -n "$raw" ]]; then
            local kind val
            while IFS=$'\t' read -r kind val; do
                [[ -n "$val" ]] || continue
                if [[ "$kind" == "P" ]]; then
                    if [[ "$val" =~ ^[0-9]+$ && -z "${seen_pids[$val]+x}" ]]; then
                        seen_pids["$val"]=1
                        pids+=("$val")
                    fi
                elif [[ "$kind" == "C" ]]; then
                    missing_clients+=("$val")
                fi
            done <<<"$raw"
            if ((${#missing_clients[@]} > 0)); then
                local client_ids_str
                printf -v client_ids_str '%s\n' "${missing_clients[@]}"
                while IFS= read -r pid; do
                    if [[ "$pid" =~ ^[0-9]+$ && -z "${seen_pids[$pid]+x}" ]]; then
                        seen_pids["$pid"]=1
                        pids+=("$pid")
                    fi
                done < <(pactl -f json list clients 2>/dev/null | jq -r --arg ids "$client_ids_str" '
                    (reduce ($ids | split("\n")[] | select(length > 0)) as $k ({}; .[$k] = true)) as $want
                    | .[] | select($want[.index | tostring])
                    | (.properties["application.process.id"] // .properties["pipewire.sec.pid"]) // empty
                ' 2>/dev/null)
            fi
        fi
    fi

    if ((${#pids[@]} > 0)); then
        local p
        for p in "${pids[@]}"; do
            with_parents_into expanded "$p"
        done
        sorted_keys_into new_audio expanded
    fi

    if ((audio_initialized == 1)) && [[ "$new_audio" == "$last_audio" ]]; then
        return 1
    fi
    audio_initialized=1
    last_audio="$new_audio"
    if [[ -n "$new_audio" ]]; then
        printf '%s\n' "$new_audio" >"$out.audio.tmp"
    else
        : >"$out.audio.tmp"
    fi
    mv -f "$out.audio.tmp" "$out.audio"
    return 0
}

mpris_line_relevant() {
    local l="$1"
    if [[ $l == *'"Seeked"'* ]]; then
        return 0
    fi
    # Skip PropertiesChanged churn that does not touch PlaybackStatus or Metadata
    if [[ $l == *'"PropertiesChanged"'* && $l != *'"PlaybackStatus"'* && $l != *'"Metadata"'* ]]; then
        return 1
    fi
    return 0
}

rm -f "$out.audio"

audio_initialized=0
last_audio=""
mpris_initialized=0
last_mpris=""
media_initialized=0
last_media=""
last_media_info=""
EXTRACTED_MEDIA=""
EXTRACTED_INFO=""

fifo="$out.fifo"
audio_pid=""
mpris_pid=""
audio_last_start=0
audio_fail_count=0
audio_next_retry=0
mpris_last_start=0
mpris_fail_count=0
mpris_next_retry=0

cleanup_main() {
    trap - TERM INT HUP EXIT
    if [[ -n "$audio_pid" ]]; then
        pkill -P "$audio_pid" 2>/dev/null || true
        kill "$audio_pid" 2>/dev/null || true
    fi
    if [[ -n "$mpris_pid" ]]; then
        pkill -P "$mpris_pid" 2>/dev/null || true
        kill "$mpris_pid" 2>/dev/null || true
    fi
    exec 7>&- 2>/dev/null || true
    rm -f "$fifo"
    [[ -n "$audio_pid" ]] && wait "$audio_pid" 2>/dev/null || true
    [[ -n "$mpris_pid" ]] && wait "$mpris_pid" 2>/dev/null || true
    exit 0
}
# Track child PIDs explicitly instead of `kill 0` so Hyprland/noctalia in the same PGID are never signalled.
trap cleanup_main TERM INT HUP EXIT

rm -f "$fifo" && mkfifo -m 600 "$fifo"
exec 7<>"$fifo"

# Players without MPRIS (Nuvio, plain mpv) still cork their audio stream when paused.
# Each watcher runs inside a tiny subshell that emits an EOF sentinel on exit so the
# main loop blocks indefinitely with ZERO periodic idle wakeups and instant crash detection.
start_audio_child() {
    ((HAS_PACTL && HAS_JQ)) || return 0
    (
        exec 9>&-
        pactl subscribe </dev/null 2>/dev/null || true
        printf '__TONAL_EOF_AUDIO__\n'
    ) >&7 7>&- &
    audio_pid=$!
    audio_last_start=$SECONDS
    audio_next_retry=0
}

start_mpris_child() {
    ((HAS_BUSCTL)) || return 0
    (
        exec 9>&-
        busctl --user monitor --json=short \
            --match "type='signal',interface='org.freedesktop.DBus.Properties',member='PropertiesChanged',path='/org/mpris/MediaPlayer2',arg0='org.mpris.MediaPlayer2.Player'" \
            --match "type='signal',interface='org.mpris.MediaPlayer2.Player',member='Seeked',path='/org/mpris/MediaPlayer2'" \
            --match "type='signal',sender='org.freedesktop.DBus',member='NameOwnerChanged',arg0namespace='org.mpris.MediaPlayer2'" \
            </dev/null 2>/dev/null || true
        printf '__TONAL_EOF_MPRIS__\n'
    ) >&7 7>&- &
    mpris_pid=$!
    mpris_last_start=$SECONDS
    mpris_next_retry=0
}

backoff_for() {
    case "$1" in
        1) REPLY=15 ;;
        2) REPLY=30 ;;
        3) REPLY=60 ;;
        4) REPLY=120 ;;
        *) REPLY=300 ;;
    esac
}

handle_audio_exit() {
    ((HAS_PACTL && HAS_JQ)) || return 0
    if [[ -n "$audio_pid" ]]; then
        wait "$audio_pid" 2>/dev/null || true
        audio_pid=""
    fi
    if ((SECONDS - audio_last_start < 30)); then
        audio_fail_count=$((audio_fail_count + 1))
        backoff_for "$audio_fail_count"
        audio_next_retry=$((SECONDS + REPLY))
    else
        audio_fail_count=0
        audio_next_retry=0
        start_audio_child
        need_audio=1
    fi
}

handle_mpris_exit() {
    ((HAS_BUSCTL)) || return 0
    if [[ -n "$mpris_pid" ]]; then
        wait "$mpris_pid" 2>/dev/null || true
        mpris_pid=""
    fi
    if ((SECONDS - mpris_last_start < 30)); then
        mpris_fail_count=$((mpris_fail_count + 1))
        backoff_for "$mpris_fail_count"
        mpris_next_retry=$((SECONDS + REPLY))
    else
        mpris_fail_count=0
        mpris_next_retry=0
        start_mpris_child
        need_mpris=1
    fi
}

maybe_retry_children() {
    if ((HAS_PACTL && HAS_JQ)) && [[ -z "$audio_pid" ]] && ((audio_next_retry > 0 && SECONDS >= audio_next_retry)); then
        start_audio_child
        need_audio=1
    fi
    if ((HAS_BUSCTL)) && [[ -z "$mpris_pid" ]] && ((mpris_next_retry > 0 && SECONDS >= mpris_next_retry)); then
        start_mpris_child
        need_mpris=1
    fi
}

classify_line() {
    local l="$1"
    if [[ "$l" == "__TONAL_EOF_AUDIO__" ]]; then
        audio_exited=1
        return 0
    fi
    if [[ "$l" == "__TONAL_EOF_MPRIS__" ]]; then
        mpris_exited=1
        return 0
    fi
    if [[ $l == *"Event 'new' on sink-input"* || $l == *"Event 'remove' on sink-input"* || $l == *"Event 'change' on sink-input"* ]]; then
        need_audio=1
    fi
    if [[ $l == \{* ]] && mpris_line_relevant "$l"; then
        need_mpris=1
    fi
}

if ((HAS_PACTL && HAS_JQ)); then
    audio_scan || true
fi
mpris_scan || true
merge

start_audio_child
start_mpris_child

while true; do
    need_audio=0
    need_mpris=0
    audio_exited=0
    mpris_exited=0
    changed=0

    retry_wait=0
    if ((audio_next_retry > 0)); then
        rem=$((audio_next_retry - SECONDS))
        ((rem < 1)) && rem=1
        retry_wait=$rem
    fi
    if ((mpris_next_retry > 0)); then
        rem=$((mpris_next_retry - SECONDS))
        ((rem < 1)) && rem=1
        if ((retry_wait == 0 || rem < retry_wait)); then
            retry_wait=$rem
        fi
    fi

    got_line=0
    if ((retry_wait > 0)); then
        if IFS= read -r -t "$retry_wait" -u 7 line; then
            got_line=1
        fi
    else
        if IFS= read -r -u 7 line; then
            got_line=1
        else
            break
        fi
    fi

    if ((got_line)); then
        classify_line "$line"
        if ((need_audio || need_mpris || audio_exited || mpris_exited)); then
            # Coalesce bursts of events into one scan
            burst=0
            while ((burst < 64)) && IFS= read -r -t 0.2 -u 7 extra; do
                classify_line "$extra"
                burst=$((burst + 1))
            done
        fi
    fi

    ((audio_exited)) && handle_audio_exit
    ((mpris_exited)) && handle_mpris_exit
    maybe_retry_children

    if ((need_audio && HAS_PACTL && HAS_JQ)); then
        if audio_scan; then
            changed=1
        fi
    fi
    if ((need_mpris && HAS_BUSCTL)); then
        if mpris_scan; then
            changed=1
        fi
    fi
    if ((changed)); then
        merge
    fi
done
