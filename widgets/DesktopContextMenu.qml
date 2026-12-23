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

    readonly property real menuIconWidth: Math.max(20, Math.ceil(Theme.sf(15) * 1.25))
    readonly property var rowLabels: {
        const out = [
            { text: "Add folder to Desktop…", bold: true },
            { text: "Customize widgets…", bold: true }
        ];
        if (menu.undoCount > 0) out.push({ text: "Undo layout (" + menu.undoCount + ")", bold: true });
        if (menu.hasStacks) {
            out.push({ text: "Equalize stack sizes", bold: false });
            out.push({ text: "Unstack all widgets", bold: false });
        }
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
                readonly property real fittedWidth: Math.ceil(menuMetrics.widest + menu.menuIconWidth + 46)
                readonly property real maxMenuWidth: Math.max(160, menuWin.width - 24)
                width: Math.min(maxMenuWidth, Math.max(180, fittedWidth))
                height: menuColumn.implicitHeight + 16
                x: Math.max(12, Math.min(menu.anchorX, menuWin.width - width - 12))
                y: Math.max(Config.barHeight + Config.barMargin + 8, Math.min(menu.anchorY, menuWin.height - height - 12))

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
                    anchors.margins: 8
                    spacing: 2

                    MenuRow {
                        icon: "folder_open"
                        label: "Add folder to Desktop…"
                        accent: true
                        onClicked: menu.addFolderRequested()
                    }

                    MenuRow {
                        icon: "widgets"
                        label: "Customize widgets…"
                        accent: true
                        onClicked: menu.pickerRequested()
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Theme.alpha(Theme.outline_variant, 0.7)
                    }

                    MenuRow {
                        visible: menu.undoCount > 0
                        icon: "undo"
                        label: "Undo layout (" + menu.undoCount + ")"
                        toneColor: Theme.warning
                        onClicked: menu.undoRequested()
                    }

                    MenuRow {
                        visible: menu.hasStacks
                        icon: "auto_awesome"
                        label: "Equalize stack sizes"
                        onClicked: menu.equalizeStacksRequested()
                    }

                    MenuRow {
                        visible: menu.hasStacks
                        icon: "layers_clear"
                        label: "Unstack all widgets"
                        onClicked: menu.unstackAllRequested()
                    }

                    Rectangle {
                        visible: menu.undoCount > 0 || menu.hasStacks
                        width: parent.width
                        height: 1
                        color: Theme.alpha(Theme.outline_variant, 0.7)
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
                        icon: "edit"
                        label: "Edit config files in editor"
                        muted: true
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

        width: parent ? parent.width : 200
        height: 36
        radius: Theme.controlRadius
        color: mRow.isHovered
            ? (mRow.accent ? Theme.primaryContainer : Theme.surfaceContainerHigh)
            : "transparent"
        Behavior on color { ColorAnimation { duration: 75; easing.type: Easing.OutCubic } }
        Accessible.role: Accessible.MenuItem
        Accessible.name: mRow.label

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 10

            M3Icon {
                Layout.preferredWidth: menu.menuIconWidth
                icon: mRow.icon
                size: Theme.sf(15)
                color: mRow.toneColor.a > 0 ? mRow.toneColor
                     : (mRow.accent ? Theme.primary
                     : (mRow.muted ? Theme.on_surface_variant : Theme.foreground))
            }

            Text {
                Layout.fillWidth: true
                text: mRow.label
                elide: Text.ElideRight
                color: mRow.toneColor.a > 0 ? mRow.toneColor
                     : (mRow.accent ? Theme.primary
                     : (mRow.muted ? Theme.on_surface_variant : Theme.foreground))
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: mRow.accent || mRow.toneColor.a > 0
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
