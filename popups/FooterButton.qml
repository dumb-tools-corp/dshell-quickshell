import QtQuick
import QtQuick.Layouts
import ".."

// Material 3 Expressive Footer Action Button (wraps M3Button)
M3Button {
    id: root

    property string glyph: ""

    variant: "tonal"
    size: "sm"
    icon: glyph
    fillWidth: true
}
