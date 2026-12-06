import QtQuick
import ".."

BarIconModule {
    id: netMod

    popupName: "wifi"
    glyph: WifiState.networkIcon
    glyphColor: (WifiState.hasInternet || WifiState.hotspotActive) ? fgColor : mutedColor
    tooltipText: WifiState.tooltipText
    onClicked: togglePopup()

    // Subtle VPN / Tailscale indicator dot in top-right corner when a tunnel is active.
    Rectangle {
        visible: WifiState.anyVpnActive
        width: 5
        height: 5
        radius: Config.cornerRadius
        color: Theme.success
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 4
        anchors.rightMargin: 5
    }

    // Subtle Hotspot active indicator dot in bottom-right corner when broadcasting an AP.
    Rectangle {
        visible: WifiState.hotspotActive
        width: 5
        height: 5
        radius: Config.cornerRadius
        color: Theme.warning
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.bottomMargin: 4
        anchors.rightMargin: 5
    }
}
