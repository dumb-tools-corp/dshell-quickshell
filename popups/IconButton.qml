import QtQuick
import ".."

// Base UI icon button (wraps BaseIconButton).
BaseIconButton {
    id: root

    property alias glyph: root.icon
    property bool active: false

    variant: "outlined"
    size: "sm"
    iconSize: Math.max(12, Theme.sf(14))
    checkable: active
    checked: active
}
