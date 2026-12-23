import QtQuick
import ".."

// Material 3 Expressive Linear Progress Indicator (m3.material.io/components/progress-indicators/overview)
// Rounded active track + expressive 4px gap + rounded inactive track + stop indicator dot.
Item {
    id: root

    property real value: 0.0 // 0.0 .. 1.0
    property bool indeterminate: false
    property color accentColor: Theme.primary
    property int trackHeight: Theme.expressive ? 6 : 4
    property real markerRatio: -1.0 // optional threshold tick (0..1)

    readonly property real norm: Math.max(0.0, Math.min(1.0, Number(value) || 0.0))
    readonly property int gapPx: (Theme.expressive && !indeterminate && norm > 0.01 && norm < 0.99) ? 4 : 0
    readonly property real activeW: Math.round(width * norm)

    implicitWidth: 160
    implicitHeight: Math.max(trackHeight, markerRatio >= 0 ? 14 : trackHeight)

    property real _indetPhase: 0.0
    NumberAnimation on _indetPhase {
        running: root.indeterminate && root.visible && !Config.reducedMotion
        loops: Animation.Infinite
        from: 0.0
        to: 1.0
        duration: 1350
        easing.type: Easing.InOutCubic
    }

    // Inactive track (right of active bar with gap in determinate expressive mode)
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: root.indeterminate ? 0 : Math.min(root.width, root.activeW + root.gapPx)
        width: Math.max(0, root.width - x)
        height: root.trackHeight
        radius: Theme.trackRadius
        color: Theme.surfaceContainerHighest

        // M3 Expressive end stop dot
        Rectangle {
            visible: Theme.expressive && !root.indeterminate && parent.width >= 10
            anchors.right: parent.right
            anchors.rightMargin: 2
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(4, root.trackHeight - 2)
            height: width
            radius: Theme.shapeFull
            color: root.accentColor
            opacity: 0.72
        }
    }

    // Active track (determinate)
    Rectangle {
        visible: !root.indeterminate && root.activeW > 0
        anchors.verticalCenter: parent.verticalCenter
        x: 0
        width: root.activeW
        height: root.trackHeight
        radius: Theme.trackRadius
        color: root.accentColor
        Behavior on width { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
    }

    // Active track (indeterminate pill sweep)
    Rectangle {
        visible: root.indeterminate
        anchors.verticalCenter: parent.verticalCenter
        readonly property real barW: Math.max(24, root.width * 0.34)
        x: Math.round((root.width + barW) * root._indetPhase - barW)
        width: Math.min(barW, Math.max(0, root.width - Math.max(0, x)))
        height: root.trackHeight
        radius: Theme.trackRadius
        color: root.accentColor
    }

    // Optional threshold marker tick
    Rectangle {
        visible: root.markerRatio >= 0.0 && root.markerRatio <= 1.0
        anchors.verticalCenter: parent.verticalCenter
        x: Math.round(root.width * Math.max(0, Math.min(1, root.markerRatio))) - 1
        width: 2
        height: 14
        radius: Theme.shapeFull
        color: Theme.foreground
        opacity: 0.7
    }
}
