import QtQuick

// Material 3 Symbols Rounded icon component with full variable font axis support
// (FILL 0..1, wght 100..700, GRAD -50..200, opsz 20..48).
// Icon names (and legacy Nerd Font glyphs) are mapped through IconMap;
// anything unmapped (plain text / emoji) falls back to Theme.fontFamily.
Text {
    id: root

    property string icon: ""
    property int size: Theme.fontSize
    property bool filled: false
    property int weight: 400
    property int grade: 0

    readonly property bool isM3: Theme.isM3Icon(icon)
    readonly property int resolvedPx: isM3 ? Math.max(12, Math.round(size * 1.15)) : size

    text: Theme.icon(icon)
    font.family: isM3 ? Theme.iconFontFamily : Theme.fontFamily
    font.pixelSize: resolvedPx
    font.weight: Font.Normal
    font.variableAxes: isM3 ? ({
        "FILL": root.filled ? 1.0 : 0.0,
        "wght": Math.max(100, Math.min(700, root.weight)),
        "GRAD": Math.max(-50, Math.min(200, root.grade)),
        "opsz": Math.max(20, Math.min(48, root.resolvedPx))
    }) : ({})
    color: Theme.foreground
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
}
