import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Wired / Ethernet active connection card (always shown when connected, even if Wi-Fi is off).
BaseCard {
    id: root

    property int fontSizeMicro: Math.max(9, Math.round(9 * Config.fontScale))
    signal statusMessage(string message, bool isError)

    visible: WifiState.wiredConnected
    variant: "elevated"
    padding: 14
    spacing: 8

    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        Rectangle {
            Layout.preferredWidth: 38
            Layout.preferredHeight: 38
            radius: Theme.radiusPill
            color: Theme.primaryContainer

            BaseIcon {
                anchors.centerIn: parent
                icon: "network"
                size: Theme.sf(18)
                filled: true
                color: Theme.on_primary_container
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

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

        BaseButton {
            variant: "outlined"
            size: "xs"
            icon: "unlink"
            label: "Disconnect"
            accessibleName: "Disconnect wired Ethernet"
            onClicked: {
                WifiState.disconnectWired();
                root.statusMessage("Disconnecting wired interface…", false);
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
