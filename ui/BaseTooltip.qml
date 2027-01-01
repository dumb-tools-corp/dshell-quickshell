import QtQuick
import ".."

// Base UI Tooltip surface.
Rectangle {
    id: root

    property string text: ""
    property bool shown: false
    property bool inverted: false
    property int maxWidth: 240

    implicitWidth: Math.min(maxWidth, tipText.implicitWidth + 20)
    implicitHeight: tipText.implicitHeight + 10
    radius: Theme.radiusMedium
    color: inverted ? Theme.inverseSurface : Theme.bg1
    border.width: Theme.strokeThin
    border.color: inverted ? "transparent" : Theme.popupBorderColor

    opacity: shown && text.length > 0 ? 1.0 : 0.0
    visible: opacity > 0.01

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.durationFaster
            easing.type: Theme.easingDecelerate
        }
    }

    Text {
        id: tipText
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        anchors.topMargin: 5
        anchors.bottomMargin: 5
        text: root.text
        color: root.inverted ? Theme.fgInverted : Theme.fg1
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeCaption1
        wrapMode: Text.Wrap
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
}
