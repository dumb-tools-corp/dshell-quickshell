pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import ".."
import "WifiHelper.js" as WifiHelper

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

    property bool _destroying: false

    readonly property var connectedNetwork: (!root._destroying && networks.length > 0 && networks[0] && networks[0].connected) ? networks[0] : null
    readonly property bool isConnected: connectedNetwork !== null
    readonly property string ssid: connectedNetwork ? String(connectedNetwork.name || "") : ""
    readonly property real signalStrength: {
        const raw = (connectedNetwork && connectedNetwork.signalStrength !== undefined)
            ? Number(connectedNetwork.signalStrength) : 0.0;
        return Number.isFinite(raw) ? raw : 0.0;
    }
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
    onCaptivePortalChanged: {
        if (captivePortal) {
            const netLabel = root.ssid || root.wiredConnection || "Network";
            Notify.send(
                "Sign in to network",
                netLabel + " requires captive portal authentication.",
                {
                    key: "wifi-captive-portal",
                    appName: "Wi-Fi",
                    glyph: "wifi",
                    urgency: "normal",
                    timeout: 8000,
                    bypassDnd: true,
                    actions: [{ id: "open_portal", text: "Open Captive Portal" }],
                    onAction: () => root.openCaptivePortal()
                }
            );
        }
    }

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
    readonly property string hotspotActiveChannelInfo: WifiHelper.formatChannelInfo(hotspotChannel, hotspotBand)
    readonly property string hotspotChannelInfo: WifiHelper.formatChannelInfo(hotspotStaChannel, hotspotStaBand)

    property string vpnBusyName: ""
    property string _pendingForgetSsid: ""
    property string _pendingActionOk: ""
    property string _pendingActionFail: ""
    property string _lastActionStderr: ""

    readonly property bool actionBusy: actionProc.running
    signal actionCompleted(bool ok, string message)

    readonly property bool anyVpnActive: vpnActive || tailscaleActive
    readonly property bool extendingWifi: hotspotActive && hotspotConcurrent && isConnected
    readonly property bool hasInternet: wiredConnected || isConnected
    readonly property string primaryLinkType: wiredConnected ? "wired" : (isConnected ? "wifi" : "none")
    readonly property string primaryLabel: {
        if (wiredConnected) return wiredConnection || wiredInterface || "Wired";
        if (isConnected) return ssid;
        return wifiOn ? "Disconnected" : "Off";
    }

    readonly property string networkIcon: {
        if (wiredConnected) return "ethernet-port";
        if (hotspotActive && !isConnected) return "router";
        if (!wifiOn) return "wifi-off";
        if (!isConnected) return "wifi-zero";
        return signalGlyph(signalStrength);
    }

    readonly property string helperBin: Config.helperBin

    function signalGlyph(strength) { return WifiHelper.signalGlyph(strength); }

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
        if (!rescanProc.running) rescanProc.running = true;
        refreshDetails();
    }

    function refreshDetails() {
        if (!detailsProc.running) detailsProc.running = true;
    }

    function refreshHotspotCaps() {
        if (!hotspotCapProc.running) hotspotCapProc.running = true;
    }

    property string _pendingSecretCopy: ""

    function copySecret(text) {
        const s = String(text || "");
        if (!s) return false;
        root._pendingSecretCopy = s;
        if (copySecretProc.running) copySecretProc.running = false;
        copySecretProc.stdinEnabled = true;
        copySecretProc.running = true;
        return true;
    }

    function openCaptivePortal() {
        Quickshell.execDetached([
            "env", "-u", "QT_QUICK_BACKEND", "-u", "QSG_RENDER_LOOP", "--",
            "sh", "-c",
            "if command -v gio >/dev/null 2>&1; then exec gio open 'http://nmcheck.gnome.org'; else exec xdg-open 'http://nmcheck.gnome.org'; fi"
        ]);
    }

    function _staIfname() {
        return (wifiDev && wifiDev.name && String(wifiDev.name) !== "ap0") ? String(wifiDev.name) : "";
    }

    function _runAction(cmd, env, opts) {
        const o = opts || ({});
        root._pendingForgetSsid = String(o.forgetSsid || "");
        root._pendingActionOk = String(o.okMsg || "");
        root._pendingActionFail = String(o.failMsg || "");
        root._lastActionStderr = "";
        if (o.vpnBusyName) root.vpnBusyName = o.vpnBusyName;
        if (o.hotspotBusy) root.hotspotBusy = true;
        actionProc.environment = env || ({});
        actionProc.command = cmd;
        actionProc.running = true;
    }

    function disconnectWired() {
        if (!wiredInterface || actionProc.running) return;
        _runAction(["nmcli", "device", "disconnect", wiredInterface], ({}), ({}));
    }

    function toggleVpn(name, currentlyActive) {
        if (!name || actionProc.running) return;
        _runAction(["nmcli", "connection", currentlyActive ? "down" : "up", "id", name], ({}), { vpnBusyName: name });
    }

    function toggleTailscale() {
        if (!tailscaleAvailable || actionProc.running) return;
        const cmd = tailscaleActive
            ? ["sh", "-c", "tailscale down 2>/dev/null || pkexec tailscale down 2>/dev/null"]
            : ["sh", "-c", "tailscale up 2>/dev/null || pkexec tailscale up 2>/dev/null"];
        _runAction(cmd, ({}), { vpnBusyName: "__tailscale__" });
    }

    function setTailscaleExitNode(nodeIdOrEmpty) {
        if (!tailscaleAvailable || actionProc.running) return;
        const target = String(nodeIdOrEmpty || "").trim();
        _runAction(
            [
                "sh", "-c",
                "T=\"$1\"; tailscale set --exit-node=\"$T\" 2>/dev/null || pkexec tailscale set --exit-node=\"$T\" 2>/dev/null || exit 1",
                "sh", target
            ],
            ({}),
            {
                okMsg: target.length > 0 ? "Updated Tailscale exit node" : "Cleared Tailscale exit node",
                failMsg: "Failed to change Tailscale exit node",
                vpnBusyName: "__tailscale__"
            }
        );
    }

    function connectWithPassword(ssid, password) {
        const name = String(ssid || "").trim();
        const pw = String(password || "");
        if (!name || !pw || actionProc.running) return false;
        _runAction(
            [root.helperBin, "nm-connect"],
            { NM_SSID: name, NM_PASS: pw, NM_SEC: "wpa-psk", NM_IDENT: "", NM_ANON_IDENT: "", NM_EAP: "peap", NM_IFNAME: _staIfname(), NM_HIDDEN: "0" },
            { okMsg: "Connected to " + name, failMsg: "Failed to connect to " + name }
        );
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
        _runAction(
            [root.helperBin, "nm-connect"],
            {
                NM_SSID: name, NM_PASS: pw, NM_SEC: sec, NM_IDENT: ident, NM_ANON_IDENT: anon,
                NM_EAP: (eap === "ttls" || eap === "pwd") ? eap : "peap",
                NM_IFNAME: _staIfname(), NM_HIDDEN: "1"
            },
            { okMsg: "Connected to hidden network " + name, failMsg: "Failed to join hidden network " + name }
        );
        return true;
    }

    function connectEnterprise(ssid, identity, password, eapMethod, anonIdentity) {
        const name = String(ssid || "").trim();
        const ident = String(identity || "").trim();
        const pw = String(password || "");
        const eap = String(eapMethod || "peap").trim().toLowerCase();
        const anon = String(anonIdentity || "").trim();
        if (!name || !ident || !pw || actionProc.running) return false;
        _runAction(
            [root.helperBin, "nm-connect"],
            {
                NM_SSID: name, NM_PASS: pw, NM_SEC: "wpa-eap", NM_IDENT: ident, NM_ANON_IDENT: anon,
                NM_EAP: (eap === "ttls" || eap === "pwd") ? eap : "peap",
                NM_IFNAME: _staIfname(), NM_HIDDEN: "0"
            },
            { okMsg: "Connected to " + name, failMsg: "Enterprise auth failed for " + name }
        );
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
        const wasActive = root.hotspotActive;
        _runAction(
            [root.helperBin, "hotspot-ctl", "start"],
            { HS_SSID: name, HS_PASS: pw, HS_BAND: b, HS_MODE: mode, HS_IFNAME: _staIfname() },
            {
                hotspotBusy: true,
                okMsg: (wasActive ? "Updated hotspot: " : "Started hotspot: ") + name,
                failMsg: wasActive ? "Failed to update hotspot" : "Failed to start hotspot"
            }
        );
        return true;
    }

    function extendWifi(customSsid, customPassword) {
        if (actionProc.running) return false;
        if (!root.isConnected) {
            root.actionCompleted(false, "Connect to a Wi-Fi network first to extend it");
            return false;
        }
        if (!root.hotspotSupportsConcurrent) {
            root.actionCompleted(false, "This Wi-Fi adapter does not support simultaneous Wi-Fi + AP mode");
            return false;
        }
        let baseName = String(customSsid || "").trim();
        if (!baseName) {
            const up = String(root.ssid || "WiFi").trim();
            baseName = (up.length > 28 ? up.slice(0, 28) : up) + "-Ext";
        }
        const explicitPw = String(customPassword || "").trim();
        if (explicitPw.length > 0) {
            return root.startHotspot(baseName, explicitPw, "", true);
        }
        // Try reusing the upstream Wi-Fi passphrase so nearby devices can connect seamlessly.
        const connName = String(root.ssid || "");
        const fallbackPw = String(root.hotspotPassword || "");
        _runAction(
            [
                "sh", "-c",
                'pw="$HS_FALLBACK_PW"; '
                + 'if [ -n "$HS_UPSTREAM" ]; then '
                + '  u=$(nmcli -s -g 802-11-wireless-security.psk connection show id "$HS_UPSTREAM" 2>/dev/null | head -n1); '
                + '  if [ ${#u} -ge 8 ]; then pw="$u"; fi; '
                + 'fi; '
                + 'HS_SSID="$HS_TARGET_SSID" HS_PASS="$pw" HS_BAND="" HS_MODE="concurrent" HS_IFNAME="$HS_STA_IF" exec "$HS_HELPER" hotspot-ctl start'
            ],
            {
                HS_UPSTREAM: connName,
                HS_FALLBACK_PW: fallbackPw,
                HS_TARGET_SSID: baseName,
                HS_STA_IF: _staIfname(),
                HS_HELPER: root.helperBin
            },
            {
                hotspotBusy: true,
                okMsg: "Extending Wi-Fi as " + baseName,
                failMsg: "Failed to extend Wi-Fi"
            }
        );
        return true;
    }

    function stopHotspot() {
        if (!hotspotActive || actionProc.running) return;
        _runAction(
            [root.helperBin, "hotspot-ctl", "stop"],
            root.hotspotName ? ({ HS_CONN: root.hotspotName }) : ({}),
            { hotspotBusy: true, okMsg: "Stopped hotspot", failMsg: "Failed to stop hotspot" }
        );
    }

    function forgetNetwork(ssid) {
        const name = String(ssid || "").trim();
        if (!name || actionProc.running) return;
        _runAction(["nmcli", "connection", "delete", "id", name], ({}), { forgetSsid: name });
    }

    function isRelevantNmEvent(line) { return WifiHelper.isRelevantNmEvent(line); }

    function parseHotspotCaps(raw) {
        const res = WifiHelper.parseHotspotCaps(raw);
        root.hotspotSupportsConcurrent = res.hotspotSupportsConcurrent;
        root.hotspotSameChannelOnly = res.hotspotSameChannelOnly;
        root.hotspotStaChannel = res.hotspotStaChannel;
        root.hotspotStaBand = res.hotspotStaBand;
    }

    function parseDetails(raw) {
        WifiHelper.applyDetails(root, WifiHelper.parseDetails(raw));
    }

    Timer {
        id: refreshDebounce
        interval: 800
        repeat: false
        onTriggered: root.refreshDetails()
    }

    Process {
        id: connectivityCheckProc
        command: ["nmcli", "networking", "connectivity", "check"]
        onExited: refreshDebounce.restart()
    }

    onIsConnectedChanged: {
        refreshDebounce.restart();
        root.refreshHotspotCaps();
        if (root.isConnected && !connectivityCheckProc.running) {
            connectivityCheckProc.running = true;
        }
    }
    onWifiOnChanged: refreshDebounce.restart()
    onWifiDevChanged: root.refreshHotspotCaps()

    Timer {
        id: rescanTimeoutTimer
        interval: 20000
        repeat: false
        onTriggered: {
            if (rescanProc.running) rescanProc.running = false;
        }
    }

    Process {
        id: rescanProc
        command: ["nmcli", "device", "wifi", "rescan"]
        onStarted: rescanTimeoutTimer.restart()
        onExited: rescanTimeoutTimer.stop()
    }

    Process {
        id: copySecretProc
        command: ["wl-copy", "--sensitive", "-n"]
        stdinEnabled: true
        onStarted: {
            const payload = root._pendingSecretCopy;
            root._pendingSecretCopy = "";
            copySecretProc.write(payload);
            copySecretProc.stdinEnabled = false;
        }
        onExited: root._pendingSecretCopy = ""
    }

    Timer {
        id: actionTimeoutTimer
        interval: 75000
        repeat: false
        onTriggered: {
            if (actionProc.running) {
                actionProc.running = false;
                actionProc.environment = ({});
                const failMsg = root._pendingActionFail || "Network action timed out";
                root._pendingForgetSsid = "";
                root._pendingActionOk = "";
                root._pendingActionFail = "";
                root._lastActionStderr = "";
                root.vpnBusyName = "";
                root.hotspotBusy = false;
                Notify.status(failMsg);
                root.actionCompleted(false, failMsg);
                refreshDebounce.restart();
            }
        }
    }

    Process {
        id: actionProc
        onStarted: actionTimeoutTimer.restart()
        onRunningChanged: {
            if (!running) {
                actionTimeoutTimer.stop();
                actionProc.environment = ({});
            }
        }
        stdout: SplitParser {
            onRead: (line) => {
                const trimmed = String(line || "").trim();
                if (trimmed.startsWith("{")) {
                    try {
                        const obj = JSON.parse(trimmed);
                        if (obj && obj.ok === false && obj.error && root._lastActionStderr.length === 0) {
                            root._lastActionStderr = String(obj.error);
                        }
                    } catch (e) {}
                }
            }
        }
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
        command: [root.helperBin, "hotspot-ctl", "capabilities"]
        stdout: StdioCollector {
            onStreamFinished: root.parseHotspotCaps(text)
        }
    }

    Process {
        id: detailsProc
        command: ["sh", "-c", WifiHelper.DETAILS_PROBE_SCRIPT]
        stdout: StdioCollector {
            onStreamFinished: root.parseDetails(text)
        }
    }

    property int _nmMonitorRetries: 0

    Timer {
        id: nmMonitorRestartTimer
        interval: Math.min(60000, 3000 * Math.pow(2, Math.min(4, root._nmMonitorRetries)))
        repeat: false
        onTriggered: {
            if (!nmMonitor.running) {
                nmMonitor.running = true;
                refreshDebounce.restart();
            }
        }
    }

    // Event-driven NetworkManager watcher: updates wired/VPN/hotspot/connectivity state immediately,
    // with exponential backoff and retry cap if NetworkManager is absent.
    Process {
        id: nmMonitor
        running: true
        command: [root.helperBin, "nm-monitor"]
        stdout: SplitParser {
            onRead: (line) => {
                root._nmMonitorRetries = 0;
                if (root.isRelevantNmEvent(line)) refreshDebounce.restart();
            }
        }
        onExited: {
            if (!root._destroying && root._nmMonitorRetries < 8) {
                root._nmMonitorRetries++;
                nmMonitorRestartTimer.restart();
            }
        }
    }

    Component.onCompleted: {
        root.refreshDetails();
        root.refreshHotspotCaps();
    }
    Component.onDestruction: {
        root._destroying = true;
        refreshDebounce.stop();
        nmMonitorRestartTimer.stop();
        root._pendingSecretCopy = "";
        actionProc.environment = ({});
        if (nmMonitor.running) nmMonitor.running = false;
        if (detailsProc.running) detailsProc.running = false;
        if (hotspotCapProc.running) hotspotCapProc.running = false;
        if (rescanProc.running) rescanProc.running = false;
        if (actionProc.running) actionProc.running = false;
        if (copySecretProc.running) copySecretProc.running = false;
    }
}
