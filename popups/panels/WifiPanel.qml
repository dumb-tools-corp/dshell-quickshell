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
    property bool embeddedInSettings: false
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
    property alias confirmForgetSsid: netListSection.confirmForgetSsid

    function copyWifiPassword(pw, label) {
        if (!pw) return;
        if (WifiState.copySecret(String(pw))) {
            Notify.status(label || "Copied Wi-Fi password");
        }
    }

    // Inline Wi-Fi QR Code Share state (extracted to WifiQrState.qml)
    WifiQrState {
        id: qrState
        active: root.active
    }

    property alias qrOpen: qrState.qrOpen
    property alias qrLoading: qrState.qrLoading
    property alias qrTargetConn: qrState.qrTargetConn
    property alias qrSsid: qrState.qrSsid
    property alias qrPassword: qrState.qrPassword
    property alias qrSvgUri: qrState.qrSvgUri
    property alias qrError: qrState.qrError
    property alias qrShowPass: qrState.qrShowPass
    property alias qrCache: qrState.qrCache
    property alias qrReveal: qrState.qrReveal
    readonly property bool qrAnimating: qrState.qrAnimating
    readonly property bool qrScreenRecorded: qrState.screenRecorded
    readonly property string qrEffectiveSvgUri: qrState.effectiveQrSvgUri

    function toggleQr(connName) {
        qrState.toggleQr(connName);
    }

    spacing: root.embeddedInSettings ? 16 : 12

    function setStatus(msg, isError) {
        root.statusText = msg;
        root.statusIsError = !!isError;
    }

    function cancelPrompt() {
        root.promptNet = null;
        root.promptIsEnterprise = false;
        root.enterpriseEap = "peap";
        authPromptCard.identField.text = "";
        authPromptCard.anonIdentField.text = "";
        authPromptCard.pwField.text = "";
        authPromptCard.resetEye();
    }

    function cancelHiddenForm() {
        root.hiddenOpen = false;
        root.hiddenEap = "peap";
        hiddenFormCard.hiddenSsidField.text = "";
        hiddenFormCard.hiddenIdentField.text = "";
        hiddenFormCard.hiddenAnonIdentField.text = "";
        hiddenFormCard.hiddenPwField.text = "";
        hiddenFormCard.resetEye();
    }

    function cancelHotspotForm() {
        root.hotspotOpen = false;
        root.hotspotSettingsOpen = false;
        hotspotFormCard.hsPwField.text = "";
        hotspotFormCard.resetEye();
        activeHotspotCard.hsEditPwField.text = "";
        activeHotspotCard.resetEditEye();
    }

    function openHotspotSettings() {
        root.hotspotSettingsOpen = !root.hotspotSettingsOpen;
        if (root.hotspotSettingsOpen) {
            root.cancelPrompt();
            root.cancelHiddenForm();
            root.hotspotOpen = false;
            activeHotspotCard.hsEditSsidField.text = WifiState.hotspotSsid || "Quickshell-AP";
            activeHotspotCard.hsEditPwField.text = WifiState.hotspotPassword || "";
            root.hotspotBand = WifiState.hotspotBand || "";
            root.hotspotKeepWifi = WifiState.hotspotConcurrent;
            Qt.callLater(() => activeHotspotCard.hsEditSsidField.forceActiveFocus());
        }
    }

    function submitHotspotSettings() {
        const ssid = activeHotspotCard.hsEditSsidField.text.trim() || WifiState.hotspotSsid || "Quickshell-AP";
        const pw = activeHotspotCard.hsEditPwField.text;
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
            authPromptCard.identField.text = "";
            authPromptCard.anonIdentField.text = "";
            authPromptCard.pwField.text = "";
            Qt.callLater(() => authPromptCard.pwField.forceActiveFocus());
        } else if (WifiState.isEnterprise(net)) {
            root.promptIsEnterprise = true;
            root.enterpriseEap = "peap";
            root.promptNet = net;
            authPromptCard.identField.text = "";
            authPromptCard.anonIdentField.text = "";
            authPromptCard.pwField.text = "";
            Qt.callLater(() => authPromptCard.identField.forceActiveFocus());
        } else {
            root.pendingNet = null;
            root.setStatus("Unsupported security type for " + net.name, true);
        }
    }

    function submitPassword() {
        if (!root.promptNet) return;
        if (root.promptIsEnterprise) {
            const ident = authPromptCard.identField.text.trim();
            const anon = root.enterpriseEap !== "pwd" ? authPromptCard.anonIdentField.text.trim() : "";
            const pw = authPromptCard.pwField.text;
            if (ident.length === 0 || pw.length === 0) return;
            const ssid = String(root.promptNet.name || "");
            root.setStatus("Connecting to " + ssid + "…", false);
            WifiState.connectEnterprise(ssid, ident, pw, root.enterpriseEap, anon);
            root.cancelPrompt();
            return;
        }
        if (authPromptCard.pwField.text.length === 0) return;
        root.pendingNet = root.promptNet;
        root.pendingHadPsk = true;
        root.setStatus("Connecting…", false);
        root.promptNet.connectWithPsk(authPromptCard.pwField.text);
        root.promptNet = null;
        root.promptIsEnterprise = false;
        authPromptCard.pwField.text = "";
    }

    function submitHidden() {
        const ssid = hiddenFormCard.hiddenSsidField.text.trim();
        const sec = root.hiddenSecurity;
        const ident = hiddenFormCard.hiddenIdentField.text.trim();
        const anon = root.hiddenEap !== "pwd" ? hiddenFormCard.hiddenAnonIdentField.text.trim() : "";
        const pw = hiddenFormCard.hiddenPwField.text;
        if (ssid.length === 0) return;
        if (sec === "wpa-psk" && pw.length === 0) return;
        if (sec === "wpa-eap" && (ident.length === 0 || pw.length === 0)) return;
        root.setStatus("Joining hidden network " + ssid + "…", false);
        if (WifiState.connectHidden(ssid, pw, sec, ident, root.hiddenEap, anon)) {
            root.cancelHiddenForm();
        }
    }

    function toggleHiddenForm() {
        root.hiddenOpen = !root.hiddenOpen;
        if (root.hiddenOpen) {
            root.cancelPrompt();
            root.cancelHotspotForm();
            Qt.callLater(() => hiddenFormCard.hiddenSsidField.forceActiveFocus());
        }
    }

    function startExtendWifi() {
        root.hotspotOpen = false;
        root.hiddenOpen = false;
        root.setStatus("Starting Wi-Fi extender…", false);
        WifiState.extendWifi("", "");
    }

    function toggleHotspotForm() {
        root.hotspotOpen = !root.hotspotOpen;
        if (root.hotspotOpen) {
            root.cancelPrompt();
            root.cancelHiddenForm();
            if (hotspotFormCard.hsSsidField.text.trim().length === 0) hotspotFormCard.hsSsidField.text = "Quickshell-AP";
            Qt.callLater(() => hotspotFormCard.hsPwField.forceActiveFocus());
        }
    }

    function submitHotspot() {
        const ssid = hotspotFormCard.hsSsidField.text.trim() || "Quickshell-AP";
        const pw = hotspotFormCard.hsPwField.text;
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
                authPromptCard.pwField.text = "";
                Qt.callLater(() => authPromptCard.pwField.forceActiveFocus());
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

    PanelHeader {
        visible: !root.embeddedInSettings
        showBack: root.showBack
        glyph: WifiState.wiredConnected ? "network" : "wifi"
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

        BaseLoadingIndicator {
            visible: WifiState.rescanning
            running: WifiState.rescanning
            indicatorSize: 20
        }

        BaseIconButton {
            visible: !WifiState.rescanning && (WifiState.wifiOn || WifiState.wiredConnected)
            icon: "refresh-cw"
            variant: "standard"
            buttonSize: 28
            iconSize: Theme.sf(14)
            accessibleName: "Rescan Wi-Fi networks"
            onClicked: WifiState.rescan()
        }

        BaseSwitch {
            checked: WifiState.wifiOn
            interactive: !WifiState.hwBlocked
            Accessible.role: Accessible.CheckBox
            Accessible.name: "Toggle Wi-Fi"
            onToggled: WifiState.toggleWifi()
        }
    }

    BaseDivider { visible: !root.embeddedInSettings }

    // Native Base UI top preference card when hosted inside SettingsApp
    ColumnLayout {
        visible: root.embeddedInSettings
        Layout.fillWidth: true
        spacing: 8

        BaseSectionLabel {
            text: "WI-FI"
            detail: WifiState.hwBlocked
                ? "HARDWARE BLOCKED"
                : (WifiState.rescanning
                    ? "SCANNING…"
                    : (WifiState.isConnected ? "CONNECTED" : (WifiState.wifiOn ? "ON" : "OFF")))
            detailColor: WifiState.hwBlocked
                ? Theme.error
                : (WifiState.isConnected ? Theme.success : (WifiState.rescanning ? Theme.primary : Theme.fg3))
        }

        BaseCard {
            variant: "elevated"
            padding: 14
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.controlRadius
                    color: WifiState.wifiOn
                        ? Theme.alpha(Theme.primary, Theme.isDark ? 0.14 : 0.10)
                        : Theme.bg1
                    border.width: Theme.strokeThin
                    border.color: WifiState.wifiOn
                        ? Theme.alpha(Theme.primary, 0.30)
                        : Theme.stroke2

                    BaseIcon {
                        anchors.centerIn: parent
                        icon: WifiState.wiredConnected
                            ? "network"
                            : (WifiState.wifiOn ? WifiState.signalGlyph(WifiState.isConnected ? WifiState.signalStrength : 1.0) : "wifi-off")
                        size: Theme.sf(17)
                        color: WifiState.wifiOn ? Theme.primary : Theme.fg3
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: "Wi-Fi Radio"
                        color: Theme.fg1
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: WifiState.hwBlocked
                            ? "Blocked by hardware switch"
                            : (WifiState.wifiOn
                                ? (WifiState.isConnected
                                    ? ("Connected to " + WifiState.ssid + (WifiState.wifiSpeed.length > 0 ? (" · " + WifiState.wifiSpeed) : ""))
                                    : "Enabled · Scanning for wireless networks")
                                : "Turned off")
                        color: Theme.fg3
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        elide: Text.ElideRight
                    }
                }

                BaseLoadingIndicator {
                    visible: WifiState.rescanning
                    running: WifiState.rescanning
                    indicatorSize: 20
                }

                BaseButton {
                    visible: !WifiState.rescanning && (WifiState.wifiOn || WifiState.wiredConnected)
                    variant: "outlined"
                    size: "xs"
                    icon: "refresh-cw"
                    label: "Scan"
                    accessibleName: "Rescan Wi-Fi networks"
                    onClicked: WifiState.rescan()
                }

                BaseSwitch {
                    checked: WifiState.wifiOn
                    interactive: !WifiState.hwBlocked
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: "Toggle Wi-Fi"
                    onToggled: WifiState.toggleWifi()
                }
            }
        }
    }

    Rectangle {
        id: statusBanner
        readonly property string message: WifiState.hwBlocked
            ? "Wi-Fi is blocked by a hardware switch"
            : root.statusText
        readonly property color tone: (WifiState.hwBlocked || root.statusIsError) ? Theme.error : Theme.primary

        Layout.fillWidth: true
        visible: message.length > 0
        implicitHeight: statusRow.implicitHeight + 14
        radius: Theme.cardRadius
        color: Theme.alpha(tone, 0.10)
        border.width: 1
        border.color: Theme.alpha(tone, 0.32)

        RowLayout {
            id: statusRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8

            BaseIcon {
                Layout.alignment: Qt.AlignVCenter
                icon: (WifiState.hwBlocked || root.statusIsError) ? "circle-alert" : "info"
                size: Theme.sf(14)
                color: statusBanner.tone
            }

            Text {
                Layout.fillWidth: true
                text: statusBanner.message
                wrapMode: Text.WordWrap
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.foreground
            }
        }
    }

    // ---- CAPTIVE PORTAL BANNER (W-02) ----
    WifiCaptivePortalBanner {
        fontSizeMicro: root.fontSizeMicro
    }

    // ---- WIRED / ETHERNET CONNECTION CARD (always shown when connected, even if Wi-Fi is off) ----
    WifiWiredCard {
        fontSizeMicro: root.fontSizeMicro
        onStatusMessage: (msg, isErr) => root.setStatus(msg, isErr)
    }

    // ---- ACTIVE HOTSPOT CARD (matches connected Wi-Fi / Wired card + live clients & inline settings) ----
    WifiHotspotCard {
        id: activeHotspotCard
        panel: root
    }

    // ---- VPN / WIREGUARD / TAILSCALE SECTION ----
    WifiVpnSection {
        embedded: root.embeddedInSettings
    }

    BaseEmptyState {
        visible: !WifiState.wifiOn && !WifiState.wiredConnected
        icon: "wifi-off"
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
        WifiConnectedCard {
            panel: root
        }

        // Inline password / 802.1X enterprise auth prompt (extracted to WifiAuthPromptCard.qml)
        WifiAuthPromptCard {
            id: authPromptCard
            panel: root
        }

        // Quick Wi-Fi Tools (labelled pills) only while disconnected; when connected they live
        // as icon buttons in the connected card's Share QR / Disconnect row.
        WifiQuickToolsRow {
            visible: WifiState.connectedNetwork === null
            panel: root
            onToggleHiddenRequested: root.toggleHiddenForm()
            onToggleHotspotRequested: root.toggleHotspotForm()
            onExtendWifiRequested: root.startExtendWifi()
        }

        // Collapsible Join Hidden Network form (extracted to WifiHiddenForm.qml)
        WifiHiddenForm {
            id: hiddenFormCard
            panel: root
        }

        // Collapsible Start Wi-Fi Hotspot form (extracted to WifiHotspotForm.qml)
        WifiHotspotForm {
            id: hotspotFormCard
            panel: root
        }

        // Inline Wi-Fi QR Code Share Card (extracted to WifiQrCard.qml)
        WifiQrCard {
            id: qrSlot
            panel: root
        }

        // Available Wi-Fi networks list (extracted to WifiNetworksList.qml)
        WifiNetworksList {
            id: netListSection
            panel: root
        }
    }
}
