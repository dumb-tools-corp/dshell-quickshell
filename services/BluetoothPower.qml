pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import ".."

// Single source of truth for Bluetooth adapter power, paired vs. nearby devices,
// pairing/trusting/forgetting, and connected Bluetooth headset audio profiles (A2DP / HFP).
Singleton {
    id: root

    property bool enabling: false
    property bool _destroying: false
    property string busyAddress: ""
    property var _actionQueue: []
    property string _activeActionNotice: ""
    property string _activeActionError: ""
    property string _activeActionOutput: ""
    property bool _needsSudoUnblock: false

    // Connected Bluetooth audio card profiles & battery metadata
    property string audioCardName: ""
    property var audioProfiles: []     // [{ name, label, active }]
    property var bluetoothAudioCards: ({}) // MAC -> { cardName, activeProfile, activeCodec, profiles }
    property var deviceBatteryMap: ({})    // MAC -> 0..100
    property int deviceMetaRev: 0

    // Active BlueZ pairing request emitted by dctl bluez-agent:
    // { id, type, device, address, passkey, entered, uuid } or null.
    property var pairingRequest: null
    property var pairingQueue: []
    property int _agentRetries: 0

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool enabled: !!adapter && adapter.enabled
    readonly property bool powered: enabled
    readonly property bool discovering: !!adapter && adapter.discovering
    readonly property bool agentRunning: agentProc.running

    // All known devices (connected first, then paired, then alphabetical).
    readonly property var devices: {
        const src = (adapter && adapter.devices) ? adapter.devices.values : null;
        if (!src) return [];
        const out = [];
        for (let i = 0; i < src.length; i++) {
            if (src[i]) out.push(src[i]);
        }
        out.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            if (a.paired !== b.paired) return a.paired ? -1 : 1;
            return String(a.name || a.address).localeCompare(String(b.name || b.address));
        });
        return out;
    }

    readonly property var pairedDevices: {
        const out = [];
        for (let i = 0; i < devices.length; i++) {
            if (devices[i] && (devices[i].paired || devices[i].connected)) out.push(devices[i]);
        }
        return out;
    }

    readonly property var nearbyDevices: {
        const out = [];
        for (let i = 0; i < devices.length; i++) {
            const d = devices[i];
            if (d && !d.paired && !d.connected) out.push(d);
        }
        return out;
    }

    readonly property var connectedDevice: {
        for (let i = 0; i < devices.length; i++) {
            if (devices[i] && devices[i].connected) return devices[i];
        }
        return null;
    }

    readonly property bool hasConnectedDevice: connectedDevice !== null

    readonly property string icon: {
        if (!enabled) return "󰂲";
        if (hasConnectedDevice) return "󰂱";
        return "";
    }

    readonly property string subtitle: {
        if (enabling) return "Enabling…";
        if (!enabled) return "Off";
        if (connectedDevice) return connectedDevice.name || "Connected";
        return "On";
    }

    function setDiscovering(on) {
        if (adapter) adapter.discovering = !!on;
    }

    function toggleDiscovery() {
        if (adapter) adapter.discovering = !adapter.discovering;
    }

    function isDeviceConnecting(dev) {
        if (!dev) return false;
        return dev.state === BluetoothDeviceState.Connecting;
    }

    function isDeviceDisconnecting(dev) {
        if (!dev) return false;
        return dev.state === BluetoothDeviceState.Disconnecting;
    }

    function isDeviceBusy(dev) {
        if (!dev) return false;
        const addr = String(dev.address || "");
        if (addr.length > 0 && root.busyAddress === addr) return true;
        if (root.pairingRequest !== null && root.pairingRequest.address === addr) return true;
        return root.isDeviceConnecting(dev) || root.isDeviceDisconnecting(dev);
    }

    function _runNextBtAction() {
        if (btActionProc.running || root._actionQueue.length === 0) return;
        const q = root._actionQueue.slice();
        const next = q.shift();
        root._actionQueue = q;
        root.busyAddress = next.addr;
        root._activeActionNotice = next.notice || "";
        root._activeActionError = next.errorNotice || "";
        root._activeActionOutput = "";
        btActionProc.command = next.command;
        btActionProc.running = true;
    }

    function _enqueueBtAction(addr, command, notice, errorNotice) {
        if (btActionProc.running && root.busyAddress === addr) return;
        for (let i = 0; i < root._actionQueue.length; i++) {
            if (root._actionQueue[i].addr === addr) return;
        }
        const q = root._actionQueue.slice();
        q.push({ addr: addr, command: command, notice: notice || "", errorNotice: errorNotice || "" });
        root._actionQueue = q;
        root._runNextBtAction();
    }

    function connectDevice(dev) {
        if (!dev || !dev.address) return;
        if (root.isDeviceBusy(dev) || dev.connected) return;
        const addr = String(dev.address);
        const label = String(dev.name || addr);
        if (adapter && adapter.discovering) {
            adapter.discovering = false;
        }
        root._enqueueBtAction(addr, [
            "sh", "-c",
            "ADDR=\"$1\"; " +
            "bluetoothctl trust \"$ADDR\" >/dev/null 2>&1 || true; " +
            "OUT=$(bluetoothctl connect \"$ADDR\" 2>&1); RC=$?; " +
            "if [ \"$RC\" -ne 0 ]; then " +
            "  case \"$OUT\" in *InProgress*|*br-connection-busy*) sleep 1.5 ;; *) sleep 0.6 ;; esac; " +
            "  if bluetoothctl info \"$ADDR\" 2>/dev/null | grep -q 'Connected: yes'; then RC=0; " +
            "  else OUT=$(bluetoothctl connect \"$ADDR\" 2>&1); RC=$?; fi; " +
            "fi; " +
            "printf '%s\\n' \"$OUT\"; exit \"$RC\"",
            "sh", addr
        ], "Connected to " + label, "Failed to connect to " + label);
    }

    function disconnectDevice(dev) {
        if (!dev || !dev.address) return;
        if (root.isDeviceBusy(dev) || !dev.connected) return;
        const addr = String(dev.address);
        const label = String(dev.name || addr);
        root._enqueueBtAction(addr, [
            "sh", "-c",
            "ADDR=\"$1\"; bluetoothctl disconnect \"$ADDR\" 2>&1",
            "sh", addr
        ], "Disconnected " + label, "Failed to disconnect " + label);
    }

    function pairDevice(dev) {
        if (!dev || !dev.address) return;
        if (root.isDeviceBusy(dev)) return;
        const addr = String(dev.address);
        const label = String(dev.name || addr);
        if (adapter && adapter.discovering) {
            adapter.discovering = false;
        }
        root._enqueueBtAction(addr, [
            "sh", "-c",
            "ADDR=\"$1\"; bluetoothctl trust \"$ADDR\" >/dev/null 2>&1 || true; " +
            "bluetoothctl pair \"$ADDR\" 2>&1 && bluetoothctl connect \"$ADDR\" 2>&1",
            "sh", addr
        ], "Paired " + label, "Failed to pair " + label);
    }

    function forgetDevice(dev) {
        if (!dev || !dev.address) return;
        const addr = String(dev.address);
        const label = String(dev.name || addr);
        root._enqueueBtAction(addr, [
            "sh", "-c",
            "ADDR=\"$1\"; bluetoothctl disconnect \"$ADDR\" >/dev/null 2>&1 || true; " +
            "bluetoothctl untrust \"$ADDR\" >/dev/null 2>&1 || true; " +
            "bluetoothctl remove \"$ADDR\" 2>&1",
            "sh", addr
        ], "Removed " + label, "Failed to remove " + label);
    }

    function _normMac(mac) {
        return String(mac || "").trim().replace(/_/g, ":").toUpperCase();
    }

    function codecTagForProfile(name) {
        const n = String(name || "").toLowerCase();
        if (!n || n === "off") return "";
        if (n.indexOf("ldac") >= 0) return "LDAC";
        if (n.indexOf("aptx_hd") >= 0 || n.indexOf("aptx-hd") >= 0) return "aptX HD";
        if (n.indexOf("aptx_ll") >= 0 || n.indexOf("aptx-ll") >= 0) return "aptX LL";
        if (n.indexOf("aptx") >= 0) return "aptX";
        if (n.indexOf("aac") >= 0) return "AAC";
        if (n.indexOf("sbc_xq") >= 0 || n.indexOf("sbc-xq") >= 0) return "SBC-XQ";
        if (n.indexOf("a2dp-sink") === 0 || n.indexOf("a2dp_sink") === 0) return "SBC";
        if (n.indexOf("headset-head-unit") === 0 || n.indexOf("handsfree") >= 0 || n.indexOf("hfp") >= 0 || n.indexOf("hsp") >= 0) {
            return "HFP";
        }
        return "";
    }

    function friendlyProfileLabel(name, desc) {
        const n = String(name || "").toLowerCase();
        const d = String(desc || "");
        if (n.indexOf("a2dp-sink") === 0 || n.indexOf("a2dp_sink") === 0) {
            if (n.indexOf("ldac") >= 0) return "Hi-Fi (LDAC)";
            if (n.indexOf("aptx_hd") >= 0 || n.indexOf("aptx-hd") >= 0) return "Hi-Fi (aptX HD)";
            if (n.indexOf("aptx") >= 0) return "Hi-Fi (aptX)";
            if (n.indexOf("aac") >= 0) return "Hi-Fi (AAC)";
            if (n.indexOf("sbc_xq") >= 0 || n.indexOf("sbc-xq") >= 0) return "Hi-Fi (SBC-XQ)";
            return "Hi-Fi Audio (A2DP / SBC)";
        }
        if (n.indexOf("headset-head-unit") === 0 || n.indexOf("handsfree") >= 0) {
            return "Headset + Mic (HFP)";
        }
        return d.length > 0 ? d : name;
    }

    function _macFromBluezCardName(cardName) {
        const s = String(cardName || "");
        const idx = s.indexOf("bluez_card.");
        if (idx < 0) return "";
        const raw = s.slice(idx + "bluez_card.".length).split(".")[0];
        const parts = raw.split("_");
        if (parts.length === 6) return parts.join(":").toUpperCase();
        return raw.replace(/_/g, ":").toUpperCase();
    }

    function batteryForDevice(dev) {
        const _rev = root.deviceMetaRev;
        if (!dev) return -1;
        if (dev.batteryAvailable && Number.isFinite(Number(dev.battery))) {
            const pct = Math.round(Number(dev.battery) * 100);
            if (pct >= 0 && pct <= 100) return pct;
        }
        const mac = root._normMac(dev.address);
        if (mac && root.deviceBatteryMap && root.deviceBatteryMap[mac] !== undefined) {
            return Number(root.deviceBatteryMap[mac]);
        }
        return -1;
    }

    function activeProfileFor(mac) {
        const _rev = root.deviceMetaRev;
        const k = root._normMac(mac);
        const info = k ? root.bluetoothAudioCards[k] : null;
        return info ? String(info.activeProfile || "") : "";
    }

    function activeCodecLabel(mac) {
        const _rev = root.deviceMetaRev;
        const k = root._normMac(mac);
        const info = k ? root.bluetoothAudioCards[k] : null;
        return info ? String(info.activeCodec || "") : "";
    }

    function profilesForDevice(mac) {
        const _rev = root.deviceMetaRev;
        const k = root._normMac(mac);
        const info = k ? root.bluetoothAudioCards[k] : null;
        return (info && Array.isArray(info.profiles)) ? info.profiles : [];
    }

    function setBluetoothCardProfile(mac, profile) {
        const k = root._normMac(mac);
        const prof = String(profile || "").trim();
        if (!k || !prof) return false;
        const info = root.bluetoothAudioCards[k];
        const cardName = (info && info.cardName) ? String(info.cardName) : ("bluez_card." + k.replace(/:/g, "_"));
        Audio.setCardProfile(cardName, prof);
        profileRefreshDelay.restart();
        return true;
    }

    function _syncAudioProfilesFromAudio() {
        const cards = Audio.audioCards || [];
        const cardMap = {};
        for (let i = 0; i < cards.length; i++) {
            const c = cards[i];
            const cname = String(c && c.name || "");
            if (cname.indexOf("bluez_card.") !== 0) continue;
            const mac = root._macFromBluezCardName(cname);
            const activeProf = String(c.activeProfile || "");
            const profList = Array.isArray(c.profiles) ? c.profiles : [];
            const out = [];
            const seenNames = ({});
            for (let j = 0; j < profList.length; j++) {
                const p = profList[j];
                if (!p || p.name === "off" || p.available === false) continue;
                if (seenNames[p.name]) continue;
                seenNames[p.name] = true;
                const lbl = root.friendlyProfileLabel(p.name, p.description);
                out.push({
                    value: p.name,
                    name: p.name,
                    label: lbl,
                    codec: root.codecTagForProfile(p.name),
                    active: p.name === activeProf
                });
            }
            if (mac) {
                cardMap[mac] = {
                    cardName: cname,
                    activeProfile: activeProf,
                    activeCodec: root.codecTagForProfile(activeProf),
                    profiles: out
                };
            }
        }
        root.bluetoothAudioCards = cardMap;

        if (!hasConnectedDevice) {
            root.audioCardName = "";
            root.audioProfiles = [];
            root.deviceMetaRev += 1;
            return;
        }
        const primaryMac = root.connectedDevice ? root._normMac(root.connectedDevice.address) : "";
        let matched = (primaryMac && cardMap[primaryMac]) ? cardMap[primaryMac] : null;
        if (!matched) {
            const keys = Object.keys(cardMap);
            if (keys.length > 0) matched = cardMap[keys[0]];
        }
        if (!matched) {
            root.audioCardName = "";
            root.audioProfiles = [];
        } else {
            root.audioCardName = matched.cardName;
            root.audioProfiles = matched.profiles.slice(0, 6);
        }
        root.deviceMetaRev += 1;
    }

    function refreshDeviceBatteries() {
        if (btBatteryProc.running) return;
        const macs = [];
        for (let i = 0; i < devices.length; i++) {
            const d = devices[i];
            if (d && d.connected && d.address) {
                macs.push(String(d.address).trim());
            }
        }
        if (macs.length === 0) {
            root.deviceBatteryMap = ({});
            root.deviceMetaRev += 1;
            return;
        }
        btBatteryProc.command = [
            "sh", "-c",
            "for p in $(upower -e 2>/dev/null); do " +
            "  info=$(upower -i \"$p\" 2>/dev/null); " +
            "  mac=$(printf '%s\\n' \"$info\" | awk -F': *' '/serial:/ {print toupper($2); exit}'); " +
            "  pct=$(printf '%s\\n' \"$info\" | awk '/percentage:/ {gsub(/[^0-9]/, \"\", $2); print $2; exit}'); " +
            "  if [ -n \"$mac\" ] && [ -n \"$pct\" ]; then printf '%s %s\\n' \"$mac\" \"$pct\"; fi; " +
            "done; " +
            "for m in \"$@\"; do " +
            "  pct=$(bluetoothctl info \"$m\" 2>/dev/null | sed -n 's/.*Battery Percentage:.*(\\([0-9][0-9]*\\)).*/\\1/p' | head -n1); " +
            "  if [ -n \"$pct\" ]; then printf '%s %s\\n' \"$(printf '%s' \"$m\" | tr '[:lower:]' '[:upper:]')\" \"$pct\"; fi; " +
            "done",
            "sh"
        ].concat(macs);
        btBatteryProc.running = true;
    }

    function refreshAudioProfiles() {
        if (!hasConnectedDevice) {
            root.audioCardName = "";
            root.audioProfiles = [];
            root.bluetoothAudioCards = ({});
            root.deviceBatteryMap = ({});
            root.deviceMetaRev += 1;
            return;
        }
        Audio.refreshCards();
        root._syncAudioProfilesFromAudio();
        root.refreshDeviceBatteries();
    }

    function setAudioProfile(profileName) {
        if (!root.audioCardName || !profileName) return;
        Audio.setCardProfile(root.audioCardName, String(profileName));
        profileRefreshDelay.restart();
    }

    function _advancePairingQueue() {
        const q = Array.isArray(root.pairingQueue) ? root.pairingQueue.slice() : [];
        if (q.length > 0) {
            const next = q.shift();
            root.pairingQueue = q;
            root.pairingRequest = next;
        } else {
            root.pairingRequest = null;
        }
    }

    function respondPairing(accept, value) {
        const req = root.pairingRequest;
        if (!req) return;
        root._advancePairingQueue();
        if (!agentProc.running) return;
        const payload = {
            id: Number(req.id) || 0,
            accept: !!accept,
            value: (value !== undefined && value !== null) ? String(value) : ""
        };
        agentProc.write(JSON.stringify(payload) + "\n");
    }

    function cancelPairing() {
        root.respondPairing(false, "");
    }

    function rejectAllPairing() {
        const pending = [];
        if (root.pairingRequest) pending.push(root.pairingRequest);
        if (Array.isArray(root.pairingQueue)) {
            for (let i = 0; i < root.pairingQueue.length; i++) {
                if (root.pairingQueue[i]) pending.push(root.pairingQueue[i]);
            }
        }
        root.pairingQueue = [];
        root.pairingRequest = null;
        if (!agentProc.running) return;
        for (let j = 0; j < pending.length; j++) {
            agentProc.write(JSON.stringify({ id: Number(pending[j].id) || 0, accept: false, value: "" }) + "\n");
        }
    }

    function _handleAgentLine(rawLine) {
        const line = String(rawLine || "").trim();
        if (line.length === 0) return;
        try {
            const ev = JSON.parse(line);
            if (!ev || typeof ev !== "object") return;
            root._agentRetries = 0;
            ShellHealth.clearIssue("bluez-agent");
            const kind = String(ev.type || "");
            if (kind === "cancel") {
                const cid = Number(ev.id) || 0;
                if (cid === 0) {
                    root.pairingQueue = [];
                    root.pairingRequest = null;
                } else if (root.pairingRequest && Number(root.pairingRequest.id) === cid) {
                    root._advancePairingQueue();
                } else if (Array.isArray(root.pairingQueue) && root.pairingQueue.length > 0) {
                    root.pairingQueue = root.pairingQueue.filter(r => !r || Number(r.id) !== cid);
                }
                return;
            }
            if (kind === "confirm_passkey" || kind === "request_pin" || kind === "request_passkey"
                    || kind === "display_passkey" || kind === "authorize") {
                // Never queue unsolicited pairing/authorization prompts while locked.
                if (ShellState.screenLocked) {
                    if (agentProc.running) {
                        agentProc.write(JSON.stringify({ id: Number(ev.id) || 0, accept: false, value: "" }) + "\n");
                    }
                    return;
                }
                const req = {
                    id: Number(ev.id) || 0,
                    type: kind,
                    device: String(ev.device || ev.address || "Bluetooth Device"),
                    address: String(ev.address || ""),
                    passkey: String(ev.passkey || ""),
                    entered: Number(ev.entered) || 0,
                    uuid: String(ev.uuid || "")
                };
                if (!root.pairingRequest) {
                    root.pairingRequest = req;
                } else if (Number(root.pairingRequest.id) === req.id && req.id > 0) {
                    // Live update to currently displayed request (e.g. DisplayPasskey entered count)
                    root.pairingRequest = req;
                } else {
                    const q = Array.isArray(root.pairingQueue) ? root.pairingQueue.slice() : [];
                    let updated = false;
                    for (let i = 0; i < q.length; i++) {
                        if (q[i] && Number(q[i].id) === req.id && req.id > 0) {
                            q[i] = req;
                            updated = true;
                            break;
                        }
                    }
                    if (!updated) q.push(req);
                    root.pairingQueue = q;
                }
            }
        } catch (e) {
            console.warn("BluetoothPower: invalid bluez_agent JSON:", line);
        }
    }

    onPoweredChanged: {
        root._agentRetries = 0;
        agentRestartTimer.stop();
        if (powered) {
            if (!agentProc.running) agentProc.running = true;
        } else {
            root.pairingQueue = [];
            root.pairingRequest = null;
            if (agentProc.running) agentProc.running = false;
        }
    }

    Component.onCompleted: {
        if (root.powered && !agentProc.running) agentProc.running = true;
    }

    Component.onDestruction: {
        root._destroying = true;
        agentRestartTimer.stop();
        profileRefreshDelay.stop();
        nativeCheckTimer.stop();
        refreshTimer.stop();
        if (agentProc.running) agentProc.running = false;
        if (btActionProc.running) btActionProc.running = false;
        if (btBatteryProc.running) btBatteryProc.running = false;
        if (nativeEnableProc.running) nativeEnableProc.running = false;
        if (unblockProc.running) unblockProc.running = false;
    }

    Timer {
        id: agentRestartTimer
        interval: 4000
        repeat: false
        onTriggered: {
            if (!root._destroying && root.powered && !agentProc.running) {
                agentProc.running = true;
            }
        }
    }

    Process {
        id: agentProc
        command: [Quickshell.env("HOME") + "/.local/bin/dctl", "bluez-agent"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: (line) => root._handleAgentLine(line)
        }
        onExited: {
            root.pairingQueue = [];
            root.pairingRequest = null;
            if (root._destroying) return;
            if (root.powered) {
                if (root._agentRetries < 3) {
                    root._agentRetries += 1;
                    agentRestartTimer.restart();
                } else {
                    ShellHealth.reportIssue("bluez-agent", "Bluetooth pairing agent exited repeatedly", "warning");
                }
            }
        }
    }

    onConnectedDeviceChanged: profileRefreshDelay.restart()

    Timer {
        id: profileRefreshDelay
        interval: 600
        repeat: false
        onTriggered: root.refreshAudioProfiles()
    }

    Process {
        id: btBatteryProc
        stdout: StdioCollector {
            onStreamFinished: {
                const map = {};
                const lines = String(text || "").split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const parts = lines[i].trim().split(/\s+/);
                    if (parts.length < 2) continue;
                    const mac = root._normMac(parts[0]);
                    const pct = Number(parts[1]);
                    if (mac.length >= 11 && Number.isFinite(pct) && pct >= 0 && pct <= 100) {
                        map[mac] = Math.round(pct);
                    }
                }
                root.deviceBatteryMap = map;
                root.deviceMetaRev += 1;
            }
        }
    }

    Process {
        id: btActionProc
        stdout: SplitParser {
            onRead: (line) => {
                const s = String(line || "").trim();
                if (s.length > 0) root._activeActionOutput = root._activeActionOutput.length > 0 ? (root._activeActionOutput + "\n" + s) : s;
            }
        }
        onExited: (exitCode) => {
            if (root._destroying) return;
            const notice = root._activeActionNotice;
            const errNotice = root._activeActionError;
            const out = root._activeActionOutput;
            root._activeActionNotice = "";
            root._activeActionError = "";
            root._activeActionOutput = "";
            if (exitCode === 0) {
                if (notice.length > 0) Notify.status(notice);
            } else {
                if (out.length > 0) console.warn("BluetoothPower action failed:", out);
                if (errNotice.length > 0) Notify.status(errNotice);
            }
            root.busyAddress = "";
            profileRefreshDelay.restart();
            root._runNextBtAction();
        }
    }

    Connections {
        target: Audio
        function onAudioCardsChanged() {
            root._syncAudioProfilesFromAudio();
        }
    }

    Process {
        id: nativeEnableProc
        command: [
            "sh", "-c",
            "rfkill unblock bluetooth 2>/dev/null || true; " +
            "if rfkill list bluetooth 2>/dev/null | grep -qi 'Soft blocked: yes'; then echo RFKILL_BLOCKED; exit 2; fi; " +
            "bluetoothctl power on 2>/dev/null"
        ]
        stdout: SplitParser {
            onRead: (line) => {
                if (String(line || "").indexOf("RFKILL_BLOCKED") >= 0) {
                    root._needsSudoUnblock = true;
                }
            }
        }
        onStarted: {
            root.enabling = true;
            root._needsSudoUnblock = false;
        }
        onExited: (code) => {
            if (root._destroying) return;
            const adapter = Bluetooth.defaultAdapter;
            if (code !== 0 && !root._needsSudoUnblock && adapter && !adapter.enabled) {
                adapter.enabled = true;
            }
            root.enabling = false;
            nativeCheckTimer.restart();
        }
    }

    Timer {
        id: nativeCheckTimer
        interval: 1200
        repeat: false
        onTriggered: {
            const adapter = Bluetooth.defaultAdapter;
            if (adapter && adapter.enabled) {
                root.showStatus("Bluetooth enabled");
            } else if (root._needsSudoUnblock) {
                unblockProc.running = true;
            } else {
                root.showStatus("Bluetooth could not be enabled");
            }
        }
    }

    function buildTerminalCommand(shellCmd) {
        const term = String(Config.terminalCmd || "ghostty").trim() || "ghostty";
        const base = term.split("/").pop().toLowerCase();
        if (base === "ghostty" || base === "kitty" || base === "alacritty" || base === "foot") {
            return [term, "--class", "floating", "-e", "sh", "-lc", shellCmd];
        }
        return [term, "-e", "sh", "-lc", shellCmd];
    }

    Process {
        id: unblockProc
        command: root.buildTerminalCommand("sudo rfkill unblock bluetooth && bluetoothctl power on")
        onStarted: root.enabling = true
        onExited: {
            root.enabling = false;
            refreshTimer.restart();
        }
    }

    Timer {
        id: refreshTimer
        interval: 650
        repeat: false
        onTriggered: {
            const adapter = Bluetooth.defaultAdapter;
            if (adapter && !adapter.enabled) {
                console.warn("BluetoothPower: adapter is still off; check sudo/rfkill and bluetooth.service.");
                root.showStatus("Bluetooth could not be enabled");
            } else if (adapter && adapter.enabled) {
                root.showStatus("Bluetooth enabled");
            }
        }
    }

    function showStatus(message) {
        Notify.status(message);
    }

    function enable() {
        if (root.enabling || nativeEnableProc.running || unblockProc.running) return;
        nativeEnableProc.running = true;
    }

    function disable() {
        const adapter = Bluetooth.defaultAdapter;
        if (adapter && adapter.enabled) adapter.enabled = false;
        root.showStatus("Bluetooth disabled");
    }

    function toggle() {
        const adapter = Bluetooth.defaultAdapter;
        if (!adapter) {
            root.enable();
            return;
        }
        if (adapter.enabled) root.disable();
        else root.enable();
    }
}
