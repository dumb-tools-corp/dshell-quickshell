import QtQuick
import QtQuick.Layouts
import Quickshell
import "../widgets/WidgetCatalog.js" as Catalog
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

    function humanizeKey(rawKey) {
        const s = String(rawKey || "")
            .replace(/_(cfg|data|vals|val|days|slots|grid|best|text|page|items|names|goal|repo|state)$/i, "")
            .replace(/[_-]+/g, " ")
            .replace(/([a-z])([A-Z])/g, "$1 $2")
            .trim();
        if (!s) return String(rawKey || "Data");
        return s.split(/\s+/).map(w => w.charAt(0).toUpperCase() + w.slice(1)).join(" ");
    }

    function fieldLabel(rawKey, groupId) {
        let s = String(rawKey || "");
        if (groupId && s.toLowerCase().indexOf(groupId.toLowerCase() + "_") === 0) {
            s = s.slice(groupId.length + 1);
        } else if (groupId && s.toLowerCase() === groupId.toLowerCase()) {
            return "data";
        }
        return s.replace(/_/g, " ");
    }

    function resolveWidgetMeta(rawKey) {
        const k = String(rawKey || "").toLowerCase();
        const base = k.replace(/_(cfg|data|vals|val|days|slots|grid|best|text|page|items|names|goal|repo|state)$/, "");
        const aliases = {
            "todos": "todo",
            "matrix": "eisenhower",
            "sticky": "sticky"
        };
        const lookup = aliases[base] || base;
        let best = null;
        let bestLen = 0;
        const list = WidgetRegistry.allWidgets;
        for (let i = 0; i < list.length; i++) {
            const w = list[i];
            const wid = String(w.id).toLowerCase();
            if (wid === lookup || wid === k) return w;
            if (k.indexOf(wid + "_") === 0 && wid.length > bestLen) {
                best = w;
                bestLen = wid.length;
            }
        }
        return best;
    }

    function formatValueSummary(val) {
        if (val === null || val === undefined) return "—";
        if (typeof val === "boolean") return val ? "On" : "Off";
        if (typeof val === "number") return String(val);
        if (typeof val === "string") {
            const t = val.trim();
            if (!t) return "(empty)";
            return t.length > 220 ? (t.slice(0, 220) + "…") : t;
        }
        if (Array.isArray(val)) {
            if (val.length === 0) return "(empty list)";
            const lines = [];
            const lim = Math.min(val.length, 8);
            for (let i = 0; i < lim; i++) {
                const it = val[i];
                if (it && typeof it === "object") {
                    const done = it.done !== undefined ? (it.done ? "✓ " : "○ ") : "";
                    const lbl = it.text || it.title || it.name || it.label || it.q || JSON.stringify(it);
                    const tag = it.col !== undefined ? (" [" + it.col + "]") : (it.status ? (" [" + it.status + "]") : "");
                    lines.push(done + String(lbl) + tag);
                } else {
                    lines.push("• " + String(it));
                }
            }
            if (val.length > lim) lines.push("… +" + (val.length - lim) + " more");
            return lines.join("\n");
        }
        if (typeof val === "object") {
            const keys = Object.keys(val);
            if (keys.length === 0) return "(empty)";
            const lines = [];
            const lim = Math.min(keys.length, 8);
            for (let i = 0; i < lim; i++) {
                const k = keys[i];
                const v = val[k];
                let vStr = "";
                if (Array.isArray(v)) vStr = v.length + " item" + (v.length === 1 ? "" : "s");
                else if (v && typeof v === "object") vStr = JSON.stringify(v);
                else if (typeof v === "boolean") vStr = v ? "Yes" : "No";
                else vStr = String(v);
                if (vStr.length > 90) vStr = vStr.slice(0, 90) + "…";
                lines.push(k + ": " + vStr);
            }
            if (keys.length > lim) lines.push("… +" + (keys.length - lim) + " more fields");
            return lines.join("\n");
        }
        return String(val);
    }

    function isEmptyData(val) {
        if (val === null || val === undefined) return true;
        if (typeof val === "string") return val.trim().length === 0;
        if (Array.isArray(val)) return val.length === 0;
        if (typeof val === "object") return Object.keys(val).length === 0;
        return false;
    }

    readonly property var dataGroups: {
        const _kvRev = WidgetRegistry.kvRevision;
        const _wRev = WidgetRegistry.revision;
        const wData = (Config.desktopWidgetData && typeof Config.desktopWidgetData === "object") ? Config.desktopWidgetData : ({});
        const rData = (RuntimeState.data && typeof RuntimeState.data === "object") ? RuntimeState.data : ({});
        const sqlData = (WidgetRegistry.kvDump && typeof WidgetRegistry.kvDump === "object") ? WidgetRegistry.kvDump : ({});
        const q = String(root.searchQuery || "").trim().toLowerCase();
        const groupsMap = {};
        const groupOrder = [];

        function addEntry(storeName, key, val, explicitWid, explicitIsCfg, explicitLabel) {
            const isCfg = (explicitIsCfg !== undefined) ? !!explicitIsCfg : /_cfg$/i.test(key);
            if (!root.includeSettings && isCfg) return;
            if (!root.includeSettings && storeName === "runtime" && isEmptyData(val)) return;

            const meta = explicitWid ? WidgetRegistry.byId(explicitWid) : root.resolveWidgetMeta(key);
            const gid = explicitWid || (meta ? meta.id : key.replace(/_(cfg|data|vals|val|days|slots|grid|best|text|page|items|names|goal|repo|state)$/i, ""));
            if (!groupsMap[gid]) {
                groupsMap[gid] = {
                    id: gid,
                    name: meta ? meta.name : root.humanizeKey(gid),
                    icon: meta ? meta.icon : "󰆼",
                    category: meta ? meta.category : "Custom Data",
                    entries: []
                };
                groupOrder.push(gid);
            }
            groupsMap[gid].entries.push({
                store: storeName,
                key: key,
                label: explicitLabel || root.fieldLabel(key, gid),
                isCfg: isCfg,
                value: val,
                summary: root.formatValueSummary(val)
            });
        }

        const wKeys = Object.keys(wData).sort();
        for (let i = 0; i < wKeys.length; i++) {
            addEntry("config", wKeys[i], wData[wKeys[i]]);
        }

        // Include SQLite widget_kv entries managed by dshell-ctl
        const sWids = Object.keys(sqlData).sort();
        for (let si = 0; si < sWids.length; si++) {
            const wid = sWids[si];
            const nsObj = sqlData[wid];
            if (!nsObj || typeof nsObj !== "object") continue;
            if (nsObj.data && typeof nsObj.data === "object") {
                const dk = Object.keys(nsObj.data).sort();
                for (let j = 0; j < dk.length; j++) {
                    addEntry("sqlite_data", dk[j], nsObj.data[dk[j]], wid, false, "SQLite · " + root.humanizeKey(dk[j]));
                }
            }
            if (nsObj.settings && typeof nsObj.settings === "object") {
                const sk = Object.keys(nsObj.settings).sort();
                for (let j = 0; j < sk.length; j++) {
                    addEntry("sqlite_settings", sk[j], nsObj.settings[sk[j]], wid, true, "SQLite Setting · " + root.humanizeKey(sk[j]));
                }
            }
        }

        // Include widget runtime entries (excluding shell system keys & network caches)
        const systemRuntimeKeys = {
            "notifications": true,
            "focusModes": true,
            "focusTimer": true,
            "battery_critical_cancelled": true
        };
        const rKeys = Object.keys(rData).sort();
        for (let j = 0; j < rKeys.length; j++) {
            const rk = rKeys[j];
            if (systemRuntimeKeys[rk] || rk.indexOf("cache_") === 0) continue;
            addEntry("runtime", rk, rData[rk]);
        }

        const out = [];
        for (let g = 0; g < groupOrder.length; g++) {
            const grp = groupsMap[groupOrder[g]];
            if (q.length > 0) {
                let hay = (grp.name + " " + grp.category + " " + grp.id).toLowerCase();
                for (let e = 0; e < grp.entries.length; e++) {
                    hay += " " + grp.entries[e].key.toLowerCase() + " " + grp.entries[e].summary.toLowerCase();
                }
                if (hay.indexOf(q) < 0) continue;
            }
            out.push(grp);
        }
        out.sort((a, b) => a.name.localeCompare(b.name));
        return out;
    }

    function copyGroupJson(grp) {
        const obj = {};
        for (let i = 0; i < grp.entries.length; i++) {
            obj[grp.entries[i].key] = grp.entries[i].value;
        }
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
            out[g.id] = {};
            for (let j = 0; j < g.entries.length; j++) {
                out[g.id][g.entries[j].key] = g.entries[j].value;
            }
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
                text: root.includeSettings ? "󰒓 Showing Settings + Data" : "󰆼 User Data Only"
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
                text: "󰆏 Copy All JSON"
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
            delegate: Rectangle {
                id: dCard
                required property var modelData
                required property int index
                readonly property bool showJson: !!(root.expandedJson && root.expandedJson[modelData.id])
                readonly property bool confirming: root.confirmClearGroup === modelData.id
                readonly property bool isSel: index === root.selectedIndex

                Layout.fillWidth: true
                implicitHeight: cardCol.implicitHeight + 20
                radius: Config.cornerRadius
                color: isSel ? Theme.alpha(Theme.primary, 0.10) : Theme.alpha(Theme.surface_variant, 0.55)
                border.width: 1
                border.color: confirming ? Theme.error : (isSel ? Theme.primary : Theme.outline_variant)
                Accessible.role: Accessible.ListItem
                Accessible.name: dCard.modelData.name + " stored data"

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onEntered: root.selectedIndex = dCard.index
                    onClicked: (ev) => {
                        root.selectedIndex = dCard.index;
                        if (ev.button === Qt.RightButton) {
                            root.openContextForGroup(dCard.modelData);
                        }
                    }
                }

                ColumnLayout {
                    id: cardCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 28; Layout.preferredHeight: 28
                            radius: Config.cornerRadius
                            color: Theme.alpha(Theme.primary, 0.16)
                            Text {
                                anchors.centerIn: parent
                                text: dCard.modelData.icon
                                color: Theme.primary
                                font.family: Theme.fontFamily; font.pixelSize: Math.max(12, Math.round(14 * Config.fontScale))
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                Layout.fillWidth: true
                                text: dCard.modelData.name
                                color: Theme.foreground
                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: dCard.modelData.category + " · " + dCard.modelData.entries.length + " key" + (dCard.modelData.entries.length === 1 ? "" : "s")
                                color: Theme.outline
                                font.family: Theme.fontFamily; font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                            }
                        }

                        Rectangle {
                            width: jsonLbl.implicitWidth + 10; height: 22; radius: Config.cornerRadius
                            color: dCard.showJson ? Theme.alpha(Theme.primary, 0.22) : (jsonM.containsMouse ? Theme.surface : "transparent")
                            border.width: 1; border.color: dCard.showJson ? Theme.primary : Theme.outline_variant
                            Accessible.role: Accessible.Button
                            Accessible.name: dCard.showJson ? "Show formatted view" : "Show raw JSON"
                            Text {
                                id: jsonLbl; anchors.centerIn: parent; text: "{ }"
                                color: dCard.showJson ? Theme.primary : Theme.on_surface_variant
                                font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale)); font.bold: true
                            }
                            MouseArea {
                                id: jsonM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleJsonView(dCard.modelData.id)
                            }
                        }

                        Rectangle {
                            width: cpLbl.implicitWidth + 10; height: 22; radius: Config.cornerRadius
                            color: cpM.containsMouse ? Theme.surface : "transparent"
                            border.width: 1; border.color: Theme.outline_variant
                            Accessible.role: Accessible.Button
                            Accessible.name: "Copy " + dCard.modelData.name + " JSON"
                            Text {
                                id: cpLbl; anchors.centerIn: parent; text: "󰆏 Copy"
                                color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                            }
                            MouseArea {
                                id: cpM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.copyGroupJson(dCard.modelData)
                            }
                        }

                        Rectangle {
                            width: clrLbl.implicitWidth + 10; height: 22; radius: Config.cornerRadius
                            color: dCard.confirming ? Theme.error : (clrM.containsMouse ? Theme.alpha(Theme.error, 0.20) : "transparent")
                            border.width: 1; border.color: dCard.confirming ? Theme.error : Theme.outline_variant
                            Accessible.role: Accessible.Button
                            Accessible.name: dCard.confirming ? ("Confirm clear " + dCard.modelData.name + " data") : ("Clear " + dCard.modelData.name + " data")
                            Text {
                                id: clrLbl; anchors.centerIn: parent
                                text: dCard.confirming ? "Confirm Clear" : "󰆴 Clear"
                                color: dCard.confirming ? Theme.on_error : (clrM.containsMouse ? Theme.error : Theme.on_surface_variant)
                                font.family: Theme.fontFamily; font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale)); font.bold: dCard.confirming
                            }
                            MouseArea {
                                id: clrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.requestClearGroup(dCard.modelData)
                            }
                        }
                    }

                    // Formatted key-value entries
                    ColumnLayout {
                        visible: !dCard.showJson
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: dCard.modelData.entries
                            delegate: Rectangle {
                                id: eRow
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: eCol.implicitHeight + 12
                                radius: Config.cornerRadius
                                color: Theme.alpha(Theme.surface, 0.72)
                                border.width: 1
                                border.color: Theme.outline_variant

                                ColumnLayout {
                                    id: eCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 6
                                    spacing: 3

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: eRow.modelData.label.toUpperCase()
                                            color: Theme.primary
                                            font.family: Theme.fontFamily; font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale)); font.bold: true
                                        }
                                        Text {
                                            text: "(" + eRow.modelData.key + (eRow.modelData.store === "runtime" ? " · live" : "") + ")"
                                            color: Theme.outline
                                            font.family: Theme.fontFamily; font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: eRow.modelData.summary
                                        wrapMode: Text.Wrap
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                                    }
                                }
                            }
                        }
                    }

                    // Raw JSON view
                    Rectangle {
                        visible: dCard.showJson
                        Layout.fillWidth: true
                        implicitHeight: rawJsonTxt.implicitHeight + 14
                        radius: Config.cornerRadius
                        color: Theme.background
                        border.width: 1; border.color: Theme.outline_variant

                        Text {
                            id: rawJsonTxt
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 7
                            wrapMode: Text.WrapAnywhere
                            color: Theme.on_surface
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                            text: {
                                if (!dCard.showJson) return "";
                                const obj = {};
                                for (let i = 0; i < dCard.modelData.entries.length; i++) {
                                    obj[dCard.modelData.entries[i].key] = dCard.modelData.entries[i].value;
                                }
                                const s = JSON.stringify(obj, null, 2);
                                return s.length > 1600 ? (s.slice(0, 1600) + "\n… (truncated)") : s;
                            }
                        }
                    }
                }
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
                text: "󰆼"
                color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: Math.max(22, Math.round(28 * Config.fontScale))
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.searchQuery.trim().length > 0 ? "No widget data matches your search" : "No widget data recorded yet"
                color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
            }
        }
    }
}
