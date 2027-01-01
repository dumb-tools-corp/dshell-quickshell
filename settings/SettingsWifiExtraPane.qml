import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../popups"
import "../services"
import ".."

// Extended Wi-Fi & Network preferences for the standalone Settings app:
// - DNS Provider presets (Automatic, Cloudflare, Quad9, Google, AdGuard) + custom IPv4 DNS
// - Active Connection behavior (Connect Automatically, Metered Connection, MAC Address Privacy)
// Cached via SettingsCache so initial paint renders immediately while nmcli reconciles live data.
ColumnLayout {
    id: root

    property string activeConn: ""
    property string activeConnType: ""
    property string currentDns: "auto"
    property bool autoconnect: true
    property bool metered: false
    property string macPrivacy: "default" // "default" | "permanent" | "stable" | "random"
    property bool busy: false
    property bool _liveLoaded: false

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

    function _hydrateFromCache() {
        if (root._liveLoaded) return;
        const cached = SettingsCache.get("wifiExtra", null);
        if (!cached || typeof cached !== "object") return;
        root.activeConn = String(cached.activeConn || "");
        root.activeConnType = String(cached.activeConnType || "");
        root.currentDns = String(cached.currentDns || "auto");
        root.autoconnect = cached.autoconnect !== undefined ? !!cached.autoconnect : true;
        root.metered = !!cached.metered;
        root.macPrivacy = String(cached.macPrivacy || "default");
        if (typeof cached.customDns === "string") customDnsField.text = cached.customDns;
    }

    function refreshExtra() {
        if (!readProc.running) readProc.running = true;
    }

    function applyDns(presetId, customServers) {
        if (root.busy) return;
        const conn = root.activeConn.trim();
        if (!conn) {
            Notify.status("No active Wi-Fi/wired connection");
            return;
        }
        const servers = (presetId === "auto") ? "" : String(customServers || "").trim();
        root.currentDns = presetId;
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
        modTimeoutTimer.restart();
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
        modTimeoutTimer.restart();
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

                root._liveLoaded = true;
                SettingsCache.set("wifiExtra", {
                    activeConn: root.activeConn,
                    activeConnType: root.activeConnType,
                    currentDns: root.currentDns,
                    customDns: dns,
                    autoconnect: root.autoconnect,
                    metered: root.metered,
                    macPrivacy: root.macPrivacy
                });
            }
        }
    }

    Timer {
        id: modTimeoutTimer
        interval: 35000
        repeat: false
        onTriggered: {
            if (modProc.running) {
                modProc.running = false;
                root.busy = false;
                Notify.status("Timed out updating network setting");
                root.refreshExtra();
            }
        }
    }

    Process {
        id: modProc
        onExited: (code) => {
            modTimeoutTimer.stop();
            root.busy = false;
            if (code === 0) Notify.status("Updated network settings for " + root.activeConn);
            else Notify.status("Failed to update network setting");
            root.refreshExtra();
        }
    }

    Connections {
        target: SettingsCache
        function onLoadedChanged() {
            if (SettingsCache.loaded) root._hydrateFromCache();
        }
    }

    Connections {
        target: WifiState
        function onIsConnectedChanged() { root.refreshExtra(); }
        function onWiredConnectedChanged() { root.refreshExtra(); }
    }

    Component.onCompleted: {
        _hydrateFromCache();
        refreshExtra();
    }

    spacing: 20

    // =========================================================================
    // 1. DNS PROVIDER
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        BaseSectionLabel {
            text: "DNS PROVIDER"
            detail: root.activeConn.length > 0 ? root.activeConn : "NO ACTIVE PROFILE"
            detailColor: root.activeConn.length > 0 ? Theme.primary : Theme.fg3
        }

        BaseCard {
            variant: "elevated"
            padding: 14
            spacing: 12

            BaseConnectedButtonGroup {
                Layout.fillWidth: true
                fillWidth: true
                buttonHeight: 34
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

                BaseTextField {
                    id: customDnsField
                    Layout.fillWidth: true
                    fieldHeight: 36
                    variant: "outlined"
                    leadingIcon: "server"
                    placeholder: "Custom DNS servers (e.g. 1.1.1.1 9.9.9.9)…"
                    onAccepted: root.applyDns("custom", text)
                }

                BaseButton {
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
    // 2. CONNECTION POLICY & PRIVACY (Inside Cohesive Bordered BaseCard)
    // =========================================================================
    ColumnLayout {
        visible: root.activeConn.length > 0
        Layout.fillWidth: true
        spacing: 8

        BaseSectionLabel {
            text: "CONNECTION POLICY & PRIVACY"
            detail: root.isWireless ? "WI-FI" : "ETHERNET"
        }

        BaseCard {
            variant: "elevated"
            padding: 0
            spacing: 0

            BaseListItem {
                position: "first"
                showDivider: true
                leadingIcon: "link"
                headline: "Connect Automatically"
                supportingText: "Join " + root.activeConn + " automatically when in range"

                BaseSwitch {
                    checked: root.autoconnect
                    interactive: !root.busy
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: "Connect automatically"
                    onToggled: root.applyConnProp("connection.autoconnect", root.autoconnect ? "no" : "yes", false)
                }
            }

            BaseListItem {
                position: root.isWireless ? "middle" : "last"
                showDivider: root.isWireless
                leadingIcon: "gauge"
                headline: "Metered Connection"
                supportingText: "Limit background downloads and large updates on mobile hotspots"

                BaseSwitch {
                    checked: root.metered
                    interactive: !root.busy
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: "Metered connection"
                    onToggled: root.applyConnProp("connection.metered", root.metered ? "no" : "yes", true)
                }
            }

            BaseListItem {
                visible: root.isWireless
                position: "last"
                leadingIcon: "shield"
                headline: "Randomized MAC Address"
                supportingText: "Hardware MAC mode used when connecting to this Wi-Fi network"

                BaseConnectedButtonGroup {
                    buttonHeight: 30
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
}
