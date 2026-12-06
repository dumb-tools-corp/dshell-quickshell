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

    readonly property var targetScreen: {
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === fm.name) return Quickshell.screens[i];
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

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
        if (!capsProc.running) capsProc.running = true;
    }

    Process {
        id: capsProc
        command: ["sh", "-c", "cat /sys/class/leds/*::capslock/brightness 2>/dev/null | grep -q '^1$' && echo 1 || echo 0"]
        stdout: StdioCollector {
            onStreamFinished: {
                ShellState.capsLockOn = (String(text || "").trim() === "1");
            }
        }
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
                pwIn.text = "";
                pwIn.forceActiveFocus();
            }

            function submit() {
                if (win.customMode) {
                    if (ShellHealth.passwordPromptBusy) return;
                    const val = pwIn.text;
                    pwIn.text = "";
                    ShellHealth.submitPasswordPrompt(val);
                    return;
                }
                if (root.busy || !win.flow || !win.flow.isResponseRequired) return;
                const val = pwIn.text;
                pwIn.text = "";
                root.busy = true;
                win.flow.submit(val);
            }

            function cancel() {
                pwIn.text = "";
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
                        onClicked: pwIn.forceActiveFocus()
                    }

                Rectangle {
                    id: card
                    anchors.centerIn: parent
                    scale: 0.96
                    width: Math.min(416, (win.screen ? win.screen.width - 32 : 416))
                    implicitHeight: cardCol.implicitHeight + 36
                    height: implicitHeight
                    radius: Config.cornerRadius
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
                            pwIn.text = "";
                            pwIn.forceActiveFocus();
                        }
                    }

                    Connections {
                        target: ShellHealth
                        function onPasswordPromptShakeNonceChanged() {
                            if (win.customMode) {
                                shakeAnim.restart();
                                pwIn.text = "";
                                pwIn.forceActiveFocus();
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
                                radius: Config.cornerRadius
                                color: Theme.alpha(Theme.primary, 0.16)
                                border.width: 1
                                border.color: Theme.alpha(Theme.primary, 0.45)

                                Text {
                                    anchors.centerIn: parent
                                    text: win.customMode ? (ShellHealth.passwordPromptGlyph || "󰌾") : "󰌾"
                                    font.family: Theme.fontFamily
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

                        // Multi-identity selector (shown when polkit allows choosing among multiple admin users)
                        ColumnLayout {
                            visible: win.identityList.length > 1
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: "IDENTITY"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 2)
                                font.bold: true
                                color: Theme.on_surface_variant
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 6

                                Repeater {
                                    model: win.identityList
                                    delegate: Rectangle {
                                        id: idChip
                                        required property var modelData
                                        readonly property string label: root.identityName(modelData)
                                        readonly property bool isCurrent: label.length > 0 && label === win.authUser
                                        height: 28
                                        width: idChipTxt.implicitWidth + 18
                                        radius: Config.cornerRadius
                                        activeFocusOnTab: true
                                        color: isCurrent ? Theme.primary : ((idChipM.containsMouse || activeFocus) ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.6))
                                        border.width: activeFocus ? 1.5 : 1
                                        border.color: activeFocus ? Theme.foreground : (isCurrent ? Theme.primary : Theme.outline_variant)
                                        Accessible.role: Accessible.RadioButton
                                        Accessible.name: "Authenticate as " + label
                                        Keys.onReturnPressed: win.selectIdentity(modelData)
                                        Keys.onEnterPressed: win.selectIdentity(modelData)
                                        Keys.onSpacePressed: win.selectIdentity(modelData)

                                        Text {
                                            id: idChipTxt
                                            anchors.centerIn: parent
                                            text: idChip.label
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeSmall
                                            font.bold: idChip.isCurrent
                                            color: idChip.isCurrent ? Theme.on_primary : Theme.foreground
                                        }

                                        MouseArea {
                                            id: idChipM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: win.selectIdentity(idChip.modelData)
                                        }
                                    }
                                }
                            }
                        }

                        // Password input box
                        Rectangle {
                            Layout.fillWidth: true
                            height: 40
                            radius: Config.cornerRadius
                            color: Theme.surface_variant
                            border.width: 1
                            border.color: pwIn.activeFocus ? Theme.primary : Theme.outline_variant
                            clip: true

                            Rectangle {
                                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                height: 2
                                color: win.isError ? Theme.error : Theme.primary
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 6
                                anchors.bottomMargin: 2
                                spacing: 6

                                TextInput {
                                    id: pwIn
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    verticalAlignment: Text.AlignVCenter
                                    focus: true
                                    activeFocusOnTab: true
                                    enabled: !root.isBusy
                                    KeyNavigation.tab: cancelBtn
                                    KeyNavigation.backtab: authBtn
                                    echoMode: (root.showPw || (win.flow && win.flow.responseVisible)) ? TextInput.Normal : TextInput.Password
                                    passwordCharacter: "•"
                                    color: Theme.foreground
                                    selectionColor: Theme.primary
                                    selectedTextColor: Theme.on_primary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize
                                    clip: true
                                    Accessible.role: Accessible.EditableText
                                    Accessible.name: (win.flow && win.flow.inputPrompt) ? win.flow.inputPrompt : "Password"
                                    onAccepted: win.submit()
                                    Keys.onPressed: (ev) => {
                                        if (ev.key === Qt.Key_CapsLock) capsDelayTimer.restart();
                                    }

                                    Component.onCompleted: Qt.callLater(() => forceActiveFocus())

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: pwIn.text.length === 0
                                        text: root.isBusy ? "Authenticating…" : ((win.flow && win.flow.inputPrompt) ? win.flow.inputPrompt : "Password")
                                        color: Theme.on_surface_variant
                                        font: pwIn.font
                                    }
                                }

                                Rectangle {
                                    width: 28; height: 28; radius: Config.cornerRadius
                                    color: eyeM.containsMouse ? Theme.alpha(Theme.foreground, 0.1) : "transparent"
                                    Accessible.role: Accessible.Button
                                    Accessible.name: "Reveal password"
                                    Text { anchors.centerIn: parent; text: root.showPw ? "󰈉" : "󰈈"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize }
                                    MouseArea {
                                        id: eyeM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onPressed: root.showPw = true
                                        onReleased: { root.showPw = false; pwIn.forceActiveFocus(); }
                                        onCanceled: root.showPw = false
                                    }
                                }
                            }
                        }

                        Text {
                            visible: ShellState.capsLockOn
                            Layout.fillWidth: true
                            text: "󰪛  Caps Lock is on"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                            font.bold: true
                            color: Theme.warning
                        }

                        Text {
                            visible: text.length > 0
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: {
                                if (root.isBusy) return "Authenticating…";
                                if (win.customMode) return ShellHealth.passwordPromptError;
                                if (!win.flow) return "";
                                if (win.flow.supplementaryMessage && win.flow.supplementaryMessage.length > 0)
                                    return win.flow.supplementaryMessage;
                                if (win.flow.failed) return "Authentication failed. Please try again.";
                                return "";
                            }
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                            font.bold: true
                            color: (!root.isBusy && win.isError) ? Theme.error : Theme.on_surface_variant
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Item { Layout.fillWidth: true }

                            Rectangle {
                                id: cancelBtn
                                width: 92; height: 32; radius: Config.cornerRadius
                                activeFocusOnTab: true
                                KeyNavigation.tab: authBtn
                                KeyNavigation.backtab: pwIn
                                color: (cM.containsMouse || activeFocus) ? Theme.surface_variant : "transparent"
                                border.width: activeFocus ? 1.5 : 1
                                border.color: activeFocus ? Theme.primary : Theme.outline_variant
                                Accessible.role: Accessible.Button
                                Accessible.name: "Cancel authentication"
                                Keys.onReturnPressed: win.cancel()
                                Keys.onEnterPressed: win.cancel()
                                Keys.onSpacePressed: win.cancel()
                                Text { anchors.centerIn: parent; text: "Cancel"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                                MouseArea { id: cM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.cancel() }
                            }

                            Rectangle {
                                id: authBtn
                                width: Math.max(128, authBtnTxt.implicitWidth + 28); height: 32; radius: Config.cornerRadius
                                activeFocusOnTab: true
                                KeyNavigation.tab: pwIn
                                KeyNavigation.backtab: cancelBtn
                                opacity: root.isBusy ? 0.72 : 1.0
                                color: (aM.containsMouse || activeFocus) ? Qt.lighter(Theme.primary, 1.1) : Theme.primary
                                border.width: activeFocus ? 1.5 : 0
                                border.color: Theme.foreground
                                Accessible.role: Accessible.Button
                                Accessible.name: authBtnTxt.text
                                Keys.onReturnPressed: win.submit()
                                Keys.onEnterPressed: win.submit()
                                Keys.onSpacePressed: win.submit()
                                Text {
                                    id: authBtnTxt
                                    anchors.centerIn: parent
                                    text: root.isBusy
                                        ? "Authenticating…"
                                        : (win.customMode ? (ShellHealth.passwordPromptActionLabel || "Authenticate") : "Authenticate")
                                    color: Theme.on_primary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: true
                                }
                                MouseArea { id: aM; anchors.fill: parent; enabled: !root.isBusy; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.submit() }
                            }
                        }
                    }
                }
                }
            }
        }
    }
}
