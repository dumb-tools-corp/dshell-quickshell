import QtQuick
import QtQuick.Layouts
import ".."

// Base UI Menu container
// Elevated surface container with 6px radius and crisp 1px popup border.
Rectangle {
    id: root

    property int padding: 4
    property int spacing: 1
    default property alias content: menuCol.data

    implicitWidth: Math.max(168, menuCol.implicitWidth + padding * 2)
    implicitHeight: menuCol.implicitHeight + padding * 2
    radius: Theme.popupRadius
    clip: true
    color: Theme.bg1
    border.width: Theme.strokeThin
    border.color: Theme.popupBorderColor

    ColumnLayout {
        id: menuCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.padding
        spacing: root.spacing
    }
}
