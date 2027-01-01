pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "ShellHealthHelper.js" as HealthHelper

// Deferred startup dependency probe (3s after boot for zero startup cost)
// and centralized runtime health / daemon crash issue tracker.
Singleton {
    id: root

    property bool checked: false
    property var missingTools: []
    property var issues: []           // [{ id, message, severity, ts }]
    property string pendingSettingsView: ""
    property string pendingSettingsPage: ""
    readonly property bool hasIssues: issues.length > 0
    readonly property int issueCount: issues.length
    readonly property int alertCount: HealthHelper.countAlerts(issues)
    readonly property bool hasAlert: alertCount > 0
    readonly property string alertSeverity: HealthHelper.computeAlertSeverity(issues)

    readonly property var watchedUnits: HealthHelper.WATCHED_UNITS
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
    property string passwordPromptGlyph: "lock"
    property string passwordPromptError: ""
    property bool passwordPromptBusy: false
    property int passwordPromptShakeNonce: 0
    property string _pendingPassword: ""
    property var _pendingUpgradeFlags: []
    property bool _upgradeDoneReceived: false
    property bool _authFailHandled: false

    function reportIssue(id, msg, severity) {
        const next = HealthHelper.upsertIssue(root.issues, id, msg, severity, Date.now());
        if (next) root.issues = next;
    }

    function clearIssue(id) {
        const next = HealthHelper.removeIssue(root.issues, id);
        if (next) root.issues = next;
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
        const plan = HealthHelper.buildUpgradePlan(
            root.pacmanUpdates, root.hasPacman,
            root.yayUpdates, root.hasYay,
            root.flatpakUpdates, root.hasFlatpak
        );
        if (plan.flags.length === 0) return;

        root.updatesLastError = "";
        root.updatesProgressLine = "";
        root._pendingUpgradeFlags = plan.flags;

        // Flatpak-only upgrades do not need a sudo password (Flatpak uses Polkit natively if system-scoped).
        if (plan.flatpakOnly) {
            root._launchUpgradeProc(plan.flags.concat(["--no-sudo"]), "");
            return;
        }

        const total = root.totalUpdates;
        root.passwordPromptGlyph = "download";
        root.passwordPromptTitle = "Install System Updates";
        root.passwordPromptSubtitle = "System Upgrade";
        root.passwordPromptMessage = "Enter your password to install "
            + total + (total === 1 ? " update" : " updates")
            + " (" + plan.parts.join(", ") + ").";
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
        root._authFailHandled = false;
        const script = Quickshell.shellPath("scripts/system-upgrade.py");
        upgradeProc.command = ["python3", script].concat(flags);
        upgradeProc.stdinEnabled = root._pendingPassword.length > 0;
        upgradeProc.running = true;
    }

    function _handleUpgradeLine(rawLine) {
        const ev = HealthHelper.parseUpgradeLine(rawLine);
        if (!ev) return;
        if (ev.kind === "auth_ok") {
            root.passwordPromptActive = false;
            root.passwordPromptBusy = false;
            root.passwordPromptError = "";
            root.updatesInstalling = true;
            root.updatesStage = "Starting system upgrade…";
            root.updatesProgressLine = "";
        } else if (ev.kind === "auth_fail") {
            root._authFailHandled = true;
            root.passwordPromptBusy = false;
            root.passwordPromptError = "Incorrect password. Please try again.";
            root.passwordPromptShakeNonce++;
        } else if (ev.kind === "stage") {
            root.updatesStage = ev.text;
        } else if (ev.kind === "log") {
            root.updatesProgressLine = ev.text;
        } else if (ev.kind === "done") {
            root._upgradeDoneReceived = true;
            root.updatesInstalling = false;
            root.updatesStage = "";
            root.updatesProgressLine = "";
            if (ev.rc === 0) {
                root.updatesLastError = "";
                Notify.send("System Updated", ev.msg || "All updates installed successfully.", {
                    glyph: "download",
                    key: "dshell-updates"
                });
            } else {
                root.updatesLastError = ev.msg || ("Upgrade failed (exit " + ev.rc + ")");
                Notify.send("Update Failed", root.updatesLastError, {
                    glyph: "circle-alert",
                    urgency: "critical",
                    key: "dshell-updates"
                });
            }
            root.refreshUpdates(true);
        }
    }

    function _parseProcStatus(raw) {
        const st = HealthHelper.parseProcStatus(raw);
        if (st.hasRss) root.rssMb = st.rssMb;
        if (st.hasAnon) root.anonMb = st.anonMb;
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
        interval: 300000
        repeat: true
        running: !ShellState.screenLocked
        onTriggered: {
            root.refreshMemory();
            root.refreshServices();
        }
    }

    Process {
        id: updatesProbeProc
        command: ["sh", "-c", HealthHelper.UPDATES_PROBE_SCRIPT]
        stdout: StdioCollector {
            onStreamFinished: {
                const res = HealthHelper.parseUpdatesProbe(text);
                const parsedAny = (res.hasPacman !== undefined)
                    || (res.hasYay !== undefined)
                    || (res.hasFlatpak !== undefined);
                if (res.hasPacman !== undefined) { root.hasPacman = res.hasPacman; root.pacmanUpdates = res.pacmanUpdates; }
                if (res.hasYay !== undefined) { root.hasYay = res.hasYay; root.yayUpdates = res.yayUpdates; }
                if (res.hasFlatpak !== undefined) { root.hasFlatpak = res.hasFlatpak; root.flatpakUpdates = res.flatpakUpdates; }
                if (parsedAny) {
                    root._lastUpdatesCheckMs = Date.now();
                    root.updatesChecked = true;
                }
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
            if (root.passwordPromptActive && root.passwordPromptBusy && !root._authFailHandled) {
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

    Component.onDestruction: {
        root._pendingPassword = "";
        if (upgradeProc.running) upgradeProc.running = false;
    }

    Process {
        id: serviceWatchdogProc
        command: ["sh", "-c", HealthHelper.SERVICE_WATCHDOG_SCRIPT, "_", Quickshell.shellPath("sddm/quickshell-lock")]
        stdout: StdioCollector {
            onStreamFinished: {
                const res = HealthHelper.parseServiceWatchdog(text);
                if (res.sawDsearch && res.dsearchFailed) {
                    root.reportIssue("dsearch-daemon", "The dsearch user service is not running and could not be restarted", "warning");
                } else {
                    root.clearIssue("dsearch-daemon");
                }
                if (res.sddmState === "drifted") {
                    root.reportIssue("sddm-drift", "SDDM lockscreen theme differs from repo (run: sudo make install-sddm)", "info");
                } else if (res.sddmState.length > 0) {
                    root.clearIssue("sddm-drift");
                }
                for (let i = 0; i < res.unitIssues.length; i++) {
                    const entry = res.unitIssues[i];
                    if (entry.state === "active") {
                        root.clearIssue("unit:" + entry.unit);
                    } else {
                        const sev = (entry.state === "failed") ? "error" : "warning";
                        root.reportIssue("unit:" + entry.unit, entry.unit.replace(/\.service$/, "") + " service is " + entry.state, sev);
                    }
                }
                root.unitStates = res.unitStates;
            }
        }
    }

    Process {
        id: probeProc
        command: ["sh", "-c", HealthHelper.DEPENDENCY_PROBE_SCRIPT]
        stdout: StdioCollector {
            onStreamFinished: {
                const res = HealthHelper.parseMissingTools(text);
                root.missingTools = res.missingTools;
                root.checked = true;
                if (res.missingCore.length > 0) {
                    root.reportIssue("missing-core-deps", "Missing core dependencies: " + res.missingCore.join(", "), "error");
                } else {
                    root.clearIssue("missing-core-deps");
                }
                if (res.optionalMissing.length > 0) {
                    root.reportIssue("missing-optional-deps", "Optional tools unavailable: " + res.optionalMissing.join(", "), "info");
                } else {
                    root.clearIssue("missing-optional-deps");
                }
            }
        }
    }
}
