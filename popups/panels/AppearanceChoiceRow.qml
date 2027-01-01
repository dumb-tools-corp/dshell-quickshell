import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Base UI segmented list row: headline + trailing connected choice buttons.
BaseListItem {
    id: root

    property string label: ""
    property var choices: []
    property var currentValue: null
    property int choicePad: 10

    signal choiceSelected(var value)

    headline: root.label

    BaseConnectedButtonGroup {
        buttonHeight: 28
        horizontalPadding: root.choicePad
        showCheckIcon: false
        options: root.choices
        currentValue: root.currentValue
        onSelected: (v) => root.choiceSelected(v)
    }
}
