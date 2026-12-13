import QtQuick
import QtQuick.Layouts
import ".."

// Unified labelled setting row: ToggleSwitch ("bool"), editable stepper pill ("int" | "real"),
// segmented choice pills ("choice"), or custom trailing controls ("custom").
RowLayout {
    id: row

    property string label: ""
    property string hint: ""
    property string type: "bool"   // "bool" | "int" | "real" | "choice" | "custom"
    property string unit: ""
    property var value: false
    property real min: 0
    property real max: 0
    property real step: 1
    property real scale: 1
    property var choices: []       // [{ val, label }] when type === "choice"
    default property alias trailing: customSlot.data

    readonly property bool editing: numIn.activeFocus
    signal changedTo(var v)
    signal editFocusChanged(var editor, bool active)

    Layout.fillWidth: true
    spacing: 8
    opacity: enabled ? 1.0 : 0.45

    onEditingChanged: row.editFocusChanged(row, row.editing)

    function _clamp(v, lo, hi) {
        return Math.max(lo, Math.min(hi, v));
    }

    function _snap(v, s) {
        const decimals = (String(s).split(".")[1] || "").length;
        return Number(Number(v).toFixed(decimals));
    }

    function displayNumber() {
        const scaled = Number(row.value) / row.scale;
        if (isNaN(scaled)) return "0";
        if (row.type === "real") return scaled.toFixed(2);
        if (row.scale > 1 && !Number.isInteger(scaled)) return scaled.toFixed(1);
        return String(Math.round(scaled));
    }

    function stepBy(direction) {
        const current = Number(row.value) / row.scale;
        const next = _snap(_clamp(current + direction * row.step, row.min, row.max), row.step) * row.scale;
        row.changedTo(next);
    }

    function commitTyped() {
        const raw = numIn.text.trim();
        const parsed = Number(raw);
        if (raw.length === 0 || isNaN(parsed) || !isFinite(parsed)) {
            numIn.text = row.displayNumber();
            return;
        }
        const clamped = _clamp(parsed, row.min, row.max);
        const rounded = row.type === "real" ? Number(clamped.toFixed(2)) : Math.round(clamped);
        const target = rounded * row.scale;
        if (target !== Number(row.value)) row.changedTo(target);
        numIn.text = row.type === "real" ? rounded.toFixed(2) : String(rounded);
    }

    onValueChanged: {
        if (!numIn.activeFocus) numIn.text = row.displayNumber();
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2

        Text {
            Layout.fillWidth: true
            text: row.label
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.foreground
        }

        Text {
            visible: row.hint.length > 0
            Layout.fillWidth: true
            text: row.hint
            wrapMode: Text.WordWrap
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            color: Theme.on_surface_variant
        }
    }

    ToggleSwitch {
        visible: row.type === "bool"
        checked: !!row.value
        interactive: row.enabled
        Accessible.name: row.label
        onToggled: row.changedTo(!row.value)
    }

    Rectangle {
        visible: row.type === "int" || row.type === "real"
        implicitHeight: Theme.sf(28)
        implicitWidth: stepperRow.implicitWidth + 4
        radius: Theme.radiusPill
        color: Theme.surface
        border.width: 1
        border.color: numIn.activeFocus ? Theme.primary : Theme.outline_variant

        Behavior on border.color { ColorAnimation { duration: 100 } }

        RowLayout {
            id: stepperRow
            anchors.fill: parent
            anchors.margins: 2
            spacing: 0

            Rectangle {
                readonly property bool canDec: row.enabled && (Number(row.value) / row.scale) > row.min
                Layout.preferredWidth: Theme.sf(24)
                Layout.fillHeight: true
                radius: Math.max(Config.cornerRadius - 1, 2)
                color: (decM.containsMouse && canDec) ? Theme.surface_variant : "transparent"

                M3Icon {
                    anchors.centerIn: parent
                    icon: "remove"
                    size: Theme.sf(13)
                    color: parent.canDec ? Theme.foreground : Theme.outline
                }

                MouseArea {
                    id: decM
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: parent.canDec
                    cursorShape: parent.canDec ? Qt.PointingHandCursor : Qt.ArrowCursor
                    Accessible.role: Accessible.Button
                    Accessible.name: "Decrease " + row.label
                    onClicked: row.stepBy(-1)
                }
            }

            Row {
                Layout.leftMargin: 4
                Layout.rightMargin: 4
                spacing: 2

                TextInput {
                    id: numIn
                    width: Math.max(Theme.sf(26), contentWidth + 4)
                    height: Theme.sf(24)
                    horizontalAlignment: TextInput.AlignHCenter
                    verticalAlignment: TextInput.AlignVCenter
                    enabled: row.enabled
                    selectByMouse: true
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.on_primary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.foreground
                    Accessible.role: Accessible.EditableText
                    Accessible.name: row.label

                    Component.onCompleted: numIn.text = row.displayNumber()
                    onAccepted: { row.commitTyped(); focus = false; }
                    onActiveFocusChanged: {
                        if (activeFocus) selectAll();
                        else row.commitTyped();
                    }
                    Keys.onEscapePressed: (ev) => {
                        ev.accepted = true;
                        numIn.text = row.displayNumber();
                        numIn.focus = false;
                    }
                }

                Text {
                    visible: row.unit.length > 0 && !numIn.activeFocus
                    height: Theme.sf(24)
                    verticalAlignment: Text.AlignVCenter
                    text: row.unit
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    color: Theme.on_surface_variant
                }
            }

            Rectangle {
                readonly property bool canInc: row.enabled && (Number(row.value) / row.scale) < row.max
                Layout.preferredWidth: Theme.sf(24)
                Layout.fillHeight: true
                radius: Math.max(Config.cornerRadius - 1, 2)
                color: (incM.containsMouse && canInc) ? Theme.surface_variant : "transparent"

                M3Icon {
                    anchors.centerIn: parent
                    icon: "add"
                    size: Theme.sf(13)
                    color: parent.canInc ? Theme.foreground : Theme.outline
                }

                MouseArea {
                    id: incM
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: parent.canInc
                    cursorShape: parent.canInc ? Qt.PointingHandCursor : Qt.ArrowCursor
                    Accessible.role: Accessible.Button
                    Accessible.name: "Increase " + row.label
                    onClicked: row.stepBy(1)
                }
            }
        }
    }

    RowLayout {
        visible: row.type === "choice"
        spacing: 4

        Repeater {
            model: row.type === "choice" ? row.choices : []
            delegate: Rectangle {
                id: choicePill
                required property var modelData
                readonly property bool sel: row.value === modelData.val

                implicitWidth: Math.max(Theme.sf(32), choiceLbl.implicitWidth + 14)
                implicitHeight: Theme.sf(26)
                radius: Theme.radiusPill
                color: sel ? Theme.primary : (choiceM.containsMouse && row.enabled ? Theme.surfaceContainerHighest : Theme.surface)
                border.width: 1
                border.color: sel ? Theme.primary : Theme.outline_variant
                Accessible.role: Accessible.RadioButton
                Accessible.checked: sel
                Accessible.name: row.label + " " + modelData.label

                Behavior on color { ColorAnimation { duration: 100 } }

                Text {
                    id: choiceLbl
                    anchors.centerIn: parent
                    text: choicePill.modelData.label
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    font.bold: choicePill.sel
                    color: choicePill.sel ? Theme.on_primary : Theme.foreground
                }

                MouseArea {
                    id: choiceM
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: row.enabled
                    cursorShape: row.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: row.changedTo(choicePill.modelData.val)
                }
            }
        }
    }

    RowLayout {
        id: customSlot
        visible: row.type === "custom"
        spacing: 4
    }
}
