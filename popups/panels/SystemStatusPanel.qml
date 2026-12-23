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
    readonly property string avatarPath: {
        const home = Quickshell.env("HOME") || "";
        return home.length > 0 ? ("file://" + home + "/.face?v=" + ShellState.avatarRevision) : "";
    }

    property bool _ownsFilePicker: false

    function pickAvatar() {
        if (avatarPickProc.running || avatarSetProc.running) return;
        root._ownsFilePicker = true;
        ShellState.filePickerOpen = true;
        avatarPickProc.running = true;
    }

    Timer {
        id: pickerReleaseTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (root._ownsFilePicker) {
                root._ownsFilePicker = false;
                ShellState.filePickerOpen = false;
            }
        }
    }

    Process {
        id: avatarPickProc
        command: [Config.helperBin, "pick-image", "Select Lockscreen & SDDM Avatar"]
        stdout: StdioCollector {
            onStreamFinished: {
                let picked = "";
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    if (obj && Array.isArray(obj.paths) && obj.paths.length > 0) {
                        picked = String(obj.paths[0] || "").trim();
                    }
                } catch (e) {}
                pickerReleaseTimer.restart();
                if (picked.length > 0) {
                    avatarSetProc.command = [Config.helperBin, "set-avatar", picked];
                    avatarSetProc.running = true;
                }
            }
        }
        onExited: pickerReleaseTimer.restart()
    }

    Process {
        id: avatarSetProc
        stdout: StdioCollector {
            onStreamFinished: {
                let ok = false;
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    ok = !!(obj && obj.ok);
                } catch (e) {}
                if (ok) {
                    ShellState.avatarRevision += 1;
                    // Also sync .png copy for SDDM greeter safely (no fixed tmp path or symlink follow)
                    Quickshell.execDetached(["sh", "-c",
                        "DIR=/var/lib/sddm-quickshell; " +
                        "if [ -d \"$DIR\" ] && [ ! -L \"$DIR\" ] && [ -w \"$DIR\" ] && [ -f \"$HOME/.face\" ] && [ ! -L \"$HOME/.face\" ]; then " +
                        "TMP=$(mktemp \"$DIR/.face.XXXXXX\") || exit 0; trap 'rm -f \"$TMP\"' EXIT; " +
                        "cp -f -- \"$HOME/.face\" \"$TMP\" && chmod 664 \"$TMP\" && mv -f -- \"$TMP\" \"$DIR/face.png\" && trap - EXIT; fi"
                    ]);
                    Notify.status("Updated lockscreen & SDDM avatar");
                } else {
                    Notify.status("Failed to update avatar");
                }
            }
        }
    }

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
            telemetrySection.repaintSparkline();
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
        if (!ShellHealth.checked) ShellHealth.runProbe();
        ShellHealth.refreshMemory();
        ShellHealth.refreshServices();
        root.pollSysStats();
    }

    onActiveChanged: {
        if (active) root.refreshAll();
    }

    Component.onCompleted: {
        if (root.active) root.refreshAll();
    }

    Component.onDestruction: {
        pickerReleaseTimer.stop();
        if (root._ownsFilePicker) {
            root._ownsFilePicker = false;
            ShellState.filePickerOpen = false;
        }
    }

    spacing: 12

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        IconButton {
            visible: root.showBack
            glyph: "chevron_left"
            Accessible.role: Accessible.Button
            Accessible.name: "Back"
            onClicked: root.backClicked()
        }

        // Clickable circular user avatar -> opens native image picker to change LockScreen & SDDM icon
        Rectangle {
            id: avatarBtn
            Layout.preferredWidth: 22
            Layout.preferredHeight: 22
            Layout.alignment: Qt.AlignVCenter
            radius: 11
            color: avatarBtnM.containsMouse ? Theme.primaryContainer : Theme.surfaceContainerHigh
            border.width: 1
            border.color: avatarBtnM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.38)
            clip: true
            Accessible.role: Accessible.Button
            Accessible.name: "Change lockscreen and SDDM avatar"

            Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
            Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

            Image {
                id: statusAvatarImg
                anchors.fill: parent
                source: root.avatarPath
                sourceSize: Qt.size(44, 44)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                visible: status === Image.Ready
            }

            M3Icon {
                anchors.centerIn: parent
                visible: statusAvatarImg.status !== Image.Ready
                icon: "account_circle"
                size: 15
                color: Theme.primary
            }

            // Subtle hover scrim with edit glyph
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: Theme.alpha(Theme.background, 0.58)
                visible: avatarBtnM.containsMouse
                M3Icon {
                    anchors.centerIn: parent
                    icon: "photo_camera"
                    size: 10
                    color: Theme.foreground
                }
            }

            MouseArea {
                id: avatarBtnM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.pickAvatar()
            }
        }

        Text {
            Layout.fillWidth: true
            text: root.userName
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            font.bold: true
            color: Theme.foreground
        }

        RowLayout {
            visible: ShellHealth.hasIssues
            spacing: 6

            Rectangle {
                width: 6
                height: 6
                radius: 3
                color: ShellHealth.alertSeverity === "error" ? Theme.error : Theme.warning
            }

            Text {
                text: ShellHealth.issueCount + (ShellHealth.issueCount === 1 ? " issue" : " issues")
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                font.bold: true
                color: ShellHealth.alertSeverity === "error" ? Theme.error : Theme.warning
            }
        }
    }

    Divider {}

    // Active shell health issue cards (shown only when an issue exists)
    ColumnLayout {
        visible: ShellHealth.hasIssues
        Layout.fillWidth: true
        spacing: 6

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

    Divider { visible: ShellHealth.hasIssues }

    // ---- CPU & SYSTEM MONITOR ----
    SystemStatusTelemetrySection {
        id: telemetrySection
        panel: root
    }

    Divider {}

    // ---- SHELL CONFIG BACKUP, RESTORE & DEPENDENCY CHECK ----
    property string depCheckResult: ""

    Process {
        id: depCheckProc
        command: [
            "sh", "-c",
            "missing=''; " +
            "for b in dctl dtheme dsearch cliphist wtype powerprofilesctl udisksctl checkupdates; do " +
            "  command -v \"$b\" >/dev/null 2>&1 || missing=\"$missing $b\"; " +
            "done; " +
            "if [ -z \"$missing\" ]; then echo 'All 8 shell tools installed'; else echo \"Missing:$missing\"; fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: root.depCheckResult = String(text || "").trim()
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        SectionLabel {
            title: "BACKUP & DIAGNOSTICS"
            detail: root.depCheckResult.length > 0 ? root.depCheckResult : ""
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 28
                radius: Theme.controlRadius
                color: expM.containsMouse ? Theme.primaryContainer : Theme.surface_variant
                border.width: 1
                border.color: expM.containsMouse ? Theme.primary : Theme.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: "Export Backup"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    font.bold: true
                    color: expM.containsMouse ? Theme.primary : Theme.foreground
                }
                MouseArea {
                    id: expM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Quickshell.execDetached([
                            "sh", "-c",
                            "ts=$(date +%Y%m%d-%H%M); cp -f -- \"$1\" \"$HOME/dshell-backup-$ts.json\"",
                            "_", Config.configPath
                        ]);
                        Notify.status("Exported ~/dshell-backup-*.json");
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 28
                radius: Theme.controlRadius
                color: rstM.containsMouse ? Theme.surfaceContainerHigh : Theme.surface_variant
                border.width: 1
                border.color: rstM.containsMouse ? Theme.primary : Theme.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: "Restore Latest"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    font.bold: true
                    color: Theme.foreground
                }
                MouseArea {
                    id: rstM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Quickshell.execDetached([
                            "sh", "-c",
                            "latest=$(ls -1t \"$HOME\"/dshell-backup-*.json 2>/dev/null | head -n1); " +
                            "if [ -n \"$latest\" ]; then cp -f -- \"$latest\" \"$1\"; fi",
                            "_", Config.configPath
                        ]);
                        Notify.status("Restored latest backup (if present)");
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 28
                radius: Theme.controlRadius
                color: depM.containsMouse ? Theme.surfaceContainerHigh : Theme.surface_variant
                border.width: 1
                border.color: depM.containsMouse ? Theme.primary : Theme.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: "Check Deps"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    font.bold: true
                    color: Theme.foreground
                }
                MouseArea {
                    id: depM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (!depCheckProc.running) depCheckProc.running = true
                }
            }
        }
    }
}
