import QtQuick
import QtQuick.Layouts
import Quickshell
import "../popups"
import ".."

// Inline Settings & Permissions Editor view for WidgetsView (opened via pen icon).
Rectangle {
    id: editorRoot

    required property var hostView
    readonly property var view: editorRoot.hostView

    Timer {
        id: uninstallResetTimer
        interval: 3500
        repeat: false
        onTriggered: if (editorRoot.hostView) editorRoot.hostView.confirmUninstall = false
    }

    visible: view.isEditing
    Layout.fillWidth: true
    Layout.fillHeight: true
    radius: Config.cornerRadius
    color: Theme.alpha(Theme.surface_variant, 0.45)
    border.width: 1
    border.color: Theme.outline_variant

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                width: backLbl.implicitWidth + 16
                height: 26
                radius: Config.cornerRadius
                color: backM.containsMouse ? Theme.alpha(Theme.primary, 0.18) : Theme.surface
                border.width: 1
                border.color: Theme.outline_variant

                Accessible.role: Accessible.Button
                Accessible.name: "Back to widgets list"

                Text {
                    id: backLbl
                    anchors.centerIn: parent
                    text: "󰁍 Back"
                    color: Theme.primary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
                MouseArea {
                    id: backM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.closeEditor()
                }
            }

            Text {
                Layout.fillWidth: true
                text: {
                    const meta = view.editingMeta;
                    return meta ? meta.name : "Widget";
                }
                elide: Text.ElideRight
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeLarge
                font.bold: true
            }

            // Inspector Tabs: Settings | Permissions & Info
            Row {
                spacing: 4

                Rectangle {
                    visible: view.editingHasSettingsForm
                    width: setTabLbl.implicitWidth + 16
                    height: 26
                    radius: Config.cornerRadius
                    color: view.editorTab === "settings" ? Theme.alpha(Theme.primary, 0.20) : Theme.surface
                    border.width: 1
                    border.color: view.editorTab === "settings" ? Theme.primary : Theme.outline_variant
                    Accessible.role: Accessible.PageTab
                    Accessible.name: "Widget Settings tab"

                    Text {
                        id: setTabLbl
                        anchors.centerIn: parent
                        text: "󰒓 Settings"
                        color: view.editorTab === "settings" ? Theme.primary : Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: view.editorTab === "settings"
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.editorTab = "settings"
                    }
                }

                Rectangle {
                    width: permTabLbl.implicitWidth + 16
                    height: 26
                    radius: Config.cornerRadius
                    color: view.editorTab === "permissions" ? Theme.alpha(Theme.primary, 0.20) : Theme.surface
                    border.width: 1
                    border.color: view.editorTab === "permissions" ? Theme.primary : Theme.outline_variant
                    Accessible.role: Accessible.PageTab
                    Accessible.name: "Widget Permissions and Info tab"

                    Text {
                        id: permTabLbl
                        anchors.centerIn: parent
                        text: "󰌾 Permissions"
                        color: view.editorTab === "permissions" ? Theme.primary : Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: view.editorTab === "permissions"
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.editorTab = "permissions"
                    }
                }
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

        // Custom Package Settings.qml Loader (for built-in and external packages shipping a custom Settings.qml)
        Flickable {
            visible: view.editorTab === "settings" && view.editingCustomSettingsUrl.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: customSettingsLoader.item ? customSettingsLoader.item.implicitHeight : 120
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            QtObject {
                id: settingsWidgetApi
                readonly property string widgetId: view.editingTarget
                readonly property int revision: WidgetRegistry.revision + WidgetRegistry.kvRevision
                readonly property var theme: ({
                    foreground: Theme.foreground,
                    surface: Theme.surface,
                    surface_variant: Theme.surface_variant,
                    on_surface_variant: Theme.on_surface_variant,
                    primary: Theme.primary,
                    on_primary: Theme.on_primary,
                    warning: Theme.warning,
                    error: Theme.error,
                    success: Theme.success,
                    outline: Theme.outline,
                    outline_variant: Theme.outline_variant,
                    fontFamily: Theme.fontFamily,
                    fontSize: Theme.fontSize,
                    fontSizeSmall: Theme.fontSizeSmall,
                    fontSizeLarge: Theme.fontSizeLarge,
                    cornerRadius: Config.cornerRadius,
                    isDark: Theme.isDark
                })
                function hasPermission(permId) {
                    return WidgetRegistry.hasPermission(view.editingTarget, permId);
                }
                function getSetting(key, fallback) {
                    const _r = WidgetRegistry.kvRevision;
                    const map = WidgetRegistry.getExternalSettings(view.editingTarget);
                    if (map && map.hasOwnProperty(key)) return map[key];
                    return fallback;
                }
                function setSetting(key, value) {
                    const obj = {};
                    obj[String(key)] = value;
                    return WidgetRegistry.saveExternalSettings(view.editingTarget, obj);
                }
                function setSettings(obj) {
                    if (!obj || typeof obj !== "object") return false;
                    return WidgetRegistry.saveExternalSettings(view.editingTarget, obj);
                }
                function notify(msg) {
                    if (msg) Notify.status(String(msg));
                }
                function openPermissions() {
                    view.editorTab = "permissions";
                }
            }

            Loader {
                id: customSettingsLoader
                width: parent.width
                active: view.isEditing && view.editorTab === "settings" && view.editingCustomSettingsUrl.length > 0
                source: active ? (view.editingCustomSettingsUrl + "?v=" + String((view.editingMeta && view.editingMeta.qmlSha256) || "1")) : ""
                onLoaded: {
                    if (!item) return;
                    if (item.widgetId !== undefined) item.widgetId = view.editingTarget;
                    if (item.widgetMeta !== undefined) item.widgetMeta = view.editingMeta;
                    if (item.widgetApi !== undefined) item.widgetApi = settingsWidgetApi;
                }
            }
        }

        // 7. Generic Schema-Driven Widget Settings Editor
        Flickable {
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
                                    Text { text: "󰉋"; color: sfPickM.containsMouse ? Theme.on_primary : Theme.primary; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize }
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

        // 8. Permissions & Info Tab
        Flickable {
            visible: view.editorTab === "permissions"
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: permTabCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: permTabCol
                width: parent.width
                spacing: 10

                // Metadata & Trust Summary Card
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: metaInfoCol.implicitHeight + 16
                    radius: Config.cornerRadius
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.outline_variant

                    ColumnLayout {
                        id: metaInfoCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 8
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: view.editingMeta ? view.editingMeta.icon : "󰕮"
                                color: Theme.primary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(18)
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    Layout.fillWidth: true
                                    text: view.editingMeta ? view.editingMeta.name : ""
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize
                                    font.bold: true
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: {
                                        if (!view.editingMeta) return "";
                                        return view.editingMeta.id + " · " + view.editingMeta.category + " · " + (view.editingMeta.source === "builtin" ? "Built-in" : ("v" + view.editingMeta.version));
                                    }
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                }
                            }

                            Rectangle {
                                readonly property bool isBuiltin: !view.editingMeta || view.editingMeta.source === "builtin"
                                readonly property bool isPriv: view.editingMeta && Array.isArray(view.editingMeta.auditFlags) && view.editingMeta.auditFlags.length > 0
                                implicitWidth: infoBadgeLbl.implicitWidth + 12
                                implicitHeight: 20
                                radius: Math.min(4, Config.cornerRadius)
                                color: Theme.alpha(isPriv ? Theme.warning : (isBuiltin ? Theme.success : Theme.primary), 0.16)
                                border.width: 1
                                border.color: Theme.alpha(isPriv ? Theme.warning : (isBuiltin ? Theme.success : Theme.primary), 0.55)

                                Text {
                                    id: infoBadgeLbl
                                    anchors.centerIn: parent
                                    text: parent.isBuiltin ? "Built-in" : (parent.isPriv ? "Privileged QML" : "External")
                                    color: parent.isPriv ? Theme.warning : (parent.isBuiltin ? Theme.success : Theme.primary)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(9)
                                    font.bold: true
                                }
                            }
                        }

                        Text {
                            visible: text.length > 0
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: view.editingMeta ? view.editingMeta.desc : ""
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        Text {
                            visible: view.editingMeta && view.editingMeta.path.length > 0
                            Layout.fillWidth: true
                            elide: Text.ElideMiddle
                            text: "Path: " + (view.editingMeta ? Config.tildePath(view.editingMeta.path) : "")
                            color: Theme.outline
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }

                        Text {
                            visible: view.editingMeta && view.editingMeta.qmlSha256.length > 0
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: view.editingMeta ? ("SHA-256: " + view.editingMeta.qmlSha256.slice(0, 16) + "… (manifest " + view.editingMeta.manifestSha256.slice(0, 10) + "…)") : ""
                            color: Theme.outline
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                        }
                    }
                }

                // Built-in legacy notice (only for unmigrated widgets without manifest/SQLite permissions)
                Rectangle {
                    visible: view.editingMeta && !view.editingIsPackage
                    Layout.fillWidth: true
                    implicitHeight: 40
                    radius: Config.cornerRadius
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.outline_variant

                    Text {
                        anchors.centerIn: parent
                        text: "Legacy built-in widget (not yet migrated to manifest permissions)."
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }

                // Package widget permissions toggles (both migrated Built-in packages & External packages)
                ColumnLayout {
                    visible: view.editingMeta && view.editingIsPackage
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: "PERMISSIONS"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                    }

                    Rectangle {
                        visible: !view.editingMeta || !Array.isArray(view.editingMeta.permissions) || view.editingMeta.permissions.length === 0
                        Layout.fillWidth: true
                        implicitHeight: 36
                        radius: Config.cornerRadius
                        color: Theme.surface
                        border.width: 1
                        border.color: Theme.outline_variant
                        Text {
                            anchors.centerIn: parent
                            text: "No special permissions requested."
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }

                    Repeater {
                        model: (view.editingMeta && Array.isArray(view.editingMeta.permissions)) ? view.editingMeta.permissions : []
                        delegate: Rectangle {
                            id: edPermRow
                            required property var modelData
                            readonly property bool isGranted: modelData.state === "granted"
                            readonly property bool isRisky: WidgetRegistry.isHighRiskPermission(modelData.id)

                            Layout.fillWidth: true
                            implicitHeight: edPermIn.implicitHeight + 14
                            radius: Config.cornerRadius
                            color: isGranted ? Theme.alpha(isRisky ? Theme.warning : Theme.primary, 0.10) : Theme.surface
                            border.width: 1
                            border.color: isGranted ? Theme.alpha(isRisky ? Theme.warning : Theme.primary, 0.45) : Theme.outline_variant

                            RowLayout {
                                id: edPermIn
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Text {
                                    text: WidgetRegistry.permissionGlyph(edPermRow.modelData.id)
                                    color: edPermRow.isRisky ? Theme.warning : (edPermRow.isGranted ? Theme.primary : Theme.on_surface_variant)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeLarge
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    Text {
                                        text: WidgetRegistry.permissionLabel(edPermRow.modelData.id)
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        font.bold: true
                                    }
                                    Text {
                                        visible: (edPermRow.modelData.reason || "").length > 0
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap
                                        text: edPermRow.modelData.reason || ""
                                        color: Theme.on_surface_variant
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(10)
                                    }
                                    Text {
                                        visible: Array.isArray(edPermRow.modelData.scope) && edPermRow.modelData.scope.length > 0
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: "Scope: " + (Array.isArray(edPermRow.modelData.scope) ? edPermRow.modelData.scope.join(", ") : "")
                                        color: Theme.outline
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(9)
                                    }
                                }

                                ToggleSwitch {
                                    checked: edPermRow.isGranted
                                    Accessible.role: Accessible.CheckBox
                                    Accessible.name: "Toggle " + WidgetRegistry.permissionLabel(edPermRow.modelData.id)
                                    onToggled: WidgetRegistry.setPermission(view.editingTarget, edPermRow.modelData.id, edPermRow.isGranted ? "denied" : "granted")
                                }
                            }
                        }
                    }

                    // External widget management buttons
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        spacing: 8

                        Rectangle {
                            implicitWidth: revDlgLbl.implicitWidth + 18
                            implicitHeight: 28
                            radius: Config.cornerRadius
                            color: revDlgM.containsMouse ? Theme.surface_variant : Theme.surface
                            border.width: 1
                            border.color: Theme.outline_variant
                            Text {
                                id: revDlgLbl
                                anchors.centerIn: parent
                                text: "Review Prompt"
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                            }
                            MouseArea {
                                id: revDlgM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: WidgetRegistry.requestReview(view.editingTarget)
                            }
                        }

                        Rectangle {
                            implicitWidth: clrKvLbl.implicitWidth + 18
                            implicitHeight: 28
                            radius: Config.cornerRadius
                            color: clrKvM.containsMouse ? Theme.surface_variant : Theme.surface
                            border.width: 1
                            border.color: Theme.outline_variant
                            Text {
                                id: clrKvLbl
                                anchors.centerIn: parent
                                text: "Clear Data"
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                            }
                            MouseArea {
                                id: clrKvM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    WidgetRegistry.clearKv(view.editingTarget, "");
                                    Notify.status("Cleared stored data for " + (view.editingMeta ? view.editingMeta.name : view.editingTarget));
                                }
                            }
                        }

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            visible: view.editingMeta && view.editingMeta.source !== "builtin"
                            implicitWidth: uninstLbl.implicitWidth + 18
                            implicitHeight: 28
                            radius: Config.cornerRadius
                            color: view.confirmUninstall ? Theme.error : (uninstM.containsMouse ? Theme.alpha(Theme.error, 0.16) : Theme.surface)
                            border.width: 1
                            border.color: Theme.error
                            Text {
                                id: uninstLbl
                                anchors.centerIn: parent
                                text: view.confirmUninstall ? "Confirm Uninstall" : "Uninstall"
                                color: view.confirmUninstall ? Theme.on_error : Theme.error
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                font.bold: view.confirmUninstall
                            }
                            MouseArea {
                                id: uninstM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (view.confirmUninstall) {
                                        view.uninstallExternalWidget(view.editingTarget, true);
                                    } else {
                                        view.confirmUninstall = true;
                                        uninstallResetTimer.restart();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Item { Layout.fillHeight: true; visible: view.editorTab === "settings" && view.editingCustomSettingsUrl.length === 0 && view.editingSchema.length === 0 }
    }
}
