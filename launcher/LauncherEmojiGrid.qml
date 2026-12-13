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

    clip: true
    boundsBehavior: Flickable.StopAtBounds
    cellWidth: Math.floor(width / Math.max(1, Math.floor(width / 54)))
    cellHeight: 52
    onWidthChanged: gridView.colsChanged(Math.max(1, Math.floor(width / 54)))

    delegate: Item {
        id: cell
        required property var modelData
        required property int index
        width: gridView.cellWidth
        height: gridView.cellHeight

        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            radius: Theme.controlRadius
            color: cell.index === gridView.selectedIndex ? Theme.primaryContainer : "transparent"
            border.width: cell.index === gridView.selectedIndex ? 1 : 0
            border.color: Theme.alpha(Theme.primary, 0.6)
            Accessible.role: Accessible.Button
            Accessible.name: String(cell.modelData.title || cell.modelData.glyph || "Emoji")
            Text {
                anchors.centerIn: parent
                text: cell.modelData.glyph
                font.pixelSize: Math.max(20, Math.round(26 * Config.fontScale))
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
