import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property int _rev: api ? api.revision : 0

    readonly property var pal: (api && api.theme) ? api.theme : ({
        foreground: "#eaeaea",
        surface: "#18181b",
        surface_variant: "#27272a",
        on_surface_variant: "#a1a1aa",
        primary: "#60a5fa",
        on_primary: "#09090b",
        secondary: "#818cf8",
        warning: "#f59e0b",
        error: "#ef4444",
        success: "#22c55e",
        outline: "#71717a",
        outline_variant: "#3f3f46",
        fontFamily: "monospace",
        fontSize: 12,
        fontSizeSmall: 11,
        fontScale: 1.0,
        cornerRadius: 4
    })

    function alpha(c, a) {
        return api ? api.alpha(c, a) : c;
    }

    // Header actions: left = Copy (action2), right = Clear (action1)
    readonly property string headerAction2Text: "󰆏"
    readonly property string headerActionText: "󰆴"

    function onHeaderAction2() {
        if (!api) return;
        if (noteEdit.text.length > 0) {
            api.copy(noteEdit.text);
            api.notify("Scratchpad copied");
        }
    }

    function onHeaderAction() {
        saveDebounce.stop();
        root._syncing = true;
        noteEdit.text = "";
        root._syncing = false;
        if (api) api.setData("text", "");
    }

    readonly property string storedText: {
        const _r = _rev;
        if (!api) return "";
        const v = api.getData("text", "");
        return (v !== undefined && v !== null) ? String(v) : "";
    }

    property bool _syncing: true
    readonly property bool _wantsFocus: noteEdit.activeFocus || noteInputHover.hovered
    on_WantsFocusChanged: if (api) api.setWantsKeyboardFocus(_wantsFocus)

    function releaseFocus() {
        noteEdit.focus = false;
        if (api) api.setWantsKeyboardFocus(false);
    }

    function syncFromStorage() {
        if (noteEdit.activeFocus) return;
        if (noteEdit.text === root.storedText) return;
        root._syncing = true;
        noteEdit.text = root.storedText;
        root._syncing = false;
    }

    onStoredTextChanged: syncFromStorage()
    onWidgetApiChanged: {
        syncFromStorage();
        if (api) api.setWantsKeyboardFocus(_wantsFocus);
    }
    Component.onCompleted: {
        root._syncing = true;
        noteEdit.text = root.storedText;
        root._syncing = false;
    }

    Timer {
        id: saveDebounce
        interval: 450
        repeat: false
        onTriggered: {
            if (api && noteEdit.text !== root.storedText) {
                api.setData("text", noteEdit.text);
            }
        }
    }

    Component.onDestruction: {
        if (saveDebounce.running) {
            saveDebounce.stop();
            if (api && noteEdit.text !== root.storedText) {
                api.setData("text", noteEdit.text);
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
            color: root.alpha(root.pal.surface_variant, 0.65)
            border.width: 1
            border.color: noteEdit.activeFocus ? root.pal.primary : root.pal.outline_variant
            clip: true

            HoverHandler { id: noteInputHover }

            Flickable {
                anchors.fill: parent
                anchors.margins: 8
                contentWidth: width
                contentHeight: Math.max(height, noteEdit.paintedHeight)
                clip: true

                TextEdit {
                    id: noteEdit
                    width: parent.width
                    height: Math.max(parent.height, paintedHeight)
                    wrapMode: TextEdit.Wrap
                    color: root.pal.foreground
                    selectionColor: root.pal.primary
                    selectedTextColor: root.pal.on_primary
                    font.family: root.pal.fontFamily
                    font.pixelSize: root.pal.fontSizeSmall
                    selectByMouse: true
                    onTextChanged: {
                        if (!root._syncing && noteEdit.text !== root.storedText) {
                            saveDebounce.restart();
                        }
                    }
                    Keys.onEscapePressed: noteEdit.focus = false

                    Text {
                        visible: noteEdit.text.length === 0
                        text: "Click to jot down quick notes…"
                        color: root.pal.outline
                        font: noteEdit.font
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text {
                readonly property int words: noteEdit.text.trim().length === 0 ? 0 : noteEdit.text.trim().split(/\s+/).length
                text: words + " words · " + noteEdit.text.length + " chars"
                color: root.pal.outline
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
            }
            Item { Layout.fillWidth: true }
            Text {
                text: saveDebounce.running ? "Saving…" : "Saved"
                color: root.pal.on_surface_variant
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
            }
        }
    }
}
