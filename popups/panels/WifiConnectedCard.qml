import QtQuick
import QtQuick.Layouts
import "../.."

// Material 3 Expressive Active Connected Wi-Fi Hero Card with QR share, quick-tool icon buttons
// (Hidden Network, Extend Wi-Fi, Start Hotspot) and Disconnect in a single action row.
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
            Layout.preferredWidth: 40
            Layout.preferredHeight: 40
            radius: Theme.radiusPill
            color: Theme.primaryContainer

            M3Icon {
                anchors.centerIn: parent
                icon: WifiState.signalGlyph(WifiState.signalStrength)
                size: Theme.sf(19)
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
                    const parts = ["Connected", Math.round(WifiState.signalStrength * 100) + "%"];
                    if (WifiState.wifiIp) parts.push(WifiState.wifiIp);
                    return parts.join(" · ");
                }
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: card.root.fontSizeMicro
                color: Theme.on_surface_variant
            }
        }
    }

    // Share QR · Hidden Network · [Captive Portal] · [Extend Wi-Fi] · [Start Hotspot] · Disconnect
    // Every visible button is separated by an equal flexible spacer, so gaps stay uniform.
    RowLayout {
        id: actionRow
        Layout.fillWidth: true
        spacing: 0

        readonly property bool showPortal: WifiState.captivePortal
        readonly property bool showExtend: !WifiState.captivePortal && !WifiState.hotspotActive
            && WifiState.isConnected && WifiState.hotspotSupportsConcurrent
        readonly property bool showHotspot: !WifiState.captivePortal && !WifiState.hotspotActive

        M3Button {
            variant: (card.root.qrOpen && card.root.qrTargetConn === "") ? "filled" : "tonal"
            size: "xs"
            icon: "qr_code_2"
            label: "Share QR"
            accessibleName: "Show Wi-Fi QR code"
            onClicked: card.root.toggleQr("")
        }

        Item { Layout.fillWidth: true; Layout.minimumWidth: 6 }

        M3IconButton {
            variant: "tonal"
            buttonSize: 28
            iconSize: Theme.sf(13)
            checkable: true
            checked: card.root.hiddenOpen
            icon: "wifi_find"
            accessibleName: "Join hidden Wi-Fi network"
            onClicked: card.root.toggleHiddenForm()
        }

        Item { visible: actionRow.showPortal; Layout.fillWidth: true; Layout.minimumWidth: 6 }

        M3IconButton {
            visible: actionRow.showPortal
            variant: "filled"
            buttonSize: 28
            iconSize: Theme.sf(13)
            icon: "captive_portal"
            accessibleName: "Open Captive Portal"
            onClicked: WifiState.openCaptivePortal()
        }

        Item { visible: actionRow.showExtend; Layout.fillWidth: true; Layout.minimumWidth: 6 }

        M3IconButton {
            visible: actionRow.showExtend
            variant: "tonal"
            buttonSize: 28
            iconSize: Theme.sf(13)
            enabled: !WifiState.hotspotBusy
            opacity: enabled ? 1 : 0.5
            icon: "wifi_tethering"
            accessibleName: WifiState.hotspotBusy ? "Extending Wi-Fi…" : "Extend current Wi-Fi range"
            onClicked: card.root.startExtendWifi()
        }

        Item { visible: actionRow.showHotspot; Layout.fillWidth: true; Layout.minimumWidth: 6 }

        M3IconButton {
            visible: actionRow.showHotspot
            variant: "tonal"
            buttonSize: 28
            iconSize: Theme.sf(13)
            checkable: true
            checked: card.root.hotspotOpen
            icon: "router"
            accessibleName: "Create Wi-Fi hotspot"
            onClicked: card.root.toggleHotspotForm()
        }

        Item { Layout.fillWidth: true; Layout.minimumWidth: 6 }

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
