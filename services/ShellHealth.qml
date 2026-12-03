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

    Timer {
        id: startupProbeTimer
        interval: 3000
        repeat: false
        running: true
        onTriggered: root.runProbe()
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
