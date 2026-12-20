import QtQuick
import QtQuick.Layouts
import "../.."

// Quick Wi-Fi Tools button row: Join Hidden Network & Start Hotspot toggles
// (extracted from WifiPanel.qml).
RowLayout {
    id: toolsRow

    required property var panel
    readonly property var root: toolsRow.panel

    signal toggleHiddenRequested()
    signal toggleHotspotRequested()
    signal extendWifiRequested()

    Layout.fillWidth: true
    spacing: 6

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 28
        radius: Config.cornerRadius
        color: toolsRow.root.hiddenOpen ? Theme.alpha(Theme.primary, 0.18)
             : (hidBtnM.containsMouse ? Theme.surface_variant : Theme.surface)
        border.width: 1
        border.color: toolsRow.root.hiddenOpen ? Theme.primary : Theme.outline_variant
        Accessible.role: Accessible.Button
        Accessible.name: "Join hidden Wi-Fi network"

        Text {
            anchors.centerIn: parent
            text: "Hidden Network"
            font.family: Theme.fontFamily; font.pixelSize: toolsRow.root.fontSizeMicro; font.bold: toolsRow.root.hiddenOpen
            color: toolsRow.root.hiddenOpen ? Theme.primary : Theme.foreground
        }

        MouseArea {
            id: hidBtnM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: toolsRow.toggleHiddenRequested()
        }
    }

    Rectangle {
        visible: !WifiState.hotspotActive && WifiState.isConnected && WifiState.hotspotSupportsConcurrent
        Layout.fillWidth: true
        implicitHeight: 28
        radius: Config.cornerRadius
        opacity: WifiState.hotspotBusy ? 0.65 : 1.0
        color: extBtnM.containsMouse ? Theme.surface_variant : Theme.surface
        border.width: 1
        border.color: Theme.outline_variant
        Accessible.role: Accessible.Button
        Accessible.name: "Extend current Wi-Fi range"

        Text {
            anchors.centerIn: parent
            text: WifiState.hotspotBusy ? "Extending…" : "Extend Wi-Fi"
            font.family: Theme.fontFamily; font.pixelSize: toolsRow.root.fontSizeMicro; font.bold: false
            color: Theme.foreground
        }

        MouseArea {
            id: extBtnM
            anchors.fill: parent
            enabled: !WifiState.hotspotBusy
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: toolsRow.extendWifiRequested()
        }
    }

    Rectangle {
        visible: !WifiState.hotspotActive
        Layout.fillWidth: true
        implicitHeight: 28
        radius: Config.cornerRadius
        color: toolsRow.root.hotspotOpen ? Theme.alpha(Theme.warning, 0.18)
             : (hsBtnM.containsMouse ? Theme.surface_variant : Theme.surface)
        border.width: 1
        border.color: toolsRow.root.hotspotOpen ? Theme.warning : Theme.outline_variant
        Accessible.role: Accessible.Button
        Accessible.name: "Create Wi-Fi hotspot"

        Text {
            anchors.centerIn: parent
            text: "Start Hotspot"
            font.family: Theme.fontFamily; font.pixelSize: toolsRow.root.fontSizeMicro; font.bold: toolsRow.root.hotspotOpen
            color: toolsRow.root.hotspotOpen ? Theme.warning : Theme.foreground
        }

        MouseArea {
            id: hsBtnM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: toolsRow.toggleHotspotRequested()
        }
    }
}
