import QtQuick
import QtQuick.Layouts
import "../popups"
import ".."

// Requested permissions section (header, empty state, and scrollable toggle list)
// for WidgetPermissionDialog.
ColumnLayout {
    id: permSection

    property var perms: []
    property var grantDraft: ({})
    property bool isNeedsReview: false

    signal togglePerm(string permId)

    spacing: 12

    // Permissions Header
    RowLayout {
        Layout.fillWidth: true
        Text {
            Layout.fillWidth: true
            text: "REQUESTED PERMISSIONS"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
            color: Theme.on_surface_variant
        }
        Text {
            text: permSection.perms.length === 0 ? "None" : (permSection.perms.length + " requested")
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            color: Theme.outline
        }
    }

    // Empty permissions notice
    Rectangle {
        visible: permSection.perms.length === 0
        Layout.fillWidth: true
        implicitHeight: 36
        radius: Theme.windowRounding
        color: Theme.surface_variant
        border.width: 1
        border.color: Theme.outline_variant

        Text {
            anchors.centerIn: parent
            text: "This widget requests no special permissions."
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.on_surface_variant
        }
    }

    // Scrollable Permissions List
    Flickable {
        visible: permSection.perms.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(240, permListCol.implicitHeight)
        contentWidth: width
        contentHeight: permListCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        ColumnLayout {
            id: permListCol
            width: parent.width
            spacing: 6

            Repeater {
                model: permSection.perms
                delegate: Rectangle {
                    id: pRow
                    required property var modelData
                    readonly property bool isRisky: WidgetRegistry.isHighRiskPermission(modelData.id)
                    readonly property bool isGranted: !!(permSection.grantDraft && permSection.grantDraft[modelData.id])

                    Layout.fillWidth: true
                    implicitHeight: pRowInner.implicitHeight + 14
                    radius: Theme.windowRounding
                    color: isGranted
                        ? Theme.alpha(isRisky ? Theme.warning : Theme.primary, 0.10)
                        : Theme.surface_variant
                    border.width: 1
                    border.color: isGranted
                        ? Theme.alpha(isRisky ? Theme.warning : Theme.primary, 0.45)
                        : Theme.outline_variant

                    RowLayout {
                        id: pRowInner
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Text {
                            text: Theme.icon(WidgetRegistry.permissionGlyph(pRow.modelData.id))
                            font.family: Theme.iconFontFor(WidgetRegistry.permissionGlyph(pRow.modelData.id))
                            font.pixelSize: Theme.fontSizeLarge
                            color: pRow.isRisky ? Theme.warning : (pRow.isGranted ? Theme.primary : Theme.on_surface_variant)
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: WidgetRegistry.permissionLabel(pRow.modelData.id)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: true
                                    color: Theme.foreground
                                }

                                Rectangle {
                                    visible: pRow.modelData.state === "pending" && permSection.isNeedsReview
                                    implicitWidth: newTagLbl.implicitWidth + 8
                                    implicitHeight: 15
                                    radius: Theme.windowRounding
                                    color: Theme.warning

                                    Text {
                                        id: newTagLbl
                                        anchors.centerIn: parent
                                        text: "NEW"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(8)
                                        font.bold: true
                                        color: Theme.on_warning
                                    }
                                }
                            }

                            Text {
                                visible: (pRow.modelData.reason || "").length > 0
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: pRow.modelData.reason || ""
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                color: Theme.on_surface_variant
                            }

                            Text {
                                visible: Array.isArray(pRow.modelData.scope) && pRow.modelData.scope.length > 0
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: "Scope: " + (Array.isArray(pRow.modelData.scope) ? pRow.modelData.scope.join(", ") : "")
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                                color: Theme.outline
                            }
                        }

                        ToggleSwitch {
                            checked: pRow.isGranted
                            Accessible.role: Accessible.CheckBox
                            Accessible.name: "Allow " + WidgetRegistry.permissionLabel(pRow.modelData.id)
                            onToggled: permSection.togglePerm(pRow.modelData.id)
                        }
                    }
                }
            }
        }
    }
}
