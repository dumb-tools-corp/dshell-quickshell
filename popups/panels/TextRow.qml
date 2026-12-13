import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

ColumnLayout {
    id: tr

    property string label: ""
    property string hint: ""
    property string placeholder: ""
    property string value: ""
    readonly property bool editing: tin.activeFocus

    signal committed(string v)
    signal editFocusChanged(var editor, bool active)

    onEditingChanged: tr.editFocusChanged(tr, tr.editing)

    Layout.fillWidth: true
    spacing: 4
    opacity: enabled ? 1.0 : 0.45

    onValueChanged: {
        if (!tin.activeFocus && tin.text !== tr.value)
            tin.text = tr.value;
    }

    Text {
        Layout.fillWidth: true
        text: tr.label
        elide: Text.ElideRight
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.foreground
    }

    Text {
        visible: tr.hint.length > 0
        Layout.fillWidth: true
        text: tr.hint
        wrapMode: Text.WordWrap
        font.family: Theme.fontFamily
        font.pixelSize: Theme.sf(10)
        color: Theme.on_surface_variant
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: Theme.sf(30)
        radius: Config.cornerRadius
        color: Theme.surface
        border.width: 1
        border.color: tin.activeFocus ? Theme.primary : Theme.outline_variant

        Behavior on border.color { ColorAnimation { duration: 100 } }

        TextInput {
            id: tin
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            enabled: tr.enabled
            selectByMouse: true
            selectionColor: Theme.primary
            selectedTextColor: Theme.on_primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.foreground
            Accessible.role: Accessible.EditableText
            Accessible.name: tr.label

            Component.onCompleted: tin.text = tr.value
            onAccepted: {
                tr.committed(text);
                focus = false;
            }
            onActiveFocusChanged: {
                if (!activeFocus && text !== tr.value)
                    tr.committed(text);
            }
            Keys.onEscapePressed: (ev) => {
                ev.accepted = true;
                tin.text = tr.value;
                tin.focus = false;
            }

            Text {
                visible: tin.text.length === 0 && tr.placeholder.length > 0
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                elide: Text.ElideRight
                text: tr.placeholder
                font: tin.font
                color: Theme.outline
            }
        }
    }
}
