#!/usr/bin/env bash
# Toggle hardware battery charge limit (80% saver mode).
# Uses Acer WMI health_mode when present, falling back to generic charge_control_end_threshold.
set -euo pipefail

ACTION="${1:-get}"
ACER_PATH="/sys/bus/wmi/drivers/acer-wmi-battery/health_mode"

write_val() {
    local path="$1"
    local val="$2"
    if [[ -w "$path" ]]; then
        printf '%s\n' "$val" > "$path"
    else
        pkexec /bin/sh -c 'printf "%s\n" "$1" > "$2"' _ "$val" "$path"
    fi
}

find_battery_threshold() {
    local d type_val scope_val fallback=""
    for d in /sys/class/power_supply/*; do
        [[ -d "$d" ]] || continue
        [[ -r "$d/type" ]] || continue
        type_val="$(<"$d/type")"
        [[ "$type_val" == "Battery" ]] || continue
        [[ -e "$d/charge_control_end_threshold" ]] || continue
        scope_val="System"
        [[ -r "$d/scope" ]] && scope_val="$(<"$d/scope")"
        if [[ "${scope_val,,}" != "device" ]]; then
            printf '%s\n' "$d/charge_control_end_threshold"
            return 0
        fi
        [[ -z "$fallback" ]] && fallback="$d/charge_control_end_threshold"
    done
    if [[ -n "$fallback" ]]; then
        printf '%s\n' "$fallback"
        return 0
    fi
    return 1
}

if [[ -e "$ACER_PATH" ]]; then
    case "$ACTION" in
        get)
            cat "$ACER_PATH"
            ;;
        on|1|true)
            write_val "$ACER_PATH" "1"
            actual="$(tr -d '[:space:]' < "$ACER_PATH")"
            echo "$actual"
            [[ "$actual" == "1" ]] || { echo "readback verification failed: got '$actual'" >&2; exit 1; }
            ;;
        off|0|false)
            write_val "$ACER_PATH" "0"
            actual="$(tr -d '[:space:]' < "$ACER_PATH")"
            echo "$actual"
            [[ "$actual" == "0" ]] || { echo "readback verification failed: got '$actual'" >&2; exit 1; }
            ;;
        *)
            echo "Usage: $0 {get|on|off}" >&2
            exit 2
            ;;
    esac
    exit 0
fi

THRESH_PATH="$(find_battery_threshold || true)"

if [[ -n "$THRESH_PATH" && -e "$THRESH_PATH" ]]; then
    case "$ACTION" in
        get)
            v="$(tr -d '[:space:]' < "$THRESH_PATH")"
            [[ "$v" =~ ^[0-9]+$ ]] && [[ "$v" -le 85 ]] && echo 1 || echo 0
            ;;
        on|1|true)
            write_val "$THRESH_PATH" "80"
            actual="$(tr -d '[:space:]' < "$THRESH_PATH")"
            if [[ "$actual" =~ ^[0-9]+$ ]] && [[ "$actual" -le 85 ]]; then
                echo 1
            else
                echo 0
                echo "readback verification failed: got '$actual'" >&2
                exit 1
            fi
            ;;
        off|0|false)
            write_val "$THRESH_PATH" "100"
            actual="$(tr -d '[:space:]' < "$THRESH_PATH")"
            if [[ "$actual" =~ ^[0-9]+$ ]] && [[ "$actual" -ge 95 ]]; then
                echo 0
            else
                echo 1
                echo "readback verification failed: got '$actual'" >&2
                exit 1
            fi
            ;;
        *)
            echo "Usage: $0 {get|on|off}" >&2
            exit 2
            ;;
    esac
    exit 0
fi

echo "unsupported" >&2
exit 1
