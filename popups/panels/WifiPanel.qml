import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import "../.."
import ".."

// Reusable Network panel (Wired / Ethernet, VPN / Tailscale / Hotspot, and Wi-Fi)
// shared by WifiPopup (bar) and SettingsPopup (Control Center).
ColumnLayout {
    id: root

    property bool showBack: false
    property bool active: false
    signal backClicked()

    property var promptNet: null
    property bool promptIsEnterprise: false
    property string enterpriseEap: "peap"       // "peap" | "ttls" | "pwd"
    property bool hiddenOpen: false
    property string hiddenSecurity: "wpa-psk"   // "wpa-psk" | "open" | "wpa-eap"
    property string hiddenEap: "peap"           // "peap" | "ttls" | "pwd"
    property bool hotspotOpen: false
    property bool hotspotSettingsOpen: false
    property bool hotspotShowPass: false
    property string hotspotBand: ""             // "" (auto) | "bg" (2.4G) | "a" (5G)
    property bool hotspotKeepWifi: true         // default ON: virtual AP alongside active Wi-Fi
    readonly property bool hasPrompt: promptNet !== null || hiddenOpen || hotspotOpen || hotspotSettingsOpen
    readonly property int fontSizeMicro: Math.max(9, Theme.fontSizeSmall - 1)
    property var pendingNet: null
    property bool pendingHadPsk: false
    property string statusText: ""
    property bool statusIsError: false
    property string confirmForgetSsid: ""

    Timer {
        id: forgetConfirmTimer
        interval: 3200
        repeat: false
        onTriggered: root.confirmForgetSsid = ""
    }

    // Pass Wi-Fi password via Process.environment (0400 /proc/<pid>/environ) rather than argv
    // so secrets are never exposed in world-readable /proc/<pid>/cmdline.
    Process {
        id: copySecretProc
        command: ["sh", "-c", "printf '%s' \"$QS_SECRET\" | wl-copy"]
        onExited: copySecretProc.environment = ({})
    }

    function copyWifiPassword(pw, label) {
        if (!pw) return;
        if (copySecretProc.running) copySecretProc.running = false;
        copySecretProc.environment = { QS_SECRET: String(pw) };
        copySecretProc.running = true;
        Notify.status(label || "Copied Wi-Fi password");
    }

    // Inline Wi-Fi QR Code Share state
    property bool qrOpen: false
    property bool qrLoading: false
    property string qrTargetConn: ""
    property string qrSsid: ""
    property string qrPassword: ""
    property string qrSvgUri: ""
    property string qrError: ""
    property bool qrShowPass: false
    property var qrCache: ({})
    property real qrReveal: qrOpen ? 1.0 : 0.0

    // Keep qrAnimating true briefly after qrRevealAnim completes so ColumnLayout finishes
    // polishing panel.implicitHeight before PopupSurface re-enables its height Behavior.
    Timer {
        id: qrSettleTimer
        interval: 64
        repeat: false
    }

    readonly property bool qrAnimating: qrRevealAnim.running || qrSettleTimer.running

    Behavior on qrReveal {
        enabled: root.active
        NumberAnimation {
            id: qrRevealAnim
            duration: root.qrOpen ? 220 : 240
            easing.type: root.qrOpen ? Easing.OutCubic : Easing.InOutCubic
            onRunningChanged: {
                if (running) qrSettleTimer.stop();
                else if (root.active) qrSettleTimer.restart();
            }
        }
    }

    function toggleQr(connName) {
        const target = String(connName || "");
        if (root.qrOpen && root.qrTargetConn === target) {
            root.qrOpen = false;
            return;
        }
        root.qrTargetConn = target;
        root.qrShowPass = false;
        root.qrError = "";

        const cacheKey = target.length > 0 ? ("conn:" + target) : ("wifi:" + String(WifiState.ssid || ""));
        const cached = root.qrCache && root.qrCache[cacheKey];
        if (cached && cached.svgUri) {
            root.qrSsid = cached.ssid;
            root.qrPassword = cached.password;
            root.qrSvgUri = cached.svgUri;
            root.qrLoading = false;
            root.qrOpen = true;
            return;
        }

        root.qrLoading = true;
        root.qrSvgUri = "";
        root.qrOpen = true;
        if (qrProc.running) qrProc.running = false;
        qrProc.command = target.length > 0
            ? [Config.helperBin, "wifi-qr", target]
            : [Config.helperBin, "wifi-qr"];
        qrProc.running = true;
    }

    Process {
        id: qrProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.qrLoading = false;
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    if (obj && obj.ok && obj.svgUri) {
                        root.qrSsid = String(obj.ssid || "");
                        root.qrPassword = String(obj.password || "");
                        root.qrSvgUri = String(obj.svgUri || "");
                        root.qrError = "";
                        const cacheKey = root.qrTargetConn.length > 0
                            ? ("conn:" + root.qrTargetConn)
                            : ("wifi:" + String(WifiState.ssid || root.qrSsid));
                        const nextCache = Object.assign({}, root.qrCache || ({}));
                        nextCache[cacheKey] = {
                            ssid: root.qrSsid,
                            password: root.qrPassword,
                            svgUri: root.qrSvgUri
                        };
                        root.qrCache = nextCache;
                    } else {
                        root.qrError = String((obj && obj.error) || "Could not read Wi-Fi credentials");
                    }
                } catch (e) {
                    root.qrError = "Failed to generate QR code";
                }
            }
        }
    }

    spacing: 12

    function setStatus(msg, isError) {
        root.statusText = msg;
        root.statusIsError = !!isError;
    }

    function cancelPrompt() {
        root.promptNet = null;
        root.promptIsEnterprise = false;
        root.enterpriseEap = "peap";
        identField.text = "";
        anonIdentField.text = "";
        pwField.text = "";
    }

    function cancelHiddenForm() {
        root.hiddenOpen = false;
        root.hiddenEap = "peap";
        hiddenSsidField.text = "";
        hiddenIdentField.text = "";
        hiddenAnonIdentField.text = "";
        hiddenPwField.text = "";
    }

    function cancelHotspotForm() {
        root.hotspotOpen = false;
        root.hotspotSettingsOpen = false;
        hsPwField.text = "";
    }

    function openHotspotSettings() {
        root.hotspotSettingsOpen = !root.hotspotSettingsOpen;
        if (root.hotspotSettingsOpen) {
            root.cancelPrompt();
            root.cancelHiddenForm();
            root.hotspotOpen = false;
            hsEditSsidField.text = WifiState.hotspotSsid || "Quickshell-AP";
            hsEditPwField.text = WifiState.hotspotPassword || "";
            root.hotspotBand = WifiState.hotspotBand || "";
            root.hotspotKeepWifi = WifiState.hotspotConcurrent;
            Qt.callLater(() => hsEditSsidField.forceActiveFocus());
        }
    }

    function submitHotspotSettings() {
        const ssid = hsEditSsidField.text.trim() || WifiState.hotspotSsid || "Quickshell-AP";
        const pw = hsEditPwField.text;
        if (pw.length > 0 && pw.length < 8) {
            root.setStatus("Hotspot password must be at least 8 characters", true);
            return;
        }
        const useConcurrent = WifiState.isConnected && WifiState.hotspotSupportsConcurrent && root.hotspotKeepWifi;
        root.setStatus("Updating hotspot " + ssid + "…", false);
        if (WifiState.startHotspot(ssid, pw, root.hotspotBand, useConcurrent)) {
            root.hotspotSettingsOpen = false;
            root.qrOpen = false;
            root.qrCache = ({});
        }
    }

    function cancelActiveForm() {
        if (root.promptNet !== null) {
            root.cancelPrompt();
            return true;
        }
        if (root.hiddenOpen) {
            root.cancelHiddenForm();
            return true;
        }
        if (root.hotspotOpen || root.hotspotSettingsOpen) {
            root.cancelHotspotForm();
            return true;
        }
        return false;
    }

    function connectTo(net) {
        if (!net || net.connected) return;
        root.setStatus("", false);
        root.hiddenOpen = false;
        root.hotspotOpen = false;
        root.pendingNet = net;
        root.pendingHadPsk = false;
        if (WifiState.isOpen(net) || net.known) {
            root.promptNet = null;
            root.promptIsEnterprise = false;
            net.connect();
        } else if (WifiState.isPsk(net)) {
            root.promptIsEnterprise = false;
            root.promptNet = net;
            identField.text = "";
            anonIdentField.text = "";
            pwField.text = "";
            Qt.callLater(() => pwField.forceActiveFocus());
        } else if (WifiState.isEnterprise(net)) {
            root.promptIsEnterprise = true;
            root.enterpriseEap = "peap";
            root.promptNet = net;
            identField.text = "";
            anonIdentField.text = "";
            pwField.text = "";
            Qt.callLater(() => identField.forceActiveFocus());
        } else {
            root.pendingNet = null;
            root.setStatus("Unsupported security type for " + net.name, true);
        }
    }

    function submitPassword() {
        if (!root.promptNet) return;
        if (root.promptIsEnterprise) {
            const ident = identField.text.trim();
            const anon = root.enterpriseEap !== "pwd" ? anonIdentField.text.trim() : "";
            const pw = pwField.text;
            if (ident.length === 0 || pw.length === 0) return;
            const ssid = String(root.promptNet.name || "");
            root.setStatus("Connecting to " + ssid + "…", false);
            WifiState.connectEnterprise(ssid, ident, pw, root.enterpriseEap, anon);
            root.cancelPrompt();
            return;
        }
        if (pwField.text.length === 0) return;
        root.pendingNet = root.promptNet;
        root.pendingHadPsk = true;
        root.setStatus("Connecting…", false);
        root.promptNet.connectWithPsk(pwField.text);
        root.promptNet = null;
        root.promptIsEnterprise = false;
        pwField.text = "";
    }

    function submitHidden() {
        const ssid = hiddenSsidField.text.trim();
        const sec = root.hiddenSecurity;
        const ident = hiddenIdentField.text.trim();
        const anon = root.hiddenEap !== "pwd" ? hiddenAnonIdentField.text.trim() : "";
        const pw = hiddenPwField.text;
        if (ssid.length === 0) return;
        if (sec === "wpa-psk" && pw.length === 0) return;
        if (sec === "wpa-eap" && (ident.length === 0 || pw.length === 0)) return;
        root.setStatus("Joining hidden network " + ssid + "…", false);
        if (WifiState.connectHidden(ssid, pw, sec, ident, root.hiddenEap, anon)) {
            root.cancelHiddenForm();
        }
    }

    function submitHotspot() {
        const ssid = hsSsidField.text.trim() || "Quickshell-AP";
        const pw = hsPwField.text;
        if (pw.length > 0 && pw.length < 8) {
            root.setStatus("Hotspot password must be at least 8 characters", true);
            return;
        }
        const useConcurrent = WifiState.isConnected && WifiState.hotspotSupportsConcurrent && root.hotspotKeepWifi;
        root.setStatus((useConcurrent ? "Starting concurrent hotspot " : "Starting hotspot ") + ssid + "…", false);
        if (WifiState.startHotspot(ssid, pw, root.hotspotBand, useConcurrent)) {
            root.cancelHotspotForm();
        }
    }

    onActiveChanged: {
        if (active) {
            root.cancelPrompt();
            root.cancelHiddenForm();
            root.cancelHotspotForm();
            root.pendingNet = null;
            root.confirmForgetSsid = "";
            root.setStatus("", false);
            WifiState.setScanning(true);
            WifiState.refreshDetails();
        } else {
            root.cancelPrompt();
            root.cancelHiddenForm();
            root.cancelHotspotForm();
            root.hotspotShowPass = false;
            root.confirmForgetSsid = "";
            root.qrOpen = false;
            root.qrShowPass = false;
            root.qrCache = ({});
            WifiState.setScanning(false);
        }
    }

    Timer {
        id: hotspotRefreshTimer
        interval: 4000
        repeat: true
        running: root.active && WifiState.hotspotActive
        onTriggered: WifiState.refreshDetails()
    }

    Component.onCompleted: {
        if (active) {
            WifiState.setScanning(true);
            WifiState.refreshDetails();
        }
    }
    Component.onDestruction: WifiState.setScanning(false)

    Connections {
        target: WifiState
        function onActionCompleted(ok, message) {
            root.setStatus(message, !ok);
        }
        function onHotspotActiveChanged() {
            root.qrCache = ({});
            if (!WifiState.hotspotActive) {
                root.hotspotSettingsOpen = false;
                root.hotspotShowPass = false;
                if (root.qrOpen && root.qrTargetConn.length > 0) root.qrOpen = false;
            }
        }
        function onHotspotSsidChanged() {
            root.qrCache = ({});
        }
        function onHotspotPasswordChanged() {
            root.qrCache = ({});
        }
    }

    Connections {
        target: root.pendingNet
        ignoreUnknownSignals: true

        function onConnectionFailed(reason) {
            const net = root.pendingNet;
            if (!net) return;
            if (reason === ConnectionFailReason.NoSecrets) {
                root.promptNet = net;
                root.setStatus(root.pendingHadPsk ? "Wrong password, try again" : "Password required", true);
                pwField.text = "";
                Qt.callLater(() => pwField.forceActiveFocus());
            } else {
                root.setStatus("Could not connect to " + net.name, true);
            }
            root.pendingNet = null;
        }

        function onConnectedChanged() {
            if (root.pendingNet && root.pendingNet.connected) {
                const name = root.pendingNet.name;
                root.pendingNet = null;
                root.setStatus("Connected to " + name, false);
            }
        }
    }

    ScriptModel {
        id: netModel
        values: WifiState.networks
    }

    PanelHeader {
        showBack: root.showBack
        glyph: WifiState.wiredConnected ? "󰈀" : "󰤨"
        title: WifiState.wiredConnected ? "Network" : "Wi-Fi"
        subtitle: {
            if (WifiState.wiredConnected && WifiState.isConnected && WifiState.hotspotActive) return "Wired + Wi-Fi + Hotspot";
            if (WifiState.wiredConnected && WifiState.isConnected) return "Wired + Wi-Fi";
            if (WifiState.wiredConnected && WifiState.hotspotActive) return "Wired + Hotspot";
            if (WifiState.isConnected && WifiState.hotspotActive) return "Wi-Fi + Hotspot";
            if (WifiState.hotspotActive) return "Hotspot Active";
            if (WifiState.wiredConnected) return "Wired Ethernet";
            return "";
        }
        onBackClicked: root.backClicked()

        IconButton {
            visible: WifiState.wifiOn || WifiState.wiredConnected
            glyph: "󰑐"
            active: WifiState.rescanning
            Accessible.role: Accessible.Button
            Accessible.name: "Rescan Wi-Fi networks"
            onClicked: {
                root.setStatus("Refreshing network…", false);
                WifiState.rescan();
            }
        }

        ToggleSwitch {
            checked: WifiState.wifiOn
            interactive: !WifiState.hwBlocked
            Accessible.role: Accessible.CheckBox
            Accessible.name: "Toggle Wi-Fi"
            onToggled: WifiState.toggleWifi()
        }
    }

    Divider {}

    Text {
        Layout.fillWidth: true
        visible: text.length > 0
        text: WifiState.hwBlocked ? "Wi-Fi is blocked by a hardware switch" : root.statusText
        wrapMode: Text.WordWrap
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: (WifiState.hwBlocked || root.statusIsError) ? Theme.error : Theme.on_surface_variant
    }

    // ---- CAPTIVE PORTAL BANNER (W-02) ----
    Rectangle {
        Layout.fillWidth: true
        visible: WifiState.captivePortal && WifiState.hasInternet
        implicitHeight: portalRow.implicitHeight + 16
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.warning, 0.14)
        border.color: Theme.alpha(Theme.warning, 0.55)
        border.width: 1

        RowLayout {
            id: portalRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 10
            anchors.rightMargin: 8
            spacing: 8

            Text {
                text: "󰖟"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeLarge
                color: Theme.warning
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: "Sign in to network"
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    color: Theme.foreground
                }

                Text {
                    Layout.fillWidth: true
                    text: "Network requires browser authentication"
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSizeMicro
                    color: Theme.on_surface_variant
                }
            }

            Rectangle {
                implicitWidth: 62
                implicitHeight: 24
                radius: Config.cornerRadius
                color: portalBtnM.containsMouse ? Theme.alpha(Theme.warning, 0.85) : Theme.warning
                Accessible.role: Accessible.Button
                Accessible.name: "Sign in to captive portal"

                Text {
                    anchors.centerIn: parent
                    text: "Sign in"
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSizeMicro
                    font.bold: true
                    color: Theme.on_warning
                }

                MouseArea {
                    id: portalBtnM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: WifiState.openCaptivePortal()
                }
            }
        }
    }

    // ---- WIRED / ETHERNET CONNECTION CARD (always shown when connected, even if Wi-Fi is off) ----
    WifiWiredCard {
        fontSizeMicro: root.fontSizeMicro
        onStatusMessage: (msg, isErr) => root.setStatus(msg, isErr)
    }

    // ---- ACTIVE HOTSPOT CARD (matches connected Wi-Fi / Wired card + live clients & inline settings) ----
    Rectangle {
        id: activeHotspotCard
        Layout.fillWidth: true
        visible: WifiState.hotspotActive
        implicitHeight: hsActiveCol.implicitHeight + 20
        radius: Config.cornerRadius
        color: Theme.surface_variant
        border.color: Theme.alpha(Theme.warning, 0.55)
        border.width: 1

        readonly property bool editConcurrentChoice: WifiState.isConnected && WifiState.hotspotSupportsConcurrent && root.hotspotKeepWifi
        readonly property bool editBandLockedToSta: editConcurrentChoice && WifiState.hotspotSameChannelOnly

        ColumnLayout {
            id: hsActiveCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 7

            // Header row: status dot + glyph + SSID + badge + QR / Settings / Stop
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    implicitWidth: 8
                    implicitHeight: 8
                    radius: Config.cornerRadius
                    color: Theme.warning
                }

                Text {
                    text: "󰀂"
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    color: Theme.warning
                }

                Text {
                    Layout.fillWidth: true
                    text: WifiState.hotspotSsid || WifiState.hotspotName || "Hotspot"
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.bold: true
                    color: Theme.foreground
                }

                Rectangle {
                    implicitWidth: hsBadgeLbl.implicitWidth + 10
                    implicitHeight: 17
                    radius: Math.min(4, Config.cornerRadius)
                    color: Theme.alpha(Theme.warning, 0.22)
                    border.width: 1
                    border.color: Theme.alpha(Theme.warning, 0.6)

                    Text {
                        id: hsBadgeLbl
                        anchors.centerIn: parent
                        text: WifiState.hotspotConcurrent ? "Concurrent" : "Active"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(8, root.fontSizeMicro - 1)
                        font.bold: true
                        color: Theme.warning
                    }
                }

                Rectangle {
                    implicitWidth: 42; implicitHeight: 24; radius: Config.cornerRadius
                    color: (root.qrOpen && root.qrTargetConn === WifiState.hotspotName) ? Theme.primary : (hsQrM.containsMouse ? Theme.surface_variant : Theme.surface)
                    border.width: 1; border.color: (root.qrOpen && root.qrTargetConn === WifiState.hotspotName) ? Theme.primary : Theme.outline_variant
                    Accessible.role: Accessible.Button
                    Accessible.name: "Show hotspot QR code"
                    Text {
                        anchors.centerIn: parent
                        text: "󰐲 QR"
                        font.family: Theme.fontFamily; font.pixelSize: root.fontSizeMicro; font.bold: true
                        color: (root.qrOpen && root.qrTargetConn === WifiState.hotspotName) ? Theme.on_primary : Theme.foreground
                    }
                    MouseArea {
                        id: hsQrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleQr(WifiState.hotspotName)
                    }
                }

                Rectangle {
                    implicitWidth: 26; implicitHeight: 24; radius: Config.cornerRadius
                    color: root.hotspotSettingsOpen ? Theme.warning : (hsGearM.containsMouse ? Theme.surface_variant : Theme.surface)
                    border.width: 1; border.color: root.hotspotSettingsOpen ? Theme.warning : Theme.outline_variant
                    Accessible.role: Accessible.Button
                    Accessible.name: root.hotspotSettingsOpen ? "Close hotspot settings" : "Open hotspot settings"
                    Text {
                        anchors.centerIn: parent
                        text: "󰒓"
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 2
                        color: root.hotspotSettingsOpen ? Theme.on_warning : Theme.foreground
                    }
                    MouseArea {
                        id: hsGearM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root.openHotspotSettings()
                    }
                }

                Rectangle {
                    implicitWidth: WifiState.hotspotBusy ? 62 : 46; implicitHeight: 24; radius: Config.cornerRadius
                    opacity: WifiState.hotspotBusy ? 0.65 : 1.0
                    color: hsMouse.containsMouse ? Theme.error : Theme.surface
                    border.width: 1; border.color: hsMouse.containsMouse ? Theme.error : Theme.outline_variant
                    Accessible.role: Accessible.Button
                    Accessible.name: "Stop Wi-Fi hotspot"
                    Text {
                        anchors.centerIn: parent
                        text: WifiState.hotspotBusy ? "Working…" : "Stop"
                        font.family: Theme.fontFamily; font.pixelSize: root.fontSizeMicro; font.bold: true
                        color: hsMouse.containsMouse ? Theme.on_error : Theme.foreground
                    }
                    MouseArea {
                        id: hsMouse; anchors.fill: parent; enabled: !WifiState.hotspotBusy; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.setStatus("Stopping hotspot…", false);
                            WifiState.stopHotspot();
                        }
                    }
                }
            }

            // Live connection metadata line (clients · gateway IP · channel/band · interface)
            Text {
                Layout.fillWidth: true
                text: {
                    const parts = [];
                    const cnt = WifiState.hotspotClientCount;
                    parts.push(cnt === 0 ? "No clients" : (cnt === 1 ? "1 client" : (cnt + " clients")));
                    if (WifiState.hotspotIp) parts.push(WifiState.hotspotIp);
                    if (WifiState.hotspotActiveChannelInfo) parts.push(WifiState.hotspotActiveChannelInfo);
                    if (WifiState.hotspotDevice) parts.push(WifiState.hotspotDevice);
                    return parts.join("  ·  ");
                }
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: root.fontSizeMicro
                color: Theme.on_surface_variant
            }

            // Upstream link line when sharing active Wi-Fi or Wired Ethernet
            Text {
                visible: text.length > 0
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: {
                    if (WifiState.isConnected && WifiState.wiredConnected)
                        return "Sharing Wired + " + WifiState.ssid;
                    if (WifiState.isConnected && WifiState.hotspotConcurrent)
                        return "Sharing Wi-Fi: " + WifiState.ssid;
                    if (WifiState.wiredConnected)
                        return "Sharing Wired: " + (WifiState.wiredConnection || WifiState.wiredInterface || "Ethernet");
                    return "";
                }
                font.family: Theme.fontFamily
                font.pixelSize: root.fontSizeMicro
                color: Theme.outline
            }

            // Quick password peek & copy row (when settings drawer is closed)
            RowLayout {
                visible: !root.hotspotSettingsOpen && WifiState.hotspotPassword.length > 0
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "󰌾"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.outline
                }

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.hotspotShowPass ? WifiState.hotspotPassword : "••••••••••••"
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSizeMicro
                    font.bold: root.hotspotShowPass
                    color: root.hotspotShowPass ? Theme.foreground : Theme.on_surface_variant
                }

                Rectangle {
                    implicitWidth: 24; implicitHeight: 22; radius: Config.cornerRadius
                    color: hsPeekM.containsMouse ? Theme.surface : "transparent"
                    border.width: 1; border.color: Theme.outline_variant
                    Accessible.role: Accessible.Button
                    Accessible.name: root.hotspotShowPass ? "Hide hotspot password" : "Show hotspot password"
                    Text {
                        anchors.centerIn: parent
                        text: root.hotspotShowPass ? "󰈉" : "󰈈"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }
                    MouseArea {
                        id: hsPeekM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root.hotspotShowPass = !root.hotspotShowPass
                    }
                }

                Rectangle {
                    implicitWidth: 24; implicitHeight: 22; radius: Config.cornerRadius
                    color: hsCopyM.containsMouse ? Theme.warning : Theme.surface
                    border.width: 1; border.color: hsCopyM.containsMouse ? Theme.warning : Theme.outline_variant
                    Accessible.role: Accessible.Button
                    Accessible.name: "Copy hotspot password"
                    Text {
                        anchors.centerIn: parent
                        text: "󰆏"
                        color: hsCopyM.containsMouse ? Theme.on_warning : Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }
                    MouseArea {
                        id: hsCopyM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root.copyWifiPassword(WifiState.hotspotPassword, "Copied hotspot password")
                    }
                }
            }

            // Connected clients list (live associated stations + DHCP IPs)
            ColumnLayout {
                visible: WifiState.hotspotClientCount > 0 && !root.hotspotSettingsOpen
                Layout.fillWidth: true
                spacing: 4

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: Theme.alpha(Theme.outline_variant, 0.55)
                }

                Repeater {
                    model: WifiState.hotspotClients
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: "󰄜"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.warning
                        }

                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: {
                                const h = modelData.host || "";
                                const ip = modelData.ip || "";
                                if (h && ip) return h + " (" + ip + ")";
                                return ip || h || modelData.mac;
                            }
                            font.family: Theme.fontFamily
                            font.pixelSize: root.fontSizeMicro
                            color: Theme.foreground
                        }

                        Text {
                            visible: (modelData.signal || "").length > 0
                            text: modelData.signal + " dBm"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(8, root.fontSizeMicro - 1)
                            color: Theme.outline
                        }
                    }
                }
            }

            // Collapsible Active Hotspot Settings Drawer
            ColumnLayout {
                visible: root.hotspotSettingsOpen
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: Theme.alpha(Theme.warning, 0.35)
                }

                Text {
                    Layout.fillWidth: true
                    text: "Hotspot Settings"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    color: Theme.warning
                }

                // Concurrent virtual AP toggle when upstream Wi-Fi is connected
                Rectangle {
                    visible: WifiState.isConnected && WifiState.hotspotSupportsConcurrent
                    Layout.fillWidth: true
                    implicitHeight: hsEditConcRow.implicitHeight + 12
                    radius: Config.cornerRadius
                    color: root.hotspotKeepWifi ? Theme.alpha(Theme.primary, 0.10) : Theme.surface
                    border.width: 1
                    border.color: root.hotspotKeepWifi ? Theme.alpha(Theme.primary, 0.45) : Theme.outline_variant

                    RowLayout {
                        id: hsEditConcRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: "Keep Wi-Fi connected (virtual AP)"
                                wrapMode: Text.WordWrap
                                font.family: Theme.fontFamily
                                font.pixelSize: root.fontSizeMicro
                                font.bold: true
                                color: Theme.foreground
                            }

                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: root.hotspotKeepWifi
                                    ? ("Shares " + WifiState.ssid + " via ap0")
                                    : ("Disconnects " + WifiState.ssid + " (exclusive AP)")
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.max(8, root.fontSizeMicro - 1)
                                color: Theme.on_surface_variant
                            }
                        }

                        ToggleSwitch {
                            checked: root.hotspotKeepWifi
                            Accessible.role: Accessible.CheckBox
                            Accessible.name: "Keep Wi-Fi connected while hotspot runs"
                            onToggled: root.hotspotKeepWifi = !root.hotspotKeepWifi
                        }
                    }
                }

                // SSID input
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: Config.cornerRadius
                    color: Theme.surface
                    border.width: 1
                    border.color: hsEditSsidField.activeFocus ? Theme.warning : Theme.outline_variant

                    TextInput {
                        id: hsEditSsidField
                        anchors.fill: parent
                        anchors.leftMargin: 8; anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true; selectByMouse: true
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                        color: Theme.foreground
                        selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                        Accessible.role: Accessible.EditableText
                        Accessible.name: "Edit hotspot SSID"
                        onAccepted: hsEditPwField.forceActiveFocus()
                        Keys.onEscapePressed: root.hotspotSettingsOpen = false
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left; anchors.leftMargin: 8
                        visible: hsEditSsidField.text.length === 0
                        text: "Hotspot name (SSID)"
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                        color: Theme.outline
                    }
                }

                // Password input with eye toggle + copy
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 30
                        radius: Config.cornerRadius
                        color: Theme.surface
                        border.width: 1
                        border.color: hsEditPwField.activeFocus ? Theme.warning : Theme.outline_variant

                        TextInput {
                            id: hsEditPwField
                            anchors.fill: parent
                            anchors.leftMargin: 8; anchors.rightMargin: 8
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true; selectByMouse: true
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                            color: Theme.foreground
                            selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                            echoMode: hsEditEyeBtn.active ? TextInput.Normal : TextInput.Password
                            Accessible.role: Accessible.EditableText
                            Accessible.name: "Edit hotspot password"
                            onAccepted: root.submitHotspotSettings()
                            Keys.onEscapePressed: root.hotspotSettingsOpen = false
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left; anchors.leftMargin: 8
                            visible: hsEditPwField.text.length === 0
                            text: "Password (8+ chars, blank to regenerate)"
                            font.family: Theme.fontFamily; font.pixelSize: root.fontSizeMicro
                            color: Theme.outline
                        }
                    }

                    IconButton {
                        id: hsEditEyeBtn
                        implicitWidth: 30; implicitHeight: 30
                        glyph: active ? "󰈉" : "󰈈"
                        Accessible.role: Accessible.Button
                        Accessible.name: active ? "Hide password" : "Show password"
                        onClicked: active = !active
                    }
                }

                // Band selector (Auto / 2.4 GHz / 5 GHz)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    opacity: activeHotspotCard.editBandLockedToSta ? 0.5 : 1.0

                    Repeater {
                        model: [
                            { id: "",   label: "Auto Band" },
                            { id: "bg", label: "2.4 GHz" },
                            { id: "a",  label: "5 GHz" }
                        ]
                        delegate: Rectangle {
                            id: editBandChip
                            required property var modelData
                            readonly property bool locked: activeHotspotCard.editBandLockedToSta
                            readonly property bool sel: locked
                                ? (modelData.id === (WifiState.hotspotBand || WifiState.hotspotStaBand))
                                : (root.hotspotBand === modelData.id)
                            Layout.fillWidth: true
                            implicitHeight: 24
                            radius: Config.cornerRadius
                            color: sel ? Theme.warning : (ebdM.containsMouse && !locked ? Theme.surface : "transparent")
                            border.width: 1
                            border.color: sel ? Theme.warning : Theme.outline_variant
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: "Hotspot band " + modelData.label

                            Text {
                                anchors.centerIn: parent
                                text: editBandChip.modelData.label
                                font.family: Theme.fontFamily; font.pixelSize: root.fontSizeMicro; font.bold: editBandChip.sel
                                color: editBandChip.sel ? Theme.on_warning : Theme.foreground
                            }
                            MouseArea {
                                id: ebdM
                                anchors.fill: parent
                                enabled: !editBandChip.locked
                                hoverEnabled: !editBandChip.locked
                                cursorShape: editBandChip.locked ? Qt.ArrowCursor : Qt.PointingHandCursor
                                onClicked: root.hotspotBand = editBandChip.modelData.id
                            }
                        }
                    }
                }

                Text {
                    visible: activeHotspotCard.editBandLockedToSta
                    Layout.fillWidth: true
                    text: "Band follows upstream Wi-Fi (" + (WifiState.hotspotActiveChannelInfo || WifiState.hotspotChannelInfo || "same-channel") + ")"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(8, root.fontSizeMicro - 1)
                    color: Theme.outline
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Item { Layout.fillWidth: true }

                    Rectangle {
                        implicitWidth: 64; implicitHeight: 26; radius: Config.cornerRadius
                        color: hsEditCanM.containsMouse ? Theme.surface : "transparent"
                        border.width: 1; border.color: Theme.outline_variant
                        Accessible.role: Accessible.Button
                        Accessible.name: "Cancel hotspot settings"
                        Text { anchors.centerIn: parent; text: "Cancel"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
                        MouseArea { id: hsEditCanM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.hotspotSettingsOpen = false }
                    }

                    Rectangle {
                        id: applyHsBtn
                        readonly property bool validPw: hsEditPwField.text.length === 0 || hsEditPwField.text.length >= 8
                        readonly property bool canApply: !WifiState.hotspotBusy && hsEditSsidField.text.trim().length > 0 && validPw
                        implicitWidth: 112; implicitHeight: 26; radius: Config.cornerRadius
                        opacity: canApply ? 1.0 : 0.5
                        color: Theme.warning
                        Accessible.role: Accessible.Button
                        Accessible.name: "Apply hotspot settings and restart"
                        Text {
                            anchors.centerIn: parent
                            text: WifiState.hotspotBusy ? "Applying…" : "Apply & Restart"
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.on_warning
                        }
                        MouseArea { anchors.fill: parent; enabled: applyHsBtn.canApply; cursorShape: Qt.PointingHandCursor; onClicked: root.submitHotspotSettings() }
                    }
                }
            }
        }
    }

    // ---- VPN / WIREGUARD / TAILSCALE SECTION ----
    WifiVpnSection {}

    EmptyState {
        visible: !WifiState.wifiOn && !WifiState.wiredConnected
        glyph: "󰖪"
        title: "Wi-Fi is turned off"
        subtitle: "Turn it on to see nearby networks"
    }

    // Compact notice when wired is active and Wi-Fi radio is off
    Text {
        visible: !WifiState.wifiOn && WifiState.wiredConnected
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        text: "Wi-Fi is turned off — using wired connection"
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.on_surface_variant
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: WifiState.wifiOn
        spacing: 10

        // Connected Wi-Fi network card
        Rectangle {
            Layout.fillWidth: true
            visible: WifiState.connectedNetwork !== null
            implicitHeight: connCol.implicitHeight + 20
            radius: Config.cornerRadius
            color: Theme.surface_variant
            border.color: Theme.alpha(Theme.primary, 0.4)
            border.width: 1

            ColumnLayout {
                id: connCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        implicitWidth: 8
                        implicitHeight: 8
                        radius: Config.cornerRadius
                        color: Theme.primary
                    }

                    Text {
                        Layout.fillWidth: true
                        text: WifiState.ssid
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        font.bold: true
                        color: Theme.foreground
                    }

                    Rectangle {
                        implicitWidth: 46
                        implicitHeight: 24
                        radius: Config.cornerRadius
                        color: (root.qrOpen && root.qrTargetConn === "") ? Theme.primary : (qrBtnM.containsMouse ? Theme.surface_variant : Theme.surface)
                        border.color: (root.qrOpen && root.qrTargetConn === "") ? Theme.primary : Theme.outline_variant
                        border.width: 1
                        Accessible.role: Accessible.Button
                        Accessible.name: "Show Wi-Fi QR code"

                        Text {
                            anchors.centerIn: parent
                            text: "󰐲 QR"
                            font.family: Theme.fontFamily
                            font.pixelSize: root.fontSizeMicro
                            font.bold: true
                            color: (root.qrOpen && root.qrTargetConn === "") ? Theme.on_primary : Theme.foreground
                        }

                        MouseArea {
                            id: qrBtnM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleQr("")
                        }
                    }

                    Rectangle {
                        implicitWidth: 78
                        implicitHeight: 24
                        radius: Config.cornerRadius
                        color: disMouse.containsMouse ? Theme.error : Theme.surface
                        border.color: disMouse.containsMouse ? Theme.error : Theme.outline_variant
                        border.width: 1
                        Accessible.role: Accessible.Button
                        Accessible.name: "Disconnect Wi-Fi"

                        Text {
                            anchors.centerIn: parent
                            text: "Disconnect"
                            font.family: Theme.fontFamily
                            font.pixelSize: root.fontSizeMicro
                            font.bold: true
                            color: disMouse.containsMouse ? Theme.on_error : Theme.foreground
                        }

                        MouseArea {
                            id: disMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (WifiState.connectedNetwork) {
                                    const name = WifiState.connectedNetwork.name;
                                    WifiState.connectedNetwork.disconnect();
                                    root.setStatus("Disconnected from " + name, false);
                                }
                            }
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: {
                        const parts = ["Signal " + Math.round(WifiState.signalStrength * 100) + "%"];
                        if (WifiState.wifiIp) parts.push(WifiState.wifiIp);
                        if (WifiState.wifiDev) parts.push(WifiState.wifiDev.name);
                        return parts.join("  ·  ");
                    }
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSizeMicro
                    color: Theme.on_surface_variant
                }
            }
        }

        // Inline password / 802.1X enterprise auth prompt
        Rectangle {
            Layout.fillWidth: true
            visible: root.promptNet !== null
            implicitHeight: pwdCol.implicitHeight + 20
            radius: Config.cornerRadius
            color: Theme.surface_variant
            border.color: Theme.primary
            border.width: 1

            ColumnLayout {
                id: pwdCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: (root.promptIsEnterprise ? "Enterprise login for " : "Password for ")
                          + (root.promptNet ? root.promptNet.name : "")
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    color: Theme.foreground
                }

                // EAP method selector for WPA2/3-Enterprise (802.1X)
                RowLayout {
                    visible: root.promptIsEnterprise
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: [
                            { id: "peap", label: "PEAP" },
                            { id: "ttls", label: "TTLS" },
                            { id: "pwd",  label: "PWD" }
                        ]
                        delegate: Rectangle {
                            id: entEapChip
                            required property var modelData
                            readonly property bool sel: root.enterpriseEap === modelData.id
                            Layout.fillWidth: true
                            implicitHeight: 24
                            radius: Config.cornerRadius
                            color: sel ? Theme.primary : (entEapM.containsMouse ? Theme.surface : "transparent")
                            border.width: 1
                            border.color: sel ? Theme.primary : Theme.outline_variant
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: "EAP method " + modelData.label

                            Text {
                                anchors.centerIn: parent
                                text: entEapChip.modelData.label
                                font.family: Theme.fontFamily
                                font.pixelSize: root.fontSizeMicro
                                font.bold: entEapChip.sel
                                color: entEapChip.sel ? Theme.on_primary : Theme.foreground
                            }
                            MouseArea {
                                id: entEapM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.enterpriseEap = entEapChip.modelData.id
                            }
                        }
                    }
                }

                // Identity (username) input for WPA2/3-Enterprise (802.1X)
                Rectangle {
                    visible: root.promptIsEnterprise
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: Config.cornerRadius
                    color: Theme.surface
                    border.color: identField.activeFocus ? Theme.primary : Theme.outline_variant
                    border.width: 1

                    TextInput {
                        id: identField
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        selectByMouse: true
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall + 1
                        color: Theme.foreground
                        selectionColor: Theme.primary
                        selectedTextColor: Theme.on_primary
                        Accessible.role: Accessible.EditableText
                        Accessible.name: "Enterprise identity username"
                        onAccepted: (root.enterpriseEap !== "pwd" ? anonIdentField : pwField).forceActiveFocus()
                        Keys.onTabPressed: (ev) => { (root.enterpriseEap !== "pwd" ? anonIdentField : pwField).forceActiveFocus(); ev.accepted = true; }
                        Keys.onEscapePressed: root.cancelPrompt()
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        visible: identField.text.length === 0
                        text: "Identity (username)"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall + 1
                        color: Theme.outline
                    }
                }

                // Optional Anonymous Identity input for PEAP / TTLS
                Rectangle {
                    visible: root.promptIsEnterprise && root.enterpriseEap !== "pwd"
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: Config.cornerRadius
                    color: Theme.surface
                    border.color: anonIdentField.activeFocus ? Theme.primary : Theme.outline_variant
                    border.width: 1

                    TextInput {
                        id: anonIdentField
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        selectByMouse: true
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall + 1
                        color: Theme.foreground
                        selectionColor: Theme.primary
                        selectedTextColor: Theme.on_primary
                        Accessible.role: Accessible.EditableText
                        Accessible.name: "Anonymous identity optional"
                        onAccepted: pwField.forceActiveFocus()
                        Keys.onTabPressed: (ev) => { pwField.forceActiveFocus(); ev.accepted = true; }
                        Keys.onEscapePressed: root.cancelPrompt()
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        visible: anonIdentField.text.length === 0
                        text: "Anonymous identity (optional)"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.outline
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 30
                        radius: Config.cornerRadius
                        color: Theme.surface
                        border.color: pwField.activeFocus ? Theme.primary : Theme.outline_variant
                        border.width: 1

                        TextInput {
                            id: pwField
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            selectByMouse: true
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall + 1
                            color: Theme.foreground
                            selectionColor: Theme.primary
                            selectedTextColor: Theme.on_primary
                            echoMode: eyeBtn.active ? TextInput.Normal : TextInput.Password
                            Accessible.role: Accessible.EditableText
                            Accessible.name: "Wi-Fi password"
                            onAccepted: root.submitPassword()
                            Keys.onEscapePressed: root.cancelPrompt()
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            visible: pwField.text.length === 0
                            text: "Enter password"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall + 1
                            color: Theme.outline
                        }
                    }

                    IconButton {
                        id: eyeBtn
                        implicitWidth: 30
                        implicitHeight: 30
                        glyph: active ? "󰈉" : "󰈈"
                        Accessible.role: Accessible.Button
                        Accessible.name: active ? "Hide password" : "Show password"
                        onClicked: active = !active
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        implicitWidth: 64
                        implicitHeight: 26
                        radius: Config.cornerRadius
                        color: cancelMouse.containsMouse ? Theme.surface : "transparent"
                        border.color: Theme.outline_variant
                        border.width: 1
                        Accessible.role: Accessible.Button
                        Accessible.name: "Cancel authentication"

                        Text {
                            anchors.centerIn: parent
                            text: "Cancel"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.foreground
                        }

                        MouseArea {
                            id: cancelMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.cancelPrompt()
                        }
                    }

                    Rectangle {
                        id: connectBtn
                        readonly property bool canSubmit: root.promptIsEnterprise
                            ? (identField.text.trim().length > 0 && pwField.text.length > 0)
                            : (pwField.text.length > 0)
                        implicitWidth: 78
                        implicitHeight: 26
                        radius: Config.cornerRadius
                        opacity: canSubmit ? 1.0 : 0.5
                        color: Theme.primary
                        Accessible.role: Accessible.Button
                        Accessible.name: "Connect to Wi-Fi network"

                        Text {
                            anchors.centerIn: parent
                            text: "Connect"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                            color: Theme.on_primary
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: connectBtn.canSubmit
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.submitPassword()
                        }
                    }
                }
            }
        }

        // Quick Wi-Fi Tools: Join Hidden Network & Start Hotspot toggles
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 28
                radius: Config.cornerRadius
                color: root.hiddenOpen ? Theme.alpha(Theme.primary, 0.18)
                     : (hidBtnM.containsMouse ? Theme.surface_variant : Theme.surface)
                border.width: 1
                border.color: root.hiddenOpen ? Theme.primary : Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: "Join hidden Wi-Fi network"

                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    Text {
                        text: "󰤫"
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                        color: root.hiddenOpen ? Theme.primary : Theme.on_surface_variant
                    }
                    Text {
                        text: "Hidden Network"
                        font.family: Theme.fontFamily; font.pixelSize: root.fontSizeMicro; font.bold: root.hiddenOpen
                        color: root.hiddenOpen ? Theme.primary : Theme.foreground
                    }
                }

                MouseArea {
                    id: hidBtnM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.hiddenOpen = !root.hiddenOpen;
                        if (root.hiddenOpen) {
                            root.cancelPrompt();
                            root.cancelHotspotForm();
                            Qt.callLater(() => hiddenSsidField.forceActiveFocus());
                        }
                    }
                }
            }

            Rectangle {
                visible: !WifiState.hotspotActive
                Layout.fillWidth: true
                implicitHeight: 28
                radius: Config.cornerRadius
                color: root.hotspotOpen ? Theme.alpha(Theme.warning, 0.18)
                     : (hsBtnM.containsMouse ? Theme.surface_variant : Theme.surface)
                border.width: 1
                border.color: root.hotspotOpen ? Theme.warning : Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: "Create Wi-Fi hotspot"

                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    Text {
                        text: "󰀂"
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                        color: root.hotspotOpen ? Theme.warning : Theme.on_surface_variant
                    }
                    Text {
                        text: "Start Hotspot"
                        font.family: Theme.fontFamily; font.pixelSize: root.fontSizeMicro; font.bold: root.hotspotOpen
                        color: root.hotspotOpen ? Theme.warning : Theme.foreground
                    }
                }

                MouseArea {
                    id: hsBtnM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.hotspotOpen = !root.hotspotOpen;
                        if (root.hotspotOpen) {
                            root.cancelPrompt();
                            root.cancelHiddenForm();
                            if (hsSsidField.text.trim().length === 0) hsSsidField.text = "Quickshell-AP";
                            Qt.callLater(() => hsPwField.forceActiveFocus());
                        }
                    }
                }
            }
        }

        // Collapsible Join Hidden Network form
        Rectangle {
            visible: root.hiddenOpen
            Layout.fillWidth: true
            implicitHeight: hidCol.implicitHeight + 20
            radius: Config.cornerRadius
            color: Theme.surface_variant
            border.width: 1
            border.color: Theme.alpha(Theme.primary, 0.65)

            ColumnLayout {
                id: hidCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "Join Hidden Wi-Fi Network"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    color: Theme.foreground
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: Config.cornerRadius
                    color: Theme.surface
                    border.width: 1
                    border.color: hiddenSsidField.activeFocus ? Theme.primary : Theme.outline_variant

                    TextInput {
                        id: hiddenSsidField
                        anchors.fill: parent
                        anchors.leftMargin: 8; anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true; selectByMouse: true
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                        color: Theme.foreground
                        selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                        Accessible.role: Accessible.EditableText
                        Accessible.name: "Hidden network SSID"
                        onAccepted: {
                            if (root.hiddenSecurity === "open") root.submitHidden();
                            else if (root.hiddenSecurity === "wpa-eap") hiddenIdentField.forceActiveFocus();
                            else hiddenPwField.forceActiveFocus();
                        }
                        Keys.onEscapePressed: root.cancelHiddenForm()
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left; anchors.leftMargin: 8
                        visible: hiddenSsidField.text.length === 0
                        text: "Network SSID"
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                        color: Theme.outline
                    }
                }

                // Security type selector
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: [
                            { id: "wpa-psk", label: "WPA2/3" },
                            { id: "open",    label: "Open" },
                            { id: "wpa-eap", label: "Enterprise" }
                        ]
                        delegate: Rectangle {
                            id: secChip
                            required property var modelData
                            readonly property bool sel: root.hiddenSecurity === modelData.id
                            Layout.fillWidth: true
                            implicitHeight: 24
                            radius: Config.cornerRadius
                            color: sel ? Theme.primary : (scM.containsMouse ? Theme.surface : "transparent")
                            border.width: 1
                            border.color: sel ? Theme.primary : Theme.outline_variant
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: "Hidden network security " + modelData.label

                            Text {
                                anchors.centerIn: parent
                                text: secChip.modelData.label
                                font.family: Theme.fontFamily; font.pixelSize: root.fontSizeMicro; font.bold: secChip.sel
                                color: secChip.sel ? Theme.on_primary : Theme.foreground
                            }
                            MouseArea {
                                id: scM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.hiddenSecurity = secChip.modelData.id
                            }
                        }
                    }
                }

                // EAP method selector for Hidden Enterprise networks
                RowLayout {
                    visible: root.hiddenSecurity === "wpa-eap"
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: [
                            { id: "peap", label: "PEAP" },
                            { id: "ttls", label: "TTLS" },
                            { id: "pwd",  label: "PWD" }
                        ]
                        delegate: Rectangle {
                            id: hidEapChip
                            required property var modelData
                            readonly property bool sel: root.hiddenEap === modelData.id
                            Layout.fillWidth: true
                            implicitHeight: 24
                            radius: Config.cornerRadius
                            color: sel ? Theme.primary : (hidEapM.containsMouse ? Theme.surface : "transparent")
                            border.width: 1
                            border.color: sel ? Theme.primary : Theme.outline_variant
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: "Hidden Enterprise EAP method " + modelData.label

                            Text {
                                anchors.centerIn: parent
                                text: hidEapChip.modelData.label
                                font.family: Theme.fontFamily; font.pixelSize: root.fontSizeMicro; font.bold: hidEapChip.sel
                                color: hidEapChip.sel ? Theme.on_primary : Theme.foreground
                            }
                            MouseArea {
                                id: hidEapM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.hiddenEap = hidEapChip.modelData.id
                            }
                        }
                    }
                }

                // Enterprise Identity
                Rectangle {
                    visible: root.hiddenSecurity === "wpa-eap"
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: Config.cornerRadius
                    color: Theme.surface
                    border.width: 1
                    border.color: hiddenIdentField.activeFocus ? Theme.primary : Theme.outline_variant

                    TextInput {
                        id: hiddenIdentField
                        anchors.fill: parent
                        anchors.leftMargin: 8; anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true; selectByMouse: true
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                        color: Theme.foreground
                        selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                        Accessible.role: Accessible.EditableText
                        Accessible.name: "Hidden Enterprise identity username"
                        onAccepted: (root.hiddenEap !== "pwd" ? hiddenAnonIdentField : hiddenPwField).forceActiveFocus()
                        Keys.onTabPressed: (ev) => { (root.hiddenEap !== "pwd" ? hiddenAnonIdentField : hiddenPwField).forceActiveFocus(); ev.accepted = true; }
                        Keys.onEscapePressed: root.cancelHiddenForm()
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left; anchors.leftMargin: 8
                        visible: hiddenIdentField.text.length === 0
                        text: "Identity (username)"
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                        color: Theme.outline
                    }
                }

                // Optional Anonymous Identity for Hidden Enterprise PEAP/TTLS
                Rectangle {
                    visible: root.hiddenSecurity === "wpa-eap" && root.hiddenEap !== "pwd"
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: Config.cornerRadius
                    color: Theme.surface
                    border.width: 1
                    border.color: hiddenAnonIdentField.activeFocus ? Theme.primary : Theme.outline_variant

                    TextInput {
                        id: hiddenAnonIdentField
                        anchors.fill: parent
                        anchors.leftMargin: 8; anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true; selectByMouse: true
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                        color: Theme.foreground
                        selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                        Accessible.role: Accessible.EditableText
                        Accessible.name: "Hidden Enterprise anonymous identity optional"
                        onAccepted: hiddenPwField.forceActiveFocus()
                        Keys.onTabPressed: (ev) => { hiddenPwField.forceActiveFocus(); ev.accepted = true; }
                        Keys.onEscapePressed: root.cancelHiddenForm()
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left; anchors.leftMargin: 8
                        visible: hiddenAnonIdentField.text.length === 0
                        text: "Anonymous identity (optional)"
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                        color: Theme.outline
                    }
                }

                // Password field (for wpa-psk and wpa-eap)
                RowLayout {
                    visible: root.hiddenSecurity !== "open"
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 30
                        radius: Config.cornerRadius
                        color: Theme.surface
                        border.width: 1
                        border.color: hiddenPwField.activeFocus ? Theme.primary : Theme.outline_variant

                        TextInput {
                            id: hiddenPwField
                            anchors.fill: parent
                            anchors.leftMargin: 8; anchors.rightMargin: 8
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true; selectByMouse: true
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                            color: Theme.foreground
                            selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                            echoMode: hidEyeBtn.active ? TextInput.Normal : TextInput.Password
                            Accessible.role: Accessible.EditableText
                            Accessible.name: "Hidden network password"
                            onAccepted: root.submitHidden()
                            Keys.onEscapePressed: root.cancelHiddenForm()
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left; anchors.leftMargin: 8
                            visible: hiddenPwField.text.length === 0
                            text: "Password"
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                            color: Theme.outline
                        }
                    }

                    IconButton {
                        id: hidEyeBtn
                        implicitWidth: 30; implicitHeight: 30
                        glyph: active ? "󰈉" : "󰈈"
                        Accessible.role: Accessible.Button
                        Accessible.name: active ? "Hide password" : "Show password"
                        onClicked: active = !active
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Item { Layout.fillWidth: true }

                    Rectangle {
                        implicitWidth: 64; implicitHeight: 26; radius: Config.cornerRadius
                        color: hcM.containsMouse ? Theme.surface : "transparent"
                        border.width: 1; border.color: Theme.outline_variant
                        Accessible.role: Accessible.Button
                        Accessible.name: "Cancel hidden network"
                        Text { anchors.centerIn: parent; text: "Cancel"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
                        MouseArea { id: hcM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.cancelHiddenForm() }
                    }

                    Rectangle {
                        id: joinHiddenBtn
                        readonly property bool canJoin: hiddenSsidField.text.trim().length > 0
                            && (root.hiddenSecurity === "open"
                                || (root.hiddenSecurity === "wpa-psk" && hiddenPwField.text.length > 0)
                                || (root.hiddenSecurity === "wpa-eap" && hiddenIdentField.text.trim().length > 0 && hiddenPwField.text.length > 0))
                        implicitWidth: 74; implicitHeight: 26; radius: Config.cornerRadius
                        opacity: canJoin ? 1.0 : 0.5
                        color: Theme.primary
                        Accessible.role: Accessible.Button
                        Accessible.name: "Join hidden network"
                        Text { anchors.centerIn: parent; text: "Join"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.on_primary }
                        MouseArea { anchors.fill: parent; enabled: joinHiddenBtn.canJoin; cursorShape: Qt.PointingHandCursor; onClicked: root.submitHidden() }
                    }
                }
            }
        }

        // Collapsible Start Wi-Fi Hotspot form (supports exclusive, Ethernet-sharing & concurrent AP+STA)
        Rectangle {
            id: hsFormCard
            visible: root.hotspotOpen && !WifiState.hotspotActive
            Layout.fillWidth: true
            implicitHeight: hsFormCol.implicitHeight + 20
            radius: Config.cornerRadius
            color: Theme.surface_variant
            border.width: 1
            border.color: Theme.alpha(Theme.warning, 0.65)

            readonly property bool concurrentActiveChoice: WifiState.isConnected && WifiState.hotspotSupportsConcurrent && root.hotspotKeepWifi
            readonly property bool bandLockedToSta: concurrentActiveChoice && WifiState.hotspotSameChannelOnly

            ColumnLayout {
                id: hsFormCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "Create Wi-Fi Hotspot"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    color: Theme.foreground
                }

                // Wired Ethernet sharing callout when on Ethernet without Wi-Fi STA
                Rectangle {
                    visible: WifiState.wiredConnected && !WifiState.isConnected
                    Layout.fillWidth: true
                    implicitHeight: wiredShareRow.implicitHeight + 12
                    radius: Config.cornerRadius
                    color: Theme.alpha(Theme.success, 0.12)
                    border.width: 1
                    border.color: Theme.alpha(Theme.success, 0.45)

                    RowLayout {
                        id: wiredShareRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6

                        Text {
                            text: "󰈀"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                            color: Theme.success
                        }

                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: "Share wired connection via Wi-Fi hotspot"
                            font.family: Theme.fontFamily
                            font.pixelSize: root.fontSizeMicro
                            color: Theme.foreground
                        }
                    }
                }

                // Concurrent virtual AP toggle when already connected to Wi-Fi and hardware supports AP+STA
                Rectangle {
                    visible: WifiState.isConnected && WifiState.hotspotSupportsConcurrent
                    Layout.fillWidth: true
                    implicitHeight: concRow.implicitHeight + 14
                    radius: Config.cornerRadius
                    color: root.hotspotKeepWifi ? Theme.alpha(Theme.primary, 0.10) : Theme.surface
                    border.width: 1
                    border.color: root.hotspotKeepWifi ? Theme.alpha(Theme.primary, 0.45) : Theme.outline_variant

                    RowLayout {
                        id: concRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                Layout.fillWidth: true
                                text: "Keep current Wi-Fi connected (virtual AP)"
                                wrapMode: Text.WordWrap
                                font.family: Theme.fontFamily
                                font.pixelSize: root.fontSizeMicro
                                font.bold: true
                                color: Theme.foreground
                            }

                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: {
                                    if (!root.hotspotKeepWifi) return "Disconnects " + WifiState.ssid + " while hotspot runs";
                                    const ch = WifiState.hotspotChannelInfo.length > 0
                                        ? (" · matches " + WifiState.hotspotChannelInfo)
                                        : " · matches current Wi-Fi channel";
                                    return "Shares " + WifiState.ssid + " via ap0" + ch;
                                }
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.max(8, root.fontSizeMicro - 1)
                                color: Theme.on_surface_variant
                            }
                        }

                        ToggleSwitch {
                            checked: root.hotspotKeepWifi
                            Accessible.role: Accessible.CheckBox
                            Accessible.name: "Keep current Wi-Fi connected using virtual AP"
                            onToggled: root.hotspotKeepWifi = !root.hotspotKeepWifi
                        }
                    }
                }

                // Exclusive hotspot notice when connected to Wi-Fi on an adapter that cannot run NM concurrent AP+STA
                Rectangle {
                    visible: WifiState.isConnected && !WifiState.hotspotSupportsConcurrent
                    Layout.fillWidth: true
                    implicitHeight: exclRow.implicitHeight + 12
                    radius: Config.cornerRadius
                    color: Theme.alpha(Theme.warning, 0.10)
                    border.width: 1
                    border.color: Theme.alpha(Theme.warning, 0.35)

                    RowLayout {
                        id: exclRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6

                        Text {
                            text: "󰋼"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                            color: Theme.warning
                        }

                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: "Hotspot will temporarily disconnect " + WifiState.ssid + " (adapter uses exclusive AP mode)."
                            font.family: Theme.fontFamily
                            font.pixelSize: root.fontSizeMicro
                            color: Theme.on_surface_variant
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: Config.cornerRadius
                    color: Theme.surface
                    border.width: 1
                    border.color: hsSsidField.activeFocus ? Theme.warning : Theme.outline_variant

                    TextInput {
                        id: hsSsidField
                        anchors.fill: parent
                        anchors.leftMargin: 8; anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true; selectByMouse: true
                        text: "Quickshell-AP"
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                        color: Theme.foreground
                        selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                        Accessible.role: Accessible.EditableText
                        Accessible.name: "Hotspot name SSID"
                        onAccepted: hsPwField.forceActiveFocus()
                        Keys.onEscapePressed: root.cancelHotspotForm()
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left; anchors.leftMargin: 8
                        visible: hsSsidField.text.length === 0
                        text: "Hotspot name (SSID)"
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                        color: Theme.outline
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 30
                        radius: Config.cornerRadius
                        color: Theme.surface
                        border.width: 1
                        border.color: hsPwField.activeFocus ? Theme.warning : Theme.outline_variant

                        TextInput {
                            id: hsPwField
                            anchors.fill: parent
                            anchors.leftMargin: 8; anchors.rightMargin: 8
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true; selectByMouse: true
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                            color: Theme.foreground
                            selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                            echoMode: hsEyeBtn.active ? TextInput.Normal : TextInput.Password
                            Accessible.role: Accessible.EditableText
                            Accessible.name: "Hotspot password"
                            onAccepted: root.submitHotspot()
                            Keys.onEscapePressed: root.cancelHotspotForm()
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left; anchors.leftMargin: 8
                            visible: hsPwField.text.length === 0
                            text: "Password (8+ chars, or blank for auto)"
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                            color: Theme.outline
                        }
                    }

                    IconButton {
                        id: hsEyeBtn
                        implicitWidth: 30; implicitHeight: 30
                        glyph: active ? "󰈉" : "󰈈"
                        Accessible.role: Accessible.Button
                        Accessible.name: active ? "Hide hotspot password" : "Show hotspot password"
                        onClicked: active = !active
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    opacity: hsFormCard.bandLockedToSta ? 0.5 : 1.0

                    Repeater {
                        model: [
                            { id: "",   label: "Auto Band" },
                            { id: "bg", label: "2.4 GHz" },
                            { id: "a",  label: "5 GHz" }
                        ]
                        delegate: Rectangle {
                            id: bandChip
                            required property var modelData
                            readonly property bool locked: hsFormCard.bandLockedToSta
                            readonly property bool sel: locked
                                ? (modelData.id === WifiState.hotspotStaBand)
                                : (root.hotspotBand === modelData.id)
                            Layout.fillWidth: true
                            implicitHeight: 24
                            radius: Config.cornerRadius
                            color: sel ? Theme.warning : (bdM.containsMouse && !locked ? Theme.surface : "transparent")
                            border.width: 1
                            border.color: sel ? Theme.warning : Theme.outline_variant
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: "Hotspot band " + modelData.label

                            Text {
                                anchors.centerIn: parent
                                text: bandChip.modelData.label
                                font.family: Theme.fontFamily; font.pixelSize: root.fontSizeMicro; font.bold: bandChip.sel
                                color: bandChip.sel ? Theme.on_warning : Theme.foreground
                            }
                            MouseArea {
                                id: bdM
                                anchors.fill: parent
                                enabled: !bandChip.locked
                                hoverEnabled: !bandChip.locked
                                cursorShape: bandChip.locked ? Qt.ArrowCursor : Qt.PointingHandCursor
                                onClicked: root.hotspotBand = bandChip.modelData.id
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Item { Layout.fillWidth: true }

                    Rectangle {
                        implicitWidth: 64; implicitHeight: 26; radius: Config.cornerRadius
                        color: hsCanM.containsMouse ? Theme.surface : "transparent"
                        border.width: 1; border.color: Theme.outline_variant
                        Accessible.role: Accessible.Button
                        Accessible.name: "Cancel hotspot"
                        Text { anchors.centerIn: parent; text: "Cancel"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
                        MouseArea { id: hsCanM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.cancelHotspotForm() }
                    }

                    Rectangle {
                        id: startApBtn
                        readonly property bool validPw: hsPwField.text.length === 0 || hsPwField.text.length >= 8
                        readonly property bool canStart: hsSsidField.text.trim().length > 0 && validPw
                        implicitWidth: 82; implicitHeight: 26; radius: Config.cornerRadius
                        opacity: canStart ? 1.0 : 0.5
                        color: Theme.warning
                        Accessible.role: Accessible.Button
                        Accessible.name: "Start hotspot access point"
                        Text { anchors.centerIn: parent; text: "Start AP"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.on_warning }
                        MouseArea { anchors.fill: parent; enabled: startApBtn.canStart; cursorShape: Qt.PointingHandCursor; onClicked: root.submitHotspot() }
                    }
                }
            }
        }

        // Inline Wi-Fi QR Code Share Card (smooth symmetric open/close collapse with fixed body height)
        Item {
            id: qrSlot
            readonly property real reveal: root.qrReveal
            visible: reveal > 0.002
            Layout.fillWidth: true
            Layout.topMargin: -10 * (1.0 - reveal)
            Layout.preferredHeight: qrCard.implicitHeight * reveal
            Layout.maximumHeight: qrCard.implicitHeight * reveal
            clip: true

            Rectangle {
                id: qrCard
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                implicitHeight: qrCol.implicitHeight + 20
                height: implicitHeight
                opacity: Math.min(1.0, Math.max(0.0, qrSlot.reveal))
                radius: Config.cornerRadius
                color: Theme.surface_variant
                border.width: 1
                border.color: Theme.alpha(Theme.primary, 0.55)

                ColumnLayout {
                    id: qrCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: {
                                if (root.qrLoading) return "Generating QR code…";
                                const isHs = WifiState.hotspotActive && root.qrTargetConn.length > 0 && root.qrTargetConn === WifiState.hotspotName;
                                return (isHs ? "Share Hotspot · " : "Share Wi-Fi · ") + (root.qrSsid || (isHs ? WifiState.hotspotSsid : WifiState.ssid));
                            }
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                            color: Theme.foreground
                        }
                        Text {
                            text: "󰅖"
                            color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                            Accessible.role: Accessible.Button
                            Accessible.name: "Close QR code"
                            MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: root.qrOpen = false }
                        }
                    }

                    // Constant-height 124px body prevents mid-animation height jumps while QR loads
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 124

                        Text {
                            visible: root.qrError.length > 0 && !root.qrLoading
                            anchors.centerIn: parent
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: root.qrError
                            color: Theme.error
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                        }

                        RowLayout {
                            visible: root.qrError.length === 0 || root.qrLoading
                            anchors.fill: parent
                            spacing: 12

                            Rectangle {
                                Layout.preferredWidth: 124
                                Layout.preferredHeight: 124
                                radius: Config.cornerRadius
                                color: root.qrSvgUri.length > 0 && !root.qrLoading ? "#ffffff" : Theme.surface
                                border.width: 1
                                border.color: Theme.outline_variant
                                Behavior on color { ColorAnimation { duration: 140 } }

                                Text {
                                    anchors.centerIn: parent
                                    visible: root.qrLoading || root.qrSvgUri.length === 0
                                    text: "󰐲"
                                    color: Theme.outline
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 28
                                }

                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    asynchronous: true
                                    cache: false
                                    source: root.qrSvgUri
                                    sourceSize: Qt.size(160, 160)
                                    smooth: false
                                    fillMode: Image.PreserveAspectFit
                                    opacity: (!root.qrLoading && status === Image.Ready) ? 1.0 : 0.0
                                    Behavior on opacity { NumberAnimation { duration: 140 } }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 6

                                Text {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    text: root.qrLoading
                                          ? "Preparing Wi-Fi credentials…"
                                          : "Scan with a phone camera to join automatically."
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily; font.pixelSize: root.fontSizeMicro
                                }

                                RowLayout {
                                    visible: !root.qrLoading && root.qrPassword.length > 0
                                    Layout.fillWidth: true
                                    spacing: 4

                                    Text {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: root.qrShowPass ? root.qrPassword : "••••••••••••"
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily; font.pixelSize: root.fontSizeMicro; font.bold: true
                                    }
                                    Rectangle {
                                        width: 24; height: 24; radius: Config.cornerRadius
                                        color: qrPeekM.containsMouse ? Theme.surface : "transparent"
                                        border.width: 1; border.color: Theme.outline_variant
                                        Accessible.role: Accessible.Button
                                        Accessible.name: root.qrShowPass ? "Hide QR Wi-Fi password" : "Show QR Wi-Fi password"
                                        Text { anchors.centerIn: parent; text: root.qrShowPass ? "󰈉" : "󰈈"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1 }
                                        MouseArea { id: qrPeekM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.qrShowPass = !root.qrShowPass }
                                    }
                                    Rectangle {
                                        width: 24; height: 24; radius: Config.cornerRadius
                                        color: qrCopyM.containsMouse ? Theme.primary : Theme.surface
                                        border.width: 1; border.color: qrCopyM.containsMouse ? Theme.primary : Theme.outline_variant
                                        Accessible.role: Accessible.Button
                                        Accessible.name: "Copy Wi-Fi password"
                                        Text { anchors.centerIn: parent; text: "󰆏"; color: qrCopyM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                                        MouseArea {
                                            id: qrCopyM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: root.copyWifiPassword(root.qrPassword)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        SectionLabel {
            title: "AVAILABLE NETWORKS"
            detail: WifiState.networks.length + " found"
        }

        // Non-interactive full-height ListView so the outer popup Flickable scrolls smoothly
        // with zero nested scroll contention.
        ListView {
            id: netList
            visible: WifiState.networks.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: count > 0 ? (count * 50 + (count - 1) * 4) : 0
            clip: true
            spacing: 4
            model: netModel
            boundsBehavior: Flickable.StopAtBounds
            interactive: false

            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property var net: modelData
                readonly property bool isPrompt: root.promptNet === net
                readonly property bool armedForget: !!net && root.confirmForgetSsid === net.name

                width: netList.width
                height: 50
                radius: Config.cornerRadius
                color: rowMouse.containsMouse ? Theme.surface_variant
                     : (isPrompt ? Theme.alpha(Theme.primary, 0.12)
                     : (net && net.connected ? Theme.alpha(Theme.primary, 0.08) : "transparent"))
                border.color: isPrompt ? Theme.primary : "transparent"
                border.width: 1
                Accessible.role: Accessible.ListItem
                Accessible.name: (row.net ? row.net.name : "Wi-Fi network") + (row.net && row.net.connected ? ", connected" : "")

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    z: 0
                    onClicked: root.connectTo(row.net)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10
                    z: 1

                    Text {
                        Layout.preferredWidth: 20
                        horizontalAlignment: Text.AlignHCenter
                        text: WifiState.signalGlyph(row.net ? row.net.signalStrength : 0)
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeLarge + 1
                        color: (row.net && row.net.connected) ? Theme.primary : Theme.foreground
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: row.net ? row.net.name : ""
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall + 1
                            font.bold: !!row.net && row.net.connected
                            color: (row.net && row.net.connected) ? Theme.primary : Theme.foreground
                        }

                        Text {
                            Layout.fillWidth: true
                            text: {
                                if (!row.net) return "";
                                if (row.armedForget) return "Click Forget again to remove";
                                if (row.net.stateChanging) return "Connecting…";
                                if (row.net.connected) return "Connected";
                                if (row.net.known) return "Saved";
                                return WifiState.securityLabel(row.net);
                            }
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: root.fontSizeMicro
                            color: row.armedForget ? Theme.error : Theme.on_surface_variant
                        }
                    }

                    Rectangle {
                        visible: !!row.net && row.net.known
                        Layout.preferredWidth: row.armedForget ? 50 : 24
                        Layout.preferredHeight: 24
                        radius: Config.cornerRadius
                        color: row.armedForget ? Theme.error
                             : (fgtM.containsMouse ? Theme.alpha(Theme.error, 0.18) : "transparent")
                        border.width: (row.armedForget || fgtM.containsMouse) ? 1 : 0
                        border.color: Theme.error
                        Accessible.role: Accessible.Button
                        Accessible.name: row.armedForget ? ("Confirm forget " + (row.net ? row.net.name : "")) : ("Forget " + (row.net ? row.net.name : ""))

                        Text {
                            anchors.centerIn: parent
                            text: row.armedForget ? "Forget" : "󰆴"
                            font.family: Theme.fontFamily
                            font.pixelSize: row.armedForget ? Math.max(9, root.fontSizeMicro - 1) : Theme.fontSizeSmall + 1
                            font.bold: row.armedForget
                            color: row.armedForget ? Theme.on_error
                                 : (fgtM.containsMouse ? Theme.error : Theme.outline)
                        }

                        MouseArea {
                            id: fgtM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!row.net) return;
                                const nm = String(row.net.name || "");
                                if (row.armedForget) {
                                    root.confirmForgetSsid = "";
                                    forgetConfirmTimer.stop();
                                    WifiState.forgetNetwork(nm);
                                    root.setStatus("Forgot saved network " + nm, false);
                                } else {
                                    root.confirmForgetSsid = nm;
                                    forgetConfirmTimer.restart();
                                }
                            }
                        }
                    }

                    Text {
                        visible: !!row.net && !WifiState.isOpen(row.net)
                        text: "󰌾"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        color: Theme.outline
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            visible: WifiState.networks.length === 0
            horizontalAlignment: Text.AlignHCenter
            text: "No networks found. Try the rescan button."
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.on_surface_variant
        }
    }
}
