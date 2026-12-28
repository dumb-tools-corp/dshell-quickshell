import QtQuick
import Quickshell
import ".."
import "./panels"

// Bar Battery popup: fixed-height Wayland layer shell with GPU-animated PopupSurface.
PopupBase {
    id: root

    popupName: "battery"
    readonly property int maxPopupWidth: Math.min(382, screen ? Math.max(280, screen.width - Theme.popupGapLeft - Theme.popupGapRight) : 382)
    readonly property int maxPopupHeight: Math.min(640, screen ? Math.max(240, screen.height - Theme.barHeight - 40) : 640)
    implicitWidth: maxPopupWidth
    implicitHeight: maxPopupHeight

    mask: Region {
        item: surfaceCard
    }

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        contentHeight: panel.implicitHeight
        contentPadding: 16
        maxSurfaceHeight: root.maxPopupHeight
        animateHeight: root.open && root._animShown
        clip: true

        Flickable {
            anchors.fill: parent
            anchors.margins: 16
            contentWidth: width
            contentHeight: panel.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            BatteryPanel {
                id: panel
                width: parent.width
                active: root.open
            }
        }
    }
}
