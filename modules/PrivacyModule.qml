import QtQuick
import ".."

// Live privacy indicator (auto-hides at width 0 when nothing accesses hardware).
Item {
    id: root

    property var parentBar: null
    property color fgColor: Theme.foreground
    property color hoverColor: Theme.subtleBgHover
    property bool hovered: false

    readonly property bool active: !!parentBar && parentBar.activePopup === "privacy"

    visible: PrivacyMonitor.anyActive || root.active
    implicitWidth: root.visible ? dotRow.implicitWidth + 14 : 0
    implicitHeight: Theme.barHeight
    width: visible ? implicitWidth : 0
    height: implicitHeight

    Accessible.role: Accessible.Button
    Accessible.name: "Privacy indicators: " + PrivacyMonitor.tooltipText

    Component.onCompleted: PrivacyMonitor.acquirePolling()
    Component.onDestruction: PrivacyMonitor.releasePolling()

    Rectangle {
        anchors.fill: parent
        radius: Theme.moduleRadius
        color: (root.hovered || root.active) ? root.hoverColor : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
    }

    Row {
        id: dotRow
        anchors.centerIn: parent
        spacing: 5

        Rectangle {
            visible: PrivacyMonitor.micActive
            anchors.verticalCenter: parent.verticalCenter
            width: 8
            height: 8
            radius: Theme.moduleRadius
            color: Theme.warning
        }

        Rectangle {
            visible: PrivacyMonitor.cameraActive
            anchors.verticalCenter: parent.verticalCenter
            width: 8
            height: 8
            radius: Theme.moduleRadius
            color: Theme.success
        }

        Rectangle {
            visible: PrivacyMonitor.screenActive
            anchors.verticalCenter: parent.verticalCenter
            width: 8
            height: 8
            radius: Theme.moduleRadius
            color: Theme.primary
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: root.hovered = true
        onExited: root.hovered = false
        onClicked: {
            PrivacyMonitor.refresh();
            if (root.parentBar && typeof root.parentBar.togglePopup === "function")
                root.parentBar.togglePopup("privacy");
            else if (root.parentBar)
                root.parentBar.activePopup = root.parentBar.activePopup === "privacy" ? "" : "privacy";
        }
    }
}
