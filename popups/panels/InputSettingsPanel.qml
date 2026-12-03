import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../.."
import ".."

// Modular Input & Devices Settings panel (lazy-loaded inside SettingsCenter).
ColumnLayout {
    id: root

    property string searchQuery: ""
    readonly property string qLower: String(searchQuery || "").trim().toLowerCase()
    readonly property bool filtering: qLower.length > 0

    property string _fetchedKbOptions: ""
    property string _fetchedAccelProfile: ""

    readonly property string currentKbOptions: {
        const ov = HyprSettings.overrides;
        if (ov && ov.hasOwnProperty("input.kb_options")) return String(ov["input.kb_options"] || "");
        return root._fetchedKbOptions;
    }

    readonly property string currentAccelProfile: {
        const ov = HyprSettings.overrides;
        const raw = (ov && ov.hasOwnProperty("input.accel_profile"))
            ? String(ov["input.accel_profile"] || "")
            : root._fetchedAccelProfile;
        const clean = raw.trim().toLowerCase();
        return clean === "flat" ? "flat" : "adaptive";
    }

    readonly property var kbOptionPresets: [
        { token: "caps:escape",          label: "Caps → Esc" },
        { token: "ctrl:nocaps",          label: "Caps → Ctrl" },
        { token: "compose:ralt",         label: "RAlt Compose" },
        { token: "grp:alt_shift_toggle", label: "Alt+Shift Layout" }
    ]

    spacing: 14

    function matchCard(keywords) {
        if (!filtering) return true;
        return String(keywords || "").toLowerCase().indexOf(qLower) >= 0;
    }

    function kbOptionTokens() {
        return String(root.currentKbOptions || "")
            .split(",")
            .map(s => s.trim())
            .filter(s => s.length > 0);
    }

    function hasKbOption(token) {
        return kbOptionTokens().indexOf(String(token || "").trim()) >= 0;
    }

    function toggleKbOption(token) {
        const tok = String(token || "").trim();
        if (!tok) return;
        const cur = kbOptionTokens();
        const idx = cur.indexOf(tok);
        if (idx >= 0) cur.splice(idx, 1);
        else cur.push(tok);
        const joined = cur.join(",");
        root._fetchedKbOptions = joined;
        HyprSettings.setHypr("input.kb_options", joined, "Keyboard options");
    }

    function applyCustomKbLayout(raw) {
        const clean = String(raw || "").trim();
        if (!clean) return;
        HyprSettings.setHypr("input.kb_layout", clean, "Keyboard layout");
    }

    function applyCustomKbOptions(raw) {
        const clean = String(raw || "")
            .split(",")
            .map(s => s.trim())
            .filter(s => s.length > 0)
            .join(",");
        root._fetchedKbOptions = clean;
        HyprSettings.setHypr("input.kb_options", clean, "Keyboard options");
    }

    Process {
        id: extraInputProc
        command: [
            "sh", "-c",
            "printf '%s\\n%s\\n' " +
            "\"$(hyprctl getoption input:kb_options -j 2>/dev/null)\" " +
            "\"$(hyprctl getoption input:accel_profile -j 2>/dev/null)\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").split(/\r?\n/);
                function parseOpt(line) {
                    try {
                        const d = JSON.parse(String(line || "{}"));
                        const s = String(d.str || "").trim();
                        return s === "[[EMPTY]]" ? "" : s;
                    } catch (e) { return ""; }
                }
                if (lines.length >= 1) root._fetchedKbOptions = parseOpt(lines[0]);
                if (lines.length >= 2) root._fetchedAccelProfile = parseOpt(lines[1]);
            }
        }
    }

    Component.onCompleted: extraInputProc.running = true

    SettingCard {
        visible: root.matchCard("input keyboard layout xkb custom options caps escape ctrl nocaps compose ralt grp alt shift toggle repeat rate delay")
        heading: "KEYBOARD"

        SettingChoiceRow {
            title: "Keyboard layout"
            subtitle: "Quick XKB presets or enter any custom layout below"
            currentValue: HyprSettings.kbLayout
            choices: [
                { label: "US", value: "us" },
                { label: "UK", value: "gb" },
                { label: "DE", value: "de" },
                { label: "FR", value: "fr" }
            ]
            onPicked: (v) => HyprSettings.setHypr("input.kb_layout", v, "Keyboard layout")
        }

        // Custom XKB keyboard layout input (supports multi-layouts like "us,de" or variants)
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "Custom XKB"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                radius: Config.cornerRadius
                color: Theme.background
                border.width: 1
                border.color: kbLayoutIn.activeFocus ? Theme.primary : Theme.outline_variant

                TextInput {
                    id: kbLayoutIn
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    selectByMouse: true
                    color: Theme.foreground
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.on_primary
                    font.family: Theme.fontFamily; font.pixelSize: 11
                    Component.onCompleted: text = HyprSettings.kbLayout
                    Connections {
                        target: HyprSettings
                        function onKbLayoutChanged() {
                            if (!kbLayoutIn.activeFocus) kbLayoutIn.text = HyprSettings.kbLayout;
                        }
                    }
                    Keys.onReturnPressed: root.applyCustomKbLayout(text)

                    Text {
                        visible: !kbLayoutIn.text
                        anchors.verticalCenter: parent.verticalCenter
                        text: "e.g. us, gb, us,de, dvorak, za…"
                        color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 10
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 58
                Layout.preferredHeight: 28
                radius: Config.cornerRadius
                readonly property bool canApply: kbLayoutIn.text.trim().length > 0 && kbLayoutIn.text.trim() !== HyprSettings.kbLayout
                color: canApply ? (applyLayM.containsMouse ? Qt.lighter(Theme.primary, 1.08) : Theme.primary) : Theme.surface
                border.width: 1
                border.color: canApply ? Theme.primary : Theme.outline_variant

                Text {
                    anchors.centerIn: parent; text: "Apply"
                    color: parent.canApply ? Theme.on_primary : Theme.outline
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                }

                MouseArea {
                    id: applyLayM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.applyCustomKbLayout(kbLayoutIn.text)
                }
            }
        }

        Divider {}

        // XKB Options (caps:escape, ctrl:nocaps, compose:ralt, grp:alt_shift_toggle + custom)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: "XKB options (kb_options)"
                    color: Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                }
                Text {
                    text: "Toggle modifier remaps, compose key, or layout switch shortcuts"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily; font.pixelSize: 10
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: root.kbOptionPresets
                    delegate: Rectangle {
                        id: optChip
                        required property var modelData
                        readonly property bool active: root.hasKbOption(modelData.token)

                        width: optLbl.implicitWidth + 16
                        height: 26
                        radius: Config.cornerRadius
                        color: active ? Theme.primary : (optM.containsMouse ? Theme.surface_variant : Theme.surface)
                        border.width: 1
                        border.color: active ? Theme.primary : Theme.outline_variant

                        Text {
                            id: optLbl
                            anchors.centerIn: parent
                            text: optChip.modelData.label + " (" + optChip.modelData.token + ")"
                            color: optChip.active ? Theme.on_primary : Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: optChip.active
                        }

                        MouseArea {
                            id: optM
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleKbOption(optChip.modelData.token)
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    radius: Config.cornerRadius
                    color: Theme.background
                    border.width: 1
                    border.color: kbOptsIn.activeFocus ? Theme.primary : Theme.outline_variant

                    TextInput {
                        id: kbOptsIn
                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        selectByMouse: true
                        color: Theme.foreground
                        selectionColor: Theme.primary
                        selectedTextColor: Theme.on_primary
                        font.family: Theme.fontFamily; font.pixelSize: 11
                        Component.onCompleted: text = root.currentKbOptions
                        Connections {
                            target: root
                            function onCurrentKbOptionsChanged() {
                                if (!kbOptsIn.activeFocus) kbOptsIn.text = root.currentKbOptions;
                            }
                        }
                        Keys.onReturnPressed: root.applyCustomKbOptions(text)

                        Text {
                            visible: !kbOptsIn.text
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Custom kb_options (comma-separated, e.g. caps:escape,compose:ralt)…"
                            color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 10
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 58
                    Layout.preferredHeight: 28
                    radius: Config.cornerRadius
                    readonly property bool dirty: kbOptsIn.text.trim() !== root.currentKbOptions
                    color: dirty ? (applyOptM.containsMouse ? Qt.lighter(Theme.primary, 1.08) : Theme.primary) : Theme.surface
                    border.width: 1
                    border.color: dirty ? Theme.primary : Theme.outline_variant

                    Text {
                        anchors.centerIn: parent; text: "Apply"
                        color: parent.dirty ? Theme.on_primary : Theme.outline
                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                    }

                    MouseArea {
                        id: applyOptM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root.applyCustomKbOptions(kbOptsIn.text)
                    }
                }
            }
        }

        Divider {}
        SettingStepperRow {
            title: "Key repeat rate"
            subtitle: "Repeats per second when holding a key"
            value: HyprSettings.repeatRate; minVal: 15; maxVal: 60; step: 5; suffix: "/s"
            onChanged: (v) => HyprSettings.setHypr("input.repeat_rate", v, "Repeat rate")
        }
        Divider {}
        SettingStepperRow {
            title: "Key repeat delay"
            subtitle: "Delay before key repeat starts"
            value: HyprSettings.repeatDelay; minVal: 150; maxVal: 800; step: 50; suffix: "ms"
            onChanged: (v) => HyprSettings.setHypr("input.repeat_delay", v, "Repeat delay")
        }
    }

    SettingCard {
        visible: root.matchCard("input mouse pointer sensitivity acceleration profile adaptive flat follow focus touchpad natural scroll tap click")
        heading: "POINTER & TOUCHPAD"

        SettingChoiceRow {
            title: "Focus follows mouse"
            subtitle: "How pointer hover changes active window focus"
            currentValue: HyprSettings.followMouse
            choices: [
                { label: "Click",  value: 0 },
                { label: "Hover",  value: 1 },
                { label: "Strict", value: 2 }
            ]
            onPicked: (v) => HyprSettings.setHypr("input.follow_mouse", v, "Follow mouse")
        }
        Divider {}
        SettingChoiceRow {
            title: "Acceleration profile"
            subtitle: "Adaptive scales pointer speed; Flat uses raw 1:1 tracking"
            currentValue: root.currentAccelProfile
            choices: [
                { label: "Adaptive", value: "adaptive" },
                { label: "Flat",     value: "flat" }
            ]
            onPicked: (v) => {
                root._fetchedAccelProfile = String(v);
                HyprSettings.setHypr("input.accel_profile", String(v), "Acceleration profile");
            }
        }
        Divider {}
        SettingStepperRow {
            title: "Pointer sensitivity"
            subtitle: "Acceleration offset (-1.0 to +1.0)"
            value: HyprSettings.sensitivity; minVal: -1.0; maxVal: 1.0; step: 0.1; decimals: 1
            onChanged: (v) => HyprSettings.setHypr("input.sensitivity", v, "Pointer sensitivity")
        }
        Divider {}
        SettingToggleRow {
            title: "Touchpad natural scrolling"
            subtitle: "Content follows finger direction"
            checked: HyprSettings.naturalScroll
            onToggled: HyprSettings.setHypr("input.touchpad.natural_scroll", !HyprSettings.naturalScroll, "Natural scroll")
        }
        Divider {}
        SettingToggleRow {
            title: "Touchpad tap-to-click"
            subtitle: "Single tap acts as left click"
            checked: HyprSettings.tapToClick
            onToggled: HyprSettings.setHypr("input.touchpad.tap_to_click", !HyprSettings.tapToClick, "Tap to click")
        }
    }
}
