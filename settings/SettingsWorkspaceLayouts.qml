import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

// Per-workspace layout overrides for Settings > Layout & Snap.
// Mirrors the snapshot exported by ~/.config/hypr/conf/floating_layout.lua and
// applies choices immediately through `hyprctl eval`. Explicit choices made here
// are pinned and survive Default Layout changes; "Same as Default" clears the
// override so the workspace follows Default Layout again.
ColumnLayout {
    id: root

    readonly property string statePath: Config.homeDir + "/.local/state/quickshell/hypr_workspace_layouts.json"
    readonly property var layoutOptions: [
        { id: "dwindle",      label: "Dwindle" },
        { id: "master",       label: "Master" },
        { id: "scrolling",    label: "Scrolling" },
        { id: "lua:floating", label: "Floating" }
    ]

    property string defaultLayout: "dwindle"
    property var overrides: ({}) // workspace name -> { layout, pinned }
    property var liveLayouts: ({}) // workspace name -> live layout id
    property var optimistic: ({}) // workspace name -> choice id until the snapshot catches up
    property string _lastRaw: ""
    readonly property var choiceOptions: [{ id: "default", label: "Same as Default" }].concat(layoutOptions)
    readonly property int workspaceCount: Math.max(1, Math.min(10, Math.round(Number(Config.workspaceCount) || 5)))
    readonly property var workspaceList: root._collectWorkspaceNames(root.overrides, root.liveLayouts, root.workspaceCount)

    Layout.fillWidth: true
    spacing: Theme.listGap

    function normalizeLayout(layout) {
        const s = String(layout || "").trim().toLowerCase();
        if (s === "floating" || s === "lua:floating") return "lua:floating";
        if (s === "dwindle" || s === "master" || s === "scrolling") return s;
        return "";
    }

    function layoutLabel(layout) {
        const n = root.normalizeLayout(layout);
        if (n === "lua:floating") return "Floating";
        if (n === "dwindle") return "Dwindle";
        if (n === "master") return "Master";
        if (n === "scrolling") return "Scrolling";
        return "Unknown";
    }

    function _normalizeOverrides(raw) {
        const out = {};
        if (!raw || typeof raw !== "object") return out;
        const keys = Object.keys(raw);
        for (let i = 0; i < keys.length; i++) {
            const k = String(keys[i]);
            if (k.length === 0 || k.indexOf("special:") === 0) continue;
            const entry = raw[k];
            if (!entry || typeof entry !== "object") continue;
            const layout = root.normalizeLayout(entry.layout);
            if (layout.length === 0) continue;
            out[k] = { layout: layout, pinned: entry.pinned === true };
        }
        return out;
    }

    function _normalizeLive(raw) {
        const out = {};
        if (!raw || typeof raw !== "object") return out;
        const keys = Object.keys(raw);
        for (let i = 0; i < keys.length; i++) {
            const k = String(keys[i]);
            if (k.length === 0 || k.indexOf("special:") === 0) continue;
            const layout = root.normalizeLayout(raw[k]);
            if (layout.length > 0) out[k] = layout;
        }
        return out;
    }

    function _collectWorkspaceNames(overrides, live, count) {
        const limit = Math.max(1, Math.min(10, Math.round(Number(count) || 5)));
        const seen = {};
        const numeric = [];
        const named = [];
        const pushName = (raw) => {
            const name = String(raw || "").trim();
            if (name.length === 0 || name.indexOf("special:") === 0 || seen[name]) return;
            seen[name] = true;
            if (/^[0-9]+$/.test(name)) numeric.push(name);
            else named.push(name);
        };
        for (let i = 1; i <= limit; i++) pushName(String(i));
        Object.keys(overrides || {}).forEach(pushName);
        Object.keys(live || {}).forEach(pushName);
        numeric.sort((a, b) => Number(a) - Number(b));
        named.sort((a, b) => a.localeCompare(b));
        return numeric.filter(n => Number(n) <= limit).concat(named);
    }

    function applyState(rawText) {
        const raw = String(rawText || "");
        if (raw === root._lastRaw) return;
        try {
            const parsed = JSON.parse(raw.trim() || "{}");
            if (!parsed || typeof parsed !== "object") return;
            root._lastRaw = raw;
            const def = root.normalizeLayout(parsed.default);
            const overrides = root._normalizeOverrides(parsed.workspaces);
            const live = root._normalizeLive(parsed.live);
            root.defaultLayout = def.length > 0 ? def : "dwindle";
            root.overrides = overrides;
            root.liveLayouts = live;
        } catch (e) {
            console.warn("SettingsWorkspaceLayouts: failed to parse workspace layouts:", e);
        }
    }

    function reloadState() {
        stateFile.reload();
    }

    function refreshFromHypr() {
        Quickshell.execDetached([
            "hyprctl", "eval",
            "if hypr_floating_layout and hypr_floating_layout.export_layouts then hypr_floating_layout.export_layouts() end"
        ]);
        reloadTimer.restart();
    }

    function currentChoice(wsName) {
        if (Object.prototype.hasOwnProperty.call(root.optimistic, wsName)) {
            return String(root.optimistic[wsName] || "default");
        }
        const ov = root.overrides ? root.overrides[wsName] : null;
        return (ov && ov.layout) ? (root.normalizeLayout(ov.layout) || "default") : "default";
    }

    function luaQuote(value) {
        const s = String(value || "");
        let out = '"';
        for (let i = 0; i < s.length; i++) {
            const c = s.charCodeAt(i);
            if (c === 92) out += "\\\\";
            else if (c === 34) out += "\\\"";
            else if (c === 10) out += "\\n";
            else if (c === 13) out += "\\r";
            else if (c < 32 || c === 127) out += "\\" + String(c).padStart(3, "0");
            else out += s.charAt(i);
        }
        return out + '"';
    }

    function chooseLayout(wsName, choice) {
        const name = String(wsName || "");
        const target = String(choice || "default");
        if (name.length === 0) return;
        if (root.currentChoice(name) === target) return;

        const nextOptimistic = Object.assign({}, root.optimistic);
        nextOptimistic[name] = target;
        root.optimistic = nextOptimistic;
        optimisticClearTimer.restart();

        const pinned = target !== "default";
        const expr = "if hypr_floating_layout and hypr_floating_layout.set_workspace_layout_by_name then "
            + "hypr_floating_layout.set_workspace_layout_by_name("
            + root.luaQuote(name) + ", " + root.luaQuote(target) + ", "
            + (pinned ? "true" : "false") + ") end";
        Quickshell.execDetached(["hyprctl", "eval", expr]);
        reloadTimer.restart();
        settleReloadTimer.restart();
    }

    onVisibleChanged: {
        if (visible) root.refreshFromHypr();
    }

    Component.onCompleted: {
        if (visible) root.refreshFromHypr();
    }

    Timer {
        id: reloadTimer
        interval: 220
        repeat: false
        onTriggered: root.reloadState()
    }

    Timer {
        id: settleReloadTimer
        interval: 650
        repeat: false
        onTriggered: root.reloadState()
    }

    Timer {
        id: optimisticClearTimer
        interval: 1500
        repeat: false
        onTriggered: {
            root.optimistic = ({});
            root.reloadState();
        }
    }

    Timer {
        interval: 3000
        repeat: true
        running: root.visible
        onTriggered: root.reloadState()
    }

    FileView {
        id: stateFile
        path: root.statePath
        watchChanges: true
        printErrors: false
        onLoaded: root.applyState(text())
        onLoadFailed: { /* no snapshot exported yet */ }
        onFileChanged: reload()
    }

    // Card header
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: headerCol.implicitHeight + 28
        radius: Theme.cardRadius
        color: Theme.surfaceContainer
        border.width: 1
        border.color: Theme.outline_variant

        ColumnLayout {
            id: headerCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.topMargin: 14
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "Per-Workspace Layouts"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    elide: Text.ElideRight
                }

                M3Button {
                    variant: "text"
                    size: "xs"
                    icon: "refresh"
                    label: "Refresh"
                    accessibleName: "Refresh workspace layouts"
                    onClicked: root.refreshFromHypr()
                }
            }

            Text {
                Layout.fillWidth: true
                text: "Pick a layout for individual workspaces. Overrides chosen here are pinned and stay when Default Layout changes; Same as Default follows it. Live shows what each open workspace is using."
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                wrapMode: Text.WordWrap
            }
        }
    }

    // Workspace rows
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: wsList.implicitHeight + 8
        radius: Theme.cardRadius
        color: Theme.surfaceContainer
        border.width: 1
        border.color: Theme.outline_variant
        clip: true

        ColumnLayout {
            id: wsList
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 4
            spacing: 0

            Repeater {
                model: root.workspaceList

                delegate: ColumnLayout {
                    id: wsRow

                    required property string modelData
                    required property int index

                    readonly property string wsName: String(wsRow.modelData || "")
                    readonly property var overrideEntry: root.overrides ? (root.overrides[wsRow.wsName] || null) : null
                    readonly property string pendingChoice: Object.prototype.hasOwnProperty.call(root.optimistic, wsRow.wsName)
                        ? String(root.optimistic[wsRow.wsName] || "default") : ""
                    readonly property string selectedChoice: wsRow.pendingChoice.length > 0
                        ? wsRow.pendingChoice
                        : (wsRow.overrideEntry && wsRow.overrideEntry.layout
                            ? (root.normalizeLayout(wsRow.overrideEntry.layout) || "default")
                            : "default")
                    readonly property string effectiveLayout: wsRow.selectedChoice === "default"
                        ? root.defaultLayout : wsRow.selectedChoice
                    readonly property string liveLayout: root.liveLayouts ? String(root.liveLayouts[wsRow.wsName] || "") : ""
                    readonly property bool liveMismatch: wsRow.liveLayout.length > 0
                        && wsRow.liveLayout !== wsRow.effectiveLayout

                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        visible: wsRow.index > 0
                        Layout.fillWidth: true
                        Layout.leftMargin: 16
                        Layout.rightMargin: 16
                        implicitHeight: 1
                        color: Theme.alpha(Theme.outline_variant, 0.7)
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 16
                        Layout.rightMargin: 16
                        Layout.topMargin: 10
                        spacing: 12

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                Layout.fillWidth: true
                                text: "Workspace " + wsRow.wsName
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: {
                                    if (wsRow.overrideEntry && wsRow.overrideEntry.layout) {
                                        const base = root.layoutLabel(wsRow.overrideEntry.layout) + " override";
                                        return wsRow.overrideEntry.pinned ? base + " · Pinned" : base + " · Not pinned";
                                    }
                                    return "Same as Default · " + root.layoutLabel(root.defaultLayout);
                                }
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            text: wsRow.liveLayout.length > 0
                                ? "Live: " + root.layoutLabel(wsRow.liveLayout)
                                : "Not open"
                            color: wsRow.liveMismatch ? Theme.primary : Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.weight: wsRow.liveMismatch ? Font.DemiBold : Font.Normal
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 16
                        Layout.rightMargin: 16
                        Layout.bottomMargin: 12
                        spacing: 8

                        Text {
                            text: "Layout"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }

                        Item { Layout.fillWidth: true }

                        M3Dropdown {
                            Layout.preferredWidth: Math.round(158 * Config.fontScale)
                            controlHeight: 28
                            options: root.choiceOptions
                            currentValue: wsRow.selectedChoice
                            accessibleName: "Layout for workspace " + wsRow.wsName
                            onSelected: (v) => root.chooseLayout(wsRow.wsName, String(v))
                        }
                    }
                }
            }
        }
    }
}
