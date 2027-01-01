import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Polkit
import ".."

// Native themed PolicyKit authentication agent (replaces polkit-gnome).
Scope {
    id: root

    property bool showPw: false
    property int shakeNonce: 0
    property bool busy: false

    readonly property bool hasPolkitFlow: agent.isActive && !!agent.flow
    readonly property bool isCustomMode: !hasPolkitFlow && ShellHealth.passwordPromptActive
    readonly property bool isBusy: isCustomMode ? ShellHealth.passwordPromptBusy : root.busy

    readonly property var targetScreen: ShellState.focusedScreen

    function identityName(item) {
        if (!item) return "";
        if (typeof item === "string") return item;
        return String(item.displayName || item.userName || item.name || item.user || "");
    }

    function identityListFor(flow) {
        if (!flow || !flow.identities) return [];
        const ids = flow.identities;
        const raw = ids.values ? ids.values : ids;
        if (!raw || !raw.length) return [];
        const out = [];
        for (let i = 0; i < raw.length; i++) {
            if (raw[i]) out.push(raw[i]);
        }
        return out;
    }

    function identityLabel(flow) {
        if (!flow) return Quickshell.env("USER") || "";
        const direct = identityName(flow.selectedIdentity || flow.identity);
        if (direct.length > 0) return direct;
        const list = identityListFor(flow);
        if (list.length > 0) {
            const first = identityName(list[0]);
            if (first.length > 0) return first;
        }
        return Quickshell.env("USER") || "";
    }

    function refreshCapsLock() {
        ShellState.refreshKeyboardLeds();
    }

    Timer {
        id: capsDelayTimer
        interval: 60
        repeat: false
        onTriggered: root.refreshCapsLock()
    }

    PolkitAgent {
        id: agent
        onAuthenticationRequestStarted: {
            root.showPw = false;
            root.busy = false;
            root.refreshCapsLock();
        }
        onFlowChanged: {
            root.busy = false;
            if (agent.flow) root.refreshCapsLock();
        }
    }

    Connections {
        target: agent.flow
        ignoreUnknownSignals: true
        function onAuthenticationFailed() {
            root.busy = false;
            root.shakeNonce++;
        }
        function onIsResponseRequiredChanged() {
            if (agent.flow && agent.flow.isResponseRequired) root.busy = false;
        }
        function onInputPromptChanged() {
            if (agent.flow && agent.flow.isResponseRequired) root.busy = false;
        }
        function onSelectedIdentityChanged() {
            root.busy = false;
        }
        function onSupplementaryMessageChanged() {
            if (agent.flow && agent.flow.isResponseRequired) root.busy = false;
        }
        function onIsCompletedChanged() {
            root.busy = false;
        }
    }

    Connections {
        target: ShellHealth
        function onPasswordPromptActiveChanged() {
            if (ShellHealth.passwordPromptActive) {
                root.showPw = false;
                root.refreshCapsLock();
            }
        }
    }

    Connections {
        target: ShellState
        function onScreenLockedChanged() {
            if (!ShellState.screenLocked) return;
            root.busy = false;
            root.showPw = false;
            if (ShellHealth.passwordPromptActive) ShellHealth.cancelPasswordPrompt();
            if (agent.flow) agent.flow.cancelAuthenticationRequest();
        }
    }

    LazyLoader {
        active: !ShellState.screenLocked && (root.hasPolkitFlow || ShellHealth.passwordPromptActive)

        PanelWindow {
            id: win
            screen: root.targetScreen
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-polkit"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            readonly property bool customMode: root.isCustomMode
            readonly property var flow: win.customMode ? null : agent.flow
            readonly property var identityList: win.customMode ? [] : root.identityListFor(win.flow)
            readonly property string authUser: win.customMode ? (Quickshell.env("USER") || "") : root.identityLabel(win.flow)
            readonly property bool isError: win.customMode
                ? (ShellHealth.passwordPromptError.length > 0)
                : (!!win.flow && (win.flow.failed || win.flow.supplementaryIsError))

            onCustomModeChanged: {
                root.showPw = false;
                authForm.clearInput();
            }
            onFlowChanged: {
                root.showPw = false;
                authForm.clearInput();
            }

            function selectIdentity(item) {
                if (win.customMode || !win.flow || !item) return;
                try {
                    if (typeof win.flow.selectIdentity === "function") {
                        win.flow.selectIdentity(item);
                    } else {
                        win.flow.selectedIdentity = item;
                    }
                } catch (e) {}
                root.busy = false;
                authForm.clearAndFocus();
            }

            function submit() {
                if (win.customMode) {
                    if (ShellHealth.passwordPromptBusy) return;
                    const val = authForm.passwordText;
                    authForm.clearInput();
                    ShellHealth.submitPasswordPrompt(val);
                    return;
                }
                if (root.busy || !win.flow || !win.flow.isResponseRequired) return;
                const val = authForm.passwordText;
                authForm.clearInput();
                root.busy = true;
                win.flow.submit(val);
            }

            function cancel() {
                authForm.clearInput();
                if (win.customMode) {
                    ShellHealth.cancelPasswordPrompt();
                    return;
                }
                root.busy = false;
                if (win.flow) win.flow.cancelAuthenticationRequest();
            }

            FocusScope {
                id: keyRoot
                anchors.fill: parent
                focus: true
                opacity: 0

                ParallelAnimation {
                    id: enterAnim
                    NumberAnimation { target: keyRoot; property: "opacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
                    NumberAnimation { target: card; property: "scale"; from: 0.96; to: 1.0; duration: 170; easing.type: Easing.OutCubic }
                }

                Component.onCompleted: {
                    root.refreshCapsLock();
                    enterAnim.start();
                }

                Keys.onPressed: (ev) => {
                    if (ev.key === Qt.Key_CapsLock) {
                        capsDelayTimer.restart();
                    }
                }

                Keys.onEscapePressed: (ev) => {
                    win.cancel();
                    ev.accepted = true;
                }

                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, 0.56)

                    MouseArea {
                        anchors.fill: parent
                        onClicked: authForm.focusInput()
                    }

                Rectangle {
                    id: card
                    anchors.centerIn: parent
                    scale: 0.96
                    width: Math.min(416, (win.screen ? win.screen.width - 32 : 416))
                    implicitHeight: cardCol.implicitHeight + 36
                    height: implicitHeight
                    radius: Theme.windowRounding
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.popupBorderColor

                    SequentialAnimation {
                        id: shakeAnim
                        NumberAnimation { target: card; property: "anchors.horizontalCenterOffset"; to: -10; duration: 45 }
                        NumberAnimation { target: card; property: "anchors.horizontalCenterOffset"; to: 10;  duration: 55 }
                        NumberAnimation { target: card; property: "anchors.horizontalCenterOffset"; to: -6;  duration: 50 }
                        NumberAnimation { target: card; property: "anchors.horizontalCenterOffset"; to: 0;   duration: 45 }
                    }

                    Connections {
                        target: root
                        function onShakeNonceChanged() {
                            shakeAnim.restart();
                            authForm.clearAndFocus();
                        }
                    }

                    Connections {
                        target: ShellHealth
                        function onPasswordPromptShakeNonceChanged() {
                            if (win.customMode) {
                                shakeAnim.restart();
                                authForm.clearAndFocus();
                            }
                        }
                    }

                    ColumnLayout {
                        id: cardCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 18
                        spacing: 14

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            Rectangle {
                                Layout.preferredWidth: 42
                                Layout.preferredHeight: 42
                                radius: Theme.windowRounding
                                color: Theme.alpha(Theme.primary, 0.16)
                                border.width: 1
                                border.color: Theme.alpha(Theme.primary, 0.45)

                                Text {
                                    anchors.centerIn: parent
                                    text: Theme.icon(win.customMode ? (ShellHealth.passwordPromptGlyph || "lock") : "lock")
                                    font.family: Theme.iconFontFor(win.customMode ? (ShellHealth.passwordPromptGlyph || "lock") : "lock")
                                    font.pixelSize: Math.round(20 * Config.fontScale)
                                    color: Theme.primary
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    Layout.fillWidth: true
                                    text: win.customMode ? (ShellHealth.passwordPromptTitle || "Authentication Required") : "Authentication Required"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeLarge
                                    font.bold: true
                                    color: Theme.foreground
                                }
                                Text {
                                    Layout.fillWidth: true
                                    visible: text.length > 0
                                    text: {
                                        const parts = [];
                                        if (win.authUser.length > 0) parts.push("User: " + win.authUser);
                                        if (win.customMode) {
                                            if (ShellHealth.passwordPromptSubtitle) parts.push(ShellHealth.passwordPromptSubtitle);
                                        } else if (win.flow && win.flow.actionId) {
                                            parts.push(String(win.flow.actionId));
                                        }
                                        return parts.join("  ·  ");
                                    }
                                    elide: Text.ElideMiddle
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.max(9, Theme.fontSizeSmall - 2)
                                    color: Theme.on_surface_variant
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: win.customMode
                                ? ShellHealth.passwordPromptMessage
                                : (win.flow ? String(win.flow.message || "Enter your password to authorize this action.") : "")
                            wrapMode: Text.Wrap
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.foreground
                        }

                        PolkitAuthForm {
                            id: authForm
                            Layout.fillWidth: true
                            identityList: win.identityList
                            authUser: win.authUser
                            showPw: root.showPw
                            isBusy: root.isBusy
                            isError: win.isError
                            responseVisible: !!(win.flow && win.flow.responseVisible)
                            inputPrompt: (win.flow && win.flow.inputPrompt) ? win.flow.inputPrompt : "Password"
                            statusText: {
                                if (root.isBusy) return "Authenticating…";
                                if (win.customMode) return ShellHealth.passwordPromptError;
                                if (!win.flow) return "";
                                if (win.flow.supplementaryMessage && win.flow.supplementaryMessage.length > 0)
                                    return win.flow.supplementaryMessage;
                                if (win.flow.failed) return "Authentication failed. Please try again.";
                                return "";
                            }
                            actionLabel: win.customMode ? (ShellHealth.passwordPromptActionLabel || "Authenticate") : "Authenticate"

                            onIdentitySelected: (item) => win.selectIdentity(item)
                            onSubmitRequested: win.submit()
                            onCancelRequested: win.cancel()
                            onCapsLockKeyPressed: capsDelayTimer.restart()
                            onRevealChanged: (show) => { root.showPw = show; }
                        }
                    }
                }
                }
            }
        }
    }
}
