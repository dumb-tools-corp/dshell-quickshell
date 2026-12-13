import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

ColumnLayout {
    id: le

    property string label: ""
    property string hint: ""
    property string placeholder: ""
    property string emptyText: ""
    property var items: []
    property bool shortenHome: false
    readonly property bool editing: addIn.activeFocus

    signal added(string text)
    signal removed(string text)
    signal editFocusChanged(var editor, bool active)

    onEditingChanged: le.editFocusChanged(le, le.editing)

    Layout.fillWidth: true
    spacing: 6
    opacity: enabled ? 1.0 : 0.45

    function formatItem(raw) {
        const s = String(raw || "");
        if (!le.shortenHome) return s;
        const home = Config.expandHome("~").replace(/\/+$/, "");
        if (home.length > 0 && s === home) return "~";
        if (home.length > 0 && s.indexOf(home + "/") === 0) return "~" + s.slice(home.length);
        return s;
    }

    function submitInput() {
        const val = addIn.text.trim();
        if (val.length === 0) return;
        le.added(val);
        addIn.text = "";
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.fillWidth: true
            text: le.label
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.foreground
        }

        Text {
            text: String(le.items.length)
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
            color: Theme.on_surface_variant
        }
    }

    Text {
        visible: le.hint.length > 0
        Layout.fillWidth: true
        text: le.hint
        wrapMode: Text.WordWrap
        font.family: Theme.fontFamily
        font.pixelSize: Theme.sf(10)
        color: Theme.on_surface_variant
    }

    Text {
        visible: le.items.length === 0 && le.emptyText.length > 0
        Layout.fillWidth: true
        text: le.emptyText
        wrapMode: Text.WordWrap
        font.family: Theme.fontFamily
        font.pixelSize: Theme.sf(10)
        font.italic: true
        color: Theme.outline
    }

    Flow {
        id: flow
        visible: le.items.length > 0
        Layout.fillWidth: true
        spacing: 5

        Repeater {
            model: le.items
            delegate: Rectangle {
                id: chip
                required property var modelData
                readonly property string rawStr: String(modelData)
                readonly property real maxW: Math.max(80, flow.width)

                height: Theme.sf(24)
                width: Math.min(chipLayout.implicitWidth + 12, maxW)
                radius: Math.max(Config.cornerRadius, 3)
                color: Theme.surface
                border.width: 1
                border.color: xM.containsMouse ? Theme.alpha(Theme.error, 0.65) : Theme.outline_variant

                Behavior on border.color { ColorAnimation { duration: 100 } }

                RowLayout {
                    id: chipLayout
                    anchors.fill: parent
                    anchors.leftMargin: 7
                    anchors.rightMargin: 5
                    spacing: 5

                    Text {
                        Layout.fillWidth: true
                        text: le.formatItem(chip.rawStr)
                        elide: le.shortenHome ? Text.ElideMiddle : Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(11)
                        color: Theme.foreground
                    }

                    Rectangle {
                        Layout.preferredWidth: Theme.sf(15)
                        Layout.preferredHeight: Theme.sf(15)
                        radius: Math.max(Config.cornerRadius, 2)
                        color: xM.containsMouse ? Theme.error : Theme.alpha(Theme.foreground, 0.08)

                        Text {
                            anchors.centerIn: parent
                            text: "×"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(11)
                            font.bold: true
                            color: xM.containsMouse ? Theme.on_error : Theme.on_surface_variant
                        }

                        MouseArea {
                            id: xM
                            anchors.fill: parent
                            anchors.margins: -3
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            enabled: le.enabled
                            Accessible.role: Accessible.Button
                            Accessible.name: "Remove " + chip.rawStr
                            onClicked: le.removed(chip.rawStr)
                        }
                    }
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Theme.sf(30)
            radius: Config.cornerRadius
            color: Theme.surface
            border.width: 1
            border.color: addIn.activeFocus ? Theme.primary : Theme.outline_variant

            Behavior on border.color { ColorAnimation { duration: 100 } }

            TextInput {
                id: addIn
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                enabled: le.enabled
                selectByMouse: true
                selectionColor: Theme.primary
                selectedTextColor: Theme.on_primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.foreground
                Accessible.role: Accessible.EditableText
                Accessible.name: "Add to " + le.label

                onAccepted: le.submitInput()
                Keys.onEscapePressed: (ev) => {
                    ev.accepted = true;
                    addIn.text = "";
                    addIn.focus = false;
                }

                Text {
                    visible: addIn.text.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    elide: Text.ElideRight
                    text: le.placeholder
                    font: addIn.font
                    color: Theme.outline
                }
            }
        }

        Rectangle {
            readonly property bool canAdd: le.enabled && addIn.text.trim().length > 0
            implicitWidth: Theme.sf(30)
            implicitHeight: Theme.sf(30)
            radius: Config.cornerRadius
            color: canAdd
                ? (addBtnM.containsMouse ? Qt.lighter(Theme.primary, 1.08) : Theme.primary)
                : (addBtnM.containsMouse ? Theme.surface_variant : Theme.surface)
            border.width: 1
            border.color: canAdd ? Theme.primary : Theme.outline_variant
            Accessible.role: Accessible.Button
            Accessible.name: "Add to " + le.label

            Behavior on color { ColorAnimation { duration: 100 } }

            Text {
                anchors.centerIn: parent
                text: Theme.icon("󰐕")
                font.family: Theme.iconFontFor("󰐕")
                font.pixelSize: Math.max(11, Math.round(14 * Config.fontScale))
                color: parent.canAdd ? Theme.on_primary : Theme.on_surface_variant
            }

            MouseArea {
                id: addBtnM
                anchors.fill: parent
                hoverEnabled: true
                enabled: parent.canAdd
                cursorShape: parent.canAdd ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: le.submitInput()
            }
        }
    }
}
