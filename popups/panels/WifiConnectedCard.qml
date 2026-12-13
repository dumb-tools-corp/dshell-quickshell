import QtQuick
import QtQuick.Layouts
import "../.."

// Active connected Wi-Fi network card with QR share and Disconnect action
// (extracted from WifiPanel.qml).
Rectangle {
    id: card

    required property var panel
    readonly property var root: card.panel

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
                color: (card.root.qrOpen && card.root.qrTargetConn === "") ? Theme.primary : (qrBtnM.containsMouse ? Theme.surface_variant : Theme.surface)
                border.color: (card.root.qrOpen && card.root.qrTargetConn === "") ? Theme.primary : Theme.outline_variant
                border.width: 1
                Accessible.role: Accessible.Button
                Accessible.name: "Show Wi-Fi QR code"

                Text {
                    anchors.centerIn: parent
                    text: "󰐲 QR"
                    font.family: Theme.fontFamily
                    font.pixelSize: card.root.fontSizeMicro
                    font.bold: true
                    color: (card.root.qrOpen && card.root.qrTargetConn === "") ? Theme.on_primary : Theme.foreground
                }

                MouseArea {
                    id: qrBtnM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.root.toggleQr("")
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
                    font.pixelSize: card.root.fontSizeMicro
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
                            card.root.setStatus("Disconnected from " + name, false);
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
            font.pixelSize: card.root.fontSizeMicro
            color: Theme.on_surface_variant
        }
    }
}
