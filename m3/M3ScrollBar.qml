import QtQuick
import QtQuick.Controls
import ".."

// Themed Material 3 / Brutalist scrollbar for Settings Flickables & ListViews.
// Appears automatically whenever content overflows, expands slightly on hover,
// and highlights in Theme.primary while dragging.
ScrollBar {
    id: sb

    policy: ScrollBar.AsNeeded
    hoverEnabled: true
    minimumSize: 0.08
    padding: 3

    readonly property bool scrollable: sb.size > 0 && sb.size < 0.999

    opacity: sb.scrollable ? (sb.pressed || sb.hovered || sb.active ? 1.0 : 0.6) : 0.0
    visible: sb.scrollable

    Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration } }

    background: Rectangle {
        implicitWidth: sb.orientation === Qt.Vertical ? 12 : 100
        implicitHeight: sb.orientation === Qt.Horizontal ? 12 : 100
        radius: Theme.controlRadius
        color: (sb.hovered || sb.pressed) ? Theme.alpha(Theme.outline_variant, 0.25) : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    }

    contentItem: Rectangle {
        implicitWidth: sb.orientation === Qt.Vertical ? ((sb.hovered || sb.pressed) ? 6 : 4) : 40
        implicitHeight: sb.orientation === Qt.Horizontal ? ((sb.hovered || sb.pressed) ? 6 : 4) : 40
        radius: Theme.controlRadius
        color: sb.pressed
            ? Theme.primary
            : (sb.hovered ? Theme.on_surface_variant : Theme.alpha(Theme.on_surface_variant, 0.55))

        Behavior on implicitWidth { NumberAnimation { duration: Theme.motionFastEffectsDuration } }
        Behavior on implicitHeight { NumberAnimation { duration: Theme.motionFastEffectsDuration } }
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    }
}
