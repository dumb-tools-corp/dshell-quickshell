import QtQuick
import QtQuick.Layouts
import "../popups"
import ".."

// Generic Schema-Driven Widget Settings Editor tab for WidgetEditorView.
Flickable {
    id: schemaFlick

    required property var hostView
    readonly property var view: schemaFlick.hostView

    visible: view.editorTab === "settings" && view.editingCustomSettingsUrl.length === 0 && view.editingSchema.length > 0
    Layout.fillWidth: true
    Layout.fillHeight: true
    contentWidth: width
    contentHeight: schemaCol.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    ColumnLayout {
        id: schemaCol
        width: parent.width
        spacing: 12

        Repeater {
            model: view.editingSchema
            delegate: ColumnLayout {
                id: sField
                required property var modelData
                Layout.fillWidth: true
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    visible: sField.modelData.type === "toggle"

                    Text {
                        Layout.fillWidth: true
                        text: sField.modelData.label
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }

                    ToggleSwitch {
                        checked: !!(view.schemaDraft && view.schemaDraft.hasOwnProperty(sField.modelData.key)
                                    ? view.schemaDraft[sField.modelData.key]
                                    : sField.modelData.fallback)
                        onToggled: view.updateSchemaField(sField.modelData.key, !checked, true)
                    }
                }

                Text {
                    visible: sField.modelData.type !== "toggle"
                    text: sField.modelData.label
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }

                Rectangle {
                    visible: sField.modelData.type === "text" || sField.modelData.type === "number" || sField.modelData.type === "color"
                    Layout.fillWidth: true
                    height: 32
                    radius: Config.cornerRadius
                    color: Theme.surface
                    border.width: 1
                    border.color: sfInput.activeFocus ? Theme.primary : Theme.outline_variant

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        Rectangle {
                            visible: sField.modelData.type === "color"
                            implicitWidth: 16
                            implicitHeight: 16
                            radius: Math.min(3, Config.cornerRadius)
                            border.width: 1
                            border.color: Theme.outline_variant
                            color: {
                                const v = String(sfInput.text || "").trim();
                                return /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(v) ? v : Theme.primary;
                            }
                        }

                        TextInput {
                            id: sfInput
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            verticalAlignment: Text.AlignVCenter
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                            selectByMouse: true
                            clip: true
                            text: String(view.schemaDraft && view.schemaDraft.hasOwnProperty(sField.modelData.key)
                                         ? view.schemaDraft[sField.modelData.key]
                                         : (sField.modelData.fallback !== undefined ? sField.modelData.fallback : ""))
                            onTextEdited: view.updateSchemaField(sField.modelData.key, text, false)
                            onAccepted: view.saveSchemaDraft(true)
                        }
                    }
                }

                RowLayout {
                    visible: sField.modelData.type === "path"
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        height: 32
                        radius: Config.cornerRadius
                        color: Theme.surface
                        border.width: 1
                        border.color: sfPathIn.activeFocus ? Theme.primary : Theme.outline_variant

                        TextInput {
                            id: sfPathIn
                            anchors.fill: parent
                            anchors.margins: 8
                            verticalAlignment: Text.AlignVCenter
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                            selectByMouse: true
                            clip: true
                            text: String(view.schemaDraft && view.schemaDraft.hasOwnProperty(sField.modelData.key)
                                         ? view.schemaDraft[sField.modelData.key]
                                         : (sField.modelData.fallback !== undefined ? sField.modelData.fallback : ""))
                            onTextEdited: view.updateSchemaField(sField.modelData.key, text, false)
                            onAccepted: view.saveSchemaDraft(true)
                        }
                    }

                    Rectangle {
                        width: sfPickRow.implicitWidth + 14
                        height: 32
                        radius: Config.cornerRadius
                        color: sfPickM.containsMouse ? Theme.primary : Theme.surface_variant
                        border.width: 1
                        border.color: sfPickM.containsMouse ? Theme.primary : Theme.outline_variant

                        Row {
                            id: sfPickRow
                            anchors.centerIn: parent
                            spacing: 5
                            Text { text: Theme.icon("󰉋"); color: sfPickM.containsMouse ? Theme.on_primary : Theme.primary; font.family: Theme.iconFontFor("󰉋"); font.pixelSize: Theme.fontSize }
                            Text { text: "Browse"; color: sfPickM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true }
                        }
                        MouseArea {
                            id: sfPickM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.openNativeFolderPicker("schema:" + sField.modelData.key, "Select " + sField.modelData.label, "Select", true, sfPathIn.text)
                        }
                    }
                }

                Flow {
                    visible: sField.modelData.type === "choice" || sField.modelData.type === "select"
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: Array.isArray(sField.modelData.choices) ? sField.modelData.choices : []
                        delegate: Rectangle {
                            id: chBtn
                            required property string modelData
                            readonly property bool sel: String(view.schemaDraft && view.schemaDraft.hasOwnProperty(sField.modelData.key)
                                                               ? view.schemaDraft[sField.modelData.key]
                                                               : sField.modelData.fallback) === modelData
                            height: 28
                            width: chLbl.implicitWidth + 18
                            radius: Config.cornerRadius
                            color: sel ? Theme.primary : Theme.surface
                            border.width: 1
                            border.color: sel ? Theme.primary : Theme.outline_variant

                            Text {
                                id: chLbl
                                anchors.centerIn: parent
                                text: chBtn.modelData
                                color: chBtn.sel ? Theme.on_primary : Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                font.bold: chBtn.sel
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: view.updateSchemaField(sField.modelData.key, chBtn.modelData, true)
                            }
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                width: 112
                height: 32
                radius: Config.cornerRadius
                color: saveSchemaM.containsMouse ? Qt.lighter(Theme.primary, 1.1) : Theme.primary
                Text {
                    anchors.centerIn: parent
                    text: "Save Settings"
                    color: Theme.on_primary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    font.bold: true
                }
                MouseArea {
                    id: saveSchemaM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.saveSchemaDraft(true)
                }
            }

            Rectangle {
                width: 96
                height: 32
                radius: Config.cornerRadius
                color: defSchemaM.containsMouse ? Theme.surface_variant : Theme.surface
                border.width: 1
                border.color: Theme.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: "Defaults"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                }
                MouseArea {
                    id: defSchemaM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const defs = {};
                        for (let i = 0; i < view.editingSchema.length; i++) {
                            defs[view.editingSchema[i].key] = view.editingSchema[i].fallback;
                        }
                        view.schemaDraft = defs;
                        view.saveSchemaDraft(true);
                    }
                }
            }
        }
    }
}
