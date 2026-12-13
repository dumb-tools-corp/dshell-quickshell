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

    readonly property string headerActionText: "󰆏"
    function onHeaderAction() {
        if (!api) return;
        if (edit.text.length > 0) {
            api.copy(edit.text);
            api.notify("Sticky note copied");
        }
    }

    readonly property string tintName: {
        const _r = _rev;
        const v = api ? api.getSetting("tint", "Warning") : "Warning";
        return String(v || "Warning");
    }
    readonly property color tintColor: {
        if (tintName === "Primary") return root.pal.primary;
        if (tintName === "Success") return root.pal.success;
        if (tintName === "Secondary") return root.pal.secondary;
        if (tintName === "Error") return root.pal.error;
        return root.pal.warning;
    }

    readonly property string storedNote: {
        const _r = _rev;
        if (!api) return "";
        const v = api.getData("text", "");
        return (v !== undefined && v !== null) ? String(v) : "";
    }

    property bool _syncing: true
    readonly property bool _wantsFocus: edit.activeFocus || stickyHover.hovered
    on_WantsFocusChanged: if (api) api.setWantsKeyboardFocus(_wantsFocus)

    function releaseFocus() {
        edit.focus = false;
        if (api) api.setWantsKeyboardFocus(false);
    }

    function syncFromStorage() {
        if (edit.activeFocus) return;
        if (edit.text === root.storedNote) return;
        root._syncing = true;
        edit.text = root.storedNote;
        root._syncing = false;
    }

    onStoredNoteChanged: syncFromStorage()
    onWidgetApiChanged: {
        syncFromStorage();
        if (api) api.setWantsKeyboardFocus(_wantsFocus);
    }
    Component.onCompleted: {
        root._syncing = true;
        edit.text = root.storedNote;
        root._syncing = false;
    }

    Timer {
        id: saveTimer
        interval: 400
        repeat: false
        onTriggered: {
            if (api && edit.text !== root.storedNote) {
                api.setData("text", edit.text);
            }
        }
    }

    Component.onDestruction: {
        if (saveTimer.running) {
            saveTimer.stop();
            if (api && edit.text !== root.storedNote) {
                api.setData("text", edit.text);
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: 8
        radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
        color: root.alpha(root.tintColor, 0.14)
        border.width: 1
        border.color: edit.activeFocus ? root.tintColor : root.alpha(root.tintColor, 0.45)

        HoverHandler { id: stickyHover }

        Flickable {
            anchors.fill: parent
            anchors.margins: 10
            contentWidth: width
            contentHeight: Math.max(height, edit.paintedHeight)
            clip: true

            TextEdit {
                id: edit
                width: parent.width
                height: Math.max(parent.height, paintedHeight)
                wrapMode: TextEdit.Wrap
                color: root.pal.foreground
                selectionColor: root.tintColor
                selectedTextColor: root.pal.on_primary
                font.family: root.pal.fontFamily
                font.pixelSize: root.pal.fontSizeSmall
                selectByMouse: true
                onTextChanged: {
                    if (!root._syncing && edit.text !== root.storedNote) {
                        saveTimer.restart();
                    }
                }
                Keys.onEscapePressed: edit.focus = false

                Text {
                    visible: edit.text.length === 0
                    text: "Write a quick reminder…"
                    color: root.alpha(root.pal.foreground, 0.45)
                    font: edit.font
                }
            }
        }
    }
}
