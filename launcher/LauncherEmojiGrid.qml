import QtQuick
import QtQuick.Controls
import ".."

// Base UI emoji picker GridView extracted from Launcher.qml.
GridView {
    id: gridView
    property int selectedIndex: 0
    property bool hoverArmed: true
    signal colsChanged(int cols)
    signal itemHovered(int index)
    signal itemActivated(var item)
    signal itemContextRequested(int index)

    readonly property int targetCellWidth: 74
    readonly property int colCount: Math.max(1, Math.floor(width / targetCellWidth))

    clip: true
    boundsBehavior: Flickable.StopAtBounds
    cellWidth: Math.floor(width / colCount)
    cellHeight: 72
    ScrollBar.vertical: BaseScrollBar {}
    onColCountChanged: gridView.colsChanged(colCount)
    Component.onCompleted: gridView.colsChanged(colCount)

    delegate: Item {
        id: cell
        required property var modelData
        required property int index
        width: gridView.cellWidth
        height: gridView.cellHeight

        readonly property bool cur: cell.index === gridView.selectedIndex

        Rectangle {
            id: cellBg
            anchors.fill: parent
            anchors.margins: 3
            radius: Theme.launcherControlRadius
            color: {
                if (cellPress.pressed) return Theme.subtleBgPressed;
                if (cell.cur) return Theme.subtleBgSelected;
                if (gridView.hoverArmed && cellHover.hovered) return Theme.subtleBgHover;
                return Theme.subtleBg;
            }
            border.width: cell.cur ? Theme.strokeThin : 0
            border.color: cell.cur ? Theme.compoundBrandStroke : "transparent"
            scale: cellPress.pressed ? 0.94 : (cell.cur ? 1.03 : 1.0)
            transformOrigin: Item.Center
            Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }
            Behavior on border.color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
            Behavior on scale { NumberAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }
            Accessible.role: Accessible.Button
            Accessible.name: String(cell.modelData.title || cell.modelData.glyph || "Emoji")
            Text {
                anchors.centerIn: parent
                text: cell.modelData.glyph
                font.pixelSize: Math.max(34, Math.round(42 * Config.fontScale))
                scale: cellBg.scale
            }
            MouseArea {
                id: cellPress
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: if (gridView.hoverArmed) gridView.itemHovered(cell.index)
                onClicked: (m) => {
                    gridView.itemHovered(cell.index);
                    if (m.button === Qt.RightButton) {
                        gridView.itemContextRequested(cell.index);
                    } else {
                        gridView.itemActivated(cell.modelData);
                    }
                }
            }
            HoverHandler { id: cellHover }
        }
    }
}
