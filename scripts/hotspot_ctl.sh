#!/usr/bin/env bash
# Manage Wi-Fi Hotspot lifecycle (exclusive, Ethernet-sharing, and concurrent AP+STA via virtual ap0).
#
# Actions:
#   hotspot_ctl.sh capabilities
#   hotspot_ctl.sh start   (reads HS_SSID, HS_PASS, HS_BAND, HS_MODE, HS_IFNAME from env ONLY)
#   hotspot_ctl.sh stop    (optional HS_CONN from env)
#
# Security: NEVER accepts passwords via CLI arguments so secrets never appear in /proc/<pid>/cmdline.

set -euo pipefail

ACTION="${1:-}"
AP_VIRTUAL_IF="ap0"
CON_NAME="dshell-hotspot"

err() {
    printf '%s\n' "$*" >&2
}

detect_wifi_if() {
    local requested="${HS_IFNAME:-}"
    if [[ -n "$requested" && "$requested" != "$AP_VIRTUAL_IF" ]]; then
        printf '%s\n' "$requested"
        return 0
    fi
    local dev=""
    # Prefer connected managed Wi-Fi interface (excluding virtual ap0)
    dev="$(nmcli -t -f DEVICE,TYPE,STATE dev 2>/dev/null | awk -F: -v ap="$AP_VIRTUAL_IF" '
        $2 == "wifi" && $1 != ap {
            if ($3 == "connected") { found = 1; print $1; exit }
            if (first == "") first = $1
        }
        END { if (!found && first != "") print first }
    ' || true)"
    if [[ -z "$dev" ]]; then
        dev="$(iw dev 2>/dev/null | awk -v ap="$AP_VIRTUAL_IF" '
            $1 == "Interface" { cur = $2 }
            $1 == "type" && $2 == "managed" && cur != "" && cur != ap { print cur; exit }
        ' || true)"
    fi
    printf '%s\n' "$dev"
}

cmd_capabilities() {
    local wifi_if
    wifi_if="$(detect_wifi_if)"
    WIFI_IF="$wifi_if" python3 - <<'PY'
import json
import os
import re
import subprocess

wifi_if = os.environ.get("WIFI_IF", "").strip()
wiphy = ""
sta_channel = 0
sta_band = ""

if wifi_if:
    try:
        info = subprocess.check_output(
            ["iw", "dev", wifi_if, "info"],
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=5,
        )
        m_phy = re.search(r"\bwiphy\s+(\d+)", info)
        if m_phy:
            wiphy = m_phy.group(1)
        m_ch = re.search(r"\bchannel\s+(\d+)\s+\((\d+)\s+MHz\)", info)
        if m_ch:
            sta_channel = int(m_ch.group(1))
            freq = int(m_ch.group(2))
            sta_band = "a" if (freq >= 4900 or sta_channel > 14) else "bg"
    except Exception:
        pass

iw_out = ""
try:
    cmd = ["iw", "phy", f"phy{wiphy}", "info"] if wiphy else ["iw", "list"]
    iw_out = subprocess.check_output(cmd, stderr=subprocess.DEVNULL, text=True, timeout=5)
except Exception:
    try:
        iw_out = subprocess.check_output(["iw", "list"], stderr=subprocess.DEVNULL, text=True, timeout=5)
    except Exception:
        iw_out = ""

ap_sta_supported = False
max_channels_for_ap_sta = 0

# Parse `valid interface combinations:` blocks
lines = iw_out.splitlines()
in_combos = False
combo_indent = None
current_combo = []

def eval_combo(text: str):
    global ap_sta_supported, max_channels_for_ap_sta
    if not text:
        return
    # Extract all `#{ ... } <= N` groups
    groups = re.findall(r"#\{\s*([^}]+)\s*\}\s*<=\s*(\d+)", text)
    managed_groups = []
    ap_groups = []
    for idx, (members_str, limit_str) in enumerate(groups):
        members = [m.strip() for m in members_str.split(",")]
        limit = int(limit_str)
        if "managed" in members and limit >= 1:
            managed_groups.append((idx, limit))
        if "AP" in members and limit >= 1:
            ap_groups.append((idx, limit))
    can_both = False
    for m_idx, m_lim in managed_groups:
        for a_idx, a_lim in ap_groups:
            if m_idx != a_idx:
                can_both = True
            elif m_lim >= 2:
                can_both = True
    m_tot = re.search(r"\btotal\s*<=\s*(\d+)", text)
    if m_tot and int(m_tot.group(1)) < 2:
        can_both = False
    if can_both:
        ap_sta_supported = True
        m_ch = re.search(r"#channels\s*<=\s*(\d+)", text)
        ch_lim = int(m_ch.group(1)) if m_ch else 1
        if ch_lim > max_channels_for_ap_sta:
            max_channels_for_ap_sta = ch_lim

for raw_line in lines:
    stripped = raw_line.strip()
    if stripped == "valid interface combinations:":
        in_combos = True
        combo_indent = len(raw_line) - len(raw_line.lstrip("\t "))
        current_combo = []
        continue
    if not in_combos:
        continue
    if not stripped:
        continue
    indent = len(raw_line) - len(raw_line.lstrip("\t "))
    if indent <= combo_indent:
        eval_combo(" ".join(current_combo))
        current_combo = []
        in_combos = False
        continue
    if stripped.startswith("*"):
        eval_combo(" ".join(current_combo))
        current_combo = [stripped[1:].strip()]
    else:
        current_combo.append(stripped)

if in_combos and current_combo:
    eval_combo(" ".join(current_combo))

same_channel_only = bool(ap_sta_supported and max_channels_for_ap_sta <= 1)

print(json.dumps({
    "apStaSupported": ap_sta_supported,
    "sameChannelOnly": same_channel_only,
    "wifiIf": wifi_if,
    "staChannel": sta_channel,
    "staBand": sta_band,
}))
PY
}

cleanup_ap0() {
    if ip link show dev "$AP_VIRTUAL_IF" >/dev/null 2>&1; then
        iw dev "$AP_VIRTUAL_IF" del 2>/dev/null || pkexec iw dev "$AP_VIRTUAL_IF" del 2>/dev/null || true
    fi
}

create_ap_profile_dbus() {
    # Creates or replaces NetworkManager AP connection `dshell-hotspot` via system D-Bus.
    # Reads HS_SSID, HS_PASS, AP_IFNAME, AP_BAND, AP_CHANNEL, CON_NAME exclusively from environment.
    python3 - <<'PY'
import os
import secrets
import string
import sys
import uuid
import dbus

con_name = os.environ.get("CON_NAME", "dshell-hotspot").strip() or "dshell-hotspot"
ssid = os.environ.get("HS_SSID", "").strip() or "Quickshell-AP"
pw = os.environ.get("HS_PASS", "")
ap_ifname = os.environ.get("AP_IFNAME", "").strip()
ap_band = os.environ.get("AP_BAND", "").strip()
ap_channel_raw = os.environ.get("AP_CHANNEL", "0").strip()
ap_channel = int(ap_channel_raw) if ap_channel_raw.isdigit() else 0

if not ap_ifname:
    print("Missing Wi-Fi interface for hotspot", file=sys.stderr)
    sys.exit(1)

if pw and len(pw) < 8:
    print("Hotspot password must be at least 8 characters", file=sys.stderr)
    sys.exit(1)

if not pw:
    alphabet = string.ascii_letters + string.digits
    pw = "".join(secrets.choice(alphabet) for _ in range(12))

bus = dbus.SystemBus()
settings_obj = bus.get_object(
    "org.freedesktop.NetworkManager",
    "/org/freedesktop/NetworkManager/Settings",
)
settings_iface = dbus.Interface(settings_obj, "org.freedesktop.NetworkManager.Settings")

# Remove any existing stale `dshell-hotspot` profile before creating fresh one
for cpath in settings_iface.ListConnections():
    try:
        cobj = bus.get_object("org.freedesktop.NetworkManager", cpath)
        ciface = dbus.Interface(cobj, "org.freedesktop.NetworkManager.Settings.Connection")
        cfg = ciface.GetSettings()
        cid = str(cfg.get("connection", {}).get("id", ""))
        if cid == con_name:
            ciface.Delete()
    except Exception:
        pass

con_uuid = str(uuid.uuid4())
wireless = {
    "ssid": dbus.ByteArray(ssid.encode("utf-8")),
    "mode": dbus.String("ap"),
}
if ap_band in ("bg", "a"):
    wireless["band"] = dbus.String(ap_band)
    if ap_channel > 0:
        wireless["channel"] = dbus.UInt32(ap_channel)

profile = {
    "connection": {
        "id": dbus.String(con_name),
        "uuid": dbus.String(con_uuid),
        "type": dbus.String("802-11-wireless"),
        "interface-name": dbus.String(ap_ifname),
        "autoconnect": dbus.Boolean(False),
    },
    "802-11-wireless": wireless,
    "802-11-wireless-security": {
        "key-mgmt": dbus.String("wpa-psk"),
        "psk": dbus.String(pw),
        "proto": dbus.Array([dbus.String("rsn")], signature="s"),
        "pairwise": dbus.Array([dbus.String("ccmp")], signature="s"),
        "group": dbus.Array([dbus.String("ccmp")], signature="s"),
    },
    "ipv4": {
        "method": dbus.String("shared"),
    },
    "ipv6": {
        "method": dbus.String("disabled"),
    },
}

try:
    settings_iface.AddConnection(profile)
except Exception as exc:
    print(f"Failed to create hotspot profile: {exc}", file=sys.stderr)
    sys.exit(1)

print(con_uuid)
PY
}

cmd_start() {
    local ssid="${HS_SSID:-Quickshell-AP}"
    local pass="${HS_PASS:-}"
    local req_band="${HS_BAND:-}"
    local req_mode="${HS_MODE:-concurrent}"
    local wifi_if
    wifi_if="$(detect_wifi_if)"

    if [[ -z "$wifi_if" ]]; then
        err "No Wi-Fi adapter found for hotspot"
        exit 1
    fi

    if [[ -n "$pass" && "${#pass}" -lt 8 ]]; then
        err "Hotspot password must be at least 8 characters"
        exit 1
    fi

    # Query hardware capabilities and current STA channel/band
    local cap_json
    cap_json="$(HS_IFNAME="$wifi_if" cmd_capabilities)"
    local ap_sta same_ch sta_ch sta_band
    read -r ap_sta same_ch sta_ch sta_band < <(python3 -c '
import json, sys
d = json.loads(sys.stdin.read())
print(
    "1" if d.get("apStaSupported") else "0",
    "1" if d.get("sameChannelOnly") else "0",
    int(d.get("staChannel") or 0),
    str(d.get("staBand") or ""),
)
' <<< "$cap_json")

    # Check if STA is currently connected on wifi_if
    local sta_state
    sta_state="$(nmcli -t -f DEVICE,STATE dev 2>/dev/null | awk -F: -v d="$wifi_if" '$1==d{print $2; exit}' || true)"
    local sta_connected=0
    if [[ "$sta_state" == "connected" || "$sta_ch" -gt 0 ]]; then
        sta_connected=1
    fi

    local ap_ifname="$wifi_if"
    local ap_band="$req_band"
    local ap_channel="0"
    local created_ap0=0

    if [[ "$sta_connected" -eq 1 && "$req_mode" == "concurrent" ]]; then
        if [[ "$ap_sta" -ne 1 ]]; then
            err "Wi-Fi adapter ($wifi_if) does not support concurrent AP+STA mode"
            exit 1
        fi
        if [[ "$same_ch" -eq 1 ]]; then
            if [[ "$sta_ch" -le 0 || -z "$sta_band" ]]; then
                err "Could not detect active Wi-Fi channel on $wifi_if for same-channel virtual AP"
                exit 1
            fi
            ap_band="$sta_band"
            ap_channel="$sta_ch"
        else
            if [[ -z "$ap_band" && -n "$sta_band" ]]; then
                ap_band="$sta_band"
            fi
        fi

        ap_ifname="$AP_VIRTUAL_IF"

        # Create virtual AP interface ap0 if not already present
        if ! ip link show dev "$AP_VIRTUAL_IF" >/dev/null 2>&1; then
            if iw dev "$wifi_if" interface add "$AP_VIRTUAL_IF" type __ap 2>/dev/null \
                && ip link set "$AP_VIRTUAL_IF" up 2>/dev/null; then
                created_ap0=1
            else
                local pk_err=""
                if ! pk_err="$(pkexec sh -c 'iw dev "$1" interface add "$2" type __ap && ip link set "$2" up' _ "$wifi_if" "$AP_VIRTUAL_IF" 2>&1)"; then
                    cleanup_ap0
                    if [[ "$pk_err" == *"dismissed"* || "$pk_err" == *"cancelled"* || "$pk_err" == *"Not authorized"* ]]; then
                        err "Virtual AP creation cancelled by user"
                    else
                        local first_line="${pk_err%%$'\n'*}"
                        err "Failed to create virtual AP interface: ${first_line:-driver rejected virtual AP}"
                    fi
                    exit 1
                fi
                created_ap0=1
            fi
        else
            ip link set "$AP_VIRTUAL_IF" up 2>/dev/null || pkexec ip link set "$AP_VIRTUAL_IF" up 2>/dev/null || true
        fi

        # Ensure NetworkManager manages ap0 and wait briefly for it to become ready
        nmcli dev set "$AP_VIRTUAL_IF" managed yes 2>/dev/null || true
        local ready=0
        local st=""
        for _ in $(seq 1 25); do
            st="$(nmcli -t -f DEVICE,STATE dev 2>/dev/null | awk -F: -v d="$AP_VIRTUAL_IF" '$1==d{print $2; exit}' || true)"
            if [[ "$st" == "disconnected" || "$st" == "connected" ]]; then
                ready=1
                break
            fi
            sleep 0.2
        done
        if [[ "$ready" -ne 1 ]]; then
            if [[ "$created_ap0" -eq 1 ]]; then
                cleanup_ap0
            fi
            err "NetworkManager did not initialize virtual AP interface $AP_VIRTUAL_IF (state: ${st:-missing})"
            exit 1
        fi
    else
        # Exclusive or wired-Ethernet-sharing mode directly on wifi_if (never touches Ethernet)
        ap_ifname="$wifi_if"
        ap_band="$req_band"
        ap_channel="0"
    fi

    # Create NetworkManager AP profile via D-Bus using env vars only
    local con_uuid=""
    if ! con_uuid="$(CON_NAME="$CON_NAME" HS_SSID="$ssid" HS_PASS="$pass" AP_IFNAME="$ap_ifname" AP_BAND="$ap_band" AP_CHANNEL="$ap_channel" create_ap_profile_dbus)"; then
        if [[ "$created_ap0" -eq 1 ]]; then
            cleanup_ap0
        fi
        exit 1
    fi

    # Activate hotspot profile by UUID (no secrets on argv)
    local up_err=""
    if ! up_err="$(nmcli connection up uuid "$con_uuid" 2>&1)"; then
        nmcli connection delete uuid "$con_uuid" >/dev/null 2>&1 || true
        if [[ "$created_ap0" -eq 1 ]]; then
            cleanup_ap0
        fi
        local first_line="${up_err%%$'\n'*}"
        if [[ "$ap_ifname" == "$AP_VIRTUAL_IF" && "$ap_band" == "a" && "$ap_channel" -ge 52 && "$ap_channel" -le 144 ]]; then
            err "Hotspot failed on 5 GHz DFS channel $ap_channel (try 2.4 GHz or exclusive mode): ${first_line}"
        else
            err "Hotspot activation failed: ${first_line:-unknown error}"
        fi
        exit 1
    fi
}

cmd_stop() {
    local target="${HS_CONN:-}"
    local stopped_any=0

    # Bring down specified hotspot connection if active
    if [[ -n "$target" ]]; then
        if nmcli connection down "$target" >/dev/null 2>&1; then
            stopped_any=1
        fi
    fi

    # Also bring down dshell-hotspot and any other active AP-mode Wi-Fi connections
    while IFS= read -r conn; do
        [[ -z "$conn" ]] && continue
        local mode
        mode="$(nmcli -g 802-11-wireless.mode connection show "$conn" 2>/dev/null || true)"
        if [[ "$mode" == "ap" ]]; then
            nmcli connection down "$conn" >/dev/null 2>&1 || true
            stopped_any=1
        fi
    done < <(nmcli -t -f NAME,TYPE connection show --active 2>/dev/null \
        | awk -F: '$NF=="802-11-wireless"{sub(/:802-11-wireless$/,""); gsub(/\\:/,":"); print}' || true)

    # Remove virtual ap0 interface if present
    if ip link show dev "$AP_VIRTUAL_IF" >/dev/null 2>&1; then
        if ! iw dev "$AP_VIRTUAL_IF" del 2>/dev/null; then
            local del_err=""
            if ! del_err="$(pkexec iw dev "$AP_VIRTUAL_IF" del 2>&1)"; then
                local first_line="${del_err%%$'\n'*}"
                err "Hotspot stopped, but failed to remove $AP_VIRTUAL_IF: ${first_line:-permission denied}"
                exit 1
            fi
        fi
    fi

    if [[ "$stopped_any" -eq 0 && -z "$target" ]]; then
        # Nothing was active, still exit 0 cleanly
        exit 0
    fi
}

case "$ACTION" in
    capabilities)
        cmd_capabilities
        ;;
    start)
        cmd_start
        ;;
    stop)
        cmd_stop
        ;;
    *)
        err "Usage: hotspot_ctl.sh {capabilities|start|stop}"
        exit 2
        ;;
esac
