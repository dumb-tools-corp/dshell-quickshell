import QtQuick
import Quickshell
import ".."

// Bar Notification Bell & Do Not Disturb indicator.
// Left-click: toggle Notification Center. Right-click: toggle Do Not Disturb.
Rectangle {
    id: root

    property var parentBar: null
    property var notifications: parentBar ? parentBar.notifications : null
    property color fgColor: Theme.foreground
    property color mutedColor: Theme.color8
    property color hoverColor: Theme.subtleBgHover
    property bool textHalo: false
    property color haloColor: "transparent"
    property bool useScrim: false
    property color scrimColor: "transparent"
    property color scrimBorder: "transparent"

    readonly property bool isDnd: !!(notifications && notifications.dnd)
    readonly property int unread: notifications ? Number(notifications.unreadCount || 0) : 0
    readonly property bool isOpen: !!(notifications && notifications.centerOpen)
    property double _lastClosedAtMs: 0
    onIsOpenChanged: {
        if (!isOpen) _lastClosedAtMs = Date.now();
    }
    readonly property bool barHoverTarget: true
    readonly property bool isHovered: parentBar ? (parentBar.hoveredItem === root) : bellMouse.containsMouse

    width: (unread > 0 && !isDnd) ? Math.max(Theme.moduleWidth, bellRow.implicitWidth + 14) : Theme.moduleWidth
    height: Theme.barHeight
    radius: Theme.moduleRadius
    color: (isOpen || isHovered) ? root.hoverColor : "transparent"
    Accessible.role: Accessible.Button
    Accessible.name: isDnd ? "Notifications (Do Not Disturb)" : (unread > 0 ? (unread + " unread notifications") : "Notifications")

    Behavior on color { ColorAnimation { duration: Theme.durationFaster } }

    Rectangle {
        visible: root.useScrim && !root.isOpen && !root.isHovered
        anchors.centerIn: parent
        width: parent.width - 2
        height: Math.max(18, Theme.barHeight - 4)
        radius: Theme.moduleRadius
        color: root.scrimColor
        border.width: 1
        border.color: root.scrimBorder
        Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
    }

    Row {
        id: bellRow
        anchors.centerIn: parent
        spacing: 4

        Text {
            readonly property string bellGlyph: root.isDnd ? "bell-off" : (root.unread > 0 ? "bell-ring" : "bell")
            anchors.verticalCenter: parent.verticalCenter
            text: Theme.barIcon(bellGlyph)
            font.family: Theme.barIconFont
            font.pixelSize: Theme.fontSize
            color: root.isDnd ? Theme.warning : (root.unread > 0 ? Theme.primary : root.fgColor)
            style: Text.Normal
            Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
        }

        Text {
            visible: root.unread > 0 && !root.isDnd
            anchors.verticalCenter: parent.verticalCenter
            text: root.unread > 99 ? "99+" : String(root.unread)
            font.family: Theme.monoFontFamily
            font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
            font.bold: true
            color: Theme.primary
            style: Text.Normal
        }
    }

    // Subtle DND amber dot in corner when silenced
    Rectangle {
        visible: root.isDnd
        width: 5
        height: 5
        radius: Theme.moduleRadius
        color: Theme.warning
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 4
        anchors.rightMargin: 5
    }

    MouseArea {
        id: bellMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (mouse) => {
            if (root.parentBar) root.parentBar.activePopup = "";
            if (!root.notifications) {
                Quickshell.execDetached(["quickshell", "ipc", "call", "notifications",
                    mouse.button === Qt.RightButton ? "toggleDnd" : "toggleCenter"]);
                return;
            }
            if (mouse.button === Qt.RightButton) {
                root.notifications.dnd = !root.notifications.dnd;
                root.notifications.announce("Do Not Disturb", root.notifications.dnd ? "On" : "Off");
            } else {
                // Guard against HyprlandFocusGrab clearing the Notification Center right before
                // the same click reaches the bell module (which would otherwise immediately reopen it).
                if (!root.isOpen && (Date.now() - root._lastClosedAtMs) < 250) {
                    root._lastClosedAtMs = 0;
                    return;
                }
                root.notifications.toggleCenter();
            }
        }
    }
}
