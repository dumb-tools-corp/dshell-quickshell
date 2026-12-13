import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Active Hotspot card with live connected clients, QR share, password copy & inline AP settings.
Rectangle {
    id: activeHotspotCard

    required property var panel
    readonly property var root: activeHotspotCard.panel
    property alias hsEditSsidField: settingsDrawer.hsEditSsidField
    property alias hsEditPwField: settingsDrawer.hsEditPwField
    Layout.fillWidth: true
    visible: WifiState.hotspotActive
    implicitHeight: hsActiveCol.implicitHeight + 20
    radius: Config.cornerRadius
    color: Theme.surface_variant
    border.color: Theme.alpha(Theme.warning, 0.55)
    border.width: 1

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
                text: Theme.icon("󰀂")
                font.family: Theme.iconFontFor("󰀂")
                font.pixelSize: Theme.fontSizeLarge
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
                    text: Theme.icon("󰒓")
                    font.family: Theme.iconFontFor("󰒓"); font.pixelSize: Theme.fontSizeSmall + 2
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
                text: Theme.icon("󰌾")
                font.family: Theme.iconFontFor("󰌾")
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
                    text: Theme.icon(root.hotspotShowPass ? "󰈉" : "󰈈")
                    color: Theme.on_surface_variant
                    font.family: Theme.iconFontFor(root.hotspotShowPass ? "󰈉" : "󰈈")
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
                    text: Theme.icon("󰆏")
                    color: hsCopyM.containsMouse ? Theme.on_warning : Theme.foreground
                    font.family: Theme.iconFontFor("󰆏")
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
                        text: Theme.icon("󰄜")
                        font.family: Theme.iconFontFor("󰄜")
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
        WifiHotspotSettingsDrawer {
            id: settingsDrawer
            panel: activeHotspotCard.panel
        }
    }
}
