import QtQuick
import QtQuick.Layouts
import ".."

// Material 3 Expressive Icon Button + M3Slider + Value readout.
// `value` is 0..maxValue (default 1.0); dragging, clicking, wheel, or Left/Right keys emit moved(v).
Item {
    id: root

    property string glyph: ""
    property real value: 0
    property real maxValue: 1.0
    property bool muted: false
    property bool showPercent: true
    property real keyStep: 0.05
    property bool showFocusRing: false
    property string accessibleName: ""
    property string iconSource: ""
    readonly property bool focusHighlighted: activeFocus && showFocusRing
    readonly property real safeMax: Math.max(0.01, root.maxValue)
    readonly property bool overAmplified: !root.muted && root.maxValue > 1.0 && root.value > 1.005
    signal moved(real v)
    signal glyphClicked()

    activeFocusOnTab: true
    Layout.fillWidth: true
    implicitHeight: 32
    Accessible.role: Accessible.Slider
    Accessible.name: root.accessibleName.length > 0 ? root.accessibleName : (root.muted ? "Muted slider" : (Math.round(root.value * 100) + "%"))

    Keys.onLeftPressed: (ev) => {
        ev.accepted = true;
        root.moved(Math.max(0, Math.min(root.safeMax, root.value - root.keyStep)));
    }
    Keys.onRightPressed: (ev) => {
        ev.accepted = true;
        root.moved(Math.max(0, Math.min(root.safeMax, root.value + root.keyStep)));
    }
    Keys.onSpacePressed: (ev) => {
        ev.accepted = true;
        root.glyphClicked();
    }
    Keys.onReturnPressed: (ev) => {
        ev.accepted = true;
        root.glyphClicked();
    }

    RowLayout {
        anchors.fill: parent
        spacing: 10

        Rectangle {
            Layout.preferredWidth: 32
            Layout.preferredHeight: 32
            radius: glyphMouse.pressed ? Theme.pressMorphRadius : Theme.radiusPill
            color: root.muted
                ? Theme.surfaceContainerHighest
                : (glyphMouse.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow)
            border.color: root.focusHighlighted ? Theme.primary : Theme.outline_variant
            border.width: root.focusHighlighted ? 2 : (Theme.expressive ? 0 : 1)

            Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
            Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }

            Image {
                id: appIconImg
                anchors.centerIn: parent
                width: 20; height: 20
                visible: root.iconSource.length > 0 && status === Image.Ready
                source: root.iconSource
                sourceSize: Qt.size(40, 40)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                opacity: root.muted ? 0.5 : 1.0
            }
            M3Icon {
                visible: !appIconImg.visible
                anchors.centerIn: parent
                icon: root.glyph
                size: Theme.fontSizeLarge
                filled: !root.muted
                color: root.muted ? Theme.on_surface_variant : Theme.foreground
            }
            MouseArea {
                id: glyphMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.glyphClicked()
            }
        }

        M3Slider {
            Layout.fillWidth: true
            Layout.fillHeight: true
            value: root.muted ? 0 : root.value
            minValue: 0
            maxValue: root.safeMax
            stepSize: 0
            nominalTick: root.maxValue > 1.01 ? (1.0 / root.safeMax) : -1.0
            accentColor: root.overAmplified ? Theme.warning : Theme.primary
            showValueBubble: true
            valueLabel: root.muted ? "Mute" : (Math.round(root.value * 100) + "%")
            accessibleName: root.accessibleName
            onMoved: (v) => root.moved(v)
        }

        Text {
            visible: root.showPercent
            Layout.preferredWidth: root.maxValue > 1.01 ? 40 : 34
            horizontalAlignment: Text.AlignRight
            text: root.muted ? "Mute" : Math.round(root.value * 100) + "%"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: root.overAmplified
                   ? Theme.warning
                   : (root.focusHighlighted ? Theme.foreground : Theme.on_surface_variant)
        }
    }
}
