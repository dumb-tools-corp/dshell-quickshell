import QtQuick
import QtQuick.Layouts
import ".."

// Modular Desktop Marquee, Magnetic Snap Guides & Floating Multi-Selection Toolbar
// extracted from Desktop.qml.
Item {
    id: overlay

    anchors.fill: parent
    z: 9975

    // Rubber-band marquee state
    property bool marqueeActive: false
    property real marqueeStartX: 0
    property real marqueeStartY: 0
    property real marqueeCurX: 0
    property real marqueeCurY: 0

    // Magnetic snap guide state
    property real snapGuideX: -1
    property real snapGuideY: -1
    property string snapBadgeText: ""
    property real snapBadgeX: 0
    property real snapBadgeY: 0

    // Multi-selection & live spacing state
    property int selectedCount: 0
    property int selectedWidgetCount: 0
    property var selectionBounds: ({ x: 0, y: 0, w: 0, h: 0 })
    property bool spacingDragging: false
    property string activeSpacingAxis: "h"
    property int activeSpacingPx: 16

    signal stackRequested()
    signal distributeRequested(string axis)
    signal beginSpacingRequested(string axis)
    signal updateSpacingRequested(int px)
    signal endSpacingRequested()
    signal alignRequested(string mode)
    signal removeSelectedRequested()
    signal clearSelectionRequested()

    // 1. Rubber-band marquee selection rectangle
    Rectangle {
        visible: overlay.marqueeActive
        x: Math.min(overlay.marqueeStartX, overlay.marqueeCurX)
        y: Math.min(overlay.marqueeStartY, overlay.marqueeCurY)
        width: Math.abs(overlay.marqueeCurX - overlay.marqueeStartX)
        height: Math.abs(overlay.marqueeCurY - overlay.marqueeStartY)
        radius: Theme.windowRounding
        color: Theme.alpha(Theme.primary, 0.14)
        border.width: 1
        border.color: Theme.primary
    }

    // 2. Live magnetic snap guide lines + coordinate badge (zero cost when idle)
    Item {
        anchors.fill: parent
        z: 15
        visible: overlay.snapGuideX >= 0 || overlay.snapGuideY >= 0 || overlay.snapBadgeText.length > 0

        Rectangle {
            visible: overlay.snapGuideX >= 0
            x: Math.round(overlay.snapGuideX)
            y: 0
            width: 1
            height: parent.height
            color: Theme.alpha(Theme.primary, 0.78)
        }
        Rectangle {
            visible: overlay.snapGuideY >= 0
            x: 0
            y: Math.round(overlay.snapGuideY)
            width: parent.width
            height: 1
            color: Theme.alpha(Theme.primary, 0.78)
        }
        Rectangle {
            visible: overlay.snapBadgeText.length > 0
            x: overlay.snapBadgeX
            y: overlay.snapBadgeY
            width: snapLbl.implicitWidth + 14
            height: 20
            radius: Theme.windowRounding
            color: Theme.alpha(Theme.surface, 0.94)
            border.width: 1
            border.color: Theme.primary
            Text {
                id: snapLbl
                anchors.centerIn: parent
                text: overlay.snapBadgeText
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
            }
        }
    }

    // 3. Floating Multi-Selection Toolbar & Live Draggable Equal-Spacing Scrubber
    Rectangle {
        id: selectionBar
        visible: overlay.selectedCount >= 2 && !overlay.marqueeActive
        z: 17
        width: selRow.implicitWidth + 16
        height: 36
        x: Math.max(ShellState.desktopSafeLeft, Math.min(overlay.width - width - ShellState.desktopSafeRight, overlay.selectionBounds.x + overlay.selectionBounds.w / 2 - width / 2))
        y: {
            const topSafe = ShellState.desktopSafeTop;
            const maxY = overlay.height - height - ShellState.desktopSafeBottom;
            const above = overlay.selectionBounds.y - height - 10;
            if (above >= topSafe) return Math.min(maxY, above);
            return Math.max(topSafe, Math.min(maxY, overlay.selectionBounds.y + overlay.selectionBounds.h + 10));
        }
        radius: Theme.popupRadius
        color: Theme.alpha(Theme.surface, 0.96)
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor

        RowLayout {
            id: selRow
            anchors.centerIn: parent
            spacing: 6

            // Selection count badge
            BaseBadge {
                Layout.alignment: Qt.AlignVCenter
                text: overlay.selectedCount + " selected"
                appearance: "tint"
                tone: "brand"
            }

            // One-click Stack Selected Widgets (shown when 2+ widgets are selected)
            BaseButton {
                visible: overlay.selectedWidgetCount >= 2
                variant: "outlined"
                size: "xs"
                icon: "layers"
                label: "Stack"
                accessibleName: "Stack selected widgets"
                onClicked: overlay.stackRequested()
            }

            // One-click Equal Space Horizontal
            BaseButton {
                variant: "outlined"
                size: "xs"
                icon: "align-horizontal-space-between"
                label: "Space H"
                accessibleName: "Distribute selected items evenly horizontally"
                onClicked: overlay.distributeRequested("h")
            }

            // One-click Equal Space Vertical
            BaseButton {
                variant: "outlined"
                size: "xs"
                icon: "align-vertical-space-between"
                label: "Space V"
                accessibleName: "Distribute selected items evenly vertically"
                onClicked: overlay.distributeRequested("v")
            }

            // Live Draggable Equal-Spacing Handle (press & drag horizontally to scrub exact equal gap)
            Rectangle {
                id: dragGapControl
                Layout.preferredWidth: dragGapRow.implicitWidth + 16
                Layout.preferredHeight: Theme.controlHeightXs
                radius: Theme.controlRadius
                color: overlay.spacingDragging ? Theme.primary : (dragGapM.containsMouse ? Theme.alpha(Theme.primary, 0.25) : Theme.background)
                border.width: 1
                border.color: (overlay.spacingDragging || dragGapM.containsMouse) ? Theme.primary : Theme.outline

                Row {
                    id: dragGapRow
                    anchors.centerIn: parent
                    spacing: Theme.spaceXS

                    BaseIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: overlay.activeSpacingAxis === "h" ? "arrow-left-right" : "arrow-up-down"
                        size: Theme.sf(12)
                        color: overlay.spacingDragging ? Theme.on_primary : Theme.foreground
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Gap " + overlay.activeSpacingPx + "px"
                        color: overlay.spacingDragging ? Theme.on_primary : Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeCaption2
                        font.weight: Font.DemiBold
                    }
                }

                MouseArea {
                    id: dragGapM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.SizeHorCursor
                    property real startMouseX: 0
                    property int startGap: 16
                    onPressed: (mouse) => {
                        const pt = mapToItem(overlay, mouse.x, mouse.y);
                        startMouseX = pt.x;
                        overlay.beginSpacingRequested(overlay.activeSpacingAxis);
                        startGap = overlay.activeSpacingPx;
                    }
                    onPositionChanged: (mouse) => {
                        if (!overlay.spacingDragging) return;
                        const pt = mapToItem(overlay, mouse.x, mouse.y);
                        const delta = Math.round((pt.x - startMouseX) * 0.6);
                        overlay.updateSpacingRequested(startGap + delta);
                    }
                    onReleased: overlay.endSpacingRequested()
                    onCanceled: if (overlay.spacingDragging) overlay.endSpacingRequested()
                }
            }

            // Tidy Grid
            BaseIconButton {
                size: "xs"
                variant: "outlined"
                icon: "layout-dashboard"
                accessibleName: "Tidy selected items into a grid"
                onClicked: overlay.alignRequested("grid")
            }

            // Remove selected items from desktop (Delete / Backspace)
            BaseIconButton {
                size: "xs"
                variant: "outlined"
                icon: "trash-2"
                danger: true
                accessibleName: "Remove selected items from desktop"
                onClicked: overlay.removeSelectedRequested()
            }

            // Clear selection
            BaseIconButton {
                size: "xs"
                variant: "outlined"
                icon: "x"
                accessibleName: "Clear selection"
                onClicked: overlay.clearSelectionRequested()
            }
        }
    }
}
