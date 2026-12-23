import QtQuick
import QtQuick.Layouts
import ".."

// Material 3 Expressive Scroll Field (m3.material.io/components/scroll-fields/overview)
// Wheel/click/arrow scrollable discrete value picker with faded adjacent values and pill center band.
Rectangle {
    id: root

    property var values: []          // Array of { value, label } or primitive strings/numbers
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
    radius: Theme.shapeLarge
    color: Theme.surfaceContainerLow
    border.width: activeFocus ? 2 : 1
    border.color: activeFocus ? Theme.primary : Theme.outline_variant
    clip: true

    activeFocusOnTab: enabled
    Accessible.role: Accessible.SpinBox
    Accessible.name: label.length > 0 ? (label + ": " + _labelAt(currentIndex)) : _labelAt(currentIndex)

    Keys.onUpPressed: (ev) => { ev.accepted = true; root.step(-1); }
    Keys.onDownPressed: (ev) => { ev.accepted = true; root.step(1); }

    // Highlighted center pill band
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 6
        anchors.rightMargin: 6
        height: 28
        radius: Theme.radiusPill
        color: Theme.primaryContainer
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 4
        anchors.bottomMargin: 4
        spacing: 0

        // Previous item (click to step -1)
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Text {
                anchors.centerIn: parent
                text: root._labelAt(root.currentIndex - 1)
                color: Theme.alpha(Theme.on_surface_variant, 0.52)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.step(-1)
            }
        }

        // Current active item
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            Text {
                anchors.centerIn: parent
                text: root._labelAt(root.currentIndex)
                color: Theme.on_primary_container
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                font.weight: Font.DemiBold
            }
        }

        // Next item (click to step +1)
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Text {
                anchors.centerIn: parent
                text: root._labelAt(root.currentIndex + 1)
                color: Theme.alpha(Theme.on_surface_variant, 0.52)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.step(1)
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
