import QtQuick
import QtQuick.Layouts
import Quickshell
import "../popups"
import ".."

// Base UI Keyboard Shortcuts & XKB Key Remapping editor.
// - Section 1: XKB Key Remapping
// - Section 2: All Hyprland conf/keymaps.lua shortcuts — clean monospace text shortcuts,
//              click any list item to edit in a live visual-keyboard dialog
// - Section 3: Custom user shortcuts managed via modal dialog
ColumnLayout {
    id: root

    property string filterText: ""
    property string keyFilterCombo: ""
    property string selectedCategory: "All"

    // Modal edit dialog state (for system shortcuts & key-press search)
    property bool editDialogOpen: false
    property string editDialogMode: "system" // "system" | "search" | "custom_keys"
    property var editingBind: null

    // Add Custom Shortcut dialog state
    property bool customDialogOpen: false
    property string customLabel: ""
    property string customCombo: ""
    property string actionType: "shell"
    property string actionValue: "overview"
    property string customCmd: ""

    readonly property var xkbPresets: [
        { v: "",                     l: "None (Default)" },
        { v: "caps:escape",          l: "Caps Lock → Escape" },
        { v: "caps:ctrl_modifier",   l: "Caps Lock → Ctrl" },
        { v: "caps:swapescape",      l: "Swap Caps Lock & Escape" },
        { v: "grp:alt_shift_toggle", l: "Alt + Shift Layout Switch" },
        { v: "grp:win_space_toggle", l: "Super + Space Layout Switch" },
        { v: "__custom__",           l: "Custom XKB Options…" }
    ]

    readonly property string xkbDropdownVal: {
        const cur = String(HyprSettings.kbOptions || "").trim();
        for (let i = 0; i < root.xkbPresets.length - 1; i++) {
            if (root.xkbPresets[i].v === cur) return cur;
        }
        return "__custom__";
    }

    readonly property var actionTypes: [
        { v: "shell",     l: "Shell & Overlays" },
        { v: "window",    l: "Window Management" },
        { v: "workspace", l: "Workspaces" },
        { v: "layout",    l: "Layout" },
        { v: "media",     l: "Media & Audio" },
        { v: "exec",      l: "Custom Command" }
    ]

    readonly property var actionPresets: ({
        shell: [
            { v: "overview",   l: "Mission Control" },
            { v: "launcher",   l: "App Launcher" },
            { v: "settings",   l: "Settings App" },
            { v: "screenshot", l: "Screenshot" },
            { v: "lock",       l: "Lock Screen" },
            { v: "theme",      l: "Toggle Theme" },
            { v: "nightlight", l: "Night Light" },
            { v: "dnd",        l: "Do Not Disturb" },
            { v: "powermenu",  l: "Power Menu" }
        ],
        window: [
            { v: "close",      l: "Close Window" },
            { v: "float",      l: "Toggle Float" },
            { v: "maximize",   l: "Maximize" },
            { v: "fullscreen", l: "Fullscreen" },
            { v: "center",     l: "Center Window" },
            { v: "pin",        l: "Pin Window" }
        ],
        workspace: [
            { v: "next",       l: "Next Workspace" },
            { v: "prev",       l: "Prev Workspace" },
            { v: "move_next",  l: "Move Win → Next" },
            { v: "move_prev",  l: "Move Win → Prev" }
        ],
        layout: [
            { v: "toggle",     l: "Cycle Layouts" },
            { v: "dwindle",    l: "Dwindle Mode" },
            { v: "master",     l: "Master Mode" },
            { v: "scrolling",  l: "Scrolling Mode" },
            { v: "floating",   l: "Floating Mode" }
        ],
        media: [
            { v: "play_pause", l: "Play / Pause" },
            { v: "next",       l: "Next Track" },
            { v: "prev",       l: "Prev Track" },
            { v: "mute",       l: "Mute Audio" },
            { v: "vol_up",     l: "Volume Up" },
            { v: "vol_down",   l: "Volume Down" },
            { v: "bright_up",  l: "Brightness Up" },
            { v: "bright_down",l: "Brightness Down" }
        ]
    })

    readonly property var categoryOptions: {
        const seen = { "All": true };
        const out = [{ v: "All", l: "All Categories" }];
        const list = Array.isArray(HyprSettings.systemKeybinds) ? HyprSettings.systemKeybinds : [];
        for (let i = 0; i < list.length; i++) {
            const cat = String(list[i] && list[i].category || "").trim();
            if (cat && !seen[cat]) {
                seen[cat] = true;
                out.push({ v: cat, l: cat });
            }
        }
        return out;
    }

    function _normalizeKeyToken(tok) {
        const p = String(tok || "").trim().toLowerCase();
        if (!p) return "";
        if (p === "super" || p === "win" || p === "meta" || p === "mod4") return "super";
        if (p === "ctrl" || p === "control") return "ctrl";
        if (p === "alt" || p === "mod1") return "alt";
        if (p === "shift") return "shift";
        if (p === "enter") return "return";
        if (p === ",") return "comma";
        if (p === ".") return "period";
        if (p === "/") return "slash";
        if (p === "\\") return "backslash";
        if (p === ";") return "semicolon";
        if (p === "'") return "apostrophe";
        if (p === "`" || p === "~") return "grave";
        if (p === "-") return "minus";
        if (p === "=") return "equal";
        if (p === "esc") return "escape";
        if (p === "del") return "delete";
        if (p === "bs" || p === "backspace") return "backspace";
        return p;
    }

    function _parseComboParts(comboStr) {
        const raw = String(comboStr || "").trim();
        if (!raw) return { mods: [], key: "", isComboQuery: false };
        const spaced = raw.replace(/\+/g, " ");
        const parts = spaced.split(/\s+/).filter(p => p.length > 0);
        const modSet = {};
        const nonMods = [];
        for (let i = 0; i < parts.length; i++) {
            const p = root._normalizeKeyToken(parts[i]);
            if (p === "super" || p === "ctrl" || p === "alt" || p === "shift") {
                modSet[p] = true;
            } else if (p.length > 0) {
                nonMods.push(p);
            }
        }
        const mods = Object.keys(modSet).sort();
        const key = nonMods.length === 1 ? nonMods[0] : "";
        const isComboQuery = mods.length > 0 && nonMods.length <= 1;
        return { mods: mods, key: key, isComboQuery: isComboQuery };
    }

    function comboMatchesKeyFilter(bindCombo, filterCombo) {
        const f = root._parseComboParts(filterCombo);
        const b = root._parseComboParts(bindCombo);
        if (!f.key && f.mods.length === 0) return true;
        if (f.key && b.key !== f.key) return false;
        if (f.mods.length === 0) return true;
        if (b.mods.length !== f.mods.length) return false;
        for (let i = 0; i < f.mods.length; i++) {
            if (b.mods[i] !== f.mods[i]) return false;
        }
        return true;
    }

    function scoreBindQuery(labelStr, comboStr, extraStr, query) {
        const qRaw = String(query || "").trim();
        if (qRaw.length === 0) return 1;
        const parsed = root._parseComboParts(qRaw);
        const b = root._parseComboParts(comboStr);

        if (parsed.isComboQuery) {
            for (let i = 0; i < parsed.mods.length; i++) {
                if (b.mods.indexOf(parsed.mods[i]) < 0) return 0;
            }
            if (parsed.key.length > 0) {
                if (b.key === parsed.key) {
                    return b.mods.length === parsed.mods.length ? 1000 : 750;
                }
                if (parsed.key.length >= 2 && b.key.indexOf(parsed.key) === 0) {
                    return b.mods.length === parsed.mods.length ? 600 : 450;
                }
                return 0;
            }
            return b.mods.length === parsed.mods.length ? 500 : 300;
        }

        const q = qRaw.toLowerCase();
        const lbl = String(labelStr || "").toLowerCase();
        const comboLow = String(comboStr || "").toLowerCase();
        const extraLow = String(extraStr || "").toLowerCase();

        if (lbl === q) return 1000;
        if (lbl.indexOf(q) === 0) return 850;
        if (lbl.indexOf(q) >= 0) return 700;
        if (b.key === root._normalizeKeyToken(q)) return 620;
        if (comboLow.indexOf(q) >= 0) return 520;
        if (extraLow.indexOf(q) >= 0) return 400;

        const tokens = q.split(/\s+/).filter(t => t.length > 0);
        if (tokens.length > 1) {
            const hay = lbl + " " + comboLow + " " + extraLow;
            for (let i = 0; i < tokens.length; i++) {
                const t = tokens[i];
                const nt = root._normalizeKeyToken(t);
                if (hay.indexOf(t) < 0 && hay.indexOf(nt) < 0) return 0;
            }
            return 350;
        }
        return 0;
    }

    readonly property var filteredSystemBinds: {
        const all = Array.isArray(HyprSettings.systemKeybinds) ? HyprSettings.systemKeybinds : [];
        const q = root.filterText.trim();
        const kf = root.keyFilterCombo.trim();
        const cat = root.selectedCategory;
        const scored = [];
        for (let i = 0; i < all.length; i++) {
            const it = all[i];
            if (!it) continue;
            if (cat !== "All" && String(it.category || "") !== cat) continue;
            const comboStr = String(it.combo || "");
            if (kf.length > 0 && !root.comboMatchesKeyFilter(comboStr, kf)) continue;
            const sc = q.length > 0
                ? root.scoreBindQuery(it.label, comboStr, String(it.cmd || "") + " " + String(it.category || "") + " " + String(it.id || ""), q)
                : 1;
            if (sc <= 0) continue;
            scored.push({ item: it, score: sc, idx: i });
        }
        if (q.length > 0) {
            scored.sort((a, b) => (b.score - a.score) || (a.idx - b.idx));
        }
        return scored.map(e => e.item);
    }

    readonly property var filteredCustomBinds: {
        const all = Array.isArray(Config.customKeybinds) ? Config.customKeybinds : [];
        const q = root.filterText.trim();
        const kf = root.keyFilterCombo.trim();
        const scored = [];
        for (let i = 0; i < all.length; i++) {
            const kb = all[i];
            if (!kb) continue;
            const comboStr = (kb.mods ? (kb.mods + " + ") : "") + String(kb.key || "");
            if (kf.length > 0 && !root.comboMatchesKeyFilter(comboStr, kf)) continue;
            const sc = q.length > 0
                ? root.scoreBindQuery(kb.label, comboStr, String(kb.actionType || "") + " " + String(kb.actionValue || ""), q)
                : 1;
            if (sc <= 0) continue;
            scored.push({ item: kb, score: sc, idx: i });
        }
        if (q.length > 0) {
            scored.sort((a, b) => (b.score - a.score) || (a.idx - b.idx));
        }
        return scored.map(e => e.item);
    }

    readonly property int overrideCount: {
        const map = Config.keybindOverrides;
        return (map && typeof map === "object") ? Object.keys(map).length : 0;
    }

    function hasOverride(id) {
        const map = Config.keybindOverrides;
        return !!(map && typeof map === "object" && Object.prototype.hasOwnProperty.call(map, id));
    }

    function openSystemEditDialog(bindObj) {
        if (!bindObj) return;
        root.editingBind = bindObj;
        root.editDialogMode = "system";
        root.editDialogOpen = true;
    }

    function openSearchKeyDialog() {
        root.editingBind = null;
        root.editDialogMode = "search";
        root.editDialogOpen = true;
    }

    function openCustomKeyCaptureDialog() {
        root.editingBind = null;
        root.editDialogMode = "custom_keys";
        root.editDialogOpen = true;
    }

    function selectActionType(t) {
        root.actionType = t;
        const list = root.actionPresets[t];
        if (list && list.length > 0) root.actionValue = list[0].v;
        else root.actionValue = "";
    }

    function _splitComboToModsKey(comboStr) {
        const parts = String(comboStr || "").split("+").map(s => s.trim()).filter(s => s.length > 0);
        if (parts.length === 0) return { mods: "", key: "" };
        const key = parts[parts.length - 1];
        const mods = parts.slice(0, parts.length - 1).join(" + ");
        return { mods: mods, key: key };
    }

    function submitCustomShortcut() {
        const split = root._splitComboToModsKey(root.customCombo);
        const val = root.actionType === "exec" ? root.customCmd.trim() : root.actionValue;
        if (!split.key || !val) return;
        let lbl = root.customLabel.trim();
        if (!lbl) {
            if (root.actionType === "exec") lbl = val;
            else {
                const list = root.actionPresets[root.actionType] || [];
                for (let i = 0; i < list.length; i++) {
                    if (list[i].v === val) { lbl = list[i].l; break; }
                }
                if (!lbl) lbl = val;
            }
        }
        HyprSettings.addKeybind({
            label: lbl,
            mods: split.mods,
            key: split.key,
            actionType: root.actionType,
            actionValue: val
        });
        root.customLabel = "";
        root.customCombo = "";
        root.customCmd = "";
        root.customDialogOpen = false;
    }

    spacing: 20

    // =========================================================================
    // GROUP 1: KEY REMAPPING (XKB)
    // =========================================================================
    ColumnLayout {
        objectName: "setting-item:kb_options"
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 4
            text: "KEY REMAPPING (XKB)"
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
            font.letterSpacing: 1.0
        }

        BaseCard {
            variant: "outlined"
            padding: 14
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: "Modifier & Key Remapping"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "Remap Caps Lock or configure layout switch chords via XKB options"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        elide: Text.ElideRight
                    }
                }

                BaseDropdown {
                    Layout.preferredWidth: Math.round(216 * Config.fontScale)
                    controlHeight: 34
                    icon: "keyboard"
                    options: root.xkbPresets
                    currentValue: root.xkbDropdownVal
                    accessibleName: "XKB key remapping preset"
                    onSelected: (v) => {
                        const s = String(v || "");
                        if (s === "__custom__") {
                            xkbCustomField.forceInputFocus();
                            return;
                        }
                        HyprSettings.setHypr("input.kb_options", s, "Key Remapping (XKB)");
                    }
                }
            }

            RowLayout {
                visible: root.xkbDropdownVal === "__custom__"
                Layout.fillWidth: true
                spacing: 8

                BaseTextField {
                    id: xkbCustomField
                    Layout.fillWidth: true
                    fieldHeight: 32
                    text: HyprSettings.kbOptions
                    placeholder: "e.g. caps:escape,grp:alt_shift_toggle"
                    onAccepted: HyprSettings.setHypr("input.kb_options", text.trim(), "Key Remapping (XKB)")
                }

                BaseButton {
                    variant: "tonal"
                    size: "xs"
                    label: "Apply"
                    onClicked: HyprSettings.setHypr("input.kb_options", xkbCustomField.text.trim(), "Key Remapping (XKB)")
                }
            }
        }
    }

    // =========================================================================
    // GROUP 2: ALL HYPRLAND SYSTEM & SHELL SHORTCUTS (EDITABLE ON PRESS VIA DIALOG)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.leftMargin: 4
                text: "SYSTEM & SHELL SHORTCUTS"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
                font.letterSpacing: 1.0
            }

            Text {
                text: "(" + root.filteredSystemBinds.length + ")"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
            }

            Item { Layout.fillWidth: true }

            BaseButton {
                visible: root.overrideCount > 0
                variant: "outlined"
                size: "xs"
                icon: "rotate-ccw"
                label: "Reset All (" + root.overrideCount + ")"
                onClicked: HyprSettings.resetAllSystemKeybinds()
            }
        }

        // Filter & Category row
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            BaseSearchBar {
                Layout.fillWidth: true
                barHeight: 34
                placeholder: "Search shortcuts, keys (e.g. Win+M), or commands…"
                onEdited: (txt) => root.filterText = txt
            }

            BaseButton {
                variant: root.keyFilterCombo.length > 0 ? "filled" : "tonal"
                size: "sm"
                icon: "keyboard"
                label: "Press Key"
                onClicked: root.openSearchKeyDialog()
            }

            BaseDropdown {
                Layout.preferredWidth: Math.round(176 * Config.fontScale)
                controlHeight: 34
                icon: "sliders-horizontal"
                options: root.categoryOptions
                currentValue: root.selectedCategory
                accessibleName: "Filter shortcuts by category"
                onSelected: (v) => root.selectedCategory = String(v || "All")
            }
        }

        // Active key-press filter pill
        RowLayout {
            visible: root.keyFilterCombo.length > 0
            Layout.fillWidth: true
            spacing: 8

            BaseChip {
                variant: "input"
                selected: true
                closable: true
                icon: "keyboard"
                label: "Key: " + root.keyFilterCombo
                onClicked: root.openSearchKeyDialog()
                onCloseClicked: root.keyFilterCombo = ""
            }

            Text {
                text: "Showing binds matching pressed key"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
            }

            Item { Layout.fillWidth: true }
        }

        ColumnLayout {
            visible: root.filteredSystemBinds.length > 0
            Layout.fillWidth: true
            spacing: Theme.appListGap

            Repeater {
                model: root.filteredSystemBinds
                delegate: BaseListItem {
                    id: bindRow
                    required property var modelData
                    required property int index
                    readonly property int totalCount: root.filteredSystemBinds.length
                    readonly property bool isModified: root.hasOverride(String(modelData.id || ""))
                    readonly property bool enabledFlag: modelData && modelData.enabled !== false
                    readonly property string comboText: String(modelData.combo || "").trim()

                    position: bindRow.totalCount <= 1 ? "single"
                        : (bindRow.index === 0 ? "first"
                        : (bindRow.index === bindRow.totalCount - 1 ? "last" : "middle"))
                    showDivider: bindRow.index < bindRow.totalCount - 1
                    interactive: true
                    opacity: bindRow.enabledFlag ? 1.0 : 0.52
                    padY: 9
                    headline: String(bindRow.modelData.label || bindRow.modelData.id || "Shortcut")
                        + (bindRow.isModified ? " •" : "")
                    supportingText: {
                        const cat = String(bindRow.modelData.category || "");
                        const cmd = String(bindRow.modelData.cmd || "");
                        if (cmd.length > 0) return cat + " · " + cmd;
                        return cat;
                    }
                    onClicked: root.openSystemEditDialog(bindRow.modelData)

                    // Plain clean text shortcut (no boxy pill)
                    Text {
                        text: bindRow.comboText.length > 0 ? bindRow.comboText : "Disabled"
                        color: bindRow.comboText.length === 0
                            ? Theme.fg3
                            : (bindRow.isModified ? Theme.primary : Theme.fg2)
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.sf(11)
                        font.weight: bindRow.isModified ? Font.DemiBold : Font.Medium
                    }

                    BaseSwitch {
                        checked: bindRow.enabledFlag
                        onToggled: HyprSettings.setSystemKeybindOverride(bindRow.modelData.id, { enabled: !bindRow.enabledFlag })
                    }
                }
            }
        }

        BaseCard {
            visible: root.filteredSystemBinds.length === 0
            variant: "outlined"
            padding: 18
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: (Array.isArray(HyprSettings.systemKeybinds) && HyprSettings.systemKeybinds.length > 0)
                    ? "No shortcuts match your filter"
                    : "Reload Hyprland to populate the shortcut catalog"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }
    }

    // =========================================================================
    // GROUP 3: CUSTOM SHORTCUTS (Added via Dialog)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.leftMargin: 4
                text: "CUSTOM SHORTCUTS"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
                font.letterSpacing: 1.0
            }

            Item { Layout.fillWidth: true }

            BaseButton {
                variant: "tonal"
                size: "xs"
                icon: "plus"
                label: "New Custom Shortcut"
                onClicked: {
                    root.customLabel = "";
                    root.customCombo = "";
                    root.customCmd = "";
                    root.customDialogOpen = true;
                }
            }
        }

        ColumnLayout {
            readonly property var kbList: root.filteredCustomBinds
            visible: kbList.length > 0
            Layout.fillWidth: true
            spacing: Theme.appListGap

            Repeater {
                model: root.filteredCustomBinds
                delegate: BaseListItem {
                    id: kbRow
                    required property var modelData
                    required property int index
                    readonly property bool enabledFlag: modelData && modelData.enabled !== false
                    readonly property int totalCount: root.filteredCustomBinds.length

                    position: totalCount <= 1 ? "single"
                        : (index === 0 ? "first" : (index === totalCount - 1 ? "last" : "middle"))
                    showDivider: index < totalCount - 1
                    opacity: enabledFlag ? 1.0 : 0.55
                    headline: String(kbRow.modelData.label || "Shortcut")
                    supportingText: String(kbRow.modelData.actionType || "") + " · " + String(kbRow.modelData.actionValue || "")

                    Text {
                        text: (kbRow.modelData.mods ? (kbRow.modelData.mods + " + ") : "") + String(kbRow.modelData.key || "")
                        color: Theme.primary
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.sf(11)
                        font.weight: Font.Medium
                    }

                    BaseSwitch {
                        checked: kbRow.enabledFlag
                        onToggled: HyprSettings.toggleKeybind(kbRow.modelData.id)
                    }

                    BaseIconButton {
                        icon: "trash-2"
                        variant: "standard"
                        danger: true
                        buttonSize: 28
                        iconSize: Theme.sf(14)
                        accessibleName: "Delete custom shortcut"
                        onClicked: HyprSettings.removeKeybind(kbRow.modelData.id)
                    }
                }
            }
        }

        BaseCard {
            visible: !(Array.isArray(Config.customKeybinds) && Config.customKeybinds.length > 0)
            variant: "outlined"
            padding: 16
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "No custom shortcuts added yet"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }
    }

    // =========================================================================
    // DIALOG 1: LIVE VISUAL KEYBOARD SHORTCUT CAPTURE & EDITOR
    // =========================================================================
    ShortcutCaptureDialog {
        id: shortcutDialog
        open: root.editDialogOpen
        searchOnly: root.editDialogMode === "search"
        title: root.editDialogMode === "search"
            ? "Filter by Shortcut"
            : (root.editDialogMode === "custom_keys"
                ? "Record Custom Shortcut"
                : ("Edit Shortcut · " + String((root.editingBind && root.editingBind.label) || "")))
        subtitle: root.editDialogMode === "search"
            ? "Press any key combination to find matching bindings"
            : (root.editDialogMode === "custom_keys"
                ? "Press the key combination you want to assign"
                : String((root.editingBind && root.editingBind.category) || "Press your new key combination"))
        initialCombo: root.editDialogMode === "search"
            ? root.keyFilterCombo
            : (root.editDialogMode === "custom_keys"
                ? root.customCombo
                : String((root.editingBind && root.editingBind.combo) || ""))
        showCommandField: root.editDialogMode === "system" && !!(root.editingBind && root.editingBind.editableCmd)
        initialCommand: (root.editingBind && root.editingBind.cmd) ? String(root.editingBind.cmd) : ""
        canReset: root.editDialogMode === "system" && !!(root.editingBind && root.hasOverride(String(root.editingBind.id || "")))

        onSaved: (combo, command) => {
            if (root.editDialogMode === "search") {
                root.selectedCategory = "All";
                root.keyFilterCombo = combo;
            } else if (root.editDialogMode === "custom_keys") {
                root.customCombo = combo;
            } else if (root.editingBind) {
                const patch = {};
                if (combo.length > 0 && combo !== String(root.editingBind.combo || "")) {
                    patch.combo = combo;
                }
                if (root.editingBind.editableCmd && command.length > 0 && command !== String(root.editingBind.cmd || "")) {
                    patch.cmd = command;
                }
                if (Object.keys(patch).length > 0) {
                    HyprSettings.setSystemKeybindOverride(root.editingBind.id, patch);
                    Notify.status("Saved shortcut: " + (patch.combo || root.editingBind.label));
                }
            }
            root.editDialogOpen = false;
        }
        onCleared: {
            if (root.editDialogMode === "search") {
                root.keyFilterCombo = "";
            }
        }
        onResetRequested: {
            if (root.editingBind) {
                HyprSettings.resetSystemKeybind(root.editingBind.id);
                Notify.status("Restored default shortcut");
            }
            root.editDialogOpen = false;
        }
        onCancelled: root.editDialogOpen = false
    }

    // =========================================================================
    // DIALOG 2: ADD CUSTOM SHORTCUT
    // =========================================================================
    BaseDialog {
        open: root.customDialogOpen
        icon: "plus"
        title: "New Custom Shortcut"
        supportingText: "Assign a key chord to a shell action or custom command."
        confirmLabel: "Save"
        cancelLabel: "Cancel"
        dialogWidth: 480
        confirmEnabled: root.customCombo.length > 0 && (root.actionType !== "exec" || root.customCmd.trim().length > 0)
        onAccepted: root.submitCustomShortcut()
        onRejected: root.customDialogOpen = false

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 12

            BaseTextField {
                Layout.fillWidth: true
                fieldHeight: 36
                leadingIcon: "pencil"
                placeholder: "Shortcut name (optional)…"
                text: root.customLabel
                onEdited: (v) => root.customLabel = v
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: root.customCombo.length > 0 ? root.customCombo : "No shortcut recorded"
                    color: root.customCombo.length > 0 ? Theme.primary : Theme.fg3
                    font.family: root.customCombo.length > 0 ? Theme.monoFontFamily : Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: root.customCombo.length > 0
                }

                BaseButton {
                    variant: "tonal"
                    size: "sm"
                    icon: "keyboard"
                    label: root.customCombo.length > 0 ? "Change Keys" : "Record Keys"
                    onClicked: root.openCustomKeyCaptureDialog()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                BaseDropdown {
                    fillWidth: true
                    controlHeight: 34
                    icon: "layers"
                    options: root.actionTypes
                    currentValue: root.actionType
                    accessibleName: "Shortcut action category"
                    onSelected: (v) => root.selectActionType(String(v))
                }

                BaseDropdown {
                    visible: root.actionType !== "exec"
                    fillWidth: true
                    controlHeight: 34
                    icon: "zap"
                    options: root.actionPresets[root.actionType] || []
                    currentValue: root.actionValue
                    accessibleName: "Shortcut preset action"
                    onSelected: (v) => root.actionValue = String(v)
                }
            }

            BaseTextField {
                visible: root.actionType === "exec"
                Layout.fillWidth: true
                fieldHeight: 36
                leadingIcon: "terminal"
                placeholder: "Command to run (e.g. ghostty, firefox, nautilus)…"
                text: root.customCmd
                onEdited: (v) => root.customCmd = v
                onAccepted: if (root.customCombo.length > 0 && root.customCmd.trim().length > 0) root.submitCustomShortcut()
            }
        }
    }
}
