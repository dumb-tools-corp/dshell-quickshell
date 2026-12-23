import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// VPN / WireGuard / Tailscale tunnels & exit-node switcher section for WifiPanel.
ColumnLayout {
    id: root

    ScriptModel {
        id: exitNodesModel
        values: WifiState.tailscaleExitNodes
        objectProp: "id"
    }

    ScriptModel {
        id: vpnModel
        values: WifiState.vpnConnections
        objectProp: "name"
    }

    Layout.fillWidth: true
    visible: WifiState.vpnConnections.length > 0 || WifiState.tailscaleAvailable || !!WifiState.activeConnectionName
    spacing: 6

    property string selectedDns: ""
    property bool embedded: false

    function applyDnsPreset(label, dnsStr) {
        root.selectedDns = label;
        const script =
            "dns=\"$1\"; " +
            "con=$(nmcli -t -f NAME,TYPE connection show --active 2>/dev/null | awk -F: '$2 ~ /wifi|ethernet/ {print $1; exit}'); " +
            "if [ -z \"$con\" ]; then exit 1; fi; " +
            "if [ -z \"$dns\" ]; then " +
            "  nmcli connection modify \"$con\" ipv4.dns \"\" ipv4.ignore-auto-dns no >/dev/null 2>&1; " +
            "else " +
            "  nmcli connection modify \"$con\" ipv4.dns \"$dns\" ipv4.ignore-auto-dns yes >/dev/null 2>&1; " +
            "fi; " +
            "nmcli connection up \"$con\" >/dev/null 2>&1";
        Quickshell.execDetached(["sh", "-c", script, "_", String(dnsStr || "")]);
        Notify.status("DNS preset applied: " + label);
    }

    RowLayout {
        visible: WifiState.vpnConnections.length > 0 || WifiState.tailscaleAvailable
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            text: "VPN & Tunnels"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        Text {
            visible: WifiState.anyVpnActive
            text: "Connected"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
        }
    }

    ColumnLayout {
        visible: WifiState.tailscaleAvailable || WifiState.vpnConnections.length > 0
        Layout.fillWidth: true
        spacing: Theme.listGap

        // Tailscale row (shown only when tailscale CLI is present)
        M3ListItem {
            visible: WifiState.tailscaleAvailable
            position: WifiState.vpnConnections.length > 0 ? "first" : "single"
            showDivider: true
            leadingIcon: "vpn_key"
            leadingIconBadge: true
            selected: WifiState.tailscaleActive
            headline: "Tailscale"
            supportingText: WifiState.vpnBusyName === "__tailscale__" ? "Updating…"
                : (WifiState.tailscaleActive
                    ? ((WifiState.tailscaleIp || "Connected")
                       + (WifiState.tailscaleExitNode ? (" · Exit " + WifiState.tailscaleExitNode) : ""))
                    : "Disconnected")

            ToggleSwitch {
                checked: WifiState.tailscaleActive
                Accessible.role: Accessible.CheckBox
                Accessible.name: "Toggle Tailscale"
                onToggled: WifiState.toggleTailscale()
            }
        }

        // Tailscale Exit Node switcher (shown when connected and exit nodes exist)
        M3Card {
            visible: WifiState.tailscaleAvailable && WifiState.tailscaleActive && WifiState.tailscaleExitNodes.length > 0
            variant: "filled"
            padding: 12
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    Layout.fillWidth: true
                    text: "Exit Node"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                }
                Text {
                    text: WifiState.tailscaleExitNode.length > 0 ? WifiState.tailscaleExitNode : "None"
                    color: WifiState.tailscaleExitNode.length > 0 ? Theme.primary : Theme.outline
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 6

                M3Button {
                    checkable: true
                    checked: WifiState.activeExitNodeId.length === 0
                    variant: "tonal"
                    size: "xs"
                    label: "None"
                    accessibleName: "No Tailscale exit node"
                    onClicked: if (WifiState.activeExitNodeId.length > 0) WifiState.setTailscaleExitNode("")
                }

                Repeater {
                    model: exitNodesModel
                    delegate: M3Button {
                        required property var modelData
                        readonly property bool isOnline: modelData.online !== false
                        checkable: true
                        checked: WifiState.activeExitNodeId === modelData.id
                        enabled: isOnline || checked
                        variant: "tonal"
                        size: "xs"
                        label: String(modelData.label || "") + (isOnline ? "" : " (off)")
                        accessibleName: "Tailscale exit node " + String(modelData.label || "")
                        onClicked: {
                            if (!checked) WifiState.setTailscaleExitNode(modelData.id || modelData.ip);
                        }
                    }
                }
            }
        }

        Repeater {
            model: vpnModel
            delegate: M3ListItem {
                id: vpnRow
                required property var modelData
                required property int index
                readonly property int n: vpnModel.values ? vpnModel.values.length : 0
                readonly property bool isActive: !!modelData.active
                readonly property bool isBusy: WifiState.vpnBusyName === modelData.name
                readonly property bool tsAbove: WifiState.tailscaleAvailable
                position: (index === 0 && !tsAbove)
                    ? (n === 1 ? "single" : "first")
                    : (index === n - 1 ? "last" : "middle")
                showDivider: index < n - 1
                leadingIcon: "shield"
                leadingIconBadge: true
                selected: isActive
                headline: String(modelData.name || "VPN")
                supportingText: isBusy ? (isActive ? "Disconnecting…" : "Connecting…")
                    : ((modelData.type === "wireguard" ? "WireGuard" : "VPN")
                       + (isActive ? " · Connected" : ""))

                ToggleSwitch {
                    checked: vpnRow.isActive
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: "Toggle VPN " + String(vpnRow.modelData.name || "")
                    onToggled: WifiState.toggleVpn(vpnRow.modelData.name, vpnRow.isActive)
                }
            }
        }
    }

    // ---- DNS PRESETS (popup only; Settings page provides the richer DNS provider controls)
    ColumnLayout {
        visible: !root.embedded
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                text: "DNS Presets"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            Text {
                text: root.selectedDns.length > 0 ? root.selectedDns : "System"
                color: Theme.outline
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: [
                    { label: "Auto",       dns: "" },
                    { label: "Cloudflare", dns: "1.1.1.1 1.0.0.1" },
                    { label: "Quad9",      dns: "9.9.9.9 149.112.112.112" },
                    { label: "AdGuard",    dns: "94.140.14.14 94.140.15.15" }
                ]
                delegate: M3Button {
                    required property var modelData
                    readonly property bool isSel: root.selectedDns === modelData.label
                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    Layout.minimumWidth: 0
                    checkable: true
                    checked: isSel
                    variant: "tonal"
                    size: "xs"
                    label: modelData.label
                    accessibleName: "Apply DNS preset " + modelData.label
                    onClicked: root.applyDnsPreset(modelData.label, modelData.dns)
                }
            }
        }
    }
}
