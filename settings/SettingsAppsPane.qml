import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."
import "../popups"

// Apps, Startup & User Services preferences pane (#17):
// - subTab === "installed": Flatpak / Pacman / AppImage browser with search,
//   source filter chips, and inline two-step Uninstall confirmation.
// - subTab === "startup": ~/.config/autostart/*.desktop and enabled systemd --user
//   toggles plus read-only Hyprland autostart.lua summary.
// - subTab === "services": Live systemd --user services with RAM usage and
//   Start / Stop / Restart controls.
ColumnLayout {
    id: root

    property string subTab: "installed" // "installed" | "startup" | "services"
    property string highlightedItemId: ""

    readonly property string helperScript: Quickshell.env("HOME") + "/.config/quickshell/scripts/apps-info.py"

    // Installed Apps state
    property bool appsLoaded: false
    property bool appsLoading: false
    property var allApps: []
    property var appCounts: ({ all: 0, flatpak: 0, pacman: 0, appimage: 0 })
    property var appWarnings: []
    property string appSearch: ""
    property string appSourceFilter: "all" // "all" | "flatpak" | "pacman" | "appimage"
    property int appsVisibleLimit: 80
    property string pendingUninstallKey: ""
    property string busyUninstallKey: ""

    // Startup state
    property bool startupLoaded: false
    property bool startupLoading: false
    property var desktopStartup: []
    property var systemdStartup: []
    property var hyprAutostart: ({ exists: false, path: "~/.config/hypr/conf/autostart.lua", entries: [] })
    property var startupWarnings: []
    property string busyStartupKey: ""

    // Services state
    property bool servicesLoaded: false
    property bool servicesLoading: false
    property var allServices: []
    property var serviceWarnings: []
    property string serviceSearch: ""
    property string busyServiceUnit: ""

    readonly property var filteredApps: {
        const q = root.appSearch.trim().toLowerCase();
        const src = root.appSourceFilter;
        const out = [];
        for (let i = 0; i < root.allApps.length; i++) {
            const a = root.allApps[i];
            if (src !== "all" && String(a.source || "") !== src) continue;
            if (q.length > 0) {
                const hay = (String(a.name || "") + " " + String(a.id || "") + " " + String(a.description || "")).toLowerCase();
                if (hay.indexOf(q) < 0) continue;
            }
            out.push(a);
        }
        return out;
    }

    readonly property var visibleApps: filteredApps.slice(0, root.appsVisibleLimit)

    readonly property var filteredServices: {
        const q = root.serviceSearch.trim().toLowerCase();
        if (q.length === 0) return root.allServices;
        const out = [];
        for (let i = 0; i < root.allServices.length; i++) {
            const s = root.allServices[i];
            const hay = (String(s.unit || "") + " " + String(s.description || "") + " " + String(s.activeState || "")).toLowerCase();
            if (hay.indexOf(q) >= 0) out.push(s);
        }
        return out;
    }

    spacing: 16

    function appKey(app) {
        return String((app && app.source) || "") + ":" + String((app && app.id) || "");
    }

    function ensureTabLoaded() {
        if (root.subTab === "installed" && !root.appsLoaded) root.refreshApps();
        else if (root.subTab === "startup" && !root.startupLoaded) root.refreshStartup();
        else if (root.subTab === "services" && !root.servicesLoaded) root.refreshServices();
    }

    function refreshApps() {
        if (listAppsProc.running) return;
        root.appsLoading = true;
        listAppsProc.running = true;
    }

    function uninstallApp(source, ident) {
        if (uninstallProc.running) return;
        root.pendingUninstallKey = "";
        root.busyUninstallKey = String(source) + ":" + String(ident);
        uninstallProc.command = [
            "python3", root.helperScript,
            "uninstall-app", "--source", String(source), "--id", String(ident)
        ];
        uninstallProc.running = true;
    }

    function refreshStartup() {
        if (listStartupProc.running) return;
        root.startupLoading = true;
        listStartupProc.running = true;
    }

    function toggleStartup(source, ident, nextEnabled) {
        if (toggleStartupProc.running) return;
        root.busyStartupKey = String(source) + ":" + String(ident);
        toggleStartupProc.command = [
            "python3", root.helperScript,
            "toggle-startup",
            "--source", String(source),
            "--id", String(ident),
            "--enabled", nextEnabled ? "true" : "false"
        ];
        toggleStartupProc.running = true;
    }

    function refreshServices() {
        if (listServicesProc.running) return;
        root.servicesLoading = true;
        listServicesProc.running = true;
    }

    function controlService(unit, action) {
        if (controlServiceProc.running) return;
        root.busyServiceUnit = String(unit);
        controlServiceProc.command = [
            "python3", root.helperScript,
            "control-service", "--unit", String(unit), "--action", String(action)
        ];
        controlServiceProc.running = true;
    }

    function sourceBadgeLabel(src) {
        switch (String(src || "")) {
        case "flatpak": return "FLATPAK";
        case "pacman": return "PACMAN";
        case "appimage": return "APPIMAGE";
        default: return String(src || "").toUpperCase();
        }
    }

    function serviceStateColor(state) {
        const s = String(state || "").toLowerCase();
        if (s === "active") return Theme.success;
        if (s === "failed") return Theme.error;
        if (s === "activating" || s === "reloading") return Theme.warning;
        return Theme.on_surface_variant;
    }

    onSubTabChanged: root.ensureTabLoaded()
    Component.onCompleted: root.ensureTabLoaded()

    component SectionHeader: Text {
        property string labelText: ""
        Layout.leftMargin: 4
        text: labelText
        color: Theme.primary
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        font.bold: true
        font.letterSpacing: 0.6
    }

    Process {
        id: listAppsProc
        command: ["python3", root.helperScript, "list-apps"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.appsLoading = false;
                root.appsLoaded = true;
                try {
                    const data = JSON.parse(String(text || ""));
                    if (data && data.ok) {
                        root.allApps = Array.isArray(data.apps) ? data.apps : [];
                        root.appCounts = data.counts || ({ all: root.allApps.length, flatpak: 0, pacman: 0, appimage: 0 });
                        root.appWarnings = Array.isArray(data.warnings) ? data.warnings : [];
                    } else {
                        root.appWarnings = [String((data && data.error) || "Failed to list apps")];
                    }
                } catch (e) {
                    root.appWarnings = ["Failed to parse installed apps response"];
                }
            }
        }
    }

    Process {
        id: uninstallProc
        command: ["python3", root.helperScript, "list-apps"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.busyUninstallKey = "";
                try {
                    const data = JSON.parse(String(text || ""));
                    if (data && data.ok) {
                        Notify.status(String(data.message || "Application removed"));
                    } else {
                        Notify.status(String((data && (data.error || data.message)) || "Uninstall failed"));
                    }
                } catch (e) {
                    Notify.status("Uninstall failed");
                }
                root.refreshApps();
            }
        }
    }

    Process {
        id: listStartupProc
        command: ["python3", root.helperScript, "list-startup"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.startupLoading = false;
                root.startupLoaded = true;
                try {
                    const data = JSON.parse(String(text || ""));
                    if (data && data.ok) {
                        root.desktopStartup = Array.isArray(data.desktop) ? data.desktop : [];
                        root.systemdStartup = Array.isArray(data.systemd) ? data.systemd : [];
                        root.hyprAutostart = data.hypr || ({ exists: false, path: "~/.config/hypr/conf/autostart.lua", entries: [] });
                        root.startupWarnings = Array.isArray(data.warnings) ? data.warnings : [];
                    } else {
                        root.startupWarnings = [String((data && data.error) || "Failed to list startup items")];
                    }
                } catch (e) {
                    root.startupWarnings = ["Failed to parse startup entries"];
                }
            }
        }
    }

    Process {
        id: toggleStartupProc
        command: ["python3", root.helperScript, "list-startup"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.busyStartupKey = "";
                try {
                    const data = JSON.parse(String(text || ""));
                    if (data && data.ok) {
                        Notify.status(String(data.message || "Startup entry updated"));
                    } else {
                        Notify.status(String((data && (data.error || data.message)) || "Could not update startup entry"));
                    }
                } catch (e) {
                    Notify.status("Could not update startup entry");
                }
                root.refreshStartup();
            }
        }
    }

    Process {
        id: listServicesProc
        command: ["python3", root.helperScript, "list-services"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.servicesLoading = false;
                root.servicesLoaded = true;
                try {
                    const data = JSON.parse(String(text || ""));
                    if (data && data.ok) {
                        root.allServices = Array.isArray(data.services) ? data.services : [];
                        root.serviceWarnings = Array.isArray(data.warnings) ? data.warnings : [];
                    } else {
                        root.serviceWarnings = [String((data && data.error) || "Failed to list user services")];
                    }
                } catch (e) {
                    root.serviceWarnings = ["Failed to parse user services"];
                }
            }
        }
    }

    Process {
        id: controlServiceProc
        command: ["python3", root.helperScript, "list-services"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.busyServiceUnit = "";
                try {
                    const data = JSON.parse(String(text || ""));
                    if (data && data.ok) {
                        Notify.status(String(data.message || "Service updated"));
                    } else {
                        Notify.status(String((data && (data.error || data.message)) || "Service command failed"));
                    }
                } catch (e) {
                    Notify.status("Service command failed");
                }
                root.refreshServices();
            }
        }
    }

    // =========================================================================
    // TAB 1: INSTALLED APPLICATIONS
    // =========================================================================
    ColumnLayout {
        visible: root.subTab === "installed"
        Layout.fillWidth: true
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            SectionHeader {
                Layout.fillWidth: true
                labelText: "INSTALLED APPLICATIONS (" + root.filteredApps.length + ")"
            }

            M3Button {
                variant: "outlined"
                size: "xs"
                icon: "refresh"
                label: root.appsLoading ? "Loading…" : "Refresh"
                enabled: !root.appsLoading
                onClicked: root.refreshApps()
            }
        }

        M3Card {
            objectName: "setting-item:apps_installed"
            variant: "outlined"
            padding: 14
            spacing: 10

            M3TextField {
                placeholder: "Search installed apps, packages, or descriptions…"
                leadingIcon: "search"
                text: root.appSearch
                onEdited: (v) => {
                    root.appSearch = v;
                    root.appsVisibleLimit = 80;
                }

                M3IconButton {
                    visible: root.appSearch.length > 0
                    icon: "close"
                    buttonSize: 24
                    iconSize: Theme.sf(13)
                    accessibleName: "Clear search"
                    onClicked: {
                        root.appSearch = "";
                        root.appsVisibleLimit = 80;
                    }
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 6

                M3Chip {
                    variant: "filter"
                    label: "All (" + Number(root.appCounts.all || 0) + ")"
                    selected: root.appSourceFilter === "all"
                    onClicked: { root.appSourceFilter = "all"; root.appsVisibleLimit = 80; }
                }
                M3Chip {
                    variant: "filter"
                    label: "Flatpak (" + Number(root.appCounts.flatpak || 0) + ")"
                    selected: root.appSourceFilter === "flatpak"
                    onClicked: { root.appSourceFilter = "flatpak"; root.appsVisibleLimit = 80; }
                }
                M3Chip {
                    variant: "filter"
                    label: "Pacman (" + Number(root.appCounts.pacman || 0) + ")"
                    selected: root.appSourceFilter === "pacman"
                    onClicked: { root.appSourceFilter = "pacman"; root.appsVisibleLimit = 80; }
                }
                M3Chip {
                    variant: "filter"
                    label: "AppImage (" + Number(root.appCounts.appimage || 0) + ")"
                    selected: root.appSourceFilter === "appimage"
                    onClicked: { root.appSourceFilter = "appimage"; root.appsVisibleLimit = 80; }
                }
            }

            M3ProgressBar {
                visible: root.appsLoading
                Layout.fillWidth: true
                indeterminate: true
                trackHeight: 4
            }

            Text {
                visible: root.appWarnings.length > 0
                Layout.fillWidth: true
                text: root.appWarnings.join(" · ")
                color: Theme.warning
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                wrapMode: Text.WordWrap
            }

            Repeater {
                model: root.visibleApps

                delegate: ColumnLayout {
                    required property var modelData
                    required property int index
                    readonly property string itemKey: root.appKey(modelData)
                    readonly property bool isArmed: root.pendingUninstallKey === itemKey
                    readonly property bool isBusy: root.busyUninstallKey === itemKey

                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        visible: index > 0
                        Layout.fillWidth: true
                        height: 1
                        color: Theme.outline_variant
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: String(modelData.name || modelData.id || "")
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    Layout.preferredHeight: 18
                                    Layout.preferredWidth: srcLbl.implicitWidth + 10
                                    radius: 0
                                    color: Theme.surfaceContainerHigh
                                    border.width: 1
                                    border.color: Theme.outline_variant

                                    Text {
                                        id: srcLbl
                                        anchors.centerIn: parent
                                        text: root.sourceBadgeLabel(modelData.source)
                                        color: Theme.primary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(9)
                                        font.bold: true
                                    }
                                }

                                Text {
                                    visible: String(modelData.version || "").length > 0
                                    text: String(modelData.version || "")
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                    elide: Text.ElideRight
                                }
                            }

                            Text {
                                visible: String(modelData.description || "").length > 0
                                Layout.fillWidth: true
                                text: String(modelData.description || "")
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            text: String(modelData.size || "")
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.weight: Font.Medium
                        }

                        M3Button {
                            visible: !isArmed
                            variant: "outlined"
                            size: "xs"
                            icon: "delete"
                            label: isBusy ? "Removing…" : "Uninstall"
                            enabled: root.busyUninstallKey.length === 0
                            onClicked: root.pendingUninstallKey = itemKey
                        }

                        M3Button {
                            visible: isArmed
                            variant: "danger"
                            size: "xs"
                            icon: "check"
                            label: "Confirm"
                            enabled: root.busyUninstallKey.length === 0
                            onClicked: root.uninstallApp(modelData.source, modelData.id)
                        }

                        M3Button {
                            visible: isArmed
                            variant: "outlined"
                            size: "xs"
                            label: "Cancel"
                            onClicked: root.pendingUninstallKey = ""
                        }
                    }
                }
            }

            M3Button {
                visible: root.filteredApps.length > root.visibleApps.length
                Layout.alignment: Qt.AlignHCenter
                variant: "tonal"
                size: "xs"
                label: "Show more (" + (root.filteredApps.length - root.visibleApps.length) + " remaining)"
                onClicked: root.appsVisibleLimit += 80
            }

            Text {
                visible: !root.appsLoading && root.filteredApps.length === 0
                Layout.fillWidth: true
                text: root.appSearch.trim().length > 0
                    ? "No applications match \"" + root.appSearch.trim() + "\"."
                    : "No applications found for this source."
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }
    }

    // =========================================================================
    // TAB 2: STARTUP APPLICATIONS
    // =========================================================================
    ColumnLayout {
        visible: root.subTab === "startup"
        Layout.fillWidth: true
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            SectionHeader {
                Layout.fillWidth: true
                labelText: "AUTOSTART ENTRIES (~/.config/autostart)"
            }

            M3Button {
                variant: "outlined"
                size: "xs"
                icon: "refresh"
                label: root.startupLoading ? "Loading…" : "Refresh"
                enabled: !root.startupLoading
                onClicked: root.refreshStartup()
            }
        }

        M3Card {
            objectName: "setting-item:apps_startup_desktop"
            variant: "outlined"
            padding: 16
            spacing: 10

            M3ProgressBar {
                visible: root.startupLoading
                Layout.fillWidth: true
                indeterminate: true
                trackHeight: 4
            }

            Text {
                visible: root.startupWarnings.length > 0
                Layout.fillWidth: true
                text: root.startupWarnings.join(" · ")
                color: Theme.warning
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                wrapMode: Text.WordWrap
            }

            Repeater {
                model: root.desktopStartup

                delegate: ColumnLayout {
                    required property var modelData
                    required property int index
                    readonly property string sKey: "desktop:" + String(modelData.id || "")

                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        visible: index > 0
                        Layout.fillWidth: true
                        height: 1
                        color: Theme.outline_variant
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        M3Icon {
                            icon: "bolt"
                            size: Theme.sf(15)
                            color: modelData.enabled ? Theme.primary : Theme.on_surface_variant
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: String(modelData.name || modelData.id || "")
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: String(modelData.exec || modelData.id || "")
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                elide: Text.ElideMiddle
                            }
                        }

                        ToggleSwitch {
                            checked: !!modelData.enabled
                            interactive: root.busyStartupKey.length === 0
                            onToggled: root.toggleStartup("desktop", modelData.id, !modelData.enabled)
                        }
                    }
                }
            }

            Text {
                visible: !root.startupLoading && root.desktopStartup.length === 0
                Layout.fillWidth: true
                text: "No ~/.config/autostart/*.desktop entries found."
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        SectionHeader { labelText: "ENABLED SYSTEMD USER UNITS" }

        M3Card {
            objectName: "setting-item:apps_startup_systemd"
            variant: "outlined"
            padding: 16
            spacing: 10

            Repeater {
                model: root.systemdStartup

                delegate: ColumnLayout {
                    required property var modelData
                    required property int index

                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        visible: index > 0
                        Layout.fillWidth: true
                        height: 1
                        color: Theme.outline_variant
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        M3Icon {
                            icon: "layers"
                            size: Theme.sf(15)
                            color: Theme.primary
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: String(modelData.id || modelData.name || "")
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }

                            Text {
                                text: "State: " + String(modelData.state || "enabled")
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                            }
                        }

                        ToggleSwitch {
                            checked: !!modelData.enabled
                            interactive: root.busyStartupKey.length === 0
                            onToggled: root.toggleStartup("systemd", modelData.id, !modelData.enabled)
                        }
                    }
                }
            }

            Text {
                visible: !root.startupLoading && root.systemdStartup.length === 0
                Layout.fillWidth: true
                text: "No enabled systemd --user services found."
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        SectionHeader { labelText: "HYPRLAND AUTOSTART (READ-ONLY)" }

        M3Card {
            objectName: "setting-item:apps_startup_hypr"
            variant: "outlined"
            padding: 16
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                M3Icon {
                    icon: "terminal"
                    size: Theme.sf(15)
                    color: Theme.on_surface_variant
                }

                Text {
                    Layout.fillWidth: true
                    text: String((root.hyprAutostart && root.hyprAutostart.path) || "~/.config/hypr/conf/autostart.lua")
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    elide: Text.ElideMiddle
                }
            }

            Repeater {
                model: (root.hyprAutostart && Array.isArray(root.hyprAutostart.entries)) ? root.hyprAutostart.entries : []

                delegate: Text {
                    required property var modelData
                    Layout.fillWidth: true
                    text: "• " + String(modelData || "")
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    elide: Text.ElideRight
                }
            }

            Text {
                visible: !(root.hyprAutostart && Array.isArray(root.hyprAutostart.entries) && root.hyprAutostart.entries.length > 0)
                Layout.fillWidth: true
                text: (root.hyprAutostart && root.hyprAutostart.exists)
                    ? "No autostart commands parsed from autostart.lua."
                    : "autostart.lua not found."
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }
    }

    // =========================================================================
    // TAB 3: BACKGROUND USER SERVICES
    // =========================================================================
    ColumnLayout {
        visible: root.subTab === "services"
        Layout.fillWidth: true
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            SectionHeader {
                Layout.fillWidth: true
                labelText: "USER BACKGROUND SERVICES (" + root.filteredServices.length + ")"
            }

            M3Button {
                variant: "outlined"
                size: "xs"
                icon: "refresh"
                label: root.servicesLoading ? "Loading…" : "Refresh"
                enabled: !root.servicesLoading
                onClicked: root.refreshServices()
            }
        }

        M3Card {
            objectName: "setting-item:apps_services"
            variant: "outlined"
            padding: 14
            spacing: 10

            M3TextField {
                placeholder: "Filter systemd --user services…"
                leadingIcon: "search"
                text: root.serviceSearch
                onEdited: (v) => root.serviceSearch = v

                M3IconButton {
                    visible: root.serviceSearch.length > 0
                    icon: "close"
                    buttonSize: 24
                    iconSize: Theme.sf(13)
                    accessibleName: "Clear service filter"
                    onClicked: root.serviceSearch = ""
                }
            }

            M3ProgressBar {
                visible: root.servicesLoading
                Layout.fillWidth: true
                indeterminate: true
                trackHeight: 4
            }

            Text {
                visible: root.serviceWarnings.length > 0
                Layout.fillWidth: true
                text: root.serviceWarnings.join(" · ")
                color: Theme.warning
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                wrapMode: Text.WordWrap
            }

            Repeater {
                model: root.filteredServices

                delegate: ColumnLayout {
                    required property var modelData
                    required property int index
                    readonly property bool isActive: String(modelData.activeState || "") === "active"
                    readonly property bool isBusy: root.busyServiceUnit === modelData.unit

                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        visible: index > 0
                        Layout.fillWidth: true
                        height: 1
                        color: Theme.outline_variant
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 8
                            Layout.preferredHeight: 8
                            radius: 0
                            color: root.serviceStateColor(modelData.activeState)
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: String(modelData.unit || "")
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: String(modelData.activeState || "unknown")
                                        + (String(modelData.subState || "").length > 0 ? (" (" + String(modelData.subState) + ")") : "")
                                    color: root.serviceStateColor(modelData.activeState)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                }
                            }

                            Text {
                                visible: String(modelData.description || "").length > 0
                                Layout.fillWidth: true
                                text: String(modelData.description || "")
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                elide: Text.ElideRight
                            }
                        }

                        RowLayout {
                            spacing: 4

                            M3Icon {
                                icon: "memory"
                                size: Theme.sf(12)
                                color: Theme.on_surface_variant
                            }

                            Text {
                                text: String(modelData.memoryText || "—")
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                            }
                        }

                        M3Button {
                            visible: !isActive
                            variant: "tonal"
                            size: "xs"
                            icon: "play_arrow"
                            label: isBusy ? "…" : "Start"
                            enabled: root.busyServiceUnit.length === 0
                            onClicked: root.controlService(modelData.unit, "start")
                        }

                        M3Button {
                            visible: isActive
                            variant: "outlined"
                            size: "xs"
                            icon: "pause"
                            label: isBusy ? "…" : "Stop"
                            enabled: root.busyServiceUnit.length === 0
                            onClicked: root.controlService(modelData.unit, "stop")
                        }

                        M3Button {
                            variant: "outlined"
                            size: "xs"
                            icon: "restart_alt"
                            label: "Restart"
                            enabled: root.busyServiceUnit.length === 0
                            onClicked: root.controlService(modelData.unit, "restart")
                        }
                    }
                }
            }

            Text {
                visible: !root.servicesLoading && root.filteredServices.length === 0
                Layout.fillWidth: true
                text: "No matching user services."
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }
    }
}
