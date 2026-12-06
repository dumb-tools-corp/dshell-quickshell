import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../.."
import ".."

// System Status subview (opened from the User/Session header pill in Control Center):
// displays Pacman/AUR/Flatpak update counts + in-shell installer, shell health status,
// and live CPU & System telemetry (CPU load/sparkline, RAM, Disk /, per-core bars, top processes).
ColumnLayout {
    id: root

    property bool showBack: true
    property bool active: false
    signal backClicked()
    signal requestDismiss()

    readonly property string userName: Quickshell.env("USER") || "user"

    // Live CPU & System telemetry state (polled only while active)
    property real cpuPercent: 0
    property var corePercents: []
    property var cpuHistory: []
    property var _prevTotal: null
    property var _prevCores: ({})
    property real memPercent: 0
    property string memText: "—"
    property real diskPercent: 0
    property string diskText: "—"
    property real tempC: -1
    property string loadText: "—"
    property string uptimeText: "—"
    property var topProcs: []
    property bool _firstSampleDone: false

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
        if (pct >= 85) return Theme.error;
        if (pct >= 65) return Theme.warning;
        return Theme.primary;
    }

    function pollSysStats() {
        if (!sysStatsProc.running) sysStatsProc.running = true;
    }

    function applySysStats(raw) {
        let res = null;
        try { res = JSON.parse(String(raw || "")); } catch (e) { return; }
        if (!res || !res.ok) return;

        const cpus = Array.isArray(res.cpus) ? res.cpus : [];
        const nextCores = [];
        for (let i = 0; i < cpus.length; i++) {
            const c = cpus[i];
            const key = String(c.key || "");
            const total = Number(c.total) || 0;
            const idle = Number(c.idle) || 0;
            if (key === "cpu") {
                if (root._prevTotal) {
                    const dt = total - root._prevTotal.total;
                    const di = idle - root._prevTotal.idle;
                    if (dt > 0) root.cpuPercent = Math.max(0, Math.min(100, ((dt - di) / dt) * 100));
                }
                root._prevTotal = { total: total, idle: idle };
            } else if (key.indexOf("cpu") === 0) {
                const prev = root._prevCores[key];
                let pct = 0;
                if (prev) {
                    const dt = total - prev.total;
                    const di = idle - prev.idle;
                    if (dt > 0) pct = Math.max(0, Math.min(100, ((dt - di) / dt) * 100));
                }
                root._prevCores[key] = { total: total, idle: idle };
                nextCores.push(pct);
            }
        }
        root.corePercents = nextCores;

        if (root._firstSampleDone) {
            const hist = root.cpuHistory.slice(-35);
            hist.push(root.cpuPercent);
            root.cpuHistory = hist;
            if (sparklineCanvas.visible) sparklineCanvas.requestPaint();
        } else {
            root._firstSampleDone = true;
            // Quick follow-up sample so CPU % and per-core bars populate immediately.
            quickFollowupTimer.restart();
        }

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

    Process {
        id: sysStatsProc
        command: [Config.helperBin, "widget", "sys-stats", "system", "--procs"]
        stdout: StdioCollector {
            onStreamFinished: root.applySysStats(text)
        }
    }

    Timer {
        id: quickFollowupTimer
        interval: 350
        repeat: false
        onTriggered: if (root.active) root.pollSysStats()
    }

    Timer {
        id: sysPollTimer
        interval: 2000
        running: root.active
        repeat: true
        onTriggered: root.pollSysStats()
    }

    function refreshAll() {
        ShellHealth.runProbe();
        ShellHealth.refreshMemory();
        ShellHealth.refreshServices();
        ShellHealth.refreshUpdates(false);
        root.pollSysStats();
    }

    onActiveChanged: {
        if (active) root.refreshAll();
    }

    Component.onCompleted: {
        root.refreshAll();
    }

    spacing: 12

    PanelHeader {
        showBack: root.showBack
        glyph: "󰀄"
        title: root.userName
        subtitle: ShellHealth.hasAlert
            ? (ShellHealth.alertCount + (ShellHealth.alertCount === 1 ? " health alert" : " health alerts"))
            : "System & Health"
        onBackClicked: root.backClicked()
    }

    Divider {}

    // ---- PACKAGE UPDATES (COUNTS ONLY: PACMAN / YAY / FLATPAK, AUTO-REFRESHED) ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            SectionLabel { Layout.fillWidth: true; title: "SYSTEM UPDATES" }
            Text {
                text: ShellHealth.updatesInstalling
                    ? "Installing…"
                    : (ShellHealth.updatesChecking
                        ? "Checking…"
                        : (ShellHealth.updatesChecked
                            ? (ShellHealth.totalUpdates > 0 ? (ShellHealth.totalUpdates + " available") : "Up to date")
                            : "—"))
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                font.bold: true
                color: (ShellHealth.updatesInstalling || ShellHealth.totalUpdates > 0) ? Theme.primary : Theme.success
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: {
                    const rows = [];
                    if (ShellHealth.hasPacman || !ShellHealth.updatesChecked) {
                        rows.push({ name: "Pacman", glyph: "󰣇", count: ShellHealth.pacmanUpdates });
                    }
                    if (ShellHealth.hasYay) {
                        rows.push({ name: "AUR (yay)", glyph: "󰏗", count: ShellHealth.yayUpdates });
                    }
                    if (ShellHealth.hasFlatpak) {
                        rows.push({ name: "Flatpak", glyph: "󰏖", count: ShellHealth.flatpakUpdates });
                    }
                    return rows;
                }
                delegate: Rectangle {
                    id: updRow
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: Config.cornerRadius
                    color: Theme.surface_variant
                    border.width: 1
                    border.color: updRow.modelData.count > 0 ? Theme.alpha(Theme.primary, 0.45) : Theme.outline_variant

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Text {
                            text: updRow.modelData.glyph
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                            color: updRow.modelData.count > 0 ? Theme.primary : Theme.on_surface_variant
                        }

                        Text {
                            Layout.fillWidth: true
                            text: updRow.modelData.name
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.foreground
                        }

                        Text {
                            text: ShellHealth.updatesChecking && !ShellHealth.updatesChecked
                                ? "…"
                                : (updRow.modelData.count === 0
                                    ? "0"
                                    : (updRow.modelData.count + (updRow.modelData.count === 1 ? " update" : " updates")))
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                            font.bold: updRow.modelData.count > 0
                            color: updRow.modelData.count > 0 ? Theme.primary : Theme.on_surface_variant
                        }
                    }
                }
            }
        }

        // Live in-shell installation progress card
        Rectangle {
            visible: ShellHealth.updatesInstalling
            Layout.fillWidth: true
            implicitHeight: progCol.implicitHeight + 16
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.primary, 0.10)
            border.width: 1
            border.color: Theme.alpha(Theme.primary, 0.45)

            ColumnLayout {
                id: progCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 10
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "󰚰"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        color: Theme.primary
                        SequentialAnimation on opacity {
                            running: ShellHealth.updatesInstalling
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.35; duration: 600 }
                            NumberAnimation { to: 1.0; duration: 600 }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: ShellHealth.updatesStage || "Installing updates…"
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        color: Theme.foreground
                    }

                    Rectangle {
                        width: 54
                        height: 20
                        radius: Config.cornerRadius
                        color: cancelUpdM.containsMouse ? Theme.error : Theme.surface_variant
                        border.width: 1
                        border.color: cancelUpdM.containsMouse ? Theme.error : Theme.outline_variant
                        Text {
                            anchors.centerIn: parent
                            text: "Cancel"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
                            font.bold: true
                            color: cancelUpdM.containsMouse ? Theme.on_error : Theme.foreground
                        }
                        MouseArea {
                            id: cancelUpdM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ShellHealth.cancelInstallUpdates()
                        }
                    }
                }

                Text {
                    visible: ShellHealth.updatesProgressLine.length > 0
                    Layout.fillWidth: true
                    text: ShellHealth.updatesProgressLine
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
                    color: Theme.on_surface_variant
                }
            }
        }

        // Last upgrade error notice (dismissible)
        Rectangle {
            visible: !ShellHealth.updatesInstalling && ShellHealth.updatesLastError.length > 0
            Layout.fillWidth: true
            implicitHeight: updErrRow.implicitHeight + 12
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.error, 0.14)
            border.width: 1
            border.color: Theme.alpha(Theme.error, 0.48)

            RowLayout {
                id: updErrRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 8
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: ShellHealth.updatesLastError
                    wrapMode: Text.Wrap
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                    color: Theme.foreground
                }

                Text {
                    text: "󰅖"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    color: errDismissM.containsMouse ? Theme.foreground : Theme.on_surface_variant
                    MouseArea {
                        id: errDismissM
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellHealth.updatesLastError = ""
                    }
                }
            }
        }

        FooterButton {
            visible: !ShellHealth.updatesInstalling && ShellHealth.totalUpdates > 0
            glyph: "󰚰"
            label: "Install " + ShellHealth.totalUpdates + (ShellHealth.totalUpdates === 1 ? " Update" : " Updates")
            onClicked: {
                root.requestDismiss();
                ShellHealth.requestInstallUpdates();
            }
        }
    }

    Divider {}

    // ---- HEALTH STATUS & MEMORY FOOTPRINT (AUTO-CHECKED, NO HEADING) ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 7

            Rectangle {
                width: 7
                height: 7
                radius: 4
                color: ShellHealth.hasIssues
                    ? (ShellHealth.alertSeverity === "error" ? Theme.error : Theme.warning)
                    : Theme.success
            }

            Text {
                Layout.fillWidth: true
                text: ShellHealth.hasIssues
                    ? (ShellHealth.issueCount + (ShellHealth.issueCount === 1 ? " issue" : " issues"))
                    : "Healthy"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                color: ShellHealth.hasIssues
                    ? (ShellHealth.alertSeverity === "error" ? Theme.error : Theme.warning)
                    : Theme.success
            }

            Text {
                text: ShellHealth.memorySummary
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                color: Theme.on_surface_variant
            }
        }

        Repeater {
            model: Array.isArray(ShellHealth.issues) ? ShellHealth.issues : []
            delegate: Rectangle {
                id: issueRow
                required property var modelData
                readonly property bool isUnit: String(modelData.id || "").indexOf("unit:") === 0
                readonly property string unitName: isUnit ? String(modelData.id).slice(5) : ""
                Layout.fillWidth: true
                implicitHeight: issueInner.implicitHeight + 12
                radius: Config.cornerRadius
                color: Theme.alpha(
                    modelData.severity === "error" ? Theme.error : (modelData.severity === "info" ? Theme.primary : Theme.warning),
                    0.12
                )
                border.width: 1
                border.color: Theme.alpha(
                    modelData.severity === "error" ? Theme.error : (modelData.severity === "info" ? Theme.primary : Theme.warning),
                    0.4
                )

                RowLayout {
                    id: issueInner
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 8

                    Rectangle {
                        width: 7
                        height: 7
                        radius: 4
                        color: issueRow.modelData.severity === "error"
                            ? Theme.error
                            : (issueRow.modelData.severity === "info" ? Theme.primary : Theme.warning)
                    }

                    Text {
                        Layout.fillWidth: true
                        text: String(issueRow.modelData.message || "")
                        wrapMode: Text.WordWrap
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        color: Theme.foreground
                    }

                    Rectangle {
                        visible: issueRow.isUnit
                        width: 54
                        height: 22
                        radius: Config.cornerRadius
                        color: rstUnitM.containsMouse ? Theme.primary : Theme.surface_variant
                        border.width: 1
                        border.color: Theme.outline_variant
                        Text {
                            anchors.centerIn: parent
                            text: "Restart"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
                            font.bold: true
                            color: rstUnitM.containsMouse ? Theme.on_primary : Theme.foreground
                        }
                        MouseArea {
                            id: rstUnitM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ShellHealth.restartUnit(issueRow.unitName)
                        }
                    }
                }
            }
        }
    }

    Divider {}

    // ---- CPU & SYSTEM MONITOR ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 7

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: "󰻠"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
            }
            SectionLabel { Layout.fillWidth: true; title: "CPU & SYSTEM" }
            Text {
                visible: root.tempC > 0
                text: Math.round(root.tempC) + "°C"
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                font.bold: true
                color: root.tempC >= 80 ? Theme.error : (root.tempC >= 65 ? Theme.warning : Theme.on_surface_variant)
            }
        }

        // CPU meter row
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: "󰻠"
                    color: root.usageColor(root.cpuPercent)
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                }
                Text {
                    text: "CPU"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
                Item { Layout.fillWidth: true }
                Text {
                    visible: root.loadText !== "—"
                    text: "load " + root.loadText
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                }
                Text {
                    text: Math.round(root.cpuPercent) + "%"
                    color: root.usageColor(root.cpuPercent)
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 5
                radius: 2
                color: Theme.surface_variant

                Rectangle {
                    width: Math.max(2, parent.width * Math.min(1, root.cpuPercent / 100))
                    height: parent.height
                    radius: 2
                    color: root.usageColor(root.cpuPercent)
                    Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutQuad } }
                }
            }
        }

        // Live CPU history sparkline
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 44
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.surface_variant, 0.7)
            border.width: 1
            border.color: Theme.alpha(Theme.outline_variant, 0.7)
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
                    const pc = Qt.color(Theme.primary);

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
                    ctx.strokeStyle = String(Theme.primary);
                    ctx.lineWidth = 1.6;
                    ctx.stroke();
                }
            }
        }

        // RAM meter row
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: "󰍛"
                    color: Theme.secondary
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                }
                Text {
                    text: "RAM"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.memText + " (" + Math.round(root.memPercent) + "%)"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 5
                radius: 2
                color: Theme.surface_variant

                Rectangle {
                    width: Math.max(2, parent.width * Math.min(1, root.memPercent / 100))
                    height: parent.height
                    radius: 2
                    color: root.memPercent >= 85 ? Theme.error : Theme.secondary
                    Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutQuad } }
                }
            }
        }

        // Disk / meter row
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: "󰋊"
                    color: Theme.color6
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                }
                Text {
                    text: "Disk /"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.diskText + " (" + Math.round(root.diskPercent) + "%)"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 4
                radius: 2
                color: Theme.surface_variant

                Rectangle {
                    width: Math.max(2, parent.width * Math.min(1, root.diskPercent / 100))
                    height: parent.height
                    radius: 2
                    color: root.diskPercent >= 90 ? Theme.error : Theme.color6
                    Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutQuad } }
                }
            }
        }

        // Per-core utilization grid
        RowLayout {
            visible: root.corePercents.length > 0
            Layout.fillWidth: true
            Layout.topMargin: 2
            spacing: 3
            Layout.preferredHeight: 26

            Repeater {
                model: root.corePercents.slice(0, 16)
                delegate: Rectangle {
                    required property real modelData
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 2
                    color: Theme.surface_variant

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: Math.max(2, parent.height * Math.min(1, parent.modelData / 100))
                        radius: 2
                        color: root.usageColor(parent.modelData)
                        Behavior on height { NumberAnimation { duration: 250 } }
                    }
                }
            }
        }

        // Top processes + uptime
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 2
            Text {
                text: "TOP PROCESSES"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
                font.bold: true
                font.letterSpacing: 0.6
            }
            Item { Layout.fillWidth: true }
            Text {
                visible: root.uptimeText !== "—"
                text: "Up " + root.uptimeText
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: root.topProcs
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        Layout.fillWidth: true
                        text: String(parent.modelData.name || "")
                        elide: Text.ElideRight
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                    }
                    Text {
                        text: String(parent.modelData.cpu || "0") + "% CPU"
                        color: Theme.primary
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                    }
                    Text {
                        text: String(parent.modelData.mem || "0") + "% MEM"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                    }
                }
            }
        }
    }
}
