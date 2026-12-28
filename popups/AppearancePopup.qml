import QtQuick
import Quickshell
import ".."
import "./panels"

// Standalone Bar Appearance popup: fixed-height Wayland layer shell with GPU-animated PopupSurface.
// Opened via Bar Appearance module or `quickshell ipc call popup toggle appearance`.
PopupBase {
    id: root

    popupName: "appearance"
    escapeCloses: panel.page === ""
    readonly property int maxPopupWidth: Math.min(368, screen ? Math.max(280, screen.width - Theme.popupGapLeft - Theme.popupGapRight) : 368)
    readonly property int maxPopupHeight: Math.min(620, screen ? Math.max(240, screen.height - Theme.barHeight - 40) : 620)
    implicitWidth: maxPopupWidth
    implicitHeight: maxPopupHeight

    mask: Region {
        item: surfaceCard
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.visible && panel.page !== "" && !panel.editingText
        onActivated: panel.goBack()
    }

    Shortcut {
        sequence: "Backspace"
        enabled: root.visible && panel.page !== "" && !panel.editingText
        onActivated: panel.goBack()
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
            id: apScroll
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
                onPageChanged: apScroll.contentY = 0
                onRequestDismiss: root.dismiss()
            }
        }
    }
}
