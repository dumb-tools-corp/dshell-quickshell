import QtQuick
import QtQuick.Layouts
import ".."

// Visual layout preset card used in Settings > Windows > Layout (Default Layout picker).
Rectangle {
    id: lp

    property string title: ""
    property string subtitle: ""
    property bool selected: false
    property bool highlighted: false
    property alias preview: lpPreview.data

    signal picked()

    implicitHeight: lpCol.implicitHeight + 18
    radius: Theme.cardRadius
    color: lp.selected
        ? Theme.alpha(Theme.primary, 0.12)
        : (lpHover.hovered ? Theme.cardBgHover : Theme.cardBg)
    border.width: (lp.selected || lp.highlighted) ? 2 : 1
    border.color: (lp.selected || lp.highlighted) ? Theme.primary : Theme.stroke2

    Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }
    Behavior on border.color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }

    HoverHandler { id: lpHover }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: lp.picked()
    }

    ColumnLayout {
        id: lpCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: 9
        spacing: 7

        Rectangle {
            id: lpPreview
            Layout.fillWidth: true
            Layout.preferredHeight: 46
            radius: Theme.controlRadius
            color: Theme.background
            border.width: 1
            border.color: Theme.stroke2
            clip: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                Text {
                    Layout.fillWidth: true
                    text: lp.title
                    color: lp.selected ? Theme.primary : Theme.fg1
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    elide: Text.ElideRight
                }
                BaseIcon {
                    visible: lp.selected
                    icon: "check"
                    size: Theme.sf(13)
                    color: Theme.primary
                }
            }
            Text {
                Layout.fillWidth: true
                text: lp.subtitle
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                elide: Text.ElideRight
            }
        }
    }
}
