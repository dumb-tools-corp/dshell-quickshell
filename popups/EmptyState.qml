import QtQuick
import QtQuick.Layouts
import ".."

// Centered empty or disabled-radio placeholder shared by Wi-Fi and Bluetooth panels.
Item {
    id: root

    property string glyph: ""
    property string title: ""
    property string subtitle: ""

    Layout.fillWidth: true
    Layout.preferredHeight: 112

    Column {
        anchors.centerIn: parent
        spacing: 6

        M3Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            icon: root.glyph
            size: Theme.sf(28)
            color: Theme.color7
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.title
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            font.bold: true
            color: Theme.color7
        }

        Text {
            visible: root.subtitle.length > 0
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.subtitle
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            color: Theme.outline
        }
    }
}
