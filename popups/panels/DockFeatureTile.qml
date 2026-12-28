import QtQuick
import QtQuick.Layouts
import "../.."

// Compact feature toggle card used in GeneralDockPage.qml.
Rectangle {
    id: fTile

    property string icon: "tune"
    property string title: ""
    property string subtitle: ""
    property bool active: false

    signal toggled()

    implicitHeight: 50
    radius: Theme.controlRadius
    color: fTile.active
        ? Theme.alpha(Theme.primary, 0.12)
        : (fHov.hovered ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow)
    border.width: 1
    border.color: fTile.active ? Theme.primary : Theme.outline_variant

    Behavior on color { ColorAnimation { duration: 110 } }
    Behavior on border.color { ColorAnimation { duration: 110 } }

    HoverHandler { id: fHov }

    MouseArea {
        anchors.fill: parent
        enabled: fTile.enabled
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: fTile.toggled()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 10

        M3Icon {
            icon: fTile.icon
            size: Theme.sf(15)
            color: fTile.active ? Theme.primary : Theme.on_surface_variant
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Text {
                Layout.fillWidth: true
                text: fTile.title
                color: fTile.active ? Theme.foreground : Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: fTile.active
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                text: fTile.subtitle
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                elide: Text.ElideRight
            }
        }

        M3Icon {
            icon: fTile.active ? "check" : "circle"
            size: Theme.sf(fTile.active ? 14 : 8)
            color: fTile.active ? Theme.primary : Theme.outline_variant
        }
    }
}
