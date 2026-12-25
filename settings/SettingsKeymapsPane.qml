import QtQuick
import QtQuick.Layouts
import "../popups"
import ".."

// Material 3 Expressive Keyboard Shortcuts & XKB Key Remapping editor.
// - Section 1: XKB Key Remapping (moved here from Keyboard)
// - Section 2: All Hyprland conf/keymaps.lua shortcuts — live key-capture rebinding,
//              editable commands for exec binds, enable/disable toggle, and per-bind reset
// - Section 3: Custom user shortcuts with M3Dropdown pickers and live key capture
ColumnLayout {
    id: root

    property bool recording: false
    property string recordingTargetId: "" // "" = new custom shortcut, else system keybind id
    property string recordedMods: "SUPER"
    property string recordedKey: ""
    property string actionType: "shell"
    property string actionValue: "overview"
    property string filterText: ""
    property string selectedCategory: "All"
    property string editingCmdId: ""
    property bool customAddOpen: false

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

    readonly property var filteredSystemBinds: {
        const all = Array.isArray(HyprSettings.systemKeybinds) ? HyprSettings.systemKeybinds : [];
        const q = root.filterText.trim().toLowerCase();
        const cat = root.selectedCategory;
        const out = [];
        for (let i = 0; i < all.length; i++) {
            const it = all[i];
            if (!it) continue;
            if (cat !== "All" && String(it.category || "") !== cat) continue;
            if (q.length > 0) {
                const hay = (String(it.label || "") + " " + String(it.combo || "") + " "
                    + String(it.cmd || "") + " " + String(it.category || "") + " " + String(it.id || "")).toLowerCase();
                if (hay.indexOf(q) < 0) continue;
            }
            out.push(it);
        }
        return out;
    }

    readonly property int overrideCount: {
        const map = Config.keybindOverrides;
        return (map && typeof map === "object") ? Object.keys(map).length : 0;
    }

    function hasOverride(id) {
        const map = Config.keybindOverrides;
        return !!(map && typeof map === "object" && Object.prototype.hasOwnProperty.call(map, id));
    }

    function qtKeyToHyprKey(ev) {
        const k = ev.key;
        if (k === Qt.Key_Return || k === Qt.Key_Enter) return "RETURN";
        if (k === Qt.Key_Space) return "space";
        if (k === Qt.Key_Tab || k === Qt.Key_Backtab) return "Tab";
        if (k === Qt.Key_Backspace) return "BackSpace";
        if (k === Qt.Key_Delete) return "Delete";
        if (k === Qt.Key_Print) return "Print";
        if (k === Qt.Key_Up) return "up";
        if (k === Qt.Key_Down) return "down";
        if (k === Qt.Key_Left) return "left";
        if (k === Qt.Key_Right) return "right";
        if (k === Qt.Key_QuoteLeft || k === Qt.Key_AsciiTilde) return "grave";
        if (k === Qt.Key_Slash || k === Qt.Key_Question) return "slash";
        if (k === Qt.Key_Backslash || k === Qt.Key_Bar) return "backslash";
        if (k === Qt.Key_Period || k === Qt.Key_Greater) return "period";
        if (k === Qt.Key_Comma || k === Qt.Key_Less) return "comma";
        if (k === Qt.Key_Semicolon || k === Qt.Key_Colon) return "semicolon";
        if (k === Qt.Key_Apostrophe || k === Qt.Key_QuoteDbl) return "apostrophe";
        if (k === Qt.Key_Minus || k === Qt.Key_Underscore) return "minus";
        if (k === Qt.Key_Equal || k === Qt.Key_Plus) return "equal";
        if (k === Qt.Key_BracketLeft || k === Qt.Key_BraceLeft) return "bracketleft";
        if (k === Qt.Key_BracketRight || k === Qt.Key_BraceRight) return "bracketright";
        if (k === Qt.Key_Home) return "Home";
        if (k === Qt.Key_End) return "End";
        if (k === Qt.Key_PageUp) return "Page_Up";
        if (k === Qt.Key_PageDown) return "Page_Down";
        if (k === Qt.Key_VolumeMute) return "XF86AudioMute";
        if (k === Qt.Key_VolumeDown) return "XF86AudioLowerVolume";
        if (k === Qt.Key_VolumeUp) return "XF86AudioRaiseVolume";
        if (k === Qt.Key_MediaPlay) return "XF86AudioPlay";
        if (k === Qt.Key_MediaPause) return "XF86AudioPause";
        if (k === Qt.Key_MediaNext) return "XF86AudioNext";
        if (k === Qt.Key_MediaPrevious) return "XF86AudioPrev";
        if (k >= Qt.Key_F1 && k <= Qt.Key_F24) return "F" + (k - Qt.Key_F1 + 1);
        if (k >= Qt.Key_0 && k <= Qt.Key_9) return String(k - Qt.Key_0);
        if (k >= Qt.Key_A && k <= Qt.Key_Z) return String.fromCharCode(k);
        return "";
    }

    function startRecordingFor(targetId) {
        root.recordingTargetId = String(targetId || "");
        root.recording = true;
        globalKeyCatcher.forceActiveFocus();
    }

    function cancelRecording() {
        root.recording = false;
        root.recordingTargetId = "";
    }

    function selectActionType(t) {
        root.actionType = t;
        const list = root.actionPresets[t];
        if (list && list.length > 0) root.actionValue = list[0].v;
        else root.actionValue = "";
    }

    function submitShortcut() {
        const key = root.recordedKey.trim();
        const val = root.actionType === "exec" ? cmdIn.text.trim() : root.actionValue;
        if (!key || !val) return;
        let lbl = labelIn.text.trim();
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
            mods: root.recordedMods,
            key: key,
            actionType: root.actionType,
            actionValue: val
        });
        root.recordedKey = "";
        labelIn.text = "";
        cmdIn.text = "";
        root.customAddOpen = false;
    }

    spacing: 20

    // Hidden key capture target used whenever recording a system or custom keybind
    Item {
        id: globalKeyCatcher
        width: 0; height: 0
        focus: root.recording
        Keys.onPressed: (ev) => {
            if (!root.recording) return;
            ev.accepted = true;
            if (ev.key === Qt.Key_Escape && ev.modifiers === Qt.NoModifier) {
                root.cancelRecording();
                return;
            }
            const k = root.qtKeyToHyprKey(ev);
            if (!k) return;
            const mods = [];
            if (ev.modifiers & Qt.MetaModifier) mods.push("SUPER");
            if (ev.modifiers & Qt.ControlModifier) mods.push("CTRL");
            if (ev.modifiers & Qt.AltModifier) mods.push("ALT");
            if (ev.modifiers & Qt.ShiftModifier) mods.push("SHIFT");
            const modStr = mods.join(" + ");
            const fullCombo = modStr.length > 0 ? (modStr + " + " + k) : k;

            if (root.recordingTargetId.length > 0) {
                const tid = root.recordingTargetId;
                root.cancelRecording();
                HyprSettings.setSystemKeybindOverride(tid, { combo: fullCombo });
                Notify.status("Updated shortcut: " + fullCombo);
            } else {
                root.recordedMods = modStr;
                root.recordedKey = k;
                root.cancelRecording();
            }
        }
    }

    // =========================================================================
    // GROUP 1: KEY REMAPPING (XKB) — moved here from Keyboard
    // =========================================================================
    ColumnLayout {
        objectName: "setting-item:kb_options"
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 4
            text: "Key Remapping (XKB)"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        M3Card {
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

                M3Dropdown {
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

                M3TextField {
                    id: xkbCustomField
                    Layout.fillWidth: true
                    fieldHeight: 32
                    text: HyprSettings.kbOptions
                    placeholder: "e.g. caps:escape,grp:alt_shift_toggle"
                    onAccepted: HyprSettings.setHypr("input.kb_options", text.trim(), "Key Remapping (XKB)")
                }

                M3Button {
                    variant: "tonal"
                    size: "xs"
                    label: "Apply"
                    onClicked: HyprSettings.setHypr("input.kb_options", xkbCustomField.text.trim(), "Key Remapping (XKB)")
                }
            }
        }
    }

    // =========================================================================
    // GROUP 2: ALL HYPRLAND SYSTEM & SHELL SHORTCUTS (EDITABLE)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.leftMargin: 4
                text: "System & Shell Shortcuts"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            Text {
                text: "(" + root.filteredSystemBinds.length + ")"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
            }

            Item { Layout.fillWidth: true }

            M3Button {
                visible: root.overrideCount > 0
                variant: "outlined"
                size: "xs"
                icon: "restart_alt"
                label: "Reset All (" + root.overrideCount + ")"
                onClicked: HyprSettings.resetAllSystemKeybinds()
            }
        }

        // Filter & Category row
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            M3SearchBar {
                Layout.fillWidth: true
                barHeight: 34
                placeholder: "Search shortcuts, keys, or commands…"
                onEdited: (txt) => root.filterText = txt
            }

            M3Dropdown {
                Layout.preferredWidth: Math.round(188 * Config.fontScale)
                controlHeight: 34
                icon: "tune"
                options: root.categoryOptions
                currentValue: root.selectedCategory
                accessibleName: "Filter shortcuts by category"
                onSelected: (v) => root.selectedCategory = String(v || "All")
            }
        }

        // Recording banner
        M3Card {
            visible: root.recording && root.recordingTargetId.length > 0
            variant: "filled"
            padding: 10
            color: Theme.primaryContainer
            border.width: 1
            border.color: Theme.primary

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                M3Icon { icon: "keyboard_alt"; size: Theme.sf(15); color: Theme.primary }
                Text {
                    Layout.fillWidth: true
                    text: "Press your new key combination now (Esc to cancel)…"
                    color: Theme.on_primary_container
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
                M3Button {
                    variant: "text"
                    size: "xs"
                    label: "Cancel"
                    onClicked: root.cancelRecording()
                }
            }
        }

        ColumnLayout {
            visible: root.filteredSystemBinds.length > 0
            Layout.fillWidth: true
            spacing: Theme.listGap

            Repeater {
                model: root.filteredSystemBinds
                delegate: ColumnLayout {
                    id: bindWrap
                    required property var modelData
                    required property int index
                    readonly property int totalCount: root.filteredSystemBinds.length
                    readonly property bool isRec: root.recording && root.recordingTargetId === String(modelData.id || "")
                    readonly property bool isModified: root.hasOverride(String(modelData.id || ""))
                    readonly property bool isEditingCmd: root.editingCmdId === String(modelData.id || "")
                    readonly property bool enabledFlag: modelData && modelData.enabled !== false

                    Layout.fillWidth: true
                    spacing: 0

                    M3ListItem {
                        position: bindWrap.totalCount <= 1 ? "single"
                            : (bindWrap.index === 0 ? "first"
                            : (bindWrap.index === bindWrap.totalCount - 1 ? "last" : "middle"))
                        showDivider: bindWrap.index < bindWrap.totalCount - 1
                        selected: bindWrap.isRec || bindWrap.isEditingCmd
                        opacity: bindWrap.enabledFlag ? 1.0 : 0.52
                        padY: 9
                        headline: String(bindWrap.modelData.label || bindWrap.modelData.id || "Shortcut")
                            + (bindWrap.isModified ? " •" : "")
                        supportingText: {
                            const cat = String(bindWrap.modelData.category || "");
                            const cmd = String(bindWrap.modelData.cmd || "");
                            if (cmd.length > 0) return cat + " · " + cmd;
                            return cat;
                        }

                        // Clickable live key-combo pill (click to rebind)
                        Rectangle {
                            implicitWidth: Math.max(82, comboPillLbl.implicitWidth + 18)
                            Layout.preferredHeight: 28
                            radius: Theme.controlRadius
                            color: bindWrap.isRec
                                ? Theme.primary
                                : (comboM.containsMouse ? Theme.primaryContainer : Theme.surfaceContainerHigh)
                            border.width: (bindWrap.isRec || comboM.containsMouse || bindWrap.isModified) ? 1 : (Theme.expressive ? 0 : 1)
                            border.color: (bindWrap.isRec || comboM.containsMouse || bindWrap.isModified) ? Theme.primary : Theme.outline_variant

                            Text {
                                id: comboPillLbl
                                anchors.centerIn: parent
                                text: bindWrap.isRec ? "Press keys…" : String(bindWrap.modelData.combo || "Unbound")
                                color: bindWrap.isRec
                                    ? Theme.on_primary
                                    : (comboM.containsMouse || bindWrap.isModified ? Theme.primary : Theme.foreground)
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                                font.bold: true
                            }

                            MouseArea {
                                id: comboM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (bindWrap.isRec) root.cancelRecording();
                                    else root.startRecordingFor(bindWrap.modelData.id);
                                }
                            }
                        }

                        // Edit command button (for exec_cmd binds)
                        M3IconButton {
                            visible: !!bindWrap.modelData.editableCmd
                            icon: "terminal"
                            variant: bindWrap.isEditingCmd ? "filled" : "standard"
                            buttonSize: 28
                            iconSize: Theme.sf(14)
                            accessibleName: "Edit command for " + String(bindWrap.modelData.label || "")
                            onClicked: {
                                const id = String(bindWrap.modelData.id || "");
                                root.editingCmdId = (root.editingCmdId === id) ? "" : id;
                            }
                        }

                        // Reset single bind override
                        M3IconButton {
                            visible: bindWrap.isModified
                            icon: "restart_alt"
                            variant: "standard"
                            buttonSize: 28
                            iconSize: Theme.sf(14)
                            accessibleName: "Reset shortcut to default"
                            onClicked: HyprSettings.resetSystemKeybind(bindWrap.modelData.id)
                        }

                        ToggleSwitch {
                            checked: bindWrap.enabledFlag
                            onToggled: HyprSettings.setSystemKeybindOverride(bindWrap.modelData.id, { enabled: !bindWrap.enabledFlag })
                        }
                    }

                    // Inline command editor drawer (expands when terminal icon clicked)
                    Rectangle {
                        visible: bindWrap.isEditingCmd
                        Layout.fillWidth: true
                        implicitHeight: cmdEditRow.implicitHeight + 16
                        color: Theme.surfaceContainerLow
                        border.width: 1
                        border.color: Theme.outline_variant

                        RowLayout {
                            id: cmdEditRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 16
                            anchors.rightMargin: 14
                            spacing: 8

                            M3TextField {
                                id: inlineCmdField
                                Layout.fillWidth: true
                                fieldHeight: 32
                                leadingIcon: "terminal"
                                text: String(bindWrap.modelData.cmd || "")
                                placeholder: "Shell command to run…"
                                onAccepted: {
                                    const v = text.trim();
                                    if (v.length > 0) {
                                        HyprSettings.setSystemKeybindOverride(bindWrap.modelData.id, { cmd: v });
                                        root.editingCmdId = "";
                                        Notify.status("Updated command for " + String(bindWrap.modelData.label || ""));
                                    }
                                }
                            }

                            M3Button {
                                variant: "filled"
                                size: "xs"
                                icon: "save"
                                label: "Save"
                                onClicked: {
                                    const v = inlineCmdField.text.trim();
                                    if (v.length > 0) {
                                        HyprSettings.setSystemKeybindOverride(bindWrap.modelData.id, { cmd: v });
                                        root.editingCmdId = "";
                                        Notify.status("Updated command for " + String(bindWrap.modelData.label || ""));
                                    }
                                }
                            }

                            M3IconButton {
                                icon: "close"
                                variant: "standard"
                                buttonSize: 28
                                iconSize: Theme.sf(14)
                                accessibleName: "Close command editor"
                                onClicked: root.editingCmdId = ""
                            }
                        }
                    }
                }
            }
        }

        M3Card {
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
    // GROUP 3: CUSTOM SHORTCUTS (M3 Card + Dropdowns + Segmented List)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.leftMargin: 4
                text: "Custom Shortcuts"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            Item { Layout.fillWidth: true }

            M3Button {
                variant: root.customAddOpen ? "outlined" : "tonal"
                size: "xs"
                icon: root.customAddOpen ? "close" : "add"
                label: root.customAddOpen ? "Close" : "New Custom Shortcut"
                onClicked: root.customAddOpen = !root.customAddOpen
            }
        }

        // Collapsible Add Custom Shortcut M3Card
        M3Card {
            visible: root.customAddOpen
            variant: "outlined"
            padding: 16
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                M3TextField {
                    id: labelIn
                    Layout.fillWidth: true
                    fieldHeight: 36
                    leadingIcon: "edit"
                    placeholder: "Shortcut name (optional)…"
                }

                M3Button {
                    variant: (root.recording && root.recordingTargetId === "") ? "filled" : "outlined"
                    size: "sm"
                    icon: "keyboard_alt"
                    label: (root.recording && root.recordingTargetId === "")
                        ? "Press keys…"
                        : (root.recordedKey.length > 0
                            ? ((root.recordedMods ? (root.recordedMods + " + ") : "") + root.recordedKey)
                            : "Record Keys")
                    onClicked: {
                        if (root.recording && root.recordingTargetId === "") root.cancelRecording();
                        else root.startRecordingFor("");
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                M3Dropdown {
                    fillWidth: true
                    controlHeight: 34
                    icon: "layers"
                    options: root.actionTypes
                    currentValue: root.actionType
                    accessibleName: "Shortcut action category"
                    onSelected: (v) => root.selectActionType(String(v))
                }

                M3Dropdown {
                    visible: root.actionType !== "exec"
                    fillWidth: true
                    controlHeight: 34
                    icon: "bolt"
                    options: root.actionPresets[root.actionType] || []
                    currentValue: root.actionValue
                    accessibleName: "Shortcut preset action"
                    onSelected: (v) => root.actionValue = String(v)
                }
            }

            M3TextField {
                id: cmdIn
                visible: root.actionType === "exec"
                Layout.fillWidth: true
                fieldHeight: 36
                leadingIcon: "terminal"
                placeholder: "Command to run (e.g. ghostty, firefox, nautilus)…"
                onAccepted: root.submitShortcut()
            }

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "Supports Super, Ctrl, Alt, Shift + any key."
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                }
                Item { Layout.fillWidth: true }
                M3Button {
                    variant: "filled"
                    size: "sm"
                    icon: "add"
                    label: "Add Shortcut"
                    enabled: root.recordedKey.length > 0
                        && (root.actionType !== "exec" || cmdIn.text.trim().length > 0)
                    onClicked: root.submitShortcut()
                }
            }
        }

        // Custom shortcuts list
        ColumnLayout {
            readonly property var kbList: Array.isArray(Config.customKeybinds) ? Config.customKeybinds : []
            visible: kbList.length > 0
            Layout.fillWidth: true
            spacing: Theme.listGap

            Repeater {
                model: Array.isArray(Config.customKeybinds) ? Config.customKeybinds : []
                delegate: M3ListItem {
                    id: kbRow
                    required property var modelData
                    required property int index
                    readonly property bool enabledFlag: modelData && modelData.enabled !== false
                    readonly property int totalCount: Array.isArray(Config.customKeybinds) ? Config.customKeybinds.length : 0

                    position: totalCount <= 1 ? "single"
                        : (index === 0 ? "first" : (index === totalCount - 1 ? "last" : "middle"))
                    showDivider: index < totalCount - 1
                    opacity: enabledFlag ? 1.0 : 0.55
                    headline: String(kbRow.modelData.label || "Shortcut")
                    supportingText: String(kbRow.modelData.actionType || "") + " · " + String(kbRow.modelData.actionValue || "")

                    Rectangle {
                        implicitWidth: comboLbl.implicitWidth + 14
                        Layout.preferredHeight: 26
                        radius: Theme.controlRadius
                        color: Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: Theme.outline_variant
                        Text {
                            id: comboLbl
                            anchors.centerIn: parent
                            text: (kbRow.modelData.mods ? (kbRow.modelData.mods + " + ") : "") + String(kbRow.modelData.key || "")
                            color: Theme.primary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                            font.bold: true
                        }
                    }

                    ToggleSwitch {
                        checked: kbRow.enabledFlag
                        onToggled: HyprSettings.toggleKeybind(kbRow.modelData.id)
                    }

                    M3IconButton {
                        icon: "delete"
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

        M3Card {
            visible: !(Array.isArray(Config.customKeybinds) && Config.customKeybinds.length > 0) && !root.customAddOpen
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
}
