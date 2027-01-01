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
    readonly property string _scriptPath: Quickshell.shellPath("scripts/security-audit.py")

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
    readonly property var installedApps: Array.isArray(pane.audit.installedApps) ? pane.audit.installedApps : pane.flatpakApps
    property string appPermSearch: ""
    property string appPermFilter: "all" // "all" | "sandboxed" | "unsandboxed"
    property int appPermLimit: 30
    readonly property var filteredPermApps: {
        const q = pane.appPermSearch.trim().toLowerCase();
        const f = pane.appPermFilter;
        const out = [];
        for (let i = 0; i < pane.installedApps.length; i++) {
            const a = pane.installedApps[i];
            if (!a) continue;
            if (f === "sandboxed" && !a.sandboxed) continue;
            if (f === "unsandboxed" && a.sandboxed) continue;
            if (q.length > 0) {
                const hay = (String(a.name || "") + " " + String(a.id || "")).toLowerCase();
                if (hay.indexOf(q) < 0) continue;
            }
            out.push(a);
        }
        return out;
    }
    readonly property var visiblePermApps: filteredPermApps.slice(0, pane.appPermLimit)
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

    readonly property var encryptedAndPlainParts: {
        const out = [];
        for (let i = 0; i < pane.encryptionVolumes.length; i++) {
            const v = pane.encryptionVolumes[i];
            if (!v) continue;
            const t = String(v.type || "");
            if (t === "part" || t === "crypt" || t === "lvm") out.push(v);
        }
        return out;
    }

    readonly property real encryptionRatio: {
        const tot = pane.encryptedAndPlainParts.length;
        return tot > 0 ? Math.max(0, Math.min(1, pane.encryptedCount / tot)) : 0;
    }

    function hydrateAuditCache() {
        const cached = SettingsCache.get("security_audit", null);
        if (cached && typeof cached === "object" && Object.keys(pane.audit || ({})).length === 0) {
            pane.audit = cached;
            if (pane.editFullname.length === 0 && cached.users && cached.users.current && cached.users.current.fullname) {
                pane.editFullname = String(cached.users.current.fullname);
            }
        }
    }

    Component.onCompleted: {
        pane.hydrateAuditCache();
        pane.refreshAudit();
        PrivacyMonitor.acquirePolling();
    }

    Component.onDestruction: {
        PrivacyMonitor.releasePolling();
    }

    Connections {
        target: SettingsCache
        function onLoadedChanged() {
            if (SettingsCache.loaded) pane.hydrateAuditCache();
        }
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
                    SettingsCache.set("security_audit", pane.audit);
                    if (pane.editFullname.length === 0 && pane.currentUser.fullname)
                        pane.editFullname = String(pane.currentUser.fullname);
                } catch (e) {
                    if (Object.keys(pane.audit || ({})).length === 0) {
                        pane.errorMsg = "Could not read security audit summary";
                    }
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

        BaseLoadingIndicator {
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

        BaseButton {
            variant: "text"
            size: "xs"
            icon: "refresh-cw"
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

        BaseSectionLabel {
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
                    Rectangle { width: 8; height: 8; radius: Theme.windowRounding; color: PrivacyMonitor.micActive ? Theme.warning : Theme.outline }
                    BaseIcon { icon: "mic"; size: Theme.sf(15); color: Theme.warning }
                    Text {
                        Layout.fillWidth: true
                        text: PrivacyMonitor.micActive ? ("Microphone — " + pane.joinNames(PrivacyMonitor.micApps)) : "Microphone idle"
                        elide: Text.ElideRight
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: PrivacyMonitor.micActive
                    }
                    BaseButton {
                        visible: PrivacyMonitor.micActive
                        variant: "tonal"
                        size: "xs"
                        icon: "mic-off"
                        label: "Mute Microphone"
                        onClicked: PrivacyMonitor.muteDefaultMic()
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Rectangle { width: 8; height: 8; radius: Theme.windowRounding; color: PrivacyMonitor.cameraActive ? Theme.success : Theme.outline }
                    BaseIcon { icon: "video"; size: Theme.sf(15); color: Theme.success }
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
                    Rectangle { width: 8; height: 8; radius: Theme.windowRounding; color: PrivacyMonitor.screenActive ? "#c586ff" : Theme.outline }
                    BaseIcon { icon: "monitor"; size: Theme.sf(15); color: "#c586ff" }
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

        BaseSectionLabel {
            title: "APPLICATION PERMISSIONS"
            detail: pane.filteredPermApps.length + " APPS"
        }

        // Search & filter bar for all installed apps
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            BaseTextField {
                Layout.fillWidth: true
                placeholder: "Search installed apps…"
                leadingIcon: "search"
                text: pane.appPermSearch
                onEdited: (v) => {
                    pane.appPermSearch = v;
                    pane.appPermLimit = 30;
                }

                BaseIconButton {
                    visible: pane.appPermSearch.length > 0
                    icon: "x"
                    buttonSize: 24
                    iconSize: Theme.sf(13)
                    accessibleName: "Clear app permissions search"
                    onClicked: {
                        pane.appPermSearch = "";
                        pane.appPermLimit = 30;
                    }
                }
            }

            BaseConnectedButtonGroup {
                buttonHeight: 34
                horizontalPadding: 10
                showCheckIcon: false
                currentValue: pane.appPermFilter
                options: [
                    { id: "all",         label: "All" },
                    { id: "sandboxed",   label: "Sandboxed" },
                    { id: "unsandboxed", label: "System" }
                ]
                onSelected: (v) => {
                    pane.appPermFilter = String(v);
                    pane.appPermLimit = 30;
                }
            }
        }

        Repeater {
            model: pane.visiblePermApps
            delegate: Rectangle {
                id: appCard
                required property var modelData
                readonly property var entry: modelData || ({})
                readonly property var flags: entry.flags || ({})
                readonly property bool isSandboxed: !!entry.sandboxed
                readonly property var portalList: Array.isArray(entry.portalPerms) ? entry.portalPerms : []
                readonly property string resolvedIcon: {
                    const ic = String(entry.icon || "");
                    return ic.length > 0 ? (Quickshell.iconPath(ic, true) || "") : "";
                }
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
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            Layout.alignment: Qt.AlignVCenter
                            radius: Theme.controlRadius
                            color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.06 : 0.04)

                            Image {
                                id: appIcnImg
                                visible: status === Image.Ready && appCard.resolvedIcon.length > 0
                                anchors.fill: parent
                                anchors.margins: 3
                                source: appCard.resolvedIcon
                                sourceSize: Qt.size(44, 44)
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                            }

                            BaseIcon {
                                visible: !appIcnImg.visible
                                anchors.centerIn: parent
                                icon: "app-window"
                                size: Theme.sf(15)
                                color: Theme.fg2
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                Layout.fillWidth: true
                                text: String(appCard.entry.name || appCard.entry.id || "")
                                elide: Text.ElideRight
                                color: Theme.fg1
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.DemiBold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: String(appCard.entry.id || "")
                                elide: Text.ElideRight
                                color: Theme.fg3
                                font.family: Theme.monoFontFamily
                                font.pixelSize: Theme.sf(9)
                            }
                        }

                        Rectangle {
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: sbLbl.implicitWidth + 12
                            implicitHeight: 20
                            radius: Theme.controlRadius
                            color: appCard.isSandboxed
                                ? Theme.alpha(Theme.primary, Theme.isDark ? 0.16 : 0.12)
                                : Theme.alpha(Theme.fg1, Theme.isDark ? 0.06 : 0.05)

                            Text {
                                id: sbLbl
                                anchors.centerIn: parent
                                text: appCard.isSandboxed ? "Sandboxed" : "Full user access"
                                color: appCard.isSandboxed ? Theme.primary : Theme.fg3
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                                font.weight: Font.Medium
                            }
                        }
                    }

                    // Editable switches for sandboxed apps; clear read-only indicators for unsandboxed native apps
                    Flow {
                        visible: appCard.isSandboxed
                        Layout.fillWidth: true
                        spacing: 14

                        Repeater {
                            model: ["camera", "pulseaudio", "network", "home", "host"]
                            delegate: Row {
                                required property string modelData
                                spacing: 6
                                BaseSwitch {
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
                                    color: Theme.fg2
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                            }
                        }
                    }

                    // Inline portal permissions if this native app has any stored XDG portal grants
                    Flow {
                        visible: !appCard.isSandboxed && appCard.portalList.length > 0
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: appCard.portalList
                            delegate: Rectangle {
                                id: pChip
                                required property var modelData
                                implicitWidth: pChipRow.implicitWidth + 12
                                implicitHeight: 24
                                radius: Theme.controlRadius
                                color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.07 : 0.05)

                                Row {
                                    id: pChipRow
                                    anchors.centerIn: parent
                                    spacing: 5
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: String(pChip.modelData.table || "") + (pChip.modelData.value ? (": " + pChip.modelData.value) : "")
                                        color: Theme.fg2
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(10)
                                    }
                                    BaseIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        icon: "x"
                                        size: Theme.sf(11)
                                        color: pChipRm.containsMouse ? Theme.error : Theme.fg3
                                        MouseArea {
                                            id: pChipRm
                                            anchors.fill: parent
                                            anchors.margins: -3
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: pane.runAction([
                                                "python3", pane._scriptPath, "revoke-portal-perm",
                                                "--table", String(pChip.modelData.table || ""),
                                                "--id", String(pChip.modelData.id || ""),
                                                "--app", String(pChip.modelData.app || "")
                                            ], "", "Revoked portal permission for " + String(appCard.entry.name || "app"))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        BaseButton {
            visible: pane.filteredPermApps.length > pane.visiblePermApps.length
            Layout.alignment: Qt.AlignHCenter
            variant: "tonal"
            size: "xs"
            label: "Show more (" + (pane.filteredPermApps.length - pane.visiblePermApps.length) + " remaining)"
            onClicked: pane.appPermLimit += 30
        }

        Text {
            visible: pane.filteredPermApps.length === 0 && !pane.loading
            Layout.fillWidth: true
            text: pane.appPermSearch.trim().length > 0
                ? "No applications match \"" + pane.appPermSearch.trim() + "\"."
                : "No applications found."
            color: Theme.fg3
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }

        BaseSectionLabel {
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

                    BaseIcon { icon: "shield"; size: Theme.sf(15); color: Theme.primary }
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
                    BaseButton {
                        variant: "outlined"
                        size: "xs"
                        icon: "x"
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
    // SECURITY TAB (segmented BaseListItem groups, clean firewall & animated bar)
    // =========================================================================
    ColumnLayout {
        visible: pane._tab === "security"
        Layout.fillWidth: true
        spacing: 20

        // ---- FIREWALL ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            BaseSectionLabel {
                title: "Firewall"
                detail: pane.ufwActive ? "UFW active" : (pane.nftActive ? "nftables active" : "Inactive")
                detailColor: (pane.ufwActive || pane.nftActive) ? Theme.success : Theme.warning
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.appListGap

                BaseListItem {
                    position: pane.firewallRules.length > 0 ? "first" : "single"
                    showDivider: pane.firewallRules.length > 0
                    leadingIcon: "shield"
                    headline: pane.ufwActive
                        ? "UFW Firewall Active"
                        : (pane.nftActive ? "nftables Firewall Active" : "Firewall Disabled")
                    supportingText: {
                        const backend = "UFW " + (pane.ufwActive ? "active" : "inactive")
                            + " · nftables " + (pane.nftActive ? "active" : "inactive");
                        if (pane.firewallRules.length > 0) return backend + " · " + pane.firewallRules.length + " rules";
                        if (pane.ufwActive) return backend + " · Rules require administrator approval to inspect";
                        return backend;
                    }

                    BaseButton {
                        variant: pane.ufwActive ? "outlined" : "primary"
                        size: "sm"
                        icon: "shield"
                        label: pane.ufwActive ? "Disable" : "Enable"
                        enabled: !pane.busy
                        onClicked: pane.runAction([
                            "python3", pane._scriptPath, "toggle-firewall",
                            "--enable", pane.ufwActive ? "false" : "true"
                        ], "", pane.ufwActive ? "Firewall disabled" : "Firewall enabled")
                    }
                }

                Rectangle {
                    visible: pane.firewallRules.length > 0
                    Layout.fillWidth: true
                    implicitHeight: fwRulesTxt.implicitHeight + 20
                    radius: Theme.windowRounding
                    color: Theme.surfaceContainer
                    border.width: 1
                    border.color: Theme.outline_variant

                    Text {
                        id: fwRulesTxt
                        anchors.fill: parent
                        anchors.margins: 12
                        text: pane.firewallRules.join("\n")
                        color: Theme.fg2
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.sf(10)
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }

        // ---- DISK ENCRYPTION ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            BaseSectionLabel {
                title: "Disk Encryption"
                detail: pane.encryptedCount + " encrypted · " + pane.plainPartCount + " plain"
                detailColor: pane.encryptedCount > 0 ? Theme.success : Theme.fg3
            }

            // Animated encryption coverage meter
            Rectangle {
                visible: pane.encryptedAndPlainParts.length > 0
                Layout.fillWidth: true
                implicitHeight: 6
                radius: Theme.radiusCircular
                color: Theme.surfaceContainerHigh
                clip: true

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width * pane.encryptionRatio
                    radius: Theme.radiusCircular
                    color: Theme.success
                    Behavior on width {
                        enabled: !Config.reducedMotion
                        NumberAnimation { duration: Theme.motionSlowSpatialDuration; easing.type: Easing.OutCubic }
                    }
                }
            }

            ColumnLayout {
                visible: pane.encryptedAndPlainParts.length > 0
                Layout.fillWidth: true
                spacing: Theme.appListGap

                Repeater {
                    model: pane.encryptedAndPlainParts
                    delegate: BaseListItem {
                        id: volRow
                        required property var modelData
                        required property int index
                        readonly property var entry: modelData || ({})
                        readonly property int totalCount: pane.encryptedAndPlainParts.length

                        position: volRow.totalCount <= 1 ? "single"
                            : (volRow.index === 0 ? "first"
                            : (volRow.index === volRow.totalCount - 1 ? "last" : "middle"))
                        showDivider: volRow.index < volRow.totalCount - 1
                        leadingIcon: volRow.entry.encrypted ? "lock" : "hard-drive"
                        headline: String(volRow.entry.mountpoint || "").length > 0
                            ? (String(volRow.entry.mountpoint) + "  (" + String(volRow.entry.name || "") + ")")
                            : ("/dev/" + String(volRow.entry.name || ""))
                        supportingText: [
                            String(volRow.entry.fstype || "No filesystem"),
                            String(volRow.entry.size || "")
                        ].filter(s => s.length > 0).join(" · ")

                        Rectangle {
                            implicitWidth: encBadgeTxt.implicitWidth + 14
                            Layout.preferredHeight: 22
                            radius: Theme.appControlRadius
                            color: volRow.entry.encrypted
                                ? Theme.alpha(Theme.success, 0.16)
                                : Theme.surfaceContainerHigh

                            Text {
                                id: encBadgeTxt
                                anchors.centerIn: parent
                                text: volRow.entry.encrypted ? "LUKS Encrypted" : "Unencrypted"
                                color: volRow.entry.encrypted ? Theme.success : Theme.fg3
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }
            }

            Text {
                visible: pane.encryptedAndPlainParts.length === 0 && !pane.loading
                Layout.fillWidth: true
                text: "No block partitions reported."
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        // ---- ACTIVE SESSIONS ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            BaseSectionLabel {
                title: "Active Sessions"
                detail: String(pane.sessionList.length)
            }

            ColumnLayout {
                visible: pane.sessionList.length > 0
                Layout.fillWidth: true
                spacing: Theme.appListGap

                Repeater {
                    model: pane.sessionList
                    delegate: BaseListItem {
                        id: sessRow
                        required property var modelData
                        required property int index
                        readonly property var entry: modelData || ({})
                        readonly property int totalCount: pane.sessionList.length

                        position: sessRow.totalCount <= 1 ? "single"
                            : (sessRow.index === 0 ? "first"
                            : (sessRow.index === sessRow.totalCount - 1 ? "last" : "middle"))
                        showDivider: sessRow.index < sessRow.totalCount - 1
                        leadingIcon: "user"
                        headline: String(sessRow.entry.user || "User")
                        supportingText: [
                            String(sessRow.entry.class || ""),
                            String(sessRow.entry.seat || ""),
                            String(sessRow.entry.tty || ""),
                            sessRow.entry.uid !== undefined ? ("uid " + sessRow.entry.uid) : ""
                        ].filter(s => s.length > 0).join(" · ")

                        Text {
                            text: "Session " + String(sessRow.entry.session || "")
                            color: Theme.fg3
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.sf(10)
                        }
                    }
                }
            }

            Text {
                visible: pane.sessionList.length === 0 && !pane.loading
                Layout.fillWidth: true
                text: "No active logind sessions reported."
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }
    }

    // =========================================================================
    // USERS & ACCOUNTS TAB (clean profile header + segmented account controls)
    // =========================================================================
    ColumnLayout {
        visible: pane._tab === "users"
        Layout.fillWidth: true
        spacing: 20

        // ---- PROFILE HEADER ----
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: profCol.implicitHeight + 28
            radius: Theme.appCardRadius
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outline_variant

            ColumnLayout {
                id: profCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 16
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14

                    Rectangle {
                        Layout.preferredWidth: 48
                        Layout.preferredHeight: 48
                        radius: Theme.appPillRadius
                        color: Theme.alpha(Theme.primary, 0.16)
                        border.width: 1
                        border.color: Theme.alpha(Theme.primary, 0.40)

                        Text {
                            anchors.centerIn: parent
                            text: String(pane.currentUser.fullname || pane.currentUser.username || "U").charAt(0).toUpperCase()
                            color: Theme.primary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(18)
                            font.bold: true
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: String(pane.currentUser.fullname || pane.currentUser.username || "Current User")
                            elide: Text.ElideRight
                            color: Theme.fg1
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLarge
                            font.weight: Font.DemiBold
                        }

                        Text {
                            Layout.fillWidth: true
                            text: [
                                String(pane.currentUser.username || ""),
                                pane.currentUser.uid !== undefined ? ("UID " + pane.currentUser.uid) : "",
                                String(pane.currentUser.shell || "")
                            ].filter(s => s.length > 0).join(" · ")
                            elide: Text.ElideRight
                            color: Theme.fg3
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }
                    }

                    BaseButton {
                        variant: "tonal"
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

                // Group pills
                Flow {
                    visible: Array.isArray(pane.currentUser.groups) && pane.currentUser.groups.length > 0
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: Array.isArray(pane.currentUser.groups) ? pane.currentUser.groups : []
                        delegate: Rectangle {
                            required property string modelData
                            implicitWidth: grpTxt.implicitWidth + 14
                            height: 22
                            radius: Theme.appControlRadius
                            color: modelData === "wheel"
                                ? Theme.alpha(Theme.primary, 0.16)
                                : Theme.surfaceContainerHigh

                            Text {
                                id: grpTxt
                                anchors.centerIn: parent
                                text: modelData
                                color: modelData === "wheel" ? Theme.primary : Theme.fg2
                                font.family: Theme.monoFontFamily
                                font.pixelSize: Theme.sf(9)
                                font.weight: modelData === "wheel" ? Font.DemiBold : Font.Normal
                            }
                        }
                    }
                }
            }
        }

        // ---- ACCOUNT SETTINGS ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            BaseSectionLabel { title: "Account Details" }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.appListGap

                BaseListItem {
                    position: "first"
                    showDivider: true
                    leadingIcon: "pencil"
                    headline: "Display Name"
                    supportingText: "Shown on lock screen and login"

                    RowLayout {
                        spacing: 8

                        BaseTextField {
                            Layout.preferredWidth: 210
                            fieldHeight: 32
                            placeholder: "Full name…"
                            text: pane.editFullname
                            onEdited: (v) => pane.editFullname = v
                            onAccepted: pane.saveDisplayName()
                        }

                        BaseButton {
                            variant: "primary"
                            size: "xs"
                            icon: "check"
                            label: "Save"
                            enabled: !pane.busy && pane.editFullname.trim().length > 0 && pane.editFullname.trim() !== String(pane.currentUser.fullname || "")
                            onClicked: pane.saveDisplayName()
                        }
                    }
                }

                BaseListItem {
                    position: "last"
                    leadingIcon: "folder"
                    headline: "Home Directory"
                    supportingText: "Personal files and shell configuration"

                    Text {
                        text: String(pane.currentUser.home || "—")
                        color: Theme.fg2
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.sf(10)
                    }
                }
            }
        }

        // ---- LOCAL ACCOUNTS ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                BaseSectionLabel {
                    title: "Local Accounts"
                    detail: String(pane.userList.length)
                }

                Item { Layout.fillWidth: true }

                BaseButton {
                    variant: "primary"
                    size: "xs"
                    icon: "plus"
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

            ColumnLayout {
                visible: pane.userList.length > 0
                Layout.fillWidth: true
                spacing: Theme.appListGap

                Repeater {
                    model: pane.userList
                    delegate: BaseListItem {
                        id: acctRow
                        required property var modelData
                        required property int index
                        readonly property var entry: modelData || ({})
                        readonly property bool isCurrent: String(entry.username || "") === String(pane.currentUser.username || "")
                        readonly property int totalCount: pane.userList.length

                        position: acctRow.totalCount <= 1 ? "single"
                            : (acctRow.index === 0 ? "first"
                            : (acctRow.index === acctRow.totalCount - 1 ? "last" : "middle"))
                        showDivider: acctRow.index < acctRow.totalCount - 1
                        leadingIcon: "user"
                        headline: String(acctRow.entry.fullname || acctRow.entry.username || "")
                        supportingText: [
                            String(acctRow.entry.username || ""),
                            acctRow.entry.uid !== undefined ? ("UID " + acctRow.entry.uid) : "",
                            String(acctRow.entry.shell || "")
                        ].filter(s => s.length > 0).join(" · ")

                        Rectangle {
                            visible: acctRow.isCurrent
                            implicitWidth: curBadge.implicitWidth + 14
                            Layout.preferredHeight: 22
                            radius: Theme.appControlRadius
                            color: Theme.alpha(Theme.primary, 0.16)

                            Text {
                                id: curBadge
                                anchors.centerIn: parent
                                text: "Current"
                                color: Theme.primary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }
            }

            Text {
                visible: pane.userList.length === 0 && !pane.loading
                Layout.fillWidth: true
                text: "No local user accounts found."
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }
    }

    // ---- Change password dialog (password travels via stdin only) ----
    BaseDialog {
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

            BaseTextField {
                Layout.fillWidth: true
                fieldHeight: 36
                passwordMode: true
                placeholder: "New password…"
                text: pane.pwNew
                onEdited: (v) => pane.pwNew = v
            }
            BaseTextField {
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
    BaseDialog {
        open: pane.showAddUser
        icon: "user"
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

            BaseTextField {
                Layout.fillWidth: true
                fieldHeight: 36
                placeholder: "Username (e.g. alex)…"
                text: pane.addUsername
                onEdited: (v) => pane.addUsername = v
            }
            BaseTextField {
                Layout.fillWidth: true
                fieldHeight: 36
                placeholder: "Full name…"
                text: pane.addFullname
                onEdited: (v) => pane.addFullname = v
            }
            BaseTextField {
                Layout.fillWidth: true
                fieldHeight: 36
                passwordMode: true
                placeholder: "Password…"
                text: pane.addPassword
                onEdited: (v) => pane.addPassword = v
            }
            BaseTextField {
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
                BaseSwitch {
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
