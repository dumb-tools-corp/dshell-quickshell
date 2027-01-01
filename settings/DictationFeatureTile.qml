import QtQuick
import QtQuick.Layouts
import ".."

// Compact feature toggle card used in SettingsDictationPane.qml.
Rectangle {
    id: dTile

    property string icon: "sliders-horizontal"
    property string title: ""
    property string subtitle: ""
    property bool active: false

    signal toggled()

    implicitHeight: 50
    radius: Theme.controlRadius
    color: dTile.active
        ? Theme.alpha(Theme.primary, 0.12)
        : (dHov.hovered ? Theme.cardBgHover : Theme.cardBg)
    border.width: 1
    border.color: dTile.active ? Theme.primary : Theme.stroke2

    Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }
    Behavior on border.color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }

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

        BaseIcon {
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
                color: dTile.active ? Theme.fg1 : Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: dTile.active
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                text: dTile.subtitle
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                elide: Text.ElideRight
            }
        }

        BaseIcon {
            icon: dTile.active ? "check" : "circle"
            size: Theme.sf(dTile.active ? 14 : 8)
            color: dTile.active ? Theme.primary : Theme.outline_variant
        }
    }
}
