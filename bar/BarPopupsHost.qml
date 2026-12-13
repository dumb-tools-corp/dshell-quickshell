import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."
import "../popups"

// Lazy-loaded popup host & shared hover tooltip overlay extracted from Bar.qml.
Item {
    id: host

    required property var parentBarWindow
    required property var cornerHotspot

    component PopupSlot: LazyLoader {
        required property string name
        activeAsync: host.parentBarWindow.activePopup === name || host.parentBarWindow.isPopupClosing(name)
        onActiveChanged: if (!active) Qt.callLater(gc)
    }

    PopupSlot {
        name: "wifi"
        WifiPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("net") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "wifi"
        }
    }

    PopupSlot {
        name: "volume"
        VolumePopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("vol") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "volume"
        }
    }

    PopupSlot {
        name: "bluetooth"
        BluetoothPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("bt") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "bluetooth"
        }
    }

    PopupSlot {
        name: "battery"
        BatteryPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("bat") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "battery"
        }
    }

    PopupSlot {
        name: "traymenu"
        TrayMenuPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.trayAnchor
            open: host.parentBarWindow.activePopup === "traymenu"
        }
    }

    PopupSlot {
        name: "calendar"
        CalendarPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("clock") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "calendar"
        }
    }

    PopupSlot {
        name: "settings"
        SettingsPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("settings") || host.parentBarWindow.moduleItem("bat") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "settings"
        }
    }

    PopupSlot {
        name: "appearance"
        AppearancePopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("appearance") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "appearance"
        }
    }

    PopupSlot {
        name: "power"
        PowerPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("settings") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "power"
        }
    }

    // Shared bar icon hover tooltip (lazy-loaded, non-interactive click-through overlay)
    LazyLoader {
        active: host.parentBarWindow.tooltipVisible && host.parentBarWindow.tooltipAnchor !== null && host.parentBarWindow.tooltipText.length > 0

        PanelWindow {
            id: tooltipWin
            screen: host.parentBarWindow.screen
            anchors {
                top: host.parentBarWindow.isSidebar ? true : !host.parentBarWindow.isBottom
                bottom: host.parentBarWindow.isSidebar ? false : host.parentBarWindow.isBottom
                left: host.parentBarWindow.isSidebar ? !host.parentBarWindow.isRightSidebar : true
                right: host.parentBarWindow.isSidebar ? host.parentBarWindow.isRightSidebar : false
            }
            margins.top: {
                if (host.parentBarWindow.isSidebar) {
                    const p = host.parentBarWindow.tooltipAnchor ? host.parentBarWindow.tooltipAnchor.mapToItem(null, 0, 0) : Qt.point(0, 0);
                    return Math.max(8, Math.round(p.y + (host.parentBarWindow.tooltipAnchor ? host.parentBarWindow.tooltipAnchor.height / 2 : 0) - implicitHeight / 2));
                }
                return host.parentBarWindow.isBottom ? 0 : (host.parentBarWindow.margins.top + host.parentBarWindow.height + Theme.popupGapTop);
            }
            margins.bottom: (host.parentBarWindow.isSidebar || !host.parentBarWindow.isBottom) ? 0 : (host.parentBarWindow.margins.bottom + host.parentBarWindow.height + Theme.popupGapBottom)
            margins.left: {
                if (host.parentBarWindow.isSidebar) return host.parentBarWindow.isRightSidebar ? 0 : (host.parentBarWindow.margins.left + host.parentBarWindow.width + Theme.popupGapLeft);
                if (!host.parentBarWindow.tooltipAnchor) return Theme.popupGapLeft;
                const p = host.parentBarWindow.tooltipAnchor.mapToItem(null, 0, 0);
                const screenW = host.parentBarWindow.width + host.parentBarWindow.margins.left + host.parentBarWindow.margins.right;
                const desired = p.x + host.parentBarWindow.margins.left + host.parentBarWindow.tooltipAnchor.width / 2 - implicitWidth / 2;
                return Math.round(Math.max(Theme.popupGapLeft, Math.min(screenW - implicitWidth - Theme.popupGapRight, desired)));
            }
            margins.right: (host.parentBarWindow.isSidebar && host.parentBarWindow.isRightSidebar) ? (host.parentBarWindow.margins.right + host.parentBarWindow.width + Theme.popupGapRight) : 0

            readonly property int contentW: Math.min(280, Math.ceil(tipMeasure.implicitWidth))
            implicitWidth: contentW + 20
            implicitHeight: Math.ceil(tipText.implicitHeight) + 14
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-tooltip"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            Text { id: tipMeasure; visible: false; text: host.parentBarWindow.tooltipText; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }

            Rectangle {
                anchors.fill: parent
                radius: Theme.cardRadius
                color: Theme.alpha(Theme.surfaceContainerHigh, 0.96)
                border.width: Theme.popupBorderWidth
                border.color: Theme.popupBorderColor

                Text {
                    id: tipText
                    anchors.centerIn: parent
                    width: tooltipWin.contentW
                    text: host.parentBarWindow.tooltipText
                    wrapMode: Text.WordWrap
                    lineHeight: 1.25
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.foreground
                }
            }
        }
    }
}
