import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Base UI segmented list row: clickable headline + trailing switch.
BaseListItem {
    id: root

    property string label: ""
    property bool isOn: false

    signal switched()

    interactive: true
    headline: root.label
    onClicked: root.switched()

    BaseSwitch {
        checked: root.isOn
        Accessible.role: Accessible.CheckBox
        Accessible.name: root.label
        onToggled: root.switched()
    }
}
