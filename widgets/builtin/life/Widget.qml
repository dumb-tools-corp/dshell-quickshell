import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property int _rev: api ? api.revision : 0
    readonly property bool liveActive: api ? !!api.liveActive : false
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

    readonly property int speedMs: {
        const _r = root._rev;
        const raw = root.api ? root.api.getSetting("speedMs", 180) : 180;
        const v = parseInt(raw);
        return Math.max(80, Math.min(800, isNaN(v) ? 180 : v));
    }

    readonly property int cols: 24
    readonly property int rows: 16
    property var grid: []
    property bool playing: true
    property int gen: 0

    readonly property string headerBadgeText: "G" + root.gen
    readonly property color headerBadgeColor: root.pal.outline

    function randomize() {
        const g = [];
        for (let i = 0; i < cols * rows; i++) g.push(Math.random() < 0.28 ? 1 : 0);
        grid = g;
        gen = 0;
        lifeCanvas.requestPaint();
    }

    function clearGrid() {
        const g = [];
        for (let i = 0; i < cols * rows; i++) g.push(0);
        grid = g;
        gen = 0;
        lifeCanvas.requestPaint();
    }

    function step() {
        if (grid.length !== cols * rows) {
            randomize();
            return;
        }
        const next = new Array(cols * rows);
        for (let y = 0; y < rows; y++) {
            for (let x = 0; x < cols; x++) {
                let n = 0;
                for (let dy = -1; dy <= 1; dy++) {
                    for (let dx = -1; dx <= 1; dx++) {
                        if (dx === 0 && dy === 0) continue;
                        const nx = (x + dx + cols) % cols;
                        const ny = (y + dy + rows) % rows;
                        n += grid[ny * cols + nx];
                    }
                }
                const cur = grid[y * cols + x];
                next[y * cols + x] = (cur === 1) ? ((n === 2 || n === 3) ? 1 : 0) : (n === 3 ? 1 : 0);
            }
        }
        grid = next;
        gen++;
        lifeCanvas.requestPaint();
    }

    onPalChanged: lifeCanvas.requestPaint()

    Timer {
        interval: root.speedMs
        running: root.liveActive && root.playing
        repeat: true
        onTriggered: root.step()
    }

    Component.onCompleted: randomize()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        Canvas {
            id: lifeCanvas
            Layout.fillWidth: true
            Layout.fillHeight: true

            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                const cw = width / root.cols;
                const ch = height / root.rows;
                ctx.fillStyle = String(root.alpha(root.pal.surface_variant, 0.55));
                ctx.fillRect(0, 0, width, height);
                ctx.fillStyle = String(root.pal.primary);
                for (let y = 0; y < root.rows; y++) {
                    for (let x = 0; x < root.cols; x++) {
                        if (root.grid[y * root.cols + x]) {
                            ctx.fillRect(x * cw + 1, y * ch + 1, Math.max(1, cw - 2), Math.max(1, ch - 2));
                        }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.CrossCursor
                onClicked: function(m) {
                    const x = Math.max(0, Math.min(root.cols - 1, Math.floor(m.x / (width / root.cols))));
                    const y = Math.max(0, Math.min(root.rows - 1, Math.floor(m.y / (height / root.rows))));
                    const next = root.grid.slice();
                    next[y * root.cols + x] = next[y * root.cols + x] ? 0 : 1;
                    root.grid = next;
                    lifeCanvas.requestPaint();
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 5

            Rectangle {
                Layout.fillWidth: true
                height: 24
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: root.playing ? root.alpha(root.pal.warning, 0.2) : root.alpha(root.pal.primary, 0.2)
                border.width: 1
                border.color: root.playing ? root.pal.warning : root.pal.primary

                Text {
                    anchors.centerIn: parent
                    text: root.playing ? "Pause" : "Play"
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    font.bold: true
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.playing = !root.playing
                }
            }

            Rectangle {
                width: 44
                height: 24
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: stM.containsMouse ? root.pal.surface_variant : "transparent"
                border.width: 1
                border.color: root.pal.outline_variant

                Text {
                    anchors.centerIn: parent
                    text: "Step"
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                }
                MouseArea {
                    id: stM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.step()
                }
            }

            Rectangle {
                width: 50
                height: 24
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: rnM.containsMouse ? root.pal.surface_variant : "transparent"
                border.width: 1
                border.color: root.pal.outline_variant

                Text {
                    anchors.centerIn: parent
                    text: "Seed"
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                }
                MouseArea {
                    id: rnM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.randomize()
                }
            }

            Rectangle {
                width: 44
                height: 24
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: clM.containsMouse ? root.pal.surface_variant : "transparent"
                border.width: 1
                border.color: root.pal.outline_variant

                Text {
                    anchors.centerIn: parent
                    text: "Clr"
                    color: root.pal.on_surface_variant
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                }
                MouseArea {
                    id: clM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.clearGrid()
                }
            }
        }
    }
}
