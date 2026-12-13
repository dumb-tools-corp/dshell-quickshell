import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Clean, cohesive Bar Elements Editor working across Minimal, Classic ChromeOS Shelf, and Sidebar.
// Supports editing ALL bar items: visual zone overview, instant left/right reorder across zones,
// one-click zone reassignment (Left/Center/Right or Top/Middle/Bottom), remove, and add from pool.
ColumnLayout {
    id: root

    property bool showHeader: true
    property string activeZone: "left" // "left" | "center" | "right"

    Layout.fillWidth: true
    spacing: 10

    readonly property bool isSidebar: Config.barStyle === "sidebar"
    readonly property var leftIds: (Config.bar && Array.isArray(Config.bar.left)) ? Config.bar.left : []
    readonly property var centerIds: (Config.bar && Array.isArray(Config.bar.center)) ? Config.bar.center : []
    readonly property var rightIds: (Config.bar && Array.isArray(Config.bar.right)) ? Config.bar.right : []
    readonly property var activeItems: activeZone === "left" ? leftIds : (activeZone === "center" ? centerIds : rightIds)
    readonly property var availableModules: {
        const _b = Config.bar;
        return Config.barAvailableModules();
    }

    function zoneLabel(z) {
        if (root.isSidebar) return z === "left" ? "Top" : (z === "center" ? "Middle" : "Bottom");
        return z === "left" ? "Left" : (z === "center" ? "Center" : "Right");
    }
    function zoneShort(z) {
        if (root.isSidebar) return z === "left" ? "T" : (z === "center" ? "M" : "B");
        return z === "left" ? "L" : (z === "center" ? "C" : "R");
    }
    function zoneItems(z) { return z === "left" ? leftIds : (z === "center" ? centerIds : rightIds); }

    // Header + Reset
    RowLayout {
        visible: root.showHeader
        Layout.fillWidth: true
        spacing: 8

        SectionLabel {
            Layout.fillWidth: true
            title: root.isSidebar ? "SIDEBAR ELEMENTS" : "BAR ELEMENTS"
            detail: (leftIds.length + centerIds.length + rightIds.length) + " active"
        }

        Rectangle {
            implicitWidth: rstRow.implicitWidth + 16
            implicitHeight: 24
            radius: Theme.isExpressive ? 12 : Theme.controlRadius
            color: rstM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
            border.width: Theme.isExpressive ? 0 : 1
            border.color: Theme.outline_variant
            Row {
                id: rstRow; anchors.centerIn: parent; spacing: 4
                M3Icon { anchors.verticalCenter: parent.verticalCenter; icon: "restart_alt"; size: Theme.sf(12); color: Theme.primary }
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Reset"; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true; color: Theme.foreground }
            }
            MouseArea { id: rstM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Config.resetBarLayout() }
        }
    }

    // Visual 3-zone bar overview selector
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 40
        radius: Theme.cardRadius
        color: Theme.surfaceContainerHigh
        border.width: Theme.isExpressive ? 0 : 1
        border.color: Theme.outline_variant

        RowLayout {
            anchors.fill: parent
            anchors.margins: 4
            spacing: 4

            Repeater {
                model: ["left", "center", "right"]
                delegate: Rectangle {
                    id: zTab
                    required property string modelData
                    readonly property bool sel: root.activeZone === modelData
                    readonly property int cnt: root.zoneItems(modelData).length

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.controlRadius
                    color: sel ? (Theme.isExpressive ? Theme.primaryContainer : Theme.alpha(Theme.primary, 0.20))
                               : (zTabM.containsMouse ? Theme.alpha(Theme.foreground, 0.06) : "transparent")
                    border.width: (!Theme.isExpressive && sel) ? 1 : 0
                    border.color: Theme.primary

                    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.zoneLabel(zTab.modelData)
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: zTab.sel
                            color: zTab.sel && Theme.isExpressive ? Theme.onPrimaryContainer : (zTab.sel ? Theme.foreground : Theme.on_surface_variant)
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: cntTxt.implicitWidth + 10
                            height: 16
                            radius: Theme.isExpressive ? 8 : Theme.radiusSm
                            color: zTab.sel ? Theme.primary : Theme.surfaceContainerHighest
                            Text {
                                id: cntTxt
                                anchors.centerIn: parent
                                text: String(zTab.cnt)
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                                font.bold: true
                                color: zTab.sel ? Theme.on_primary : Theme.on_surface_variant
                            }
                        }
                    }

                    MouseArea {
                        id: zTabM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activeZone = zTab.modelData
                    }
                }
            }
        }
    }

    // Active zone editable list — every item gets Move Prev/Next, Zone transfer, and Remove
    SectionCard {
        Text {
            visible: root.activeItems.length === 0
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            topPadding: 8; bottomPadding: 8
            text: "No items in " + root.zoneLabel(root.activeZone) + " — click any element below to add"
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
                    spacing: 8

                    Rectangle {
                        Layout.preferredWidth: 26; Layout.preferredHeight: 26
                        radius: Theme.controlRadius
                        color: Theme.surfaceContainerHigh
                        M3Icon {
                            anchors.centerIn: parent
                            icon: itemRow.modelData === "sep" ? "more_vert" : itemRow.meta.icon
                            size: Theme.sf(14)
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

                    // Zone quick-move pills (L | C | R or T | M | B)
                    Row {
                        spacing: 2
                        visible: itemRow.modelData !== "sep"
                        Repeater {
                            model: ["left", "center", "right"]
                            delegate: Rectangle {
                                id: zmBtn
                                required property string modelData
                                readonly property bool isCur: root.activeZone === modelData
                                width: 22; height: 22
                                radius: Theme.radiusSm
                                color: isCur ? Theme.primary : (zmM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                                Text {
                                    anchors.centerIn: parent
                                    text: root.zoneShort(zmBtn.modelData)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(9)
                                    font.bold: true
                                    color: zmBtn.isCur ? Theme.on_primary : Theme.on_surface_variant
                                }
                                MouseArea {
                                    id: zmM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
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

                    // Move earlier / later in order (also crosses zones seamlessly)
                    IconButton {
                        implicitWidth: 24; implicitHeight: 24
                        glyph: "chevron_left"
                        accessibleName: "Move earlier"
                        enabled: itemRow.canPrev
                        opacity: enabled ? 1.0 : 0.30
                        onClicked: Config.barMoveAt(root.activeZone, itemRow.index, -1)
                    }
                    IconButton {
                        implicitWidth: 24; implicitHeight: 24
                        glyph: "chevron_right"
                        accessibleName: "Move later"
                        enabled: itemRow.canNext
                        opacity: enabled ? 1.0 : 0.30
                        onClicked: Config.barMoveAt(root.activeZone, itemRow.index, 1)
                    }
                    IconButton {
                        implicitWidth: 24; implicitHeight: 24
                        glyph: "close"
                        accessibleName: "Remove " + itemRow.meta.label
                        onClicked: Config.barRemoveAt(root.activeZone, itemRow.index)
                    }
                }
            }
        }
    }

    // Available elements pool (one-click add to active zone)
    SectionLabel {
        title: "ADD TO " + root.zoneLabel(root.activeZone).toUpperCase()
        detail: (root.availableModules.length + 1) + " available"
    }

    Flow {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: root.availableModules
            delegate: Rectangle {
                id: poolChip
                required property var modelData
                width: pRow.implicitWidth + 18
                height: 28
                radius: Theme.isExpressive ? 14 : Theme.controlRadius
                color: pM.containsMouse ? Theme.primaryContainer : Theme.surfaceContainerHigh
                border.width: Theme.isExpressive ? 0 : 1
                border.color: pM.containsMouse ? Theme.primary : Theme.outline_variant
                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                Row {
                    id: pRow; anchors.centerIn: parent; spacing: 5
                    M3Icon { anchors.verticalCenter: parent.verticalCenter; icon: "add"; size: Theme.sf(12); color: Theme.primary }
                    M3Icon { anchors.verticalCenter: parent.verticalCenter; icon: poolChip.modelData.icon; size: Theme.sf(13); color: pM.containsMouse && Theme.isExpressive ? Theme.onPrimaryContainer : Theme.foreground }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: poolChip.modelData.label; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true; color: pM.containsMouse && Theme.isExpressive ? Theme.onPrimaryContainer : Theme.foreground }
                }

                MouseArea {
                    id: pM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: Config.barAddModule(poolChip.modelData.id, root.activeZone)
                }
            }
        }

        // Repeatable Separator chip
        Rectangle {
            width: sepRow.implicitWidth + 18
            height: 28
            radius: Theme.isExpressive ? 14 : Theme.controlRadius
            color: sepM.containsMouse ? Theme.primaryContainer : Theme.surfaceContainerHigh
            border.width: Theme.isExpressive ? 0 : 1
            border.color: sepM.containsMouse ? Theme.primary : Theme.outline_variant
            Row {
                id: sepRow; anchors.centerIn: parent; spacing: 5
                M3Icon { anchors.verticalCenter: parent.verticalCenter; icon: "add"; size: Theme.sf(12); color: Theme.primary }
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Separator |"; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true; color: sepM.containsMouse && Theme.isExpressive ? Theme.onPrimaryContainer : Theme.foreground }
            }
            MouseArea {
                id: sepM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: Config.barAddModule("sep", root.activeZone)
            }
        }
    }
}
