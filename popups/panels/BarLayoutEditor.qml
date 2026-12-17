import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Visual Bar Elements Editor: live 3-zone mini-bar preview, clean per-zone reorder &
// transfer controls, and a uniform 2-column grid of available elements.
ColumnLayout {
    id: root

    property bool showHeader: true
    property string activeZone: "left" // "left" | "center" | "right"

    Layout.fillWidth: true
    spacing: 12

    readonly property var leftIds: (Config.bar && Array.isArray(Config.bar.left)) ? Config.bar.left : []
    readonly property var centerIds: (Config.bar && Array.isArray(Config.bar.center)) ? Config.bar.center : []
    readonly property var rightIds: (Config.bar && Array.isArray(Config.bar.right)) ? Config.bar.right : []
    readonly property var activeItems: activeZone === "left" ? leftIds : (activeZone === "center" ? centerIds : rightIds)
    readonly property var availableModules: {
        const _b = Config.bar;
        return Config.barAvailableModules();
    }

    function zoneLabel(z) { return z === "left" ? "Left" : (z === "center" ? "Center" : "Right"); }
    function zoneShort(z) { return z === "left" ? "L" : (z === "center" ? "C" : "R"); }
    function zoneItems(z) { return z === "left" ? leftIds : (z === "center" ? centerIds : rightIds); }

    // Header + Reset
    RowLayout {
        visible: root.showHeader
        Layout.fillWidth: true
        spacing: 8

        SectionLabel {
            Layout.fillWidth: true
            title: "BAR PREVIEW"
            detail: (leftIds.length + centerIds.length + rightIds.length) + " active"
        }

        Rectangle {
            implicitWidth: rstRow.implicitWidth + 14
            implicitHeight: 24
            radius: Theme.controlRadius
            color: rstM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
            border.width: 1
            border.color: rstM.containsMouse ? Theme.primary : Theme.outline_variant
            Row {
                id: rstRow
                anchors.centerIn: parent
                spacing: 4
                M3Icon { anchors.verticalCenter: parent.verticalCenter; icon: "restart_alt"; size: Theme.sf(12); color: Theme.primary }
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Reset"; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true; color: Theme.foreground }
            }
            MouseArea { id: rstM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Config.resetBarLayout() }
        }
    }

    // Live Visual 3-Zone Bar Preview Strip
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 62
        radius: Theme.cardRadius
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.outline_variant

        RowLayout {
            anchors.fill: parent
            anchors.margins: 5
            spacing: 5

            Repeater {
                model: ["left", "center", "right"]
                delegate: Rectangle {
                    id: zonePreview
                    required property string modelData
                    readonly property bool sel: root.activeZone === modelData
                    readonly property var items: root.zoneItems(modelData)

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.controlRadius
                    color: sel ? Theme.alpha(Theme.primary, 0.14) : (zpM.containsMouse ? Theme.alpha(Theme.foreground, 0.05) : Theme.surface)
                    border.width: sel ? 2 : 1
                    border.color: sel ? Theme.primary : Theme.outline_variant

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 5
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Text {
                                Layout.fillWidth: true
                                text: root.zoneLabel(zonePreview.modelData).toUpperCase()
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(8)
                                font.bold: true
                                font.letterSpacing: 0.7
                                color: zonePreview.sel ? Theme.primary : Theme.on_surface_variant
                            }
                            Text {
                                text: String(zonePreview.items.length)
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(8)
                                font.bold: true
                                color: zonePreview.sel ? Theme.primary : Theme.outline
                            }
                        }

                        // Miniature icon preview of modules currently in this zone
                        Row {
                            Layout.fillWidth: true
                            Layout.alignment: zonePreview.modelData === "center" ? Qt.AlignHCenter
                                : (zonePreview.modelData === "right" ? Qt.AlignRight : Qt.AlignLeft)
                            spacing: 3
                            clip: true

                            Repeater {
                                model: zonePreview.items.slice(0, 5)
                                delegate: Rectangle {
                                    required property string modelData
                                    readonly property var m: Config.barMeta(modelData)
                                    width: modelData === "sep" ? 4 : 18
                                    height: 18
                                    radius: Theme.radiusSm
                                    color: modelData === "sep" ? "transparent" : (zonePreview.sel ? Theme.alpha(Theme.primary, 0.18) : Theme.surfaceContainerHigh)
                                    M3Icon {
                                        anchors.centerIn: parent
                                        icon: parent.modelData === "sep" ? "more_vert" : parent.m.icon
                                        size: Theme.sf(11)
                                        color: zonePreview.sel ? Theme.primary : Theme.foreground
                                    }
                                }
                            }

                            Text {
                                visible: zonePreview.items.length === 0
                                text: "Empty"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                                color: Theme.outline
                            }
                        }
                    }

                    MouseArea {
                        id: zpM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activeZone = zonePreview.modelData
                    }
                }
            }
        }
    }

    // Active zone editable module list
    SectionLabel {
        title: root.zoneLabel(root.activeZone).toUpperCase() + " ZONE"
        detail: root.activeItems.length === 0 ? "empty" : (root.activeItems.length + (root.activeItems.length === 1 ? " item" : " items"))
    }

    SectionCard {
        Text {
            visible: root.activeItems.length === 0
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            topPadding: 10
            bottomPadding: 10
            text: "No elements in " + root.zoneLabel(root.activeZone) + " — add from below"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            color: Theme.on_surface_variant
        }

        Repeater {
            model: root.activeItems
            delegate: ColumnLayout {
                id: itemRow
                required property string modelData
                required property int index
                readonly property var meta: Config.barMeta(modelData)
                readonly property bool canPrev: Config.barCanMoveLeft(modelData, root.activeZone, index)
                readonly property bool canNext: Config.barCanMoveRight(modelData, root.activeZone, index)

                Layout.fillWidth: true
                spacing: 6

                Divider { subtle: true; visible: index > 0 }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 24
                        radius: Theme.controlRadius
                        color: Theme.alpha(Theme.primary, 0.12)
                        M3Icon {
                            anchors.centerIn: parent
                            icon: itemRow.modelData === "sep" ? "more_vert" : itemRow.meta.icon
                            size: Theme.sf(13)
                            color: Theme.primary
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: itemRow.meta.label
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        color: Theme.foreground
                    }

                    // Segmented zone pill (L | C | R)
                    Rectangle {
                        visible: itemRow.modelData !== "sep"
                        implicitWidth: zSegRow.implicitWidth + 4
                        implicitHeight: 22
                        radius: Theme.radiusSm
                        color: Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: Theme.outline_variant

                        Row {
                            id: zSegRow
                            anchors.centerIn: parent
                            spacing: 2
                            Repeater {
                                model: ["left", "center", "right"]
                                delegate: Rectangle {
                                    id: zmBtn
                                    required property string modelData
                                    readonly property bool isCur: root.activeZone === modelData
                                    width: 18
                                    height: 18
                                    radius: Theme.radiusSm
                                    color: isCur ? Theme.primary : (zmM.containsMouse ? Theme.surfaceContainerHighest : "transparent")
                                    Text {
                                        anchors.centerIn: parent
                                        text: root.zoneShort(zmBtn.modelData)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(8)
                                        font.bold: true
                                        color: zmBtn.isCur ? Theme.on_primary : Theme.on_surface_variant
                                    }
                                    MouseArea {
                                        id: zmM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (!zmBtn.isCur) {
                                                Config.barAddModule(itemRow.modelData, zmBtn.modelData);
                                                root.activeZone = zmBtn.modelData;
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Move earlier / later + remove
                    Row {
                        spacing: 2
                        IconButton {
                            implicitWidth: 22
                            implicitHeight: 22
                            glyph: "chevron_left"
                            accessibleName: "Move earlier"
                            enabled: itemRow.canPrev
                            opacity: enabled ? 1.0 : 0.28
                            onClicked: Config.barMoveAt(root.activeZone, itemRow.index, -1)
                        }
                        IconButton {
                            implicitWidth: 22
                            implicitHeight: 22
                            glyph: "chevron_right"
                            accessibleName: "Move later"
                            enabled: itemRow.canNext
                            opacity: enabled ? 1.0 : 0.28
                            onClicked: Config.barMoveAt(root.activeZone, itemRow.index, 1)
                        }
                        IconButton {
                            implicitWidth: 22
                            implicitHeight: 22
                            glyph: "close"
                            accessibleName: "Remove " + itemRow.meta.label
                            onClicked: Config.barRemoveAt(root.activeZone, itemRow.index)
                        }
                    }
                }
            }
        }
    }

    // Uniform 2-column grid of available elements to add to the active zone
    SectionLabel {
        title: "ADD TO " + root.zoneLabel(root.activeZone).toUpperCase()
        detail: (root.availableModules.length + 1) + " available"
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 6
        rowSpacing: 6

        Repeater {
            model: root.availableModules
            delegate: Rectangle {
                id: poolTile
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: 32
                radius: Theme.controlRadius
                color: pM.containsMouse ? Theme.alpha(Theme.primary, 0.14) : Theme.surfaceContainerHigh
                border.width: 1
                border.color: pM.containsMouse ? Theme.primary : Theme.outline_variant

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 6
                    M3Icon {
                        icon: poolTile.modelData.icon
                        size: Theme.sf(13)
                        color: pM.containsMouse ? Theme.primary : Theme.on_surface_variant
                    }
                    Text {
                        Layout.fillWidth: true
                        text: poolTile.modelData.label
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                        color: Theme.foreground
                    }
                    M3Icon {
                        icon: "add"
                        size: Theme.sf(13)
                        color: Theme.primary
                    }
                }

                MouseArea {
                    id: pM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Config.barAddModule(poolTile.modelData.id, root.activeZone)
                }
            }
        }

        // Repeatable Separator tile
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 32
            radius: Theme.controlRadius
            color: sepM.containsMouse ? Theme.alpha(Theme.primary, 0.14) : Theme.surfaceContainerHigh
            border.width: 1
            border.color: sepM.containsMouse ? Theme.primary : Theme.outline_variant

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 6
                M3Icon { icon: "more_vert"; size: Theme.sf(13); color: sepM.containsMouse ? Theme.primary : Theme.on_surface_variant }
                Text {
                    Layout.fillWidth: true
                    text: "Separator"
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    font.bold: true
                    color: Theme.foreground
                }
                M3Icon { icon: "add"; size: Theme.sf(13); color: Theme.primary }
            }

            MouseArea {
                id: sepM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Config.barAddModule("sep", root.activeZone)
            }
        }
    }
}
