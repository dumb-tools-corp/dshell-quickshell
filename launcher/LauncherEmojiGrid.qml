import QtQuick
import ".."

// Emoji picker GridView extracted from Launcher.qml.
GridView {
    id: gridView
    property int selectedIndex: 0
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

        Rectangle {
            anchors.fill: parent
            anchors.margins: 3
            radius: Theme.controlRadius
            color: cell.index === gridView.selectedIndex ? Theme.primaryContainer : "transparent"
            border.width: cell.index === gridView.selectedIndex ? 1 : 0
            border.color: Theme.alpha(Theme.primary, 0.6)
            Accessible.role: Accessible.Button
            Accessible.name: String(cell.modelData.title || cell.modelData.glyph || "Emoji")
            Text {
                anchors.centerIn: parent
                text: cell.modelData.glyph
                font.pixelSize: Math.max(34, Math.round(42 * Config.fontScale))
            }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPositionChanged: gridView.itemHovered(cell.index)
                onClicked: (m) => {
                    gridView.itemHovered(cell.index);
                    if (m.button === Qt.RightButton) {
                        gridView.itemContextRequested(cell.index);
                    } else {
                        gridView.itemActivated(cell.modelData);
                    }
                }
            }
        }
    }
}
