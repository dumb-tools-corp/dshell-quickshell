import QtQuick
import QtQuick.Layouts
import "../.."

// Material 3 Expressive Quick Wi-Fi Tools row (equal-width pills), shown while no Wi-Fi network is
// connected. When connected, the same tools live as icon buttons in WifiConnectedCard's action row.
RowLayout {
    id: toolsRow

    required property var panel
    readonly property var root: toolsRow.panel

    signal toggleHiddenRequested()
    signal toggleHotspotRequested()
    signal extendWifiRequested()

    readonly property bool showPortal: WifiState.captivePortal
    readonly property bool showExtend: !WifiState.captivePortal && !WifiState.hotspotActive
        && WifiState.isConnected && WifiState.hotspotSupportsConcurrent
    readonly property bool showHotspot: !WifiState.captivePortal && !WifiState.hotspotActive

    Layout.fillWidth: true
    spacing: 8

    // ---- Full-width labelled pills (disconnected state) ----
    M3Button {
        fillWidth: true
        Layout.preferredWidth: 0
        Layout.minimumWidth: 0
        variant: "tonal"
        size: "sm"
        checkable: true
        checked: toolsRow.root.hiddenOpen
        icon: "wifi_find"
        label: "Hidden Network"
        accessibleName: "Join hidden Wi-Fi network"
        onClicked: toolsRow.toggleHiddenRequested()
    }

    M3Button {
        visible: toolsRow.showPortal
        fillWidth: true
        Layout.preferredWidth: 0
        Layout.minimumWidth: 0
        variant: "filled"
        size: "sm"
        icon: "captive_portal"
        label: "Open Captive Portal"
        accessibleName: "Open Captive Portal"
        onClicked: WifiState.openCaptivePortal()
    }

    M3Button {
        visible: toolsRow.showExtend
        fillWidth: true
        Layout.preferredWidth: 0
        Layout.minimumWidth: 0
        variant: "tonal"
        size: "sm"
        enabled: !WifiState.hotspotBusy
        icon: "wifi_tethering"
        label: WifiState.hotspotBusy ? "Extending…" : "Extend Wi-Fi"
        accessibleName: "Extend current Wi-Fi range"
        onClicked: toolsRow.extendWifiRequested()
    }

    M3Button {
        visible: toolsRow.showHotspot
        fillWidth: true
        Layout.preferredWidth: 0
        Layout.minimumWidth: 0
        variant: "tonal"
        size: "sm"
        checkable: true
        checked: toolsRow.root.hotspotOpen
        icon: "router"
        label: "Start Hotspot"
        accessibleName: "Create Wi-Fi hotspot"
        onClicked: toolsRow.toggleHotspotRequested()
    }
}
