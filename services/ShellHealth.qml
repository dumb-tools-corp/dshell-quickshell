pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Deferred startup dependency probe (3s after boot for zero startup cost)
// and centralized runtime health / daemon crash issue tracker.
Singleton {
    id: root

    property bool checked: false
    property var missingTools: []
    property var issues: []           // [{ id, message, severity, ts }]
    readonly property bool hasIssues: issues.length > 0
    readonly property int issueCount: issues.length

    // Live self-memory telemetry (updated every 15s from /proc/$PPID/status)
    property real rssMb: 0
    property real anonMb: 0
    readonly property string memorySummary: rssMb > 0
        ? (Math.round(rssMb) + " MB RSS (" + Math.round(anonMb) + " MB heap)")
        : "—"

    function reportIssue(id, msg, severity) {
        const key = String(id || "").trim();
        const message = String(msg || "").trim();
        if (!key || !message) return;
        const sev = (severity === "error" || severity === "info") ? severity : "warning";
        const next = Array.isArray(root.issues) ? root.issues.slice() : [];
        let found = false;
        for (let i = 0; i < next.length; i++) {
            if (next[i] && next[i].id === key) {
                next[i] = { id: key, message: message, severity: sev, ts: Date.now() };
                found = true;
                break;
            }
        }
        if (!found) {
            next.push({ id: key, message: message, severity: sev, ts: Date.now() });
        }
        root.issues = next;
    }

    function clearIssue(id) {
        const key = String(id || "").trim();
        if (!key || !Array.isArray(root.issues) || root.issues.length === 0) return;
        const next = root.issues.filter(it => it && it.id !== key);
        if (next.length !== root.issues.length) {
            root.issues = next;
        }
    }

    function clearAllIssues() {
        root.issues = [];
    }

    function runProbe() {
        if (!probeProc.running) probeProc.running = true;
    }

    // Recover a known user-level dsearch unit if it has stopped. If the user
    // runs dsearch without a systemd unit, the watchdog stays completely inert.
    function runDaemonWatchdog() {
        if (!daemonWatchdogProc.running) daemonWatchdogProc.running = true;
    }

    function refreshMemory() {
        if (!memProbeProc.running) memProbeProc.running = true;
    }

    Timer {
        id: startupProbeTimer
        interval: 3000
        repeat: false
        running: true
        onTriggered: {
            root.runProbe();
            root.refreshMemory();
        }
    }

    Timer {
        id: memoryProbeTimer
        interval: 15000
        repeat: true
        running: true
        onTriggered: root.refreshMemory()
    }

    Process {
        id: memProbeProc
        command: ["sh", "-c", "awk '/^(VmRSS|RssAnon):/ {print $1,$2}' /proc/$PPID/status 2>/dev/null || true"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").trim().split(/\r?\n/);
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].trim().split(/\s+/);
                    if (p.length < 2) continue;
                    const kb = parseFloat(p[1]) || 0;
                    if (p[0] === "VmRSS:") root.rssMb = kb / 1024.0;
                    else if (p[0] === "RssAnon:") root.anonMb = kb / 1024.0;
                }
            }
        }
    }

    Timer {
        id: daemonWatchdogTimer
        interval: 30000
        repeat: true
        running: true
        onTriggered: root.runDaemonWatchdog()
    }

    Process {
        id: daemonWatchdogProc
        command: [
            "sh", "-c",
            "command -v systemctl >/dev/null 2>&1 || exit 0; " +
            "unit=''; for candidate in dsearch.service dsearch-daemon.service; do " +
            "  if systemctl --user cat \"$candidate\" >/dev/null 2>&1; then unit=\"$candidate\"; break; fi; " +
            "done; [ -n \"$unit\" ] || exit 0; " +
            "state=$(systemctl --user is-active \"$unit\" 2>/dev/null || true); " +
            "if [ \"$state\" = active ]; then echo active; " +
            "elif systemctl --user start \"$unit\" >/dev/null 2>&1; then echo restarted; " +
            "else echo failed; fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const state = String(text || "").trim();
                if (state === "failed") {
                    root.reportIssue("dsearch-daemon", "The dsearch user service is not running and could not be restarted", "warning");
                } else if (state === "active" || state === "restarted" || state.length === 0) {
                    root.clearIssue("dsearch-daemon");
                }
            }
        }
    }

    Process {
        id: probeProc
        command: [
            "sh", "-c",
            "for bin in hyprctl python3 pactl nmcli bluetoothctl powerprofilesctl brightnessctl grim slurp wl-copy cliphist awww dsearch; do " +
            "  command -v \"$bin\" >/dev/null 2>&1 || printf '%s\\n' \"$bin\"; " +
            "done"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").split(/\r?\n/).map(s => s.trim()).filter(s => s.length > 0);
                root.missingTools = lines;
                root.checked = true;

                const coreTools = ["hyprctl", "python3", "pactl"];
                const missingCore = [];
                for (let i = 0; i < coreTools.length; i++) {
                    if (lines.indexOf(coreTools[i]) >= 0) missingCore.push(coreTools[i]);
                }
                if (missingCore.length > 0) {
                    root.reportIssue("missing-core-deps", "Missing core dependencies: " + missingCore.join(", "), "error");
                } else {
                    root.clearIssue("missing-core-deps");
                }

                const optionalMissing = lines.filter(t => coreTools.indexOf(t) < 0);
                if (optionalMissing.length > 0) {
                    root.reportIssue("missing-optional-deps", "Optional tools unavailable: " + optionalMissing.join(", "), "info");
                } else {
                    root.clearIssue("missing-optional-deps");
                }
            }
        }
    }
}
