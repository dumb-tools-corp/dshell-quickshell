import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

// Shell config backup / restore and dependency diagnostics.
// Moved here from the Control Center System Status view.
ColumnLayout {
    id: root

    property string depCheckResult: ""

    spacing: 16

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
        spacing: 8

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            text: "BACKUP & DIAGNOSTICS"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
            font.letterSpacing: 0.6
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            M3Button {
                fillWidth: true
                variant: "tonal"
                size: "sm"
                icon: "save"
                label: "Export Backup"
                onClicked: {
                    Quickshell.execDetached([
                        "sh", "-c",
                        "ts=$(date +%Y%m%d-%H%M); cp -f -- \"$1\" \"$HOME/dshell-backup-$ts.json\"",
                        "_", Config.configPath
                    ]);
                    Notify.status("Exported ~/dshell-backup-*.json");
                }
            }

            M3Button {
                fillWidth: true
                variant: "outlined"
                size: "sm"
                icon: "folder_open"
                label: "Restore Latest"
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

            M3Button {
                fillWidth: true
                variant: "outlined"
                size: "sm"
                icon: "checklist"
                label: depCheckProc.running ? "Checking…" : "Check Deps"
                onClicked: if (!depCheckProc.running) depCheckProc.running = true
            }
        }

        Text {
            visible: root.depCheckResult.length > 0
            Layout.fillWidth: true
            Layout.leftMargin: 4
            text: root.depCheckResult
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.WordWrap
        }
    }
}
