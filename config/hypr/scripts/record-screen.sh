#!/usr/bin/env bash
# Zero-daemon Wayland screen recorder with Desk Clock live REC pill integration.
set -euo pipefail

runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
pid_file="$runtime_dir/tonal-recording.pid"
state_file="$runtime_dir/tonal-recording.state"

# Nerd Font icons (verified in JetBrainsMono Nerd Font).
readonly ICO_CROP=$'\uf125'
readonly ICO_EXPAND=$'\uf065'
readonly ICO_VOL=$'\uf028'
readonly ICO_MIC=$'\uf130'

resolve_videos_dir() {
    if [[ -n "${XDG_VIDEOS_DIR:-}" ]]; then
        REPLY="$XDG_VIDEOS_DIR"
        return 0
    fi
    local user_dirs="$config_home/user-dirs.dirs" line="" val=""
    if [[ -r "$user_dirs" ]]; then
        while IFS= read -r line; do
            [[ "$line" == XDG_VIDEOS_DIR=* ]] || continue
            val="${line#*=}"
            val="${val#\"}"
            val="${val%\"}"
            val="${val#\'}"
            val="${val%\'}"
            val="${val/#\$HOME/$HOME}"
            val="${val/#\$\{HOME\}/$HOME}"
            if [[ -n "$val" ]]; then
                REPLY="$val"
                return 0
            fi
        done < "$user_dirs"
    fi
    if [[ -d "$HOME/Video" ]]; then
        REPLY="$HOME/Video"
    else
        REPLY="$HOME/Videos"
    fi
}

osd() {
    local icon="$1" msg="$2"
    if command -v noctalia >/dev/null 2>&1; then
        noctalia msg osd-show "$icon" "$msg" >/dev/null 2>&1 || true
    fi
}

notify() {
    local title="$1" body="${2:-}"
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "Screen Recorder" -i video-x-generic "$title" "$body" >/dev/null 2>&1 || true
    elif command -v noctalia >/dev/null 2>&1; then
        noctalia msg notification-show "$title" "$body" >/dev/null 2>&1 || true
    fi
}

push_rec_status() {
    if command -v noctalia >/dev/null 2>&1; then
        noctalia msg plugin andiakbar/deskclock:status all "$1" >/dev/null 2>&1 || true
    fi
}

detect_backend() {
    if command -v wl-screenrec >/dev/null 2>&1; then
        REPLY="wl-screenrec"
    elif command -v gpu-screen-recorder >/dev/null 2>&1; then
        REPLY="gpu-screen-recorder"
    elif command -v wf-recorder >/dev/null 2>&1; then
        REPLY="wf-recorder"
    else
        REPLY=""
    fi
}

missing_recorder() {
    osd video-off "Recorder missing (install wl-screenrec)"
    notify "Screen Recorder Missing" "Install wl-screenrec, gpu-screen-recorder, or wf-recorder to record your screen."
    if [[ -t 1 || -t 2 ]]; then
        printf 'Error: no Wayland screen recorder installed (install wl-screenrec, gpu-screen-recorder, or wf-recorder).\n' >&2
        exit 1
    fi
    exit 0
}

pid_is_alive() {
    local pid="$1"
    [[ "$pid" =~ ^[0-9]+$ ]] || return 1
    kill -0 "$pid" 2>/dev/null || return 1
    if [[ -r "/proc/${pid}/stat" ]]; then
        local stat_line="" after_comm="" proc_state=""
        IFS= read -r stat_line < "/proc/${pid}/stat" || true
        after_comm="${stat_line##*) }"
        proc_state="${after_comm%% *}"
        [[ "$proc_state" == "Z" ]] && return 1
    fi
    return 0
}

read_active_recording() {
    rec_pid=""
    rec_start=""
    rec_path=""

    if [[ -r "$state_file" ]]; then
        {
            IFS= read -r rec_pid || true
            IFS= read -r rec_start || true
            IFS= read -r rec_path || true
        } < "$state_file"
    elif [[ -r "$pid_file" ]]; then
        IFS= read -r rec_pid < "$pid_file" || true
    fi

    rec_pid="${rec_pid//[[:space:]]/}"
    rec_start="${rec_start//[[:space:]]/}"

    if [[ -n "$rec_pid" ]] && pid_is_alive "$rec_pid"; then
        return 0
    fi

    # Clean up stale state files if process is gone.
    if [[ -e "$pid_file" || -e "$state_file" ]]; then
        rm -f "$pid_file" "$state_file"
        push_rec_status "rec:stop"
    fi
    rec_pid=""
    rec_start=""
    rec_path=""
    return 1
}

focused_output() {
    REPLY=""
    if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
        REPLY="$(hyprctl monitors -j 2>/dev/null | jq -r 'first(.[] | select(.focused == true) | .name) // empty' 2>/dev/null || true)"
    fi
}

detect_audio_device() {
    local mode="$1"
    REPLY=""
    [[ "$mode" == "none" ]] && return 0
    if ! command -v pactl >/dev/null 2>&1; then
        return 0
    fi
    if [[ "$mode" == "desktop" ]]; then
        local sink=""
        sink="$(pactl get-default-sink 2>/dev/null || true)"
        sink="${sink//[[:space:]]/}"
        if [[ -n "$sink" ]]; then
            REPLY="${sink}.monitor"
        fi
    elif [[ "$mode" == "mic" ]]; then
        local src=""
        src="$(pactl get-default-source 2>/dev/null || true)"
        src="${src//[[:space:]]/}"
        if [[ -n "$src" ]]; then
            REPLY="$src"
        fi
    fi
    return 0
}

stop_recording() {
    if ! read_active_recording; then
        if [[ -t 1 ]]; then
            printf 'Not recording.\n'
        fi
        exit 0
    fi

    local target_pid="$rec_pid"
    local target_path="$rec_path"

    kill -INT "$target_pid" 2>/dev/null || true

    # Wait up to 5 seconds (50 * 0.1s) for clean MP4 finalization.
    local i=0
    while (( i < 50 )) && pid_is_alive "$target_pid"; do
        sleep 0.1
        (( i += 1 ))
    done

    if pid_is_alive "$target_pid"; then
        kill -TERM "$target_pid" 2>/dev/null || true
        sleep 0.3
    fi

    # Allow the background waiter a brief moment to complete cleanup & notification.
    local j=0
    while (( j < 10 )) && [[ -e "$state_file" ]]; do
        sleep 0.05
        (( j += 1 ))
    done

    local waiter_handled=1
    if [[ -e "$pid_file" || -e "$state_file" ]]; then
        local cur_pid=""
        [[ -r "$pid_file" ]] && { IFS= read -r cur_pid < "$pid_file" || true; }
        cur_pid="${cur_pid//[[:space:]]/}"
        if [[ -z "$cur_pid" || "$cur_pid" == "$target_pid" ]]; then
            rm -f "$pid_file" "$state_file"
            waiter_handled=0
        fi
    fi

    push_rec_status "rec:stop"

    if (( waiter_handled == 0 )); then
        if [[ -n "$target_path" && -s "$target_path" ]]; then
            osd video "Recording Saved"
            notify "Recording Saved" "$target_path"
        else
            osd video-off "Recording Stopped"
        fi
    fi
}

show_status() {
    if read_active_recording; then
        local elapsed=0 mmss="00:00"
        if [[ "$rec_start" =~ ^[0-9]+$ ]]; then
            elapsed=$(( EPOCHSECONDS - rec_start ))
            (( elapsed < 0 )) && elapsed=0
            printf -v mmss '%02d:%02d' $(( elapsed / 60 )) $(( elapsed % 60 ))
        fi
        printf 'recording %s %s (pid %s)\n' "$mmss" "${rec_path:-unknown}" "$rec_pid"
        exit 0
    fi
    detect_backend
    if [[ -n "$REPLY" ]]; then
        printf 'idle (backend: %s)\n' "$REPLY"
    else
        printf 'idle (no backend installed)\n'
    fi
    exit 0
}

start_recording() {
    local area_mode="$1"   # region | fullscreen
    local audio_mode="$2"  # none | desktop | mic

    if read_active_recording; then
        osd video "Recording already active"
        exit 0
    fi

    detect_backend
    local backend="$REPLY"
    [[ -n "$backend" ]] || missing_recorder

    local geometry=""
    if [[ "$area_mode" == "region" ]]; then
        if ! command -v slurp >/dev/null 2>&1; then
            osd alert-circle "Recorder: Missing slurp"
            exit 1
        fi
        if ! geometry="$(slurp 2>/dev/null)" || [[ -z "$geometry" ]]; then
            exit 0
        fi
    fi

    local output_name=""
    if [[ "$area_mode" == "fullscreen" ]]; then
        focused_output
        output_name="$REPLY"
    fi

    local audio_dev=""
    detect_audio_device "$audio_mode"
    audio_dev="$REPLY"

    resolve_videos_dir
    local rec_dir="${REPLY}/Recordings"
    mkdir -p "$rec_dir"

    local stamp out_file
    printf -v stamp '%(%Y%m%d-%H%M%S)T' -1
    out_file="${rec_dir}/recording-${stamp}.mp4"

    local -a cmd=()
    case "$backend" in
        wl-screenrec)
            cmd=(wl-screenrec -f "$out_file")
            if [[ "$area_mode" == "region" ]]; then
                cmd+=(-g "$geometry")
            elif [[ -n "$output_name" ]]; then
                cmd+=(-o "$output_name")
            fi
            if [[ "$audio_mode" != "none" ]]; then
                cmd+=(--audio)
                if [[ -n "$audio_dev" ]]; then
                    cmd+=(--audio-device "$audio_dev")
                fi
            fi
            ;;
        gpu-screen-recorder)
            cmd=(gpu-screen-recorder -f 60 -c mp4 -o "$out_file")
            if [[ "$area_mode" == "region" ]]; then
                # Convert slurp "X,Y WxH" -> gpu-screen-recorder "WxH+X+Y"
                local xy="${geometry%% *}" wh="${geometry#* }"
                local rx="${xy%%,*}" ry="${xy#*,}"
                cmd+=(-w region -region "${wh}+${rx}+${ry}")
            elif [[ -n "$output_name" ]]; then
                cmd+=(-w "$output_name")
            else
                cmd+=(-w screen)
            fi
            if [[ "$audio_mode" != "none" ]]; then
                if [[ -n "$audio_dev" ]]; then
                    cmd+=(-a "$audio_dev")
                elif [[ "$audio_mode" == "desktop" ]]; then
                    cmd+=(-a default_output)
                else
                    cmd+=(-a default_input)
                fi
            fi
            ;;
        wf-recorder)
            cmd=(wf-recorder -f "$out_file")
            if [[ "$area_mode" == "region" ]]; then
                cmd+=(-g "$geometry")
            elif [[ -n "$output_name" ]]; then
                cmd+=(-o "$output_name")
            fi
            if [[ "$audio_mode" != "none" ]]; then
                if [[ -n "$audio_dev" ]]; then
                    cmd+=("--audio=${audio_dev}")
                else
                    cmd+=(--audio)
                fi
            fi
            ;;
    esac

    # Spawn a lightweight detached wrapper that owns the recorder child so it can
    # block in kernel wait() with zero polling, then clean up & notify on exit.
    (
        trap '' HUP
        env --default-signal=INT "${cmd[@]}" </dev/null >/dev/null 2>&1 &
        child_pid=$!
        start_epoch="$EPOCHSECONDS"

        printf '%s\n' "$child_pid" > "${pid_file}.tmp.$$" && mv -f "${pid_file}.tmp.$$" "$pid_file"
        printf '%s\n%s\n%s\n' "$child_pid" "$start_epoch" "$out_file" > "${state_file}.tmp.$$" && mv -f "${state_file}.tmp.$$" "$state_file"
        push_rec_status "rec:start:${start_epoch}"

        wait "$child_pid" || true

        # Clean up only if we still own the active state file.
        cur_pid=""
        [[ -r "$pid_file" ]] && { IFS= read -r cur_pid < "$pid_file" || true; }
        cur_pid="${cur_pid//[[:space:]]/}"
        if [[ -z "$cur_pid" || "$cur_pid" == "$child_pid" ]]; then
            rm -f "$pid_file" "$state_file"
            push_rec_status "rec:stop"
        fi

        if [[ -s "$out_file" ]]; then
            osd video "Recording Saved"
            notify "Recording Saved" "$out_file"
        else
            rm -f "$out_file"
            osd alert-circle "Recording Failed"
            notify "Screen Recorder" "Recording ended without output (${backend})"
        fi
    ) </dev/null >/dev/null 2>&1 &
    disown || true

    # Wait briefly for state file publication so immediate --status queries see it.
    local wait_i=0
    while (( wait_i < 20 )) && [[ ! -s "$state_file" ]]; do
        sleep 0.025
        (( wait_i += 1 ))
    done

    if read_active_recording; then
        osd video "Recording Started"
    fi
}

toggle_menu() {
    if read_active_recording; then
        stop_recording
        exit 0
    fi

    detect_backend
    [[ -n "$REPLY" ]] || missing_recorder

    local choice
    choice="$(
        printf '%s\n' \
            "${ICO_CROP}  Region Silent" \
            "${ICO_CROP}  Region + Desktop Audio" \
            "${ICO_EXPAND}  Fullscreen Silent" \
            "${ICO_EXPAND}  Fullscreen + Desktop Audio" \
            "${ICO_MIC}  Fullscreen + Mic Audio" |
            noctalia dmenu -p "Record Screen" || true
    )"
    [[ -n "$choice" ]] || exit 0

    case "$choice" in
        *"Region Silent"*)             start_recording region none ;;
        *"Region + Desktop Audio"*)    start_recording region desktop ;;
        *"Fullscreen Silent"*)         start_recording fullscreen none ;;
        *"Fullscreen + Desktop Audio"*) start_recording fullscreen desktop ;;
        *"Fullscreen + Mic Audio"*)    start_recording fullscreen mic ;;
    esac
}

show_help() {
    cat <<'EOF'
Usage: record-screen.sh [OPTION]

Zero-daemon Wayland screen recorder (wl-screenrec -> gpu-screen-recorder -> wf-recorder).

Options:
  --toggle                 Stop active recording or open Noctalia dmenu picker (default)
  --region [--audio|--mic] Record selected screen region (optional desktop audio or mic)
  --fullscreen [--audio|--mic]
                           Record focused monitor fullscreen (optional desktop audio or mic)
  --stop                   Gracefully stop active recording (SIGINT, up to 5s finalization)
  --status                 Print current recording status
  -h, --help               Show this help message
EOF
}

main() {
    if (( $# == 0 )); then
        toggle_menu
        exit 0
    fi

    local action="" audio_mode="none"

    while (( $# > 0 )); do
        case "$1" in
            -h|--help)
                show_help
                exit 0
                ;;
            --status|status)
                show_status
                ;;
            --stop|stop)
                action="stop"
                shift
                ;;
            --toggle|toggle)
                action="toggle"
                shift
                ;;
            --region|region)
                action="region"
                shift
                ;;
            --fullscreen|fullscreen)
                action="fullscreen"
                shift
                ;;
            --audio)
                audio_mode="desktop"
                shift
                ;;
            --mic)
                audio_mode="mic"
                shift
                ;;
            *)
                printf 'Error: unknown option: %s\n' "$1" >&2
                show_help >&2
                exit 1
                ;;
        esac
    done

    case "${action:-toggle}" in
        toggle)     toggle_menu ;;
        stop)       stop_recording ;;
        region)     start_recording region "$audio_mode" ;;
        fullscreen) start_recording fullscreen "$audio_mode" ;;
    esac
}

main "$@"
