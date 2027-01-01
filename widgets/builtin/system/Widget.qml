import QtQuick
import QtQuick.Layouts

// Migrated CPU & System Monitor widget using capability-gated `widgetApi.getSystemStats`.
// Zero direct Process / Quickshell.Io imports.
Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var th: (widgetApi && widgetApi.theme) ? widgetApi.theme : ({
        foreground: "#eaeaea",
        surface: "#18181b",
        surface_variant: "#27272a",
        on_surface_variant: "#a1a1aa",
        primary: "#60a5fa",
        secondary: "#818cf8",
        color6: "#2dd4bf",
        warning: "#f59e0b",
        on_warning: "#09090b",
        error: "#ef4444",
        success: "#22c55e",
        outline: "#71717a",
        outline_variant: "#3f3f46",
        fontFamily: "monospace",
        fontSize: 12,
        fontSizeSmall: 11,
        cornerRadius: 0
    })

    readonly property int _rev: widgetApi ? widgetApi.revision : 0
    readonly property bool hasPerm: { const _r = _rev; return widgetApi ? widgetApi.hasPermission("system.cpu") : false; }
    readonly property bool liveActive: widgetApi ? !!widgetApi.liveActive : false
    readonly property bool isWide: widgetApi ? !!widgetApi.isWide : false
    readonly property bool isTall: widgetApi ? !!widgetApi.isTall : false
    readonly property bool expanded: widgetApi ? !!widgetApi.expanded : false
    readonly property real hostHeight: widgetApi ? Number(widgetApi.height || 0) : 0
    readonly property real bodyHeight: widgetApi ? Number(widgetApi.contentHeight || 0) : 0

    readonly property bool showSparkline: expanded || isTall || isWide
    readonly property bool showDetails: expanded || hostHeight >= 250

    readonly property int radiusCard: th.cardRadius !== undefined
        ? Number(th.cardRadius)
        : Number(th.cornerRadius || 0)
    readonly property int radiusControl: th.controlRadius !== undefined
        ? Number(th.controlRadius)
        : root.radiusCard
    readonly property int radiusSm: th.radiusSm !== undefined
        ? Number(th.radiusSm)
        : root.radiusControl

    // Optional header badge read by ExternalWidgetHost.qml
    readonly property string headerBadgeText: (hasPerm && tempC > 0) ? (Math.round(tempC) + "°C") : ""
    readonly property color headerBadgeColor: tempC >= 80 ? th.error : (tempC >= 65 ? th.warning : th.on_surface_variant)

    property real cpuPercent: 0
    property var corePercents: []
    property var cpuHistory: []
    property var prevTotal: null
    property var prevCores: ({})

    property real memPercent: 0
    property string memText: "—"
    property real diskPercent: 0
    property string diskText: "—"
    property real tempC: -1
    property string loadText: "—"
    property string uptimeText: "—"
    property var topProcs: []

    function alpha(c, a) {
        return widgetApi ? widgetApi.alpha(c, a) : c;
    }

    function formatBytes(bytes) {
        const b = Number(bytes) || 0;
        const gb = b / (1024 * 1024 * 1024);
        if (gb >= 1) return gb.toFixed(gb >= 10 ? 1 : 2) + "G";
        return Math.round(b / (1024 * 1024)) + "M";
    }

    function formatUptime(secs) {
        const s = Math.max(0, Math.floor(Number(secs) || 0));
        const d = Math.floor(s / 86400);
        const h = Math.floor((s % 86400) / 3600);
        const m = Math.floor((s % 3600) / 60);
        if (d > 0) return d + "d " + h + "h";
        if (h > 0) return h + "h " + m + "m";
        return m + "m";
    }

    function usageColor(pct) {
        if (pct >= 85) return th.error;
        if (pct >= 65) return th.warning;
        return th.primary;
    }

    function applyStats(res) {
        if (!res || !res.ok) return;
        const cpus = Array.isArray(res.cpus) ? res.cpus : [];
        const nextCores = [];
        for (let i = 0; i < cpus.length; i++) {
            const c = cpus[i];
            const key = String(c.key || "");
            const total = Number(c.total) || 0;
            const idle = Number(c.idle) || 0;
            if (key === "cpu") {
                if (root.prevTotal) {
                    const dt = total - root.prevTotal.total;
                    const di = idle - root.prevTotal.idle;
                    if (dt > 0) root.cpuPercent = Math.max(0, Math.min(100, ((dt - di) / dt) * 100));
                }
                root.prevTotal = { total: total, idle: idle };
            } else if (key.indexOf("cpu") === 0) {
                const prev = root.prevCores[key];
                let pct = 0;
                if (prev) {
                    const dt = total - prev.total;
                    const di = idle - prev.idle;
                    if (dt > 0) pct = Math.max(0, Math.min(100, ((dt - di) / dt) * 100));
                }
                root.prevCores[key] = { total: total, idle: idle };
                nextCores.push(pct);
            }
        }
        root.corePercents = nextCores;
        const hist = root.cpuHistory.slice(-35);
        hist.push(root.cpuPercent);
        root.cpuHistory = hist;
        if (sparklineCanvas.visible) sparklineCanvas.requestPaint();

        const memTotalKb = Number(res.memTotalKb) || 0;
        const memAvailKb = Number(res.memAvailKb) || 0;
        if (memTotalKb > 0) {
            const usedKb = Math.max(0, memTotalKb - memAvailKb);
            root.memPercent = (usedKb / memTotalKb) * 100;
            root.memText = formatBytes(usedKb * 1024) + " / " + formatBytes(memTotalKb * 1024);
        }

        const diskTotal = Number(res.diskTotalBytes) || 0;
        const diskUsed = Number(res.diskUsedBytes) || 0;
        if (diskTotal > 0) {
            root.diskPercent = (diskUsed / diskTotal) * 100;
            root.diskText = formatBytes(diskUsed) + " / " + formatBytes(diskTotal);
        }

        if (res.load) root.loadText = String(res.load);
        if (res.uptimeSec !== undefined) root.uptimeText = formatUptime(res.uptimeSec);
        if (res.tempC !== undefined) root.tempC = Number(res.tempC);
        if (Array.isArray(res.procs) && res.procs.length > 0) {
            root.topProcs = res.procs.slice(0, 4);
        }
    }

    property bool _pollInFlight: false

    function pollNow() {
        if (!widgetApi || !hasPerm || root._pollInFlight) return;
        root._pollInFlight = true;
        widgetApi.getSystemStats(root.showDetails, function (res) {
            root._pollInFlight = false;
            root.applyStats(res);
        });
    }

    onWidgetApiChanged: if (liveActive && hasPerm) pollNow()
    onLiveActiveChanged: if (liveActive && hasPerm) pollNow()
    onShowDetailsChanged: if (showDetails && liveActive && hasPerm) pollNow()
    onHasPermChanged: if (hasPerm && liveActive) pollNow()

    Timer {
        interval: 2500
        running: root.liveActive && root.hasPerm
        repeat: true
        onTriggered: root.pollNow()
    }

    // Permission denied state
    ColumnLayout {
        visible: !root.hasPerm
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            spacing: 4
            Text {
                text: root.widgetApi ? root.widgetApi.icon("lock") : ""
                color: root.th.warning
                font.family: root.widgetApi ? root.widgetApi.iconFontFor("lock") : root.th.fontFamily
                font.pixelSize: root.th.fontSizeSmall
            }
            Text {
                text: "CPU & System permission disabled"
                color: root.th.warning
                font.family: root.th.fontFamily
                font.pixelSize: root.th.fontSizeSmall
                font.bold: true
            }
        }
        Text {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: "Grant 'CPU & System Metrics' to display live system telemetry."
            color: root.th.on_surface_variant
            font.family: root.th.fontFamily
            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
        }
        Item { Layout.fillHeight: true }
        Rectangle {
            implicitWidth: permBtnLbl.implicitWidth + 16
            implicitHeight: 24
            radius: root.radiusControl
            color: root.th.warning
            Text {
                id: permBtnLbl
                anchors.centerIn: parent
                text: "Manage Permissions"
                color: root.th.on_warning
                font.family: root.th.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                font.bold: true
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.widgetApi) root.widgetApi.openPermissions()
            }
        }
    }

    ColumnLayout {
        visible: root.hasPerm
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 8
        anchors.bottomMargin: 10
        spacing: 7

        // CPU meter row
        SystemMetricCard {
            th: root.th
            widgetApi: root.widgetApi
            icon: "circuit-board"
            iconColor: root.usageColor(root.cpuPercent)
            label: "CPU"
            showSecondary: root.isWide && root.loadText !== "—"
            secondaryText: "load " + root.loadText
            valueText: Math.round(root.cpuPercent) + "%"
            valueColor: root.usageColor(root.cpuPercent)
            valueBold: true
            valuePixelSize: root.th.fontSizeSmall
            percent: root.cpuPercent
            barColor: root.usageColor(root.cpuPercent)
            barHeight: 5
        }

        // Live CPU history sparkline
        Rectangle {
            visible: root.showSparkline
            Layout.fillWidth: true
            Layout.preferredHeight: root.showDetails ? 46 : 30
            radius: root.radiusControl
            color: root.alpha(root.th.surface_variant, 0.7)
            border.width: 1
            border.color: root.alpha(root.th.outline_variant, 0.7)
            clip: true

            Canvas {
                id: sparklineCanvas
                anchors.fill: parent
                anchors.margins: 2
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    const hist = root.cpuHistory;
                    if (!hist || hist.length < 2) return;
                    const w = width;
                    const h = height;
                    const step = w / Math.max(1, hist.length - 1);
                    const pc = Qt.color(root.th.primary);

                    ctx.beginPath();
                    ctx.moveTo(0, h);
                    for (let i = 0; i < hist.length; i++) {
                        const x = i * step;
                        const y = h - (Math.min(100, Math.max(0, hist[i])) / 100) * (h - 2) - 1;
                        ctx.lineTo(x, y);
                    }
                    ctx.lineTo(w, h);
                    ctx.closePath();
                    ctx.fillStyle = Qt.rgba(pc.r, pc.g, pc.b, 0.22);
                    ctx.fill();

                    ctx.beginPath();
                    for (let i = 0; i < hist.length; i++) {
                        const x = i * step;
                        const y = h - (Math.min(100, Math.max(0, hist[i])) / 100) * (h - 2) - 1;
                        if (i === 0) ctx.moveTo(x, y);
                        else ctx.lineTo(x, y);
                    }
                    ctx.strokeStyle = String(root.th.primary);
                    ctx.lineWidth = 1.6;
                    ctx.stroke();
                }
            }
        }

        // Memory meter row
        SystemMetricCard {
            th: root.th
            widgetApi: root.widgetApi
            icon: "cpu"
            iconColor: root.th.secondary
            label: "RAM"
            valueText: root.memText + " (" + Math.round(root.memPercent) + "%)"
            percent: root.memPercent
            barColor: root.memPercent >= 85 ? root.th.error : root.th.secondary
            barHeight: 5
        }

        // Disk / meter row
        SystemMetricCard {
            th: root.th
            widgetApi: root.widgetApi
            icon: "hard-drive"
            iconColor: root.th.color6
            label: "Disk /"
            valueText: root.diskText + " (" + Math.round(root.diskPercent) + "%)"
            percent: root.diskPercent
            barColor: root.diskPercent >= 90 ? root.th.error : root.th.color6
            barHeight: 4
        }

        // Expanded details: Per-core utilization grid + uptime + top processes
        ColumnLayout {
            visible: root.showDetails
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: root.th.outline_variant
            }

            RowLayout {
                visible: root.corePercents.length > 0
                Layout.fillWidth: true
                spacing: 3
                Layout.preferredHeight: 28

                Repeater {
                    model: Math.min(16, root.corePercents.length)
                    delegate: Rectangle {
                        id: coreSlot
                        required property int index
                        readonly property real pct: Number(root.corePercents[index]) || 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: root.radiusSm
                        color: root.th.surface_variant

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: Math.max(2, parent.height * Math.min(1, coreSlot.pct / 100))
                            radius: root.radiusSm
                            color: root.usageColor(coreSlot.pct)
                            Behavior on height { NumberAnimation { duration: 250 } }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "TOP PROCESSES"
                    color: root.th.on_surface_variant
                    font.family: root.th.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                    font.bold: true
                    font.letterSpacing: 0.6
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: "Up " + root.uptimeText
                    color: root.th.outline
                    font.family: root.th.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                }
            }

            Repeater {
                model: Math.min(root.bodyHeight > 300 ? 4 : 3, root.topProcs.length)
                delegate: RowLayout {
                    id: procRow
                    required property int index
                    readonly property var procData: root.topProcs[index] || ({})
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        Layout.fillWidth: true
                        text: String(procRow.procData.name || "")
                        elide: Text.ElideRight
                        color: root.th.foreground
                        font.family: root.th.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    }
                    Text {
                        text: String(procRow.procData.cpu || "0") + "% CPU"
                        color: root.th.primary
                        font.family: root.th.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    }
                    Text {
                        visible: root.isWide
                        text: String(procRow.procData.mem || "0") + "% MEM"
                        color: root.th.on_surface_variant
                        font.family: root.th.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    }
                }
            }

            Item { Layout.fillHeight: true }
        }
    }
}
