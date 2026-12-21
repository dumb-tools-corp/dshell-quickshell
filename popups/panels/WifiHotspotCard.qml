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
    implicitHeight: hsActiveCol.implicitHeight + 20
    radius: Config.cornerRadius
    color: Theme.surface_variant
    border.color: Theme.alpha(Theme.primary, 0.55)
    border.width: 1

    ColumnLayout {
        id: hsActiveCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 10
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

            Rectangle {
                implicitWidth: 44
                implicitHeight: 24
                radius: Config.cornerRadius
                color: (root.qrOpen && root.qrTargetConn === WifiState.hotspotName)
                    ? Theme.primary
                    : (hsQrM.containsMouse ? Theme.surface_variant : Theme.surface)
                border.width: 1
                border.color: (root.qrOpen && root.qrTargetConn === WifiState.hotspotName)
                    ? Theme.primary
                    : Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: "Show hotspot QR code"
                RowLayout {
                    anchors.centerIn: parent
                    spacing: 3
                    M3Icon {
                        icon: "qr_code_2"
                        size: Theme.sf(12)
                        color: (root.qrOpen && root.qrTargetConn === WifiState.hotspotName) ? Theme.on_primary : Theme.foreground
                    }
                    Text {
                        text: "QR"
                        font.family: Theme.fontFamily
                        font.pixelSize: root.fontSizeMicro
                        font.bold: true
                        color: (root.qrOpen && root.qrTargetConn === WifiState.hotspotName) ? Theme.on_primary : Theme.foreground
                    }
                }
                MouseArea {
                    id: hsQrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleQr(WifiState.hotspotName)
                }
            }

            Rectangle {
                implicitWidth: 26
                implicitHeight: 24
                radius: Config.cornerRadius
                color: root.hotspotSettingsOpen
                    ? Theme.primary
                    : (hsGearM.containsMouse ? Theme.surface_variant : Theme.surface)
                border.width: 1
                border.color: root.hotspotSettingsOpen ? Theme.primary : Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: root.hotspotSettingsOpen ? "Close hotspot settings" : "Open hotspot settings"
                M3Icon {
                    anchors.centerIn: parent
                    icon: "tune"
                    size: Theme.sf(13)
                    color: root.hotspotSettingsOpen ? Theme.on_primary : Theme.foreground
                }
                MouseArea {
                    id: hsGearM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.openHotspotSettings()
                }
            }

            Rectangle {
                implicitWidth: WifiState.hotspotBusy ? 62 : 46
                implicitHeight: 24
                radius: Config.cornerRadius
                opacity: WifiState.hotspotBusy ? 0.65 : 1.0
                color: hsMouse.containsMouse ? Theme.error : Theme.surface
                border.width: 1
                border.color: hsMouse.containsMouse ? Theme.error : Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: "Stop Wi-Fi hotspot"
                Text {
                    anchors.centerIn: parent
                    text: WifiState.hotspotBusy ? "Working…" : "Stop"
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSizeMicro
                    font.bold: true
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

        // Row 2: Mode badge + upstream source (clean single line, no duplication)
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                implicitWidth: hsBadgeLbl.implicitWidth + 10
                implicitHeight: 18
                radius: Config.cornerRadius
                color: Theme.alpha(Theme.primary, 0.16)
                border.width: 1
                border.color: Theme.alpha(Theme.primary, 0.5)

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
            radius: Config.cornerRadius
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
                    radius: Config.cornerRadius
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
                    radius: Config.cornerRadius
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
