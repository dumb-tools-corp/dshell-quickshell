import QtQuick
import QtQuick.Layouts
import "../popups"
import ".."

// Permissions, Trust Summary & Package Management tab for WidgetEditorView.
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

    ColumnLayout {
        id: permTabCol
        width: parent.width
        spacing: 10

        // Metadata & Trust Summary Card
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: metaInfoCol.implicitHeight + 16
            radius: Theme.shapeLarge
            color: Theme.surfaceContainer
            border.width: Theme.expressive ? 0 : 1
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
                        text: Theme.icon(view.editingMeta ? view.editingMeta.icon : "󰕮")
                        color: Theme.primary
                        font.family: Theme.iconFontFor(view.editingMeta ? view.editingMeta.icon : "󰕮")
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
                        id: infoBadge
                        readonly property bool isBuiltin: !view.editingMeta || view.editingMeta.source === "builtin"
                        readonly property bool isPriv: view.editingMeta && Array.isArray(view.editingMeta.auditFlags) && view.editingMeta.auditFlags.length > 0
                        implicitWidth: infoBadgeLbl.implicitWidth + 14
                        implicitHeight: 22
                        radius: Theme.radiusPill
                        color: Theme.alpha(isPriv ? Theme.warning : (isBuiltin ? Theme.success : Theme.primary), 0.16)
                        border.width: 1
                        border.color: Theme.alpha(isPriv ? Theme.warning : (isBuiltin ? Theme.success : Theme.primary), 0.55)

                        Text {
                            id: infoBadgeLbl
                            anchors.centerIn: parent
                            text: infoBadge.isBuiltin ? "Built-in" : (infoBadge.isPriv ? "Privileged QML" : "External")
                            color: infoBadge.isPriv ? Theme.warning : (infoBadge.isBuiltin ? Theme.success : Theme.primary)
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

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.listGap

                Repeater {
                    model: (view.editingMeta && Array.isArray(view.editingMeta.permissions)) ? view.editingMeta.permissions : []
                    delegate: M3ListItem {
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
                        leadingIconColor: edPermRow.isRisky ? Theme.warning : (edPermRow.isGranted ? Theme.primary : Theme.on_surface_variant)
                        headline: WidgetRegistry.permissionLabel(edPermRow.modelData.id)
                        supportingText: {
                            const r = edPermRow.modelData.reason || "";
                            const sc = Array.isArray(edPermRow.modelData.scope) && edPermRow.modelData.scope.length > 0
                                ? ("Scope: " + edPermRow.modelData.scope.join(", ")) : "";
                            return r && sc ? (r + " · " + sc) : (r || sc);
                        }

                        M3Checkbox {
                            checked: edPermRow.isGranted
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
