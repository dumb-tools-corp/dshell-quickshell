import QtQuick
import QtQuick.Layouts
import ".."

// Base UI footer action button (wraps BaseButton).
BaseButton {
    id: root

    property alias glyph: root.icon

    variant: "tonal"
    size: "sm"
    fillWidth: true
}
