import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import ".."

// Modal shortcut editor dialog with a live visual QWERTY keyboard that lights up
// keys in real time as the user presses them, plus Clear / Cancel / Save buttons.
Item {
    id: root

    property bool open: false
    property string title: "Edit Shortcut"
    property string subtitle: ""
    property string initialCombo: ""
    property bool showCommandField: false
    property string initialCommand: ""
    property bool canReset: false
    property bool searchOnly: false

    // Live captured draft state
    property string draftCombo: ""
    property string draftCommand: ""
    property var livePressed: ({}) // normalized key id -> true while physically held
    property var capturedTokens: ({}) // normalized key ids in draftCombo

    signal saved(string combo, string command)
    signal cleared()
    signal resetRequested()
    signal cancelled()

    width: 0
    height: 0
    visible: false

    readonly property var keyboardRows: [
        [
            { id: "escape", label: "Esc", w: 1.15 },
            { id: "f1", label: "F1", w: 0.92 }, { id: "f2", label: "F2", w: 0.92 }, { id: "f3", label: "F3", w: 0.92 }, { id: "f4", label: "F4", w: 0.92 },
            { id: "f5", label: "F5", w: 0.92 }, { id: "f6", label: "F6", w: 0.92 }, { id: "f7", label: "F7", w: 0.92 }, { id: "f8", label: "F8", w: 0.92 },
            { id: "f9", label: "F9", w: 0.92 }, { id: "f10", label: "F10", w: 0.92 }, { id: "f11", label: "F11", w: 0.92 }, { id: "f12", label: "F12", w: 0.92 },
            { id: "delete", label: "Del", w: 1.25 }
        ],
        [
            { id: "grave", label: "`", w: 0.95 }, { id: "1", label: "1", w: 1 }, { id: "2", label: "2", w: 1 }, { id: "3", label: "3", w: 1 },
            { id: "4", label: "4", w: 1 }, { id: "5", label: "5", w: 1 }, { id: "6", label: "6", w: 1 }, { id: "7", label: "7", w: 1 },
            { id: "8", label: "8", w: 1 }, { id: "9", label: "9", w: 1 }, { id: "0", label: "0", w: 1 }, { id: "minus", label: "-", w: 1 },
            { id: "equal", label: "=", w: 1 }, { id: "backspace", label: "Bksp", w: 1.55 }
        ],
        [
            { id: "tab", label: "Tab", w: 1.35 }, { id: "q", label: "Q", w: 1 }, { id: "w", label: "W", w: 1 }, { id: "e", label: "E", w: 1 },
            { id: "r", label: "R", w: 1 }, { id: "t", label: "T", w: 1 }, { id: "y", label: "Y", w: 1 }, { id: "u", label: "U", w: 1 },
            { id: "i", label: "I", w: 1 }, { id: "o", label: "O", w: 1 }, { id: "p", label: "P", w: 1 }, { id: "bracketleft", label: "[", w: 1 },
            { id: "bracketright", label: "]", w: 1 }, { id: "backslash", label: "\\", w: 1.15 }
        ],
        [
            { id: "caps", label: "Caps", w: 1.55 }, { id: "a", label: "A", w: 1 }, { id: "s", label: "S", w: 1 }, { id: "d", label: "D", w: 1 },
            { id: "f", label: "F", w: 1 }, { id: "g", label: "G", w: 1 }, { id: "h", label: "H", w: 1 }, { id: "j", label: "J", w: 1 },
            { id: "k", label: "K", w: 1 }, { id: "l", label: "L", w: 1 }, { id: "semicolon", label: ";", w: 1 }, { id: "apostrophe", label: "'", w: 1 },
            { id: "return", label: "Enter", w: 1.95 }
        ],
        [
            { id: "shift", label: "Shift", w: 1.95 }, { id: "z", label: "Z", w: 1 }, { id: "x", label: "X", w: 1 }, { id: "c", label: "C", w: 1 },
            { id: "v", label: "V", w: 1 }, { id: "b", label: "B", w: 1 }, { id: "n", label: "N", w: 1 }, { id: "m", label: "M", w: 1 },
            { id: "comma", label: ",", w: 1 }, { id: "period", label: ".", w: 1 }, { id: "slash", label: "/", w: 1 },
            { id: "shift", label: "Shift", w: 1.55 }, { id: "up", label: "↑", w: 1.0 }
        ],
        [
            { id: "ctrl", label: "Ctrl", w: 1.35 }, { id: "super", label: "Super", w: 1.35 }, { id: "alt", label: "Alt", w: 1.25 },
            { id: "space", label: "Space", w: 5.2 },
            { id: "alt", label: "Alt", w: 1.15 }, { id: "left", label: "←", w: 1.0 }, { id: "down", label: "↓", w: 1.0 }, { id: "right", label: "→", w: 1.0 }
        ]
    ]

    property bool _submapActive: false

    function _enterSubmap() {
        if (root._submapActive) return;
        root._submapActive = true;
        failsafeTimer.restart();
        Quickshell.execDetached(["hyprctl", "eval", "pcall(hl.dispatch, hl.dsp.submap('dshell_key_capture'))"]);
    }

    function _exitSubmap() {
        failsafeTimer.stop();
        if (!root._submapActive) return;
        root._submapActive = false;
        Quickshell.execDetached(["hyprctl", "eval", "pcall(hl.dispatch, hl.dsp.submap('reset'))"]);
    }

    function _normToken(raw) {
        const s = String(raw || "").trim().toLowerCase();
        if (s === "win" || s === "meta" || s === "mod4") return "super";
        if (s === "control") return "ctrl";
        if (s === "mod1") return "alt";
        if (s === "enter") return "return";
        if (s === "esc") return "escape";
        if (s === "bs") return "backspace";
        return s;
    }

    function _syncCapturedTokens(comboStr) {
        const map = ({});
        const parts = String(comboStr || "").replace(/\+/g, " ").split(/\s+/);
        for (let i = 0; i < parts.length; i++) {
            const t = root._normToken(parts[i]);
            if (t.length > 0) map[t] = true;
        }
        root.capturedTokens = map;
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

    function qtKeyToVisualId(ev) {
        const k = ev.key;
        if (k === Qt.Key_Meta || k === Qt.Key_Super_L || k === Qt.Key_Super_R) return "super";
        if (k === Qt.Key_Control) return "ctrl";
        if (k === Qt.Key_Alt || k === Qt.Key_AltGr) return "alt";
        if (k === Qt.Key_Shift) return "shift";
        if (k === Qt.Key_CapsLock) return "caps";
        if (k === Qt.Key_Escape) return "escape";
        const hk = root.qtKeyToHyprKey(ev);
        return hk ? root._normToken(hk) : "";
    }

    function handleKeyPress(ev) {
        if (cmdField.inputFocus) return;
        ev.accepted = true;
        failsafeTimer.restart();

        const nextLive = Object.assign({}, root.livePressed);
        if (ev.modifiers & Qt.MetaModifier) nextLive["super"] = true;
        if (ev.modifiers & Qt.ControlModifier) nextLive["ctrl"] = true;
        if (ev.modifiers & Qt.AltModifier) nextLive["alt"] = true;
        if (ev.modifiers & Qt.ShiftModifier) nextLive["shift"] = true;
        const vid = root.qtKeyToVisualId(ev);
        if (vid.length > 0) nextLive[vid] = true;
        root.livePressed = nextLive;

        const hk = root.qtKeyToHyprKey(ev);
        if (!hk) return;

        const mods = [];
        if (ev.modifiers & Qt.MetaModifier) mods.push("SUPER");
        if (ev.modifiers & Qt.ControlModifier) mods.push("CTRL");
        if (ev.modifiers & Qt.AltModifier) mods.push("ALT");
        if (ev.modifiers & Qt.ShiftModifier) mods.push("SHIFT");
        const fullCombo = mods.length > 0 ? (mods.join(" + ") + " + " + hk) : hk;
        root.draftCombo = fullCombo;
        root._syncCapturedTokens(fullCombo);
    }

    function handleKeyRelease(ev) {
        if (cmdField.inputFocus) return;
        ev.accepted = true;
        const nextLive = Object.assign({}, root.livePressed);
        const vid = root.qtKeyToVisualId(ev);
        if (vid.length > 0) delete nextLive[vid];
        if (!(ev.modifiers & Qt.MetaModifier)) delete nextLive["super"];
        if (!(ev.modifiers & Qt.ControlModifier)) delete nextLive["ctrl"];
        if (!(ev.modifiers & Qt.AltModifier)) delete nextLive["alt"];
        if (!(ev.modifiers & Qt.ShiftModifier)) delete nextLive["shift"];
        root.livePressed = nextLive;
    }

    onOpenChanged: {
        if (open) {
            root.draftCombo = String(root.initialCombo || "");
            root.draftCommand = String(root.initialCommand || "");
            root.livePressed = ({});
            root._syncCapturedTokens(root.draftCombo);
            if (!dlgPopup.visible) dlgPopup.open();
            root._enterSubmap();
            Qt.callLater(() => keyFocusTarget.forceActiveFocus());
        } else {
            root._exitSubmap();
            root.livePressed = ({});
            if (dlgPopup.visible) dlgPopup.close();
        }
    }

    Component.onDestruction: root._exitSubmap()

    Timer {
        id: failsafeTimer
        interval: 45000
        repeat: false
        onTriggered: root._exitSubmap()
    }

    Popup {
        id: dlgPopup
        parent: Overlay.overlay
        anchors.centerIn: Overlay.overlay
        width: Math.min((Overlay.overlay ? Overlay.overlay.width : 860) - 40, 620)
        implicitHeight: Math.min((Overlay.overlay ? Overlay.overlay.height : 680) - 48, dialogCol.implicitHeight)
        padding: 0
        modal: true
        focus: true
        closePolicy: Popup.CloseOnPressOutside

        onClosed: {
            root._exitSubmap();
            if (root.open) root.cancelled();
        }

        Overlay.modal: Rectangle {
            color: Theme.bgOverlay
        }

        enter: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: Theme.durationNormal; easing.type: Theme.easingDecelerate }
                NumberAnimation { property: "scale"; from: 0.95; to: 1.0; duration: Theme.durationNormal; easing.type: Theme.easingDecelerate }
            }
        }

        exit: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: Theme.durationFast; easing.type: Theme.easingAccelerate }
                NumberAnimation { property: "scale"; from: 1.0; to: 0.97; duration: Theme.durationFast; easing.type: Theme.easingAccelerate }
            }
        }

        background: Rectangle {
            radius: Theme.dialogRadius
            color: Theme.bg1
            border.width: Theme.strokeThin
            border.color: Theme.popupBorderColor
            clip: true
        }

        contentItem: ColumnLayout {
            id: dialogCol
            anchors.fill: parent
            spacing: 0

            // Focus receiver for live key capture (when command input isn't focused)
            Item {
                id: keyFocusTarget
                width: 0; height: 0
                focus: true
                Keys.onPressed: (ev) => root.handleKeyPress(ev)
                Keys.onReleased: (ev) => root.handleKeyRelease(ev)
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.margins: Theme.spaceXL
                spacing: 14

                // Header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    BaseIcon {
                        icon: "keyboard"
                        size: Theme.sf(18)
                        color: Theme.primary
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: root.title
                            color: Theme.fg1
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSubtitle2
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Text {
                            visible: root.subtitle.length > 0
                            Layout.fillWidth: true
                            text: root.subtitle
                            color: Theme.fg3
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            elide: Text.ElideRight
                        }
                    }

                    BaseButton {
                        visible: root.canReset
                        variant: "subtle"
                        size: "xs"
                        icon: "rotate-ccw"
                        label: "Default"
                        onClicked: root.resetRequested()
                    }
                }

                // Captured shortcut readout
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 54
                    radius: Theme.appControlRadius
                    color: Theme.surfaceContainerLow
                    border.width: 1
                    border.color: Object.keys(root.livePressed).length > 0 ? Theme.primary : Theme.outline_variant
                    Behavior on border.color { ColorAnimation { duration: Theme.durationFaster } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        spacing: 10

                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: root.draftCombo.length > 0 ? root.draftCombo : "Press any key combination…"
                            color: root.draftCombo.length > 0 ? Theme.primary : Theme.fg3
                            font.family: root.draftCombo.length > 0 ? Theme.monoFontFamily : Theme.fontFamily
                            font.pixelSize: root.draftCombo.length > 0 ? Theme.sf(15) : Theme.fontSizeSmall
                            font.bold: root.draftCombo.length > 0
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: keyFocusTarget.forceActiveFocus()
                    }
                }

                // Real interactive visual QWERTY keyboard
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: kbCol.implicitHeight + 18
                    radius: Theme.appCardRadius
                    color: Theme.bg2
                    border.width: 1
                    border.color: Theme.stroke2

                    ColumnLayout {
                        id: kbCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 9
                        spacing: 4

                        Repeater {
                            model: root.keyboardRows

                            delegate: RowLayout {
                                id: kbRow
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                spacing: 4

                                Repeater {
                                    model: kbRow.modelData

                                    delegate: Rectangle {
                                        id: keyCap
                                        required property var modelData
                                        readonly property string kid: String(keyCap.modelData.id || "")
                                        readonly property bool isLive: !!(root.livePressed && root.livePressed[keyCap.kid])
                                        readonly property bool isCaptured: !!(root.capturedTokens && root.capturedTokens[keyCap.kid])

                                        Layout.fillWidth: true
                                        Layout.preferredWidth: Math.round(Number(keyCap.modelData.w || 1) * 34)
                                        Layout.preferredHeight: kbRow.index === 0 ? 22 : 28
                                        radius: Theme.radiusSm
                                        scale: keyCap.isLive ? 0.92 : 1.0

                                        color: keyCap.isLive
                                            ? Theme.primary
                                            : (keyCap.isCaptured
                                                ? Theme.alpha(Theme.primary, 0.24)
                                                : Theme.surfaceContainer)
                                        border.width: (keyCap.isLive || keyCap.isCaptured) ? 1.5 : 1
                                        border.color: (keyCap.isLive || keyCap.isCaptured)
                                            ? Theme.primary
                                            : Theme.alpha(Theme.outline_variant, 0.85)

                                        Behavior on scale {
                                            enabled: !Config.reducedMotion
                                            NumberAnimation { duration: 70; easing.type: Easing.OutCubic }
                                        }
                                        Behavior on color {
                                            enabled: !Config.reducedMotion
                                            ColorAnimation { duration: 80 }
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            text: String(keyCap.modelData.label || "")
                                            color: keyCap.isLive
                                                ? Theme.on_primary
                                                : (keyCap.isCaptured ? Theme.primary : Theme.fg2)
                                            font.family: Theme.fontFamily
                                            font.pixelSize: kbRow.index === 0 ? Theme.sf(8) : Theme.sf(9)
                                            font.weight: (keyCap.isLive || keyCap.isCaptured) ? Font.Bold : Font.Medium
                                        }
                                    }
                                }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: keyFocusTarget.forceActiveFocus()
                    }
                }

                // Optional editable command row for exec shortcuts
                ColumnLayout {
                    visible: root.showCommandField
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: "Command"
                        color: Theme.fg2
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.weight: Font.Medium
                    }

                    BaseTextField {
                        id: cmdField
                        Layout.fillWidth: true
                        fieldHeight: 34
                        leadingIcon: "terminal"
                        placeholder: "Shell command to run…"
                        text: root.draftCommand
                        onEdited: (v) => root.draftCommand = v
                        onInputFocusChanged: {
                            if (inputFocus) root._exitSubmap();
                            else if (root.open) root._enterSubmap();
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Theme.stroke2
            }

            // Dialog Footer: Clear | (spacer) | Cancel | Save
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: footerRow.implicitHeight + 24
                color: Theme.bg2

                RowLayout {
                    id: footerRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Theme.spaceXL
                    anchors.rightMargin: Theme.spaceXL
                    spacing: Theme.spaceS

                    BaseButton {
                        variant: "subtle"
                        size: "sm"
                        icon: "trash-2"
                        label: "Clear"
                        onClicked: {
                            root.draftCombo = "";
                            root.capturedTokens = ({});
                            root.livePressed = ({});
                            root.cleared();
                            keyFocusTarget.forceActiveFocus();
                        }
                    }

                    Item { Layout.fillWidth: true }

                    BaseButton {
                        Layout.minimumWidth: 84
                        variant: "elevated"
                        size: "sm"
                        label: "Cancel"
                        onClicked: root.cancelled()
                    }

                    BaseButton {
                        Layout.minimumWidth: 84
                        variant: "primary"
                        size: "sm"
                        icon: "check"
                        label: root.searchOnly ? "Filter" : "Save"
                        enabled: root.searchOnly
                            ? root.draftCombo.length > 0
                            : (root.draftCombo.length > 0 || (root.showCommandField && root.draftCommand.trim().length > 0))
                        onClicked: root.saved(root.draftCombo, root.draftCommand.trim())
                    }
                }
            }
        }
    }
}
