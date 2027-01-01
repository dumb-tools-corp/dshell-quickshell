import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

// macOS-style accent / diacritics & special character picker overlay.
// Opens with Exclusive keyboard focus so digits 1–9 (0 = 10th), Tab, Left/Right,
// Enter and Escape respond instantaneously. On insert the overlay hides FIRST so
// focus returns to the previously focused window, then `wtype` types the glyph 40ms later.
// IPC contract: quickshell ipc call accent toggle | open | close
Scope {
    id: root

    property bool open: false
    property string activeTab: "accents"   // "accents" | "math" | "currency" | "punctuation"
    property string baseChar: "a"
    property bool upperCase: false
    property int selectedIndex: 0
    property string pendingChar: ""

    readonly property var targetScreen: ShellState.focusedScreen
        || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)

    readonly property var accentMap: ({
        "a": ["à", "á", "â", "ä", "ã", "å", "æ", "ā"],
        "e": ["è", "é", "ê", "ë", "ē", "ė", "ę", "ě"],
        "i": ["ì", "í", "î", "ï", "ī", "į", "ĩ"],
        "o": ["ò", "ó", "ô", "ö", "õ", "ø", "ō", "ő"],
        "u": ["ù", "ú", "û", "ü", "ū", "ű", "ų"],
        "c": ["ç", "ć", "ĉ", "ċ", "č"],
        "n": ["ñ", "ń", "ň", "ņ"],
        "s": ["ś", "š", "ş", "ß"],
        "y": ["ý", "ÿ", "ŷ"],
        "z": ["ź", "ż", "ž"],
        "d": ["ď", "đ", "ð"],
        "l": ["ł", "ĺ", "ľ", "ļ"],
        "r": ["ř", "ŕ"],
        "t": ["ť", "ţ", "ŧ"]
    })

    readonly property var baseLetters: ["a", "e", "i", "o", "u", "c", "n", "s", "y", "z", "d", "l", "r", "t"]

    readonly property var tabs: [
        { id: "accents", label: "Accents", icon: "languages" },
        { id: "math", label: "Math", icon: "calculator" },
        { id: "currency", label: "Currency", icon: "scale" },
        { id: "punctuation", label: "Punctuation", icon: "quote" }
    ]

    readonly property var mathChars: ["±", "×", "÷", "≠", "≈", "≤", "≥", "∞", "√", "π"]
    readonly property var currencyChars: ["€", "£", "¥", "₹", "¢", "₿"]
    readonly property var punctuationChars: ["—", "–", "…", "«", "»", "“", "”", "•", "§", "°"]

    readonly property var currentChars: {
        if (root.activeTab === "accents") {
            const list = root.accentMap[root.baseChar];
            return Array.isArray(list) ? list : [];
        }
        if (root.activeTab === "math") return root.mathChars;
        if (root.activeTab === "currency") return root.currencyChars;
        return root.punctuationChars;
    }

    readonly property var displayChars: {
        const src = root.currentChars;
        if (root.activeTab !== "accents" || !root.upperCase) return src;
        const out = [];
        for (let i = 0; i < src.length; i++) {
            const c = String(src[i] || "");
            out.push(c === "ß" ? "ẞ" : c.toUpperCase());
        }
        return out;
    }

    readonly property string activeTabTitle: {
        for (let i = 0; i < root.tabs.length; i++) {
            if (root.tabs[i].id === root.activeTab) return root.tabs[i].label;
        }
        return "Characters";
    }

    function openPicker() {
        if (!root.accentMap.hasOwnProperty(root.baseChar)) root.baseChar = "a";
        root.selectedIndex = 0;
        root.open = true;
    }

    function openForChar(baseChar) {
        const raw = String(baseChar || "");
        const low = raw.toLowerCase();
        if (root.accentMap.hasOwnProperty(low)) {
            root.baseChar = low;
            root.upperCase = raw.length > 0 && raw !== low && raw === raw.toUpperCase();
            root.activeTab = "accents";
        } else if (raw.length > 0) {
            root.activeTab = "punctuation";
        }
        root.selectedIndex = 0;
        root.open = true;
    }

    function toggle() {
        if (root.open) root.close();
        else root.openPicker();
    }

    function close() {
        root.open = false;
    }

    function insertChar(ch) {
        const s = String(ch || "");
        if (s.length === 0) return;
        root.pendingChar = s;
        root.close();
        insertTimer.restart();
    }

    function cycleTab(delta) {
        const n = root.tabs.length;
        if (n <= 0) return;
        let idx = 0;
        for (let i = 0; i < n; i++) {
            if (root.tabs[i].id === root.activeTab) {
                idx = i;
                break;
            }
        }
        const next = ((idx + delta) % n + n) % n;
        root.activeTab = String(root.tabs[next].id);
        root.selectedIndex = 0;
    }

    function cycleBase(delta) {
        const n = root.baseLetters.length;
        if (n <= 0) return;
        let idx = Math.max(0, root.baseLetters.indexOf(root.baseChar));
        const next = ((idx + delta) % n + n) % n;
        root.baseChar = String(root.baseLetters[next]);
        root.selectedIndex = 0;
    }

    function selectGlyph(delta) {
        const n = root.displayChars.length;
        if (n <= 0) return;
        root.selectedIndex = ((root.selectedIndex + delta) % n + n) % n;
    }

    function pickDigit(d) {
        const idx = d === 0 ? 9 : d - 1;
        const chars = root.displayChars;
        if (idx >= 0 && idx < chars.length) root.insertChar(chars[idx]);
    }

    function handleKeyEvent(ev) {
        if (!root.open || !ev) return false;
        if (ev.key === Qt.Key_Escape) {
            root.close();
            return true;
        }
        const txt = String(ev.text || "");
        if (txt.length === 1 && txt >= "0" && txt <= "9") {
            root.pickDigit(Number(txt));
            return true;
        }
        if (ev.key === Qt.Key_Tab || ev.key === Qt.Key_Backtab) {
            const back = ev.key === Qt.Key_Backtab || ((ev.modifiers & Qt.ShiftModifier) !== 0);
            root.cycleTab(back ? -1 : 1);
            return true;
        }
        if (ev.key === Qt.Key_Left) {
            root.selectGlyph(-1);
            return true;
        }
        if (ev.key === Qt.Key_Right) {
            root.selectGlyph(1);
            return true;
        }
        if (ev.key === Qt.Key_Up) {
            if (root.activeTab === "accents") root.cycleBase(-1);
            return true;
        }
        if (ev.key === Qt.Key_Down) {
            if (root.activeTab === "accents") root.cycleBase(1);
            return true;
        }
        if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_Space) {
            const chars = root.displayChars;
            if (chars.length > 0) {
                const idx = Math.max(0, Math.min(chars.length - 1, root.selectedIndex));
                root.insertChar(chars[idx]);
            }
            return true;
        }
        return false;
    }

    onOpenChanged: {
        if (root.open) {
            root.selectedIndex = 0;
            Qt.callLater(() => {
                if (root.open && keyScope) keyScope.forceActiveFocus();
            });
        } else {
            root.selectedIndex = 0;
        }
    }

    Timer {
        id: insertTimer
        interval: 40
        repeat: false
        onTriggered: {
            const ch = root.pendingChar;
            root.pendingChar = "";
            if (ch.length > 0) Quickshell.execDetached(["wtype", "--", ch]);
        }
    }

    PanelWindow {
        id: accentWin
        screen: root.targetScreen
        visible: root.open
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-accent"
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Shortcut {
            sequence: "Escape"
            enabled: root.open
            onActivated: root.close()
        }

        FocusScope {
            id: keyScope
            anchors.fill: parent
            focus: root.open

            Keys.onPressed: (ev) => {
                if (root.handleKeyEvent(ev)) ev.accepted = true;
            }

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.28)
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.close()
            }

            Rectangle {
                id: card
                width: Math.min(
                    640,
                    (accentWin.screen && accentWin.screen.width > 0 ? accentWin.screen.width : 880) - 48
                )
                implicitHeight: cardCol.implicitHeight + 28
                height: implicitHeight
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -36
                radius: Theme.popupRadius
                color: Theme.surface
                border.width: Theme.popupBorderWidth
                border.color: Theme.popupBorderColor

                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    id: cardCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 14
                    spacing: 10

                    // ---- Header ----
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        BaseIcon {
                            icon: "languages"
                            size: Theme.sf(17)
                            color: Theme.primary
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: "Accent & Character Picker"
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: root.activeTab === "accents"
                                    ? ("Base letter " + (root.upperCase ? root.baseChar.toUpperCase() : root.baseChar)
                                        + " · " + root.displayChars.length + " variants")
                                    : (root.activeTabTitle + " · " + root.displayChars.length + " characters")
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                elide: Text.ElideRight
                            }
                        }

                        BaseIconButton {
                            icon: "x"
                            variant: "standard"
                            buttonSize: 28
                            iconSize: Theme.sf(13)
                            danger: true
                            activeFocusOnTab: false
                            accessibleName: "Close accent picker"
                            onClicked: root.close()
                        }
                    }

                    // ---- Category tabs ----
                    BaseTabs {
                        Layout.fillWidth: true
                        tabHeight: 36
                        tabs: root.tabs
                        activeId: root.activeTab
                        onSelected: (id) => {
                            root.activeTab = String(id);
                            root.selectedIndex = 0;
                        }
                    }

                    // ---- Base letter selector (Accents tab) ----
                    Flow {
                        visible: root.activeTab === "accents"
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: root.baseLetters
                            delegate: BaseChip {
                                required property string modelData
                                variant: "filter"
                                chipHeight: 26
                                label: root.upperCase ? modelData.toUpperCase() : modelData
                                selected: root.baseChar === modelData
                                activeFocusOnTab: false
                                onClicked: {
                                    root.baseChar = modelData;
                                    root.selectedIndex = 0;
                                }
                            }
                        }

                        BaseChip {
                            variant: "filter"
                            chipHeight: 26
                            label: root.upperCase ? "UPPER" : "lower"
                            selected: root.upperCase
                            activeFocusOnTab: false
                            onClicked: {
                                root.upperCase = !root.upperCase;
                                root.selectedIndex = 0;
                            }
                        }
                    }

                    // ---- Glyph grid ----
                    Flow {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: root.displayChars
                            delegate: Rectangle {
                                id: glyphCard
                                required property string modelData
                                required property int index

                                readonly property bool selected: root.selectedIndex === index

                                width: 52
                                height: 56
                                radius: Theme.controlRadius
                                color: selected
                                    ? Theme.brandBg
                                    : (glyphMouse.containsMouse ? Theme.bg1Hover : Theme.bg2)
                                border.width: selected ? Theme.strokeThick : Theme.strokeThin
                                border.color: selected ? Theme.compoundBrandStroke : Theme.stroke2

                                Behavior on color { ColorAnimation { duration: Theme.durationFaster } }

                                Text {
                                    anchors.centerIn: parent
                                    text: glyphCard.modelData
                                    color: glyphCard.selected ? Theme.on_primary : Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(22)
                                    font.weight: Font.Medium
                                }

                                Text {
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.topMargin: 3
                                    anchors.rightMargin: 4
                                    text: glyphCard.index < 9 ? String(glyphCard.index + 1) : "0"
                                    color: glyphCard.selected
                                        ? Theme.alpha(Theme.on_primary, 0.85)
                                        : Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(8)
                                    font.bold: true
                                }

                                MouseArea {
                                    id: glyphMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: root.selectedIndex = glyphCard.index
                                    onClicked: root.insertChar(glyphCard.modelData)
                                }
                            }
                        }
                    }

                    Text {
                        visible: root.displayChars.length === 0
                        Layout.fillWidth: true
                        text: "No characters in this category."
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }

                    // ---- Footer hints ----
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: "1–9 Insert · Tab Category · ←/→ Select · Enter Insert · Esc Close"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                            elide: Text.ElideRight
                        }

                        Text {
                            visible: root.activeTab === "accents"
                            text: root.upperCase ? "UPPER" : "lower"
                            color: Theme.primary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                            font.bold: true
                        }
                    }
                }
            }
        }
    }
}
