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
                    textFormat: Text.StyledText
                    text: Theme.iconLabel("󰁍", "Back")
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
                        textFormat: Text.StyledText
                        text: Theme.iconLabel("󰒓", "Settings")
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
                        textFormat: Text.StyledText
                        text: Theme.iconLabel("󰌾", "Permissions")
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
            id: customSettingsFlick
            readonly property var liveMeta: {
                const _r = WidgetRegistry.revision;
                const wid = String(view.editingTarget || "");
                return wid.length > 0 ? (WidgetRegistry.byId(wid) || view.editingMeta) : view.editingMeta;
            }
            readonly property bool requiresUnrestricted: {
                if (!liveMeta || !Array.isArray(liveMeta.auditFlags)) return false;
                const f = liveMeta.auditFlags;
                return f.indexOf("quickshell_io") >= 0 || f.indexOf("direct_process") >= 0
                    || f.indexOf("direct_fileview") >= 0 || f.indexOf("exec_detached") >= 0
                    || f.indexOf("open_url_externally") >= 0;
            }
            readonly property bool blockedByAudit: requiresUnrestricted && !WidgetRegistry.hasPermission(view.editingTarget, "unrestricted_qml")
            readonly property bool blockedByStatus: !liveMeta || liveMeta.status !== "approved"
            readonly property bool canLoadSettings: !blockedByAudit && !blockedByStatus

            visible: view.editorTab === "settings" && view.editingCustomSettingsUrl.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: canLoadSettings
                ? (customSettingsLoader.item ? customSettingsLoader.item.implicitHeight : 120)
                : blockedSettingsNotice.implicitHeight + 24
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
                    on_warning: Theme.on_warning,
                    error: Theme.error,
                    on_error: Theme.on_error,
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
                function sf(px) { return Theme.sf(px); }
                function alpha(c, a) { return Theme.alpha(c, a); }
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
                    if (!hasPermission("notifications")) return false;
                    const s = String(msg || "").trim();
                    if (!s) return false;
                    Notify.status(s);
                    return true;
                }
                function openPermissions() {
                    view.editorTab = "permissions";
                }
            }

            Loader {
                id: customSettingsLoader
                width: parent.width
                active: view.isEditing && view.editorTab === "settings" && view.editingCustomSettingsUrl.length > 0 && customSettingsFlick.canLoadSettings
                source: active ? (view.editingCustomSettingsUrl + "?v=" + String((customSettingsFlick.liveMeta && customSettingsFlick.liveMeta.qmlSha256) || "1")) : ""
                onLoaded: {
                    if (!item) return;
                    if (item.widgetId !== undefined) item.widgetId = view.editingTarget;
                    if (item.widgetMeta !== undefined) item.widgetMeta = customSettingsFlick.liveMeta;
                    if (item.widgetApi !== undefined) item.widgetApi = settingsWidgetApi;
                }
            }

            ColumnLayout {
                id: blockedSettingsNotice
                visible: !customSettingsFlick.canLoadSettings
                width: parent.width
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: customSettingsFlick.blockedByAudit ? "Custom Settings Blocked" : "Approval Required"
                    color: Theme.warning
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.bold: true
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: customSettingsFlick.blockedByAudit
                        ? "This widget uses privileged QML I/O APIs. Grant 'Privileged Direct QML I/O' in Permissions before loading its custom Settings UI."
                        : "Approve this widget in Permissions before loading its custom Settings UI."
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }

        WidgetEditorSchemaForm {
            hostView: editorRoot.hostView
        }

        WidgetEditorPermissionsTab {
            hostView: editorRoot.hostView
        }

        Item {
            Layout.fillHeight: true
            visible: view.editorTab === "settings" && view.editingCustomSettingsUrl.length === 0 && view.editingSchema.length === 0
        }
    }
}
