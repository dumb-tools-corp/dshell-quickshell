import QtQuick
import Quickshell
import ".."
import "./panels"

// Standalone Bar Power popup (opened via Super+Esc / `quickshell ipc call powermenu toggle`).
// Reuses the exact same PowerPanel component embedded inside SettingsPopup.
PopupBase {
    id: root

    popupName: "power"
    popupGravity: Edges.Bottom | Edges.Left
    readonly property int maxPopupWidth: Math.min(340, screen ? Math.max(260, screen.width - Theme.popupGapLeft - Theme.popupGapRight) : 340)
    readonly property int maxPopupHeight: Math.min(480, screen ? Math.max(220, screen.height - Theme.barHeight - 40) : 480)
    implicitWidth: maxPopupWidth
    implicitHeight: maxPopupHeight

    mask: Region {
        item: surfaceCard
    }

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        origin: root.isBottomBar ? Item.BottomRight : Item.TopRight
        surfaceHeight: Math.min(root.maxPopupHeight, Math.max(180, panel.implicitHeight + 28))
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

            PowerPanel {
                id: panel
                width: parent.width
                showBack: false
                active: root.open
                onRequestDismiss: root.dismiss()
            }
        }
    }
}
