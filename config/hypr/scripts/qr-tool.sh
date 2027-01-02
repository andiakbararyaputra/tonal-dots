#!/usr/bin/env bash
# Zero-daemon QR code toolkit: screen scan, clipboard/text/Wi-Fi QR generation.
set -euo pipefail

runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"

# Nerd Font icons (verified in JetBrainsMono Nerd Font).
readonly ICO_QR=$'\uf029'
readonly ICO_SCAN=$'\uf030'
readonly ICO_CLIP=$'\uf0ea'
readonly ICO_WIFI=$'\uf1eb'
readonly ICO_EDIT=$'\uf040'
readonly ICO_LINK=$'\uf0c1'
readonly ICO_LOCK=$'\uf023'

declare -a cleanup_paths=()
cleanup_all() {
    local p
    for p in ${cleanup_paths[@]+"${cleanup_paths[@]}"}; do
        [[ -n "$p" ]] && rm -rf "$p"
    done
}
trap cleanup_all EXIT

osd() {
    local icon="$1" msg="$2"
    if command -v noctalia >/dev/null 2>&1; then
        noctalia msg osd-show "$icon" "$msg" >/dev/null 2>&1 || true
    fi
}

notify() {
    local title="$1" body="${2:-}"
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "QR Toolkit" "$title" "$body" >/dev/null 2>&1 || true
    elif command -v noctalia >/dev/null 2>&1; then
        noctalia msg notification-show "$title" "$body" >/dev/null 2>&1 || true
    fi
}

read_all() {
    REPLY=""
    if [[ -r "$1" ]]; then
        IFS= read -r -d '' REPLY < "$1" || true
    fi
    return 0
}

nmcli_unescape() {
    local s="$1"
    local out="" i=0 len=${#s} ch=""
    while (( i < len )); do
        ch="${s:i:1}"
        if [[ "$ch" == '\' && $((i + 1)) -lt $len ]]; then
            (( i += 1 ))
            out+="${s:i:1}"
        else
            out+="$ch"
        fi
        (( i += 1 ))
    done
    REPLY="$out"
}

wifi_qr_escape() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//;/\\;}"
    s="${s//,/\\,}"
    s="${s//:/\\:}"
    s="${s//\"/\\\"}"
    REPLY="$s"
}

wifi_qr_unescape() {
    local s="$1"
    local out="" i=0 len=${#s} ch=""
    while (( i < len )); do
        ch="${s:i:1}"
        if [[ "$ch" == '\' && $((i + 1)) -lt $len ]]; then
            (( i += 1 ))
            out+="${s:i:1}"
        else
            out+="$ch"
        fi
        (( i += 1 ))
    done
    REPLY="$out"
}

parse_wifi_qr() {
    local payload="$1"
    local rest="${payload#WIFI:}"
    local i=0 len=${#rest} ch="" token="" escaped=0
    local -a fields=()

    wifi_qr_ssid=""
    wifi_qr_pass=""
    wifi_qr_type=""
    wifi_qr_hidden=""

    while (( i < len )); do
        ch="${rest:i:1}"
        if (( escaped == 1 )); then
            token+="\\${ch}"
            escaped=0
        elif [[ "$ch" == '\' ]]; then
            escaped=1
        elif [[ "$ch" == ';' ]]; then
            fields+=("$token")
            token=""
        else
            token+="$ch"
        fi
        (( i += 1 ))
    done
    [[ -n "$token" ]] && fields+=("$token")

    local field key val
    for field in ${fields[@]+"${fields[@]}"}; do
        [[ "$field" == *:* ]] || continue
        key="${field%%:*}"
        val="${field#*:}"
        wifi_qr_unescape "$val"
        val="$REPLY"
        case "$key" in
            S|s) wifi_qr_ssid="$val" ;;
            P|p) wifi_qr_pass="$val" ;;
            T|t) wifi_qr_type="$val" ;;
            H|h) wifi_qr_hidden="$val" ;;
        esac
    done
}

require_cmd() {
    local cmd="$1" ctx="${2:-QR Toolkit}"
    if ! command -v "$cmd" >/dev/null 2>&1; then
        osd alert-circle "${ctx}: Missing ${cmd}"
        if [[ -t 2 ]]; then
            printf 'Error: required command not found: %s\n' "$cmd" >&2
        fi
        return 1
    fi
    return 0
}

read_clipboard_text() {
    local text=""
    if command -v wl-paste >/dev/null 2>&1; then
        text="$(wl-paste --no-newline 2>/dev/null || true)"
    fi
    if [[ -z "$text" ]] && command -v noctalia >/dev/null 2>&1; then
        text="$(noctalia msg clipboard-text 2>/dev/null || true)"
    fi
    REPLY="$text"
}

encode_qr_payload() {
    local payload="$1"
    local title="${2:-QR Code}"
    local tty_mode="${3:-0}"

    require_cmd qrencode "QR Encode" || exit 1

    if [[ -z "$payload" ]]; then
        osd alert-circle "QR: Nothing to encode"
        if [[ -t 2 ]]; then
            printf 'Error: empty input for QR encoding\n' >&2
            exit 1
        fi
        exit 0
    fi

    if (( tty_mode == 1 )); then
        printf '%s' "$payload" | qrencode -t ansiutf8
        return 0
    fi

    require_cmd satty "QR Viewer" || exit 1

    local tmp_png
    tmp_png="$(mktemp "${runtime_dir}/tonal-qr-out.XXXXXX.png")"
    cleanup_paths+=("$tmp_png")

    printf '%s' "$payload" | qrencode -s 12 -m 3 -o "$tmp_png"
    satty -f "$tmp_png" --title "$title" >/dev/null 2>&1 || true
}

scan_qr() {
    require_cmd slurp "QR Scan" || exit 1
    require_cmd grim "QR Scan" || exit 1
    require_cmd zbarimg "QR Scan" || exit 1
    require_cmd wl-copy "QR Scan" || exit 1

    local region
    if ! region="$(slurp 2>/dev/null)" || [[ -z "$region" ]]; then
        exit 0
    fi

    local tmp_png
    tmp_png="$(mktemp "${runtime_dir}/tonal-qr-scan.XXXXXX.png")"
    cleanup_paths+=("$tmp_png")

    if ! grim -g "$region" "$tmp_png" 2>/dev/null; then
        osd alert-circle "QR Scan: Capture failed"
        exit 1
    fi

    local payload
    payload="$(zbarimg --quiet --raw "$tmp_png" 2>/dev/null || true)"
    payload="${payload%$'\r'}"

    if [[ -z "$payload" ]]; then
        osd qrcode "QR Scan: No code found"
        exit 0
    fi

    printf '%s' "$payload" | wl-copy
    osd qrcode "QR Copied to Clipboard"

    if [[ "$payload" == http://* || "$payload" == https://* ]]; then
        local url="${payload%%$'\n'*}"
        local choice
        choice="$(
            printf '%s\n' \
                "${ICO_LINK}  Open in Browser" \
                "${ICO_CLIP}  Keep in Clipboard Only" |
                noctalia dmenu -p "QR URL" || true
        )"
        if [[ "$choice" == *"Open in Browser"* ]]; then
            if command -v xdg-open >/dev/null 2>&1; then
                xdg-open "$url" </dev/null >/dev/null 2>&1 &
                disown || true
            else
                osd alert-circle "QR URL: xdg-open missing"
            fi
        fi
    elif [[ "$payload" == WIFI:* ]]; then
        local first_line="${payload%%$'\n'*}"
        parse_wifi_qr "$first_line"
        local ssid="${wifi_qr_ssid}"
        local pass="${wifi_qr_pass}"
        local sec_type="${wifi_qr_type}"
        local hidden="${wifi_qr_hidden}"
        local display_ssid="${ssid:-Unknown}"

        local choice
        choice="$(
            printf '%s\n' \
                "${ICO_WIFI}  Connect to ${display_ssid}" \
                "${ICO_LOCK}  Copy Password Only" \
                "${ICO_CLIP}  Keep Raw String" |
                noctalia dmenu -p "Wi-Fi QR: ${display_ssid}" || true
        )"
        case "$choice" in
            *"Connect to "*)
                if [[ -z "$ssid" ]]; then
                    osd alert-circle "Wi-Fi QR: Missing SSID"
                    exit 0
                fi
                require_cmd nmcli "Wi-Fi QR" || exit 1
                osd wifi "Connecting: ${ssid}..."
                local -a nm_cmd=(nmcli device wifi connect "$ssid")
                if [[ "${sec_type,,}" != "nopass" && -n "$pass" ]]; then
                    nm_cmd+=(password "$pass")
                fi
                if [[ "${hidden,,}" == "true" || "$hidden" == "1" ]]; then
                    nm_cmd+=(hidden yes)
                fi
                if "${nm_cmd[@]}" >/dev/null 2>&1; then
                    osd wifi "Connected: ${ssid}"
                else
                    # Retry once after rescan in case the AP was not cached yet.
                    nmcli device wifi rescan >/dev/null 2>&1 || true
                    if "${nm_cmd[@]}" >/dev/null 2>&1; then
                        osd wifi "Connected: ${ssid}"
                    else
                        osd alert-circle "Wi-Fi Connect Failed"
                        notify "Wi-Fi QR" "Failed to connect to ${ssid}"
                    fi
                fi
                unset pass nm_cmd
                ;;
            *"Copy Password Only"*)
                if [[ -n "$pass" ]]; then
                    printf '%s' "$pass" | wl-copy
                    osd clipboard-check "Wi-Fi Password Copied"
                else
                    osd wifi "Open Network (No Password)"
                fi
                unset pass
                ;;
            *)
                unset pass
                ;;
        esac
    fi
}

encode_from_clipboard() {
    local tty_mode="${1:-0}"
    read_clipboard_text
    local text="$REPLY"
    if [[ -z "$text" ]]; then
        osd alert-circle "QR: Clipboard is empty"
        if [[ -t 2 ]]; then
            printf 'Error: clipboard is empty\n' >&2
            exit 1
        fi
        exit 0
    fi
    encode_qr_payload "$text" "QR Code (Clipboard)" "$tty_mode"
}

encode_active_wifi() {
    local tty_mode="${1:-0}"
    require_cmd nmcli "Wi-Fi QR" || exit 1

    local line="" conn=""
    while IFS= read -r line; do
        if [[ "$line" == 802-11-wireless:* ]]; then
            nmcli_unescape "${line#802-11-wireless:}"
            conn="$REPLY"
            break
        fi
    done < <(nmcli -t -f TYPE,NAME connection show --active 2>/dev/null || true)

    if [[ -z "$conn" ]]; then
        osd wifi-off "Wi-Fi QR: Not connected"
        if [[ -t 2 ]]; then
            printf 'Error: no active Wi-Fi connection\n' >&2
            exit 1
        fi
        exit 0
    fi

    local ssid="" key_mgmt="" hidden="" psk="" qr_type="nopass"
    ssid="$(nmcli -g 802-11-wireless.ssid connection show "$conn" 2>/dev/null | head -n 1 || true)"
    [[ -n "$ssid" ]] || ssid="$conn"
    key_mgmt="$(nmcli -g 802-11-wireless-security.key-mgmt connection show "$conn" 2>/dev/null | head -n 1 || true)"
    hidden="$(nmcli -g 802-11-wireless.hidden connection show "$conn" 2>/dev/null | head -n 1 || true)"

    case "${key_mgmt,,}" in
        wpa-psk|wpa-psk-sha256|sae|ft-psk|ft-sae)
            qr_type="WPA"
            psk="$(nmcli -s -g 802-11-wireless-security.psk connection show "$conn" 2>/dev/null | head -n 1 || true)"
            if [[ -z "$psk" ]]; then
                osd alert-circle "Wi-Fi QR: Cannot read PSK"
                notify "Wi-Fi QR" "Could not read password for ${ssid}"
                exit 1
            fi
            ;;
        none)
            qr_type="WEP"
            psk="$(nmcli -s -g 802-11-wireless-security.wep-key0 connection show "$conn" 2>/dev/null | head -n 1 || true)"
            ;;
        "")
            qr_type="nopass"
            psk=""
            ;;
        *)
            # Enterprise / unsupported auth (e.g. wpa-eap)
            psk="$(nmcli -s -g 802-11-wireless-security.psk connection show "$conn" 2>/dev/null | head -n 1 || true)"
            if [[ -n "$psk" ]]; then
                qr_type="WPA"
            else
                osd alert-circle "Wi-Fi QR: Unsupported auth (${key_mgmt})"
                notify "Wi-Fi QR" "Cannot export QR for ${ssid} (${key_mgmt})"
                exit 1
            fi
            ;;
    esac

    local esc_ssid esc_psk payload
    wifi_qr_escape "$ssid"; esc_ssid="$REPLY"
    wifi_qr_escape "$psk"; esc_psk="$REPLY"

    if [[ "$qr_type" == "nopass" ]]; then
        payload="WIFI:T:nopass;S:${esc_ssid};P:;"
    else
        payload="WIFI:T:${qr_type};S:${esc_ssid};P:${esc_psk};"
    fi
    if [[ "${hidden,,}" == "yes" || "${hidden,,}" == "true" ]]; then
        payload+="H:true;"
    fi
    payload+=";"

    unset psk esc_psk
    encode_qr_payload "$payload" "Wi-Fi QR: ${ssid}" "$tty_mode"
    unset payload
}

prompt_and_encode() {
    local tty_mode="${1:-0}"
    require_cmd kitty "QR Prompt" || exit 1

    local out_file text=""
    out_file="$(mktemp "${runtime_dir}/tonal-qr-prompt.XXXXXX")"
    cleanup_paths+=("$out_file")

    kitty --class tonal-preset-prompt --title "QR Text" \
        -o remember_window_size=no -o initial_window_width=60c -o initial_window_height=5c \
        bash -c 'printf "\n  QR Text: "; IFS= read -r val || exit 1; printf "%s" "$val" > "$1"' \
        _ "$out_file" >/dev/null 2>&1 || true

    read_all "$out_file"
    text="$REPLY"
    rm -f "$out_file"

    [[ -n "$text" ]] || exit 0
    encode_qr_payload "$text" "QR Code" "$tty_mode"
}

show_menu() {
    local choice
    choice="$(
        printf '%s\n' \
            "${ICO_SCAN}  Scan QR from Screen — Select Region" \
            "${ICO_CLIP}  Generate QR from Clipboard — Show in Satty" \
            "${ICO_WIFI}  Share Active Wi-Fi QR — Show in Satty" \
            "${ICO_EDIT}  Custom Text to QR... — Type in Terminal" |
            noctalia dmenu -p "QR Toolkit" || true
    )"
    [[ -n "$choice" ]] || exit 0

    case "$choice" in
        *"Scan QR from Screen"*)       scan_qr ;;
        *"Generate QR from Clipboard"*) encode_from_clipboard 0 ;;
        *"Share Active Wi-Fi QR"*)     encode_active_wifi 0 ;;
        *"Custom Text to QR"*)         prompt_and_encode 0 ;;
    esac
}

show_help() {
    cat <<'EOF'
Usage: qr-tool.sh [OPTION]

Zero-daemon QR code toolkit for Hyprland + Noctalia.

Options:
  --menu               Open interactive Noctalia dmenu picker (default)
  --scan               Select screen region, decode QR, copy & offer smart actions
  --from-clipboard     Encode current clipboard into a QR PNG shown in Satty
  --wifi               Generate QR PNG for the active NetworkManager Wi-Fi network
  --encode <text>      Encode <text> into a QR PNG shown in Satty
  --prompt             Prompt for text in floating Kitty, then show QR in Satty
  --tty [clip|<text>]  Print UTF-8 QR code directly to the terminal
  -h, --help           Show this help message
EOF
}

main() {
    if (( $# == 0 )); then
        show_menu
        exit 0
    fi

    local action="" encode_text="" tty_mode=0 has_encode_text=0

    while (( $# > 0 )); do
        case "$1" in
            --help|-h)
                show_help
                exit 0
                ;;
            --menu|menu)
                action="menu"
                shift
                ;;
            --scan|scan)
                action="scan"
                shift
                ;;
            --from-clipboard|--clip|clip)
                action="clipboard"
                shift
                ;;
            --wifi|wifi)
                action="wifi"
                shift
                ;;
            --prompt|prompt)
                action="prompt"
                shift
                ;;
            --encode)
                shift
                if (( $# == 0 )); then
                    printf 'Error: --encode requires a text argument\n' >&2
                    exit 1
                fi
                action="encode"
                encode_text="$1"
                has_encode_text=1
                shift
                ;;
            --tty)
                tty_mode=1
                shift
                if [[ -z "$action" && $# -gt 0 && "${1:0:2}" != "--" ]]; then
                    if [[ "$1" == "clip" ]]; then
                        action="clipboard"
                    else
                        action="encode"
                        encode_text="$1"
                        has_encode_text=1
                    fi
                    shift
                fi
                ;;
            --)
                shift
                if (( $# > 0 )); then
                    action="encode"
                    encode_text="$*"
                    has_encode_text=1
                fi
                break
                ;;
            *)
                printf 'Error: unknown option: %s\n' "$1" >&2
                show_help >&2
                exit 1
                ;;
        esac
    done

    if [[ -z "$action" ]]; then
        if (( tty_mode == 1 )); then
            if [[ ! -t 0 ]]; then
                IFS= read -r -d '' encode_text || true
                encode_text="${encode_text%$'\n'}"
                encode_qr_payload "$encode_text" "QR Code" 1
            else
                encode_from_clipboard 1
            fi
            exit 0
        fi
        action="menu"
    fi

    case "$action" in
        menu)      show_menu ;;
        scan)      scan_qr ;;
        clipboard) encode_from_clipboard "$tty_mode" ;;
        wifi)      encode_active_wifi "$tty_mode" ;;
        prompt)    prompt_and_encode "$tty_mode" ;;
        encode)
            if (( has_encode_text == 0 )); then
                printf 'Error: missing text to encode\n' >&2
                exit 1
            fi
            encode_qr_payload "$encode_text" "QR Code" "$tty_mode"
            ;;
    esac
}

main "$@"
