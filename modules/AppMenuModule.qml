import QtQuick
import QtQuick.Layouts
import ".."

// Global app-menu bar module (#10): shows the focused app's short name plus a
// subtle menu indicator; clicking toggles the "appmenu" popup on the bar.
Rectangle {
    id: root

    property var parentBar: null
    property string popupName: "appmenu"
    property color fgColor: Theme.foreground
    property color hoverColor: Theme.subtleBgHover
    property bool textHalo: false
    property color haloColor: "transparent"
    property bool useScrim: false
    property color scrimColor: "transparent"
    property color scrimBorder: "transparent"

    readonly property bool barHoverTarget: true
    readonly property bool isHovered: parentBar ? (parentBar.hoveredItem === root) : mouseArea.containsMouse
    readonly property bool isActive: !!parentBar && parentBar.activePopup === popupName
    readonly property string appLabel: AppMenu.activeAppLabel.length > 0 ? AppMenu.activeAppLabel : "No App"
    readonly property bool hasMenu: AppMenu.flattenedItems.length > 0

    height: Theme.barHeight
    width: labelRow.implicitWidth + 18
    color: (isHovered || isActive) ? root.hoverColor : "transparent"
    radius: Theme.moduleRadius
    Accessible.role: Accessible.Button
    Accessible.name: "App menu for " + appLabel

    Rectangle {
        visible: root.useScrim && !root.isHovered && !root.isActive
        anchors.centerIn: parent
        width: parent.width - 4
        height: Math.max(18, Theme.barHeight - 4)
        radius: Theme.moduleRadius
        color: root.scrimColor
        border.width: 1
        border.color: root.scrimBorder
        Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
    }

    RowLayout {
        id: labelRow
        anchors.centerIn: parent
        spacing: 3

        Text {
            Layout.maximumWidth: 130
            text: root.appLabel
            elide: Text.ElideRight
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: root.isActive
            color: root.isActive ? Theme.primary : root.fgColor
            opacity: AppMenu.activeAppLabel.length > 0 ? 1.0 : 0.55
        }

        Text {
            text: Theme.barIcon("chevron-down")
            font.family: Theme.barIconFont
            font.pixelSize: Theme.sf(11)
            color: root.isActive ? Theme.primary : root.fgColor
            opacity: 0.65
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (!parentBar) return;
            AppMenu.refresh();
            parentBar.activePopup = (parentBar.activePopup === root.popupName ? "" : root.popupName);
        }
    }
}
