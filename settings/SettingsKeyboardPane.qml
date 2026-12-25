import QtQuick
import QtQuick.Layouts
import "../popups"
import ".."

// GNOME / Material 3 Expressive Keyboard preferences pane.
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
        },
        {
            id: "de",
            title: "German (QWERTZ)",
            subtitle: "ISO · Z/Y swapped, Ü Ö Ä",
            rows: [
                ["1","2","3","4","5","6","7","8","9","0","ß","´"],
                ["Q","W","E","R","T","Z","U","I","O","P","Ü","+"],
                ["A","S","D","F","G","H","J","K","L","Ö","Ä"],
                ["Y","X","C","V","B","N","M",",",".","-"]
            ],
            accentKeys: ["Z","Y","Ü","Ö","Ä","ß"]
        },
        {
            id: "fr",
            title: "French (AZERTY)",
            subtitle: "ISO · A/Z/Q/W/M layout",
            rows: [
                ["&","é","\"","'","(","-","è","_","ç","à",")","="],
                ["A","Z","E","R","T","Y","U","I","O","P","^","$"],
                ["Q","S","D","F","G","H","J","K","L","M","ù"],
                ["W","X","C","V","B","N",",",";",":","!"]
            ],
            accentKeys: ["A","Z","Q","W","M"]
        },
        {
            id: "es",
            title: "Spanish (QWERTY)",
            subtitle: "ISO · Ñ and ¡ / ¿",
            rows: [
                ["1","2","3","4","5","6","7","8","9","0","'","¡"],
                ["Q","W","E","R","T","Y","U","I","O","P","`","+"],
                ["A","S","D","F","G","H","J","K","L","Ñ","´"],
                ["Z","X","C","V","B","N","M",",",".","-"]
            ],
            accentKeys: ["Ñ","¡"]
        },
        {
            id: "it",
            title: "Italian (QWERTY)",
            subtitle: "ISO · È Ò À Ù accents",
            rows: [
                ["1","2","3","4","5","6","7","8","9","0","'","ì"],
                ["Q","W","E","R","T","Y","U","I","O","P","è","+"],
                ["A","S","D","F","G","H","J","K","L","ò","à"],
                ["Z","X","C","V","B","N","M",",",".","-"]
            ],
            accentKeys: ["è","ò","à","ì"]
        }
    ]

    readonly property string currentLayout: String(HyprSettings.kbLayout || "us").trim().toLowerCase()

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

        M3Card {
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

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.outline_variant
            }

            // Custom / Multi-layout input (e.g. "us,de")
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: false
                    spacing: 1
                    Text {
                        text: "Custom / Multi-Layout"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                    }
                    Text {
                        text: "Comma-separated XKB codes (e.g. us,de)"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                    }
                }

                Item { Layout.fillWidth: true }

                M3TextField {
                    id: customLayoutIn
                    Layout.fillWidth: false
                    Layout.preferredWidth: 140
                    fieldHeight: 32
                    text: HyprSettings.kbLayout
                    placeholder: "us"
                    onAccepted: {
                        const v = text.trim().toLowerCase();
                        if (v.length > 0) HyprSettings.setHypr("input.kb_layout", v, "Keyboard Layout");
                    }
                }

                M3Button {
                    variant: "tonal"
                    size: "xs"
                    label: "Apply"
                    enabled: customLayoutIn.text.trim().length > 0
                        && customLayoutIn.text.trim().toLowerCase() !== root.currentLayout
                    onClicked: {
                        const v = customLayoutIn.text.trim().toLowerCase();
                        if (v.length > 0) HyprSettings.setHypr("input.kb_layout", v, "Keyboard Layout");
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
            spacing: Theme.listGap

            M3ListItem {
                objectName: "setting-item:repeat_rate"
                position: "first"
                showDivider: true
                headline: "Repeat Speed"
                supportingText: "Characters per second when holding a key"
                selected: root.highlightedItemId === "repeat_rate"

                RowLayout {
                    spacing: 8

                    M3Slider {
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
                        radius: Theme.radiusPill
                        color: Theme.surfaceContainerHigh
                        border.width: Theme.expressive ? 0 : 1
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

            M3ListItem {
                objectName: "setting-item:repeat_delay"
                position: "last"
                showDivider: false
                headline: "Repeat Delay"
                supportingText: "Milliseconds before a held key begins repeating"
                selected: root.highlightedItemId === "repeat_delay"

                RowLayout {
                    spacing: 8

                    M3Slider {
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
                        radius: Theme.radiusPill
                        color: Theme.surfaceContainerHigh
                        border.width: Theme.expressive ? 0 : 1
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

        M3ListItem {
            objectName: "setting-item:numlock"
            position: "single"
            headline: "NumLock on Startup"
            supportingText: "Enable NumLock automatically at session start"
            selected: root.highlightedItemId === "numlock"

            ToggleSwitch {
                checked: HyprSettings.numlockByDefault
                onToggled: HyprSettings.setHypr("input.numlock_by_default", !HyprSettings.numlockByDefault, "NumLock on Startup")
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
            radius: Theme.cardRadius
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
                                radius: Theme.controlRadius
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
                                    radius: Theme.controlRadius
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
                                radius: Theme.controlRadius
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

                        Rectangle { width: 20; height: 13; radius: Theme.controlRadius; color: Theme.surfaceContainerHigh; border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.8) }
                        Rectangle { width: 16; height: 13; radius: Theme.controlRadius; color: Theme.surfaceContainerHigh; border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.8) }
                        Rectangle { width: 16; height: 13; radius: Theme.controlRadius; color: Theme.surfaceContainerHigh; border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.8) }
                        Rectangle {
                            width: 96
                            height: 13
                            radius: Theme.controlRadius
                            color: kbCard.selected ? Theme.alpha(Theme.primary, 0.25) : Theme.surfaceContainer
                            border.width: 1
                            border.color: kbCard.selected ? Theme.primary : Theme.alpha(Theme.outline_variant, 0.85)
                        }
                        Rectangle { width: 16; height: 13; radius: Theme.controlRadius; color: Theme.surfaceContainerHigh; border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.8) }
                        Rectangle { width: 20; height: 13; radius: Theme.controlRadius; color: Theme.surfaceContainerHigh; border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.8) }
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

            M3RadioButton {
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
