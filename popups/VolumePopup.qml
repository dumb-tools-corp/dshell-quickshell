import QtQuick
import Quickshell
import ".."
import "./panels"

// Bar Audio popup: fixed-height Wayland layer shell with GPU-animated PopupSurface.
PopupBase {
    id: root

    popupName: "volume"
    escapeCloses: panel.page === ""
    readonly property int maxPopupWidth: Math.min(356, screen ? Math.max(280, screen.width - Theme.popupGapLeft - Theme.popupGapRight) : 356)
    readonly property int maxPopupHeight: Math.min(620, screen ? Math.max(240, screen.height - Theme.barHeight - 40) : 620)
    implicitWidth: maxPopupWidth
    implicitHeight: maxPopupHeight

    Shortcut {
        sequence: "Escape"
        enabled: root.open && root.visible && panel.page !== ""
        onActivated: panel.goBack()
    }

    Shortcut {
        sequence: "Backspace"
        enabled: root.open && root.visible && panel.page !== ""
        onActivated: panel.goBack()
    }

    mask: Region {
        item: surfaceCard
    }

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        contentHeight: panel.implicitHeight
        contentPadding: 14
        maxSurfaceHeight: root.maxPopupHeight
        animateHeight: root.open && root._animShown
        clip: true

        Flickable {
            anchors.fill: parent
            anchors.margins: 14
            contentWidth: width
            contentHeight: panel.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            AudioPanel {
                id: panel
                width: parent.width
                active: root.open
                onRequestDismiss: root.dismiss()
            }
        }
    }
}
