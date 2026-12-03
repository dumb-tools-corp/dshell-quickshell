import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "WidgetUtils.js" as WidgetUtils
import ".."

WidgetFrame {
    id: root
    widgetId: "pacman"
    title: pkgManager === "apt" ? "APT UPDATES" : (pkgManager === "dnf" ? "DNF UPDATES" : (pkgManager === "pacman" ? "ARCH UPDATES" : "PACKAGE UPDATES"))
    icon: "󰣇"
    minWidth: 220; minHeight: 132; maxWidth: 440; maxHeight: 340
    compactWidth: 268; compactHeight: 152; expandedWidth: 360; expandedHeight: 260

    readonly property int intervalMs: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["pacman_cfg"];
        return Math.max(5, parseInt(d && d.intervalMin) || 30) * 60000;
    }

    property string pkgManager: "pacman"
    property var pendingList: []
    property bool checking: false
    property string lastChecked: "—"
    property bool _hydrated: false
    isAsyncWidget: true
    hasData: lastChecked !== "—" || pendingList.length > 0

    function hydrateAndMaybeFetch(force) {
        if (!visible || (!force && (ShellState.screenLocked || root.widgetPaused))) return;
        if (!RuntimeState.isLoaded && !force) return;
        const entry = RuntimeState.getCache("pacman", root.intervalMs);
        if (entry.hit && entry.data) {
            if (entry.data.pkgManager) root.pkgManager = String(entry.data.pkgManager);
            root.pendingList = Array.isArray(entry.data.pendingList) ? entry.data.pendingList : [];
            root.lastChecked = entry.updatedAtMs > 0 ? Qt.formatTime(new Date(entry.updatedAtMs), "HH:mm") : String(entry.data.lastChecked || "—");
            root._hydrated = true;
        }
        if (force || !entry.hit || entry.stale) refresh();
    }

    function refresh() {
        if (chkProc.running) return;
        checking = true;
        chkProc.running = true;
    }

    function startUpgrade() {
        if (upgradeProc.running || root.pkgManager === "none") return;
        let cmdStr = "sudo pacman -Syu";
        if (root.pkgManager === "apt") cmdStr = "sudo apt update && sudo apt upgrade";
        else if (root.pkgManager === "dnf") cmdStr = "sudo dnf upgrade";
        upgradeProc.command = WidgetUtils.terminalExecArgs(
            Config.terminalCmd,
            ["sh", "-lc", cmdStr + "; echo; read -p 'Press Enter to close...'"]
        );
        upgradeProc.running = true;
    }

    Process {
        id: chkProc
        command: [
            "sh", "-c",
            "if command -v checkupdates >/dev/null 2>&1; then " +
            "  printf 'PM:pacman\\n'; checkupdates 2>/dev/null; rc=$?; [ $rc -eq 0 ] || [ $rc -eq 2 ] && exit 0; pacman -Qu 2>/dev/null || true; " +
            "elif command -v pacman >/dev/null 2>&1; then " +
            "  printf 'PM:pacman\\n'; pacman -Qu 2>/dev/null || true; " +
            "elif command -v apt >/dev/null 2>&1; then " +
            "  printf 'PM:apt\\n'; apt list --upgradable 2>/dev/null | sed '1d' || true; " +
            "elif command -v dnf >/dev/null 2>&1; then " +
            "  printf 'PM:dnf\\n'; dnf check-update -q 2>/dev/null | awk 'NF>=2 && $1 !~ /^Last|^Obsoleting/' || true; " +
            "else " +
            "  printf 'PM:none\\n'; " +
            "fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                root.checking = false;
                const rawLines = text.trim().length > 0 ? text.trim().split("\n") : [];
                let pm = root.pkgManager;
                let lines = rawLines;
                if (rawLines.length > 0 && rawLines[0].indexOf("PM:") === 0) {
                    pm = rawLines[0].slice(3).trim() || "none";
                    lines = rawLines.slice(1).filter(l => l.trim().length > 0);
                }
                root.pkgManager = pm;
                root.pendingList = lines;
                root.lastChecked = Qt.formatTime(new Date(), "HH:mm");
                RuntimeState.setCache("pacman", { pkgManager: pm, pendingList: lines, lastChecked: root.lastChecked });
            }
        }
        onExited: root.checking = false
    }

    Process {
        id: upgradeProc
        onExited: root.refresh()
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() { if (RuntimeState.isLoaded && !root._hydrated) root.hydrateAndMaybeFetch(false); }
    }

    Timer { interval: 60000; running: root.visible && root.isStackTop && !ShellState.screenLocked && !root.widgetPaused; repeat: true; onTriggered: root.hydrateAndMaybeFetch(false) }
    onWidgetPausedChanged: if (!widgetPaused && visible && isStackTop) hydrateAndMaybeFetch(false)
    Component.onCompleted: hydrateAndMaybeFetch(false)

    headerActions: [
        Rectangle {
            width: 20; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: rfM.containsMouse ? Theme.surface_variant : "transparent"
            Text { anchors.centerIn: parent; text: "󰑐"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea { id: rfM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.refresh() }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Column {
                Text {
                    text: root.checking
                        ? "Checking…"
                        : (root.pkgManager === "none"
                            ? "No supported PM"
                            : (root.pendingList.length === 0 ? "Up to date" : (root.pendingList.length + " updates")))
                    color: root.pkgManager === "none"
                        ? Theme.on_surface_variant
                        : (root.pendingList.length > 0 ? Theme.warning : Theme.success)
                    font.family: Theme.fontFamily; font.pixelSize: 18; font.bold: true
                }
                Text {
                    text: "Checked " + root.lastChecked
                    color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9
                }
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                visible: root.pkgManager !== "none"
                width: 70; height: 26; radius: 4
                color: upM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.18)
                border.width: 1; border.color: Theme.primary
                Text { anchors.centerIn: parent; text: upgradeProc.running ? "Running" : "Upgrade"; color: upM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                MouseArea {
                    id: upM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.startUpgrade()
                }
            }
        }

        ListView {
            visible: (root.expanded || root.isTall) && root.pendingList.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 3
            model: root.pendingList.slice(0, 20)
            delegate: Text {
                required property string modelData
                width: ListView.view.width
                text: modelData
                elide: Text.ElideRight
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily; font.pixelSize: 9
            }
        }

        Item { Layout.fillHeight: true; visible: !((root.expanded || root.isTall) && root.pendingList.length > 0) }
    }
}
