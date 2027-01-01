import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

// Base UI On-Screen Keyboard (OSK) virtual keyboard overlay.
// Non-focus-stealing: WlrKeyboardFocus.None keeps keyboard focus inside the active
// text input while keys are clicked. Text is injected through `wtype`.
// IPC contract: quickshell ipc call osk toggle | open | close
Scope {
    id: root

    property bool open: false
    property string layout: "abc"          // "abc" | "sym" | "fn"
    property bool compact: true
    property bool dockAbove: false         // false = Ignore overlay, true = Auto dock-above
    property bool shiftArmed: false
    property bool capsLocked: false
    property bool ctrlArmed: false
    property bool altArmed: false
    property bool superArmed: false

    property double _lastShiftTapMs: 0

    readonly property var targetScreen: ShellState.focusedScreen
        || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)

    readonly property int keyHeight: compact ? 36 : 48
    readonly property int keyGap: compact ? 4 : 6
    readonly property int pad: 8
    readonly property int toolbarHeight: compact ? 28 : 34
    readonly property int keyboardWidth: Math.max(
        420,
        Math.min(1180, (targetScreen && targetScreen.width > 0 ? targetScreen.width : 1000) - 24)
    )
    readonly property int keyboardHeight: rowsColumn.implicitHeight + pad * 2

    function toggle() {
        root.open = !root.open;
    }
    function show() {
        root.open = true;
    }
    function hide() {
        root.open = false;
    }

    onOpenChanged: {
        if (!root.open) {
            root.stopRepeat();
            root.shiftArmed = false;
            root.ctrlArmed = false;
            root.altArmed = false;
            root.superArmed = false;
            root._lastShiftTapMs = 0;
        }
    }

    // ---- Key tables -----------------------------------------------------
    readonly property var commonBottomRow: [
        { label: "Ctrl", act: "mod", mod: "ctrl", w: 1.15 },
        { label: "Alt", act: "mod", mod: "alt", w: 0.95 },
        { label: "Super", act: "mod", mod: "super", w: 1.15 },
        { label: "Space", keysym: "space", repeat: true, w: 5.0 },
        { label: "←", keysym: "Left", repeat: true, w: 0.9 },
        { label: "↑", keysym: "Up", repeat: true, w: 0.9 },
        { label: "↓", keysym: "Down", repeat: true, w: 0.9 },
        { label: "→", keysym: "Right", repeat: true, w: 0.9 },
        { label: "⌫", keysym: "BackSpace", repeat: true, w: 1.3 },
        { label: "⏎", keysym: "Return", w: 1.4 }
    ]

    readonly property var abcRows: [
        [
            { t: "q" }, { t: "w" }, { t: "e" }, { t: "r" }, { t: "t" },
            { t: "y" }, { t: "u" }, { t: "i" }, { t: "o" }, { t: "p" }
        ],
        [
            { t: "a" }, { t: "s" }, { t: "d" }, { t: "f" }, { t: "g" },
            { t: "h" }, { t: "j" }, { t: "k" }, { t: "l" }
        ],
        [
            { label: "⇧", act: "shift", w: 1.7 },
            { t: "z" }, { t: "x" }, { t: "c" }, { t: "v" }, { t: "b" },
            { t: "n" }, { t: "m" }, { t: "," }, { t: "." }
        ],
        commonBottomRow
    ]

    readonly property var symRows: [
        [
            { t: "1" }, { t: "2" }, { t: "3" }, { t: "4" }, { t: "5" },
            { t: "6" }, { t: "7" }, { t: "8" }, { t: "9" }, { t: "0" }
        ],
        [
            { t: "!" }, { t: "@" }, { t: "#" }, { t: "$" }, { t: "%" },
            { t: "^" }, { t: "&" }, { t: "*" }, { t: "(" }, { t: ")" }
        ],
        [
            { t: "-" }, { t: "_" }, { t: "=" }, { t: "+" }, { t: "[" },
            { t: "]" }, { t: "{" }, { t: "}" }, { t: ";" }, { t: ":" },
            { t: "'" }, { t: "\"" }
        ],
        [
            { t: "," }, { t: "." }, { t: "?" }, { t: "/" }, { t: "\\" },
            { t: "|" }, { t: "~" }, { t: "`" }, { t: "<" }, { t: ">" }
        ],
        commonBottomRow
    ]

    readonly property var fnRows: [
        [
            { label: "F1", keysym: "F1" }, { label: "F2", keysym: "F2" },
            { label: "F3", keysym: "F3" }, { label: "F4", keysym: "F4" },
            { label: "F5", keysym: "F5" }, { label: "F6", keysym: "F6" },
            { label: "F7", keysym: "F7" }, { label: "F8", keysym: "F8" },
            { label: "F9", keysym: "F9" }, { label: "F10", keysym: "F10" },
            { label: "F11", keysym: "F11" }, { label: "F12", keysym: "F12" }
        ],
        [
            { label: "Esc", keysym: "Escape" },
            { label: "Tab", keysym: "Tab" },
            { label: "Home", keysym: "Home" },
            { label: "End", keysym: "End" },
            { label: "PgUp", keysym: "Prior" },
            { label: "PgDn", keysym: "Next" },
            { label: "Ins", keysym: "Insert" },
            { label: "Del", keysym: "Delete" }
        ],
        commonBottomRow
    ]

    readonly property var layoutRows: {
        if (root.layout === "sym") return root.symRows;
        if (root.layout === "fn") return root.fnRows;
        return root.abcRows;
    }

    function keyKind(data) {
        if (!data) return "";
        if (data.act) return String(data.act);
        if (data.t !== undefined) return "char";
        if (data.keysym) return "key";
        return "";
    }

    function displayLabel(data) {
        if (!data) return "";
        if (data.label !== undefined) return String(data.label);
        const ch = String(data.t !== undefined ? data.t : "");
        if (ch.length === 1 && /[a-zA-Z]/.test(ch)) {
            return (root.capsLocked !== root.shiftArmed) ? ch.toUpperCase() : ch.toLowerCase();
        }
        return ch;
    }

    function isKeyActive(data) {
        if (!data) return false;
        if (data.act === "shift") return root.capsLocked || root.shiftArmed;
        if (data.act === "mod") {
            if (data.mod === "ctrl") return root.ctrlArmed;
            if (data.mod === "alt") return root.altArmed;
            if (data.mod === "super") return root.superArmed;
        }
        return false;
    }

    // ---- wtype dispatch -------------------------------------------------
    function activeMods() {
        const mods = [];
        if (root.ctrlArmed) mods.push("ctrl");
        if (root.altArmed) mods.push("alt");
        if (root.superArmed) mods.push("logo");
        return mods;
    }

    function consumeMods() {
        root.shiftArmed = false;
        root.ctrlArmed = false;
        root.altArmed = false;
        root.superArmed = false;
    }

    function toggleShift() {
        const now = Date.now();
        if (root.capsLocked) {
            root.capsLocked = false;
            root.shiftArmed = false;
            root._lastShiftTapMs = 0;
            return;
        }
        if (now - root._lastShiftTapMs < 320) {
            root.capsLocked = true;
            root.shiftArmed = false;
            root._lastShiftTapMs = 0;
        } else {
            root.shiftArmed = !root.shiftArmed;
            root._lastShiftTapMs = now;
        }
    }

    function toggleMod(mod) {
        if (mod === "ctrl") root.ctrlArmed = !root.ctrlArmed;
        else if (mod === "alt") root.altArmed = !root.altArmed;
        else if (mod === "super") root.superArmed = !root.superArmed;
    }

    function keysymForChar(ch) {
        if (/^[a-zA-Z0-9]$/.test(ch)) return ch.toLowerCase();
        const map = {
            " ": "space", "!": "exclam", "\"": "quotedbl", "#": "numbersign",
            "$": "dollar", "%": "percent", "&": "ampersand", "'": "apostrophe",
            "(": "parenleft", ")": "parenright", "*": "asterisk", "+": "plus",
            ",": "comma", "-": "minus", ".": "period", "/": "slash",
            ":": "colon", ";": "semicolon", "<": "less", "=": "equal",
            ">": "greater", "?": "question", "@": "at", "[": "bracketleft",
            "\\": "backslash", "]": "bracketright", "^": "asciicircum",
            "_": "underscore", "`": "grave", "{": "braceleft", "|": "bar",
            "}": "braceright", "~": "asciitilde"
        };
        return map[ch] || "";
    }

    function sendWtype(mods, keysym) {
        const cmd = ["wtype"];
        for (let i = 0; i < mods.length; i++) cmd.push("-M", mods[i]);
        cmd.push("-k", keysym);
        for (let i = mods.length - 1; i >= 0; i--) cmd.push("-m", mods[i]);
        Quickshell.execDetached(cmd);
    }

    function sendCharKey(ch) {
        const mods = activeMods();
        const isLetter = /^[a-zA-Z]$/.test(ch);
        if (isLetter) {
            const upper = root.capsLocked !== root.shiftArmed;
            if (upper) mods.push("shift");
            if (mods.length > 0) {
                root.sendWtype(mods, ch.toLowerCase());
            } else {
                Quickshell.execDetached(["wtype", "--", ch.toLowerCase()]);
            }
            root.consumeMods();
            return;
        }

        if (mods.length > 0) {
            const ks = root.keysymForChar(ch);
            if (ks.length > 0) {
                root.sendWtype(mods, ks);
                root.consumeMods();
                return;
            }
        }
        Quickshell.execDetached(["wtype", "--", ch]);
        root.consumeMods();
    }

    function sendSpecialKey(keysym) {
        if (!keysym) return;
        const mods = activeMods();
        if (root.shiftArmed) mods.push("shift");
        if (mods.length > 0) {
            root.sendWtype(mods, keysym);
        } else {
            Quickshell.execDetached(["wtype", "-k", keysym]);
        }
        root.consumeMods();
    }

    function handleKeyPress(data) {
        if (!data) return;
        const kind = root.keyKind(data);
        if (kind === "shift") {
            root.toggleShift();
        } else if (kind === "mod") {
            root.toggleMod(String(data.mod || ""));
        } else if (kind === "layout") {
            root.stopRepeat();
            root.layout = String(data.target || "abc");
        } else if (kind === "accent") {
            Quickshell.execDetached(["quickshell", "ipc", "call", "accent", "toggle"]);
        } else if (kind === "char") {
            root.sendCharKey(String(data.t || ""));
        } else if (kind === "key") {
            root.sendSpecialKey(String(data.keysym || ""));
        }
    }

    // ---- Press-and-hold auto-repeat (Backspace, Space, Arrows) ----------
    Timer {
        id: repeatTimer
        interval: 360
        repeat: true
        property var keyData: null
        onTriggered: {
            if (keyData) {
                if (root.keyKind(keyData) === "key") {
                    root.sendSpecialKey(String(keyData.keysym || ""));
                } else if (root.keyKind(keyData) === "char") {
                    root.sendCharKey(String(keyData.t || ""));
                }
            }
            if (interval !== 65) interval = 65;
        }
    }

    function startRepeat(data) {
        if (!data || !data.repeat) return;
        repeatTimer.stop();
        repeatTimer.interval = 360;
        repeatTimer.keyData = data;
        repeatTimer.start();
    }

    function stopRepeat() {
        repeatTimer.stop();
        repeatTimer.keyData = null;
    }

    // ---- Key button -----------------------------------------------------
    component KeyButton: Rectangle {
        id: keyBtn

        property var controller: null
        property var keyData: ({})
        property bool active: false
        property bool compactKey: true

        readonly property bool hovered: keyMouse.containsMouse
        readonly property string labelText: controller ? controller.displayLabel(keyData) : ""
        readonly property int labelSize: {
            const n = labelText.length;
            if (n <= 1) return Theme.sf(compactKey ? 13 : 16);
            if (n <= 2) return Theme.sf(compactKey ? 11 : 13);
            return Theme.sf(compactKey ? 9 : 11);
        }

        radius: Theme.controlRadius
        color: active
            ? Theme.primary
            : (keyMouse.pressed
                ? Theme.primaryContainer
                : (hovered ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh))
        border.width: active ? 2 : 1
        border.color: active
            ? Theme.primary
            : (hovered ? Theme.outline : Theme.outline_variant)

        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

        Text {
            anchors.centerIn: parent
            width: parent.width - 6
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: keyBtn.labelText
            color: keyBtn.active ? Theme.on_primary : Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: keyBtn.labelSize
            font.weight: keyBtn.active ? Font.Bold : Font.Medium
            elide: Text.ElideRight
        }

        MouseArea {
            id: keyMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: {
                if (!keyBtn.controller) return;
                keyBtn.controller.handleKeyPress(keyBtn.keyData);
                if (keyBtn.keyData && keyBtn.keyData.repeat) {
                    keyBtn.controller.startRepeat(keyBtn.keyData);
                }
            }
            onReleased: if (keyBtn.controller) keyBtn.controller.stopRepeat()
            onCanceled: if (keyBtn.controller) keyBtn.controller.stopRepeat()
        }
    }

    // ---- Window ---------------------------------------------------------
    PanelWindow {
        id: oskWin
        screen: root.targetScreen
        visible: root.open
        anchors { bottom: true; left: true; right: true }
        implicitHeight: root.keyboardHeight
        color: "transparent"
        exclusionMode: root.dockAbove ? ExclusionMode.Auto : ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-osk"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Rectangle {
            anchors.fill: parent
            radius: Theme.windowRounding
            color: Theme.alpha(Theme.surface, 0.97)
            border.width: Theme.popupBorderWidth
            border.color: Theme.outline_variant

            ColumnLayout {
                id: rowsColumn
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: root.pad
                width: root.keyboardWidth
                spacing: root.keyGap

                // ---- Top utility bar ----
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.toolbarHeight
                    spacing: 6

                    BaseChip {
                        variant: "filter"
                        chipHeight: root.toolbarHeight
                        label: "ABC"
                        selected: root.layout === "abc"
                        activeFocusOnTab: false
                        onClicked: root.layout = "abc"
                    }
                    BaseChip {
                        variant: "filter"
                        chipHeight: root.toolbarHeight
                        label: "?123"
                        selected: root.layout === "sym"
                        activeFocusOnTab: false
                        onClicked: root.layout = "sym"
                    }
                    BaseChip {
                        variant: "filter"
                        chipHeight: root.toolbarHeight
                        label: "Fn"
                        selected: root.layout === "fn"
                        activeFocusOnTab: false
                        onClicked: root.layout = "fn"
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        visible: root.shiftArmed || root.capsLocked || root.ctrlArmed || root.altArmed || root.superArmed
                        text: {
                            const parts = [];
                            if (root.capsLocked) parts.push("CAPS");
                            else if (root.shiftArmed) parts.push("SHIFT");
                            if (root.ctrlArmed) parts.push("CTRL");
                            if (root.altArmed) parts.push("ALT");
                            if (root.superArmed) parts.push("SUPER");
                            return parts.join(" · ");
                        }
                        color: Theme.primary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    BaseChip {
                        variant: "assist"
                        chipHeight: root.toolbarHeight
                        icon: "languages"
                        label: "Accents"
                        activeFocusOnTab: false
                        onClicked: Quickshell.execDetached(["quickshell", "ipc", "call", "accent", "toggle"])
                    }

                    BaseChip {
                        variant: "filter"
                        chipHeight: root.toolbarHeight
                        icon: root.compact ? "chevron-down" : "chevron-up"
                        label: root.compact ? "Compact" : "Tall"
                        selected: !root.compact
                        activeFocusOnTab: false
                        onClicked: root.compact = !root.compact
                    }

                    BaseChip {
                        variant: "filter"
                        chipHeight: root.toolbarHeight
                        icon: "panel-bottom"
                        label: root.dockAbove ? "Dock-above" : "Overlay"
                        selected: root.dockAbove
                        activeFocusOnTab: false
                        onClicked: root.dockAbove = !root.dockAbove
                    }

                    BaseIconButton {
                        icon: "x"
                        variant: "standard"
                        buttonSize: root.toolbarHeight
                        iconSize: Theme.sf(14)
                        danger: true
                        activeFocusOnTab: false
                        accessibleName: "Close on-screen keyboard"
                        onClicked: root.hide()
                    }
                }

                // ---- Key rows ----
                Column {
                    id: keyRowsColumn
                    Layout.fillWidth: true
                    Layout.preferredWidth: root.keyboardWidth
                    spacing: root.keyGap

                    Repeater {
                        model: root.layoutRows
                        delegate: Row {
                            id: keyRow
                            required property var modelData
                            required property int index

                            readonly property var keys: Array.isArray(modelData) ? modelData : []
                            readonly property real totalWeight: {
                                let s = 0;
                                for (let i = 0; i < keys.length; i++) {
                                    s += Number(keys[i] && keys[i].w ? keys[i].w : 1);
                                }
                                return Math.max(1, s);
                            }

                            width: root.keyboardWidth
                            height: root.keyHeight
                            spacing: root.keyGap

                            Repeater {
                                model: keyRow.keys
                                delegate: KeyButton {
                                    required property var modelData
                                    controller: root
                                    keyData: modelData
                                    active: root.isKeyActive(modelData)
                                    compactKey: root.compact
                                    height: keyRow.height
                                    width: Math.max(
                                        22,
                                        Math.floor(
                                            (keyRow.width - keyRow.spacing * Math.max(0, keyRow.keys.length - 1))
                                            * (Number(modelData && modelData.w ? modelData.w : 1) / keyRow.totalWeight)
                                        )
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
