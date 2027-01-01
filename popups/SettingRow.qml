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
    spacing: Theme.spaceS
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
        spacing: Theme.spaceXXS

        Text {
            Layout.fillWidth: true
            text: row.label
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.fg1
        }

        Text {
            visible: row.hint.length > 0
            Layout.fillWidth: true
            text: row.hint
            wrapMode: Text.WordWrap
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            color: Theme.fg3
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
        implicitWidth: stepperRow.implicitWidth + Theme.spaceXS
        radius: Theme.controlRadius
        color: Theme.bg1
        border.width: Theme.strokeThin
        border.color: numIn.activeFocus ? Theme.strokeFocus : Theme.stroke1

        Behavior on border.color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }

        RowLayout {
            id: stepperRow
            anchors.fill: parent
            anchors.margins: Theme.spaceXXS
            spacing: 0

            BaseIconButton {
                readonly property bool canDec: row.enabled && (Number(row.value) / row.scale) > row.min
                Layout.preferredWidth: Theme.sf(24)
                Layout.fillHeight: true
                buttonSize: Theme.sf(24)
                iconSize: Theme.sf(13)
                icon: "minus"
                variant: "transparent"
                enabled: canDec
                accessibleName: "Decrease " + row.label
                onClicked: row.stepBy(-1)
            }

            Row {
                Layout.leftMargin: Theme.spaceXS
                Layout.rightMargin: Theme.spaceXS
                spacing: Theme.spaceXXS

                TextInput {
                    id: numIn
                    width: Math.max(Theme.sf(26), contentWidth + Theme.spaceXS)
                    height: Theme.sf(24)
                    horizontalAlignment: TextInput.AlignHCenter
                    verticalAlignment: TextInput.AlignVCenter
                    enabled: row.enabled
                    selectByMouse: true
                    selectionColor: Theme.alpha(Theme.compoundBrandBg, 0.35)
                    selectedTextColor: Theme.fgOnBrand
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.fg1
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
                    color: Theme.fg3
                }
            }

            BaseIconButton {
                readonly property bool canInc: row.enabled && (Number(row.value) / row.scale) < row.max
                Layout.preferredWidth: Theme.sf(24)
                Layout.fillHeight: true
                buttonSize: Theme.sf(24)
                iconSize: Theme.sf(13)
                icon: "plus"
                variant: "transparent"
                enabled: canInc
                accessibleName: "Increase " + row.label
                onClicked: row.stepBy(1)
            }
        }
    }

    BaseConnectedButtonGroup {
        visible: row.type === "choice"
        options: row.type === "choice" ? row.choices.map(c => ({ value: c.val, label: c.label })) : []
        currentValue: row.value
        buttonHeight: Theme.sf(28)
        horizontalPadding: 10
        showCheckIcon: false
        enabled: row.enabled
        onSelected: (v) => row.changedTo(v)
    }

    RowLayout {
        id: customSlot
        visible: row.type === "custom"
        spacing: Theme.spaceXS
    }
}
