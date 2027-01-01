pragma Singleton
import QtQuick
import Quickshell

// Centralized UX timing and layout tokens shared across desktop, dock, OSD,
// and popup surfaces so lifespans and delays stay consistent across features.
Singleton {
    id: root

    // Desktop selection / layout undo bar lifespan
    readonly property int undoLayoutMs: 4500

    // Sustained hover dwell before showing dock window previews
    readonly property int previewHoverDelayMs: 650

    // OSD pill auto-dismiss duration
    readonly property int osdHideMs: 1550

    // Dictation completion banner auto-dismiss duration
    readonly property int dictationDoneMs: 2200

    // Standard popup enter/exit animation durations.
    // Aligned to the Base UI Design System duration scale: open == durationFast (150ms),
    // close == durationFaster (100ms).
    readonly property int popupOpenAnimMs: 150
    readonly property int popupCloseAnimMs: 100

    // Baseline minimum height for listable popups (Wi-Fi, Bluetooth, Drives, etc.)
    readonly property int popupMinListHeight: 240
}
