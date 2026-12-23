import QtQuick
import ".."

// Material 3 Expressive Transition Pattern wrapper (m3.material.io/styles/motion/transitions/transition-patterns)
// Supports:
// - "fadeThrough": subtle scale (0.97 -> 1.0) + opacity fade-through for peer/lateral navigation (categories, tabs)
// - "sharedAxisX": horizontal slide (dx = ±24px) + fade for forward/backward sub-page & horizontal tab navigation
// - "sharedAxisY": vertical slide (dy = ±16px) + fade for vertical drill-in navigation
Item {
    id: root

    property string transitionKey: ""
    property string pattern: "fadeThrough" // "fadeThrough" | "sharedAxisX" | "sharedAxisY"
    property int direction: 1              // +1 forward/right/down, -1 backward/left/up
    default property alias content: host.data

    implicitWidth: host.implicitWidth
    implicitHeight: host.implicitHeight

    property string _lastKey: ""

    onTransitionKeyChanged: {
        if (_lastKey.length > 0 && transitionKey !== _lastKey && !Config.reducedMotion) {
            enterAnim.restart();
        }
        _lastKey = transitionKey;
    }

    Component.onCompleted: _lastKey = transitionKey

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
                duration: Theme.motionDefaultEffectsDuration
                easing.type: Easing.OutCubic
            }

            NumberAnimation {
                target: host
                property: "scale"
                from: root.pattern === "fadeThrough" ? 0.98 : 1.0
                to: 1.0
                duration: Theme.motionDefaultSpatialDuration
                easing.type: Theme.motionSpatialEasing
                easing.overshoot: Theme.motionDefaultOvershoot * 0.4
            }

            NumberAnimation {
                target: host
                property: "tx"
                from: root.pattern === "sharedAxisX" ? (22 * root.direction) : 0
                to: 0
                duration: Theme.motionDefaultSpatialDuration
                easing.type: Theme.motionSpatialEasing
                easing.overshoot: Theme.motionDefaultOvershoot * 0.35
            }

            NumberAnimation {
                target: host
                property: "ty"
                from: root.pattern === "sharedAxisY" ? (16 * root.direction) : (root.pattern === "fadeThrough" ? 8 : 0)
                to: 0
                duration: Theme.motionDefaultSpatialDuration
                easing.type: Theme.motionSpatialEasing
                easing.overshoot: Theme.motionDefaultOvershoot * 0.35
            }
        }
    }
}
