.pragma library

// Interaction/auth logic for the SDDM Quickshell theme. Functions take the
// theme root plus the specific timers/panels/globals they need so that the
// QML entry point stays small and the flow is testable in one place.

function refreshKeyboardLeds(root, keyboard) {
    if (keyboard) {
        root.capsLockOn = !!keyboard.capsLock;
        root.numLockOn = !!keyboard.numLock;
    }
}

function syncFocus(root, bottomBar, authPanel, headerBar) {
    if (root.signInOpen) {
        if (root.powerMenuOpen) bottomBar.focusPowerMenu();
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

function submitPassword(root, curtainIdleTimer, sddm) {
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
        sddm.login(root.userName, root.passwordText, root.currentSessionIdx);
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
        if (action === "sleep") sddm.suspend();
        else if (action === "reboot") sddm.reboot();
        else if (action === "poweroff") sddm.powerOff();
    }
}
