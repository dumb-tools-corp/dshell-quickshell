import QtQuick
import ".."

// Base UI animated popup surface shared across all bar popups and the Control Center.
// Supports smooth GPU-only height transitions inside a fixed-size transparent PanelWindow
// so content changes never trigger Wayland layer-surface resize jitter.
BaseSurface {
    id: root
}
