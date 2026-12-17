import QtQuick

// Shared icon component rendering JetBrainsMono Nerd Font glyphs via IconMap.
Text {
    id: root

    property string icon: ""
    property int size: Theme.fontSize

    text: Theme.icon(icon)
    font.family: Theme.fontFamily
    font.pixelSize: size
    font.weight: Font.Normal
    color: Theme.foreground
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
}
