import QtQuick
import QtQuick.Layouts
import ".."

// Top search bar row for Launcher (Base UI search header with mode icon,
// TextInput with sigil detection, and query clear button).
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
        anchors.leftMargin: Theme.spaceL
        anchors.rightMargin: Theme.spaceM
        spacing: Theme.spaceMNudge

        BaseIcon {
            id: modeGlyph
            readonly property string glyphName: header.mode === "dmenu" ? "list"
                            : (header.mode === "wallpapers" ? "wallpaper"
                            : (header.mode === "widgets" ? "layout-grid"
                            : (header.mode === "widgetdata" ? "database"
                            : (header.mode === "clipboard" ? "clipboard-list"
                            : (header.mode === "emoji" ? "smile"
                            : (header.mode === "files" ? "file-text"
                            : (header.query.charAt(0) === "!"
                                ? (header.currentBangType === "dsearch-filter" ? "search"
                                : ((["cmd", "command", "sh", "shell"].indexOf(header.currentBangType) >= 0) ? "terminal" : "globe"))
                                : "search")))))))
            icon: glyphName
            size: Math.max(15, Math.round(18 * Config.fontScale))
            color: searchInput.activeFocus ? Theme.compoundBrandFg : Theme.fg3
            Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
            onGlyphNameChanged: {
                if (!Config.reducedMotion) glyphPulse.restart();
            }

            ParallelAnimation {
                id: glyphPulse
                NumberAnimation {
                    target: modeGlyph
                    property: "scale"
                    from: 0.72
                    to: 1.0
                    duration: Theme.durationNormal
                    easing.type: Theme.easingDecelerate
                }
                NumberAnimation {
                    target: modeGlyph
                    property: "opacity"
                    from: 0.4
                    to: 1.0
                    duration: Theme.durationFaster
                    easing.type: Theme.easingDecelerate
                }
            }
        }

        TextInput {
            id: searchInput
            Layout.fillWidth: true
            readOnly: header.wallpaperGrid && !header.wallpaperSearchActive
            color: Theme.fg1
            Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
            selectionColor: Theme.alpha(Theme.brandBg, 0.35)
            selectedTextColor: Theme.fg1
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeBody2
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
                color: Theme.fg3
                font: searchInput.font
                elide: Text.ElideRight
                width: parent.width
                Behavior on opacity { NumberAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
            }
        }

        BaseIconButton {
            visible: opacity > 0.01
            opacity: searchInput.text.length > 0 ? 1 : 0
            scale: 0.75 + 0.25 * opacity
            icon: "x"
            variant: "standard"
            buttonSize: 26
            iconSize: Theme.sf(13)
            accessibleName: "Clear search query"
            Behavior on opacity { NumberAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
            Behavior on scale { NumberAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }
            onClicked: { searchInput.text = ""; searchInput.forceActiveFocus(); }
        }
    }
}
