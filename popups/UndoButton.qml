import QtQuick
import ".."

// Reusable HyprSettings undo history pill button (wraps BaseButton).
BaseButton {
    id: root

    visible: HyprSettings.history.length > 0
    variant: "tonal"
    size: "xs"
    icon: "undo"
    label: String(HyprSettings.history.length)
    accessibleName: "Undo last setting change"
    onClicked: if (HyprSettings.history.length > 0) HyprSettings.undoOne(HyprSettings.history[0].id)
}
