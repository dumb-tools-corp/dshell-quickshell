import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: root
    property bool subtle: false

    Layout.fillWidth: true
    implicitHeight: 1
    color: root.subtle ? Theme.alpha(Theme.outline_variant, 0.65) : Theme.outline_variant
}
