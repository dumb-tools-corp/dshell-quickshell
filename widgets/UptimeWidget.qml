import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root
    widgetId: "uptime"
    title: "SYSTEM UPTIME"
    icon: "󰌢"
    minWidth: 225; minHeight: 136; maxWidth: 440; maxHeight: 300
    compactWidth: 276; compactHeight: 156; expandedWidth: 360; expandedHeight: 232

    property string upStr: "…"
    property string kernel: "…"
    property string loadAvg: "…"
    property string pkgCount: "…"
    property string pkgMgrName: ""
    property string distroName: "LINUX"

    Process {
        id: infoProc
        command: [
            "sh", "-c",
            "up=$(awk '{d=int($1/86400);h=int(($1%86400)/3600);m=int(($1%3600)/60); if(d>0) printf \"%dd %dh %dm\",d,h,m; else printf \"%dh %dm\",h,m}' /proc/uptime); " +
            "krn=$(uname -r); " +
            "ld=$(awk '{print $1, $2, $3}' /proc/loadavg); " +
            "os=$(awk -F= '/^NAME=/{gsub(/\"/,\"\",$2); print toupper($2); exit}' /etc/os-release 2>/dev/null); [ -z \"$os\" ] && os='LINUX'; " +
            "pm=''; cnt='—'; " +
            "if command -v pacman >/dev/null 2>&1; then pm='pacman'; cnt=$(pacman -Qq 2>/dev/null | wc -l); " +
            "elif command -v dpkg-query >/dev/null 2>&1; then pm='dpkg'; cnt=$(dpkg-query -f '.\\n' -W 2>/dev/null | wc -l); " +
            "elif command -v rpm >/dev/null 2>&1; then pm='rpm'; cnt=$(rpm -qa 2>/dev/null | wc -l); " +
            "elif command -v apk >/dev/null 2>&1; then pm='apk'; cnt=$(apk list -I 2>/dev/null | wc -l); " +
            "elif command -v xbps-query >/dev/null 2>&1; then pm='xbps'; cnt=$(xbps-query -l 2>/dev/null | wc -l); " +
            "fi; " +
            "printf '%s|%s|%s|%s|%s|%s\\n' \"$up\" \"$krn\" \"$ld\" \"$cnt\" \"$pm\" \"$os\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split("|");
                if (p.length >= 6) {
                    root.upStr = p[0];
                    root.kernel = p[1];
                    root.loadAvg = p[2];
                    root.pkgCount = p[3].trim();
                    root.pkgMgrName = p[4].trim();
                    root.distroName = p[5].trim() || "LINUX";
                }
            }
        }
    }

    Timer { interval: 30000; running: root.visible && root.isStackTop && !ShellState.screenLocked && !root.widgetPaused; repeat: true; onTriggered: if (!infoProc.running) infoProc.running = true }
    onWidgetPausedChanged: if (!widgetPaused && visible && isStackTop && !infoProc.running) infoProc.running = true
    Component.onCompleted: if (!ShellState.screenLocked && !root.widgetPaused) infoProc.running = true

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 7

        RowLayout {
            Layout.fillWidth: true
            Text { text: root.upStr; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 20; font.bold: true }
            Item { Layout.fillWidth: true }
            Text { text: root.distroName; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

        RowLayout {
            Layout.fillWidth: true
            Text { text: "Kernel"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
            Item { Layout.fillWidth: true }
            Text { text: root.kernel; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
        }
        RowLayout {
            Layout.fillWidth: true
            Text { text: "Load (1/5/15m)"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
            Item { Layout.fillWidth: true }
            Text { text: root.loadAvg; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
        }
        RowLayout {
            Layout.fillWidth: true
            Text { text: "Packages"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
            Item { Layout.fillWidth: true }
            Text { text: root.pkgMgrName.length > 0 ? (root.pkgCount + " " + root.pkgMgrName) : root.pkgCount; color: Theme.success; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
        }
    }
}
