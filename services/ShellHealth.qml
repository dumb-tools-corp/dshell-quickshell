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
    property string pendingSettingsView: ""
    readonly property bool hasIssues: issues.length > 0
    readonly property int issueCount: issues.length
    readonly property int alertCount: {
        let c = 0;
        for (let i = 0; i < issues.length; i++) {
            const it = issues[i];
            if (it && (it.severity === "error" || it.severity === "warning")) c++;
        }
        return c;
    }
    readonly property bool hasAlert: alertCount > 0
    readonly property string alertSeverity: {
        let sev = "";
        for (let i = 0; i < issues.length; i++) {
            const it = issues[i];
            if (!it) continue;
            if (it.severity === "error") return "error";
            if (it.severity === "warning") sev = "warning";
        }
        return sev;
    }

    readonly property var watchedUnits: [
        "dshell-screensaver.service",
        "cliphist.service",
        "dtheme-watch.service",
        "hypridle.service",
        "awww-daemon.service",
        "udiskie.service"
    ]
    property var unitStates: ({})

    // Live self-memory telemetry (zero-fork FileView on /proc/self/status, refreshed every 60s + on demand)
    property real rssMb: 0
    property real anonMb: 0
    readonly property string memorySummary: rssMb > 0
        ? (Math.round(rssMb) + " MB RSS (" + Math.round(anonMb) + " MB heap)")
        : "—"

    // Package update counts (pacman / yay AUR / flatpak — counts only, never lists packages)
    property int pacmanUpdates: 0
    property int yayUpdates: 0
    property int flatpakUpdates: 0
    property bool hasPacman: false
    property bool hasYay: false
    property bool hasFlatpak: false
    property bool updatesChecking: false
    property bool updatesChecked: false
    property real _lastUpdatesCheckMs: 0
    readonly property int totalUpdates: pacmanUpdates + yayUpdates + flatpakUpdates

    // In-shell system upgrade & repurposed PolkitDialog password prompt state
    property bool updatesInstalling: false
    property string updatesStage: ""
    property string updatesProgressLine: ""
    property string updatesLastError: ""

    property bool passwordPromptActive: false
    property string passwordPromptTitle: ""
    property string passwordPromptSubtitle: ""
    property string passwordPromptMessage: ""
    property string passwordPromptActionLabel: "Authenticate"
    property string passwordPromptGlyph: "󰌾"
    property string passwordPromptError: ""
    property bool passwordPromptBusy: false
    property int passwordPromptShakeNonce: 0
    property string _pendingPassword: ""
    property var _pendingUpgradeFlags: []
    property bool _upgradeDoneReceived: false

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

    // Recover a known user-level dsearch unit and check core user services in a single probe.
    function runDaemonWatchdog() {
        refreshServices();
    }

    function refreshMemory() {
        procStatusFile.reload();
    }

    function refreshServices() {
        if (!serviceWatchdogProc.running) serviceWatchdogProc.running = true;
    }

    function refreshUpdates(force) {
        if (updatesProbeProc.running) return;
        const now = Date.now();
        if (!force && root.updatesChecked && (now - root._lastUpdatesCheckMs) < 900000) return;
        root.updatesChecking = true;
        updatesProbeProc.running = true;
    }

    function requestInstallUpdates() {
        if (root.updatesInstalling || root.totalUpdates <= 0) return;
        const flags = [];
        const parts = [];
        const needPacman = root.pacmanUpdates > 0 && root.hasPacman;
        const needYay = root.yayUpdates > 0 && root.hasYay;
        const needFlatpak = root.flatpakUpdates > 0 && root.hasFlatpak;
        if (needPacman) {
            flags.push("--pacman");
            parts.push(root.pacmanUpdates + " Pacman");
        }
        if (needYay) {
            flags.push("--yay");
            parts.push(root.yayUpdates + " AUR");
        }
        if (needFlatpak) {
            flags.push("--flatpak");
            parts.push(root.flatpakUpdates + " Flatpak");
        }
        if (flags.length === 0) return;

        root.updatesLastError = "";
        root.updatesProgressLine = "";
        root._pendingUpgradeFlags = flags;

        // Flatpak-only upgrades do not need a sudo password (Flatpak uses Polkit natively if system-scoped).
        if (!needPacman && !needYay && needFlatpak) {
            root._launchUpgradeProc(flags.concat(["--no-sudo"]), "");
            return;
        }

        const total = root.totalUpdates;
        root.passwordPromptGlyph = "󰚰";
        root.passwordPromptTitle = "Install System Updates";
        root.passwordPromptSubtitle = "System Upgrade";
        root.passwordPromptMessage = "Enter your password to install "
            + total + (total === 1 ? " update" : " updates")
            + " (" + parts.join(", ") + ").";
        root.passwordPromptActionLabel = "Install Updates";
        root.passwordPromptError = "";
        root.passwordPromptBusy = false;
        root.passwordPromptActive = true;
    }

    function submitPasswordPrompt(password) {
        if (!root.passwordPromptActive || root.passwordPromptBusy) return;
        const pw = String(password || "");
        if (pw.length === 0) {
            root.passwordPromptError = "Please enter your password.";
            root.passwordPromptShakeNonce++;
            return;
        }
        root.passwordPromptError = "";
        root.passwordPromptBusy = true;
        root._launchUpgradeProc(root._pendingUpgradeFlags, pw);
    }

    function cancelPasswordPrompt() {
        if (root.passwordPromptBusy && upgradeProc.running) {
            upgradeProc.running = false;
        }
        root._pendingPassword = "";
        root.passwordPromptActive = false;
        root.passwordPromptBusy = false;
        root.passwordPromptError = "";
    }

    function cancelInstallUpdates() {
        if (upgradeProc.running) {
            upgradeProc.running = false;
        }
        root._pendingPassword = "";
        root.updatesInstalling = false;
        root.updatesStage = "";
        root.updatesProgressLine = "";
        root.updatesLastError = "Upgrade cancelled.";
        root.refreshUpdates(true);
    }

    function _launchUpgradeProc(flags, pw) {
        if (upgradeProc.running) return;
        root._pendingPassword = String(pw || "");
        root._upgradeDoneReceived = false;
        const script = Quickshell.env("HOME") + "/.config/quickshell/scripts/system-upgrade.py";
        upgradeProc.command = ["python3", script].concat(flags);
        upgradeProc.stdinEnabled = root._pendingPassword.length > 0;
        upgradeProc.running = true;
    }

    function _handleUpgradeLine(rawLine) {
        const line = String(rawLine || "").trim();
        if (!line) return;
        if (line === "AUTH_OK") {
            root.passwordPromptActive = false;
            root.passwordPromptBusy = false;
            root.passwordPromptError = "";
            root.updatesInstalling = true;
            root.updatesStage = "Starting system upgrade…";
            root.updatesProgressLine = "";
            return;
        }
        if (line === "AUTH_FAIL") {
            root.passwordPromptBusy = false;
            root.passwordPromptError = "Incorrect password. Please try again.";
            root.passwordPromptShakeNonce++;
            return;
        }
        if (line.indexOf("STAGE|") === 0) {
            root.updatesStage = line.slice(6);
            return;
        }
        if (line.indexOf("LOG|") === 0) {
            root.updatesProgressLine = line.slice(4);
            return;
        }
        if (line.indexOf("DONE|") === 0) {
            root._upgradeDoneReceived = true;
            const rest = line.slice(5);
            const sep = rest.indexOf("|");
            const rc = sep >= 0 ? (parseInt(rest.slice(0, sep)) || 0) : (parseInt(rest) || 0);
            const msg = sep >= 0 ? rest.slice(sep + 1).trim() : "";
            root.updatesInstalling = false;
            root.updatesStage = "";
            root.updatesProgressLine = "";
            if (rc === 0) {
                root.updatesLastError = "";
                Notify.send("System Updated", msg || "All updates installed successfully.", {
                    glyph: "󰚰",
                    key: "dshell-updates"
                });
            } else {
                root.updatesLastError = msg || ("Upgrade failed (exit " + rc + ")");
                Notify.send("Update Failed", root.updatesLastError, {
                    glyph: "󰅙",
                    urgency: "critical",
                    key: "dshell-updates"
                });
            }
            root.refreshUpdates(true);
        }
    }

    function _parseProcStatus(raw) {
        const lines = String(raw || "").split(/\r?\n/);
        for (let i = 0; i < lines.length; i++) {
            const ln = lines[i];
            if (ln.indexOf("VmRSS:") === 0) {
                const kb = parseFloat(ln.slice(6).trim()) || 0;
                root.rssMb = kb / 1024.0;
            } else if (ln.indexOf("RssAnon:") === 0) {
                const kb = parseFloat(ln.slice(8).trim()) || 0;
                root.anonMb = kb / 1024.0;
            }
        }
    }

    function restartUnit(unitName) {
        const u = String(unitName || "").trim();
        if (watchedUnits.indexOf(u) < 0) return;
        Quickshell.execDetached([
            "sh", "-c",
            "systemctl --user reset-failed \"$1\" >/dev/null 2>&1 || true; systemctl --user restart \"$1\" >/dev/null 2>&1 || true",
            "_", u
        ]);
        restartRefreshTimer.restart();
    }

    FileView {
        id: procStatusFile
        path: "/proc/self/status"
        watchChanges: false
        onLoaded: root._parseProcStatus(text())
    }

    Timer {
        id: restartRefreshTimer
        interval: 1500
        repeat: false
        onTriggered: root.refreshServices()
    }

    Timer {
        id: startupProbeTimer
        interval: 3000
        repeat: false
        running: true
        onTriggered: {
            root.runProbe();
            root.refreshMemory();
            root.refreshServices();
        }
    }

    Timer {
        id: periodicHealthTimer
        interval: 60000
        repeat: true
        running: true
        onTriggered: {
            root.refreshMemory();
            root.refreshServices();
        }
    }

    Timer {
        id: startupUpdatesTimer
        interval: 12000
        repeat: false
        running: false
        onTriggered: root.refreshUpdates(false)
    }

    Timer {
        id: periodicUpdatesTimer
        interval: 1800000
        repeat: true
        running: false
        onTriggered: root.refreshUpdates(true)
    }

    Process {
        id: updatesProbeProc
        command: [
            "sh", "-c",
            "if command -v checkupdates >/dev/null 2>&1; then " +
            "  c=$(timeout 15 checkupdates 2>/dev/null | wc -l); echo \"PACMAN|1|${c:-0}\"; " +
            "elif command -v pacman >/dev/null 2>&1; then " +
            "  c=$(timeout 10 pacman -Qu 2>/dev/null | wc -l); echo \"PACMAN|1|${c:-0}\"; " +
            "else echo 'PACMAN|0|0'; fi; " +
            "if command -v yay >/dev/null 2>&1; then " +
            "  c=$(timeout 15 yay -Qua 2>/dev/null | wc -l); echo \"YAY|1|${c:-0}\"; " +
            "else echo 'YAY|0|0'; fi; " +
            "if command -v flatpak >/dev/null 2>&1; then " +
            "  c=$(timeout 15 flatpak remote-ls --updates --columns=application 2>/dev/null | grep -c '\\S' || true); echo \"FLATPAK|1|${c:-0}\"; " +
            "else echo 'FLATPAK|0|0'; fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").split(/\r?\n/);
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].trim().split("|");
                    if (p.length < 3) continue;
                    const avail = p[1] === "1";
                    const cnt = Math.max(0, parseInt(p[2]) || 0);
                    if (p[0] === "PACMAN") { root.hasPacman = avail; root.pacmanUpdates = cnt; }
                    else if (p[0] === "YAY") { root.hasYay = avail; root.yayUpdates = cnt; }
                    else if (p[0] === "FLATPAK") { root.hasFlatpak = avail; root.flatpakUpdates = cnt; }
                }
                root._lastUpdatesCheckMs = Date.now();
                root.updatesChecked = true;
                root.updatesChecking = false;
            }
        }
        onExited: root.updatesChecking = false
    }

    Process {
        id: upgradeProc
        onStarted: {
            if (root._pendingPassword.length > 0) {
                upgradeProc.write(root._pendingPassword + "\n");
                root._pendingPassword = "";
                upgradeProc.stdinEnabled = false;
            }
        }
        stdout: SplitParser {
            onRead: (line) => root._handleUpgradeLine(line)
        }
        onExited: (code) => {
            root._pendingPassword = "";
            if (root.passwordPromptActive && root.passwordPromptBusy) {
                root.passwordPromptBusy = false;
                root.passwordPromptError = "Authentication failed. Please try again.";
                root.passwordPromptShakeNonce++;
            } else if (root.updatesInstalling && !root._upgradeDoneReceived) {
                root.updatesInstalling = false;
                root.updatesStage = "";
                root.updatesProgressLine = "";
                if (code !== 0) {
                    root.updatesLastError = "Upgrade stopped unexpectedly (exit " + code + ").";
                }
                root.refreshUpdates(true);
            }
        }
    }

    Process {
        id: serviceWatchdogProc
        command: [
            "sh", "-c",
            "command -v systemctl >/dev/null 2>&1 || exit 0; " +
            "dunit=''; for candidate in dsearch.service dsearch-daemon.service; do " +
            "  if systemctl --user cat \"$candidate\" >/dev/null 2>&1; then dunit=\"$candidate\"; break; fi; " +
            "done; " +
            "if [ -n \"$dunit\" ]; then " +
            "  dst=$(systemctl --user is-active \"$dunit\" 2>/dev/null || true); " +
            "  if [ \"$dst\" = active ]; then echo 'DSEARCH|active'; " +
            "  elif systemctl --user start \"$dunit\" >/dev/null 2>&1; then echo 'DSEARCH|restarted'; " +
            "  else echo 'DSEARCH|failed'; fi; " +
            "fi; " +
            "for u in dshell-screensaver.service cliphist.service dtheme-watch.service hypridle.service awww-daemon.service udiskie.service; do " +
            "  systemctl --user cat \"$u\" >/dev/null 2>&1 || continue; " +
            "  st=$(systemctl --user is-active \"$u\" 2>/dev/null || true); " +
            "  [ -n \"$st\" ] || st=unknown; " +
            "  printf 'UNIT|%s|%s\\n' \"$u\" \"$st\"; " +
            "done; " +
            "if [ -f \"$HOME/.config/quickshell/sddm/quickshell-lock/Main.qml\" ] && [ -f /usr/share/sddm/themes/quickshell-lock/Main.qml ]; then " +
            "  if cmp -s \"$HOME/.config/quickshell/sddm/quickshell-lock/Main.qml\" /usr/share/sddm/themes/quickshell-lock/Main.qml; then echo 'SDDM|synced'; else echo 'SDDM|drifted'; fi; " +
            "fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").split(/\r?\n/);
                const map = {};
                let sawDsearch = false;
                for (let i = 0; i < lines.length; i++) {
                    const ln = lines[i].trim();
                    if (!ln) continue;
                    const parts = ln.split("|");
                    if (parts[0] === "DSEARCH" && parts.length >= 2) {
                        sawDsearch = true;
                        const state = parts[1].trim();
                        if (state === "failed") {
                            root.reportIssue("dsearch-daemon", "The dsearch user service is not running and could not be restarted", "warning");
                        } else {
                            root.clearIssue("dsearch-daemon");
                        }
                    } else if (parts[0] === "SDDM" && parts.length >= 2) {
                        if (parts[1].trim() === "drifted") {
                            root.reportIssue("sddm-drift", "SDDM lockscreen theme differs from repo (run: sudo make install-sddm)", "info");
                        } else {
                            root.clearIssue("sddm-drift");
                        }
                    } else if (parts[0] === "UNIT" && parts.length >= 3) {
                        const u = parts[1].trim();
                        const st = parts[2].trim();
                        map[u] = st;
                        if (st === "active") {
                            root.clearIssue("unit:" + u);
                        } else {
                            const sev = (st === "failed") ? "error" : "warning";
                            root.reportIssue("unit:" + u, u.replace(/\.service$/, "") + " service is " + st, sev);
                        }
                    }
                }
                if (!sawDsearch) root.clearIssue("dsearch-daemon");
                root.unitStates = map;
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
