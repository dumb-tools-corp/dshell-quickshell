import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Material 3 Expressive labeled text-field preference row (wraps M3TextField).
ColumnLayout {
    id: tr

    property string label: ""
    property string hint: ""
    property string placeholder: ""
    property string value: ""
    readonly property bool editing: tf.inputFocus

    signal committed(string v)
    signal editFocusChanged(var editor, bool active)

    onEditingChanged: tr.editFocusChanged(tr, tr.editing)

    Layout.fillWidth: true
    spacing: 4
    opacity: enabled ? 1.0 : 0.45

    onValueChanged: {
        if (!tf.inputFocus && tf.text !== tr.value)
            tf.text = tr.value;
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

    M3TextField {
        id: tf
        Layout.fillWidth: true
        fieldHeight: Theme.sf(34)
        variant: "outlined"
        enabled: tr.enabled
        placeholder: tr.placeholder
        Component.onCompleted: tf.text = tr.value
        onAccepted: {
            tr.committed(text);
            tf.inputItem.focus = false;
        }
        onEditingDone: {
            if (text !== tr.value) tr.committed(text);
        }
    }
}
