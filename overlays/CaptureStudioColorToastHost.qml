import QtQuick
import Quickshell

// Owns the color-picker result toast and its interactions.
Item {
    id: host
    required property var studio

    visible: false
    width: 0
    height: 0

    LazyLoader {
        id: colorToastLoader
        active: host.studio.colorToastVisible

        CaptureColorToast {
            targetScreen: host.studio.targetScreen
            pickedColor: host.studio.pickedColor
            recentColors: host.studio.recentColors
            onCopyRequested: (val, tag) => host.studio.copyColorValue(val, tag)
            onSelectSwatch: (entry) => { host.studio.pickedColor = entry; }
            onPickAgainRequested: {
                host.studio.colorToastVisible = false;
                host.studio.startCapture("color", false);
            }
            onDismissed: host.studio.colorToastVisible = false
            onHoverChanged: (hov) => {
                host.studio.colorToastHovered = hov;
                if (!hov && host.studio.colorToastVisible) host.studio.restartColorToastTimer();
            }
        }
    }
}
