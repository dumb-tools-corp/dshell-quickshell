import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."

// Base UI Permissions, Trust Summary & Package Management tab for WidgetEditorView.
Flickable {
    id: permFlick

    required property var hostView
    readonly property var view: permFlick.hostView

    Timer {
        id: uninstallResetTimer
        interval: 3500
        repeat: false
        onTriggered: if (permFlick.hostView) permFlick.hostView.confirmUninstall = false
    }

    visible: view.editorTab === "permissions"
    Layout.fillWidth: true
    Layout.fillHeight: true
    contentWidth: width
    contentHeight: permTabCol.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: BaseScrollBar {}

    ColumnLayout {
        id: permTabCol
        width: parent.width
        spacing: Theme.spaceMNudge

        // Metadata & Trust Summary Card
        BaseCard {
            variant: "filled"
            padding: Theme.spaceMNudge
            spacing: Theme.spaceSNudge

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spaceS

                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: Theme.launcherControlRadius
                    color: Theme.brandBg2
                    border.width: Theme.strokeThin
                    border.color: Theme.alpha(Theme.compoundBrandStroke, 0.30)

                    BaseIcon {
                        anchors.centerIn: parent
                        icon: (view.editingMeta && view.editingMeta.icon) ? view.editingMeta.icon : "layout-grid"
                        color: Theme.compoundBrandFg
                        size: Theme.sf(17)
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        Layout.fillWidth: true
                        text: view.editingMeta ? view.editingMeta.name : ""
                        color: Theme.fg1
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeBody1
                        font.weight: Font.DemiBold
                    }
                    Text {
                        Layout.fillWidth: true
                        text: {
                            if (!view.editingMeta) return "";
                            return view.editingMeta.id + " · " + view.editingMeta.category + " · " + (view.editingMeta.source === "builtin" ? "Built-in" : ("v" + view.editingMeta.version));
                        }
                        color: Theme.fg3
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeCaption2
                    }
                }

                BaseBadge {
                    readonly property bool isBuiltin: !view.editingMeta || view.editingMeta.source === "builtin"
                    readonly property bool isPriv: view.editingMeta && Array.isArray(view.editingMeta.auditFlags) && view.editingMeta.auditFlags.length > 0
                    text: isBuiltin ? "Built-in" : (isPriv ? "Privileged QML" : "External")
                    appearance: "tint"
                    tone: isPriv ? "warning" : (isBuiltin ? "success" : "brand")
                    compact: true
                }
            }

            Text {
                visible: text.length > 0
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: view.editingMeta ? view.editingMeta.desc : ""
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption1
            }

            Text {
                visible: view.editingMeta && view.editingMeta.path.length > 0
                Layout.fillWidth: true
                elide: Text.ElideMiddle
                text: "Path: " + (view.editingMeta ? Config.tildePath(view.editingMeta.path) : "")
                color: Theme.fg3
                font.family: Theme.monoFontFamily
                font.pixelSize: Theme.fontSizeCaption2
            }

            Text {
                visible: view.editingMeta && view.editingMeta.qmlSha256.length > 0
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: view.editingMeta ? ("SHA-256: " + view.editingMeta.qmlSha256.slice(0, 16) + "… (manifest " + view.editingMeta.manifestSha256.slice(0, 10) + "…)") : ""
                color: Theme.fg3
                font.family: Theme.monoFontFamily
                font.pixelSize: Theme.sf(9)
            }
        }

        // Built-in legacy notice (only for unmigrated widgets without manifest/SQLite permissions)
        Rectangle {
            visible: view.editingMeta && !view.editingIsPackage
            Layout.fillWidth: true
            implicitHeight: 40
            radius: Theme.launcherCardRadius
            color: Theme.bg1
            border.width: Theme.strokeThin
            border.color: Theme.stroke2

            Text {
                anchors.centerIn: parent
                text: "Legacy built-in widget (not yet migrated to manifest permissions)."
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption1
            }
        }

        // Package widget permissions toggles (both migrated Built-in packages & External packages)
        ColumnLayout {
            visible: view.editingMeta && view.editingIsPackage
            Layout.fillWidth: true
            spacing: Theme.spaceSNudge

            BaseSectionLabel {
                text: "Permissions"
            }

            Rectangle {
                visible: !view.editingMeta || !Array.isArray(view.editingMeta.permissions) || view.editingMeta.permissions.length === 0
                Layout.fillWidth: true
                implicitHeight: 36
                radius: Theme.launcherCardRadius
                color: Theme.bg1
                border.width: Theme.strokeThin
                border.color: Theme.stroke2
                Text {
                    anchors.centerIn: parent
                    text: "No special permissions requested."
                    color: Theme.fg3
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption1
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.listGap

                Repeater {
                    model: (view.editingMeta && Array.isArray(view.editingMeta.permissions)) ? view.editingMeta.permissions : []
                    delegate: BaseListItem {
                        id: edPermRow
                        required property var modelData
                        required property int index
                        readonly property int permCount: (view.editingMeta && Array.isArray(view.editingMeta.permissions)) ? view.editingMeta.permissions.length : 0
                        readonly property bool isGranted: modelData.state === "granted"
                        readonly property bool isRisky: WidgetRegistry.isHighRiskPermission(modelData.id)

                        position: permCount <= 1 ? "single"
                            : (index === 0 ? "first" : (index === permCount - 1 ? "last" : "middle"))
                        showDivider: index < permCount - 1
                        padX: 12
                        padY: 10
                        selected: isGranted && !isRisky
                        leadingIcon: WidgetRegistry.permissionGlyph(edPermRow.modelData.id)
                        leadingIconColor: edPermRow.isRisky ? Theme.warning : (edPermRow.isGranted ? Theme.compoundBrandFg : Theme.fg3)
                        headline: WidgetRegistry.permissionLabel(edPermRow.modelData.id)
                        supportingText: {
                            const r = edPermRow.modelData.reason || "";
                            const sc = Array.isArray(edPermRow.modelData.scope) && edPermRow.modelData.scope.length > 0
                                ? ("Scope: " + edPermRow.modelData.scope.join(", ")) : "";
                            return r && sc ? (r + " · " + sc) : (r || sc);
                        }

                        BaseCheckbox {
                            checked: edPermRow.isGranted
                            onToggled: WidgetRegistry.setPermission(view.editingTarget, edPermRow.modelData.id, edPermRow.isGranted ? "denied" : "granted")
                        }
                    }
                }
            }

            // External widget management buttons
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Theme.spaceXS
                spacing: Theme.spaceS

                BaseButton {
                    variant: "secondary"
                    size: "xs"
                    label: "Review Prompt"
                    onClicked: WidgetRegistry.requestReview(view.editingTarget)
                }

                BaseButton {
                    variant: "secondary"
                    size: "xs"
                    label: "Clear Data"
                    onClicked: {
                        WidgetRegistry.clearKv(view.editingTarget, "");
                        Notify.status("Cleared stored data for " + (view.editingMeta ? view.editingMeta.name : view.editingTarget));
                    }
                }

                Item { Layout.fillWidth: true }

                BaseButton {
                    visible: view.editingMeta && view.editingMeta.source !== "builtin"
                    variant: view.confirmUninstall ? "danger" : "outline"
                    size: "xs"
                    icon: view.confirmUninstall ? "" : "trash-2"
                    label: view.confirmUninstall ? "Confirm Uninstall" : "Uninstall"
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
