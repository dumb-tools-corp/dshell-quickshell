import QtQuick
import QtQuick.Layouts
import Quickshell
import "../widgets/WidgetCatalog.js" as Catalog
import "WidgetDataHelpers.js" as DataHelpers
import ".."

// Agnostic Widget Data Inspector view inside the Widget Launcher.
// Dynamically discovers, groups, formats, copies, and clears data created by
// ANY current or future desktop widget in Config.desktopWidgetData & RuntimeState.
ColumnLayout {
    id: root

    property string searchQuery: ""
    property bool includeSettings: false
    property var expandedJson: ({})
    property string confirmClearGroup: ""
    property int selectedIndex: 0

    signal contextRequested(string title, var actions)
    signal ensureVisibleY(real y, real h)

    spacing: 8

    onSearchQueryChanged: selectedIndex = 0
    onDataGroupsChanged: {
        if (selectedIndex >= dataGroups.length) selectedIndex = Math.max(0, dataGroups.length - 1);
    }

    function ensureSelectedVisible() {
        if (selectedIndex < 0 || selectedIndex >= cardsRep.count) return;
        const item = cardsRep.itemAt(selectedIndex);
        if (item) {
            root.ensureVisibleY(cardsCol.y + item.y, item.height);
        }
    }

    function openContextForGroup(grp) {
        if (!grp) return;
        const showJson = !!(root.expandedJson && root.expandedJson[grp.id]);
        const confirming = root.confirmClearGroup === grp.id;
        root.contextRequested(grp.name + " Data", [
            { label: showJson ? "Show Formatted View" : "Show Raw JSON", run: () => root.toggleJsonView(grp.id) },
            { label: "Copy JSON", run: () => root.copyGroupJson(grp) },
            { label: confirming ? "Confirm Clear Stored Data" : "Clear Stored Data", danger: true, run: () => root.requestClearGroup(grp) }
        ]);
    }

    function handleKey(ev) {
        const ctrl = (ev.modifiers & Qt.ControlModifier) !== 0;
        const n = root.dataGroups.length;
        if (ev.key === Qt.Key_Escape) {
            if (root.confirmClearGroup.length > 0) {
                root.confirmClearGroup = "";
                return true;
            }
            return false;
        }
        if (n === 0) return false;
        if (ev.key === Qt.Key_Down || (ctrl && ev.key === Qt.Key_N)) {
            root.selectedIndex = (root.selectedIndex + 1) % n;
            Qt.callLater(root.ensureSelectedVisible);
            return true;
        }
        if (ev.key === Qt.Key_Up || (ctrl && ev.key === Qt.Key_P)) {
            root.selectedIndex = (root.selectedIndex - 1 + n) % n;
            Qt.callLater(root.ensureSelectedVisible);
            return true;
        }
        const grp = root.dataGroups[Math.max(0, Math.min(root.selectedIndex, n - 1))];
        if (!grp) return false;
        if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
            if (root.confirmClearGroup === grp.id) {
                root.clearGroupData(grp);
            } else {
                root.toggleJsonView(grp.id);
            }
            return true;
        }
        if (ev.key === Qt.Key_Delete) {
            root.requestClearGroup(grp);
            return true;
        }
        if (ctrl && (ev.key === Qt.Key_B || ev.key === Qt.Key_K)) {
            root.openContextForGroup(grp);
            return true;
        }
        return false;
    }

    Timer {
        id: confirmResetTimer
        interval: 3500
        repeat: false
        onTriggered: root.confirmClearGroup = ""
    }

    function humanizeKey(rawKey) { return DataHelpers.humanizeKey(rawKey); }
    function fieldLabel(rawKey, groupId) { return DataHelpers.fieldLabel(rawKey, groupId); }
    function resolveWidgetMeta(rawKey) { return DataHelpers.resolveWidgetMeta(rawKey, WidgetRegistry.allWidgets); }
    function formatValueSummary(val) { return DataHelpers.formatValueSummary(val); }
    function isEmptyData(val) { return DataHelpers.isEmptyData(val); }

    readonly property var dataGroups: {
        const _kvRev = WidgetRegistry.kvRevision;
        const _wRev = WidgetRegistry.revision;
        return DataHelpers.buildDataGroups({
            widgetData: Config.desktopWidgetData,
            runtimeData: RuntimeState.data,
            sqlData: WidgetRegistry.kvDump,
            allWidgets: WidgetRegistry.allWidgets,
            byIdFn: (wid) => WidgetRegistry.byId(wid),
            includeSettings: root.includeSettings,
            searchQuery: root.searchQuery
        });
    }

    function copyGroupJson(grp) {
        const obj = DataHelpers.groupToJsonObject(grp);
        Quickshell.execDetached(["wl-copy", "--", JSON.stringify(obj, null, 2)]);
        Notify.status("Copied " + grp.name + " data as JSON");
    }

    function requestClearGroup(grp) {
        if (!grp) return;
        if (root.confirmClearGroup === grp.id) {
            root.clearGroupData(grp);
        } else {
            root.confirmClearGroup = grp.id;
            confirmResetTimer.restart();
            Notify.status("Click Clear again (or press Enter) to clear " + grp.name + " data");
        }
    }

    function clearGroupData(grp) {
        let clearedSqlData = false;
        let clearedSqlSettings = false;
        for (let i = 0; i < grp.entries.length; i++) {
            const e = grp.entries[i];
            if (e.store === "config") Config.removeWidgetData(e.key);
            else if (e.store === "sqlite_data") {
                if (!clearedSqlData) { WidgetRegistry.clearKv(grp.id, "data"); clearedSqlData = true; }
            } else if (e.store === "sqlite_settings") {
                if (!clearedSqlSettings) { WidgetRegistry.clearKv(grp.id, "settings"); clearedSqlSettings = true; }
            } else RuntimeState.set(e.key, null, true);
        }
        root.confirmClearGroup = "";
        Notify.status("Cleared data for " + grp.name);
    }

    Component.onCompleted: WidgetRegistry.refreshKvDump()

    function toggleJsonView(gid) {
        const next = Object.assign({}, root.expandedJson || ({}));
        next[gid] = !next[gid];
        root.expandedJson = next;
    }

    function exportAllJson() {
        const out = {};
        for (let i = 0; i < root.dataGroups.length; i++) {
            const g = root.dataGroups[i];
            out[g.id] = DataHelpers.groupToJsonObject(g);
        }
        Quickshell.execDetached(["wl-copy", "--", JSON.stringify(out, null, 2)]);
        Notify.status("Copied all widget data (" + root.dataGroups.length + " widgets)");
    }

    // ---- Top Filter & Export Strip
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: root.dataGroups.length + " widget" + (root.dataGroups.length === 1 ? "" : "s") + " with stored data"
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
        }

        Item { Layout.fillWidth: true }

        Rectangle {
            width: incLbl.implicitWidth + 14
            height: 24
            radius: Config.cornerRadius
            color: root.includeSettings ? Theme.alpha(Theme.primary, 0.18) : (incM.containsMouse ? Theme.surface_variant : "transparent")
            border.width: 1
            border.color: root.includeSettings ? Theme.primary : Theme.outline_variant
            Accessible.role: Accessible.CheckBox
            Accessible.name: root.includeSettings ? "Showing settings and data" : "User data only"
            Text {
                id: incLbl; anchors.centerIn: parent
                textFormat: Text.StyledText
                text: root.includeSettings ? Theme.iconLabel("󰒓", "Showing Settings + Data") : Theme.iconLabel("󰆼", "User Data Only")
                color: root.includeSettings ? Theme.primary : Theme.on_surface_variant
                font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale)); font.bold: root.includeSettings
            }
            MouseArea {
                id: incM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: root.includeSettings = !root.includeSettings
            }
        }

        Rectangle {
            visible: root.dataGroups.length > 0
            width: expAllLbl.implicitWidth + 14
            height: 24
            radius: Config.cornerRadius
            color: expAllM.containsMouse ? Theme.surface_variant : "transparent"
            border.width: 1
            border.color: Theme.outline_variant
            Accessible.role: Accessible.Button
            Accessible.name: "Copy all widget data as JSON"
            Text {
                id: expAllLbl; anchors.centerIn: parent
                textFormat: Text.StyledText
                text: Theme.iconLabel("󰆏", "Copy All JSON")
                color: Theme.foreground
                font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
            }
            MouseArea {
                id: expAllM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: root.exportAllJson()
            }
        }
    }

    // ---- Agnostic Data Cards List
    ColumnLayout {
        id: cardsCol
        visible: root.dataGroups.length > 0
        Layout.fillWidth: true
        spacing: 8

        Repeater {
            id: cardsRep
            model: root.dataGroups
            delegate: WidgetDataGroupCard {
                showJson: !!(root.expandedJson && root.expandedJson[modelData.id])
                confirming: root.confirmClearGroup === modelData.id
                isSel: index === root.selectedIndex
                onHovered: (rowIndex) => root.selectedIndex = rowIndex
                onSelected: (rowIndex) => root.selectedIndex = rowIndex
                onContextMenuRequested: (grp) => root.openContextForGroup(grp)
                onToggleJsonRequested: (gid) => root.toggleJsonView(gid)
                onCopyJsonRequested: (grp) => root.copyGroupJson(grp)
                onClearRequested: (grp) => root.requestClearGroup(grp)
            }
        }
    }

    // Empty state
    Item {
        visible: root.dataGroups.length === 0
        Layout.fillWidth: true
        Layout.preferredHeight: 160
        Column {
            anchors.centerIn: parent
            spacing: 6
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Theme.icon("󰆼")
                color: Theme.outline; font.family: Theme.iconFontFor("󰆼"); font.pixelSize: Math.max(22, Math.round(28 * Config.fontScale))
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.searchQuery.trim().length > 0 ? "No widget data matches your search" : "No widget data recorded yet"
                color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
            }
        }
    }
}
