import QtQuick
import ".."

// Base UI Loading Indicator
// Clean spinning arc ring with optional circular container backdrop.
Item {
    id: root

    property bool running: true
    property bool contained: false
    property int indicatorSize: 28
    property color color: Theme.compoundBrandStroke
    property color containerColor: Theme.brandBg2

    implicitWidth: contained ? (indicatorSize + 12) : indicatorSize
    implicitHeight: implicitWidth

    Rectangle {
        visible: root.contained
        anchors.fill: parent
        radius: Theme.radiusCircular
        color: root.containerColor
    }

    BaseCircularProgress {
        anchors.centerIn: parent
        size: root.indicatorSize
        strokeWidth: Math.max(2, Math.round(root.indicatorSize / 9))
        indeterminate: root.running
        value: root.running ? 0.0 : 0.25
        accentColor: root.color
        trackColor: Theme.alpha(root.color, 0.20)
    }
}
