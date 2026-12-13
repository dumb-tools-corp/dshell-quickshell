import QtQuick

// Material 3 Symbols Rounded icon component with automatic Nerd Font PUA mapping
// and clean fallback to Theme.fontFamily for plain text / emoji strings.
Text {
    id: root

    property string icon: ""
    property int size: Theme.fontSize

    readonly property bool isM3: Theme.isM3Icon(icon)

    text: Theme.icon(icon)
    font.family: isM3 ? Theme.iconFontFamily : Theme.fontFamily
    font.pixelSize: isM3 ? Math.max(12, Math.round(size * 1.15)) : size
    font.weight: Font.Normal
    color: Theme.foreground
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
}
