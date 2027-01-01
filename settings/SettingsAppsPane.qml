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

    readonly property string helperScript: Quickshell.shellPath("scripts/apps-info.py")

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

    readonly property real maxServiceMemoryMb: {
        let peak = 1.0;
        for (let i = 0; i < root.allServices.length; i++) {
            const mb = root.parseMemoryMb(root.allServices[i] && root.allServices[i].memoryText);
            if (mb > peak) peak = mb;
        }
        return peak;
    }

    function parseMemoryMb(text) {
        const s = String(text || "").trim();
        const m = s.match(/^([0-9]+(?:\.[0-9]+)?)\s*(KiB|MiB|GiB|KB|MB|GB|B)?$/i);
        if (!m) return 0;
        const n = parseFloat(m[1]);
        if (isNaN(n)) return 0;
        const u = (m[2] || "MiB").toLowerCase();
        if (u === "gib" || u === "gb") return n * 1024;
        if (u === "kib" || u === "kb") return n / 1024;
        if (u === "b") return n / (1024 * 1024);
        return n;
    }

    function formatServiceLabel(unit, desc) {
        const raw = String(unit || "").replace(/\.service$/i, "").trim();
        const friendly = {
            "flatpak-session-helper": "Flatpak Session Helper",
            "dsearch-daemon": "dsearch Indexer",
            "xdg-desktop-portal": "XDG Desktop Portal",
            "xdg-desktop-portal-gtk": "XDG Portal (GTK)",
            "xdg-desktop-portal-hyprland": "XDG Portal (Hyprland)",
            "awww-daemon": "Wallpaper Daemon",
            "opentabletdriver": "OpenTabletDriver",
            "gvfs-daemon": "Virtual Filesystem (GVFS)",
            "dtheme-watch": "Theme Watcher",
            "pipewire-pulse": "PipeWire PulseAudio",
            "wireplumber": "WirePlumber Session Manager",
            "pipewire": "PipeWire Audio",
            "acer-hid-hotkeys": "Acer Hotkeys Listener",
            "quickshell": "Quickshell Desktop",
            "hypridle": "Hypridle Idle Daemon",
            "cliphist": "Clipboard History",
            "gnome-keyring-daemon": "GNOME Keyring"
        };
        if (friendly[raw.toLowerCase()]) return friendly[raw.toLowerCase()];
        const d = String(desc || "").trim();
        if (d.length > 0 && d.length <= 36) return d;
        return raw.split(/[-_@.]+/).filter(Boolean).map(w => w.charAt(0).toUpperCase() + w.slice(1)).join(" ");
    }

    function serviceSubtitle(unit, desc) {
        const raw = String(unit || "").replace(/\.service$/i, "").trim();
        const title = root.formatServiceLabel(unit, desc);
        const norm = (s) => String(s || "").toLowerCase().replace(/[^a-z0-9]/g, "");
        const d = String(desc || "").trim();
        if (d.length > 0 && norm(d) !== norm(title) && norm(d) !== norm(raw)) {
            return d + " · " + raw;
        }
        return raw + ".service";
    }

    function openHyprAutostartInEditor() {
        const target = Config.expandHome((root.hyprAutostart && root.hyprAutostart.path) || "~/.config/hypr/conf/autostart.lua");
        const ed = String(Config.launcherEditorCmd || "").trim();
        const term = String(Config.terminalCmd || "ghostty").trim();
        if (ed.length > 0 && Config.launcherEditorInTerminal) {
            Quickshell.execDetached([term, "-e", ed, target]);
        } else if (ed.length > 0) {
            Quickshell.execDetached([ed, target]);
        } else {
            Quickshell.execDetached(["xdg-open", target]);
        }
        Notify.status("Opening autostart.lua in editor…");
    }

    function hydrateCache() {
        const cApps = SettingsCache.get("apps_installed", null);
        if (cApps && Array.isArray(cApps.apps) && root.allApps.length === 0) {
            root.allApps = cApps.apps;
            root.appCounts = cApps.counts || ({ all: cApps.apps.length, flatpak: 0, pacman: 0, appimage: 0 });
        }
        const cStart = SettingsCache.get("apps_startup", null);
        if (cStart && typeof cStart === "object" && root.desktopStartup.length === 0 && root.systemdStartup.length === 0) {
            if (Array.isArray(cStart.desktop)) root.desktopStartup = cStart.desktop;
            if (Array.isArray(cStart.systemd)) root.systemdStartup = cStart.systemd;
            if (cStart.hypr) root.hyprAutostart = cStart.hypr;
        }
        const cSvc = SettingsCache.get("apps_services", null);
        if (cSvc && Array.isArray(cSvc.services) && root.allServices.length === 0) {
            root.allServices = cSvc.services;
        }
    }

    onSubTabChanged: root.ensureTabLoaded()
    Component.onCompleted: {
        root.hydrateCache();
        root.ensureTabLoaded();
    }

    Connections {
        target: SettingsCache
        function onLoadedChanged() {
            if (SettingsCache.loaded) root.hydrateCache();
        }
    }

    component SectionHeader: Text {
        property string labelText: ""
        Layout.leftMargin: 4
        text: String(labelText || "").toUpperCase()
        color: Theme.on_surface_variant
        font.family: Theme.fontFamily
        font.pixelSize: Theme.sf(10)
        font.bold: true
        font.letterSpacing: 1.0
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
                        SettingsCache.set("apps_installed", { apps: root.allApps, counts: root.appCounts });
                    } else {
                        root.appWarnings = [String((data && data.error) || "Failed to list apps")];
                    }
                } catch (e) {
                    root.appWarnings = ["Failed to parse installed apps response"];
                }
            }
        }
        onExited: root.appsLoading = false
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
        onExited: root.busyUninstallKey = ""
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
                        SettingsCache.set("apps_startup", {
                            desktop: root.desktopStartup,
                            systemd: root.systemdStartup,
                            hypr: root.hyprAutostart
                        });
                    } else {
                        root.startupWarnings = [String((data && data.error) || "Failed to list startup items")];
                    }
                } catch (e) {
                    root.startupWarnings = ["Failed to parse startup entries"];
                }
            }
        }
        onExited: root.startupLoading = false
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
        onExited: root.busyStartupKey = ""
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
                        SettingsCache.set("apps_services", { services: root.allServices });
                    } else {
                        root.serviceWarnings = [String((data && data.error) || "Failed to list user services")];
                    }
                } catch (e) {
                    root.serviceWarnings = ["Failed to parse user services"];
                }
            }
        }
        onExited: root.servicesLoading = false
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
        onExited: root.busyServiceUnit = ""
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

            BaseButton {
                variant: "outlined"
                size: "xs"
                icon: "refresh-cw"
                label: root.appsLoading ? "Loading…" : "Refresh"
                enabled: !root.appsLoading
                onClicked: root.refreshApps()
            }
        }

        BaseCard {
            objectName: "setting-item:apps_installed"
            variant: "outlined"
            padding: 14
            spacing: 10

            BaseTextField {
                placeholder: "Search installed apps, packages, or descriptions…"
                leadingIcon: "search"
                text: root.appSearch
                onEdited: (v) => {
                    root.appSearch = v;
                    root.appsVisibleLimit = 80;
                }

                BaseIconButton {
                    visible: root.appSearch.length > 0
                    icon: "x"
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

                BaseChip {
                    variant: "filter"
                    label: "All (" + Number(root.appCounts.all || 0) + ")"
                    selected: root.appSourceFilter === "all"
                    onClicked: { root.appSourceFilter = "all"; root.appsVisibleLimit = 80; }
                }
                BaseChip {
                    variant: "filter"
                    label: "Flatpak (" + Number(root.appCounts.flatpak || 0) + ")"
                    selected: root.appSourceFilter === "flatpak"
                    onClicked: { root.appSourceFilter = "flatpak"; root.appsVisibleLimit = 80; }
                }
                BaseChip {
                    variant: "filter"
                    label: "Pacman (" + Number(root.appCounts.pacman || 0) + ")"
                    selected: root.appSourceFilter === "pacman"
                    onClicked: { root.appSourceFilter = "pacman"; root.appsVisibleLimit = 80; }
                }
                BaseChip {
                    variant: "filter"
                    label: "AppImage (" + Number(root.appCounts.appimage || 0) + ")"
                    selected: root.appSourceFilter === "appimage"
                    onClicked: { root.appSourceFilter = "appimage"; root.appsVisibleLimit = 80; }
                }
            }

            BaseProgressBar {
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
                                spacing: 8

                                Text {
                                    text: String(modelData.name || modelData.id || "")
                                    color: Theme.fg1
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: String(modelData.version || "").length > 0
                                    text: String(modelData.version || "")
                                    color: Theme.fg3
                                    font.family: Theme.monoFontFamily
                                    font.pixelSize: Theme.sf(10)
                                    elide: Text.ElideRight
                                }
                            }

                            Text {
                                visible: String(modelData.description || "").length > 0
                                Layout.fillWidth: true
                                text: String(modelData.description || "")
                                color: Theme.fg3
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            text: String(modelData.size || "")
                            color: Theme.fg3
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.sf(10)
                        }

                        BaseIconButton {
                            visible: !isArmed && !isBusy
                            variant: "standard"
                            danger: true
                            buttonSize: 28
                            iconSize: Theme.sf(14)
                            icon: "trash-2"
                            enabled: root.busyUninstallKey.length === 0
                            accessibleName: "Uninstall " + String(modelData.name || modelData.id || "")
                            onClicked: root.pendingUninstallKey = itemKey
                        }

                        Text {
                            visible: isBusy
                            text: "Removing…"
                            color: Theme.fg3
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }

                        BaseButton {
                            visible: isArmed
                            variant: "danger"
                            size: "xs"
                            icon: "check"
                            label: "Confirm"
                            enabled: root.busyUninstallKey.length === 0
                            onClicked: root.uninstallApp(modelData.source, modelData.id)
                        }

                        BaseButton {
                            visible: isArmed
                            variant: "subtle"
                            size: "xs"
                            label: "Cancel"
                            onClicked: root.pendingUninstallKey = ""
                        }
                    }
                }
            }

            BaseButton {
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

            BaseButton {
                variant: "outlined"
                size: "xs"
                icon: "refresh-cw"
                label: root.startupLoading ? "Loading…" : "Refresh"
                enabled: !root.startupLoading
                onClicked: root.refreshStartup()
            }
        }

        BaseCard {
            objectName: "setting-item:apps_startup_desktop"
            variant: "outlined"
            padding: 16
            spacing: 10

            BaseProgressBar {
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

                        BaseIcon {
                            icon: "zap"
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

                        BaseSwitch {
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

        BaseCard {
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

                        BaseIcon {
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

                        BaseSwitch {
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

        SectionHeader { labelText: "HYPRLAND AUTOSTART" }

        BaseListItem {
            objectName: "setting-item:apps_startup_hypr"
            position: "single"
            leadingIcon: "terminal"
            headline: "Hyprland Autostart Config"
            supportingText: String((root.hyprAutostart && root.hyprAutostart.path) || "~/.config/hypr/conf/autostart.lua")
            interactive: true
            onClicked: root.openHyprAutostartInEditor()

            BaseButton {
                variant: "tonal"
                size: "xs"
                icon: "pencil"
                label: "Open in Editor"
                onClicked: root.openHyprAutostartInEditor()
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

            BaseButton {
                variant: "outlined"
                size: "xs"
                icon: "refresh-cw"
                label: root.servicesLoading ? "Loading…" : "Refresh"
                enabled: !root.servicesLoading
                onClicked: root.refreshServices()
            }
        }

        BaseCard {
            objectName: "setting-item:apps_services"
            variant: "outlined"
            padding: 14
            spacing: 10

            BaseTextField {
                placeholder: "Filter systemd --user services…"
                leadingIcon: "search"
                text: root.serviceSearch
                onEdited: (v) => root.serviceSearch = v

                BaseIconButton {
                    visible: root.serviceSearch.length > 0
                    icon: "x"
                    buttonSize: 24
                    iconSize: Theme.sf(13)
                    accessibleName: "Clear service filter"
                    onClicked: root.serviceSearch = ""
                }
            }

            BaseProgressBar {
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
                    id: svcRow
                    required property var modelData
                    required property int index
                    readonly property bool isActive: String(modelData.activeState || "") === "active"
                    readonly property bool isBusy: root.busyServiceUnit === modelData.unit
                    readonly property string unitDisplay: root.formatServiceLabel(modelData.unit, modelData.description)
                    readonly property string unitSub: root.serviceSubtitle(modelData.unit, modelData.description)
                    readonly property real memMb: root.parseMemoryMb(modelData.memoryText)
                    readonly property real memRatio: root.maxServiceMemoryMb > 0 ? Math.max(0.03, Math.min(1.0, memMb / root.maxServiceMemoryMb)) : 0
                    readonly property color stateTone: root.serviceStateColor(modelData.activeState)
                    readonly property string stateLabel: String(modelData.subState || modelData.activeState || "unknown")

                    Layout.fillWidth: true
                    spacing: 0

                    Rectangle {
                        visible: index > 0
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.07 : 0.06)
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: svcRowInner.implicitHeight + 14
                        radius: Theme.controlRadius
                        color: svcHover.hovered ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.04 : 0.03) : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                        HoverHandler { id: svcHover }

                        RowLayout {
                            id: svcRowInner
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 6
                            anchors.rightMargin: 4
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 7
                                Layout.preferredHeight: 7
                                Layout.alignment: Qt.AlignVCenter
                                radius: Theme.radiusCircular
                                color: svcRow.stateTone
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 2

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Text {
                                        text: svcRow.unitDisplay
                                        color: Theme.fg1
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Rectangle {
                                        visible: !svcRow.isActive || svcRow.stateLabel !== "running"
                                        Layout.alignment: Qt.AlignVCenter
                                        implicitWidth: stLbl.implicitWidth + 10
                                        implicitHeight: 16
                                        radius: Theme.controlRadius
                                        color: Theme.alpha(svcRow.stateTone, Theme.isDark ? 0.14 : 0.11)

                                        Text {
                                            id: stLbl
                                            anchors.centerIn: parent
                                            text: svcRow.stateLabel
                                            color: svcRow.stateTone
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.sf(9)
                                            font.weight: Font.Medium
                                        }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: svcRow.unitSub
                                    color: Theme.fg3
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                    elide: Text.ElideRight
                                }
                            }

                            // Animated RAM usage bar + crisp readout
                            ColumnLayout {
                                Layout.preferredWidth: 86
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 3

                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignRight
                                    text: String(modelData.memoryText || "—")
                                    color: Theme.fg2
                                    font.family: Theme.monoFontFamily
                                    font.pixelSize: Theme.sf(10)
                                }

                                Rectangle {
                                    visible: svcRow.memMb > 0
                                    Layout.fillWidth: true
                                    implicitHeight: 3
                                    radius: Theme.radiusCircular
                                    color: Theme.surfaceContainerHigh
                                    clip: true

                                    Rectangle {
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        width: Math.max(4, parent.width * svcRow.memRatio)
                                        radius: Theme.radiusCircular
                                        color: svcRow.memMb >= 250 ? Theme.warning : Theme.primary
                                        Behavior on width {
                                            enabled: !Config.reducedMotion
                                            NumberAnimation { duration: Theme.motionDefaultSpatialDuration; easing.type: Easing.OutCubic }
                                        }
                                    }
                                }
                            }

                            // Compact borderless icon-only service controls (Start / Stop + Restart)
                            Row {
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 4

                                BaseIconButton {
                                    visible: !svcRow.isActive
                                    variant: "standard"
                                    buttonSize: 28
                                    iconSize: Theme.sf(13)
                                    icon: "play"
                                    enabled: root.busyServiceUnit.length === 0
                                    accessibleName: "Start " + svcRow.unitDisplay
                                    onClicked: root.controlService(modelData.unit, "start")
                                }

                                BaseIconButton {
                                    visible: svcRow.isActive
                                    variant: "standard"
                                    danger: true
                                    buttonSize: 28
                                    iconSize: Theme.sf(12)
                                    icon: "square"
                                    enabled: root.busyServiceUnit.length === 0
                                    accessibleName: "Stop " + svcRow.unitDisplay
                                    onClicked: root.controlService(modelData.unit, "stop")
                                }

                                BaseIconButton {
                                    variant: "standard"
                                    buttonSize: 28
                                    iconSize: Theme.sf(13)
                                    icon: "rotate-cw"
                                    enabled: root.busyServiceUnit.length === 0
                                    accessibleName: "Restart " + svcRow.unitDisplay
                                    onClicked: root.controlService(modelData.unit, "restart")
                                }
                            }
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
