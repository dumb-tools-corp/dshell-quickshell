import QtQuick
import QtQuick.Layouts
import ".."

// Base UI Scroll Field
// Wheel, click, and arrow-key discrete value picker with faded adjacent values and center highlight band.
Rectangle {
    id: root

    property var values: []
    property var currentValue: null
    property string label: ""
    property int fieldWidth: 92
    property int fieldHeight: 84

    signal valueSelected(var value)

    readonly property int currentIndex: {
        for (let i = 0; i < values.length; i++) {
            const v = _valAt(i);
            if (String(v) === String(currentValue)) return i;
        }
        return 0;
    }

    function _valAt(idx) {
        if (!values || values.length === 0) return null;
        const n = values.length;
        const i = ((idx % n) + n) % n;
        const item = values[i];
        return (item && typeof item === "object" && item.value !== undefined) ? item.value : item;
    }

    function _labelAt(idx) {
        if (!values || values.length === 0) return "";
        const n = values.length;
        const i = ((idx % n) + n) % n;
        const item = values[i];
        if (item && typeof item === "object") return String(item.label !== undefined ? item.label : item.value);
        return String(item);
    }

    function step(delta) {
        if (!values || values.length === 0) return;
        const nextIdx = ((currentIndex + delta) % values.length + values.length) % values.length;
        root.valueSelected(_valAt(nextIdx));
    }

    implicitWidth: fieldWidth
    implicitHeight: fieldHeight
    radius: Theme.radiusMedium
    color: Theme.bg2
    border.width: Theme.strokeThin
    border.color: fieldHover.hovered ? Theme.stroke1Hover : Theme.stroke1
    clip: true

    activeFocusOnTab: enabled
    Accessible.role: Accessible.SpinBox
    Accessible.name: label.length > 0 ? (label + ": " + _labelAt(currentIndex)) : _labelAt(currentIndex)

    Behavior on border.color {
        ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase }
    }

    HoverHandler {
        id: fieldHover
        enabled: root.enabled
    }

    Keys.onUpPressed: (ev) => { ev.accepted = true; root.step(-1); }
    Keys.onDownPressed: (ev) => { ev.accepted = true; root.step(1); }

    // Center highlight band with 2px brand bottom underline on focus
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Theme.spaceXS
        anchors.rightMargin: Theme.spaceXS
        height: 28
        radius: Theme.radiusMedium
        color: Theme.subtleBgSelected
        clip: true

        Rectangle {
            id: centerFocusBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Theme.strokeThick
            color: Theme.compoundBrandStroke
            transform: Scale {
                origin.x: centerFocusBar.width * 0.5
                xScale: root.activeFocus ? 1.0 : 0.0
                Behavior on xScale {
                    NumberAnimation {
                        duration: root.activeFocus ? Theme.durationNormal : Theme.durationUltraFast
                        easing.type: root.activeFocus ? Theme.easingDecelerate : Theme.easingAccelerate
                    }
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: Theme.spaceXS
        anchors.bottomMargin: Theme.spaceXS
        spacing: 0

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Text {
                anchors.centerIn: parent
                text: root._labelAt(root.currentIndex - 1)
                color: Theme.alpha(Theme.fg3, 0.55)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption2
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.forceActiveFocus();
                    root.step(-1);
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            Text {
                anchors.centerIn: parent
                text: root._labelAt(root.currentIndex)
                color: Theme.fg1
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeBody1
                font.weight: Font.DemiBold
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Text {
                anchors.centerIn: parent
                text: root._labelAt(root.currentIndex + 1)
                color: Theme.alpha(Theme.fg3, 0.55)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption2
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.forceActiveFocus();
                    root.step(1);
                }
            }
        }
    }

    WheelHandler {
        onWheel: (event) => {
            if (event.angleDelta.y === 0) return;
            root.step(event.angleDelta.y > 0 ? -1 : 1);
        }
    }
}
