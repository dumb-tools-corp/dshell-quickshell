import QtQuick
import QtQuick.Layouts
import "../.."

// Base UI Quick Wi-Fi Tools row (equal-width pills), shown while no Wi-Fi network is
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
    BaseButton {
        fillWidth: true
        Layout.preferredWidth: 0
        Layout.minimumWidth: 0
        variant: "tonal"
        size: "sm"
        checkable: true
        checked: toolsRow.root.hiddenOpen
        icon: "wifi"
        label: "Hidden Network"
        accessibleName: "Join hidden Wi-Fi network"
        onClicked: toolsRow.toggleHiddenRequested()
    }

    BaseButton {
        visible: toolsRow.showPortal
        fillWidth: true
        Layout.preferredWidth: 0
        Layout.minimumWidth: 0
        variant: "filled"
        size: "sm"
        icon: "globe"
        label: "Open Captive Portal"
        accessibleName: "Open Captive Portal"
        onClicked: WifiState.openCaptivePortal()
    }

    BaseButton {
        visible: toolsRow.showExtend
        fillWidth: true
        Layout.preferredWidth: 0
        Layout.minimumWidth: 0
        variant: "tonal"
        size: "sm"
        enabled: !WifiState.hotspotBusy
        icon: "radio"
        label: WifiState.hotspotBusy ? "Extending…" : "Extend Wi-Fi"
        accessibleName: "Extend current Wi-Fi range"
        onClicked: toolsRow.extendWifiRequested()
    }

    BaseButton {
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
