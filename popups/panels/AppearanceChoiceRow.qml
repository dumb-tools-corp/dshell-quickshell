import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// M3 Expressive segmented list row: headline + trailing connected choice buttons.
M3ListItem {
    id: root

    property string label: ""
    property var choices: []
    property var currentValue: null
    property int choicePad: 10

    signal choiceSelected(var value)

    headline: root.label

    M3ConnectedButtonGroup {
        buttonHeight: 28
        horizontalPadding: root.choicePad
        showCheckIcon: false
        options: root.choices
        currentValue: root.currentValue
        onSelected: (v) => root.choiceSelected(v)
    }
}
