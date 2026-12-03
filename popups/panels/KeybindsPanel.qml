import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Reusable Keybinds viewer & safe custom keybind manager for SettingsCenter.
// Custom shortcuts are stored in ~/.config/hypr/conf/dshell-keybinds.lua (never edits keymaps.lua).
ColumnLayout {
    id: root

    property bool active: false
    property string searchQuery: ""
    property string activeCategory: "All"
    property bool recording: false
    property string recordedPreview: ""

    spacing: 14

    onActiveChanged: {
        if (active) Keybinds.refresh();
        else {
            root.recording = false;
            root.recordedPreview = "";
        }
    }
    Component.onCompleted: if (active) Keybinds.refresh()

    function isModifierKey(k) {
        return k === Qt.Key_Meta || k === Qt.Key_Super_L || k === Qt.Key_Super_R
            || k === Qt.Key_Control || k === Qt.Key_Shift
            || k === Qt.Key_Alt || k === Qt.Key_AltGr
            || k === Qt.Key_CapsLock || k === Qt.Key_NumLock;
    }

    function modifiersToHypr(mods) {
        const out = [];
        if (mods & Qt.MetaModifier)    out.push("SUPER");
        if (mods & Qt.ControlModifier) out.push("CTRL");
        if (mods & Qt.AltModifier)     out.push("ALT");
        if (mods & Qt.ShiftModifier)   out.push("SHIFT");
        return out;
    }

    function qtKeyToHypr(key, text) {
        if (key >= Qt.Key_A && key <= Qt.Key_Z) {
            return String.fromCharCode(key);
        }
        if (key >= Qt.Key_0 && key <= Qt.Key_9) {
            return String.fromCharCode(key);
        }
        if (key >= Qt.Key_F1 && key <= Qt.Key_F24) {
            return "F" + (key - Qt.Key_F1 + 1);
        }
        const map = ({});
        map[Qt.Key_Return] = "Return";
        map[Qt.Key_Enter] = "Return";
        map[Qt.Key_Space] = "space";
        map[Qt.Key_Tab] = "Tab";
        map[Qt.Key_Backtab] = "Tab";
        map[Qt.Key_Backspace] = "BackSpace";
        map[Qt.Key_Delete] = "Delete";
        map[Qt.Key_Insert] = "Insert";
        map[Qt.Key_Home] = "Home";
        map[Qt.Key_End] = "End";
        map[Qt.Key_PageUp] = "Prior";
        map[Qt.Key_PageDown] = "Next";
        map[Qt.Key_Left] = "left";
        map[Qt.Key_Right] = "right";
        map[Qt.Key_Up] = "up";
        map[Qt.Key_Down] = "down";
        map[Qt.Key_Print] = "Print";
        map[Qt.Key_Pause] = "Pause";
        map[Qt.Key_Minus] = "minus";
        map[Qt.Key_Underscore] = "minus";
        map[Qt.Key_Equal] = "equal";
        map[Qt.Key_Plus] = "equal";
        map[Qt.Key_BracketLeft] = "bracketleft";
        map[Qt.Key_BraceLeft] = "bracketleft";
        map[Qt.Key_BracketRight] = "bracketright";
        map[Qt.Key_BraceRight] = "bracketright";
        map[Qt.Key_Backslash] = "backslash";
        map[Qt.Key_Bar] = "backslash";
        map[Qt.Key_Semicolon] = "semicolon";
        map[Qt.Key_Colon] = "semicolon";
        map[Qt.Key_Apostrophe] = "apostrophe";
        map[Qt.Key_QuoteDbl] = "apostrophe";
        map[Qt.Key_Comma] = "comma";
        map[Qt.Key_Less] = "comma";
        map[Qt.Key_Period] = "period";
        map[Qt.Key_Greater] = "period";
        map[Qt.Key_Slash] = "slash";
        map[Qt.Key_Question] = "slash";
        map[Qt.Key_QuoteLeft] = "grave";
        map[Qt.Key_AsciiTilde] = "grave";
        map[Qt.Key_VolumeUp] = "XF86AudioRaiseVolume";
        map[Qt.Key_VolumeDown] = "XF86AudioLowerVolume";
        map[Qt.Key_VolumeMute] = "XF86AudioMute";
        map[Qt.Key_MediaPlay] = "XF86AudioPlay";
        map[Qt.Key_MediaPause] = "XF86AudioPause";
        map[Qt.Key_MediaTogglePlayPause] = "XF86AudioPlay";
        map[Qt.Key_MediaNext] = "XF86AudioNext";
        map[Qt.Key_MediaPrevious] = "XF86AudioPrev";
        map[Qt.Key_MediaStop] = "XF86AudioStop";
        map[Qt.Key_MonBrightnessUp] = "XF86MonBrightnessUp";
        map[Qt.Key_MonBrightnessDown] = "XF86MonBrightnessDown";
        if (map[key]) return map[key];

        const t = String(text || "").trim();
        if (t.length === 1 && t.charCodeAt(0) >= 33 && t.charCodeAt(0) <= 126) {
            return t.toUpperCase();
        }
        return "";
    }

    function startRecording() {
        root.recordedPreview = "";
        root.recording = true;
        Qt.callLater(() => keyRecorder.forceActiveFocus());
    }

    function stopRecording() {
        root.recording = false;
        root.recordedPreview = "";
    }

    readonly property var filteredBinds: {
        const q = String(searchQuery || "").trim().toLowerCase();
        const cat = activeCategory;
        const src = Keybinds.binds || [];
        const out = [];
        for (let i = 0; i < src.length; i++) {
            const b = src[i];
            if (cat !== "All" && b.category !== cat) continue;
            if (q.length > 0 && (b.combo + " " + b.desc + " " + b.raw + " " + b.category).toLowerCase().indexOf(q) < 0) continue;
            out.push(b);
        }
        return out;
    }

    // ---- ADD CUSTOM KEYBIND CARD ----
    SettingCard {
        heading: "ADD CUSTOM KEYBIND"
        detail: "Saved to conf/dshell-keybinds.lua"

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 165
                Layout.preferredHeight: 30
                radius: Config.cornerRadius
                color: Theme.background
                border.width: 1
                border.color: (comboIn.activeFocus || root.recording) ? Theme.primary : Theme.outline_variant

                TextInput {
                    id: comboIn
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    selectByMouse: true
                    color: Theme.foreground
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.on_primary
                    font.family: Theme.fontFamily; font.pixelSize: 11
                    Text {
                        visible: !comboIn.text; anchors.verticalCenter: parent.verticalCenter
                        text: "SUPER + CTRL + S"
                        color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 11
                    }
                }
            }

            // Interactive Record Keys button
            Rectangle {
                Layout.preferredWidth: recRow.implicitWidth + 16
                Layout.preferredHeight: 30
                radius: Config.cornerRadius
                color: root.recording
                       ? Theme.primary
                       : (recM.containsMouse ? Theme.surface_variant : Theme.surface)
                border.width: 1
                border.color: root.recording ? Theme.primary : Theme.outline_variant

                Row {
                    id: recRow
                    anchors.centerIn: parent
                    spacing: 5
                    Text {
                        text: root.recording ? "󰑊" : "󰌌"
                        color: root.recording ? Theme.on_primary : Theme.primary
                        font.family: Theme.fontFamily; font.pixelSize: 12
                    }
                    Text {
                        text: root.recording ? "Recording…" : "Record Keys"
                        color: root.recording ? Theme.on_primary : Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                    }
                }

                MouseArea {
                    id: recM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.recording) root.stopRecording();
                        else root.startRecording();
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: Config.cornerRadius
                color: Theme.background
                border.width: 1; border.color: cmdIn.activeFocus ? Theme.primary : Theme.outline_variant

                TextInput {
                    id: cmdIn
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    selectByMouse: true
                    color: Theme.foreground
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.on_primary
                    font.family: Theme.fontFamily; font.pixelSize: 11
                    Text {
                        visible: !cmdIn.text; anchors.verticalCenter: parent.verticalCenter
                        text: "Command (e.g. quickshell ipc call settings toggle)"
                        color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 11
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 62
                Layout.preferredHeight: 30
                radius: Config.cornerRadius
                color: (comboIn.text.trim() && cmdIn.text.trim()) ? (addKbM.containsMouse ? Qt.lighter(Theme.primary, 1.1) : Theme.primary) : Theme.surface
                border.width: 1; border.color: Theme.outline_variant

                Text {
                    anchors.centerIn: parent; text: "Add"
                    color: (comboIn.text.trim() && cmdIn.text.trim()) ? Theme.on_primary : Theme.outline
                    font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                }

                MouseArea {
                    id: addKbM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (Keybinds.addCustomBind(comboIn.text, cmdIn.text, descIn.text)) {
                            comboIn.text = "";
                            cmdIn.text = "";
                            descIn.text = "";
                        }
                    }
                }
            }
        }

        // Styled key-capture banner (active while recording a shortcut)
        Item {
            id: keyRecorder
            visible: root.recording
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            focus: root.recording
            activeFocusOnTab: false

            onActiveFocusChanged: {
                if (!activeFocus && root.recording) {
                    root.stopRecording();
                }
            }

            Keys.onPressed: (event) => {
                if (!root.recording) return;
                event.accepted = true;

                if (event.key === Qt.Key_Escape) {
                    root.stopRecording();
                    return;
                }

                const mods = root.modifiersToHypr(event.modifiers);
                if (root.isModifierKey(event.key)) {
                    // Add the pressed modifier key itself if Qt hasn't reflected it in event.modifiers yet
                    const held = mods.slice();
                    if ((event.key === Qt.Key_Meta || event.key === Qt.Key_Super_L || event.key === Qt.Key_Super_R) && held.indexOf("SUPER") < 0) held.unshift("SUPER");
                    else if (event.key === Qt.Key_Control && held.indexOf("CTRL") < 0) held.push("CTRL");
                    else if ((event.key === Qt.Key_Alt || event.key === Qt.Key_AltGr) && held.indexOf("ALT") < 0) held.push("ALT");
                    else if (event.key === Qt.Key_Shift && held.indexOf("SHIFT") < 0) held.push("SHIFT");
                    root.recordedPreview = held.length > 0 ? (held.join(" + ") + " + …") : "";
                    return;
                }

                const keyName = root.qtKeyToHypr(event.key, event.text);
                if (!keyName) return;

                const parts = mods.concat([keyName]);
                comboIn.text = parts.join(" + ");
                root.stopRecording();
                if (!cmdIn.text.trim()) cmdIn.forceActiveFocus();
            }

            Keys.onReleased: (event) => {
                if (!root.recording) return;
                event.accepted = true;
                const mods = root.modifiersToHypr(event.modifiers);
                root.recordedPreview = mods.length > 0 ? (mods.join(" + ") + " + …") : "";
            }

            Rectangle {
                anchors.fill: parent
                radius: Config.cornerRadius
                color: Theme.alpha(Theme.primary, 0.12)
                border.width: 1
                border.color: Theme.primary

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 8

                    Text {
                        text: "󰑊"
                        color: Theme.primary
                        font.family: Theme.fontFamily; font.pixelSize: 12
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.recordedPreview.length > 0
                              ? ("Captured: " + root.recordedPreview)
                              : "Press desired key combination (e.g. SUPER + SHIFT + S) · Esc to cancel"
                        elide: Text.ElideRight
                        color: Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: root.recordedPreview.length > 0
                    }

                    Rectangle {
                        Layout.preferredWidth: 52
                        Layout.preferredHeight: 22
                        radius: Config.cornerRadius
                        color: cancelRecM.containsMouse ? Theme.surface_variant : "transparent"
                        border.width: 1; border.color: Theme.outline_variant
                        Text {
                            anchors.centerIn: parent; text: "Cancel"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                        }
                        MouseArea {
                            id: cancelRecM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: root.stopRecording()
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            radius: Config.cornerRadius
            color: Theme.background
            border.width: 1; border.color: descIn.activeFocus ? Theme.primary : Theme.outline_variant

            TextInput {
                id: descIn
                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                selectByMouse: true
                color: Theme.foreground
                selectionColor: Theme.primary
                selectedTextColor: Theme.on_primary
                font.family: Theme.fontFamily; font.pixelSize: 11
                Text {
                    visible: !descIn.text; anchors.verticalCenter: parent.verticalCenter
                    text: "Optional description (e.g. Open All System Settings)…"
                    color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 11
                }
            }
        }
    }

    // ---- CUSTOM KEYBINDS LIST (when any exist) ----
    SettingCard {
        visible: Keybinds.customBinds.length > 0
        heading: "CUSTOM OVERRIDES"
        detail: Keybinds.customBinds.length + " active"

        Repeater {
            model: Keybinds.customBinds
            delegate: Rectangle {
                id: cRow
                required property var modelData
                required property int index
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: Config.cornerRadius
                color: Theme.surface
                border.width: 1; border.color: Theme.outline_variant

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 8; spacing: 8
                    Text { text: cRow.modelData.combo; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                    Text { Layout.fillWidth: true; text: cRow.modelData.desc || cRow.modelData.cmd; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11 }
                    Rectangle {
                        Layout.preferredWidth: 56; Layout.preferredHeight: 22; radius: Config.cornerRadius
                        color: rmKbM.containsMouse ? Theme.error : "transparent"
                        border.width: 1; border.color: Theme.alpha(Theme.error, 0.5)
                        Accessible.role: Accessible.Button
                        Accessible.name: "Remove custom keybind " + cRow.modelData.combo
                        Text { anchors.centerIn: parent; text: "Remove"; color: rmKbM.containsMouse ? Theme.on_error : Theme.error; font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Theme.fontSizeSmall - 2); font.bold: true }
                        MouseArea { id: rmKbM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Keybinds.removeCustomBind(cRow.index) }
                    }
                }
            }
        }
    }

    // ---- ALL ACTIVE SHORTCUTS (CATEGORIZED) ----
    SettingCard {
        heading: "ACTIVE HYPRLAND SHORTCUTS"
        detail: root.filteredBinds.length + " shown" + (Keybinds.conflictCount > 0 ? (" · " + Keybinds.conflictCount + " conflict") : "")

        Flow {
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: Keybinds.categories
                delegate: Rectangle {
                    id: chip
                    required property string modelData
                    readonly property bool sel: root.activeCategory === modelData
                    width: chT.implicitWidth + 14; height: 24; radius: Config.cornerRadius
                    color: sel ? Theme.primary : (chM.containsMouse ? Theme.surface_variant : Theme.surface)
                    border.width: 1; border.color: sel ? Theme.primary : Theme.outline_variant
                    Text { id: chT; anchors.centerIn: parent; text: chip.modelData; color: chip.sel ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: chip.sel }
                    MouseArea { id: chM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.activeCategory = chip.modelData }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: root.filteredBinds
                delegate: Rectangle {
                    id: bRow
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: Config.cornerRadius
                    color: Theme.surface
                    border.width: 1
                    border.color: bRow.modelData.conflict ? Theme.warning : Theme.outline_variant

                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 10

                        Row {
                            spacing: 3
                            Repeater {
                                model: bRow.modelData.keys
                                delegate: Rectangle {
                                    required property string modelData
                                    width: kT.implicitWidth + 10; height: 20; radius: Config.cornerRadius
                                    color: Theme.background; border.width: 1; border.color: Theme.outline
                                    Text { id: kT; anchors.centerIn: parent; text: modelData; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: bRow.modelData.desc
                            elide: Text.ElideRight
                            color: Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: 11
                        }

                        Text {
                            text: bRow.modelData.conflict ? "Conflict" : bRow.modelData.category
                            color: bRow.modelData.conflict ? Theme.warning : Theme.outline
                            font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: bRow.modelData.conflict
                        }
                    }
                }
            }
        }
    }
}
