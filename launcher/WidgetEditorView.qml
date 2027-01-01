import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import ".."

// Inline Base UI Settings & Permissions Editor view for WidgetsView (opened via edit icon).
Rectangle {
    id: editorRoot

    required property var hostView
    readonly property var view: editorRoot.hostView

    visible: view.isEditing
    Layout.fillWidth: true
    Layout.fillHeight: true
    radius: Theme.launcherCardRadius
    color: Theme.bg2
    border.width: Theme.strokeThin
    border.color: Theme.stroke2

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: Theme.spaceM

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spaceMNudge

            BaseButton {
                variant: "secondary"
                size: "xs"
                icon: "arrow-left"
                label: "Back"
                accessibleName: "Back to widgets list"
                onClicked: view.closeEditor()
            }

            Text {
                Layout.fillWidth: true
                text: {
                    const meta = view.editingMeta;
                    return meta ? meta.name : "Widget";
                }
                elide: Text.ElideRight
                color: Theme.fg1
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSubtitle2
                font.weight: Font.DemiBold
            }

            // Base UI Sliding Indicator Tabs
            BaseTabs {
                fillWidth: false
                tabHeight: 34
                activeId: view.editorTab
                tabs: view.editingHasSettingsForm
                    ? [
                        { id: "settings",    icon: "settings", label: "Settings" },
                        { id: "permissions", icon: "lock",     label: "Permissions" }
                    ]
                    : [
                        { id: "permissions", icon: "lock",     label: "Permissions" }
                    ]
                onSelected: (id) => { view.editorTab = id; }
            }
        }

        BaseDivider {}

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
            ScrollBar.vertical: BaseScrollBar {}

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
                    fontFamily: Theme.widgetFontFamily,
                    monoFontFamily: Theme.widgetFontFamily,
                    fontSize: Theme.fontSize,
                    fontSizeSmall: Theme.fontSizeSmall,
                    fontSizeLarge: Theme.fontSizeLarge,
                    cornerRadius: Theme.windowRounding,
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
