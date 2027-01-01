import QtQuick
import ".."

// Base UI icon glyph rendered through the Lucide icon font.
Text {
    id: root

    property string icon: ""
    property int size: Theme.fontSize
    property bool filled: false
    property int weight: 400
    property int grade: 0

    text: Theme.icon(icon)
    font.family: Theme.iconFontFor(icon)
    font.pixelSize: size
    font.weight: Font.Normal
    color: Theme.fg1
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
}
