import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../popups"
import ".."

// Extended Wi-Fi & Network preferences for the standalone Settings app:
// - DNS Provider presets (Automatic, Cloudflare, Quad9, Google, AdGuard) + custom IPv4 DNS
// - Active Connection behavior (Connect Automatically, Metered Connection, MAC Address Privacy)
// - Wi-Fi Range Extender (simultaneous STA + AP repeater when supported by adapter)
ColumnLayout {
    id: root

    property string activeConn: ""
    property string activeConnType: ""
    property string currentDns: "auto"
    property bool autoconnect: true
    property bool metered: false
    property string macPrivacy: "default" // "default" | "permanent" | "stable" | "random"
    property bool busy: false

    readonly property bool isWireless: activeConnType.indexOf("wireless") >= 0

    readonly property var dnsPresets: [
        { id: "auto",       label: "Automatic",  servers: "" },
        { id: "cloudflare", label: "Cloudflare", servers: "1.1.1.1 1.0.0.1" },
        { id: "quad9",      label: "Quad9",      servers: "9.9.9.9 149.112.112.112" },
        { id: "google",     label: "Google",     servers: "8.8.8.8 8.8.4.4" },
        { id: "adguard",    label: "AdGuard",    servers: "94.140.14.14 94.140.15.15" }
    ]

    readonly property var macChoices: [
        { id: "default",   label: "Default" },
        { id: "permanent", label: "Hardware" },
        { id: "stable",    label: "Stable" },
        { id: "random",    label: "Random" }
    ]

    function refreshExtra() {
        if (!readProc.running) readProc.running = true;
    }

    function applyDns(presetId, customServers) {
        const conn = root.activeConn.trim();
        if (!conn) {
            Notify.status("No active Wi-Fi/wired connection");
            return;
        }
        const servers = (presetId === "auto") ? "" : String(customServers || "").trim();
        root.busy = true;
        modProc.command = [
            "sh", "-c",
            "CONN=\"$1\"; SRV=\"$2\"; " +
            "if [ -z \"$SRV\" ]; then " +
            "  nmcli con mod \"$CONN\" ipv4.dns \"\" ipv4.ignore-auto-dns no && nmcli con up \"$CONN\" >/dev/null 2>&1; " +
            "else " +
            "  nmcli con mod \"$CONN\" ipv4.dns \"$SRV\" ipv4.ignore-auto-dns yes && nmcli con up \"$CONN\" >/dev/null 2>&1; " +
            "fi",
            "_", conn, servers
        ];
        modProc.running = true;
    }

    function applyConnProp(prop, val, reconnect) {
        const conn = root.activeConn.trim();
        if (!conn || root.busy) return;
        root.busy = true;
        modProc.command = [
            "sh", "-c",
            "nmcli con mod \"$1\" \"$2\" \"$3\"" + (reconnect ? " && nmcli con up \"$1\" >/dev/null 2>&1" : ""),
            "_", conn, prop, val
        ];
        modProc.running = true;
    }

    Process {
        id: readProc
        command: [
            "sh", "-c",
            "LINE=$(nmcli -t -f NAME,TYPE,STATE con show --active 2>/dev/null | awk -F: '$2 ~ /wireless|ethernet/ && $3==\"activated\" {print $1 \"\\t\" $2; exit}'); " +
            "C=$(printf '%s' \"$LINE\" | cut -f1); " +
            "T=$(printf '%s' \"$LINE\" | cut -f2); " +
            "printf '%s\\n%s\\n' \"$C\" \"$T\"; " +
            "if [ -n \"$C\" ]; then " +
            "  nmcli -g ipv4.dns con show \"$C\" 2>/dev/null; " +
            "  nmcli -g connection.autoconnect con show \"$C\" 2>/dev/null; " +
            "  nmcli -g connection.metered con show \"$C\" 2>/dev/null; " +
            "  nmcli -g 802-11-wireless.cloned-mac-address con show \"$C\" 2>/dev/null || echo ''; " +
            "fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").split("\n");
                root.activeConn = (lines[0] || "").trim();
                root.activeConnType = (lines[1] || "").trim();
                const dns = (lines[2] || "").trim().replace(/,/g, " ");
                if (!dns) root.currentDns = "auto";
                else if (dns.indexOf("1.1.1.1") >= 0) root.currentDns = "cloudflare";
                else if (dns.indexOf("9.9.9.9") >= 0) root.currentDns = "quad9";
                else if (dns.indexOf("8.8.8.8") >= 0) root.currentDns = "google";
                else if (dns.indexOf("94.140.14.14") >= 0) root.currentDns = "adguard";
                else root.currentDns = "custom";
                customDnsField.text = dns;

                const ac = (lines[3] || "yes").trim().toLowerCase();
                root.autoconnect = ac !== "no" && ac !== "false";

                const met = (lines[4] || "").trim().toLowerCase();
                root.metered = met === "yes" || met === "1";

                const mac = (lines[5] || "").trim().toLowerCase();
                if (mac === "permanent" || mac === "stable" || mac === "random") root.macPrivacy = mac;
                else root.macPrivacy = "default";
            }
        }
    }

    Process {
        id: modProc
        onExited: (code) => {
            root.busy = false;
            if (code === 0) Notify.status("Updated network settings for " + root.activeConn);
            else Notify.status("Failed to update network setting");
            root.refreshExtra();
        }
    }

    Connections {
        target: WifiState
        function onIsConnectedChanged() { root.refreshExtra(); }
        function onWiredConnectedChanged() { root.refreshExtra(); }
    }

    Component.onCompleted: refreshExtra()

    spacing: 20

    // =========================================================================
    // 1. DNS PROVIDER
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            text: "DNS Provider"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        M3Card {
            variant: "elevated"
            padding: 14
            spacing: 10

            Text {
                Layout.fillWidth: true
                text: root.activeConn.length > 0
                    ? ("Active profile: " + root.activeConn)
                    : "Connect to a network to configure DNS and privacy settings"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                elide: Text.ElideRight
            }

            M3ConnectedButtonGroup {
                Layout.fillWidth: true
                fillWidth: true
                buttonHeight: 32
                horizontalPadding: 10
                showCheckIcon: false
                enabled: !root.busy && root.activeConn.length > 0
                currentValue: root.currentDns
                options: root.dnsPresets
                onSelected: (v) => {
                    const id = String(v);
                    for (let i = 0; i < root.dnsPresets.length; i++) {
                        if (root.dnsPresets[i].id === id) {
                            root.applyDns(id, root.dnsPresets[i].servers);
                            return;
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                M3TextField {
                    id: customDnsField
                    Layout.fillWidth: true
                    fieldHeight: 36
                    variant: "outlined"
                    leadingIcon: "dns"
                    placeholder: "Custom DNS servers (e.g. 1.1.1.1 9.9.9.9)…"
                    onAccepted: root.applyDns("custom", text)
                }

                M3Button {
                    variant: "filled"
                    size: "sm"
                    enabled: !root.busy && root.activeConn.length > 0
                    label: root.busy ? "Applying…" : "Apply DNS"
                    onClicked: root.applyDns("custom", customDnsField.text)
                }
            }
        }
    }

    // =========================================================================
    // 2. CONNECTION POLICY & PRIVACY (M3 Expressive Segmented List)
    // =========================================================================
    ColumnLayout {
        visible: root.activeConn.length > 0
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            text: "Connection Policy & Privacy"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            M3ListItem {
                position: "first"
                showDivider: true
                leadingIcon: "link"
                headline: "Connect Automatically"
                supportingText: "Join " + root.activeConn + " automatically when in range"

                ToggleSwitch {
                    checked: root.autoconnect
                    interactive: !root.busy
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: "Connect automatically"
                    onToggled: root.applyConnProp("connection.autoconnect", root.autoconnect ? "no" : "yes", false)
                }
            }

            M3ListItem {
                position: root.isWireless ? "middle" : "last"
                showDivider: root.isWireless
                leadingIcon: "speed"
                headline: "Metered Connection"
                supportingText: "Limit background downloads and large updates on mobile hotspots"

                ToggleSwitch {
                    checked: root.metered
                    interactive: !root.busy
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: "Metered connection"
                    onToggled: root.applyConnProp("connection.metered", root.metered ? "no" : "yes", true)
                }
            }

            M3ListItem {
                visible: root.isWireless
                position: "last"
                leadingIcon: "badge"
                headline: "Randomized MAC Address"
                supportingText: "Hardware MAC mode used when connecting to this Wi-Fi network"

                M3ConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 10
                    showCheckIcon: false
                    enabled: !root.busy
                    currentValue: root.macPrivacy
                    options: root.macChoices
                    onSelected: (v) => root.applyConnProp(
                        "802-11-wireless.cloned-mac-address",
                        String(v) === "default" ? "" : String(v),
                        true
                    )
                }
            }
        }
    }

    // =========================================================================
    // 3. WI-FI RANGE EXTENDER (simultaneous STA + AP repeater)
    // =========================================================================
    ColumnLayout {
        visible: WifiState.isConnected
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            text: "Wi-Fi Range Extender"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        M3ListItem {
            position: "single"
            leadingIcon: "wifi_tethering"
            leadingIconBadge: true
            selected: WifiState.extendingWifi
            headline: "Re-broadcast Current Wi-Fi"
            supportingText: WifiState.extendingWifi
                ? ("Extending " + WifiState.ssid + (WifiState.hotspotSsid ? (" as " + WifiState.hotspotSsid) : ""))
                : (WifiState.hotspotSupportsConcurrent
                    ? ("Share " + WifiState.ssid + " through a virtual access point")
                    : "Adapter does not support simultaneous AP + STA")

            M3Button {
                variant: WifiState.extendingWifi ? "outlined" : "filled"
                size: "sm"
                icon: WifiState.extendingWifi ? "wifi_off" : "wifi_tethering"
                label: WifiState.hotspotBusy ? "Working…" : (WifiState.extendingWifi ? "Stop" : "Extend Wi-Fi")
                enabled: WifiState.hotspotSupportsConcurrent && !WifiState.hotspotBusy
                accessibleName: WifiState.extendingWifi ? "Stop extending Wi-Fi" : "Extend Wi-Fi range"
                onClicked: {
                    if (WifiState.extendingWifi) WifiState.stopHotspot();
                    else WifiState.extendWifi("", "");
                }
            }
        }
    }
}
