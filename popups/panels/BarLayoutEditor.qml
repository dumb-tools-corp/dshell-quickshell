import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Drag-based Bar Elements Editor with a live mini bar preview.
// Modules can be dragged between the Left / Center / Right zones, reordered
// inside a zone, or dropped back onto the Available Elements pool to remove.
ColumnLayout {
    id: root

    property bool showHeader: true
    property string activeZone: "right" // target zone for click-to-add

    // Drag state (committed on release so Repeater never destroys the active grab)
    property bool dragging: false
    property string dragId: ""
    property string dragFromZone: ""
    property int dragFromIndex: -1
    property string dragHoverZone: ""
    property int dragInsertIndex: -1
    property bool dragOverPool: false
    property real dragGhostX: 0
    property real dragGhostY: 0

    Layout.fillWidth: true
    spacing: 10

    readonly property var leftIds: (Config.bar && Array.isArray(Config.bar.left)) ? Config.bar.left : []
    readonly property var centerIds: (Config.bar && Array.isArray(Config.bar.center)) ? Config.bar.center : []
    readonly property var rightIds: (Config.bar && Array.isArray(Config.bar.right)) ? Config.bar.right : []
    readonly property var availableModules: Config.barAvailableModules()

    function zoneLabel(z) { return z === "left" ? "Left" : (z === "center" ? "Center" : "Right"); }
    function zoneItems(z) { return z === "left" ? leftIds : (z === "center" ? centerIds : rightIds); }
    function zoneDrop(z) { return z === "left" ? leftZone : (z === "center" ? centerZone : rightZone); }

    function clearDrag() {
        root.dragging = false;
        root.dragId = "";
        root.dragFromZone = "";
        root.dragFromIndex = -1;
        root.dragHoverZone = "";
        root.dragInsertIndex = -1;
        root.dragOverPool = false;
    }

    function computeInsertIndex(zone, sceneX, sceneY) {
        const items = root.zoneItems(zone);
        if (items.length === 0) return 0;
        const flow = root.zoneDrop(zone).flow;
        const pt = flow.mapFromItem(null, sceneX, sceneY);
        let bestIdx = items.length;
        let bestDist = 1e9;
        for (let i = 0; i < flow.children.length; i++) {
            const ch = flow.children[i];
            if (!ch || ch.itemIndex === undefined) continue;
            const cx = ch.x + ch.width * 0.5;
            const cy = ch.y + ch.height * 0.5;
            const d = Math.hypot(pt.x - cx, (pt.y - cy) * 2.2);
            if (d < bestDist) {
                bestDist = d;
                bestIdx = (pt.x < cx) ? ch.itemIndex : (ch.itemIndex + 1);
            }
        }
        return bestIdx;
    }

    function updateDragTarget(sceneX, sceneY) {
        const ptRoot = root.mapFromItem(null, sceneX, sceneY);
        root.dragGhostX = ptRoot.x;
        root.dragGhostY = ptRoot.y;

        // Dragging an active module back over the pool removes it from the bar
        if (root.dragFromZone !== "") {
            const ptPool = poolDropArea.mapFromItem(null, sceneX, sceneY);
            if (ptPool.x >= -8 && ptPool.x <= poolDropArea.width + 8
                    && ptPool.y >= -8 && ptPool.y <= poolDropArea.height + 8) {
                root.dragOverPool = true;
                root.dragHoverZone = "";
                root.dragInsertIndex = -1;
                return;
            }
        }
        root.dragOverPool = false;

        const zones = ["left", "center", "right"];
        for (let i = 0; i < zones.length; i++) {
            const z = zones[i];
            const drop = root.zoneDrop(z);
            if (!drop) continue;
            const pt = drop.mapFromItem(null, sceneX, sceneY);
            if (pt.x >= -6 && pt.x <= drop.width + 6 && pt.y >= -6 && pt.y <= drop.height + 6) {
                root.dragHoverZone = z;
                root.dragInsertIndex = root.computeInsertIndex(z, sceneX, sceneY);
                return;
            }
        }

        root.dragHoverZone = "";
        root.dragInsertIndex = -1;
    }

    function commitDrag() {
        const id = root.dragId;
        const fromZone = root.dragFromZone;
        const fromIdx = root.dragFromIndex;
        const hoverZone = root.dragHoverZone;
        const insertIdx = root.dragInsertIndex;
        const overPool = root.dragOverPool;
        root.clearDrag();
        if (!id) return;

        // Dragged from the available elements pool
        if (fromZone === "") {
            if (hoverZone.length > 0) {
                Config.barInsertAt(hoverZone, id, insertIdx >= 0 ? insertIdx : -1);
                root.activeZone = hoverZone;
            }
            return;
        }

        if (fromIdx < 0) return;

        // Dropped back into the available pool -> remove from bar
        if (overPool) {
            Config.barRemoveAt(fromZone, fromIdx);
            return;
        }

        if (hoverZone.length > 0 && hoverZone !== fromZone) {
            if (id === "sep") {
                Config.barRemoveAt(fromZone, fromIdx);
                Config.barInsertAt(hoverZone, "sep", insertIdx >= 0 ? insertIdx : -1);
            } else {
                Config.barInsertAt(hoverZone, id, insertIdx >= 0 ? insertIdx : -1);
            }
            root.activeZone = hoverZone;
            return;
        }

        if (hoverZone === fromZone && insertIdx >= 0) {
            Config.barReorderInZone(fromZone, fromIdx, insertIdx);
            root.activeZone = fromZone;
        }
    }

    // Header + Reset
    RowLayout {
        visible: root.showHeader
        Layout.fillWidth: true
        spacing: 8

        BaseSectionLabel {
            Layout.fillWidth: true
            title: "BAR ELEMENTS"
            detail: (leftIds.length + centerIds.length + rightIds.length) + " active"
        }

        Rectangle {
            implicitWidth: rstRow.implicitWidth + 14
            implicitHeight: 24
            radius: Theme.controlRadius
            color: rstM.containsMouse ? Theme.subtleBgHover : Theme.cardBg
            border.width: 1
            border.color: rstM.containsMouse ? Theme.primary : Theme.stroke2
            Row {
                id: rstRow
                anchors.centerIn: parent
                spacing: 4
                BaseIcon { anchors.verticalCenter: parent.verticalCenter; icon: "rotate-ccw"; size: Theme.sf(12); color: Theme.primary }
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Reset"; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true; color: Theme.fg1 }
            }
            MouseArea { id: rstM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Config.resetBarLayout() }
        }
    }

    // Live mini bar preview + drag canvas
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        BaseSectionLabel {
            title: "BAR PREVIEW"
            detail: "Clicks add to " + root.zoneLabel(root.activeZone)
        }

        SectionCard {
            spacing: 8

            // Miniature top bar with three drag/drop zones
            Rectangle {
                id: miniBar
                Layout.fillWidth: true
                implicitHeight: barRow.implicitHeight + 12
                radius: Theme.controlRadius
                color: Config.barTransparent
                    ? Theme.alpha(Theme.surfaceContainerHigh, 0.58)
                    : Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.outline_variant
                clip: true

                RowLayout {
                    id: barRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    spacing: 4

                    BarZone {
                        id: leftZone
                        controller: root
                        Layout.preferredWidth: Math.max(64, root.leftIds.length * 48 + 12)
                        zoneId: "left"
                        items: root.leftIds
                    }
                    BarZone {
                        id: centerZone
                        controller: root
                        Layout.preferredWidth: Math.max(58, root.centerIds.length * 48 + 12)
                        zoneId: "center"
                        items: root.centerIds
                    }
                    BarZone {
                        id: rightZone
                        controller: root
                        Layout.preferredWidth: Math.max(64, root.rightIds.length * 48 + 12)
                        zoneId: "right"
                        items: root.rightIds
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: "Drag modules to reorder or move them between zones · Drop on Available Elements to remove · Right-click or × to delete"
                wrapMode: Text.WordWrap
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                color: Theme.on_surface_variant
            }
        }
    }

    // Vertical list of available elements (also a drop target to remove active chips)
    BaseSectionLabel {
        title: "AVAILABLE ELEMENTS"
        detail: root.dragOverPool
            ? "Drop to remove"
            : ((root.availableModules.length + 1) + " available · click or drag to " + root.zoneLabel(root.activeZone))
    }

    Rectangle {
        id: poolDropArea
        Layout.fillWidth: true
        implicitHeight: poolListCol.implicitHeight + 8
        radius: Theme.cardRadius
        color: root.dragOverPool ? Theme.alpha(Theme.error, 0.12) : Theme.surfaceContainer
        border.width: 1
        border.color: root.dragOverPool ? Theme.error : Theme.outline_variant
        clip: true

        ColumnLayout {
            id: poolListCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 4
            spacing: 0

            Repeater {
                model: root.availableModules.concat([{ id: "sep", label: "Separator", icon: "ellipsis-vertical" }])

                delegate: ColumnLayout {
                    id: poolRowWrap
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    spacing: 0

                    Rectangle {
                        visible: poolRowWrap.index > 0
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.07 : 0.06)
                    }

                    Rectangle {
                        id: poolItem
                        Layout.fillWidth: true
                        implicitHeight: 38
                        radius: Theme.controlRadius
                        color: pM.pressed
                            ? Theme.subtleBgPressed
                            : (pM.containsMouse ? Theme.subtleBgHover : "transparent")
                        Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 24
                                Layout.preferredHeight: 24
                                Layout.alignment: Qt.AlignVCenter
                                radius: Theme.controlRadius
                                color: pM.containsMouse
                                    ? Theme.alpha(Theme.primary, Theme.isDark ? 0.16 : 0.12)
                                    : Theme.alpha(Theme.fg1, Theme.isDark ? 0.06 : 0.04)

                                BaseIcon {
                                    anchors.centerIn: parent
                                    icon: poolRowWrap.modelData.icon
                                    size: Theme.sf(13)
                                    color: pM.containsMouse ? Theme.primary : Theme.fg2
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                text: poolRowWrap.modelData.label
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                                color: pM.containsMouse ? Theme.fg1 : Theme.fg2
                            }

                            Rectangle {
                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: addPillRow.implicitWidth + 14
                                implicitHeight: 24
                                radius: Theme.controlRadius
                                color: pM.containsMouse
                                    ? Theme.brandBg
                                    : Theme.alpha(Theme.fg1, Theme.isDark ? 0.06 : 0.04)
                                Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                                Row {
                                    id: addPillRow
                                    anchors.centerIn: parent
                                    spacing: 4
                                    BaseIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        icon: "plus"
                                        size: Theme.sf(11)
                                        color: pM.containsMouse ? Theme.fgOnBrand : Theme.fg2
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Add"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(10)
                                        font.weight: Font.Medium
                                        color: pM.containsMouse ? Theme.fgOnBrand : Theme.fg2
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: pM
                            anchors.fill: parent
                            hoverEnabled: true
                            preventStealing: true
                            cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                            property real pressX: 0
                            property real pressY: 0
                            property bool moved: false

                            onPressed: (mouse) => {
                                const p = pM.mapToItem(null, mouse.x, mouse.y);
                                pressX = p.x;
                                pressY = p.y;
                                moved = false;
                            }
                            onPositionChanged: (mouse) => {
                                if (!(mouse.buttons & Qt.LeftButton)) return;
                                const p = pM.mapToItem(null, mouse.x, mouse.y);
                                if (!moved && Math.hypot(p.x - pressX, p.y - pressY) > 6) {
                                    moved = true;
                                    root.dragging = true;
                                    root.dragId = poolRowWrap.modelData.id;
                                    root.dragFromZone = "";
                                    root.dragFromIndex = -1;
                                    root.dragOverPool = false;
                                    root.dragHoverZone = "";
                                    root.dragInsertIndex = -1;
                                }
                                if (moved) root.updateDragTarget(p.x, p.y);
                            }
                            onReleased: {
                                if (moved) root.commitDrag();
                            }
                            onCanceled: {
                                moved = false;
                                root.clearDrag();
                            }
                            onClicked: {
                                if (!moved) Config.barAddModule(poolRowWrap.modelData.id, root.activeZone);
                            }
                        }
                    }
                }
            }
        }
    }

    // Floating drag ghost anchored outside ColumnLayout item positioning
    Item {
        id: dragGhostLayer
        Layout.preferredWidth: 0
        Layout.preferredHeight: 0
        Layout.topMargin: -root.spacing
        z: 100

        Rectangle {
            visible: root.dragging && root.dragId.length > 0
            readonly property var meta: Config.barMeta(root.dragId)
            x: Math.round(root.dragGhostX - width / 2)
            y: Math.round(root.dragGhostY - dragGhostLayer.y - height / 2)
            width: ghostRow.implicitWidth + 14
            height: 26
            radius: Theme.controlRadius
            color: Theme.primaryContainer
            border.width: 1
            border.color: Theme.primary

            Row {
                id: ghostRow
                anchors.centerIn: parent
                spacing: 5
                BaseIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: root.dragId === "sep" ? "ellipsis-vertical" : parent.parent.meta.icon
                    size: Theme.sf(12)
                    color: Theme.primary
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: parent.parent.meta.label
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    font.bold: true
                    color: Theme.foreground
                }
            }
        }
    }
}
