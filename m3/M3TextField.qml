import QtQuick
import QtQuick.Layouts
import ".."

// Material 3 Expressive Text Field (m3.material.io/components/text-fields/overview)
// Variants: "outlined" (default) | "filled"
Rectangle {
    id: root

    property string variant: "outlined"
    property alias text: input.text
    property string placeholder: ""
    property string leadingIcon: ""
    property bool error: false
    property bool passwordMode: false
    property int fieldHeight: 36
    readonly property alias inputFocus: input.activeFocus
    readonly property alias inputItem: input
    default property alias trailing: trailingSlot.data

    signal edited(string value)
    signal editingDone()
    signal accepted()

    function forceInputFocus() { input.forceActiveFocus(); }

    Layout.fillWidth: true
    implicitHeight: fieldHeight

    readonly property bool isFilled: variant === "filled"
    topLeftRadius: isFilled ? Theme.shapeSmall : Theme.controlRadius
    topRightRadius: isFilled ? Theme.shapeSmall : Theme.controlRadius
    bottomLeftRadius: isFilled ? 0 : Theme.controlRadius
    bottomRightRadius: isFilled ? 0 : Theme.controlRadius

    color: isFilled ? Theme.surfaceContainerHighest : Theme.surfaceContainerLowest
    border.width: isFilled ? 0 : (input.activeFocus || error ? 2 : 1)
    border.color: error ? Theme.error : (input.activeFocus ? Theme.primary : Theme.outline_variant)
    clip: true

    Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

    // Active bottom indicator for "filled" M3 Text Field
    Rectangle {
        visible: root.isFilled
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: (input.activeFocus || root.error) ? 2 : 1
        color: root.error ? Theme.error : (input.activeFocus ? Theme.primary : Theme.outline)
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 8
        spacing: 8

        M3Icon {
            visible: root.leadingIcon.length > 0
            icon: root.leadingIcon
            size: Theme.sf(15)
            color: root.error ? Theme.error : (input.activeFocus ? Theme.primary : Theme.on_surface_variant)
        }

        TextInput {
            id: input
            Layout.fillWidth: true
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            echoMode: root.passwordMode ? TextInput.Password : TextInput.Normal
            color: Theme.foreground
            selectionColor: Theme.alpha(Theme.primary, 0.35)
            selectedTextColor: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            Accessible.role: Accessible.EditableText
            Accessible.name: root.placeholder

            onTextChanged: root.edited(text)
            onEditingFinished: root.editingDone()
            onAccepted: root.accepted()

            Text {
                visible: input.text.length === 0 && root.placeholder.length > 0
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                elide: Text.ElideRight
                text: root.placeholder
                color: Theme.on_surface_variant
                font: input.font
            }
        }

        RowLayout {
            id: trailingSlot
            spacing: 4
            visible: children.length > 0
        }
    }
}
