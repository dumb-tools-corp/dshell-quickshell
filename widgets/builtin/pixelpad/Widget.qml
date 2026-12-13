import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property int _rev: api ? api.revision : 0
    readonly property var pal: api ? api.theme : ({
        foreground: "#eee", surface: "#1e1e2e", surface_variant: "#2a2a3c",
        on_surface_variant: "#aaa", primary: "#89b4fa", on_primary: "#111",
        secondary: "#cba6f7", on_secondary: "#111", warning: "#f9e2af",
        on_warning: "#111", error: "#f38ba8", on_error: "#111",
        success: "#a6e3a1", on_success: "#111", outline: "#6c7086",
        outline_variant: "#45475a", background: "#11111b",
        color0: "#111", color1: "#f38", color2: "#a6e", color3: "#f9e",
        color4: "#89b", color5: "#cba", color6: "#94e2d5", color7: "#cdd",
        color8: "#585", fontFamily: "monospace", fontSize: 12,
        fontSizeSmall: 10, fontSizeLarge: 14, fontScale: 1,
        cornerRadius: 6, isDark: true, wallpaperRevision: 0
    })

    function alpha(c, a) {
        return api ? api.alpha(c, a) : c;
    }

    readonly property var swatches: [
        root.pal.primary,
        root.pal.secondary,
        root.pal.success,
        root.pal.warning,
        root.pal.error,
        root.pal.foreground
    ]
    property int brushIdx: 0
    property var pixels: defaultSprite()
    property bool _restored: false
    property bool _userEdited: false

    readonly property string headerActionText: "󰆴"
    function onHeaderAction() {
        clearPad();
    }

    function defaultSprite() {
        const g = new Array(64).fill(-1);
        const pts = [18, 21, 33, 38, 42, 43, 44, 45];
        for (let i = 0; i < pts.length; i++) g[pts[i]] = 0;
        return g;
    }

    function restoreState() {
        if (!root.api || root._restored || root._userEdited) return;
        const saved = root.api.getData("grid", null);
        if (Array.isArray(saved) && saved.length === 64) {
            root.pixels = saved;
            root._restored = true;
        }
    }

    onWidgetApiChanged: restoreState()
    on_RevChanged: restoreState()
    Component.onCompleted: restoreState()

    function paintPixel(idx) {
        root._userEdited = true;
        const next = pixels.slice();
        next[idx] = (next[idx] === brushIdx) ? -1 : brushIdx;
        pixels = next;
        if (root.api) {
            root.api.setData("grid", next);
        }
    }

    function clearPad() {
        root._userEdited = true;
        const next = new Array(64).fill(-1);
        pixels = next;
        if (root.api) {
            root.api.setData("grid", next);
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 8
            columnSpacing: 2
            rowSpacing: 2

            Repeater {
                model: 64
                delegate: Rectangle {
                    id: px
                    required property int index
                    readonly property int val: Number(root.pixels[index])
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 2
                    color: val >= 0 && val < root.swatches.length
                        ? root.swatches[val]
                        : root.alpha(root.pal.surface_variant, 0.55)
                    border.width: 1
                    border.color: root.alpha(root.pal.outline_variant, 0.45)

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.paintPixel(px.index)
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: root.swatches.length
                delegate: Rectangle {
                    id: sw
                    required property int index
                    Layout.fillWidth: true
                    height: 18
                    radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                    color: root.swatches[index]
                    border.width: root.brushIdx === index ? 2 : 1
                    border.color: root.brushIdx === index ? root.pal.foreground : root.pal.outline_variant

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.brushIdx = sw.index
                    }
                }
            }
        }
    }
}
