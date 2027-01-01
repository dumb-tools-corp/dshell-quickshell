import QtQuick
import QtQuick.Layouts
import "../.."

// Compact feature toggle card used in GeneralDockPage.qml.
Rectangle {
    id: fTile

    property string icon: "sliders-horizontal"
    property string title: ""
    property string subtitle: ""
    property bool active: false

    signal toggled()

    implicitHeight: 50
    radius: Theme.controlRadius
    color: fTile.active
        ? Theme.alpha(Theme.primary, 0.12)
        : (fHov.hovered ? Theme.subtleBgHover : Theme.cardBg)
    border.width: 1
    border.color: fTile.active ? Theme.primary : Theme.stroke2

    Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
    Behavior on border.color { ColorAnimation { duration: Theme.durationFaster } }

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

        BaseIcon {
            icon: fTile.icon
            size: Theme.sf(15)
            color: fTile.active ? Theme.primary : Theme.fg3
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Text {
                Layout.fillWidth: true
                text: fTile.title
                color: fTile.active ? Theme.fg1 : Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: fTile.active
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                text: fTile.subtitle
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                elide: Text.ElideRight
            }
        }

        BaseIcon {
            icon: fTile.active ? "check" : "circle"
            size: Theme.sf(fTile.active ? 14 : 8)
            color: fTile.active ? Theme.primary : Theme.stroke2
        }
    }
}
