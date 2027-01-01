import QtQuick
import ".."

// Base UI Page Transition wrapper
// Fast, crisp cubic deceleration (150ms, zero overshoot) supporting:
// - "fadeThrough": subtle scale (0.98 -> 1.0) + vertical nudge + opacity fade for peer/lateral views
// - "sharedAxisX": horizontal slide (dx = +/-22px) + opacity fade for lateral navigation
// - "sharedAxisY": vertical slide (dy = +/-16px) + opacity fade for drill-in navigation
Item {
    id: root

    property string transitionKey: ""
    property string pattern: "fadeThrough" // "fadeThrough" | "sharedAxisX" | "sharedAxisY"
    property int direction: 1              // +1 forward/right/down, -1 backward/left/up
    default property alias content: host.data

    implicitWidth: host.implicitWidth
    implicitHeight: host.implicitHeight
    Behavior on implicitHeight {
        enabled: _hasRendered && !Config.reducedMotion
        NumberAnimation {
            duration: Theme.durationNormal
            easing.type: Theme.easingDecelerate
        }
    }

    property string _lastKey: ""
    property bool _hasRendered: false

    onTransitionKeyChanged: {
        if (_lastKey.length > 0 && transitionKey !== _lastKey && !Config.reducedMotion) {
            enterAnim.restart();
        }
        _lastKey = transitionKey;
    }

    Component.onCompleted: {
        _lastKey = transitionKey;
        _hasRendered = true;
    }

    Item {
        id: host
        anchors.left: parent.left
        anchors.right: parent.right
        implicitHeight: childrenRect.height
        transformOrigin: Item.Top

        property real tx: 0
        property real ty: 0
        transform: Translate { x: host.tx; y: host.ty }

        ParallelAnimation {
            id: enterAnim

            NumberAnimation {
                target: host
                property: "opacity"
                from: 0.0
                to: 1.0
                duration: Theme.durationFast
                easing.type: Theme.easingDecelerate
            }

            NumberAnimation {
                target: host
                property: "scale"
                from: root.pattern === "fadeThrough" ? 0.98 : 1.0
                to: 1.0
                duration: Theme.durationFast
                easing.type: Theme.easingDecelerate
            }

            NumberAnimation {
                target: host
                property: "tx"
                from: root.pattern === "sharedAxisX" ? (22 * root.direction) : 0
                to: 0
                duration: Theme.durationFast
                easing.type: Theme.easingDecelerate
            }

            NumberAnimation {
                target: host
                property: "ty"
                from: root.pattern === "sharedAxisY" ? (16 * root.direction) : (root.pattern === "fadeThrough" ? 8 : 0)
                to: 0
                duration: Theme.durationFast
                easing.type: Theme.easingDecelerate
            }
        }
    }
}
