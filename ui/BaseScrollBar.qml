import QtQuick
import QtQuick.Controls
import ".."

// Base UI ScrollBar for Flickables and ListViews.
// Slim 4px resting thumb that expands to 6px on hover/press and highlights while dragging.
ScrollBar {
    id: sb

    policy: ScrollBar.AsNeeded
    hoverEnabled: true
    minimumSize: 0.08
    padding: 3

    readonly property bool scrollable: sb.size > 0 && sb.size < 0.999

    opacity: sb.scrollable ? (sb.pressed || sb.hovered || sb.active ? 1.0 : 0.6) : 0.0
    visible: sb.scrollable

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.durationFaster
            easing.type: Theme.easingEasyEase
        }
    }

    background: Rectangle {
        implicitWidth: sb.orientation === Qt.Vertical ? 12 : 100
        implicitHeight: sb.orientation === Qt.Horizontal ? 12 : 100
        radius: Theme.radiusCircular
        color: (sb.hovered || sb.pressed) ? Theme.alpha(Theme.stroke2, 0.25) : "transparent"

        Behavior on color {
            ColorAnimation {
                duration: Theme.durationFaster
                easing.type: Theme.easingEasyEase
            }
        }
    }

    contentItem: Rectangle {
        implicitWidth: sb.orientation === Qt.Vertical ? ((sb.hovered || sb.pressed) ? 6 : 4) : 40
        implicitHeight: sb.orientation === Qt.Horizontal ? ((sb.hovered || sb.pressed) ? 6 : 4) : 40
        radius: Theme.radiusCircular
        color: sb.pressed
            ? Theme.compoundBrandBg
            : (sb.hovered ? Theme.fg3 : Theme.alpha(Theme.fg3, 0.55))

        Behavior on implicitWidth {
            NumberAnimation {
                duration: Theme.durationFaster
                easing.type: Theme.easingEasyEase
            }
        }
        Behavior on implicitHeight {
            NumberAnimation {
                duration: Theme.durationFaster
                easing.type: Theme.easingEasyEase
            }
        }
        Behavior on color {
            ColorAnimation {
                duration: Theme.durationFaster
                easing.type: Theme.easingEasyEase
            }
        }
    }
}
