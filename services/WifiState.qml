pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking

// Single source of truth for network state: Wi-Fi, wired/Ethernet, VPN/WireGuard,
// Tailscale, captive-portal detection, and exclusive/concurrent Wi-Fi hotspot.
// Shared across NetworkModule, WifiPanel (WifiPopup + SettingsPopup), SettingsPopup, and LockScreen.
Singleton {
    id: root

    readonly property var wifiDev: {
        const list = Networking.devices ? Networking.devices.values : null;
        if (!list) return null;
        let fallback = null;
        for (let i = 0; i < list.length; i++) {
            const d = list[i];
            if (d && d.scannerEnabled !== undefined) {
                if (String(d.name || "") !== "ap0") return d;
                if (!fallback) fallback = d;
            }
        }
        return fallback;
    }

    // Connected first, then saved, then strongest signal. Hidden (nameless) networks are skipped.
    readonly property var networks: {
        const src = (wifiDev && wifiDev.networks) ? wifiDev.networks.values : null;
        if (!src) return [];
        const out = [];
        for (let i = 0; i < src.length; i++) {
            if (src[i] && src[i].name) out.push(src[i]);
        }
        out.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            if (a.known !== b.known) return a.known ? -1 : 1;
            return b.signalStrength - a.signalStrength;
        });
        return out;
    }

    readonly property var connectedNetwork: (networks.length > 0 && networks[0].connected) ? networks[0] : null
    readonly property bool isConnected: connectedNetwork !== null
    readonly property string ssid: connectedNetwork ? connectedNetwork.name : ""
    readonly property real signalStrength: (connectedNetwork && connectedNetwork.signalStrength !== undefined) ? (Number(connectedNetwork.signalStrength) || 0.0) : 0.0
    readonly property bool wifiOn: Networking.wifiEnabled
    readonly property bool hwBlocked: Networking.wifiHardwareEnabled === false
    readonly property bool rescanning: rescanProc.running

    // ---- Wired / Ethernet & Wi-Fi IP details (via NetworkManager) ----
    property bool wiredConnected: false
    property string wiredInterface: ""
    property string wiredConnection: ""
    property string wiredIp: ""
    property string wiredGateway: ""
    property string wiredSpeed: ""
    property string wifiIp: ""
    property string wifiSpeed: ""

    // ---- Captive portal / connectivity ----
    property string connectivityState: "unknown"
    property bool captivePortal: false

    // ---- VPN / WireGuard / Tailscale / Hotspot ----
    property var vpnConnections: []   // [{ name, uuid, type, active }]
    property bool vpnActive: false
    property string activeVpnName: ""
    property bool tailscaleAvailable: false
    property bool tailscaleActive: false
    property string tailscaleIp: ""
    property string tailscaleExitNode: ""
    property var tailscaleExitNodes: [] // [{ id, label, ip, online, active }]
    property string activeExitNodeId: ""
    property bool hotspotActive: false
    property string hotspotName: ""     // NetworkManager connection ID (e.g. dshell-hotspot or dshell-hotspot-ap0)
    property string hotspotSsid: ""     // Broadcast SSID (e.g. Quickshell-AP)
    property string hotspotDevice: ""   // AP interface (e.g. ap0 or wlp0s20f3)
    property string hotspotIp: ""       // AP gateway IP (e.g. 10.42.99.1)
    property int hotspotChannel: 0      // Active AP channel
    property string hotspotBand: ""     // Active AP band ("bg" | "a" | "")
    property string hotspotPassword: "" // Current active hotspot WPA passphrase
    property var hotspotClients: []     // [{ mac, ip, host, signal }]
    property bool hotspotBusy: false
    property bool hotspotSupportsConcurrent: false
    property bool hotspotSameChannelOnly: true
    property int hotspotStaChannel: 0
    property string hotspotStaBand: ""
    readonly property bool hotspotConcurrent: hotspotActive && (hotspotName === "dshell-hotspot-ap0" || isConnected || wiredConnected)
    readonly property int hotspotClientCount: hotspotClients ? hotspotClients.length : 0
    readonly property string hotspotActiveChannelInfo: {
        if (hotspotChannel <= 0) return "";
        const bandLabel = hotspotBand === "a" ? "5 GHz" : (hotspotBand === "bg" ? "2.4 GHz" : "");
        return bandLabel ? ("Ch " + hotspotChannel + " (" + bandLabel + ")") : ("Ch " + hotspotChannel);
    }
    readonly property string hotspotChannelInfo: {
        if (hotspotStaChannel <= 0) return "";
        const bandLabel = hotspotStaBand === "a" ? "5 GHz" : (hotspotStaBand === "bg" ? "2.4 GHz" : "");
        return bandLabel ? ("Ch " + hotspotStaChannel + " (" + bandLabel + ")") : ("Ch " + hotspotStaChannel);
    }

    property string vpnBusyName: ""
    property string _pendingForgetSsid: ""
    property string _pendingActionOk: ""
    property string _pendingActionFail: ""
    property string _lastActionStderr: ""

    readonly property bool actionBusy: actionProc.running
    signal actionCompleted(bool ok, string message)

    readonly property bool anyVpnActive: vpnActive || tailscaleActive
    readonly property bool hasInternet: wiredConnected || isConnected
    readonly property string primaryLinkType: wiredConnected ? "wired" : (isConnected ? "wifi" : "none")
    readonly property string primaryLabel: {
        if (wiredConnected) return wiredConnection || wiredInterface || "Wired";
        if (isConnected) return ssid;
        return wifiOn ? "Disconnected" : "Off";
    }

    readonly property string networkIcon: {
        if (wiredConnected) return "󰈀";
        if (hotspotActive && !isConnected) return "󰀂";
        if (!wifiOn) return "󰖪";
        if (!isConnected) return "󰤯";
        return signalGlyph(signalStrength);
    }

    readonly property string tooltipText: {
        const lines = [];
        if (wiredConnected) {
            const meta = [];
            if (wiredIp) meta.push(wiredIp);
            if (wiredSpeed) meta.push(wiredSpeed);
            lines.push("Wired: " + (wiredConnection || wiredInterface || "Ethernet")
                + (meta.length > 0 ? (" (" + meta.join(" · ") + ")") : ""));
        }
        if (isConnected) {
            const meta = [Math.round(signalStrength * 100) + "%"];
            if (wifiIp) meta.push(wifiIp);
            lines.push("Wi-Fi: " + ssid + " (" + meta.join(" · ") + ")");
        } else if (!wiredConnected) {
            lines.push(wifiOn ? "Wi-Fi: Disconnected" : "Wi-Fi: Off");
        }
        if (captivePortal) {
            lines.push("Sign-in required (Captive Portal)");
        }
        if (hotspotActive) {
            const hsLabel = hotspotSsid || hotspotName || "Active";
            const meta = [];
            meta.push(hotspotClientCount === 1 ? "1 client" : (hotspotClientCount + " clients"));
            if (hotspotConcurrent) meta.push("Concurrent");
            lines.push("Hotspot: " + hsLabel + " (" + meta.join(" · ") + ")");
        }
        if (vpnActive) {
            lines.push("VPN: " + activeVpnName);
        }
        if (tailscaleActive) {
            lines.push("Tailscale: " + (tailscaleIp || "Connected")
                + (tailscaleExitNode ? (" · Exit " + tailscaleExitNode) : ""));
        }
        return lines.join("\n");
    }

    // Helper script invoked with `python3 -c` that reads ALL credentials strictly from
    // Process.environment (0400 /proc/<pid>/environ), creates the NM profile over system D-Bus
    // (zero secrets in argv or on disk), activates it by UUID, and cleans up the profile on failure.
    readonly property string _nmConnectPy: [
        "import os, subprocess, sys, uuid, dbus",
        "ssid = os.environ.get('NM_SSID', '').strip()",
        "pw = os.environ.get('NM_PASS', '')",
        "sec = os.environ.get('NM_SEC', 'wpa-psk').strip().lower()",
        "ident = os.environ.get('NM_IDENT', '').strip()",
        "anon = os.environ.get('NM_ANON_IDENT', '').strip()",
        "eap = os.environ.get('NM_EAP', 'peap').strip().lower()",
        "if eap not in ('peap', 'ttls', 'pwd'): eap = 'peap'",
        "hidden = os.environ.get('NM_HIDDEN', '0') == '1'",
        "ifname = os.environ.get('NM_IFNAME', '').strip()",
        "if not ssid:",
        "    print('Missing SSID', file=sys.stderr); sys.exit(1)",
        "if not ifname:",
        "    out = subprocess.check_output(['nmcli', '-t', '-f', 'DEVICE,TYPE', 'dev'], text=True, timeout=5)",
        "    for ln in out.splitlines():",
        "        parts = ln.split(':')",
        "        if len(parts) >= 2 and parts[1] == 'wifi' and parts[0] != 'ap0':",
        "            ifname = parts[0]; break",
        "if not ifname:",
        "    print('No Wi-Fi interface found', file=sys.stderr); sys.exit(1)",
        "bus = dbus.SystemBus()",
        "s_obj = bus.get_object('org.freedesktop.NetworkManager', '/org/freedesktop/NetworkManager/Settings')",
        "s_iface = dbus.Interface(s_obj, 'org.freedesktop.NetworkManager.Settings')",
        "con_uuid = str(uuid.uuid4())",
        "wifi_cfg = {'ssid': dbus.ByteArray(ssid.encode('utf-8')), 'mode': dbus.String('infrastructure')}",
        "if hidden: wifi_cfg['hidden'] = dbus.Boolean(True)",
        "profile = {",
        "    'connection': {'id': dbus.String(ssid), 'uuid': dbus.String(con_uuid), 'type': dbus.String('802-11-wireless'), 'interface-name': dbus.String(ifname)},",
        "    '802-11-wireless': wifi_cfg,",
        "    'ipv4': {'method': dbus.String('auto')},",
        "    'ipv6': {'method': dbus.String('auto')},",
        "}",
        "if sec == 'wpa-psk':",
        "    profile['802-11-wireless-security'] = {'key-mgmt': dbus.String('wpa-psk'), 'psk': dbus.String(pw)}",
        "elif sec == 'wpa-eap':",
        "    profile['802-11-wireless-security'] = {'key-mgmt': dbus.String('wpa-eap')}",
        "    eap_cfg = {'eap': dbus.Array([dbus.String(eap)], signature='s'), 'identity': dbus.String(ident), 'password': dbus.String(pw)}",
        "    if eap == 'peap': eap_cfg['phase2-auth'] = dbus.String('mschapv2')",
        "    elif eap == 'ttls': eap_cfg['phase2-auth'] = dbus.String('pap')",
        "    if anon and eap != 'pwd': eap_cfg['anonymous-identity'] = dbus.String(anon)",
        "    profile['802-1x'] = eap_cfg",
        "conn_path = None",
        "try:",
        "    conn_path = s_iface.AddConnection(profile)",
        "except Exception as exc:",
        "    print(f'Failed to create profile: {exc}', file=sys.stderr); sys.exit(1)",
        "def cleanup():",
        "    try:",
        "        c_obj = bus.get_object('org.freedesktop.NetworkManager', conn_path)",
        "        dbus.Interface(c_obj, 'org.freedesktop.NetworkManager.Settings.Connection').Delete()",
        "    except Exception:",
        "        subprocess.run(['nmcli', 'connection', 'delete', 'uuid', con_uuid], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)",
        "try:",
        "    res = subprocess.run(['nmcli', 'connection', 'up', 'uuid', con_uuid], capture_output=True, text=True, timeout=35)",
        "    if res.returncode != 0:",
        "        cleanup()",
        "        msg = (res.stderr or res.stdout or 'Connection failed').strip().splitlines()[0]",
        "        print(msg, file=sys.stderr); sys.exit(1)",
        "except subprocess.TimeoutExpired:",
        "    cleanup()",
        "    print('Connection timed out', file=sys.stderr); sys.exit(1)",
        "except Exception as exc:",
        "    cleanup()",
        "    print(str(exc), file=sys.stderr); sys.exit(1)",
    ].join("\n")

    function signalGlyph(strength) {
        const s = Number(strength || 0);
        if (s >= 0.75) return "󰤨";
        if (s >= 0.50) return "󰤥";
        if (s >= 0.25) return "󰤢";
        return "󰤟";
    }

    function isOpen(net) {
        return !!net && (net.security === WifiSecurityType.Open || net.security === WifiSecurityType.Owe);
    }

    function isPsk(net) {
        return !!net && (net.security === WifiSecurityType.WpaPsk
            || net.security === WifiSecurityType.Wpa2Psk
            || net.security === WifiSecurityType.Sae);
    }

    function isEnterprise(net) {
        if (!net) return false;
        if (net.security === WifiSecurityType.WpaEap
            || net.security === WifiSecurityType.Wpa2Eap
            || net.security === WifiSecurityType.Wpa3SuiteB192) {
            return true;
        }
        const raw = (WifiSecurityType && WifiSecurityType.toString)
            ? String(WifiSecurityType.toString(net.security) || "")
            : String(net.security || "");
        const up = raw.toUpperCase();
        return up.indexOf("EAP") >= 0 || up.indexOf("802-1X") >= 0 || up.indexOf("802.1X") >= 0 || up.indexOf("SUITEB") >= 0;
    }

    function securityLabel(net) {
        if (isOpen(net)) return "Open";
        if (isPsk(net)) return "Secured";
        if (isEnterprise(net)) return "Enterprise (802.1X)";
        return "Other";
    }

    function toggleWifi() {
        if (!hwBlocked) Networking.wifiEnabled = !Networking.wifiEnabled;
    }

    function setScanning(enabled) {
        if (wifiDev) wifiDev.scannerEnabled = !!enabled;
    }

    function rescan() {
        if (wifiDev) wifiDev.scannerEnabled = true;
        rescanProc.running = false;
        rescanProc.running = true;
        refreshDetails();
    }

    function refreshDetails() {
        if (!detailsProc.running) detailsProc.running = true;
        if (!hotspotCapProc.running) hotspotCapProc.running = true;
    }

    function openCaptivePortal() {
        Quickshell.execDetached(["xdg-open", "http://nmcheck.gnome.org"]);
    }

    function disconnectWired() {
        if (!wiredInterface || actionProc.running) return;
        root._pendingForgetSsid = "";
        root._pendingActionOk = "";
        root._pendingActionFail = "";
        root._lastActionStderr = "";
        actionProc.environment = ({});
        actionProc.command = ["nmcli", "device", "disconnect", wiredInterface];
        actionProc.running = true;
    }

    function toggleVpn(name, currentlyActive) {
        if (!name || actionProc.running) return;
        root._pendingForgetSsid = "";
        root._pendingActionOk = "";
        root._pendingActionFail = "";
        root._lastActionStderr = "";
        root.vpnBusyName = name;
        actionProc.environment = ({});
        actionProc.command = ["nmcli", "connection", currentlyActive ? "down" : "up", name];
        actionProc.running = true;
    }

    function toggleTailscale() {
        if (!tailscaleAvailable || actionProc.running) return;
        root._pendingForgetSsid = "";
        root._pendingActionOk = "";
        root._pendingActionFail = "";
        root._lastActionStderr = "";
        root.vpnBusyName = "__tailscale__";
        actionProc.environment = ({});
        actionProc.command = tailscaleActive
            ? ["sh", "-c", "tailscale down 2>/dev/null || pkexec tailscale down 2>/dev/null || true"]
            : ["sh", "-c", "tailscale up 2>/dev/null || pkexec tailscale up 2>/dev/null || true"];
        actionProc.running = true;
    }

    function setTailscaleExitNode(nodeIdOrEmpty) {
        if (!tailscaleAvailable || actionProc.running) return;
        const target = String(nodeIdOrEmpty || "").trim();
        root._pendingForgetSsid = "";
        root._pendingActionOk = target.length > 0 ? "Updated Tailscale exit node" : "Cleared Tailscale exit node";
        root._pendingActionFail = "Failed to change Tailscale exit node";
        root._lastActionStderr = "";
        root.vpnBusyName = "__tailscale__";
        actionProc.environment = ({});
        actionProc.command = [
            "sh", "-c",
            "T=\"$1\"; tailscale set --exit-node=\"$T\" 2>/dev/null || pkexec tailscale set --exit-node=\"$T\" 2>/dev/null || exit 1",
            "sh", target
        ];
        actionProc.running = true;
    }

    function connectWithPassword(ssid, password) {
        const name = String(ssid || "").trim();
        const pw = String(password || "");
        if (!name || !pw || actionProc.running) return false;
        const ifname = (wifiDev && wifiDev.name && String(wifiDev.name) !== "ap0") ? String(wifiDev.name) : "";
        root._pendingForgetSsid = "";
        root._pendingActionOk = "Connected to " + name;
        root._pendingActionFail = "Failed to connect to " + name;
        root._lastActionStderr = "";
        actionProc.environment = ({
            NM_SSID: name,
            NM_PASS: pw,
            NM_SEC: "wpa-psk",
            NM_IDENT: "",
            NM_ANON_IDENT: "",
            NM_EAP: "peap",
            NM_IFNAME: ifname,
            NM_HIDDEN: "0"
        });
        actionProc.command = ["python3", "-c", root._nmConnectPy];
        actionProc.running = true;
        return true;
    }

    function connectHidden(ssid, password, security, identity, eapMethod, anonIdentity) {
        const name = String(ssid || "").trim();
        const pw = String(password || "");
        const sec = String(security || "wpa-psk").trim().toLowerCase();
        const ident = String(identity || "").trim();
        const eap = String(eapMethod || "peap").trim().toLowerCase();
        const anon = String(anonIdentity || "").trim();
        if (!name || actionProc.running) return false;
        if (sec === "wpa-psk" && pw.length === 0) {
            root.actionCompleted(false, "Password is required for WPA hidden network");
            return false;
        }
        if (sec === "wpa-eap" && (ident.length === 0 || pw.length === 0)) {
            root.actionCompleted(false, "Identity and password are required for Enterprise network");
            return false;
        }
        const ifname = (wifiDev && wifiDev.name && String(wifiDev.name) !== "ap0") ? String(wifiDev.name) : "";
        root._pendingForgetSsid = "";
        root._pendingActionOk = "Connected to hidden network " + name;
        root._pendingActionFail = "Failed to join hidden network " + name;
        root._lastActionStderr = "";
        actionProc.environment = ({
            NM_SSID: name,
            NM_PASS: pw,
            NM_SEC: sec,
            NM_IDENT: ident,
            NM_ANON_IDENT: anon,
            NM_EAP: (eap === "ttls" || eap === "pwd") ? eap : "peap",
            NM_IFNAME: ifname,
            NM_HIDDEN: "1"
        });
        actionProc.command = ["python3", "-c", root._nmConnectPy];
        actionProc.running = true;
        return true;
    }

    function connectEnterprise(ssid, identity, password, eapMethod, anonIdentity) {
        const name = String(ssid || "").trim();
        const ident = String(identity || "").trim();
        const pw = String(password || "");
        const eap = String(eapMethod || "peap").trim().toLowerCase();
        const anon = String(anonIdentity || "").trim();
        if (!name || !ident || !pw || actionProc.running) return false;
        const ifname = (wifiDev && wifiDev.name && String(wifiDev.name) !== "ap0") ? String(wifiDev.name) : "";
        root._pendingForgetSsid = "";
        root._pendingActionOk = "Connected to " + name;
        root._pendingActionFail = "Enterprise auth failed for " + name;
        root._lastActionStderr = "";
        actionProc.environment = ({
            NM_SSID: name,
            NM_PASS: pw,
            NM_SEC: "wpa-eap",
            NM_IDENT: ident,
            NM_ANON_IDENT: anon,
            NM_EAP: (eap === "ttls" || eap === "pwd") ? eap : "peap",
            NM_IFNAME: ifname,
            NM_HIDDEN: "0"
        });
        actionProc.command = ["python3", "-c", root._nmConnectPy];
        actionProc.running = true;
        return true;
    }

    function startHotspot(ssid, password, band, concurrent) {
        if (actionProc.running) return false;
        const name = String(ssid || "").trim() || "Quickshell-AP";
        const pw = String(password || "");
        const b = (band === "bg" || band === "a") ? String(band) : "";
        if (pw.length > 0 && pw.length < 8) {
            root.actionCompleted(false, "Hotspot password must be at least 8 characters");
            return false;
        }
        const wantConcurrent = (concurrent === undefined)
            ? (root.isConnected && root.hotspotSupportsConcurrent)
            : !!concurrent;
        const mode = (wantConcurrent && root.isConnected && root.hotspotSupportsConcurrent)
            ? "concurrent"
            : "exclusive";
        const ifname = (wifiDev && wifiDev.name && String(wifiDev.name) !== "ap0") ? String(wifiDev.name) : "";
        const wasActive = root.hotspotActive;
        root.hotspotBusy = true;
        root._pendingForgetSsid = "";
        root._pendingActionOk = (wasActive ? "Updated hotspot: " : "Started hotspot: ") + name;
        root._pendingActionFail = wasActive ? "Failed to update hotspot" : "Failed to start hotspot";
        root._lastActionStderr = "";
        actionProc.environment = ({
            HS_SSID: name,
            HS_PASS: pw,
            HS_BAND: b,
            HS_MODE: mode,
            HS_IFNAME: ifname
        });
        actionProc.command = [Quickshell.env("HOME") + "/.local/bin/dshell-ctl", "hotspot-ctl", "start"];
        actionProc.running = true;
        return true;
    }

    function stopHotspot() {
        if (!hotspotActive || actionProc.running) return;
        root.hotspotBusy = true;
        root._pendingForgetSsid = "";
        root._pendingActionOk = "Stopped hotspot";
        root._pendingActionFail = "Failed to stop hotspot";
        root._lastActionStderr = "";
        actionProc.environment = root.hotspotName ? ({ HS_CONN: root.hotspotName }) : ({});
        actionProc.command = [Quickshell.env("HOME") + "/.local/bin/dshell-ctl", "hotspot-ctl", "stop"];
        actionProc.running = true;
    }

    function forgetNetwork(ssid) {
        const name = String(ssid || "").trim();
        if (!name || actionProc.running) return;
        root._pendingForgetSsid = name;
        root._pendingActionOk = "";
        root._pendingActionFail = "";
        root._lastActionStderr = "";
        actionProc.environment = ({});
        actionProc.command = ["nmcli", "connection", "delete", "id", name];
        actionProc.running = true;
    }

    function isRelevantNmEvent(line) {
        const raw = String(line || "").trim();
        if (raw.length === 0) return false;
        const low = raw.toLowerCase();
        // Ignore noisy container/virtual bridge interface churn
        if (/^(veth|docker|br-|virbr|cni|flannel|cali|podman)/.test(low)) return false;
        if (low.indexOf(": veth") >= 0) return false;
        return /\b(connected|disconnected|connecting|unavailable|enabled|disabled|wifi|wi-fi|ap0|vpn|wireguard|tun\d*|tailscale|added|removed|primary connection|connectivity is now)\b/.test(low);
    }

    function parseHotspotCaps(raw) {
        try {
            const obj = JSON.parse(String(raw || "{}"));
            root.hotspotSupportsConcurrent = !!obj.apStaSupported;
            root.hotspotSameChannelOnly = obj.sameChannelOnly !== false;
            root.hotspotStaChannel = Number(obj.staChannel || 0) || 0;
            root.hotspotStaBand = String(obj.staBand || "");
        } catch (e) {
            root.hotspotSupportsConcurrent = false;
            root.hotspotSameChannelOnly = true;
            root.hotspotStaChannel = 0;
            root.hotspotStaBand = "";
        }
    }

    function parseDetails(raw) {
        const sections = String(raw || "").split("===SECTION===");
        const devText = sections[0] || "";
        const connText = sections[1] || "";
        const hotspotText = (sections[2] || "").trim();
        const tsText = (sections[3] || "").trim();
        const connState = (sections[4] || "").trim().toLowerCase();

        // 0. Parse Hotspot info first so we know its interface (e.g. ap0) before reading STA Wi-Fi IP
        let hsName = "", hsSsid = "", hsDev = "", hsIp = "", hsBand = "", hsPass = "";
        let hsChan = 0;
        const staList = [];
        const leaseMap = ({});
        if (hotspotText.length > 0) {
            const hsLines = hotspotText.split("\n");
            for (let i = 0; i < hsLines.length; i++) {
                const line = hsLines[i];
                if (!line) continue;
                const p = line.split("\t");
                const tag = (p[0] || "").trim();
                if (tag === "STATE") {
                    hsName = (p[1] || "").trim();
                    hsSsid = (p[2] || "").trim() || hsName;
                    hsDev = (p[3] || "").trim();
                } else if (tag === "IP") {
                    hsIp = (p[1] || "").trim();
                } else if (tag === "CHAN") {
                    const chParts = String(p[1] || "").trim().split(/\s+/);
                    const chNum = parseInt(chParts[0] || "0", 10) || 0;
                    const freq = parseFloat(chParts[1] || "0") || 0;
                    if (chNum > 0) {
                        hsChan = chNum;
                        hsBand = (freq >= 4900 || chNum > 14) ? "a" : "bg";
                    }
                } else if (tag === "PASS") {
                    hsPass = p.slice(1).join("\t").trim();
                } else if (tag === "STA") {
                    const mac = (p[1] || "").trim().toLowerCase();
                    const sig = (p[2] || "").trim();
                    if (mac.length > 0) staList.push({ mac: mac, signal: sig });
                } else if (tag === "LEASE") {
                    const mac = (p[1] || "").trim().toLowerCase();
                    const ip = (p[2] || "").trim();
                    const host = (p[3] || "").trim();
                    if (mac.length > 0) {
                        leaseMap[mac] = {
                            ip: ip,
                            host: (host && host !== "*") ? host : ""
                        };
                    }
                }
            }
        }
        const clients = [];
        for (let i = 0; i < staList.length; i++) {
            const st = staList[i];
            const lease = leaseMap[st.mac];
            clients.push({
                mac: st.mac,
                ip: lease ? lease.ip : "",
                host: lease ? lease.host : "",
                signal: st.signal
            });
        }
        root.hotspotActive = hsName.length > 0;
        root.hotspotName = hsName;
        root.hotspotSsid = hsSsid;
        root.hotspotDevice = hsDev;
        root.hotspotIp = hsIp;
        root.hotspotChannel = hsChan;
        root.hotspotBand = hsBand;
        root.hotspotPassword = hsPass;
        root.hotspotClients = clients;

        // 1. Parse `nmcli -t ... device show` blocks separated by blank lines
        let wConn = false, wIf = "", wName = "", wIp = "", wGw = "", wSpd = "";
        let wifiAddr = "", wifiSpd = "";

        const blocks = devText.trim().split(/\n\s*\n/);
        for (let i = 0; i < blocks.length; i++) {
            const lines = blocks[i].split("\n");
            let dev = "", type = "", state = "", conn = "", ip4 = "", gw = "", spd = "";
            for (let j = 0; j < lines.length; j++) {
                const ln = lines[j];
                const idx = ln.indexOf(":");
                if (idx < 0) continue;
                const k = ln.slice(0, idx).trim();
                const v = ln.slice(idx + 1).trim();
                if (k === "GENERAL.DEVICE") dev = v;
                else if (k === "GENERAL.TYPE") type = v;
                else if (k === "GENERAL.STATE") state = v;
                else if (k === "GENERAL.CONNECTION") conn = (v === "--" ? "" : v);
                else if (k.indexOf("IP4.ADDRESS") === 0 && !ip4) ip4 = v.split("/")[0];
                else if (k === "IP4.GATEWAY" && v !== "--") gw = v;
                else if (k === "CAPABILITIES.SPEED" && v !== "unknown" && v !== "--") spd = v;
            }
            const connected = state.indexOf("100") === 0
                || (state.indexOf("connected") !== -1 && state.indexOf("disconnected") === -1);
            if (!connected) continue;

            if (type === "ethernet" || type === "bridge" || type === "bond") {
                if (!wConn) {
                    wConn = true;
                    wIf = dev;
                    wName = conn || dev;
                    wIp = ip4;
                    wGw = gw;
                    wSpd = spd;
                }
            } else if (type === "wifi") {
                // Skip virtual AP / active hotspot device when recording STA Wi-Fi IP
                if (dev !== "ap0" && (hsDev.length === 0 || dev !== hsDev)) {
                    wifiAddr = ip4;
                    wifiSpd = spd;
                }
            }
        }

        root.wiredConnected = wConn;
        root.wiredInterface = wIf;
        root.wiredConnection = wName;
        root.wiredIp = wIp;
        root.wiredGateway = wGw;
        root.wiredSpeed = wSpd;
        root.wifiIp = wifiAddr;
        root.wifiSpeed = wifiSpd;

        // 2. Parse VPN & WireGuard profiles
        const vpns = [];
        let activeVpn = "";
        const connLines = connText.trim().split("\n");
        for (let i = 0; i < connLines.length; i++) {
            const line = connLines[i];
            if (!line) continue;
            // nmcli -t escapes colons as \:
            const parts = line.replace(/\\:/g, "\u0001").split(":").map(s => s.replace(/\u0001/g, ":"));
            if (parts.length < 4) continue;
            const name = parts[0];
            const uuid = parts[1];
            const type = parts[2];
            const active = parts[3] === "yes";
            if (type === "vpn" || type === "wireguard") {
                vpns.push({ name: name, uuid: uuid, type: type, active: active });
                if (active && !activeVpn) activeVpn = name;
            }
        }
        vpns.sort((a, b) => (a.active === b.active ? a.name.localeCompare(b.name) : (a.active ? -1 : 1)));
        root.vpnConnections = vpns;
        root.vpnActive = activeVpn.length > 0;
        root.activeVpnName = activeVpn;

        // 3. Parse Tailscale status JSON (when installed)
        if (tsText === "__NONE__" || tsText.length === 0) {
            root.tailscaleAvailable = false;
            root.tailscaleActive = false;
            root.tailscaleIp = "";
            root.tailscaleExitNode = "";
            root.tailscaleExitNodes = [];
            root.activeExitNodeId = "";
        } else {
            root.tailscaleAvailable = true;
            try {
                const ts = JSON.parse(tsText);
                const running = String(ts.BackendState || "") === "Running";
                root.tailscaleActive = running;
                const ips = (ts.Self && Array.isArray(ts.Self.TailscaleIPs)) ? ts.Self.TailscaleIPs : [];
                root.tailscaleIp = running && ips.length > 0 ? String(ips[0]) : "";
                let exitLabel = "";
                let activeId = "";
                const exitNodes = [];
                const statusExitId = (running && ts.ExitNodeStatus && ts.ExitNodeStatus.ID)
                    ? String(ts.ExitNodeStatus.ID)
                    : "";
                const peers = ts.Peer || ({});
                for (const k in peers) {
                    const p = peers[k];
                    if (!p) continue;
                    const pid = String(p.ID || "");
                    const pip = (Array.isArray(p.TailscaleIPs) && p.TailscaleIPs.length > 0)
                        ? String(p.TailscaleIPs[0])
                        : "";
                    const plabel = String(p.HostName || p.DNSName || pip || pid || "Exit node")
                        .replace(/\.$/, "")
                        .split(".")[0];
                    const isActive = running && (p.ExitNode === true || (statusExitId.length > 0 && pid === statusExitId));
                    if (p.ExitNodeOption === true || isActive) {
                        exitNodes.push({
                            id: pid,
                            label: plabel,
                            ip: pip,
                            online: p.Online !== false,
                            active: isActive
                        });
                    }
                    if (isActive) {
                        activeId = pid;
                        exitLabel = plabel;
                    }
                }
                if (running && statusExitId.length > 0 && !exitLabel) {
                    activeId = statusExitId;
                    exitLabel = "Active";
                }
                exitNodes.sort((a, b) => {
                    if (a.active !== b.active) return a.active ? -1 : 1;
                    if (a.online !== b.online) return a.online ? -1 : 1;
                    return a.label.localeCompare(b.label);
                });
                root.tailscaleExitNodes = exitNodes;
                root.activeExitNodeId = activeId;
                root.tailscaleExitNode = exitLabel;
            } catch (e) {
                root.tailscaleActive = false;
                root.tailscaleIp = "";
                root.tailscaleExitNode = "";
                root.tailscaleExitNodes = [];
                root.activeExitNodeId = "";
            }
        }

        // 4. Parse NetworkManager connectivity state (captive portal detection)
        root.connectivityState = connState || "unknown";
        root.captivePortal = (connState === "portal");
    }

    Timer {
        id: refreshDebounce
        interval: 800
        repeat: false
        onTriggered: root.refreshDetails()
    }

    onIsConnectedChanged: refreshDebounce.restart()
    onWifiOnChanged: refreshDebounce.restart()

    Process {
        id: rescanProc
        command: ["nmcli", "device", "wifi", "rescan"]
    }

    Process {
        id: actionProc
        stderr: SplitParser {
            onRead: (line) => {
                const trimmed = String(line || "").trim();
                if (trimmed.length > 0 && root._lastActionStderr.length === 0) {
                    root._lastActionStderr = trimmed;
                }
            }
        }
        onExited: (exitCode) => {
            // Immediately clear custom secret environment variables after process exits
            actionProc.environment = ({});
            const forgotten = root._pendingForgetSsid;
            const okMsg = root._pendingActionOk;
            const failMsg = root._pendingActionFail;
            const errDetail = root._lastActionStderr;
            root._pendingForgetSsid = "";
            root._pendingActionOk = "";
            root._pendingActionFail = "";
            root._lastActionStderr = "";
            if (forgotten.length > 0) {
                if (exitCode === 0) Notify.status("Forgot Wi-Fi: " + forgotten);
                else Notify.status("Failed to forget Wi-Fi: " + forgotten);
            } else if (exitCode === 0 && okMsg.length > 0) {
                Notify.status(okMsg);
                root.actionCompleted(true, okMsg);
            } else if (exitCode !== 0 && (failMsg.length > 0 || errDetail.length > 0)) {
                const shown = errDetail.length > 0 ? errDetail : failMsg;
                Notify.status(shown);
                root.actionCompleted(false, shown);
            }
            root.vpnBusyName = "";
            root.hotspotBusy = false;
            refreshDebounce.restart();
        }
    }

    Process {
        id: hotspotCapProc
        command: [Quickshell.env("HOME") + "/.local/bin/dshell-ctl", "hotspot-ctl", "capabilities"]
        stdout: StdioCollector {
            onStreamFinished: root.parseHotspotCaps(text)
        }
    }

    Process {
        id: detailsProc
        command: [
            "sh", "-c",
            "nmcli -t -f GENERAL.DEVICE,GENERAL.TYPE,GENERAL.STATE,GENERAL.CONNECTION,IP4.ADDRESS,IP4.GATEWAY,CAPABILITIES.SPEED device show 2>/dev/null; " +
            "echo '===SECTION==='; " +
            "nmcli -t -f NAME,UUID,TYPE,ACTIVE connection show 2>/dev/null; " +
            "echo '===SECTION==='; " +
            "hs_state=''; " +
            "if [ -f /run/dshell-hotspot/state.tab ] && [ -f /run/dshell-hotspot/hostapd.pid ]; then " +
            "  hpid=$(cat /run/dshell-hotspot/hostapd.pid 2>/dev/null); " +
            "  if [ -n \"$hpid\" ] && [ -r \"/proc/$hpid/comm\" ] && [ \"$(cat \"/proc/$hpid/comm\" 2>/dev/null)\" = \"hostapd\" ]; then " +
            "    hs_state=$(cat /run/dshell-hotspot/state.tab 2>/dev/null); " +
            "  fi; " +
            "fi; " +
            "if [ -z \"$hs_state\" ]; then " +
            "  hs_state=$(nmcli -t -f NAME,TYPE,DEVICE connection show --active 2>/dev/null | while IFS= read -r line; do " +
            "    [ -z \"$line\" ] && continue; " +
            "    dev=\"${line##*:}\"; rest=\"${line%:*}\"; typ=\"${rest##*:}\"; nm=\"${rest%:*}\"; " +
            "    [ \"$typ\" != \"802-11-wireless\" ] && continue; " +
            "    cname=$(printf '%s' \"$nm\" | sed 's/\\\\:/:/g'); " +
            "    m=$(nmcli -g 802-11-wireless.mode connection show id \"$cname\" 2>/dev/null); " +
            "    if [ \"$m\" = \"ap\" ]; then " +
            "      s=$(nmcli -g 802-11-wireless.ssid connection show id \"$cname\" 2>/dev/null); " +
            "      printf '%s\\t%s\\t%s\\n' \"$cname\" \"$s\" \"$dev\"; break; " +
            "    fi; " +
            "  done); " +
            "fi; " +
            "if [ -n \"$hs_state\" ]; then " +
            "  printf 'STATE\\t%s\\n' \"$hs_state\"; " +
            "  hs_cname=$(printf '%s' \"$hs_state\" | cut -f1); " +
            "  hs_dev=$(printf '%s' \"$hs_state\" | cut -f3); " +
            "  if [ -n \"$hs_dev\" ]; then " +
            "    hs_ip=$(ip -4 -o addr show dev \"$hs_dev\" 2>/dev/null | awk '{split($4,a,\"/\"); print a[1]; exit}'); " +
            "    [ -n \"$hs_ip\" ] && printf 'IP\\t%s\\n' \"$hs_ip\"; " +
            "    hs_ch=$(iw dev \"$hs_dev\" info 2>/dev/null | awk '/channel /{gsub(/[()]/,\"\",$3); print $2, $3; exit}'); " +
            "    [ -n \"$hs_ch\" ] && printf 'CHAN\\t%s\\n' \"$hs_ch\"; " +
            "    iw dev \"$hs_dev\" station dump 2>/dev/null | awk '/^Station /{if(mac!=\"\") printf \"STA\\t%s\\t%s\\n\", mac, sig; mac=$2; sig=\"\"; next} /signal:/{sig=$2} END{if(mac!=\"\") printf \"STA\\t%s\\t%s\\n\", mac, sig}'; " +
            "  fi; " +
            "  if [ \"$hs_cname\" = \"dshell-hotspot-ap0\" ]; then " +
            "    creds=\"${XDG_RUNTIME_DIR:-/tmp}/dshell-hotspot-creds\"; " +
            "    if [ -r \"$creds\" ]; then pw=$(sed -n '3p' \"$creds\" 2>/dev/null); [ -n \"$pw\" ] && printf 'PASS\\t%s\\n' \"$pw\"; fi; " +
            "    [ -r /run/dshell-hotspot/dnsmasq.leases ] && awk '{printf \"LEASE\\t%s\\t%s\\t%s\\n\", tolower($2), $3, $4}' /run/dshell-hotspot/dnsmasq.leases 2>/dev/null; " +
            "  else " +
            "    pw=$(nmcli -s -g 802-11-wireless-security.psk connection show id \"$hs_cname\" 2>/dev/null); " +
            "    [ -n \"$pw\" ] && printf 'PASS\\t%s\\n' \"$pw\"; " +
            "    for lf in /var/lib/NetworkManager/dnsmasq-*.leases; do " +
            "      [ -r \"$lf\" ] && awk '{printf \"LEASE\\t%s\\t%s\\t%s\\n\", tolower($2), $3, $4}' \"$lf\" 2>/dev/null; " +
            "    done; " +
            "  fi; " +
            "fi; " +
            "echo '===SECTION==='; " +
            "if command -v tailscale >/dev/null 2>&1; then tailscale status --json 2>/dev/null || echo '{}'; else echo '__NONE__'; fi; " +
            "echo '===SECTION==='; " +
            "nmcli networking connectivity 2>/dev/null || echo 'unknown'"
        ]
        stdout: StdioCollector {
            onStreamFinished: root.parseDetails(text)
        }
    }

    Timer {
        id: nmMonitorRestartTimer
        interval: 3000
        repeat: false
        onTriggered: {
            if (!nmMonitor.running) {
                nmMonitor.running = true;
                refreshDebounce.restart();
            }
        }
    }

    // Event-driven NetworkManager watcher: updates wired/VPN/hotspot/connectivity state immediately,
    // with automatic 3s backoff restart if NetworkManager reloads or nmcli monitor exits.
    Process {
        id: nmMonitor
        running: true
        command: [Quickshell.env("HOME") + "/.local/bin/dshell-ctl", "nm-monitor"]
        stdout: SplitParser {
            onRead: (line) => {
                if (root.isRelevantNmEvent(line)) refreshDebounce.restart();
            }
        }
        onExited: nmMonitorRestartTimer.restart()
    }

    Component.onCompleted: root.refreshDetails()
    Component.onDestruction: {
        nmMonitorRestartTimer.stop();
        if (nmMonitor.running) nmMonitor.running = false;
    }
}
