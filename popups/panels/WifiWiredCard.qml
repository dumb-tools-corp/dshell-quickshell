import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Wired / Ethernet active connection card (always shown when connected, even if Wi-Fi is off).
Rectangle {
    id: root

    property int fontSizeMicro: Math.max(9, Math.round(9 * Config.fontScale))
    signal statusMessage(string message, bool isError)

    Layout.fillWidth: true
    visible: WifiState.wiredConnected
    implicitHeight: wiredCol.implicitHeight + 20
    radius: Config.cornerRadius
    color: Theme.surface_variant
    border.color: Theme.alpha(Theme.success, 0.55)
    border.width: 1

    ColumnLayout {
        id: wiredCol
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
                color: Theme.success
            }

            Text {
                text: Theme.icon("󰈀")
                font.family: Theme.iconFontFor("󰈀")
                font.pixelSize: Theme.fontSizeLarge
                color: Theme.success
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: WifiState.wiredConnection || "Wired Ethernet"
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.bold: true
                    color: Theme.foreground
                }

                Text {
                    Layout.fillWidth: true
                    text: {
                        const parts = [];
                        if (WifiState.wiredInterface) parts.push(WifiState.wiredInterface);
                        if (WifiState.wiredIp) parts.push(WifiState.wiredIp);
                        if (WifiState.wiredSpeed) parts.push(WifiState.wiredSpeed);
                        return parts.length > 0 ? parts.join("  ·  ") : "Connected via Ethernet";
                    }
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    color: Theme.on_surface_variant
                }
            }

            Rectangle {
                implicitWidth: 78
                implicitHeight: 24
                radius: Config.cornerRadius
                color: wiredDisMouse.containsMouse ? Theme.error : Theme.surface
                border.color: wiredDisMouse.containsMouse ? Theme.error : Theme.outline_variant
                border.width: 1
                Accessible.role: Accessible.Button
                Accessible.name: "Disconnect wired Ethernet"

                Text {
                    anchors.centerIn: parent
                    text: "Disconnect"
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSizeMicro
                    font.bold: true
                    color: wiredDisMouse.containsMouse ? Theme.on_error : Theme.foreground
                }

                MouseArea {
                    id: wiredDisMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        WifiState.disconnectWired();
                        root.statusMessage("Disconnecting wired interface…", false);
                    }
                }
            }
        }

        Text {
            visible: WifiState.wiredGateway.length > 0
            Layout.fillWidth: true
            text: "Gateway " + WifiState.wiredGateway + "  ·  Wired link active"
            font.family: Theme.fontFamily
            font.pixelSize: root.fontSizeMicro
            color: Theme.outline
        }
    }
}
