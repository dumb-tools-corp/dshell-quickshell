import QtQuick
import QtQuick.Layouts
import "../.."

// Material 3 Expressive Active Connected Wi-Fi Hero Card with QR share and Disconnect pills.
M3Card {
    id: card

    required property var panel
    readonly property var root: card.panel

    visible: WifiState.connectedNetwork !== null
    variant: "filled"
    padding: 14
    spacing: 8
    color: Theme.surfaceContainerLow
    border.width: Theme.expressive ? 0 : 1
    border.color: Theme.outline_variant

    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        Rectangle {
            Layout.preferredWidth: 38
            Layout.preferredHeight: 38
            radius: Theme.radiusPill
            color: Theme.primaryContainer

            M3Icon {
                anchors.centerIn: parent
                icon: WifiState.signalGlyph(WifiState.signalStrength)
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
                text: WifiState.ssid
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                font.bold: true
                color: Theme.foreground
            }

            Text {
                Layout.fillWidth: true
                text: {
                    const parts = ["Connected", "Signal " + Math.round(WifiState.signalStrength * 100) + "%"];
                    if (WifiState.wifiIp) parts.push(WifiState.wifiIp);
                    if (WifiState.wifiDev) parts.push(WifiState.wifiDev.name);
                    return parts.join(" · ");
                }
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: card.root.fontSizeMicro
                color: Theme.on_surface_variant
            }
        }

        M3Button {
            variant: (card.root.qrOpen && card.root.qrTargetConn === "") ? "filled" : "outlined"
            size: "xs"
            icon: "qr_code_2"
            label: "QR"
            accessibleName: "Show Wi-Fi QR code"
            onClicked: card.root.toggleQr("")
        }

        M3Button {
            variant: "outlined"
            size: "xs"
            icon: "link_off"
            label: "Disconnect"
            accessibleName: "Disconnect Wi-Fi"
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
