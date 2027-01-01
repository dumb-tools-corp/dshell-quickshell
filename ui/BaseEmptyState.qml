import QtQuick
import QtQuick.Layouts
import ".."

// Base UI centered empty or disabled-state placeholder.
Item {
    id: root

    property string icon: ""
    property alias glyph: root.icon
    property string title: ""
    property string subtitle: ""

    Layout.fillWidth: true
    Layout.preferredHeight: 148
    implicitHeight: Math.max(148, contentCol.implicitHeight + Theme.spaceXL * 2)

    Column {
        id: contentCol
        anchors.centerIn: parent
        width: Math.min(parent.width - Theme.spaceXL * 2, 280)
        spacing: Theme.spaceSNudge

        BaseIcon {
            visible: root.icon.length > 0
            anchors.horizontalCenter: parent.horizontalCenter
            icon: root.icon
            size: Theme.sf(28)
            color: Theme.fg3
        }

        Text {
            visible: root.title.length > 0
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.title
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeBody1
            font.weight: Font.DemiBold
            color: Theme.fg2
            wrapMode: Text.WordWrap
        }

        Text {
            visible: root.subtitle.length > 0
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.subtitle
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeCaption1
            color: Theme.fg3
            wrapMode: Text.WordWrap
        }
    }
}
