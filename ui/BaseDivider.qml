import QtQuick
import QtQuick.Layouts
import ".."

// Base UI hairline divider (horizontal or vertical, with optional inset).
Item {
    id: root

    property bool subtle: false
    property bool vertical: false
    property int inset: 0

    Layout.fillWidth: !vertical
    Layout.fillHeight: vertical
    implicitWidth: vertical ? Theme.strokeThin : 0
    implicitHeight: vertical ? 20 : Theme.strokeThin

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.vertical ? 0 : root.inset
        anchors.rightMargin: root.vertical ? 0 : root.inset
        anchors.topMargin: root.vertical ? root.inset : 0
        anchors.bottomMargin: root.vertical ? root.inset : 0
        color: root.subtle ? Theme.stroke3 : Theme.stroke2
    }
}
