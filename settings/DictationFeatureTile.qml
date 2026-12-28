import QtQuick
import QtQuick.Layouts
import ".."

// Compact feature toggle card used in SettingsDictationPane.qml.
Rectangle {
    id: dTile

    property string icon: "tune"
    property string title: ""
    property string subtitle: ""
    property bool active: false

    signal toggled()

    implicitHeight: 50
    radius: Theme.appControlRadius
    color: dTile.active
        ? Theme.alpha(Theme.primary, 0.12)
        : (dHov.hovered ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow)
    border.width: 1
    border.color: dTile.active ? Theme.primary : Theme.outline_variant

    Behavior on color { ColorAnimation { duration: 110 } }
    Behavior on border.color { ColorAnimation { duration: 110 } }

    HoverHandler { id: dHov }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: dTile.toggled()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 10

        M3Icon {
            icon: dTile.icon
            size: Theme.sf(15)
            color: dTile.active ? Theme.primary : Theme.on_surface_variant
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Text {
                Layout.fillWidth: true
                text: dTile.title
                color: dTile.active ? Theme.foreground : Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: dTile.active
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                text: dTile.subtitle
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                elide: Text.ElideRight
            }
        }

        M3Icon {
            icon: dTile.active ? "check" : "circle"
            size: Theme.sf(dTile.active ? 14 : 8)
            color: dTile.active ? Theme.primary : Theme.outline_variant
        }
    }
}
