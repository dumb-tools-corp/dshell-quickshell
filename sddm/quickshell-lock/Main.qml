import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "SddmThemeLogic.js" as SddmThemeLogic

// SDDM Qt6 Theme matching ~/.config/quickshell/overlays/LockScreen.qml:
//   Stage 1 (Curtain): Full crisp wallpaper, upper-center bold clock & date,
//                      bottom-center cue. Click, swipe up, or type any key to lift.
//   Stage 2 (Sign-In): Frosted blurred wallpaper, centered circular avatar & display name,
//                      Fluent bottom-accent password box with peek & submit arrow,
//                      bordered Caps/Num Lock & status pills, session picker, and
//                      keyboard-navigable bottom-right power menu with confirmation.
FocusScope {
    id: root
    width: 1600
    height: 900
    focus: true

    // ---- Synced theme tokens from theme.conf / theme.conf.user (/var/lib/sddm-quickshell/theme.conf)
    function cfgStr(key, fallback) {
        if (typeof config !== "undefined" && config && config[key] !== undefined && String(config[key]).length > 0) {
            return String(config[key]);
        }
        return fallback;
    }

    function cfgInt(key, fallback) {
        if (typeof config !== "undefined" && config && config[key] !== undefined) {
            const n = parseInt(config[key]);
            if (!isNaN(n)) return n;
        }
        return fallback;
    }

    function cfgReal(key, fallback) {
        if (typeof config !== "undefined" && config && config[key] !== undefined) {
            const n = parseFloat(config[key]);
            if (!isNaN(n) && n > 0) return n;
        }
        return fallback;
    }

    function cfgBool(key, fallback) {
        if (typeof config !== "undefined" && config && config[key] !== undefined) {
            const s = String(config[key]).trim().toLowerCase();
            if (s === "true" || s === "1" || s === "yes") return true;
            if (s === "false" || s === "0" || s === "no") return false;
        }
        return fallback;
    }

    function alpha(c, a) {
        const col = Qt.color(c);
        return Qt.rgba(col.r, col.g, col.b, a);
    }

    function toFileUrl(p) {
        const s = String(p || "").trim();
        if (s.length === 0) return "";
        return s.startsWith("file://") ? s : ("file://" + s);
    }

    readonly property string lucideFontUrl: toFileUrl(cfgStr("iconFont", "/var/lib/sddm-quickshell/lucide.ttf"))
    FontLoader {
        id: lucideFont
        source: root.lucideFontUrl
    }
    readonly property bool hasLucide: lucideFont.status === FontLoader.Ready
    readonly property string iconFontFamily: root.hasLucide ? lucideFont.name : root.fontFamily

    readonly property string fontFamily: cfgStr("fontFamily", "JetBrainsMono Nerd Font")
    readonly property real fontScale: Math.max(0.75, Math.min(1.6, cfgReal("fontScale", 1.0)))
    readonly property int fontSize: Math.max(10, Math.round(13 * fontScale))
    readonly property int fontSizeSmall: Math.max(9, Math.round(11 * fontScale))
    readonly property int cornerRadius: cfgInt("cornerRadius", 0)
    readonly property bool highContrast: cfgBool("highContrast", false)
    readonly property int popupBorderWidth: root.highContrast ? 2 : 1
    readonly property bool allowPowerActions: cfgBool("lockScreenAllowPowerActions", true)
    readonly property bool isDark: cfgStr("mode", "dark") !== "light"

    readonly property color cBackground: cfgStr("colorBackground", "#050505")
    readonly property color cForeground: cfgStr("colorForeground", "#ededed")
    readonly property color cSurface: cfgStr("colorSurface", "#0a0a0a")
    readonly property color cOnSurface: cfgStr("colorOnSurface", "#fafafa")
    readonly property color cSurfaceVariant: cfgStr("colorSurfaceVariant", "#141414")
    readonly property color cOnSurfaceVariant: cfgStr("colorOnSurfaceVariant", "#a1a1aa")
    readonly property color cPrimary: cfgStr("colorPrimary", "#458e3b")
    readonly property color cOnPrimary: cfgStr("colorOnPrimary", "#fafafa")
    readonly property color cSecondary: cfgStr("colorSecondary", "#df8957")
    readonly property color cOutline: cfgStr("colorOutline", "#52525b")
    readonly property color cOutlineVariant: cfgStr("colorOutlineVariant", "#262626")
    readonly property color cError: cfgStr("colorError", "#eb413a")
    readonly property color cOnError: cfgStr("colorOnError", "#fafafa")
    readonly property color cWarning: cfgStr("colorWarning", "#f2a420")
    readonly property color cOnWarning: cfgStr("colorOnWarning", "#050505")
    readonly property color popupBorderColor: root.highContrast
        ? (isDark ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(0, 0, 0, 0.55))
        : (isDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.14))

    readonly property string wallpaperUrl: toFileUrl(cfgStr("background", "/var/lib/sddm-quickshell/wallpaper"))
    readonly property string syncedAvatarUrl: toFileUrl(cfgStr("avatar", "/var/lib/sddm-quickshell/face.png"))

    readonly property var powerActions: [
        { id: "sleep",    glyph: root.hasLucide ? "\ue11e" : "󰤄", label: "Sleep",     danger: false },
        { id: "reboot",   glyph: root.hasLucide ? "\ue148" : "󰑐", label: "Restart",   danger: true  },
        { id: "poweroff", glyph: root.hasLucide ? "\ue140" : "󰐥", label: "Shut down", danger: true  }
    ]

    // ---- Users & Sessions
    property var usersList: []
    property int currentUserIdx: 0
    property var sessionsList: []
    property int currentSessionIdx: 0

    readonly property var activeUserObj: (currentUserIdx >= 0 && currentUserIdx < usersList.length)
                                         ? usersList[currentUserIdx]
                                         : ({ name: (typeof userModel !== "undefined" && userModel && userModel.lastUser) ? userModel.lastUser : "user", realName: "", icon: "" })
    readonly property string userName: activeUserObj.name || "user"
    readonly property string displayName: {
        const rn = (activeUserObj.realName || "").trim();
        if (rn.length > 0) return rn;
        return userName.length > 0 ? (userName.charAt(0).toUpperCase() + userName.slice(1)) : "User";
    }
    readonly property string avatarUrl: {
        // Prefer the synced world-readable avatar when available; fall back to userModel.icon.
        if (syncedAvatarUrl.length > 0 && currentUserIdx === 0) {
            return syncedAvatarUrl;
        }
        const ic = String(activeUserObj.icon || "").trim();
        if (ic.length > 0 && ic !== "face-plain" && !ic.endsWith("default.face.icon") && !ic.endsWith(".face.icon")) {
            return toFileUrl(ic);
        }
        return syncedAvatarUrl;
    }

    readonly property string activeSessionName: (currentSessionIdx >= 0 && currentSessionIdx < sessionsList.length && sessionsList[currentSessionIdx])
                                                ? sessionsList[currentSessionIdx].name
                                                : "Hyprland"

    // ---- Interaction State (mirrors LockScreen.qml)
    property bool signInOpen: false
    property bool showPassword: false
    property bool powerMenuOpen: false
    property bool sessionMenuOpen: false
    property bool userMenuOpen: false
    property string confirmPowerAction: ""
    property int powerFocusIndex: 0
    property int sessionFocusIndex: 0

    property string passwordText: ""
    property string statusMessage: ""
    property bool statusIsError: false
    property bool authenticating: false
    property bool capsLockOn: (typeof keyboard !== "undefined" && keyboard) ? !!keyboard.capsLock : false
    property bool numLockOn: (typeof keyboard !== "undefined" && keyboard) ? !!keyboard.numLock : false
    property int shakeNonce: 0
    property date now: new Date()

    function refreshKeyboardLeds() {
        SddmThemeLogic.refreshKeyboardLeds(root, (typeof keyboard !== "undefined") ? keyboard : null);
    }

    function syncFocus() {
        SddmThemeLogic.syncFocus(root, bottomBar, authPanel, headerBar);
    }

    function openSignIn(initialChar) {
        SddmThemeLogic.openSignIn(root, initialChar, curtainIdleTimer);
    }

    function returnToCurtain() {
        SddmThemeLogic.returnToCurtain(root, curtainIdleTimer);
    }

    function submitPassword() {
        SddmThemeLogic.submitPassword(root, curtainIdleTimer, authWatchdogTimer, (typeof sddm !== "undefined") ? sddm : null);
    }

    function triggerPowerAction(action) {
        SddmThemeLogic.triggerPowerAction(root, action, powerConfirmReset, (typeof sddm !== "undefined") ? sddm : null);
    }

    // Hidden collectors to safely read SDDM's C++ QAbstractListModels into JS arrays
    Repeater {
        id: userCollector
        model: (typeof userModel !== "undefined") ? userModel : 0
        delegate: Item {
            Component.onCompleted: {
                const uName = (model && model.name) ? String(model.name) : "";
                const uReal = (model && model.realName) ? String(model.realName) : "";
                const uIcon = (model && model.icon) ? String(model.icon) : "";
                let arr = root.usersList.slice();
                arr[index] = { name: uName, realName: uReal, icon: uIcon };
                root.usersList = arr;
                if (typeof userModel !== "undefined" && userModel) {
                    if (index === userModel.lastIndex || (userModel.lastUser && uName === userModel.lastUser)) {
                        root.currentUserIdx = index;
                    }
                }
            }
        }
    }

    Repeater {
        id: sessionCollector
        model: (typeof sessionModel !== "undefined") ? sessionModel : 0
        delegate: Item {
            Component.onCompleted: {
                const sName = (model && model.name) ? String(model.name) : "";
                const sFile = (model && model.file) ? String(model.file) : "";
                let arr = root.sessionsList.slice();
                arr[index] = { name: sName, file: sFile };
                root.sessionsList = arr;
                if (typeof sessionModel !== "undefined" && sessionModel) {
                    if (sessionModel.lastIndex >= 0 && index === sessionModel.lastIndex) {
                        root.currentSessionIdx = index;
                    } else if (sessionModel.lastIndex < 0 && sName.toLowerCase() === "hyprland") {
                        root.currentSessionIdx = index;
                    }
                }
            }
        }
    }

    // SDDM authentication feedback
    Connections {
        target: (typeof sddm !== "undefined") ? sddm : null
        ignoreUnknownSignals: true
        function onLoginSucceeded() {
            authWatchdogTimer.stop();
            root.passwordText = "";
            root.statusMessage = "Welcome";
            root.statusIsError = false;
        }
        function onLoginFailed() {
            authWatchdogTimer.stop();
            root.authenticating = false;
            root.passwordText = "";
            root.statusIsError = true;
            root.statusMessage = "The password is incorrect. Try again.";
            root.shakeNonce++;
            curtainIdleTimer.restart();
        }
        function onInformationMessage(message) {
            if (message && message.length > 0) {
                root.statusMessage = message;
            }
        }
        function onErrorMessage(message) {
            authWatchdogTimer.stop();
            root.authenticating = false;
            root.passwordText = "";
            root.statusIsError = true;
            root.statusMessage = (message && message.length > 0) ? String(message) : "Authentication error. Try again.";
            root.shakeNonce++;
            curtainIdleTimer.restart();
        }
    }

    Timer {
        id: authWatchdogTimer
        interval: 20000
        repeat: false
        onTriggered: {
            if (root.authenticating) {
                root.authenticating = false;
                root.passwordText = "";
                root.statusIsError = true;
                root.statusMessage = "Authentication timed out. Try again.";
                curtainIdleTimer.restart();
            }
        }
    }

    Connections {
        target: (typeof keyboard !== "undefined") ? keyboard : null
        ignoreUnknownSignals: true
        function onCapsLockChanged() { root.capsLockOn = !!keyboard.capsLock; }
        function onNumLockChanged() { root.numLockOn = !!keyboard.numLock; }
    }

    Timer {
        interval: Math.max(1000, (60 - root.now.getSeconds()) * 1000 - root.now.getMilliseconds() + 50)
        repeat: true
        running: true
        onTriggered: root.now = new Date()
    }

    Timer {
        id: curtainIdleTimer
        interval: 30000
        repeat: false
        onTriggered: {
            if (root.signInOpen && !root.authenticating && root.passwordText.length === 0
                && !root.powerMenuOpen && !root.sessionMenuOpen && !root.userMenuOpen) {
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

    Component.onCompleted: {
        refreshKeyboardLeds();
        fadeInAnim.start();
        Qt.callLater(root.syncFocus);
    }

    Item {
        id: container
        anchors.fill: parent
        opacity: 0

        NumberAnimation {
            id: fadeInAnim
            target: container
            property: "opacity"
            from: 0
            to: 1
            duration: 220
            easing.type: Easing.OutCubic
        }

        readonly property bool softwareRendering: GraphicsInfo.api === GraphicsInfo.Software

        // ---- Wallpaper Layer (Crisp on Curtain -> Frosted Blur on Sign-In)
        Rectangle {
            anchors.fill: parent
            color: root.cBackground
        }

        Image {
            id: wpImage
            anchors.fill: parent
            source: root.wallpaperUrl
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            sourceSize: (container.width > 0 && container.height > 0)
                ? Qt.size(Math.round(container.width), Math.round(container.height))
                : undefined
            smooth: true
            scale: (container.softwareRendering && root.signInOpen) ? 1.04 : 1.0
            Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
            visible: container.softwareRendering && wpImage.status === Image.Ready
        }

        MultiEffect {
            anchors.fill: parent
            scale: root.signInOpen ? 1.06 : 1.0
            source: wpImage
            visible: !container.softwareRendering && wpImage.status === Image.Ready
            blurEnabled: blur > 0.001
            blurMax: 52
            blur: root.signInOpen ? 0.72 : 0.0
            brightness: root.signInOpen ? -0.18 : -0.04

            Behavior on blur { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
            Behavior on brightness { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
        }

        // Subtle vignette for crisp legibility on both light & dark wallpapers
        Rectangle {
            anchors.fill: parent
            opacity: root.signInOpen ? 1.0 : 0.65
            Behavior on opacity { NumberAnimation { duration: 260 } }
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, root.signInOpen ? 0.42 : 0.34) }
                GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, root.signInOpen ? 0.34 : 0.08) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, root.signInOpen ? 0.58 : 0.45) }
            }
        }

        // Stage 1: Windows 11 Curtain (Crisp wallpaper + Upper Clock)
        SddmHeaderBar {
            id: headerBar
            anchors.fill: parent
            signInOpen: root.signInOpen
            fontFamily: root.fontFamily
            iconFontFamily: root.iconFontFamily
            hasLucide: root.hasLucide
            cornerRadius: root.cornerRadius
            fontScale: root.fontScale
            now: root.now
            onOpenSignInRequested: (ch) => root.openSignIn(ch)
            onRefreshLedsRequested: Qt.callLater(root.refreshKeyboardLeds)
        }

        // Stage 2: Sign-In Screen (Circular Avatar + Fluent Input Box)
        SddmAuthPanel {
            id: authPanel
            anchors.fill: parent
            signInOpen: root.signInOpen
            powerMenuOpen: root.powerMenuOpen
            sessionMenuOpen: root.sessionMenuOpen
            sessionsCount: root.sessionsList.length
            allowPowerActions: root.allowPowerActions
            avatarUrl: root.avatarUrl
            syncedAvatarUrl: root.syncedAvatarUrl
            displayName: root.displayName
            usersCount: root.usersList.length
            passwordText: root.passwordText
            showPassword: root.showPassword
            authenticating: root.authenticating
            statusMessage: root.statusMessage
            statusIsError: root.statusIsError
            capsLockOn: root.capsLockOn
            numLockOn: root.numLockOn
            shakeNonce: root.shakeNonce
            fontFamily: root.fontFamily
            iconFontFamily: root.iconFontFamily
            hasLucide: root.hasLucide
            fontScale: root.fontScale
            fontSize: root.fontSize
            fontSizeSmall: root.fontSizeSmall
            cornerRadius: root.cornerRadius
            cSurface: root.cSurface
            cForeground: root.cForeground
            cOnSurfaceVariant: root.cOnSurfaceVariant
            cPrimary: root.cPrimary
            cOnPrimary: root.cOnPrimary
            cOutline: root.cOutline
            cError: root.cError
            cWarning: root.cWarning
            popupBorderColor: root.popupBorderColor

            onBackdropClicked: {
                root.powerMenuOpen = false;
                root.sessionMenuOpen = false;
                root.userMenuOpen = false;
                root.confirmPowerAction = "";
                curtainIdleTimer.restart();
            }
            onCycleUserRequested: {
                root.currentUserIdx = (root.currentUserIdx + 1) % root.usersList.length;
                root.passwordText = "";
                root.statusMessage = "";
                root.statusIsError = false;
            }
            onPasswordEdited: (val) => {
                root.passwordText = val;
                curtainIdleTimer.restart();
                if (root.statusIsError) {
                    root.statusIsError = false;
                    root.statusMessage = "";
                }
            }
            onSubmitRequested: root.submitPassword()
            onShowPasswordRequested: (show) => { root.showPassword = show; }
            onOpenSessionMenuRequested: {
                if (root.sessionsList.length === 0) return;
                root.sessionMenuOpen = true;
                root.powerMenuOpen = false;
                root.confirmPowerAction = "";
                root.sessionFocusIndex = Math.max(0, Math.min(root.currentSessionIdx, root.sessionsList.length - 1));
                Qt.callLater(() => bottomBar.focusSessionMenu());
                curtainIdleTimer.restart();
            }
            onOpenPowerMenuRequested: {
                root.powerMenuOpen = true;
                root.sessionMenuOpen = false;
                root.powerFocusIndex = 0;
                root.confirmPowerAction = "";
                Qt.callLater(() => bottomBar.focusPowerMenu());
                curtainIdleTimer.restart();
            }
            onEscapePressed: {
                if (root.powerMenuOpen || root.sessionMenuOpen || root.userMenuOpen) {
                    root.powerMenuOpen = false;
                    root.sessionMenuOpen = false;
                    root.userMenuOpen = false;
                    root.confirmPowerAction = "";
                } else if (root.passwordText.length > 0) {
                    root.passwordText = "";
                    root.statusMessage = "";
                    root.statusIsError = false;
                } else {
                    root.returnToCurtain();
                }
            }
            onRefreshLedsRequested: Qt.callLater(root.refreshKeyboardLeds)
            onUserActivity: curtainIdleTimer.restart()
        }

        // Bottom-left Session Picker + Bottom-right Utility & Power Strip
        SddmBottomBar {
            id: bottomBar
            anchors.fill: parent
            signInOpen: root.signInOpen
            allowPowerActions: root.allowPowerActions
            sessionsList: root.sessionsList
            currentSessionIdx: root.currentSessionIdx
            activeSessionName: root.activeSessionName
            sessionMenuOpen: root.sessionMenuOpen
            sessionFocusIndex: root.sessionFocusIndex
            powerActions: root.powerActions
            powerMenuOpen: root.powerMenuOpen
            confirmPowerAction: root.confirmPowerAction
            powerFocusIndex: root.powerFocusIndex
            hasMultipleKbLayouts: typeof keyboard !== "undefined" && keyboard && keyboard.layouts && keyboard.layouts.length > 1
            currentKbShortName: (typeof keyboard !== "undefined" && keyboard && keyboard.layouts && keyboard.layouts[keyboard.currentLayout])
                                ? keyboard.layouts[keyboard.currentLayout].shortName.toUpperCase()
                                : "US"
            fontFamily: root.fontFamily
            iconFontFamily: root.iconFontFamily
            hasLucide: root.hasLucide
            fontSizeSmall: root.fontSizeSmall
            cornerRadius: root.cornerRadius
            popupBorderWidth: root.popupBorderWidth
            cSurface: root.cSurface
            cSurfaceVariant: root.cSurfaceVariant
            cForeground: root.cForeground
            cOnSurfaceVariant: root.cOnSurfaceVariant
            cPrimary: root.cPrimary
            cError: root.cError
            cOnError: root.cOnError
            cWarning: root.cWarning
            cOnWarning: root.cOnWarning
            popupBorderColor: root.popupBorderColor

            onSessionSelected: (idx) => {
                root.currentSessionIdx = idx;
                root.sessionFocusIndex = idx;
                root.sessionMenuOpen = false;
                Qt.callLater(() => authPanel.focusInput());
                curtainIdleTimer.restart();
            }
            onSessionFocusChanged: (idx) => {
                root.sessionFocusIndex = idx;
            }
            onSessionMenuClosed: {
                root.sessionMenuOpen = false;
                Qt.callLater(() => authPanel.focusInput());
                curtainIdleTimer.restart();
            }
            onSessionMenuTabNext: {
                root.sessionMenuOpen = false;
                if (root.allowPowerActions) {
                    root.powerMenuOpen = true;
                    root.powerFocusIndex = 0;
                    root.confirmPowerAction = "";
                    Qt.callLater(() => bottomBar.focusPowerMenu());
                } else {
                    Qt.callLater(() => authPanel.focusInput());
                }
                curtainIdleTimer.restart();
            }
            onSessionMenuToggled: {
                root.sessionMenuOpen = !root.sessionMenuOpen;
                root.powerMenuOpen = false;
                root.confirmPowerAction = "";
                if (root.sessionMenuOpen) {
                    root.sessionFocusIndex = Math.max(0, Math.min(root.currentSessionIdx, root.sessionsList.length - 1));
                    Qt.callLater(() => bottomBar.focusSessionMenu());
                } else {
                    Qt.callLater(() => authPanel.focusInput());
                }
                curtainIdleTimer.restart();
            }
            onPowerFocusChanged: (idx) => {
                root.powerFocusIndex = idx;
                if (root.confirmPowerAction.length > 0) {
                    root.confirmPowerAction = "";
                    powerConfirmReset.stop();
                }
            }
            onPowerActionTriggered: (actionId) => root.triggerPowerAction(actionId)
            onPowerMenuClosed: {
                root.powerMenuOpen = false;
                root.confirmPowerAction = "";
                Qt.callLater(() => authPanel.focusInput());
            }
            onPowerMenuTabPrev: {
                root.powerMenuOpen = false;
                root.confirmPowerAction = "";
                if (root.sessionsList.length > 0) {
                    root.sessionMenuOpen = true;
                    root.sessionFocusIndex = Math.max(0, Math.min(root.currentSessionIdx, root.sessionsList.length - 1));
                    Qt.callLater(() => bottomBar.focusSessionMenu());
                } else {
                    Qt.callLater(() => authPanel.focusInput());
                }
                curtainIdleTimer.restart();
            }
            onPowerMenuToggled: {
                root.powerMenuOpen = !root.powerMenuOpen;
                root.sessionMenuOpen = false;
                root.confirmPowerAction = "";
                root.powerFocusIndex = 0;
                if (root.powerMenuOpen) Qt.callLater(() => bottomBar.focusPowerMenu());
                else Qt.callLater(() => authPanel.focusInput());
                curtainIdleTimer.restart();
            }
            onKeyboardLayoutCycled: {
                if (typeof keyboard !== "undefined" && keyboard && keyboard.layouts.length > 1) {
                    keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length;
                }
                curtainIdleTimer.restart();
            }
            onUserActivity: curtainIdleTimer.restart()
        }
    }
}
