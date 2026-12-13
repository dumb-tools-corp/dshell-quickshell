import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."
import "../popups"

// Lazy-loaded popup host & shared hover tooltip overlay extracted from Bar.qml.
Item {
    id: host

    required property var barWindow
    required property var cornerHotspot

    component PopupSlot: LazyLoader {
        required property string name
        activeAsync: host.barWindow.activePopup === name || host.barWindow.isPopupClosing(name)
        onActiveChanged: if (!active) Qt.callLater(gc)
    }

    PopupSlot {
        name: "wifi"
        WifiPopup {
            parentBar: host.barWindow
            anchorItem: host.barWindow.moduleItem("net") || host.cornerHotspot
            open: host.barWindow.activePopup === "wifi"
        }
    }

    PopupSlot {
        name: "volume"
        VolumePopup {
            parentBar: host.barWindow
            anchorItem: host.barWindow.moduleItem("vol") || host.cornerHotspot
            open: host.barWindow.activePopup === "volume"
        }
    }

    PopupSlot {
        name: "bluetooth"
        BluetoothPopup {
            parentBar: host.barWindow
            anchorItem: host.barWindow.moduleItem("bt") || host.cornerHotspot
            open: host.barWindow.activePopup === "bluetooth"
        }
    }

    PopupSlot {
        name: "battery"
        BatteryPopup {
            parentBar: host.barWindow
            anchorItem: host.barWindow.moduleItem("bat") || host.cornerHotspot
            open: host.barWindow.activePopup === "battery"
        }
    }

    PopupSlot {
        name: "traymenu"
        TrayMenuPopup {
            parentBar: host.barWindow
            anchorItem: host.barWindow.trayAnchor
            open: host.barWindow.activePopup === "traymenu"
        }
    }

    PopupSlot {
        name: "calendar"
        CalendarPopup {
            parentBar: host.barWindow
            anchorItem: host.barWindow.moduleItem("clock") || host.cornerHotspot
            open: host.barWindow.activePopup === "calendar"
        }
    }

    PopupSlot {
        name: "settings"
        SettingsPopup {
            parentBar: host.barWindow
            anchorItem: host.barWindow.moduleItem("settings") || host.barWindow.moduleItem("bat") || host.cornerHotspot
            open: host.barWindow.activePopup === "settings"
        }
    }

    PopupSlot {
        name: "appearance"
        AppearancePopup {
            parentBar: host.barWindow
            anchorItem: host.barWindow.moduleItem("appearance") || host.cornerHotspot
            open: host.barWindow.activePopup === "appearance"
        }
    }

    PopupSlot {
        name: "power"
        PowerPopup {
            parentBar: host.barWindow
            anchorItem: host.barWindow.moduleItem("settings") || host.cornerHotspot
            open: host.barWindow.activePopup === "power"
        }
    }

    // Shared bar icon hover tooltip (lazy-loaded, non-interactive click-through overlay)
    LazyLoader {
        active: host.barWindow.tooltipVisible && host.barWindow.tooltipAnchor !== null && host.barWindow.tooltipText.length > 0

        PanelWindow {
            id: tooltipWin
            screen: host.barWindow.screen
            anchors {
                top: host.barWindow.isSidebar ? true : !host.barWindow.isBottom
                bottom: host.barWindow.isSidebar ? false : host.barWindow.isBottom
                left: host.barWindow.isSidebar ? !host.barWindow.isRightSidebar : true
                right: host.barWindow.isSidebar ? host.barWindow.isRightSidebar : false
            }
            margins.top: {
                if (host.barWindow.isSidebar) {
                    const p = host.barWindow.tooltipAnchor ? host.barWindow.tooltipAnchor.mapToItem(null, 0, 0) : Qt.point(0, 0);
                    return Math.max(8, Math.round(p.y + (host.barWindow.tooltipAnchor ? host.barWindow.tooltipAnchor.height / 2 : 0) - implicitHeight / 2));
                }
                return host.barWindow.isBottom ? 0 : (host.barWindow.margins.top + host.barWindow.height + Theme.popupGapTop);
            }
            margins.bottom: (host.barWindow.isSidebar || !host.barWindow.isBottom) ? 0 : (host.barWindow.margins.bottom + host.barWindow.height + Theme.popupGapBottom)
            margins.left: {
                if (host.barWindow.isSidebar) return host.barWindow.isRightSidebar ? 0 : (host.barWindow.margins.left + host.barWindow.width + Theme.popupGapLeft);
                if (!host.barWindow.tooltipAnchor) return Theme.popupGapLeft;
                const p = host.barWindow.tooltipAnchor.mapToItem(null, 0, 0);
                const screenW = host.barWindow.width + host.barWindow.margins.left + host.barWindow.margins.right;
                const desired = p.x + host.barWindow.margins.left + host.barWindow.tooltipAnchor.width / 2 - implicitWidth / 2;
                return Math.round(Math.max(Theme.popupGapLeft, Math.min(screenW - implicitWidth - Theme.popupGapRight, desired)));
            }
            margins.right: (host.barWindow.isSidebar && host.barWindow.isRightSidebar) ? (host.barWindow.margins.right + host.barWindow.width + Theme.popupGapRight) : 0

            readonly property int contentW: Math.min(280, Math.ceil(tipMeasure.implicitWidth))
            implicitWidth: contentW + 20
            implicitHeight: Math.ceil(tipText.implicitHeight) + 14
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-tooltip"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            Text { id: tipMeasure; visible: false; text: host.barWindow.tooltipText; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }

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
                    text: host.barWindow.tooltipText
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
