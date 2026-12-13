import QtQuick
import QtQuick.Layouts
import ".."

// Rounded card container used to group related settings inside panels.
Rectangle {
    id: root
    default property alias content: cardCol.data
    property int spacing: 8

    Layout.fillWidth: true
    implicitHeight: cardCol.implicitHeight + 16
    radius: Theme.cardRadius
    color: Theme.surfaceContainerHigh
    border.width: 1
    border.color: Theme.outline_variant

    ColumnLayout {
        id: cardCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 10
        anchors.topMargin: 8
        anchors.bottomMargin: 8
        spacing: root.spacing
    }
}
