.pragma library

// Interaction/auth logic for the SDDM Quickshell theme. Functions take the
// theme root plus the specific timers/panels/globals they need so that the
// QML entry point stays small and the flow is testable in one place.

var LUCIDE_CODEPOINTS = {
    "arrow-big-up": 57828,
    "arrow-right": 57417,
    "case-upper": 58330,
    "check": 57452,
    "chevron-down": 57453,
    "chevron-up": 57456,
    "eye": 57530,
    "eye-off": 57531,
    "hash": 57583,
    "hourglass": 58006,
    "keyboard": 57988,
    "monitor": 57629,
    "moon": 57630,
    "power": 57664,
    "rotate-ccw": 57672,
    "user-round": 58472
};

function iconGlyph(name) {
    var key = String(name || "");
    if (!Object.prototype.hasOwnProperty.call(LUCIDE_CODEPOINTS, key)) {
        console.warn("SDDM theme: unknown Lucide icon:", key);
        return "";
    }
    return String.fromCodePoint(LUCIDE_CODEPOINTS[key]);
}

function refreshKeyboardLeds(root, keyboard) {
    if (keyboard) {
        root.capsLockOn = !!keyboard.capsLock;
        root.numLockOn = !!keyboard.numLock;
    }
}

function syncFocus(root, bottomBar, authPanel, headerBar) {
    if (root.signInOpen) {
        if (root.sessionMenuOpen) bottomBar.focusSessionMenu();
        else if (root.powerMenuOpen) bottomBar.focusPowerMenu();
        else authPanel.focusInput();
    } else {
        headerBar.focusCurtain();
    }
}

function openSignIn(root, initialChar, curtainIdleTimer) {
    if (!root.signInOpen) {
        root.signInOpen = true;
        root.powerMenuOpen = false;
        root.sessionMenuOpen = false;
        root.userMenuOpen = false;
        root.confirmPowerAction = "";
    }
    if (initialChar && initialChar.length > 0) {
        root.passwordText = root.passwordText + initialChar;
        root.statusIsError = false;
        root.statusMessage = "";
    }
    Qt.callLater(root.syncFocus);
    curtainIdleTimer.restart();
}

function returnToCurtain(root, curtainIdleTimer) {
    if (root.authenticating) return;
    root.signInOpen = false;
    root.showPassword = false;
    root.powerMenuOpen = false;
    root.sessionMenuOpen = false;
    root.userMenuOpen = false;
    root.confirmPowerAction = "";
    root.passwordText = "";
    root.statusMessage = "";
    root.statusIsError = false;
    curtainIdleTimer.stop();
    Qt.callLater(root.syncFocus);
}

function submitPassword(root, curtainIdleTimer, authWatchdogTimer, sddm) {
    if (root.authenticating) return;
    if (root.passwordText.length === 0) return;

    curtainIdleTimer.stop();
    root.powerMenuOpen = false;
    root.sessionMenuOpen = false;
    root.userMenuOpen = false;
    root.authenticating = true;
    root.statusMessage = "Authenticating…";
    root.statusIsError = false;

    if (sddm) {
        if (authWatchdogTimer) authWatchdogTimer.restart();
        sddm.login(root.userName, root.passwordText, root.currentSessionIdx);
    } else {
        root.authenticating = false;
        root.statusIsError = true;
        root.statusMessage = "SDDM backend unavailable.";
        curtainIdleTimer.restart();
    }
}

function triggerPowerAction(root, action, powerConfirmReset, sddm) {
    if (!root.allowPowerActions) return;
    if (root.confirmPowerAction !== action) {
        root.confirmPowerAction = action;
        powerConfirmReset.restart();
        return;
    }
    root.powerMenuOpen = false;
    root.confirmPowerAction = "";
    powerConfirmReset.stop();
    if (sddm) {
        if (action === "sleep") {
            if (sddm.canSuspend !== false) sddm.suspend();
            else { root.statusIsError = true; root.statusMessage = "Suspend is unavailable."; }
        } else if (action === "reboot") {
            if (sddm.canReboot !== false) sddm.reboot();
            else { root.statusIsError = true; root.statusMessage = "Restart is unavailable."; }
        } else if (action === "poweroff") {
            if (sddm.canPowerOff !== false) sddm.powerOff();
            else { root.statusIsError = true; root.statusMessage = "Shut down is unavailable."; }
        }
    }
}
