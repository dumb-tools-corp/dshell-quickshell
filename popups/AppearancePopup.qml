import QtQuick
import Quickshell
import ".."
import "./panels"

// Standalone Bar Appearance popup: fixed-height Wayland layer shell with GPU-animated PopupSurface.
// Opened via Bar Appearance module or `quickshell ipc call popup toggle appearance`.
PopupBase {
    id: root

    popupName: "appearance"
    readonly property int maxPopupWidth: Math.min(368, screen ? Math.max(280, screen.width - Theme.popupGapLeft - Theme.popupGapRight) : 368)
    readonly property int maxPopupHeight: Math.min(620, screen ? Math.max(240, screen.height - Theme.barHeight - 40) : 620)
    implicitWidth: maxPopupWidth
    implicitHeight: maxPopupHeight

    mask: Region {
        item: surfaceCard
    }

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        surfaceHeight: Math.min(root.maxPopupHeight, Math.max(180, panel.implicitHeight + 32))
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

            AppearancePanel {
                id: panel
                width: parent.width
                active: root.open
                onRequestDismiss: root.dismiss()
            }
        }
    }
}
