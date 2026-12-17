import QtQuick
import ".."

// Animated popup surface card shared across all bar popups and the Control Center.
// Supports smooth GPU-only height transitions inside a fixed-size transparent PanelWindow
// so content changes never trigger Wayland layer-surface resize jitter.
Rectangle {
    id: root

    property real animProgress: 1.0
    property int slideOffset: -8
    property real minScale: 0.96
    property int origin: Item.Top
    property int surfaceHeight: -1
    property bool animateHeight: false

    width: parent ? parent.width : 0
    height: surfaceHeight >= 0 ? surfaceHeight : (parent ? parent.height : 0)
    Behavior on height {
        enabled: root.animateHeight
        NumberAnimation {
            duration: Theme.motionDefaultSpatialDuration
            easing.type: Theme.motionSpatialEasing
            easing.overshoot: Theme.motionDefaultOvershoot * 0.6
        }
    }

    y: Math.round((1.0 - animProgress) * slideOffset)
    opacity: Math.min(1.0, animProgress * 1.35)
    scale: minScale + (1.0 - minScale) * animProgress
    transformOrigin: origin
    color: Theme.surfaceContainer
    border.color: Theme.popupBorderColor
    border.width: Theme.popupBorderWidth
    radius: Theme.popupRadius
    Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Easing.OutCubic } }
}
