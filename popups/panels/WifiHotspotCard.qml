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
    function resetEditEye() { settingsDrawer.resetEye(); }
    Layout.fillWidth: true
    visible: WifiState.hotspotActive
    implicitHeight: hsActiveCol.implicitHeight + 28
    radius: Theme.cardRadius
    color: Theme.surfaceContainerLow
    border.color: Theme.outline_variant
    border.width: Theme.expressive ? 0 : 1

    ColumnLayout {
        id: hsActiveCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 14
        spacing: 8

        // Row 1: Hotspot icon + full SSID + compact QR / Settings / Stop actions
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            M3Icon {
                icon: "wifi_tethering"
                size: Theme.sf(16)
                color: Theme.primary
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

            M3Button {
                variant: (root.qrOpen && root.qrTargetConn === WifiState.hotspotName) ? "filled" : "outlined"
                size: "xs"
                icon: "qr_code_2"
                label: "QR"
                accessibleName: "Show hotspot QR code"
                onClicked: root.toggleQr(WifiState.hotspotName)
            }

            M3IconButton {
                icon: "tune"
                variant: root.hotspotSettingsOpen ? "filled" : "outlined"
                buttonSize: 28
                iconSize: Theme.sf(14)
                accessibleName: root.hotspotSettingsOpen ? "Close hotspot settings" : "Open hotspot settings"
                onClicked: root.openHotspotSettings()
            }

            M3Button {
                variant: "outlined"
                size: "xs"
                icon: "wifi_off"
                label: WifiState.hotspotBusy ? "Working…" : "Stop"
                enabled: !WifiState.hotspotBusy
                accessibleName: "Stop Wi-Fi hotspot"
                onClicked: {
                    root.setStatus("Stopping hotspot…", false);
                    WifiState.stopHotspot();
                }
            }
        }

        // Row 2: Mode badge + upstream source (clean single line, no duplication)
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                implicitWidth: hsBadgeLbl.implicitWidth + 10
                implicitHeight: 18
                radius: Theme.radiusPill
                color: Theme.primaryContainer
                border.width: 0

                Text {
                    id: hsBadgeLbl
                    anchors.centerIn: parent
                    text: WifiState.extendingWifi ? "EXTENDING" : (WifiState.hotspotConcurrent ? "CONCURRENT" : "HOTSPOT")
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(8, root.fontSizeMicro - 1)
                    font.bold: true
                    font.letterSpacing: 0.6
                    color: Theme.primary
                }
            }

            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: {
                    if (WifiState.isConnected && WifiState.wiredConnected)
                        return "Wired + " + WifiState.ssid;
                    if (WifiState.extendingWifi)
                        return "via " + WifiState.ssid;
                    if (WifiState.wiredConnected)
                        return "via " + (WifiState.wiredConnection || WifiState.wiredInterface || "Ethernet");
                    return "Local AP";
                }
                font.family: Theme.fontFamily
                font.pixelSize: root.fontSizeMicro
                color: Theme.on_surface_variant
            }
        }

        // Row 3: Live connection metadata line (clients · gateway IP · channel/band · interface)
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
            color: Theme.outline
        }

        // Row 4: Framed quick password peek & copy bar (when settings drawer is closed)
        Rectangle {
            visible: !root.hotspotSettingsOpen && WifiState.hotspotPassword.length > 0
            Layout.fillWidth: true
            implicitHeight: 28
            radius: Theme.shapeSmall
            color: Theme.surface
            border.width: 1
            border.color: Theme.outline_variant

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 4
                spacing: 6

                M3Icon {
                    icon: "key"
                    size: Theme.sf(13)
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
                    implicitWidth: 22
                    implicitHeight: 20
                    radius: Theme.shapeSmall
                    color: hsPeekM.containsMouse ? Theme.surface_variant : "transparent"
                    Accessible.role: Accessible.Button
                    Accessible.name: root.hotspotShowPass ? "Hide hotspot password" : "Show hotspot password"
                    M3Icon {
                        anchors.centerIn: parent
                        icon: root.hotspotShowPass ? "visibility_off" : "visibility"
                        size: Theme.sf(13)
                        color: hsPeekM.containsMouse ? Theme.foreground : Theme.on_surface_variant
                    }
                    MouseArea {
                        id: hsPeekM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root.hotspotShowPass = !root.hotspotShowPass
                    }
                }

                Rectangle {
                    implicitWidth: 22
                    implicitHeight: 20
                    radius: Theme.shapeSmall
                    color: hsCopyM.containsMouse ? Theme.primary : "transparent"
                    Accessible.role: Accessible.Button
                    Accessible.name: "Copy hotspot password"
                    M3Icon {
                        anchors.centerIn: parent
                        icon: "content_copy"
                        size: Theme.sf(12)
                        color: hsCopyM.containsMouse ? Theme.on_primary : Theme.on_surface_variant
                    }
                    MouseArea {
                        id: hsCopyM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root.copyWifiPassword(WifiState.hotspotPassword, "Copied hotspot password")
                    }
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

                    M3Icon {
                        icon: "devices"
                        size: Theme.sf(12)
                        color: Theme.primary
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
