import QtQuick
import Quickshell
import ".."
import "./panels"

// Bar Network popup: fixed-height Wayland layer shell with GPU-animated PopupSurface
// so live Wi-Fi scans, QR reveal/collapse, and password prompts glide smoothly with zero resize jitter.
PopupBase {
    id: root

    popupName: "wifi"
    readonly property int maxPopupHeight: Math.min(620, screen ? Math.max(240, screen.height - Theme.barHeight - 40) : 620)
    implicitWidth: Math.min(368, screen ? Math.max(280, screen.width - Theme.popupGapLeft - Theme.popupGapRight) : 368)
    implicitHeight: maxPopupHeight
    escapeCloses: !panel.hasPrompt

    Shortcut {
        sequence: "Escape"
        enabled: root.open && root.visible && panel.hasPrompt
        onActivated: panel.cancelActiveForm()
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
        animateHeight: root.open && root._animShown && !panel.qrAnimating
        clip: true

        Flickable {
            id: popupFlick
            anchors.fill: parent
            anchors.margins: 14
            contentWidth: width
            contentHeight: panel.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            onContentHeightChanged: {
                const maxY = Math.max(0, contentHeight - height);
                if (contentY > maxY) contentY = maxY;
            }
            onHeightChanged: {
                const maxY = Math.max(0, contentHeight - height);
                if (contentY > maxY) contentY = maxY;
            }

            WifiPanel {
                id: panel
                width: parent.width
                active: root.open
            }
        }
    }
}
