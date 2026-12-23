import QtQuick
import QtQuick.Layouts
import ".."

// Material 3 Expressive Search Bar (m3.material.io/components/search/overview)
// Full-pill tonal container (`surfaceContainerHigh`) with leading search icon, TextInput, and clear button.
Rectangle {
    id: root

    property alias text: input.text
    property string placeholder: "Search…"
    property string leadingIcon: "search"
    property bool readOnly: false
    property int barHeight: 40
    property int fontSize: Theme.fontSizeSmall
    readonly property alias inputFocus: input.activeFocus
    readonly property alias inputItem: input
    default property alias trailing: trailingSlot.data

    signal edited(string value)
    signal accepted()
    signal cleared()
    signal keyPressed(var ev)

    function forceInputFocus() { input.forceActiveFocus(); }
    function selectAll() { input.selectAll(); }
    function clear() {
        if (input.text.length > 0) {
            input.text = "";
            root.cleared();
        }
    }

    Layout.fillWidth: true
    implicitHeight: barHeight
    radius: Theme.radiusPill
    color: input.activeFocus ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
    border.width: input.activeFocus ? 2 : (Theme.expressive ? 0 : 1)
    border.color: input.activeFocus ? Theme.primary : Theme.outline_variant
    clip: true

    Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 8
        spacing: 8

        M3Icon {
            icon: root.leadingIcon
            size: Theme.sf(16)
            filled: input.activeFocus
            color: input.activeFocus ? Theme.primary : Theme.on_surface_variant
        }

        TextInput {
            id: input
            Layout.fillWidth: true
            verticalAlignment: TextInput.AlignVCenter
            readOnly: root.readOnly
            clip: true
            color: Theme.foreground
            selectionColor: Theme.alpha(Theme.primary, 0.35)
            selectedTextColor: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: root.fontSize
            Accessible.role: Accessible.EditableText
            Accessible.name: root.placeholder

            onTextChanged: root.edited(text)
            onAccepted: root.accepted()
            Keys.onPressed: (ev) => root.keyPressed(ev)

            Text {
                visible: input.text.length === 0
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

        M3IconButton {
            visible: input.text.length > 0 && !root.readOnly
            icon: "close"
            variant: "standard"
            buttonSize: 26
            iconSize: Theme.sf(13)
            accessibleName: "Clear search"
            onClicked: {
                input.text = "";
                root.cleared();
                input.forceActiveFocus();
            }
        }
    }
}
