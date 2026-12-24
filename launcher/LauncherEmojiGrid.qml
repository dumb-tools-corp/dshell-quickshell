import QtQuick
import ".."

// Emoji picker GridView extracted from Launcher.qml.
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
            radius: cell.cur ? Theme.shapeMedium : Theme.controlRadius
            color: cell.cur ? Theme.primaryContainer : ((gridView.hoverArmed && cellHover.hovered) ? Theme.alpha(Theme.foreground, 0.05) : "transparent")
            border.width: cell.cur ? 1 : 0
            border.color: Theme.alpha(Theme.primary, 0.6)
            scale: cellPress.pressed ? 0.92 : (cell.cur ? 1.03 : 1.0)
            transformOrigin: Item.Center
            Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
            Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
            Behavior on scale { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
            Accessible.role: Accessible.Button
            Accessible.name: String(cell.modelData.title || cell.modelData.glyph || "Emoji")
            Text {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: cell.cur ? 0 : 0
                text: cell.modelData.glyph
                font.pixelSize: Math.max(34, Math.round(42 * Config.fontScale))
                scale: cellBg.scale
            }
            MouseArea {
                id: cellPress
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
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
