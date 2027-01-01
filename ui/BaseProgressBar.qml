import QtQuick
import ".."

// Base UI Linear Progress Bar
// Supports determinate progress, smooth sweeping indeterminate bar, and optional threshold marker.
Item {
    id: root

    property real value: 0.0
    property bool indeterminate: false
    property color accentColor: Theme.compoundBrandBg
    property int trackHeight: 4
    property real markerRatio: -1.0
    property string shape: "rounded" // "rounded" | "square"

    readonly property real norm: Math.max(0.0, Math.min(1.0, Number(value) || 0.0))
    readonly property int barRadius: shape === "square" ? Theme.radiusNone : Theme.radiusCircular

    implicitWidth: 160
    implicitHeight: Math.max(trackHeight, markerRatio >= 0 ? 14 : trackHeight)

    property real _indetPhase: 0.0
    NumberAnimation on _indetPhase {
        running: root.indeterminate && root.visible && !Config.reducedMotion
        loops: Animation.Infinite
        from: 0.0
        to: 1.0
        duration: 1500
        easing.type: Easing.InOutCubic
    }

    property real _pulseOpacity: 0.8
    SequentialAnimation on _pulseOpacity {
        running: root.indeterminate && root.visible && Config.reducedMotion
        loops: Animation.Infinite
        NumberAnimation { from: 0.35; to: 0.85; duration: 900; easing.type: Easing.InOutQuad }
        NumberAnimation { from: 0.85; to: 0.35; duration: 900; easing.type: Easing.InOutQuad }
    }

    // Track container
    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: root.width
        height: root.trackHeight
        radius: root.barRadius
        color: Theme.bg6
        clip: true

        // Determinate fill
        Rectangle {
            visible: !root.indeterminate && width > 0
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.round(track.width * root.norm)
            radius: root.barRadius
            color: root.accentColor

            Behavior on width {
                NumberAnimation {
                    duration: Theme.durationGentle
                    easing.type: Theme.easingEasyEase
                }
            }
        }

        // Indeterminate 33% sweeping bar (normal motion)
        Rectangle {
            visible: root.indeterminate && !Config.reducedMotion
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            readonly property real barW: Math.max(24, track.width * 0.33)
            x: Math.round((track.width + barW) * root._indetPhase - barW)
            width: barW
            radius: root.barRadius
            color: root.accentColor
        }

        // Reduced-motion static pulsing bar
        Rectangle {
            visible: root.indeterminate && Config.reducedMotion
            anchors.fill: parent
            radius: root.barRadius
            color: root.accentColor
            opacity: root._pulseOpacity
        }
    }

    // Optional threshold marker tick
    Rectangle {
        visible: root.markerRatio >= 0.0 && root.markerRatio <= 1.0
        anchors.verticalCenter: parent.verticalCenter
        x: Math.round(root.width * Math.max(0, Math.min(1, root.markerRatio))) - 1
        width: Theme.strokeThick
        height: 14
        radius: Theme.radiusCircular
        color: Theme.fg1
        opacity: 0.72
    }
}
