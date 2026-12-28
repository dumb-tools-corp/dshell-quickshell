import QtQuick

// Unified Lucide icon component: renders every icon name or legacy glyph via Lucide font (falls back safely if unmapped).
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
    color: Theme.foreground
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
}
