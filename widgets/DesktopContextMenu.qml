import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

// Modular Right-Click Desktop Context Menu hosted in a dedicated Overlay PanelWindow
// so it always renders above windows, dismisses cleanly on outside click / Escape,
// and repositions seamlessly on a new right-click.
Scope {
    id: menu

    property var targetScreen: null
    property bool open: false
    property real anchorX: 0
    property real anchorY: 0
    property bool hasStacks: false
    property int undoCount: 0
    property var hoveredRow: null
    property bool _closing: false
    property bool _shown: false

    signal dismissed()
    signal repositionRequested(real gx, real gy)
    signal addFolderRequested()
    signal undoRequested()
    signal equalizeStacksRequested()
    signal unstackAllRequested()
    signal pickerRequested()
    signal wallpaperRequested()
    signal openConfigRequested()
    signal editConfigFilesRequested()

    Timer {
        id: closeTimer
        interval: 100
        repeat: false
        onTriggered: menu._closing = false
    }

    onOpenChanged: {
        if (open) {
            closeTimer.stop();
            menu._closing = false;
            menu.hoveredRow = null;
            Qt.callLater(() => { if (menu.open) menu._shown = true; });
        } else {
            menu.hoveredRow = null;
            menu._shown = false;
            menu._closing = true;
            closeTimer.restart();
        }
    }

    readonly property real menuIconWidth: 16
    readonly property var rowLabels: {
        const out = [
            { text: "Add folder to Desktop…", bold: true },
            { text: "Customize widgets…", bold: true }
        ];
        if (menu.undoCount > 0) out.push({ text: "Undo layout (" + menu.undoCount + ")", bold: true });
        out.push({ text: "Change wallpaper…", bold: false });
        out.push({ text: "Settings…", bold: false });
        out.push({ text: "Edit config files in editor", bold: false });
        return out;
    }

    ContextMenuMetrics {
        id: menuMetrics
        labels: (menu.open || menu._closing) ? menu.rowLabels : []
        pixelSize: Theme.fontSizeSmall
    }

    LazyLoader {
        active: menu.open || menu._closing

        PanelWindow {
            id: menuWin
            screen: menu.targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-desktop-menu"
            WlrLayershell.keyboardFocus: menu.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            property real animProgress: menu._shown ? 1.0 : 0.0
            Behavior on animProgress {
                NumberAnimation {
                    duration: menu._shown ? 115 : 80
                    easing.type: Easing.OutCubic
                }
            }

            Shortcut {
                sequence: "Escape"
                enabled: menu.open && menuWin.visible
                onActivated: menu.dismissed()
            }

            HyprlandFocusGrab {
                windows: [menuWin]
                active: menu.open && menuWin.visible
                onCleared: menu.dismissed()
            }

            // Full-screen backdrop: left-click closes, right-click repositions cleanly
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: (mouse) => {
                    if (mouse.button === Qt.RightButton) {
                        menu.repositionRequested(mouse.x, mouse.y);
                    } else {
                        menu.dismissed();
                    }
                }
            }

            Rectangle {
                id: card
                readonly property real fittedWidth: Math.ceil(menuMetrics.widest + menu.menuIconWidth + 40)
                readonly property real maxMenuWidth: Math.max(160, menuWin.width - 24)
                width: Math.min(maxMenuWidth, Math.max(172, fittedWidth))
                height: menuColumn.implicitHeight + 8
                readonly property var _clamped: ShellGeometry.clampContextMenu(menu.anchorX, menu.anchorY, width, height, menuWin.width, menuWin.height)
                x: _clamped.x
                y: _clamped.y

                opacity: menuWin.animProgress
                scale: 0.96 + 0.04 * menuWin.animProgress
                transformOrigin: Item.TopLeft
                radius: Theme.popupRadius
                color: Theme.surface
                border.width: Theme.popupBorderWidth
                border.color: Theme.popupBorderColor
                Accessible.role: Accessible.PopupMenu
                Accessible.name: "Desktop context menu"

                // Absorb clicks on card padding/separators so they don't fall through to backdrop
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                }

                Column {
                    id: menuColumn
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: 1

                    MenuRow {
                        icon: "folder-open"
                        label: "Add folder to Desktop…"
                        onClicked: menu.addFolderRequested()
                    }

                    MenuRow {
                        icon: "layout-grid"
                        label: "Customize widgets…"
                        onClicked: menu.pickerRequested()
                    }

                    Item {
                        width: parent.width
                        height: 9
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 1
                            color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.09 : 0.08)
                        }
                    }

                    MenuRow {
                        visible: menu.undoCount > 0
                        icon: "undo-2"
                        label: "Undo layout (" + menu.undoCount + ")"
                        toneColor: Theme.warning
                        onClicked: menu.undoRequested()
                    }

                    Item {
                        visible: menu.undoCount > 0
                        width: parent.width
                        height: 9
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 1
                            color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.09 : 0.08)
                        }
                    }

                    MenuRow {
                        icon: "wallpaper"
                        label: "Change wallpaper…"
                        onClicked: menu.wallpaperRequested()
                    }

                    MenuRow {
                        icon: "settings"
                        label: "Settings…"
                        onClicked: menu.openConfigRequested()
                    }

                    MenuRow {
                        icon: "pencil"
                        label: "Edit config files in editor"
                        onClicked: menu.editConfigFilesRequested()
                    }
                }
            }
        }
    }

    component MenuRow: Rectangle {
        id: mRow
        property string icon: ""
        property string label: ""
        property bool accent: false
        property bool muted: false
        property color toneColor: "transparent"
        signal clicked()

        readonly property bool isHovered: menu.hoveredRow === mRow

        width: parent ? parent.width : 190
        height: 28
        radius: Theme.controlRadius
        color: rowMa.pressed ? Theme.subtleBgPressed : (mRow.isHovered ? Theme.subtleBgHover : "transparent")
        Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }
        Accessible.role: Accessible.MenuItem
        Accessible.name: mRow.label

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: 8

            BaseIcon {
                Layout.preferredWidth: menu.menuIconWidth
                icon: mRow.icon
                size: Theme.sf(14)
                color: mRow.toneColor.a > 0 ? mRow.toneColor
                     : (mRow.isHovered ? Theme.fg1 : Theme.fg2)
            }

            Text {
                Layout.fillWidth: true
                text: mRow.label
                elide: Text.ElideRight
                color: mRow.toneColor.a > 0 ? mRow.toneColor
                     : (mRow.isHovered ? Theme.fg1 : Theme.fg2)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        MouseArea {
            id: rowMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: menu.hoveredRow = mRow
            onExited: if (menu.hoveredRow === mRow) menu.hoveredRow = null
            onClicked: mRow.clicked()
        }
    }
}
