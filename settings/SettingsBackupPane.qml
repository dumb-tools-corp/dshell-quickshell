import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."
import "../popups"
import "../launcher"

// Shell config backup / restore and dependency diagnostics.
// Moved here from the Control Center System Status view.
ColumnLayout {
    id: root

    property string depCheckResult: ""

    // Shell performance / rendering watchdog state (scripts/shell-watchdog.py)
    property var watchdogData: ({})
    property var unitRows: []
    property string backendMode: "software"
    property bool keepWarmLocal: false
    readonly property bool keepWarmChecked: typeof Config["keepSurfacesWarm"] !== "undefined"
        ? !!Config["keepSurfacesWarm"] : root.keepWarmLocal
    readonly property var qtInfo: (root.watchdogData && root.watchdogData.qt) ? root.watchdogData.qt : ({})
    readonly property bool qtBadgeKnown: root.qtInfo.abiCompatible === true || root.qtInfo.abiCompatible === false
    readonly property bool qtBadgeOk: root.qtInfo.abiCompatible === true
    readonly property string qtBadgeText: !root.qtBadgeKnown
        ? "Qt ABI unknown"
        : (root.qtBadgeOk
            ? "Qt ABI OK · " + String(root.qtInfo.linkedQt || "?") + " / " + String(root.qtInfo.runtimeQt || "?")
            : "Qt ABI mismatch — see details")

    function fmtRss(mb) {
        if (mb === null || mb === undefined || isNaN(Number(mb))) return "— RSS";
        return Number(mb).toFixed(1) + " MB";
    }

    function refreshWatchdog() {
        if (!watchdogStatusProc.running) watchdogStatusProc.running = true;
    }

    function applyWatchdog(data) {
        root.watchdogData = data || ({});
        if (root.watchdogData.backend === "gpu" || root.watchdogData.backend === "software")
            root.backendMode = root.watchdogData.backend;
        const units = root.watchdogData.units || ({});
        const order = ["quickshell.service", "dtheme-watch.service", "cliphist.service", "hypridle.service", "dsearch"];
        const rows = [];
        for (let i = 0; i < order.length; i++) {
            const name = order[i];
            const u = units[name] || ({});
            rows.push({
                unit: name,
                state: String(u.state || "unknown"),
                active: !!u.active,
                rssMb: u.rssMb !== undefined ? u.rssMb : null,
                restartable: name !== "dsearch"
            });
        }
        root.unitRows = rows;
    }

    function restartUnit(unit) {
        watchdogRestartProc.command = [
            "python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/shell-watchdog.py",
            "restart-unit", "--unit", String(unit)
        ];
        watchdogRestartProc.running = true;
    }

    function setBackend(mode) {
        const m = String(mode || "");
        if (m !== "software" && m !== "gpu") return;
        watchdogBackendProc.command = [
            "python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/shell-watchdog.py",
            "set-backend", "--mode", m
        ];
        watchdogBackendProc.running = true;
    }

    function toggleKeepSurfacesWarm() {
        const next = !root.keepWarmChecked;
        if (typeof Config["keepSurfacesWarm"] !== "undefined") {
            Config.set("keepSurfacesWarm", next);
        } else {
            root.keepWarmLocal = next;
            Notify.status("Keep Surfaces Warm will persist once its Config key is wired");
        }
    }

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

    Process {
        id: watchdogStatusProc
        command: ["python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/shell-watchdog.py", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.applyWatchdog(JSON.parse(String(text || ""))); } catch (e) {}
            }
        }
    }

    Process {
        id: watchdogRestartProc
        command: ["python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/shell-watchdog.py", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(String(text || ""));
                    if (data && data.ok) Notify.status("Restarted " + String(data.unit || "service"));
                    else Notify.status("Restart failed: " + String((data && data.error) || "unknown error"));
                } catch (e) { Notify.status("Restart failed"); }
                root.refreshWatchdog();
            }
        }
    }

    Process {
        id: watchdogBackendProc
        command: ["python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/shell-watchdog.py", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(String(text || ""));
                    if (data && data.ok) {
                        root.backendMode = String(data.mode || root.backendMode);
                        Notify.status("Render backend saved — restart the shell to apply");
                    } else {
                        Notify.status("Could not save render backend");
                    }
                } catch (e) { Notify.status("Could not save render backend"); }
                root.refreshWatchdog();
            }
        }
    }

    WidgetsPackageInstaller {
        id: widgetInstaller
    }

    Component.onCompleted: root.refreshWatchdog()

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

            BaseButton {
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

            BaseButton {
                fillWidth: true
                variant: "outlined"
                size: "sm"
                icon: "folder-open"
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

            BaseButton {
                fillWidth: true
                variant: "outlined"
                size: "sm"
                icon: "list-checks"
                label: depCheckProc.running ? "Checking…" : "Check Deps"
                onClicked: if (!depCheckProc.running) depCheckProc.running = true
            }

            BaseButton {
                fillWidth: true
                variant: "outlined"
                size: "sm"
                icon: "package-plus"
                label: widgetInstaller.installing ? "Installing…" : "Install Widget"
                enabled: !widgetInstaller.installing
                onClicked: widgetInstaller.openFolderPicker("installWidget", "Install Widget Package", "Install", true, "")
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

    // =========================================================================
    // SHELL PERFORMANCE, RENDERING & WATCHDOG
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 4
            text: "SHELL PERFORMANCE, RENDERING & WATCHDOG"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
            font.letterSpacing: 0.6
        }

        BaseCard {
            variant: "outlined"
            padding: 16
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "Rendering Backend"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "Software is the low-memory default; GPU uses Vulkan. Applies after a shell restart."
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        wrapMode: Text.WordWrap
                    }
                }

                BaseConnectedButtonGroup {
                    options: [
                        { value: "software", label: "Software" },
                        { value: "gpu", label: "GPU Hardware" }
                    ]
                    currentValue: root.backendMode
                    onSelected: (v) => root.setBackend(v)
                }

                BaseButton {
                    variant: "tonal"
                    size: "xs"
                    icon: "rotate-ccw"
                    label: "Restart Shell"
                    onClicked: root.restartUnit("quickshell.service")
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.outline_variant
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "Keep Surfaces Warm (Low-Latency Mode)"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "Keeps popup surfaces pre-rendered so first open has no cold-start jank (uses slightly more memory)."
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        wrapMode: Text.WordWrap
                    }
                }

                BaseSwitch {
                    checked: root.keepWarmChecked
                    onToggled: root.toggleKeepSurfacesWarm()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: qtBadgeLabel.implicitWidth + 16
                    radius: Theme.windowRounding
                    color: root.qtBadgeKnown
                        ? (root.qtBadgeOk ? Theme.primaryContainer : Theme.alpha(Theme.error, 0.22))
                        : Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: root.qtBadgeKnown && !root.qtBadgeOk ? Theme.error : Theme.outline_variant

                    Text {
                        id: qtBadgeLabel
                        anchors.centerIn: parent
                        text: root.qtBadgeText
                        color: root.qtBadgeKnown && !root.qtBadgeOk ? Theme.error : Theme.on_primary_container
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                    }
                }

                Item { Layout.fillWidth: true }

                BaseButton {
                    variant: "outlined"
                    size: "xs"
                    icon: "refresh-cw"
                    label: watchdogStatusProc.running ? "Refreshing…" : "Refresh"
                    onClicked: root.refreshWatchdog()
                }
            }

            Text {
                visible: String(root.qtInfo.detail || "").length > 0
                Layout.fillWidth: true
                text: String(root.qtInfo.detail || "")
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                wrapMode: Text.WordWrap
            }
        }

        BaseCard {
            variant: "outlined"
            padding: 16
            spacing: 6

            Repeater {
                model: root.unitRows

                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.preferredWidth: 8
                        Layout.preferredHeight: 8
                        radius: Theme.windowRounding
                        color: modelData.active ? Theme.primary : Theme.error
                        opacity: modelData.active ? 1.0 : 0.75
                    }

                    Text {
                        Layout.fillWidth: true
                        text: modelData.unit
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        elide: Text.ElideRight
                    }

                    Text {
                        text: modelData.state + " · " + root.fmtRss(modelData.rssMb)
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                    }

                    BaseButton {
                        visible: modelData.restartable
                        variant: "outlined"
                        size: "xs"
                        icon: "rotate-ccw"
                        label: "Restart"
                        onClicked: root.restartUnit(modelData.unit)
                    }
                }
            }

            Text {
                visible: root.unitRows.length === 0
                Layout.fillWidth: true
                text: "Subsystem status unavailable — press Refresh."
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }
    }
}
