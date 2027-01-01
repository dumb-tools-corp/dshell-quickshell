import QtQuick
import Quickshell
import ".."

// Optional top-bar On-Screen Keyboard toggle.
// Dispatches through the shared IPC target so the overlay stays lazy-loaded in shell.qml.
BarIconModule {
    id: root

    glyph: "keyboard"
    glyphColor: fgColor
    Accessible.name: "On-Screen Keyboard — toggle virtual keyboard"

    onClicked: {
        if (parentBar) parentBar.activePopup = "";
        Quickshell.execDetached(["quickshell", "ipc", "call", "osk", "toggle"]);
    }
}
