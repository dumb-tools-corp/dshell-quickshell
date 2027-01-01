import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."

// Base UI Schema-Driven Widget Settings Editor tab for WidgetEditorView.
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
    ScrollBar.vertical: BaseScrollBar {}

    ColumnLayout {
        id: schemaCol
        width: parent.width
        spacing: Theme.spaceM

        Repeater {
            model: view.editingSchema
            delegate: ColumnLayout {
                id: sField
                required property var modelData
                Layout.fillWidth: true
                spacing: Theme.spaceSNudge

                RowLayout {
                    Layout.fillWidth: true
                    visible: sField.modelData.type === "toggle"

                    Text {
                        Layout.fillWidth: true
                        text: sField.modelData.label
                        color: Theme.fg1
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeCaption1
                    }

                    BaseSwitch {
                        size: "small"
                        checked: !!(view.schemaDraft && view.schemaDraft.hasOwnProperty(sField.modelData.key)
                                    ? view.schemaDraft[sField.modelData.key]
                                    : sField.modelData.fallback)
                        onToggled: view.updateSchemaField(sField.modelData.key, !checked, true)
                    }
                }

                BaseCheckbox {
                    visible: sField.modelData.type === "checkbox"
                    label: sField.modelData.label
                    checked: !!(view.schemaDraft && view.schemaDraft.hasOwnProperty(sField.modelData.key)
                                ? view.schemaDraft[sField.modelData.key]
                                : sField.modelData.fallback)
                    onToggled: view.updateSchemaField(sField.modelData.key, !checked, true)
                }

                Text {
                    visible: sField.modelData.type !== "toggle" && sField.modelData.type !== "checkbox"
                    text: sField.modelData.label
                    color: Theme.fg3
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption1
                }

                BaseTextField {
                    id: sfField
                    visible: sField.modelData.type === "text" || sField.modelData.type === "number" || sField.modelData.type === "color"
                    Layout.fillWidth: true
                    fieldHeight: 36
                    variant: "outlined"
                    text: String(view.schemaDraft && view.schemaDraft.hasOwnProperty(sField.modelData.key)
                                 ? view.schemaDraft[sField.modelData.key]
                                 : (sField.modelData.fallback !== undefined ? sField.modelData.fallback : ""))
                    onEdited: (txt) => view.updateSchemaField(sField.modelData.key, txt, false)
                    onAccepted: view.saveSchemaDraft(true)

                    Rectangle {
                        visible: sField.modelData.type === "color"
                        implicitWidth: 18
                        implicitHeight: 18
                        radius: Theme.radiusMedium
                        border.width: Theme.strokeThin
                        border.color: Theme.stroke1
                        color: {
                            const v = String(sfField.text || "").trim();
                            return /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(v) ? v : Theme.brandBg;
                        }
                    }
                }

                RowLayout {
                    visible: sField.modelData.type === "path"
                    Layout.fillWidth: true
                    spacing: Theme.spaceS

                    BaseTextField {
                        id: sfPathField
                        Layout.fillWidth: true
                        fieldHeight: 36
                        variant: "outlined"
                        text: String(view.schemaDraft && view.schemaDraft.hasOwnProperty(sField.modelData.key)
                                     ? view.schemaDraft[sField.modelData.key]
                                     : (sField.modelData.fallback !== undefined ? sField.modelData.fallback : ""))
                        onEdited: (txt) => view.updateSchemaField(sField.modelData.key, txt, false)
                        onAccepted: view.saveSchemaDraft(true)
                    }

                    BaseButton {
                        variant: "secondary"
                        size: "sm"
                        icon: "folder-open"
                        label: "Browse"
                        onClicked: view.openNativeFolderPicker("schema:" + sField.modelData.key, "Select " + sField.modelData.label, "Select", true, sfPathField.text)
                    }
                }

                Flow {
                    visible: sField.modelData.type === "choice" || sField.modelData.type === "select"
                    Layout.fillWidth: true
                    spacing: Theme.spaceSNudge

                    Repeater {
                        model: Array.isArray(sField.modelData.choices) ? sField.modelData.choices : []
                        delegate: BaseChip {
                            required property string modelData
                            variant: "filter"
                            chipHeight: 28
                            label: modelData
                            selected: String(view.schemaDraft && view.schemaDraft.hasOwnProperty(sField.modelData.key)
                                             ? view.schemaDraft[sField.modelData.key]
                                             : sField.modelData.fallback) === modelData
                            onClicked: view.updateSchemaField(sField.modelData.key, modelData, true)
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spaceS

            BaseButton {
                variant: "primary"
                size: "sm"
                icon: "save"
                label: "Save Settings"
                onClicked: view.saveSchemaDraft(true)
            }

            BaseButton {
                variant: "outline"
                size: "sm"
                icon: "rotate-ccw"
                label: "Defaults"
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
