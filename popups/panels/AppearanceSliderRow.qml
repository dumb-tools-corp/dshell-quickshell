import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// M3 Expressive segmented list row: headline + slider + live value readout.
M3ListItem {
    id: root

    property string label: ""
    property real numericValue: 0
    property real minValue: 0
    property real maxValue: 100
    property real stepSize: 1
    property string unit: ""

    signal valueMoved(real next)

    headline: root.label

    RowLayout {
        spacing: 8

        Text {
            Layout.preferredWidth: 36
            horizontalAlignment: Text.AlignRight
            text: Math.round(Number(root.numericValue)) + root.unit
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
        }

        M3Slider {
            Layout.preferredWidth: 104
            Layout.preferredHeight: 28
            value: root.numericValue
            minValue: root.minValue
            maxValue: root.maxValue
            stepSize: root.stepSize
            showValueBubble: true
            valueLabel: Math.round(Number(root.numericValue)) + root.unit
            accessibleName: root.label
            onMoved: (v) => root.valueMoved(v)
        }
    }
}
