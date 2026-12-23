import QtQuick
import ".."

// Material 3 Expressive Icon Button (wraps M3IconButton)
M3IconButton {
    id: root

    property string glyph: ""
    property bool active: false

    icon: glyph
    variant: "outlined"
    buttonSize: 28
    iconSize: Math.max(12, Math.round(14 * Config.fontScale))
    checkable: active
    checked: active
}
