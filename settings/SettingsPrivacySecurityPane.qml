import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../popups"
import ".."

// Settings > Privacy & Security: live hardware access, Flatpak / portal
// permissions, firewall + disk encryption + sessions, and user accounts.
// subTab: "privacy" | "security" | "users" (driven by SettingsContentPane).
ColumnLayout {
    id: pane

    property string subTab: "privacy"
    property string highlightedItemId: ""

    readonly property string _tab: (pane.subTab === "security" || pane.subTab === "users") ? pane.subTab : "privacy"
    readonly property string _scriptPath: (Quickshell.env("HOME") || "") + "/.config/quickshell/scripts/security-audit.py"

    property var audit: ({})
    property bool loading: false
    property bool busy: false
    property string statusMsg: ""
    property string errorMsg: ""
    property string _pendingPassword: ""
    property string _pendingSuccess: ""

    property string editFullname: ""
    property string pwNew: ""
    property string pwConfirm: ""
    property bool showChangePassword: false
    property string addUsername: ""
    property string addFullname: ""
    property string addPassword: ""
    property string addConfirm: ""
    property bool addAdmin: false
    property bool showAddUser: false

    spacing: 16

    readonly property var flatpakApps: Array.isArray(pane.audit.flatpakApps) ? pane.audit.flatpakApps : []
    readonly property var portalPermissions: Array.isArray(pane.audit.portalPermissions) ? pane.audit.portalPermissions : []
    readonly property var firewall: pane.audit.firewall || ({})
    readonly property bool ufwActive: !!(pane.firewall.ufw && pane.firewall.ufw.active)
    readonly property bool nftActive: !!(pane.firewall.nftables && pane.firewall.nftables.active)
    readonly property var firewallRules: Array.isArray(pane.firewall.rules) ? pane.firewall.rules : []
    readonly property var encryptionVolumes: Array.isArray(pane.audit.encryption) ? pane.audit.encryption : []
    readonly property var usersData: pane.audit.users || ({})
    readonly property var currentUser: pane.usersData.current || ({})
    readonly property var userList: Array.isArray(pane.usersData.list) ? pane.usersData.list : []
    readonly property var sessionList: Array.isArray(pane.audit.sessions) ? pane.audit.sessions : []

    readonly property int encryptedCount: {
        let n = 0;
        for (let i = 0; i < pane.encryptionVolumes.length; i++)
            if (pane.encryptionVolumes[i] && pane.encryptionVolumes[i].encrypted) n++;
        return n;
    }
    readonly property int plainPartCount: {
        let n = 0;
        for (let i = 0; i < pane.encryptionVolumes.length; i++) {
            const v = pane.encryptionVolumes[i];
            if (v && String(v.type || "") === "part" && !v.encrypted && String(v.fstype || "").length > 0) n++;
        }
        return n;
    }

    function permLabel(perm) {
        switch (String(perm || "")) {
        case "camera": return "Camera";
        case "pulseaudio": return "Audio";
        case "network": return "Network";
        case "home": return "Home";
        case "host": return "Host FS";
        default: return String(perm || "");
        }
    }

    function joinNames(apps) {
        const names = [];
        const list = Array.isArray(apps) ? apps : [];
        for (let i = 0; i < list.length; i++) {
            const label = list[i] && list[i].app ? String(list[i].app) : "";
            if (label.length > 0 && names.indexOf(label) < 0) names.push(label);
        }
        return names.join(", ");
    }

    function refreshAudit() {
        if (summaryProc.running) return;
        pane.loading = true;
        summaryProc.running = true;
    }

    function runAction(cmd, password, successMsg) {
        if (actionProc.running) return;
        pane.busy = true;
        pane.errorMsg = "";
        pane.statusMsg = "";
        pane._pendingPassword = String(password || "");
        pane._pendingSuccess = String(successMsg || "Done");
        actionProc.command = cmd;
        actionProc.stdinEnabled = pane._pendingPassword.length > 0;
        actionProc.running = true;
    }

    function _finishAction(ok, payload) {
        pane.busy = false;
        if (ok) {
            pane.statusMsg = pane._pendingSuccess;
            Notify.status(pane._pendingSuccess);
        } else {
            pane.errorMsg = (payload && payload.error) ? String(payload.error) : "Action failed";
        }
        refreshDebounce.restart();
    }

    function saveDisplayName() {
        const name = pane.editFullname.trim();
        const user = String(pane.currentUser.username || "");
        if (name.length === 0 || user.length === 0) return;
        pane.runAction([
            "python3", pane._scriptPath, "change-fullname",
            "--user", user, "--name", name
        ], "", "Display name updated");
    }

    function submitChangePassword() {
        const user = String(pane.currentUser.username || "");
        const pw = pane.pwNew;
        pane.pwNew = "";
        pane.pwConfirm = "";
        pane.showChangePassword = false;
        if (user.length === 0 || pw.length === 0) return;
        pane.runAction(["python3", pane._scriptPath, "change-password", "--user", user], pw, "Password changed for " + user);
    }

    function submitCreateUser() {
        const username = pane.addUsername.trim();
        const fullname = pane.addFullname.trim();
        const pw = pane.addPassword;
        const admin = pane.addAdmin;
        pane.addUsername = "";
        pane.addFullname = "";
        pane.addPassword = "";
        pane.addConfirm = "";
        pane.addAdmin = false;
        pane.showAddUser = false;
        if (username.length === 0 || pw.length === 0) return;
        pane.runAction([
            "python3", pane._scriptPath, "create-user",
            "--username", username, "--fullname", fullname, "--admin", admin ? "true" : "false"
        ], pw, "User " + username + " created");
    }

    Component.onCompleted: {
        pane.refreshAudit();
        PrivacyMonitor.refresh();
    }

    Process {
        id: summaryProc
        command: ["python3", pane._scriptPath, "summary"]
        stdout: StdioCollector {
            onStreamFinished: {
                pane.loading = false;
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    pane.audit = (obj && typeof obj === "object") ? obj : ({});
                    if (pane.editFullname.length === 0 && pane.currentUser.fullname)
                        pane.editFullname = String(pane.currentUser.fullname);
                } catch (e) {
                    pane.audit = ({});
                    pane.errorMsg = "Could not read security audit summary";
                }
            }
        }
        onExited: pane.loading = false
    }

    Process {
        id: actionProc
        stdinEnabled: false
        onStarted: {
            if (pane._pendingPassword.length > 0) {
                actionProc.write(pane._pendingPassword + "\n");
                pane._pendingPassword = "";
                actionProc.stdinEnabled = false;
            }
        }
        stdout: StdioCollector {
            onStreamFinished: {
                let payload = null;
                try { payload = JSON.parse(String(text || "{}")); } catch (e) { payload = null; }
                const lastLineOk = payload && payload.ok === true;
                pane._finishAction(lastLineOk, payload);
            }
        }
        onExited: {
            pane._pendingPassword = "";
            const wasBusy = pane.busy;
            if (wasBusy) pane.busy = false;
        }
    }

    Timer {
        id: refreshDebounce
        interval: 800
        repeat: false
        onTriggered: {
            pane.refreshAudit();
            PrivacyMonitor.refresh();
        }
    }

    // ---- Toolbar: loading / status / refresh ----
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        M3LoadingIndicator {
            visible: pane.loading || pane.busy
            running: pane.loading || pane.busy
            indicatorSize: 20
        }

        Text {
            Layout.fillWidth: true
            visible: pane.errorMsg.length > 0 || pane.statusMsg.length > 0
            text: pane.errorMsg.length > 0 ? pane.errorMsg : pane.statusMsg
            elide: Text.ElideRight
            color: pane.errorMsg.length > 0 ? Theme.error : Theme.success
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        Item {
            Layout.fillWidth: true
            visible: pane.errorMsg.length === 0 && pane.statusMsg.length === 0
        }

        M3Button {
            variant: "text"
            size: "xs"
            icon: "refresh"
            label: "Refresh"
            enabled: !pane.loading && !pane.busy
            onClicked: {
                pane.refreshAudit();
                PrivacyMonitor.refresh();
            }
        }
    }

    // =========================================================================
    // PRIVACY TAB
    // =========================================================================
    ColumnLayout {
        visible: pane._tab === "privacy"
        Layout.fillWidth: true
        spacing: 16

        SectionLabel {
            title: "LIVE HARDWARE ACCESS"
            detail: PrivacyMonitor.anyActive ? "IN USE" : "IDLE"
            detailColor: PrivacyMonitor.anyActive ? Theme.warning : Theme.success
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: hwCol.implicitHeight + 24
            radius: Theme.appCardRadius
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outline_variant

            ColumnLayout {
                id: hwCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Rectangle { width: 8; height: 8; radius: 4; color: PrivacyMonitor.micActive ? Theme.warning : Theme.outline }
                    M3Icon { icon: "mic"; size: Theme.sf(15); color: Theme.warning }
                    Text {
                        Layout.fillWidth: true
                        text: PrivacyMonitor.micActive ? ("Microphone — " + pane.joinNames(PrivacyMonitor.micApps)) : "Microphone idle"
                        elide: Text.ElideRight
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: PrivacyMonitor.micActive
                    }
                    M3Button {
                        visible: PrivacyMonitor.micActive
                        variant: "tonal"
                        size: "xs"
                        icon: "mic_off"
                        label: "Mute Microphone"
                        onClicked: PrivacyMonitor.muteDefaultMic()
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Rectangle { width: 8; height: 8; radius: 4; color: PrivacyMonitor.cameraActive ? Theme.success : Theme.outline }
                    M3Icon { icon: "videocam"; size: Theme.sf(15); color: Theme.success }
                    Text {
                        Layout.fillWidth: true
                        text: PrivacyMonitor.cameraActive ? ("Camera — " + pane.joinNames(PrivacyMonitor.cameraApps)) : "Camera idle"
                        elide: Text.ElideRight
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: PrivacyMonitor.cameraActive
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Rectangle { width: 8; height: 8; radius: 4; color: PrivacyMonitor.screenActive ? "#c586ff" : Theme.outline }
                    M3Icon { icon: "monitor"; size: Theme.sf(15); color: "#c586ff" }
                    Text {
                        Layout.fillWidth: true
                        text: PrivacyMonitor.screenActive ? ("Screen sharing — " + pane.joinNames(PrivacyMonitor.screenApps)) : "Screen sharing idle"
                        elide: Text.ElideRight
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: PrivacyMonitor.screenActive
                    }
                }
            }
        }

        SectionLabel {
            title: "FLATPAK PERMISSIONS"
            detail: pane.flatpakApps.length + " APPS"
        }

        Repeater {
            model: pane.flatpakApps
            delegate: Rectangle {
                id: appCard
                required property var modelData
                readonly property var entry: modelData || ({})
                readonly property var flags: entry.flags || ({})
                Layout.fillWidth: true
                implicitHeight: appCol.implicitHeight + 24
                radius: Theme.appCardRadius
                color: Theme.surfaceContainer
                border.width: 1
                border.color: Theme.outline_variant

                ColumnLayout {
                    id: appCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        M3Icon { icon: "apps"; size: Theme.sf(15); color: Theme.primary }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                Layout.fillWidth: true
                                text: String(appCard.entry.name || appCard.entry.id || "")
                                elide: Text.ElideRight
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true
                                text: String(appCard.entry.id || "")
                                elide: Text.ElideRight
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                            }
                        }
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 14

                        Repeater {
                            model: ["camera", "pulseaudio", "network", "home", "host"]
                            delegate: Row {
                                required property string modelData
                                spacing: 6
                                ToggleSwitch {
                                    anchors.verticalCenter: parent.verticalCenter
                                    checked: !!appCard.flags[modelData]
                                    interactive: !pane.busy
                                    onToggled: pane.runAction([
                                        "python3", pane._scriptPath, "set-flatpak-perm",
                                        "--app", String(appCard.entry.id || ""),
                                        "--perm", modelData,
                                        "--allow", appCard.flags[modelData] ? "false" : "true"
                                    ], "", pane.permLabel(modelData) + " permission updated for " + String(appCard.entry.name || appCard.entry.id || "app"))
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: pane.permLabel(modelData)
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                            }
                        }
                    }
                }
            }
        }

        Text {
            visible: pane.flatpakApps.length === 0 && !pane.loading
            Layout.fillWidth: true
            text: "No Flatpak applications installed."
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }

        SectionLabel {
            title: "XDG PORTAL PERMISSIONS"
            detail: String(pane.portalPermissions.length)
        }

        Repeater {
            model: pane.portalPermissions
            delegate: Rectangle {
                id: portalCard
                required property var modelData
                readonly property var entry: modelData || ({})
                Layout.fillWidth: true
                implicitHeight: portalRow.implicitHeight + 20
                radius: Theme.appCardRadius
                color: Theme.surfaceContainer
                border.width: 1
                border.color: Theme.outline_variant

                RowLayout {
                    id: portalRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    M3Icon { icon: "shield"; size: Theme.sf(15); color: Theme.primary }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: String(entry.app || entry.id || "Portal permission")
                            elide: Text.ElideRight
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                        }
                        Text {
                            Layout.fillWidth: true
                            text: [String(entry.table || ""), String(entry.value || ""), String(entry.id || "")].filter(function (s) { return s.length > 0; }).join(" · ")
                            elide: Text.ElideRight
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                        }
                    }
                    M3Button {
                        variant: "outlined"
                        size: "xs"
                        icon: "close"
                        label: "Revoke"
                        enabled: !pane.busy && String(entry.app || "").length > 0
                        onClicked: pane.runAction([
                            "python3", pane._scriptPath, "revoke-portal-perm",
                            "--table", String(entry.table || ""),
                            "--id", String(entry.id || ""),
                            "--app", String(entry.app || "")
                        ], "", "Portal permission revoked")
                    }
                }
            }
        }

        Text {
            visible: pane.portalPermissions.length === 0 && !pane.loading
            Layout.fillWidth: true
            text: "No XDG portal permissions recorded."
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }
    }

    // =========================================================================
    // SECURITY TAB
    // =========================================================================
    ColumnLayout {
        visible: pane._tab === "security"
        Layout.fillWidth: true
        spacing: 16

        SectionLabel {
            title: "FIREWALL"
            detail: pane.ufwActive ? "UFW ACTIVE" : (pane.nftActive ? "NFTABLES ACTIVE" : "INACTIVE")
            detailColor: (pane.ufwActive || pane.nftActive) ? Theme.success : Theme.warning
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: fwCol.implicitHeight + 24
            radius: Theme.appCardRadius
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outline_variant

            ColumnLayout {
                id: fwCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    M3Icon { icon: "shield"; size: Theme.sf(16); color: Theme.primary }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            text: "ufw: " + (pane.ufwActive ? "active" : "inactive")
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                        }
                        Text {
                            text: "nftables: " + (pane.nftActive ? "active" : "inactive")
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }
                    M3Button {
                        variant: pane.ufwActive ? "outlined" : "filled"
                        size: "sm"
                        icon: "shield"
                        label: pane.ufwActive ? "Disable Firewall" : "Enable Firewall"
                        enabled: !pane.busy
                        onClicked: pane.runAction([
                            "python3", pane._scriptPath, "toggle-firewall",
                            "--enable", pane.ufwActive ? "false" : "true"
                        ], "", pane.ufwActive ? "Firewall disabled" : "Firewall enabled")
                    }
                }

                Text {
                    visible: pane.firewallRules.length > 0
                    Layout.fillWidth: true
                    text: pane.firewallRules.join("\n")
                    color: Theme.on_surface_variant
                    font.family: Theme.monoFontFamily
                    font.pixelSize: Theme.sf(10)
                    wrapMode: Text.WordWrap
                }

                Text {
                    visible: pane.firewallRules.length === 0
                    Layout.fillWidth: true
                    text: String((pane.firewall.ufw && pane.firewall.ufw.status) || "Firewall rules need administrator access to read (ufw status).")
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    wrapMode: Text.WordWrap
                }
            }
        }

        SectionLabel {
            title: "DISK ENCRYPTION"
            detail: pane.encryptedCount + " ENCRYPTED · " + pane.plainPartCount + " PLAIN"
            detailColor: pane.plainPartCount > 0 ? Theme.warning : Theme.success
        }

        Repeater {
            model: pane.encryptionVolumes
            delegate: Rectangle {
                id: volCard
                required property var modelData
                readonly property var entry: modelData || ({})
                readonly property bool isPart: String(entry.type || "") === "part" || String(entry.type || "") === "crypt" || String(entry.type || "") === "lvm"
                visible: isPart
                Layout.fillWidth: true
                implicitHeight: volRow.implicitHeight + 20
                radius: Theme.appCardRadius
                color: Theme.surfaceContainer
                border.width: 1
                border.color: Theme.outline_variant

                RowLayout {
                    id: volRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    M3Icon {
                        icon: entry.encrypted ? "lock" : "hard_drive"
                        size: Theme.sf(15)
                        color: entry.encrypted ? Theme.success : Theme.on_surface_variant
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: "/dev/" + String(entry.name || "")
                            elide: Text.ElideRight
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                        }
                        Text {
                            Layout.fillWidth: true
                            text: [String(entry.fstype || "—"), String(entry.size || ""), String(entry.mountpoint || "")].filter(function (s) { return s.length > 0; }).join(" · ")
                            elide: Text.ElideRight
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                        }
                    }
                    Text {
                        text: entry.encrypted ? "LUKS" : "UNENCRYPTED"
                        color: entry.encrypted ? Theme.success : Theme.warning
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        font.bold: true
                        font.letterSpacing: 0.8
                    }
                }
            }
        }

        Text {
            visible: pane.encryptionVolumes.length === 0 && !pane.loading
            Layout.fillWidth: true
            text: "No block devices reported."
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }

        SectionLabel {
            title: "ACTIVE SESSIONS"
            detail: String(pane.sessionList.length)
        }

        Repeater {
            model: pane.sessionList
            delegate: Rectangle {
                id: sessCard
                required property var modelData
                readonly property var entry: modelData || ({})
                Layout.fillWidth: true
                implicitHeight: sessRow.implicitHeight + 20
                radius: Theme.appCardRadius
                color: Theme.surfaceContainer
                border.width: 1
                border.color: Theme.outline_variant

                RowLayout {
                    id: sessRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    M3Icon { icon: "person"; size: Theme.sf(15); color: Theme.primary }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: String(entry.user || "User") + " · session " + String(entry.session || "")
                            elide: Text.ElideRight
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                        }
                        Text {
                            Layout.fillWidth: true
                            text: [String(entry.class || ""), String(entry.seat || ""), String(entry.tty || ""), entry.uid !== undefined ? ("uid " + entry.uid) : ""].filter(function (s) { return s.length > 0; }).join(" · ")
                            elide: Text.ElideRight
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                        }
                    }
                }
            }
        }

        Text {
            visible: pane.sessionList.length === 0 && !pane.loading
            Layout.fillWidth: true
            text: "No active logind sessions reported."
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }
    }

    // =========================================================================
    // USERS & ACCOUNTS TAB
    // =========================================================================
    ColumnLayout {
        visible: pane._tab === "users"
        Layout.fillWidth: true
        spacing: 16

        SectionLabel { title: "CURRENT USER" }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: userCol.implicitHeight + 24
            radius: Theme.appCardRadius
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outline_variant

            ColumnLayout {
                id: userCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        width: 40
                        height: 40
                        radius: Theme.appControlRadius
                        color: Theme.alpha(Theme.primary, 0.14)
                        border.width: 1
                        border.color: Theme.alpha(Theme.primary, 0.4)
                        M3Icon {
                            anchors.centerIn: parent
                            icon: "person"
                            size: Theme.sf(20)
                            color: Theme.primary
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: String(pane.currentUser.fullname || pane.currentUser.username || "Current user")
                            elide: Text.ElideRight
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLarge
                            font.bold: true
                        }
                        Text {
                            Layout.fillWidth: true
                            text: [String(pane.currentUser.username || ""), pane.currentUser.uid !== undefined ? ("uid " + pane.currentUser.uid) : ""].filter(function (s) { return s.length > 0; }).join(" · ")
                            elide: Text.ElideRight
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                        }
                        Text {
                            Layout.fillWidth: true
                            text: "Groups: " + ((Array.isArray(pane.currentUser.groups) && pane.currentUser.groups.length > 0) ? pane.currentUser.groups.join(", ") : "—")
                            elide: Text.ElideRight
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }
                        Text {
                            Layout.fillWidth: true
                            text: [String(pane.currentUser.home || ""), String(pane.currentUser.shell || "")].filter(function (s) { return s.length > 0; }).join(" · ")
                            elide: Text.ElideRight
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: Theme.alpha(Theme.outline_variant, 0.65) }

                Text {
                    text: "Display name"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    font.bold: true
                    font.letterSpacing: 0.7
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    M3TextField {
                        Layout.fillWidth: true
                        fieldHeight: 34
                        placeholder: "Full name…"
                        text: pane.editFullname
                        onEdited: (v) => pane.editFullname = v
                        onAccepted: pane.saveDisplayName()
                    }
                    M3Button {
                        variant: "tonal"
                        size: "sm"
                        icon: "check"
                        label: "Save Name"
                        enabled: !pane.busy && pane.editFullname.trim().length > 0 && pane.editFullname.trim() !== String(pane.currentUser.fullname || "")
                        onClicked: pane.saveDisplayName()
                    }
                }

                M3Button {
                    Layout.alignment: Qt.AlignLeft
                    variant: "outlined"
                    size: "sm"
                    icon: "key"
                    label: "Change Password"
                    enabled: !pane.busy && String(pane.currentUser.username || "").length > 0
                    onClicked: {
                        pane.pwNew = "";
                        pane.pwConfirm = "";
                        pane.showChangePassword = true;
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            SectionLabel {
                title: "LOCAL USERS"
                detail: String(pane.userList.length)
            }

            Item { Layout.fillWidth: true }

            M3Button {
                variant: "filled"
                size: "xs"
                icon: "add"
                label: "Add User"
                enabled: !pane.busy
                onClicked: {
                    pane.addUsername = "";
                    pane.addFullname = "";
                    pane.addPassword = "";
                    pane.addConfirm = "";
                    pane.addAdmin = false;
                    pane.showAddUser = true;
                }
            }
        }

        Repeater {
            model: pane.userList
            delegate: Rectangle {
                id: acctCard
                required property var modelData
                readonly property var entry: modelData || ({})
                readonly property bool isCurrent: String(entry.username || "") === String(pane.currentUser.username || "")
                Layout.fillWidth: true
                implicitHeight: acctRow.implicitHeight + 20
                radius: Theme.appCardRadius
                color: Theme.surfaceContainer
                border.width: 1
                border.color: isCurrent ? Theme.primary : Theme.outline_variant

                RowLayout {
                    id: acctRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    M3Icon { icon: "person"; size: Theme.sf(15); color: isCurrent ? Theme.primary : Theme.on_surface_variant }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: String(entry.fullname || entry.username || "")
                            elide: Text.ElideRight
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                        }
                        Text {
                            Layout.fillWidth: true
                            text: [String(entry.username || ""), entry.uid !== undefined ? ("uid " + entry.uid) : "", (Array.isArray(entry.groups) && entry.groups.length > 0) ? entry.groups.join(", ") : ""].filter(function (s) { return s.length > 0; }).join(" · ")
                            elide: Text.ElideRight
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                        }
                        Text {
                            Layout.fillWidth: true
                            text: [String(entry.home || ""), String(entry.shell || "")].filter(function (s) { return s.length > 0; }).join(" · ")
                            elide: Text.ElideRight
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                        }
                    }

                    Text {
                        visible: acctCard.isCurrent
                        text: "CURRENT"
                        color: Theme.primary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        font.bold: true
                        font.letterSpacing: 0.8
                    }
                }
            }
        }

        Text {
            visible: pane.userList.length === 0 && !pane.loading
            Layout.fillWidth: true
            text: "No local user accounts found."
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }
    }

    // ---- Change password dialog (password travels via stdin only) ----
    M3Dialog {
        open: pane.showChangePassword
        icon: "key"
        title: "Change Password"
        supportingText: "For user " + String(pane.currentUser.username || "") + ". The new password is sent securely and never appears in process arguments."
        confirmLabel: "Change Password"
        cancelLabel: "Cancel"
        confirmEnabled: pane.pwNew.length > 0 && pane.pwNew === pane.pwConfirm
        onAccepted: pane.submitChangePassword()
        onRejected: pane.showChangePassword = false

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 12

            M3TextField {
                Layout.fillWidth: true
                fieldHeight: 36
                passwordMode: true
                placeholder: "New password…"
                text: pane.pwNew
                onEdited: (v) => pane.pwNew = v
            }
            M3TextField {
                Layout.fillWidth: true
                fieldHeight: 36
                passwordMode: true
                placeholder: "Confirm new password…"
                error: pane.pwConfirm.length > 0 && pane.pwNew !== pane.pwConfirm
                text: pane.pwConfirm
                onEdited: (v) => pane.pwConfirm = v
                onAccepted: if (pane.pwNew.length > 0 && pane.pwNew === pane.pwConfirm) pane.submitChangePassword()
            }
        }
    }

    // ---- Add user dialog (password travels via stdin only) ----
    M3Dialog {
        open: pane.showAddUser
        icon: "person"
        title: "Add User"
        supportingText: "Creates a new local account. Administrator accounts join the wheel group."
        confirmLabel: "Create User"
        cancelLabel: "Cancel"
        confirmEnabled: /^[a-z_][a-z0-9_-]*$/.test(pane.addUsername.trim()) && pane.addPassword.length > 0 && pane.addPassword === pane.addConfirm
        onAccepted: pane.submitCreateUser()
        onRejected: pane.showAddUser = false

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 12

            M3TextField {
                Layout.fillWidth: true
                fieldHeight: 36
                placeholder: "Username (e.g. alex)…"
                text: pane.addUsername
                onEdited: (v) => pane.addUsername = v
            }
            M3TextField {
                Layout.fillWidth: true
                fieldHeight: 36
                placeholder: "Full name…"
                text: pane.addFullname
                onEdited: (v) => pane.addFullname = v
            }
            M3TextField {
                Layout.fillWidth: true
                fieldHeight: 36
                passwordMode: true
                placeholder: "Password…"
                text: pane.addPassword
                onEdited: (v) => pane.addPassword = v
            }
            M3TextField {
                Layout.fillWidth: true
                fieldHeight: 36
                passwordMode: true
                placeholder: "Confirm password…"
                error: pane.addConfirm.length > 0 && pane.addPassword !== pane.addConfirm
                text: pane.addConfirm
                onEdited: (v) => pane.addConfirm = v
                onAccepted: if (pane.addPassword.length > 0 && pane.addPassword === pane.addConfirm) pane.submitCreateUser()
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                ToggleSwitch {
                    checked: pane.addAdmin
                    onToggled: pane.addAdmin = !pane.addAdmin
                }
                Text {
                    text: "Administrator (wheel)"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }
    }
}
