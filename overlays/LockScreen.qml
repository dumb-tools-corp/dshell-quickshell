import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Quickshell.Services.Pam
import ".."
import "LockScreenLogic.js" as LockScreenLogic

// Windows 11-inspired two-stage Wayland session lockscreen (ext-session-lock-v1 + PAM):
//   Stage 1 (Curtain): Full crisp wallpaper, upper-center bold clock & date, bottom-right
//                      status icons, and optional Now Playing media card. Click, swipe up,
//                      or start typing any key to smoothly lift the curtain.
//   Stage 2 (Sign-In): Blurred wallpaper, centered circular avatar, username, Fluent
//                      bottom-accent password box with peek toggle & submit arrow, and
//                      a Windows-style bottom-right power popup menu.
//
// IPC:
//   qs ipc call lockscreen lock
//   qs ipc call lockscreen isLocked
//   qs ipc call lockscreen testPam
Scope {
    id: root

    readonly property string userName: Quickshell.env("USER") || ""
    readonly property string displayName: userName.length > 0 ? (userName.charAt(0).toUpperCase() + userName.slice(1)) : "User"
    readonly property string avatarPath: {
        const home = Quickshell.env("HOME") || "";
        return home.length > 0 ? ("file://" + home + "/.face?v=" + ShellState.avatarRevision) : "";
    }

    property string wallpaperUrl: ""
    property var wallpaperByOutput: ({})
    property string _transcodedWallpaperUrl: ""
    property string _transcodeSrcPath: ""
    // The software Qt Quick backend cannot render MultiEffect/ShaderEffect items.
    // Scope is not attached to a QQuickWindow so GraphicsInfo.api is Unknown here;
    // check QT_QUICK_BACKEND directly (LockScreenWallpaper also checks GraphicsInfo.api).
    readonly property bool softwareRendering: String(Quickshell.env("QT_QUICK_BACKEND") || "").trim().toLowerCase() === "software"
    property bool signInOpen: false
    property bool showPassword: false
    property bool powerMenuOpen: false
    property string confirmPowerAction: ""
    property int powerFocusIndex: 0

    property string passwordText: ""
    property string pendingPassword: ""
    property string pamPromptText: ""
    property string statusMessage: ""
    property bool statusIsError: false
    property bool authenticating: false
    property bool capsLockOn: ShellState.capsLockOn
    property bool numLockOn: ShellState.numLockOn
    property int shakeNonce: 0
    property int focusNonce: 0
    property double lockedAtMs: 0
    property bool _graceActive: false
    property date now: new Date()

    readonly property bool allowPowerActions: Config.lockScreenAllowPowerActions !== false
    readonly property string keyboardLayout: String(ShellState.keyboardLayout || "")
    readonly property var powerActions: [
        { id: "sleep",    glyph: "bedtime",            label: "Sleep",     danger: false },
        { id: "reboot",   glyph: "restart_alt",        label: "Restart",   danger: true  },
        { id: "poweroff", glyph: "power_settings_new", label: "Shut down", danger: true  }
    ]

    // Safe PAM status check (never submits credentials to PAM or triggers pam_faillock)
    property string lastPamProbeResult: ""

    readonly property var activePlayer: Media.activePlayer
    readonly property bool hasMedia: !!activePlayer && !!activePlayer.trackTitle && activePlayer.trackTitle.length > 0

    readonly property string netIcon: WifiState.networkIcon
    readonly property string netLabel: WifiState.primaryLabel
    readonly property bool netConnected: WifiState.wiredConnected || (WifiState.wifiOn && WifiState.ssid.length > 0)
    readonly property int unreadNotifications: (ShellState.notificationDaemon && ShellState.notificationDaemon.unreadCount > 0)
        ? ShellState.notificationDaemon.unreadCount
        : 0
    readonly property string nextEventText: CalendarService.nextEventSummary

    function wallpaperForScreen(scr) {
        const url = LockScreenLogic.wallpaperForScreen(root, scr);
        if (url && root._isUnsupportedImageUrl(url)) {
            root._ensureTranscodedWallpaper(url);
            if (root._transcodedWallpaperUrl.length > 0) return root._transcodedWallpaperUrl;
        }
        return url;
    }

    function _isUnsupportedImageUrl(url) {
        const s = String(url || "").toLowerCase().split("?")[0];
        return /\.(webp|avif|heic|heif|jxl|tif|tiff)$/.test(s);
    }

    function _ensureTranscodedWallpaper(url) {
        const path = String(url || "").replace(/^file:\/\//, "").split("?")[0];
        if (!path || path === root._transcodeSrcPath || wpTranscodeProc.running) return;
        root._transcodeSrcPath = path;
        const cacheDir = (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/quickshell";
        const outPath = cacheDir + "/lockscreen-wp.png";
        wpTranscodeProc.command = [
            "sh", "-c",
            "mkdir -p \"$1\"; " +
            "if command -v magick >/dev/null 2>&1; then magick \"$2\" -auto-orient -depth 8 -strip \"png:$3.tmp\" && mv -f \"$3.tmp\" \"$3\"; " +
            "elif command -v ffmpeg >/dev/null 2>&1; then ffmpeg -y -loglevel error -i \"$2\" -frames:v 1 -f image2 -vcodec png \"$3.tmp\" && mv -f \"$3.tmp\" \"$3\"; " +
            "else exit 1; fi",
            "_", cacheDir, path, outPath
        ];
        wpTranscodeProc.running = true;
    }

    // Monotonic grace timer: immune to backward NTP/RTC clock steps on resume.
    Timer {
        id: graceTimer
        repeat: false
        onTriggered: root._graceActive = false
    }

    // Watchdog prevents permanent lockout if a PAM module stalls indefinitely.
    Timer {
        id: pamWatchdogTimer
        interval: 20000
        repeat: false
        running: root.authenticating
        onTriggered: {
            if (!root.authenticating) return;
            if (pam.active) pam.abort();
            root.authenticating = false;
            root.pendingPassword = "";
            root.pamPromptText = "";
            root.passwordText = "";
            root.statusIsError = true;
            root.statusMessage = "Authentication timed out. Please try again.";
            root.shakeNonce++;
            root.focusNonce++;
            curtainIdleTimer.restart();
        }
    }

    function abortAuthentication() {
        if (!root.authenticating) return;
        if (pam.active) pam.abort();
        root.authenticating = false;
        root.pendingPassword = "";
        root.pamPromptText = "";
        root.passwordText = "";
        root.statusIsError = false;
        root.statusMessage = "Authentication cancelled";
        root.focusNonce++;
        curtainIdleTimer.restart();
    }

    function expireGrace() {
        graceTimer.stop();
        root._graceActive = false;
    }

    function inGracePeriod() {
        if (!sessionLock.locked || !root._graceActive) return false;
        if (!LockScreenLogic.isGraceWindowValid(
                Config.lockScreenGraceSeconds,
                root.lockedAtMs,
                Date.now(),
                graceTimer.running)) {
            expireGrace();
            return false;
        }
        return true;
    }

    function tryGraceUnlock() {
        if (!inGracePeriod()) return false;
        if (pam.active) pam.abort();
        graceTimer.stop();
        root._graceActive = false;
        root.authenticating = false;
        root.pendingPassword = "";
        root.passwordText = "";
        root.pamPromptText = "";
        root.statusMessage = "";
        root.statusIsError = false;
        root.signInOpen = false;
        root.powerMenuOpen = false;
        root.confirmPowerAction = "";
        root.lockedAtMs = 0;
        curtainIdleTimer.stop();
        sessionLock.locked = false;
        return true;
    }

    function lock(noGrace) {
        if (sessionLock.locked) {
            if (noGrace) expireGrace();
            return;
        }
        if (pam.active) pam.abort();
        root.signInOpen = false;
        root.showPassword = false;
        root.powerMenuOpen = false;
        root.confirmPowerAction = "";
        root.powerFocusIndex = 0;
        root.passwordText = "";
        root.pendingPassword = "";
        root.pamPromptText = "";
        root.statusMessage = "";
        root.statusIsError = false;
        root.authenticating = false;
        root.now = new Date();
        root.lockedAtMs = Date.now();
        const graceSec = noGrace ? 0 : Math.max(0, Math.min(60, Number(Config.lockScreenGraceSeconds || 0)));
        if (graceSec > 0) {
            graceTimer.interval = Math.round(graceSec * 1000);
            root._graceActive = true;
            graceTimer.restart();
        } else {
            graceTimer.stop();
            root._graceActive = false;
        }
        refreshWallpaper();
        refreshLockLeds();
        sessionLock.locked = true;
    }

    function isLocked() {
        return sessionLock.locked;
    }

    function testPam() {
        return runPamProbe();
    }

    function lastProbe() {
        return root.lastPamProbeResult;
    }

    function openSignIn(initialChar) {
        if (tryGraceUnlock()) return;
        if (!root.signInOpen) {
            root.signInOpen = true;
            root.powerMenuOpen = false;
            root.confirmPowerAction = "";
            refreshLockLeds();
        }
        if (initialChar && initialChar.length > 0) {
            root.passwordText = root.passwordText + initialChar;
            root.statusIsError = false;
            root.statusMessage = "";
        }
        root.focusNonce++;
        curtainIdleTimer.restart();
    }

    function returnToCurtain() {
        if (root.authenticating) return;
        if (pam.active) pam.abort();
        root.signInOpen = false;
        root.showPassword = false;
        root.powerMenuOpen = false;
        root.confirmPowerAction = "";
        root.passwordText = "";
        root.pendingPassword = "";
        root.pamPromptText = "";
        root.statusMessage = "";
        root.statusIsError = false;
        curtainIdleTimer.stop();
        root.focusNonce++;
    }

    function submitPassword() {
        if (root.authenticating) return;
        if (root.passwordText.length === 0) return;

        curtainIdleTimer.stop();
        root.pendingPassword = root.passwordText;
        root.authenticating = true;
        root.statusMessage = "Authenticating…";
        root.statusIsError = false;

        if (pam.active) {
            if (pam.responseRequired) {
                const pw = root.pendingPassword;
                root.pendingPassword = "";
                root.passwordText = "";
                root.pamPromptText = "";
                pam.respond(pw);
            }
            return;
        }

        if (!pam.start()) {
            root.authenticating = false;
            root.pendingPassword = "";
            root.statusMessage = "Authentication service unavailable";
            root.statusIsError = true;
            root.shakeNonce++;
        }
    }

    function runPamProbe() {
        const state = sessionLock.locked ? "locked"
            : (root.authenticating ? "authenticating"
            : (pam.active ? "pam_active" : "ready"));
        const summary = "ok:" + state + ":config=" + pam.config + ":user=" + root.userName;
        root.lastPamProbeResult = summary;
        return summary;
    }

    function triggerPowerAction(action) {
        if (!root.allowPowerActions) return;
        if (root.confirmPowerAction !== action) {
            root.confirmPowerAction = action;
            powerConfirmReset.restart();
            return;
        }
        root.powerMenuOpen = false;
        root.confirmPowerAction = "";
        powerConfirmReset.stop();
        if (action === "sleep") Quickshell.execDetached([Config.helperBin, "graceful-sleep", "--force"]);
        else if (action === "reboot") Quickshell.execDetached(["systemctl", "reboot"]);
        else if (action === "poweroff") Quickshell.execDetached(["systemctl", "poweroff"]);
    }

    function refreshWallpaper() {
        if (!wallpaperProc.running) wallpaperProc.running = true;
    }

    function refreshLockLeds() {
        ShellState.refreshKeyboardLeds();
    }

    function noteActivity() {
        curtainIdleTimer.restart();
    }

    Process {
        id: wallpaperProc
        command: ["awww", "query"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parsed = LockScreenLogic.parseAwwwQuery(String(text || ""));
                root.wallpaperByOutput = parsed.map;
                if (parsed.firstUrl) {
                    root.wallpaperUrl = parsed.firstUrl;
                    if (root._isUnsupportedImageUrl(parsed.firstUrl)) {
                        root._ensureTranscodedWallpaper(parsed.firstUrl);
                    }
                }
            }
        }
    }

    Process {
        id: wpTranscodeProc
        onExited: (code) => {
            if (code === 0) {
                const cacheDir = (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/quickshell";
                root._transcodedWallpaperUrl = "file://" + cacheDir + "/lockscreen-wp.png?v=" + Date.now();
            } else {
                root._transcodeSrcPath = "";
            }
        }
    }

    Connections {
        target: ShellState
        function onCapsLockOnChanged() {
            root.capsLockOn = ShellState.capsLockOn;
        }
        function onNumLockOnChanged() {
            root.numLockOn = ShellState.numLockOn;
        }
    }

    Timer {
        id: clockTimer
        interval: Math.max(1000, (60 - root.now.getSeconds()) * 1000 - root.now.getMilliseconds() + 50)
        repeat: true
        running: sessionLock.locked
        onTriggered: root.now = new Date()
    }

    // Like Windows 11, return to the clean wallpaper curtain after 30s idle with empty input
    Timer {
        id: curtainIdleTimer
        interval: 30000
        repeat: false
        onTriggered: {
            if (sessionLock.locked && root.signInOpen && !root.authenticating && root.passwordText.length === 0 && !root.powerMenuOpen) {
                root.returnToCurtain();
            }
        }
    }

    Timer {
        id: powerConfirmReset
        interval: 3500
        repeat: false
        onTriggered: root.confirmPowerAction = ""
    }

    Component.onCompleted: refreshWallpaper()

    // PAM authentication context using standard Arch /etc/pam.d/login
    PamContext {
        id: pam
        config: "login"
        user: root.userName

        function handleResponsePrompt() {
            if (!pam.responseRequired) return;
            if (root.pendingPassword.length > 0) {
                const pw = root.pendingPassword;
                root.pendingPassword = "";
                root.passwordText = "";
                root.pamPromptText = "";
                pam.respond(pw);
                return;
            }
            // Secondary PAM prompt (e.g., 2FA/OTP) after initial password was already consumed:
            // re-enable the input field so the user can enter the requested response.
            const msg = String(pam.message || "").trim();
            root.authenticating = false;
            root.passwordText = "";
            root.pamPromptText = msg.length > 0 ? msg : "Enter verification response";
            root.statusMessage = msg.length > 0 ? msg : "Additional verification required";
            root.statusIsError = !!pam.messageIsError;
            root.focusNonce++;
            curtainIdleTimer.restart();
        }

        onPamMessage: {
            const msg = String(pam.message || "").trim();
            if (pam.responseRequired) {
                handleResponsePrompt();
            } else if (msg.length > 0) {
                // Surface informational PAM prompts too (fprintd, pam_faillock, 2FA instructions)
                root.statusMessage = msg;
                root.statusIsError = !!pam.messageIsError;
            }
        }

        onResponseRequiredChanged: {
            if (pam.responseRequired) {
                handleResponsePrompt();
            }
        }

        onCompleted: (result) => {
            root.authenticating = false;
            root.pendingPassword = "";
            root.pamPromptText = "";

            if (result === PamResult.Success) {
                root.passwordText = "";
                root.statusMessage = "Welcome";
                root.statusIsError = false;
                root.signInOpen = false;
                root.powerMenuOpen = false;
                root.confirmPowerAction = "";
                root.lockedAtMs = 0;
                curtainIdleTimer.stop();
                sessionLock.locked = false;
            } else {
                root.passwordText = "";
                root.statusIsError = true;
                const msg = String(pam.message || "").trim();
                if (result === PamResult.MaxTries) {
                    root.statusMessage = msg.length > 0 ? msg : "Too many failed attempts. Please wait.";
                } else if (msg.length > 0) {
                    root.statusMessage = msg;
                } else {
                    root.statusMessage = "The password is incorrect. Try again.";
                }
                root.shakeNonce++;
                curtainIdleTimer.restart();
            }
        }

        onError: (err) => {
            root.authenticating = false;
            root.pendingPassword = "";
            root.pamPromptText = "";
            root.passwordText = "";
            root.statusIsError = true;
            root.statusMessage = "PAM error: " + PamError.toString(err);
            root.shakeNonce++;
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: false
        onLockedChanged: ShellState.screenLocked = locked

        WlSessionLockSurface {
            id: surface
            color: Theme.background

            FocusScope {
                id: container
                anchors.fill: parent
                focus: true
                opacity: 0

                function syncFocus() {
                    if (root.signInOpen && root.powerMenuOpen && root.allowPowerActions) {
                        utilityStrip.focusPowerMenu();
                    } else if (root.signInOpen) {
                        signInLayer.focusInput();
                    } else {
                        curtainLayer.takeFocus();
                    }
                }

                Component.onCompleted: {
                    fadeInAnim.start();
                    Qt.callLater(syncFocus);
                }

                Keys.onEscapePressed: (ev) => {
                    if (root.authenticating) {
                        root.abortAuthentication();
                        ev.accepted = true;
                    }
                }

                Connections {
                    target: root
                    function onFocusNonceChanged() { Qt.callLater(container.syncFocus); }
                    function onSignInOpenChanged() { Qt.callLater(container.syncFocus); }
                    function onPowerMenuOpenChanged() { Qt.callLater(container.syncFocus); }
                }

                NumberAnimation {
                    id: fadeInAnim
                    target: container
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: 220
                    easing.type: Easing.OutCubic
                }

                // ---- Wallpaper Layer (Crisp on Curtain -> Frosted Blur on Sign-In)
                LockScreenWallpaper {
                    anchors.fill: parent
                    signInOpen: root.signInOpen
                    softwareRendering: root.softwareRendering
                    wallpaperUrl: root.wallpaperForScreen(surface.screen)
                }

                // =============================================================
                // STAGE 1: WINDOWS 11 CURTAIN (Crisp wallpaper + Upper Clock)
                // =============================================================
                LockScreenCurtain {
                    id: curtainLayer
                    anchors.fill: parent
                    lockRoot: root
                    signInOpen: root.signInOpen
                    now: root.now
                    nextEventText: root.nextEventText
                    unreadNotifications: root.unreadNotifications
                }

                // =============================================================
                // STAGE 2: WINDOWS 11 SIGN-IN SCREEN (Avatar + Fluent Input)
                // =============================================================
                LockScreenSignIn {
                    id: signInLayer
                    anchors.fill: parent
                    lockRoot: root
                    signInOpen: root.signInOpen
                }

                // =============================================================
                // SHARED BOTTOM-LEFT NOW PLAYING MEDIA CARD (Curtain + Sign-In)
                // =============================================================
                LockScreenMediaCard {
                    signInOpen: root.signInOpen
                    hasMedia: root.hasMedia
                    player: root.activePlayer
                }

                // =============================================================
                // SHARED BOTTOM-RIGHT WINDOWS 11 UTILITY STRIP
                // =============================================================
                LockScreenUtilityStrip {
                    id: utilityStrip
                    lockRoot: root
                }
            }
        }
    }


}
