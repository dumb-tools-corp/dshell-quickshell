import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Compact Bar Elements Editor: interactive 3-zone tabs, drag-to-reorder &
// drag-across-zones chip canvas, and a wrapping Flow pool of available elements.
ColumnLayout {
    id: root

    property bool showHeader: true
    property string activeZone: "left" // "left" | "center" | "right"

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
    readonly property var activeItems: activeZone === "left" ? leftIds : (activeZone === "center" ? centerIds : rightIds)
    readonly property var availableModules: {
        const _b = Config.bar;
        return Config.barAvailableModules();
    }

    function zoneLabel(z) { return z === "left" ? "Left" : (z === "center" ? "Center" : "Right"); }
    function zoneItems(z) { return z === "left" ? leftIds : (z === "center" ? centerIds : rightIds); }

    function clearDrag() {
        root.dragging = false;
        root.dragId = "";
        root.dragFromZone = "";
        root.dragFromIndex = -1;
        root.dragHoverZone = "";
        root.dragInsertIndex = -1;
        root.dragOverPool = false;
    }

    function updateDragTarget(sceneX, sceneY) {
        const ptRoot = root.mapFromItem(null, sceneX, sceneY);
        root.dragGhostX = ptRoot.x;
        root.dragGhostY = ptRoot.y;

        // 1. Check if hovering over one of the 3 zone tabs
        const ptTabs = zoneTabsRow.mapFromItem(null, sceneX, sceneY);
        if (ptTabs.y >= -4 && ptTabs.y <= zoneTabsRow.height + 4
            && ptTabs.x >= 0 && ptTabs.x <= zoneTabsRow.width) {
            const third = zoneTabsRow.width / 3;
            const z = ptTabs.x < third ? "left" : (ptTabs.x < third * 2 ? "center" : "right");
            root.dragHoverZone = z;
            root.dragInsertIndex = -1;
            root.dragOverPool = false;
            return;
        }

        // 2. Check if dragging an active chip back over the available pool to remove it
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

        // 3. Check if hovering over the active zone drop area
        root.dragHoverZone = "";
        const ptDrop = activeDropArea.mapFromItem(null, sceneX, sceneY);
        const insideDrop = ptDrop.x >= -8 && ptDrop.x <= activeDropArea.width + 8
            && ptDrop.y >= -8 && ptDrop.y <= activeDropArea.height + 8;

        // Pool drags cancel if released outside the tabs and active drop area
        if (root.dragFromZone === "" && !insideDrop) {
            root.dragInsertIndex = -1;
            return;
        }

        if (root.activeItems.length === 0) {
            root.dragInsertIndex = 0;
            return;
        }

        const ptFlow = activeFlow.mapFromItem(null, sceneX, sceneY);
        let bestIdx = root.activeItems.length;
        let bestDist = 1e9;
        for (let i = 0; i < activeFlow.children.length; i++) {
            const ch = activeFlow.children[i];
            if (!ch || ch.itemIndex === undefined) continue;
            const cx = ch.x + ch.width * 0.5;
            const cy = ch.y + ch.height * 0.5;
            const d = Math.hypot(ptFlow.x - cx, (ptFlow.y - cy) * 2.2);
            if (d < bestDist) {
                bestDist = d;
                bestIdx = (ptFlow.x < cx) ? ch.itemIndex : (ch.itemIndex + 1);
            }
        }
        root.dragInsertIndex = bestIdx;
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
                Config.barAddModule(id, hoverZone);
                root.activeZone = hoverZone;
            } else if (insertIdx >= 0) {
                Config.barInsertAt(root.activeZone, id, insertIdx);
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
                Config.barAddModule("sep", hoverZone);
            } else {
                Config.barAddModule(id, hoverZone);
            }
            root.activeZone = hoverZone;
            return;
        }

        if (insertIdx >= 0) {
            Config.barReorderInZone(fromZone, fromIdx, insertIdx);
        }
    }

    // Header + Reset
    RowLayout {
        visible: root.showHeader
        Layout.fillWidth: true
        spacing: 8

        SectionLabel {
            Layout.fillWidth: true
            title: "BAR LAYOUT"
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

    // Zone switcher + active chip canvas in one unified card
    SectionCard {
        spacing: 8

        // 3-Zone Segmented Tabs (also drop targets for moving chips between zones)
        RowLayout {
            id: zoneTabsRow
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: ["left", "center", "right"]
                delegate: Rectangle {
                    id: zTab
                    required property string modelData
                    readonly property bool sel: root.activeZone === modelData
                    readonly property bool dropTarget: root.dragging && root.dragHoverZone === modelData && root.dragFromZone !== modelData
                    readonly property int count: root.zoneItems(modelData).length

                    Layout.fillWidth: true
                    implicitHeight: 28
                    radius: Theme.controlRadius
                    color: dropTarget
                        ? Theme.alpha(Theme.primary, 0.28)
                        : (sel ? Theme.primary : (ztM.containsMouse ? Theme.surfaceContainerHighest : Theme.surface))
                    border.width: dropTarget ? 2 : 1
                    border.color: (sel || dropTarget) ? Theme.primary : Theme.outline_variant

                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.zoneLabel(zTab.modelData)
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                            color: (zTab.sel && !zTab.dropTarget) ? Theme.on_primary : Theme.foreground
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(zTab.count)
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                            font.bold: true
                            color: (zTab.sel && !zTab.dropTarget) ? Theme.alpha(Theme.on_primary, 0.78) : Theme.on_surface_variant
                        }
                    }

                    MouseArea {
                        id: ztM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activeZone = zTab.modelData
                    }
                }
            }
        }

        Divider { subtle: true }

        // Active zone drop container (wraps both empty state and chip Flow)
        Rectangle {
            id: activeDropArea
            Layout.fillWidth: true
            implicitHeight: root.activeItems.length > 0 ? activeFlow.implicitHeight + 8 : 36
            radius: Theme.controlRadius
            readonly property bool poolDropHighlight: root.dragging && root.dragFromZone === "" && root.dragHoverZone === "" && root.dragInsertIndex >= 0
            color: poolDropHighlight ? Theme.alpha(Theme.primary, 0.08) : "transparent"
            border.width: poolDropHighlight ? 1 : 0
            border.color: Theme.primary

            Text {
                visible: root.activeItems.length === 0
                anchors.centerIn: parent
                text: activeDropArea.poolDropHighlight
                    ? ("Drop to add to " + root.zoneLabel(root.activeZone))
                    : ("No elements in " + root.zoneLabel(root.activeZone) + " — drag or click below")
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                color: activeDropArea.poolDropHighlight ? Theme.primary : Theme.on_surface_variant
            }

            // Active zone draggable chips
            Flow {
                id: activeFlow
                visible: root.activeItems.length > 0
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 4
                spacing: 6

                Repeater {
                    model: root.activeItems
                    delegate: Rectangle {
                        id: chip
                        required property string modelData
                        required property int index
                        readonly property int itemIndex: index
                        readonly property var meta: Config.barMeta(modelData)
                        readonly property bool isBeingDragged: root.dragging && root.dragFromZone === root.activeZone && root.dragFromIndex === index
                        readonly property bool showBeforeIndicator: root.dragging && root.dragHoverZone === "" && root.dragInsertIndex === index && (root.dragFromIndex < 0 || (root.dragFromIndex !== index && root.dragFromIndex !== index - 1))
                        readonly property bool showAfterIndicator: root.dragging && root.dragHoverZone === "" && index === root.activeItems.length - 1 && root.dragInsertIndex === root.activeItems.length && (root.dragFromIndex < 0 || root.dragFromIndex !== index)

                    implicitWidth: chipRow.implicitWidth + 12
                    implicitHeight: 28
                    radius: Theme.controlRadius
                    color: isBeingDragged
                        ? Theme.alpha(Theme.primary, 0.10)
                        : (chipMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surface)
                    border.width: 1
                    border.color: isBeingDragged ? Theme.primary : (chipMouse.containsMouse ? Theme.primary : Theme.outline_variant)
                    opacity: isBeingDragged ? 0.45 : 1.0

                    // Insertion markers
                    Rectangle {
                        visible: chip.showBeforeIndicator
                        x: -4; y: 3; width: 2; height: parent.height - 6
                        color: Theme.primary
                    }
                    Rectangle {
                        visible: chip.showAfterIndicator
                        x: parent.width + 2; y: 3; width: 2; height: parent.height - 6
                        color: Theme.primary
                    }

                    Row {
                        id: chipRow
                        anchors.centerIn: parent
                        spacing: 5

                        M3Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: chip.modelData === "sep" ? "more_vert" : chip.meta.icon
                            size: Theme.sf(12)
                            color: Theme.primary
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: chip.meta.label
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                            color: Theme.foreground
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16
                            height: 16
                            radius: Theme.radiusSm
                            color: rmM.containsMouse ? Theme.alpha(Theme.error, 0.22) : "transparent"

                            M3Icon {
                                anchors.centerIn: parent
                                icon: "close"
                                size: Theme.sf(11)
                                color: rmM.containsMouse ? Theme.error : Theme.on_surface_variant
                            }

                            MouseArea {
                                id: rmM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Config.barRemoveAt(root.activeZone, chip.index)
                            }
                        }
                    }

                    MouseArea {
                        id: chipMouse
                        anchors.fill: parent
                        anchors.rightMargin: 20
                        hoverEnabled: true
                        preventStealing: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        property real pressX: 0
                        property real pressY: 0
                        property bool moved: false

                        onPressed: (mouse) => {
                            if (mouse.button === Qt.LeftButton) {
                                pressX = mouse.x;
                                pressY = mouse.y;
                                moved = false;
                            }
                        }
                        onPositionChanged: (mouse) => {
                            if (!(mouse.buttons & Qt.LeftButton)) return;
                            if (!moved && Math.hypot(mouse.x - pressX, mouse.y - pressY) > 6) {
                                moved = true;
                                root.dragging = true;
                                root.dragId = chip.modelData;
                                root.dragFromZone = root.activeZone;
                                root.dragFromIndex = chip.index;
                            }
                            if (moved) {
                                const sc = chipMouse.mapToItem(null, mouse.x, mouse.y);
                                root.updateDragTarget(sc.x, sc.y);
                            }
                        }
                        onReleased: {
                            if (moved) {
                                moved = false;
                                root.commitDrag();
                            }
                        }
                        onCanceled: {
                            moved = false;
                            root.clearDrag();
                        }
                        onClicked: (mouse) => {
                            if (mouse.button === Qt.RightButton) {
                                Config.barRemoveAt(root.activeZone, chip.index);
                            }
                        }
                    }
                }
            }
            }
        }

        Text {
            visible: root.activeItems.length > 0
            Layout.fillWidth: true
            text: "Drag to reorder or drop onto a zone tab · Right-click or × to remove"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(9)
            color: Theme.on_surface_variant
        }
    }

    // Compact wrapping pool of available elements (also a drop target to remove active chips)
    SectionLabel {
        title: "AVAILABLE ELEMENTS"
        detail: root.dragOverPool
            ? "Drop to remove"
            : ((root.availableModules.length + 1) + " available")
    }

    Rectangle {
        id: poolDropArea
        Layout.fillWidth: true
        implicitHeight: poolFlow.implicitHeight + 12
        radius: Theme.controlRadius
        color: root.dragOverPool ? Theme.alpha(Theme.error, 0.12) : "transparent"
        border.width: root.dragOverPool ? 1 : 0
        border.color: Theme.error

        Flow {
            id: poolFlow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 6
            spacing: 6

        Repeater {
            model: root.availableModules
            delegate: Rectangle {
                id: poolChip
                required property var modelData
                implicitWidth: poolRow.implicitWidth + 14
                implicitHeight: 28
                radius: Theme.controlRadius
                color: pM.containsMouse ? Theme.alpha(Theme.primary, 0.16) : Theme.surfaceContainerHigh
                border.width: 1
                border.color: pM.containsMouse ? Theme.primary : Theme.outline_variant

                Row {
                    id: poolRow
                    anchors.centerIn: parent
                    spacing: 5
                    M3Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: poolChip.modelData.icon
                        size: Theme.sf(12)
                        color: pM.containsMouse ? Theme.primary : Theme.on_surface_variant
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: poolChip.modelData.label
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                        color: Theme.foreground
                    }
                    M3Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "add"
                        size: Theme.sf(11)
                        color: Theme.primary
                    }
                }

                MouseArea {
                    id: pM
                    anchors.fill: parent
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    property real pressX: 0
                    property real pressY: 0
                    property bool moved: false

                    onPressed: (mouse) => {
                        pressX = mouse.x;
                        pressY = mouse.y;
                        moved = false;
                    }
                    onPositionChanged: (mouse) => {
                        if (!(mouse.buttons & Qt.LeftButton)) return;
                        if (!moved && Math.hypot(mouse.x - pressX, mouse.y - pressY) > 6) {
                            moved = true;
                            root.dragging = true;
                            root.dragId = poolChip.modelData.id;
                            root.dragFromZone = "";
                            root.dragFromIndex = -1;
                        }
                        if (moved) {
                            const sc = pM.mapToItem(null, mouse.x, mouse.y);
                            root.updateDragTarget(sc.x, sc.y);
                        }
                    }
                    onReleased: {
                        if (moved) {
                            moved = false;
                            root.commitDrag();
                        }
                    }
                    onCanceled: {
                        moved = false;
                        root.clearDrag();
                    }
                    onClicked: {
                        if (!moved) Config.barAddModule(poolChip.modelData.id, root.activeZone);
                    }
                }
            }
        }

        // Repeatable Separator chip
        Rectangle {
            implicitWidth: sepRow.implicitWidth + 14
            implicitHeight: 28
            radius: Theme.controlRadius
            color: sepM.containsMouse ? Theme.alpha(Theme.primary, 0.16) : Theme.surfaceContainerHigh
            border.width: 1
            border.color: sepM.containsMouse ? Theme.primary : Theme.outline_variant

            Row {
                id: sepRow
                anchors.centerIn: parent
                spacing: 5
                M3Icon { anchors.verticalCenter: parent.verticalCenter; icon: "more_vert"; size: Theme.sf(12); color: sepM.containsMouse ? Theme.primary : Theme.on_surface_variant }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Separator"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    font.bold: true
                    color: Theme.foreground
                }
                M3Icon { anchors.verticalCenter: parent.verticalCenter; icon: "add"; size: Theme.sf(11); color: Theme.primary }
            }

            MouseArea {
                id: sepM
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property real pressX: 0
                property real pressY: 0
                property bool moved: false

                onPressed: (mouse) => {
                    pressX = mouse.x;
                    pressY = mouse.y;
                    moved = false;
                }
                onPositionChanged: (mouse) => {
                    if (!(mouse.buttons & Qt.LeftButton)) return;
                    if (!moved && Math.hypot(mouse.x - pressX, mouse.y - pressY) > 6) {
                        moved = true;
                        root.dragging = true;
                        root.dragId = "sep";
                        root.dragFromZone = "";
                        root.dragFromIndex = -1;
                    }
                    if (moved) {
                        const sc = sepM.mapToItem(null, mouse.x, mouse.y);
                        root.updateDragTarget(sc.x, sc.y);
                    }
                }
                onReleased: {
                    if (moved) {
                        moved = false;
                        root.commitDrag();
                    }
                }
                onCanceled: {
                    moved = false;
                    root.clearDrag();
                }
                onClicked: {
                    if (!moved) Config.barAddModule("sep", root.activeZone);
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
                M3Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: root.dragId === "sep" ? "more_vert" : parent.parent.meta.icon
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
