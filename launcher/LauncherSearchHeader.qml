import QtQuick
import QtQuick.Layouts
import ".."

// Top search bar row for Launcher (mode glyph, TextInput with sigil detection,
// wallpaper NAV/FILTER indicator pill, and query clear button).
Item {
    id: header

    property string mode: "all"
    property string query: ""
    property var modeMeta: ({})
    property var sigils: ({})
    property string dmenuPrompt: "Select…"
    property bool wallpaperGrid: false
    property bool wallpaperSearchActive: false
    property string currentBangType: ""

    readonly property string text: searchInput.text
    readonly property string selectedText: searchInput.selectedText

    signal modeRequested(string nextMode)
    signal queryEdited(string nextText)
    signal keyPressed(var ev)
    signal wallpaperSearchToggled(bool active)

    function focusInput() { searchInput.forceActiveFocus(); }
    function clearText() { if (searchInput.text.length > 0) searchInput.text = ""; }
    function setTextAndFocus(txt) {
        searchInput.text = String(txt || "");
        searchInput.cursorPosition = searchInput.text.length;
        searchInput.forceActiveFocus();
    }
    function appendText(ch) {
        searchInput.text = searchInput.text + String(ch || "");
        searchInput.cursorPosition = searchInput.text.length;
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 10

        Text {
            id: modeGlyph
            readonly property string glyphName: header.mode === "dmenu" ? "󰘳"
                            : (header.mode === "wallpapers" ? "󰸉"
                            : (header.mode === "widgets" ? "󰕮"
                            : (header.mode === "widgetdata" ? "󰆼"
                            : (header.mode === "clipboard" ? "󰅌"
                            : (header.mode === "emoji" ? "󰞅"
                            : (header.mode === "files" ? "󰈔"
                            : (header.query.charAt(0) === "!"
                                ? (header.currentBangType === "dsearch-filter" ? "󰍉"
                                : ((["cmd", "command", "sh", "shell"].indexOf(header.currentBangType) >= 0) ? "󰆍" : "󰖟"))
                                : "󰍉")))))))
            text: Theme.icon(glyphName)
            font.family: Theme.iconFontFor(glyphName)
            font.pixelSize: Theme.iconPx(glyphName, Math.max(15, Math.round(18 * Config.fontScale)))
            color: Theme.primary
            Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
            onGlyphNameChanged: {
                if (!Config.reducedMotion) glyphPulse.restart();
            }

            ParallelAnimation {
                id: glyphPulse
                NumberAnimation {
                    target: modeGlyph
                    property: "scale"
                    from: 0.65
                    to: 1.0
                    duration: Theme.motionDefaultSpatialDuration
                    easing.type: Theme.motionSpatialEasing
                    easing.overshoot: Theme.motionDefaultOvershoot
                }
                NumberAnimation {
                    target: modeGlyph
                    property: "opacity"
                    from: 0.35
                    to: 1.0
                    duration: Theme.motionFastEffectsDuration
                    easing.type: Easing.OutCubic
                }
            }
        }

        TextInput {
            id: searchInput
            Layout.fillWidth: true
            readOnly: header.wallpaperGrid && !header.wallpaperSearchActive
            color: Theme.on_surface
            Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
            selectionColor: Theme.primary
            selectedTextColor: Theme.on_primary
            font.family: Theme.fontFamily
            font.pixelSize: Math.max(13, Math.round(15 * Config.fontScale))
            clip: true
            Accessible.role: Accessible.EditableText
            Accessible.name: header.mode === "dmenu"
                ? header.dmenuPrompt
                : ("Launcher search (" + (header.modeMeta[header.mode] ? header.modeMeta[header.mode].label : header.mode) + ")")

            MouseArea {
                anchors.fill: parent
                visible: header.wallpaperGrid && !header.wallpaperSearchActive
                cursorShape: Qt.IBeamCursor
                onClicked: {
                    header.wallpaperSearchToggled(true);
                    searchInput.forceActiveFocus();
                }
            }

            onTextChanged: {
                if (header.mode === "all" && text.length === 1 && header.sigils[text] !== undefined) {
                    const m = header.sigils[text];
                    text = "";
                    header.modeRequested(m);
                    return;
                }
                header.queryEdited(text);
            }
            Keys.onPressed: (ev) => header.keyPressed(ev)

            Text {
                visible: opacity > 0.01
                opacity: searchInput.text.length === 0 ? 1 : 0
                anchors.verticalCenter: parent.verticalCenter
                text: header.mode === "dmenu"
                    ? header.dmenuPrompt
                    : (header.modeMeta[header.mode] ? header.modeMeta[header.mode].hint : "Search…")
                color: Theme.on_surface_variant
                font: searchInput.font
                elide: Text.ElideRight
                width: parent.width
                Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
            }
        }

        // Wallpaper navigation / search mode M3 Filter Chip
        M3Chip {
            visible: header.wallpaperGrid
            variant: "filter"
            chipHeight: 26
            selected: header.wallpaperSearchActive
            label: header.wallpaperSearchActive ? "FILTER · Esc nav" : "NAV · / filter"
            onClicked: {
                const next = !header.wallpaperSearchActive;
                header.wallpaperSearchToggled(next);
                if (!next && searchInput.text.length > 0) searchInput.text = "";
                searchInput.forceActiveFocus();
            }
        }

        M3IconButton {
            visible: opacity > 0.01
            opacity: searchInput.text.length > 0 ? 1 : 0
            scale: 0.7 + 0.3 * opacity
            icon: "close"
            variant: "tonal"
            buttonSize: 26
            iconSize: Theme.sf(13)
            accessibleName: "Clear search query"
            Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.motionFastSpatialDuration
                    easing.type: Theme.motionSpatialEasing
                    easing.overshoot: Theme.motionFastOvershoot
                }
            }
            onClicked: { searchInput.text = ""; searchInput.forceActiveFocus(); }
        }
    }
}
