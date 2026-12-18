import QtQuick
import QtQuick.Layouts
import ".."

// Icon button + slider + value. `value` is 0..maxValue (default 1.0); dragging, clicking, or Left/Right keys emit moved(v).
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
    // Optional image URL (e.g. an application icon) shown instead of the glyph when it loads.
    property string iconSource: ""
    readonly property bool focusHighlighted: activeFocus && showFocusRing
    readonly property real safeMax: Math.max(0.01, root.maxValue)
    signal moved(real v)
    signal glyphClicked()

    activeFocusOnTab: true
    Layout.fillWidth: true
    implicitHeight: 30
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
            Layout.preferredWidth: 30
            Layout.preferredHeight: 30
            radius: Theme.isExpressive ? 15 : Theme.controlRadius
            color: glyphMouse.containsMouse ? Theme.surfaceContainerHigh : (Theme.isExpressive ? Theme.surfaceContainerLow : "transparent")
            border.color: root.focusHighlighted ? Theme.primary : Theme.outline_variant
            border.width: root.focusHighlighted ? 2 : (Theme.isExpressive ? 0 : 1)

            Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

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

        Item {
            id: track
            Layout.fillWidth: true
            Layout.fillHeight: true

            readonly property real shown: root.muted ? 0 : Math.max(0, Math.min(1, root.value / root.safeMax))
            readonly property bool overAmplified: !root.muted && root.maxValue > 1.0 && root.value > 1.005

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: Theme.isExpressive ? 8 : 4
                radius: Theme.isBrutalist ? 0 : (height / 2)
                color: Theme.isExpressive ? Theme.surfaceContainerHighest : Theme.outline_variant

                Rectangle {
                    width: parent.width * track.shown
                    height: parent.height
                    radius: parent.radius
                    color: track.overAmplified ? Theme.warning : Theme.primary
                }
            }

            // 100% nominal marker when over-amplification (> 1.0) is enabled
            Rectangle {
                visible: root.maxValue > 1.01
                anchors.verticalCenter: parent.verticalCenter
                x: Math.round(track.width * (1.0 / root.safeMax)) - 1
                width: 2
                height: Theme.isExpressive ? 12 : 10
                radius: Theme.isBrutalist ? 0 : 1
                color: Theme.outline
                opacity: 0.75
            }

            Rectangle {
                width: Theme.isExpressive ? (root.focusHighlighted ? 6 : 5) : (root.focusHighlighted ? 16 : 14)
                height: Theme.isExpressive ? (root.focusHighlighted ? 22 : 18) : (root.focusHighlighted ? 16 : 14)
                radius: Theme.isBrutalist ? 0 : (Theme.isExpressive ? 3 : Math.min(Theme.controlRadius, 7))
                anchors.verticalCenter: parent.verticalCenter
                x: (track.width - width) * track.shown
                color: Theme.isExpressive ? (track.overAmplified ? Theme.warning : Theme.primary) : Theme.foreground
                border.color: Theme.isExpressive ? Theme.surface : (track.overAmplified ? Theme.warning : Theme.primary)
                border.width: 2
            }

            MouseArea {
                anchors.fill: parent
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                function emitAt(px) {
                    const ratio = Math.max(0, Math.min(1, track.width > 0 ? (px / track.width) : 0));
                    root.moved(ratio * root.safeMax);
                }
                onPressed: (m) => emitAt(m.x)
                onPositionChanged: (m) => { if (pressed) emitAt(m.x); }
            }
        }

        Text {
            visible: root.showPercent
            Layout.preferredWidth: root.maxValue > 1.01 ? 40 : 34
            horizontalAlignment: Text.AlignRight
            text: root.muted ? "Mute" : Math.round(root.value * 100) + "%"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: (!root.muted && root.maxValue > 1.01 && root.value > 1.005)
                   ? Theme.warning
                   : (root.focusHighlighted ? Theme.foreground : Theme.on_surface_variant)
        }
    }
}
