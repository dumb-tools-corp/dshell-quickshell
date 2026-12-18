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
        }

        TextInput {
            id: searchInput
            Layout.fillWidth: true
            readOnly: header.wallpaperGrid && !header.wallpaperSearchActive
            color: Theme.on_surface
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
                visible: searchInput.text.length === 0
                anchors.verticalCenter: parent.verticalCenter
                text: header.mode === "dmenu"
                    ? header.dmenuPrompt
                    : (header.modeMeta[header.mode] ? header.modeMeta[header.mode].hint : "Search…")
                color: Theme.on_surface_variant
                font: searchInput.font
                elide: Text.ElideRight
                width: parent.width
            }
        }

        // Wallpaper navigation / search mode indicator pill
        Rectangle {
            visible: header.wallpaperGrid
            Layout.preferredWidth: wpModeLbl.implicitWidth + 14
            Layout.preferredHeight: 22
            radius: Theme.radiusPill
            color: header.wallpaperSearchActive ? Theme.alpha(Theme.primary, 0.20) : Theme.surface_variant
            border.width: 1
            border.color: header.wallpaperSearchActive ? Theme.primary : Theme.outline_variant
            Accessible.role: Accessible.Button
            Accessible.name: header.wallpaperSearchActive ? "Exit wallpaper filter mode" : "Filter wallpapers"
            Text {
                id: wpModeLbl
                anchors.centerIn: parent
                text: header.wallpaperSearchActive ? "FILTER · Esc nav" : "NAV · / filter"
                color: header.wallpaperSearchActive ? Theme.primary : Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                font.bold: header.wallpaperSearchActive
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const next = !header.wallpaperSearchActive;
                    header.wallpaperSearchToggled(next);
                    if (!next && searchInput.text.length > 0) searchInput.text = "";
                    searchInput.forceActiveFocus();
                }
            }
        }

        Rectangle {
            visible: searchInput.text.length > 0
            Layout.preferredWidth: 22
            Layout.preferredHeight: 22
            radius: Theme.radiusPill
            color: clearMouse.containsMouse ? Theme.alpha(Theme.foreground, 0.14) : Theme.surface_variant
            border.width: 1
            border.color: Theme.outline_variant
            Accessible.role: Accessible.Button
            Accessible.name: "Clear search query"
            Text {
                anchors.centerIn: parent
                text: "✕"
                font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                color: Theme.on_surface_variant
            }
            MouseArea {
                id: clearMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { searchInput.text = ""; searchInput.forceActiveFocus(); }
            }
        }
    }
}
