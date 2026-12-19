import QtQuick
import QtQuick.Layouts
import ".."

// Modular Right-Click Desktop Context Menu (chromeless, M3 Expressive + Brutalist).
Rectangle {
    id: menu

    property bool hasStacks: false
    property int undoCount: 0
    property var hoveredRow: null

    onVisibleChanged: if (!visible) hoveredRow = null

    signal addFolderRequested()
    signal undoRequested()
    signal equalizeStacksRequested()
    signal unstackAllRequested()
    signal pickerRequested()
    signal toggleAutoHideRequested()
    signal wallpaperRequested()
    signal openConfigRequested()
    signal editConfigFilesRequested()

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
        out.push({ text: Config.autoHideBar ? "Pin bar" : "Auto-hide bar", bold: false });
        out.push({ text: "Change wallpaper…", bold: false });
        out.push({ text: "Control Center…", bold: false });
        out.push({ text: "Edit config files in editor", bold: false });
        return out;
    }
    readonly property real fittedWidth: Math.ceil(menuMetrics.widest + menu.menuIconWidth + 46)
    readonly property real maxMenuWidth: parent ? Math.max(140, parent.width - 24) : 360

    z: 100200
    width: Math.min(menu.maxMenuWidth, Math.max(140, menu.fittedWidth))
    height: menuColumn.implicitHeight + 16
    radius: Theme.popupRadius
    color: Theme.isExpressive ? Theme.surfaceContainer : Theme.surface
    border.width: Theme.popupBorderWidth
    border.color: Theme.popupBorderColor
    Accessible.role: Accessible.PopupMenu
    Accessible.name: "Desktop context menu"

    ContextMenuMetrics {
        id: menuMetrics
        labels: menu.rowLabels
        pixelSize: Theme.fontSizeSmall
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

        MenuRow {
            icon: Config.autoHideBar ? "vertical_align_top" : "vertical_align_bottom"
            label: Config.autoHideBar ? "Pin bar" : "Auto-hide bar"
            onClicked: menu.toggleAutoHideRequested()
        }

        Rectangle {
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
            label: "Control Center…"
            onClicked: menu.openConfigRequested()
        }

        MenuRow {
            icon: "edit"
            label: "Edit config files in editor"
            muted: true
            onClicked: menu.editConfigFilesRequested()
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

        width: menuColumn.width
        height: 36
        radius: Theme.controlRadius
        color: mRow.isHovered
            ? (mRow.accent ? Theme.primaryContainer : Theme.surfaceContainerHigh)
            : "transparent"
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
                     : (mRow.accent ? (mRow.isHovered && Theme.isExpressive ? Theme.on_primary_container : Theme.primary)
                     : (mRow.muted ? Theme.on_surface_variant : Theme.foreground))
            }

            Text {
                Layout.fillWidth: true
                text: mRow.label
                elide: Text.ElideRight
                color: mRow.toneColor.a > 0 ? mRow.toneColor
                     : (mRow.accent ? (mRow.isHovered && Theme.isExpressive ? Theme.on_primary_container : Theme.primary)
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
