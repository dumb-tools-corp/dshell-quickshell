import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../popups"
import ".."

// GNOME / Base UI Keyboard preferences pane.
// Features visual schematic keyboard layout cards (selectable like Scroll Direction),
// plus Key Repeat sliders and NumLock startup toggle. XKB Key Remapping lives in Keyboard Shortcuts.
ColumnLayout {
    id: root

    property string highlightedItemId: ""

    readonly property var keyboardLayouts: [
        {
            id: "us",
            title: "US (QWERTY)",
            subtitle: "ANSI · Standard English",
            rows: [
                ["1","2","3","4","5","6","7","8","9","0","-","="],
                ["Q","W","E","R","T","Y","U","I","O","P","[","]"],
                ["A","S","D","F","G","H","J","K","L",";","'"],
                ["Z","X","C","V","B","N","M",",",".","/"]
            ],
            accentKeys: ["Q","W","E","R","T","Y"]
        },
        {
            id: "gb",
            title: "UK (QWERTY)",
            subtitle: "ISO · British English (£ / @)",
            rows: [
                ["1","2","£","4","5","6","7","8","9","0","-","="],
                ["Q","W","E","R","T","Y","U","I","O","P","[","]"],
                ["A","S","D","F","G","H","J","K","L",";","#"],
                ["\\","Z","X","C","V","B","N","M",",",".","/"]
            ],
            accentKeys: ["£","#","\\"]
        }
    ]

    readonly property string currentLayout: String(HyprSettings.kbLayout || "us").trim().toLowerCase()

    // ---- IME probe state (Fcitx5 / IBus) ----
    property bool imeProbed: false
    property bool fcitx5Installed: false
    property bool ibusInstalled: false
    property string activeImeFramework: ""
    property string activeImeEngine: ""

    readonly property string imeStatusBadge: {
        if (!root.imeProbed) return "Checking…";
        if (root.activeImeFramework.length > 0) return "Active";
        if (root.fcitx5Installed || root.ibusInstalled) return "Installed";
        return "Not installed";
    }

    readonly property string imeSupportingText: {
        if (!root.imeProbed) return "Checking Fcitx5 and IBus availability…";
        if (root.activeImeFramework.length > 0) {
            return root.activeImeFramework + " running"
                + (root.activeImeEngine.length > 0 ? (" · Engine: " + root.activeImeEngine) : "");
        }
        const avail = [];
        if (root.fcitx5Installed) avail.push("Fcitx5");
        if (root.ibusInstalled) avail.push("IBus");
        if (avail.length > 0) return avail.join(" & ") + " installed · No active IME daemon detected";
        return "Neither Fcitx5 nor IBus found · Arch install: sudo pacman -S fcitx5";
    }

    function probeIme() {
        if (imeProbeProc.running) return;
        imeProbeProc.running = true;
    }

    Process {
        id: imeProbeProc
        command: [
            "sh", "-c",
            "fc=0; ib=0; fw=''; eng=''; "
            + "command -v fcitx5 >/dev/null 2>&1 && fc=1; "
            + "command -v ibus >/dev/null 2>&1 && ib=1; "
            + "if [ \"$fc\" = 1 ] && pgrep -x fcitx5 >/dev/null 2>&1; then "
            + "  fw='Fcitx5'; eng=$(fcitx5-remote -n 2>/dev/null || true); "
            + "elif [ \"$ib\" = 1 ] && pgrep -x ibus-daemon >/dev/null 2>&1; then "
            + "  fw='IBus'; eng=$(ibus engine 2>/dev/null || true); "
            + "fi; "
            + "printf '%s|%s|%s|%s\\n' \"$fc\" \"$ib\" \"$fw\" \"$eng\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const line = String(text || "").trim().split(/\r?\n/)[0] || "";
                const parts = line.split("|");
                root.fcitx5Installed = parts[0] === "1";
                root.ibusInstalled = parts[1] === "1";
                root.activeImeFramework = String(parts[2] || "").trim();
                root.activeImeEngine = String(parts[3] || "").trim();
                root.imeProbed = true;
            }
        }
    }

    Component.onCompleted: root.probeIme()

    spacing: 20

    // =========================================================================
    // SECTION 1: VISUAL KEYBOARD LAYOUT SELECTOR
    // =========================================================================
    ColumnLayout {
        objectName: "setting-item:kb_layout"
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 4
            text: "Keyboard Layout"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        BaseCard {
            variant: "outlined"
            padding: 16
            spacing: 14

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 12
                rowSpacing: 14

                Repeater {
                    model: root.keyboardLayouts
                    delegate: KeyboardSchematicCard {
                        required property var modelData
                        Layout.fillWidth: true
                        title: modelData.title
                        subtitle: modelData.subtitle
                        rows: modelData.rows
                        accentKeys: modelData.accentKeys
                        selected: root.currentLayout === modelData.id
                        onClicked: HyprSettings.setHypr("input.kb_layout", modelData.id, "Keyboard Layout")
                    }
                }
            }
        }
    }

    // =========================================================================
    // SECTION 2: KEY REPEAT
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 4
            text: "Key Repeat"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            BaseListItem {
                objectName: "setting-item:repeat_rate"
                position: "first"
                showDivider: true
                headline: "Repeat Speed"
                supportingText: "Characters per second when holding a key"
                selected: root.highlightedItemId === "repeat_rate"

                RowLayout {
                    spacing: 8

                    BaseSlider {
                        Layout.preferredWidth: 148
                        minValue: 10
                        maxValue: 80
                        stepSize: 5
                        value: Number(HyprSettings.repeatRate) || 25
                        showValueBubble: true
                        valueLabel: Math.round(Number(HyprSettings.repeatRate) || 25) + "/s"
                        accessibleName: "Key repeat speed"
                        onMoved: (v) => HyprSettings.setHypr("input.repeat_rate", Math.round(v), "Repeat Speed")
                    }

                    Rectangle {
                        Layout.preferredWidth: 46
                        Layout.preferredHeight: 26
                        radius: Theme.windowRounding
                        color: Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: Theme.outline_variant
                        Text {
                            anchors.centerIn: parent
                            text: Math.round(Number(HyprSettings.repeatRate) || 25) + "/s"
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                        }
                    }
                }
            }

            BaseListItem {
                objectName: "setting-item:repeat_delay"
                position: "last"
                showDivider: false
                headline: "Repeat Delay"
                supportingText: "Milliseconds before a held key begins repeating"
                selected: root.highlightedItemId === "repeat_delay"

                RowLayout {
                    spacing: 8

                    BaseSlider {
                        Layout.preferredWidth: 148
                        minValue: 150
                        maxValue: 1000
                        stepSize: 50
                        value: Number(HyprSettings.repeatDelay) || 600
                        showValueBubble: true
                        valueLabel: Math.round(Number(HyprSettings.repeatDelay) || 600) + "ms"
                        accessibleName: "Key repeat delay"
                        onMoved: (v) => HyprSettings.setHypr("input.repeat_delay", Math.round(v), "Repeat Delay")
                    }

                    Rectangle {
                        Layout.preferredWidth: 54
                        Layout.preferredHeight: 26
                        radius: Theme.windowRounding
                        color: Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: Theme.outline_variant
                        Text {
                            anchors.centerIn: parent
                            text: Math.round(Number(HyprSettings.repeatDelay) || 600) + "ms"
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // SECTION 3: STARTUP
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 4
            text: "Startup"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        BaseListItem {
            objectName: "setting-item:numlock"
            position: "single"
            headline: "NumLock on Startup"
            supportingText: "Enable NumLock automatically at session start"
            selected: root.highlightedItemId === "numlock"

            BaseSwitch {
                checked: HyprSettings.numlockByDefault
                onToggled: HyprSettings.setHypr("input.numlock_by_default", !HyprSettings.numlockByDefault, "NumLock on Startup")
            }
        }
    }

    // =========================================================================
    // SECTION 4: INPUT METHOD (IME) & TYPING TOOLS
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 4
            text: "Input Method (IME) & Typing Tools"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            BaseListItem {
                objectName: "setting-item:ime_status"
                position: "first"
                showDivider: true
                leadingIcon: "languages"
                leadingIconBadge: true
                headline: "Input Method Framework (Fcitx5 / IBus)"
                supportingText: root.imeSupportingText
                selected: root.highlightedItemId === "ime_status"

                RowLayout {
                    spacing: 8

                    Rectangle {
                        implicitWidth: imeBadgeLbl.implicitWidth + 14
                        implicitHeight: 24
                        radius: Theme.radiusPill
                        color: root.activeImeFramework.length > 0
                            ? Theme.alpha(Theme.primary, 0.16)
                            : Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: root.activeImeFramework.length > 0
                            ? Theme.alpha(Theme.primary, 0.45)
                            : Theme.outline_variant

                        Text {
                            id: imeBadgeLbl
                            anchors.centerIn: parent
                            text: root.imeStatusBadge
                            color: root.activeImeFramework.length > 0 ? Theme.primary : Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                        }
                    }

                    BaseButton {
                        variant: "outlined"
                        size: "xs"
                        icon: "refresh-cw"
                        label: "Refresh"
                        enabled: !imeProbeProc.running
                        accessibleName: "Refresh input method status"
                        onClicked: root.probeIme()
                    }
                }
            }

            BaseListItem {
                objectName: "setting-item:osk_tool"
                position: "middle"
                showDivider: true
                leadingIcon: "keyboard"
                leadingIconBadge: true
                headline: "On-Screen Keyboard"
                supportingText: "Virtual keyboard overlay for touch or pointer input · IPC: quickshell ipc call osk toggle"
                selected: root.highlightedItemId === "osk_tool"

                BaseButton {
                    variant: "tonal"
                    size: "xs"
                    icon: "keyboard"
                    label: "Toggle OSK"
                    accessibleName: "Toggle on-screen keyboard"
                    onClicked: Quickshell.execDetached(["quickshell", "ipc", "call", "osk", "toggle"])
                }
            }

            BaseListItem {
                objectName: "setting-item:accent_picker"
                position: "last"
                showDivider: false
                leadingIcon: "globe"
                leadingIconBadge: true
                headline: "Accent & Special Character Picker"
                supportingText: "Pick diacritics, currency, and typographic symbols · IPC: quickshell ipc call accent toggle"
                selected: root.highlightedItemId === "accent_picker"

                BaseButton {
                    variant: "tonal"
                    size: "xs"
                    icon: "globe"
                    label: "Open Picker"
                    accessibleName: "Open accent and special character picker"
                    onClicked: Quickshell.execDetached(["quickshell", "ipc", "call", "accent", "toggle"])
                }
            }
        }
    }

    // =========================================================================
    // VISUAL KEYBOARD SCHEMATIC CARD (matches ScrollSchematicCard aesthetic)
    // =========================================================================
    component KeyboardSchematicCard: ColumnLayout {
        id: kbCard
        property string title: ""
        property string subtitle: ""
        property var rows: []
        property var accentKeys: []
        property bool selected: false
        signal clicked()

        spacing: 8

        function isAccentKey(lbl) {
            return Array.isArray(kbCard.accentKeys) && kbCard.accentKeys.indexOf(String(lbl)) >= 0;
        }

        // Miniature physical keyboard preview box
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 132
            radius: Theme.appCardRadius
            color: kbCard.selected
                ? Theme.alpha(Theme.primaryContainer, 0.45)
                : (kbCardM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow)
            border.width: kbCard.selected ? 2 : 1
            border.color: kbCard.selected ? Theme.primary : Theme.outline_variant

            // Keyboard chassis
            Rectangle {
                anchors.centerIn: parent
                width: Math.min(parent.width - 24, 248)
                height: 102
                radius: Theme.shapeExtraSmall
                color: Theme.background
                border.width: 1.5
                border.color: kbCard.selected ? Theme.primary : Theme.outline

                Column {
                    anchors.centerIn: parent
                    spacing: 3

                    // 4 key rows
                    Repeater {
                        model: kbCard.rows
                        delegate: Row {
                            id: keyRow
                            required property var modelData
                            required property int index
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 2

                            // Left modifier stub on rows 1..3 for authentic keyboard stagger
                            Rectangle {
                                visible: keyRow.index > 0
                                width: keyRow.index === 1 ? 14 : (keyRow.index === 2 ? 18 : 22)
                                height: 15
                                radius: Theme.appControlRadius
                                color: Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: Theme.alpha(Theme.outline_variant, 0.8)
                            }

                            Repeater {
                                model: keyRow.modelData
                                delegate: Rectangle {
                                    id: keycap
                                    required property string modelData
                                    readonly property bool accented: kbCard.isAccentKey(modelData)
                                    width: 15
                                    height: 15
                                    radius: Theme.appControlRadius
                                    color: keycap.accented
                                        ? (kbCard.selected ? Theme.primary : Theme.primaryContainer)
                                        : Theme.surfaceContainer
                                    border.width: 1
                                    border.color: keycap.accented
                                        ? Theme.primary
                                        : Theme.alpha(Theme.outline_variant, 0.85)

                                    Text {
                                        anchors.centerIn: parent
                                        text: keycap.modelData
                                        color: keycap.accented
                                            ? (kbCard.selected ? Theme.on_primary : Theme.primary)
                                            : Theme.foreground
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 8
                                        font.bold: keycap.accented
                                    }
                                }
                            }

                            // Right Enter / Shift stub on rows 2..3
                            Rectangle {
                                visible: keyRow.index >= 2
                                width: keyRow.index === 2 ? 18 : 22
                                height: 15
                                radius: Theme.appControlRadius
                                color: Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: Theme.alpha(Theme.outline_variant, 0.8)
                            }
                        }
                    }

                    // Bottom row (Ctrl · Super · Alt · Spacebar · Alt · Ctrl)
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 3

                        Rectangle { width: 20; height: 13; radius: Theme.appControlRadius; color: Theme.surfaceContainerHigh; border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.8) }
                        Rectangle { width: 16; height: 13; radius: Theme.appControlRadius; color: Theme.surfaceContainerHigh; border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.8) }
                        Rectangle { width: 16; height: 13; radius: Theme.appControlRadius; color: Theme.surfaceContainerHigh; border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.8) }
                        Rectangle {
                            width: 96
                            height: 13
                            radius: Theme.appControlRadius
                            color: kbCard.selected ? Theme.alpha(Theme.primary, 0.25) : Theme.surfaceContainer
                            border.width: 1
                            border.color: kbCard.selected ? Theme.primary : Theme.alpha(Theme.outline_variant, 0.85)
                        }
                        Rectangle { width: 16; height: 13; radius: Theme.appControlRadius; color: Theme.surfaceContainerHigh; border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.8) }
                        Rectangle { width: 20; height: 13; radius: Theme.appControlRadius; color: Theme.surfaceContainerHigh; border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.8) }
                    }
                }
            }

            MouseArea {
                id: kbCardM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: kbCard.clicked()
            }
        }

        // Radio button + title + subtitle row below preview
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            BaseRadioButton {
                checked: kbCard.selected
                onClicked: kbCard.clicked()
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: kbCard.title
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: kbCard.selected
                }

                Text {
                    Layout.fillWidth: true
                    text: kbCard.subtitle
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    elide: Text.ElideRight
                }
            }
        }

        TapHandler {
            onTapped: kbCard.clicked()
        }
    }
}
