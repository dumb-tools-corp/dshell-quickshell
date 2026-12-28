import QtQuick
import QtQuick.Layouts
import ".."

// Compact stepper + slider + value pill control used inside Settings > Windows > Layout rows.
RowLayout {
    id: sp

    property real value: 0
    property real minValue: 0
    property real maxValue: 1
    property real stepSize: 0.05
    property bool isInt: false
    property string label: ""
    property string accessibleName: ""

    signal changed(real nextValue)

    spacing: 6

    M3IconButton {
        icon: "remove"
        variant: "tonal"
        buttonSize: 26
        iconSize: Theme.sf(13)
        accessibleName: "Decrease " + sp.accessibleName
        onClicked: {
            const raw = Math.max(sp.minValue, sp.value - sp.stepSize);
            sp.changed(sp.isInt ? Math.round(raw) : (Math.round(raw * 1000) / 1000));
        }
    }

    M3Slider {
        Layout.preferredWidth: 96
        Layout.preferredHeight: 26
        value: sp.value
        minValue: sp.minValue
        maxValue: sp.maxValue
        stepSize: sp.stepSize
        showValueBubble: true
        valueLabel: sp.label
        accessibleName: sp.accessibleName
        onMoved: (v) => sp.changed(sp.isInt ? Math.round(v) : (Math.round(v * 1000) / 1000))
    }

    Rectangle {
        Layout.preferredWidth: Math.max(44, spVal.implicitWidth + 12)
        Layout.preferredHeight: 24
        radius: 0
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.outline_variant

        Text {
            id: spVal
            anchors.centerIn: parent
            text: sp.label
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
        }
    }

    M3IconButton {
        icon: "add"
        variant: "tonal"
        buttonSize: 26
        iconSize: Theme.sf(13)
        accessibleName: "Increase " + sp.accessibleName
        onClicked: {
            const raw = Math.min(sp.maxValue, sp.value + sp.stepSize);
            sp.changed(sp.isInt ? Math.round(raw) : (Math.round(raw * 1000) / 1000));
        }
    }
}
