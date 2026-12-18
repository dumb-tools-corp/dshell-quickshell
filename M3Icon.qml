import QtQuick

// Material 3 Symbols Rounded icon component. Icon names (and legacy Nerd Font glyphs) are mapped
// through IconMap; anything unmapped (plain text / emoji) falls back to Theme.fontFamily.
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
