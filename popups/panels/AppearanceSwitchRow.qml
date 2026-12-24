import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// M3 Expressive segmented list row: clickable headline + trailing switch.
M3ListItem {
    id: root

    property string label: ""
    property bool isOn: false

    signal switched()

    interactive: true
    headline: root.label
    onClicked: root.switched()

    ToggleSwitch {
        checked: root.isOn
        Accessible.role: Accessible.CheckBox
        Accessible.name: root.label
        onToggled: root.switched()
    }
}
