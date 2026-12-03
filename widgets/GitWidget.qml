import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root

    widgetId: "git"
    title: "GIT PULSE"
    icon: "󰊢"
    minWidth: 235
    minHeight: 140
    maxWidth: 560
    maxHeight: 420
    compactWidth: 296
    compactHeight: 158
    expandedWidth: 400
    expandedHeight: 300

    readonly property string configuredRepoPath: {
        const data = Config.desktopWidgetData;
        if (!data) return "";
        const raw = data["git_repo"];
        if (typeof raw === "string" && raw.trim().length > 0) return raw.trim();
        if (raw && typeof raw === "object") {
            const p = String(raw.path || raw.repo || "").trim();
            if (p.length > 0) return p;
        }
        const cfg = data["git_cfg"];
        if (cfg && typeof cfg === "object") {
            const p = String(cfg.path || cfg.repo || "").trim();
            if (p.length > 0) return p;
        }
        return "";
    }
    property string detectedRepoPath: ""
    readonly property string repoPath: configuredRepoPath.length > 0 ? configuredRepoPath : detectedRepoPath
    onConfiguredRepoPathChanged: refresh()
    property string branchName: "—"
    property int dirtyCount: 0
    property bool repoValid: true
    property bool repoUnconfigured: false
    property var commits: []

    function refresh() {
        if (!visible || ShellState.screenLocked || root.widgetPaused || gitProc.running) return;
        const p = configuredRepoPath.length > 0 ? Config.expandHome(configuredRepoPath) : "";
        const cfgDir = Config.configDir ? Config.expandHome(Config.configDir) : "";
        gitProc.command = [
            "sh", "-c",
            "repo=\"$1\"; cfgdir=\"$2\"; " +
            "if [ -z \"$repo\" ]; then " +
            "  if [ -n \"$cfgdir\" ] && { [ -d \"$cfgdir/.git\" ] || [ -f \"$cfgdir/.git\" ]; }; then repo=\"$cfgdir\"; fi; " +
            "fi; " +
            "if [ -z \"$repo\" ]; then " +
            "  for base in \"$HOME/Projects\" \"$HOME/projects\" \"$HOME/dev\" \"$HOME/src\" \"$HOME/code\"; do " +
            "    [ -d \"$base\" ] || continue; " +
            "    for d in \"$base\"/*; do " +
            "      if [ -d \"$d/.git\" ] || [ -f \"$d/.git\" ]; then repo=\"$d\"; break 2; fi; " +
            "    done; " +
            "  done; " +
            "fi; " +
            "if [ -z \"$repo\" ]; then printf 'NO_REPO\\n'; exit 0; fi; " +
            "cd \"$repo\" 2>/dev/null && git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { printf 'NOT_REPO\\n'; exit 0; }; " +
            "printf 'REPO:%s\\n' \"$repo\"; " +
            "git rev-parse --abbrev-ref HEAD 2>/dev/null; " +
            "printf '===\\n'; git status --porcelain 2>/dev/null | wc -l; " +
            "printf '===\\n'; git log -n 5 --format='%h%x1f%s%x1f%cr' 2>/dev/null",
            "_", p, cfgDir
        ];
        gitProc.running = true;
    }

    Process {
        id: gitProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (!raw || raw === "NO_REPO") {
                    root.detectedRepoPath = "";
                    root.repoUnconfigured = true;
                    root.repoValid = false;
                    root.branchName = "—";
                    root.dirtyCount = 0;
                    root.commits = [];
                    return;
                }
                if (raw === "NOT_REPO") {
                    root.repoUnconfigured = false;
                    root.repoValid = false;
                    root.branchName = "—";
                    root.dirtyCount = 0;
                    root.commits = [];
                    return;
                }
                let body = text;
                if (body.indexOf("REPO:") === 0) {
                    const nl = body.indexOf("\n");
                    if (nl >= 0) {
                        const resolved = body.slice(5, nl).trim();
                        if (root.configuredRepoPath.length === 0) root.detectedRepoPath = resolved;
                        body = body.slice(nl + 1);
                    }
                }
                const sec = body.split("===\n");
                if (sec.length >= 3) {
                    root.repoUnconfigured = false;
                    root.repoValid = true;
                    root.branchName = (sec[0] || "—").trim() || "—";
                    root.dirtyCount = parseInt((sec[1] || "0").trim()) || 0;
                    const lines = (sec[2] || "").trim().split("\n").filter(l => l.length > 0);
                    root.commits = lines.map(l => {
                        const p = l.split("\x1f");
                        return { hash: p[0] || "", msg: p[1] || "", when: p[2] || "" };
                    });
                } else {
                    root.repoUnconfigured = false;
                    root.repoValid = false;
                    root.branchName = "—";
                    root.dirtyCount = 0;
                    root.commits = [];
                }
            }
        }
    }

    Timer { interval: 20000; running: root.visible && root.isStackTop && !ShellState.screenLocked && !root.widgetPaused; repeat: true; onTriggered: root.refresh() }
    onWidgetPausedChanged: if (!widgetPaused && visible && isStackTop) refresh()
    Component.onCompleted: refresh()

    headerActions: [
        Rectangle {
            width: 20; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: rM.containsMouse ? Theme.alpha(Theme.primary, 0.2) : "transparent"
            Text { anchors.centerIn: parent; text: "󰑐"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea { id: rM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.refresh() }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 7

        RowLayout {
            Layout.fillWidth: true; spacing: 8
            Text { text: "󰘬 " + root.branchName; color: root.repoValid ? Theme.primary : Theme.outline; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize; font.bold: true }
            Item { Layout.fillWidth: true }
            Rectangle {
                width: stLbl.implicitWidth + 10; height: 18; radius: 3
                color: root.repoUnconfigured
                    ? Theme.surface_variant
                    : (!root.repoValid
                        ? Theme.alpha(Theme.error, 0.2)
                        : (root.dirtyCount > 0 ? Theme.alpha(Theme.warning, 0.2) : Theme.alpha(Theme.success, 0.2)))
                Text {
                    id: stLbl; anchors.centerIn: parent
                    text: root.repoUnconfigured ? "unset" : (!root.repoValid ? "not a repo" : (root.dirtyCount > 0 ? (root.dirtyCount + " dirty") : "clean"))
                    color: root.repoUnconfigured ? Theme.on_surface_variant : (!root.repoValid ? Theme.error : (root.dirtyCount > 0 ? Theme.warning : Theme.success))
                    font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                }
            }
        }

        Text {
            Layout.fillWidth: true
            text: root.repoPath.length > 0 ? Config.tildePath(root.repoPath) : "Set repo in Launcher → Widgets (edit icon)"
            elide: Text.ElideMiddle; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 10
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

        Text {
            visible: root.repoUnconfigured
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: "No git repo found. Set repo path in Launcher → Widgets (edit icon)."
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily; font.pixelSize: 10
        }

        Repeater {
            model: root.commits.slice(0, (root.expanded || root.isTall) ? 5 : 2)
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true; spacing: 6
                Text { text: parent.modelData.hash; color: Theme.secondary; font.family: Theme.fontFamily; font.pixelSize: 10 }
                Text { Layout.fillWidth: true; text: parent.modelData.msg; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                Text { visible: root.isWide; text: parent.modelData.when; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9 }
            }
        }

        Item { Layout.fillHeight: true }
    }
}
