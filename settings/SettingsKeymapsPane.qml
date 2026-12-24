import QtQuick
import QtQuick.Layouts
import "../popups"
import ".."

// GNOME Settings-inspired Keyboard Shortcuts / Keymaps editor with live key capture
// and multi-function action categories (App/Command, Shell, Window, Workspace, Layout, Media).
ColumnLayout {
    id: root

    property bool recording: false
    property string recordedMods: "SUPER"
    property string recordedKey: ""
    property string actionType: "shell"
    property string actionValue: "overview"
    property string filterText: ""

    readonly property var actionTypes: [
        { id: "shell",     label: "Shell" },
        { id: "window",    label: "Window" },
        { id: "workspace", label: "Workspace" },
        { id: "layout",    label: "Layout" },
        { id: "media",     label: "Media" },
        { id: "exec",      label: "Command" }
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

    function qtKeyToHyprKey(ev) {
        const k = ev.key;
        if (k === Qt.Key_Return || k === Qt.Key_Enter) return "RETURN";
        if (k === Qt.Key_Space) return "SPACE";
        if (k === Qt.Key_Tab) return "TAB";
        if (k === Qt.Key_Backspace) return "BACKSPACE";
        if (k === Qt.Key_Delete) return "DELETE";
        if (k === Qt.Key_Up) return "UP";
        if (k === Qt.Key_Down) return "DOWN";
        if (k === Qt.Key_Left) return "LEFT";
        if (k === Qt.Key_Right) return "RIGHT";
        if (k === Qt.Key_QuoteLeft || k === Qt.Key_AsciiTilde) return "grave";
        if (k === Qt.Key_Slash) return "slash";
        if (k === Qt.Key_Backslash) return "backslash";
        if (k === Qt.Key_Period) return "period";
        if (k === Qt.Key_Comma) return "comma";
        if (k === Qt.Key_Minus) return "minus";
        if (k === Qt.Key_Equal) return "equal";
        if (k >= Qt.Key_F1 && k <= Qt.Key_F12) return "F" + (k - Qt.Key_F1 + 1);
        if (k >= Qt.Key_0 && k <= Qt.Key_9) return String(k - Qt.Key_0);
        if (k >= Qt.Key_A && k <= Qt.Key_Z) return String.fromCharCode(k);
        return "";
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
    }

    spacing: 18

    // ---- GROUP 1: ADD / RECORD SHORTCUT ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: "Add Keyboard Shortcut"
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: addKbCol.implicitHeight + 28
            radius: Theme.cardRadius
            color: Theme.surface
            border.width: 1
            border.color: Theme.outline_variant

            ColumnLayout {
                id: addKbCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 12

                // Name + Key Recorder
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: Theme.controlRadius
                        color: Theme.background
                        border.width: 1
                        border.color: labelIn.activeFocus ? Theme.primary : Theme.outline_variant

                        TextInput {
                            id: labelIn
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall

                            Text {
                                visible: !labelIn.text
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Shortcut name (optional)…"
                                color: Theme.outline
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                            }
                        }
                    }

                    // Live Key Recorder button
                    Rectangle {
                        id: recBox
                        Layout.preferredWidth: 196
                        Layout.preferredHeight: 34
                        radius: Theme.controlRadius
                        color: root.recording ? Theme.primaryContainer : Theme.background
                        border.width: root.recording ? 2 : 1
                        border.color: root.recording ? Theme.primary : Theme.outline_variant
                        focus: root.recording

                        Keys.onPressed: (ev) => {
                            if (!root.recording) return;
                            ev.accepted = true;
                            if (ev.key === Qt.Key_Escape) {
                                root.recording = false;
                                return;
                            }
                            const k = root.qtKeyToHyprKey(ev);
                            if (!k) return;
                            const mods = [];
                            if (ev.modifiers & Qt.MetaModifier) mods.push("SUPER");
                            if (ev.modifiers & Qt.ControlModifier) mods.push("CTRL");
                            if (ev.modifiers & Qt.AltModifier) mods.push("ALT");
                            if (ev.modifiers & Qt.ShiftModifier) mods.push("SHIFT");
                            root.recordedMods = mods.length > 0 ? mods.join(" + ") : "SUPER";
                            root.recordedKey = k;
                            root.recording = false;
                        }

                        Text {
                            anchors.centerIn: parent
                            text: root.recording
                                ? "Press key combo…"
                                : (root.recordedKey.length > 0
                                    ? ((root.recordedMods ? (root.recordedMods + " + ") : "") + root.recordedKey)
                                    : "Click to record keys")
                            color: root.recording ? Theme.primary : (root.recordedKey.length > 0 ? Theme.foreground : Theme.outline)
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: root.recording || root.recordedKey.length > 0
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.recording = true;
                                recBox.forceActiveFocus();
                            }
                        }
                    }
                }

                // Action Category Selector
                Flow {
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: root.actionTypes
                        delegate: Rectangle {
                            id: atBtn
                            required property var modelData
                            readonly property bool active: root.actionType === modelData.id
                            width: atLbl.implicitWidth + 16
                            height: 26
                            radius: Theme.controlRadius
                            color: atBtn.active ? Theme.primary : (atM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow)
                            border.width: 1
                            border.color: atBtn.active ? Theme.primary : Theme.outline_variant

                            Text {
                                id: atLbl
                                anchors.centerIn: parent
                                text: atBtn.modelData.label
                                color: atBtn.active ? Theme.on_primary : Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                font.bold: atBtn.active
                            }

                            MouseArea {
                                id: atM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.selectActionType(atBtn.modelData.id)
                            }
                        }
                    }
                }

                // Preset Action Chips (for non-exec types)
                Flow {
                    visible: root.actionType !== "exec"
                    Layout.fillWidth: true
                    spacing: 5

                    Repeater {
                        model: root.actionPresets[root.actionType] || []
                        delegate: Rectangle {
                            id: apBtn
                            required property var modelData
                            readonly property bool active: root.actionValue === modelData.v
                            width: apLbl.implicitWidth + 14
                            height: 24
                            radius: Theme.controlRadius
                            color: apBtn.active ? Theme.primaryContainer : (apM.containsMouse ? Theme.surfaceContainerHigh : Theme.background)
                            border.width: 1
                            border.color: apBtn.active ? Theme.primary : Theme.outline_variant

                            Text {
                                id: apLbl
                                anchors.centerIn: parent
                                text: apBtn.modelData.l
                                color: apBtn.active ? Theme.primary : Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                font.bold: apBtn.active
                            }

                            MouseArea {
                                id: apM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.actionValue = apBtn.modelData.v
                            }
                        }
                    }
                }

                // Custom Command Input (for exec type)
                Rectangle {
                    visible: root.actionType === "exec"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: Theme.controlRadius
                    color: Theme.background
                    border.width: 1
                    border.color: cmdIn.activeFocus ? Theme.primary : Theme.outline_variant

                    TextInput {
                        id: cmdIn
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        onAccepted: root.submitShortcut()

                        Text {
                            visible: !cmdIn.text
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Command to run (e.g. ghostty, firefox, nautilus)…"
                            color: Theme.outline
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }
                    }
                }

                // Submit button row
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "Tip: Use Super, Ctrl, Alt, or Shift + any key."
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        implicitWidth: addKbLbl.implicitWidth + 22
                        Layout.preferredHeight: 30
                        radius: Theme.controlRadius
                        opacity: root.recordedKey.length > 0 ? 1.0 : 0.45
                        color: addKbM.containsMouse ? Theme.primary : Theme.primaryContainer
                        border.width: 1
                        border.color: Theme.primary

                        Text {
                            id: addKbLbl
                            anchors.centerIn: parent
                            text: "Add Shortcut"
                            color: addKbM.containsMouse ? Theme.on_primary : Theme.primary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                        }

                        MouseArea {
                            id: addKbM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: root.recordedKey.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.submitShortcut()
                        }
                    }
                }
            }
        }
    }

    // ---- GROUP 2: CUSTOM SHORTCUTS ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: "Custom Shortcuts"
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        Rectangle {
            Layout.fillWidth: true
            readonly property var kbList: Array.isArray(Config.customKeybinds) ? Config.customKeybinds : []
            implicitHeight: kbList.length > 0 ? customKbCol.implicitHeight : 64
            radius: Theme.cardRadius
            color: Theme.surface
            border.width: 1
            border.color: Theme.outline_variant

            ColumnLayout {
                id: customKbCol
                visible: parent.kbList.length > 0
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 0

                Repeater {
                    model: Array.isArray(Config.customKeybinds) ? Config.customKeybinds : []
                    delegate: Item {
                        id: kbRow
                        required property var modelData
                        required property int index
                        readonly property bool enabledFlag: modelData && modelData.enabled !== false
                        readonly property int totalCount: Array.isArray(Config.customKeybinds) ? Config.customKeybinds.length : 0

                        Layout.fillWidth: true
                        implicitHeight: 50
                        opacity: enabledFlag ? 1.0 : 0.55

                        Rectangle {
                            visible: kbRow.index < kbRow.totalCount - 1
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                            anchors.leftMargin: 16; anchors.rightMargin: 16
                            height: 1
                            color: Theme.alpha(Theme.outline_variant, 0.7)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16; anchors.rightMargin: 14
                            spacing: 10

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    Layout.fillWidth: true
                                    text: String(kbRow.modelData.label || "Shortcut")
                                    elide: Text.ElideRight
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize
                                    font.weight: Font.Medium
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: String(kbRow.modelData.actionType || "") + " · " + String(kbRow.modelData.actionValue || "")
                                    elide: Text.ElideRight
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                }
                            }

                            Rectangle {
                                implicitWidth: comboLbl.implicitWidth + 14
                                Layout.preferredHeight: 24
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

                            Rectangle {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                radius: Theme.controlRadius
                                color: delKbM.containsMouse ? Theme.alpha(Theme.error, 0.18) : "transparent"
                                border.width: 1
                                border.color: delKbM.containsMouse ? Theme.error : Theme.outline_variant
                                M3Icon {
                                    anchors.centerIn: parent
                                    icon: "delete"
                                    size: Theme.sf(14)
                                    color: delKbM.containsMouse ? Theme.error : Theme.on_surface_variant
                                }
                                MouseArea {
                                    id: delKbM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: HyprSettings.removeKeybind(kbRow.modelData.id)
                                }
                            }
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: parent.kbList.length === 0
                text: "No custom shortcuts added yet"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }
    }

    // ---- GROUP 3: SYSTEM SHORTCUTS OVERVIEW (M3 SearchBar + M3 Expressive Segmented List) ----
    ColumnLayout {
        id: sysShortcutsGrp
        Layout.fillWidth: true
        spacing: 10

        readonly property var sysList: {
            const q = root.filterText.trim().toLowerCase();
            const all = Array.isArray(Keybinds.items) ? Keybinds.items : [];
            const out = [];
            for (let i = 0; i < all.length && out.length < 30; i++) {
                const it = all[i];
                if (!it) continue;
                const hay = (String(it.desc || it.label || "") + " " + String(it.keys || it.combo || "") + " " + String(it.category || "")).toLowerCase();
                if (q.length === 0 || hay.indexOf(q) >= 0) out.push(it);
            }
            return out;
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                Layout.leftMargin: 4
                text: "Built-in Shortcuts"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }
            Item { Layout.fillWidth: true }
            M3SearchBar {
                Layout.fillWidth: false
                Layout.preferredWidth: 220
                barHeight: 32
                placeholder: "Filter built-in shortcuts…"
                onEdited: (txt) => root.filterText = txt
            }
        }

        ColumnLayout {
            visible: sysShortcutsGrp.sysList.length > 0
            Layout.fillWidth: true
            spacing: Theme.listGap

            Repeater {
                model: sysShortcutsGrp.sysList
                delegate: M3ListItem {
                    id: skRow
                    required property var modelData
                    required property int index
                    readonly property int totalCount: sysShortcutsGrp.sysList.length
                    position: totalCount <= 1 ? "single"
                        : (index === 0 ? "first" : (index === totalCount - 1 ? "last" : "middle"))
                    showDivider: index < totalCount - 1
                    padY: 8
                    headline: String(skRow.modelData.desc || skRow.modelData.label || skRow.modelData.action || "")

                    Rectangle {
                        implicitWidth: skKeyLbl.implicitWidth + 14
                        Layout.preferredHeight: 24
                        radius: Theme.radiusPill
                        color: Theme.surfaceContainerHigh
                        border.width: Theme.expressive ? 0 : 1
                        border.color: Theme.outline_variant
                        Text {
                            id: skKeyLbl
                            anchors.centerIn: parent
                            text: String(skRow.modelData.keys || skRow.modelData.combo || "")
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                            font.bold: true
                        }
                    }
                }
            }
        }

        M3Card {
            visible: sysShortcutsGrp.sysList.length === 0
            variant: "outlined"
            padding: 18
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "No matching built-in shortcuts"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }
    }
}
