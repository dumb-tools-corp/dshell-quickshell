import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."
import "../popups"

// Storage & Disk Health preferences pane (#16):
// Mounted filesystems, $HOME category breakdown + safe cleanup with two-step
// confirmation, and S.M.A.R.T. drive health checks (cached via RuntimeState).
ColumnLayout {
    id: root

    property string highlightedItemId: ""

    readonly property string helperScript: Quickshell.shellPath("scripts/storage-info.py")

    property bool loading: false
    property string errorText: ""
    property var mounts: []
    property var categories: []
    property real categoriesTotalBytes: 0
    property var drives: []
    property double lastUpdatedMs: 0
    readonly property bool hasData: root.mounts.length > 0 || root.categories.length > 0 || root.drives.length > 0

    property string pendingCleanupTarget: ""
    property string busyCleanupTarget: ""
    property string busySmartDevice: ""

    spacing: 16

    function _saveCache() {
        RuntimeState.setCache("storage_summary", {
            mounts: root.mounts,
            categories: root.categories,
            categoriesTotalBytes: root.categoriesTotalBytes,
            drives: root.drives
        }, "v1");
    }

    function hydrateFromCache() {
        const cached = RuntimeState.getCache("storage_summary", 7 * 24 * 60 * 60 * 1000, "v1");
        if (!cached || !cached.hit || !cached.data || typeof cached.data !== "object") return;
        const d = cached.data;
        if (Array.isArray(d.mounts)) root.mounts = d.mounts;
        if (Array.isArray(d.categories)) root.categories = d.categories;
        if (d.categoriesTotalBytes !== undefined) root.categoriesTotalBytes = Number(d.categoriesTotalBytes || 0);
        if (Array.isArray(d.drives)) root.drives = d.drives;
        if (cached.updatedAtMs) root.lastUpdatedMs = Number(cached.updatedAtMs) || 0;
    }

    function refreshSummary() {
        if (summaryProc.running) return;
        root.loading = true;
        if (!root.hasData) root.errorText = "";
        summaryProc.running = true;
    }

    function applySummary(data) {
        root.loading = false;
        if (!data || !data.ok) {
            root.errorText = String((data && data.error) || "Could not inspect storage");
            return;
        }
        root.errorText = "";
        root.mounts = Array.isArray(data.mounts) ? data.mounts : [];
        root.categories = Array.isArray(data.categories) ? data.categories : [];
        root.categoriesTotalBytes = Number(data.categoriesTotalBytes || 0);
        const prevDrives = {};
        for (let i = 0; i < root.drives.length; i++) {
            const pd = root.drives[i];
            if (pd && pd.device && pd.smart && pd.smart.available === true) {
                prevDrives[pd.device] = pd.smart;
            }
        }
        const incomingDrives = Array.isArray(data.drives) ? data.drives : [];
        const mergedDrives = [];
        for (let i = 0; i < incomingDrives.length; i++) {
            const nd = incomingDrives[i];
            if (nd && nd.device && (!nd.smart || nd.smart.available !== true) && prevDrives[nd.device]) {
                mergedDrives.push(Object.assign({}, nd, { smart: prevDrives[nd.device] }));
            } else {
                mergedDrives.push(nd);
            }
        }
        root.drives = mergedDrives;
        root.lastUpdatedMs = Date.now();
        root._saveCache();
    }

    function runCleanup(target) {
        if (cleanupProc.running) return;
        root.pendingCleanupTarget = "";
        root.busyCleanupTarget = String(target || "");
        cleanupProc.command = ["python3", root.helperScript, "cleanup", "--target", root.busyCleanupTarget];
        cleanupProc.running = true;
    }

    function runSmartCheck(device) {
        if (smartProc.running) return;
        const dev = String(device || "").trim();
        if (dev.length === 0) return;
        root.busySmartDevice = dev;
        smartProc.command = ["python3", root.helperScript, "smart-check", "--device", dev];
        smartProc.running = true;
    }

    function usageColor(pct) {
        const p = Number(pct || 0);
        if (p >= 90) return Theme.error;
        if (p >= 75) return Theme.warning;
        return Theme.primary;
    }

    function categoryIcon(catId) {
        switch (String(catId || "")) {
        case "documents": return "file-text";
        case "downloads": return "download";
        case "media": return "image";
        case "apps": return "layout-grid";
        case "caches": return "archive";
        case "trash": return "trash-2";
        default: return "folder";
        }
    }

    function driveKindLabel(drive) {
        if (!drive) return "Disk";
        const tran = String(drive.tran || "").toLowerCase();
        if (tran === "nvme") return "NVMe SSD";
        if (drive.rota) return "HDD";
        if (tran.length > 0) return tran.toUpperCase() + " SSD";
        return "SSD";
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
        id: summaryProc
        command: ["python3", root.helperScript, "summary"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.applySummary(JSON.parse(String(text || "")));
                } catch (e) {
                    root.loading = false;
                    root.errorText = "Failed to parse storage summary";
                }
            }
        }
        onExited: root.loading = false
    }

    Process {
        id: cleanupProc
        command: ["python3", root.helperScript, "summary"]
        stdout: StdioCollector {
            onStreamFinished: {
                const target = root.busyCleanupTarget;
                root.busyCleanupTarget = "";
                try {
                    const data = JSON.parse(String(text || ""));
                    if (data && data.ok) {
                        Notify.status(String(data.message || ("Cleaned " + target)));
                    } else {
                        Notify.status(String((data && (data.message || data.error)) || "Cleanup failed"));
                    }
                } catch (e) {
                    Notify.status("Cleanup failed");
                }
                root.refreshSummary();
            }
        }
        onExited: root.busyCleanupTarget = ""
    }

    Process {
        id: smartProc
        command: ["python3", root.helperScript, "summary"]
        stdout: StdioCollector {
            onStreamFinished: {
                const dev = root.busySmartDevice;
                root.busySmartDevice = "";
                try {
                    const data = JSON.parse(String(text || ""));
                    if (data && data.smart) {
                        const updated = [];
                        for (let i = 0; i < root.drives.length; i++) {
                            const d = root.drives[i];
                            if (d.device === dev) {
                                updated.push(Object.assign({}, d, { smart: data.smart }));
                            } else {
                                updated.push(d);
                            }
                        }
                        root.drives = updated;
                        root._saveCache();
                        Notify.status(dev + " S.M.A.R.T.: " + String(data.smart.statusText || "Checked"));
                    } else {
                        Notify.status(String((data && data.error) || "Health check failed"));
                    }
                } catch (e) {
                    Notify.status("Health check failed");
                }
            }
        }
        onExited: {
            if (root.busySmartDevice.length > 0) root.busySmartDevice = "";
        }
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() {
            if (RuntimeState.isLoaded && !root.hasData) root.hydrateFromCache();
        }
    }

    Component.onCompleted: {
        root.hydrateFromCache();
        root.refreshSummary();
    }

    // =========================================================================
    // HEADER / TOOLBAR
    // =========================================================================
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionHeader {
            Layout.fillWidth: true
            labelText: "MOUNTED FILESYSTEMS"
        }

        Text {
            visible: root.hasData
            text: root.loading
                ? "Updating…"
                : (root.lastUpdatedMs > 0 ? ("Updated " + Qt.formatDateTime(new Date(root.lastUpdatedMs), "HH:mm")) : "")
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
        }

        BaseButton {
            variant: "outlined"
            size: "xs"
            icon: "refresh-cw"
            label: root.loading ? (root.hasData ? "Updating…" : "Scanning…") : "Refresh"
            enabled: !root.loading
            onClicked: root.refreshSummary()
        }
    }

    BaseCard {
        visible: root.errorText.length > 0
        variant: "outlined"
        padding: 12
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            BaseIcon {
                icon: "circle-alert"
                size: Theme.sf(16)
                color: Theme.error
            }

            Text {
                Layout.fillWidth: true
                text: root.errorText
                color: Theme.error
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.WordWrap
            }
        }
    }

    // =========================================================================
    // MOUNTED FILESYSTEMS
    // =========================================================================
    BaseCard {
        objectName: "setting-item:storage_mounts"
        variant: "outlined"
        padding: 16
        spacing: 12

        BaseProgressBar {
            visible: root.loading && !root.hasData
            Layout.fillWidth: true
            indeterminate: true
            trackHeight: 4
        }

        Repeater {
            model: root.mounts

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
                        icon: "hard-drive"
                        size: Theme.sf(18)
                        color: root.usageColor(modelData.percent)
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: modelData.mountpoint === "/"
                                    ? "System Root (/)"
                                    : (String(modelData.label || "").length > 0
                                        ? String(modelData.label) + " (" + String(modelData.mountpoint) + ")"
                                        : String(modelData.mountpoint))
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                Layout.preferredHeight: 18
                                Layout.preferredWidth: fsLbl.implicitWidth + 10
                                radius: Theme.windowRounding
                                color: Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: Theme.outline_variant

                                Text {
                                    id: fsLbl
                                    anchors.centerIn: parent
                                    text: String(modelData.fstype || "fs").toUpperCase()
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(9)
                                    font.bold: true
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: String(modelData.device || "") + " · " + String(modelData.model || "Disk")
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            elide: Text.ElideRight
                        }
                    }

                    ColumnLayout {
                        spacing: 1
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter

                        Text {
                            Layout.alignment: Qt.AlignRight
                            text: String(modelData.usedText || "0 B") + " / " + String(modelData.totalText || "0 B")
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                        }

                        Text {
                            Layout.alignment: Qt.AlignRight
                            text: String(modelData.freeText || "0 B") + " free (" + Number(modelData.percent || 0).toFixed(1) + "%)"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }
                    }
                }

                BaseProgressBar {
                    Layout.fillWidth: true
                    value: Math.max(0.0, Math.min(1.0, Number(modelData.percent || 0) / 100.0))
                    accentColor: root.usageColor(modelData.percent)
                    trackHeight: 6
                }
            }
        }

        Text {
            visible: !root.loading && root.mounts.length === 0
            Layout.fillWidth: true
            text: "No mounted block filesystems detected."
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }
    }

    // =========================================================================
    // HOME DIRECTORY BREAKDOWN & CLEANUP
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "HOME DIRECTORY BREAKDOWN & CLEANUP" }

        BaseCard {
            objectName: "setting-item:storage_categories"
            variant: "outlined"
            padding: 16
            spacing: 10

            Repeater {
                model: root.categories

                delegate: ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        BaseIcon {
                            icon: root.categoryIcon(modelData.id)
                            size: Theme.sf(15)
                            color: Theme.primary
                        }

                        Text {
                            Layout.fillWidth: true
                            text: String(modelData.label || "")
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }

                        Text {
                            text: Array.isArray(modelData.paths) ? modelData.paths.join(", ") : ""
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            elide: Text.ElideMiddle
                            Layout.maximumWidth: 220
                        }

                        Text {
                            text: String(modelData.sizeText || "0 B")
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                        }
                    }

                    BaseProgressBar {
                        Layout.fillWidth: true
                        value: root.categoriesTotalBytes > 0
                            ? Math.max(0.0, Math.min(1.0, Number(modelData.bytes || 0) / root.categoriesTotalBytes))
                            : 0.0
                        accentColor: modelData.id === "trash" || modelData.id === "caches"
                            ? Theme.secondary : Theme.primary
                        trackHeight: 4
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.outline_variant
            }

            Text {
                Layout.fillWidth: true
                text: "Safe Cleanup Actions"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            Repeater {
                model: [
                    { id: "trash", label: "Empty Trash", desc: "Permanently deletes items in ~/.local/share/Trash", icon: "trash-2" },
                    { id: "thumbnails", label: "Clear Thumbnails", desc: "Removes cached image previews in ~/.cache/thumbnails", icon: "image" },
                    { id: "cache", label: "Clear User Cache", desc: "Removes unlocked entries in ~/.cache", icon: "archive" },
                    { id: "pacman-cache", label: "Clean Pacman Cache", desc: "Runs paccache -rk2 (or pacman -Sc) via pkexec", icon: "shield" }
                ]

                delegate: RowLayout {
                    required property var modelData
                    readonly property bool isArmed: root.pendingCleanupTarget === modelData.id
                    readonly property bool isBusy: root.busyCleanupTarget === modelData.id

                    Layout.fillWidth: true
                    spacing: 8

                    BaseIcon {
                        icon: modelData.icon
                        size: Theme.sf(15)
                        color: Theme.on_surface_variant
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            text: modelData.label
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.Medium
                        }

                        Text {
                            Layout.fillWidth: true
                            text: modelData.desc
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            wrapMode: Text.WordWrap
                        }
                    }

                    BaseButton {
                        visible: !isArmed
                        variant: "outlined"
                        size: "xs"
                        icon: "trash-2"
                        label: isBusy ? "Cleaning…" : "Clean"
                        enabled: root.busyCleanupTarget.length === 0
                        onClicked: root.pendingCleanupTarget = modelData.id
                    }

                    BaseButton {
                        visible: isArmed
                        variant: "danger"
                        size: "xs"
                        icon: "check"
                        label: "Confirm"
                        enabled: root.busyCleanupTarget.length === 0
                        onClicked: root.runCleanup(modelData.id)
                    }

                    BaseButton {
                        visible: isArmed
                        variant: "outlined"
                        size: "xs"
                        icon: "x"
                        label: "Cancel"
                        onClicked: root.pendingCleanupTarget = ""
                    }
                }
            }
        }
    }

    // =========================================================================
    // DRIVE HEALTH (S.M.A.R.T.)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "DRIVE HEALTH (S.M.A.R.T.)" }

        BaseCard {
            objectName: "setting-item:storage_smart"
            variant: "outlined"
            padding: 16
            spacing: 12

            Repeater {
                model: root.drives

                delegate: ColumnLayout {
                    required property var modelData
                    required property int index
                    readonly property var smart: modelData.smart || ({})
                    readonly property bool passed: smart.passed === true
                    readonly property bool failed: smart.passed === false
                    readonly property bool isBusy: root.busySmartDevice === modelData.device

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
                            icon: failed ? "circle-alert" : (passed ? "check" : "hard-drive")
                            size: Theme.sf(18)
                            color: failed ? Theme.error : (passed ? Theme.success : Theme.on_surface_variant)
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: String(modelData.model || modelData.device || "Drive")
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    Layout.preferredHeight: 18
                                    Layout.preferredWidth: statusLbl.implicitWidth + 10
                                    radius: Theme.windowRounding
                                    color: failed
                                        ? Theme.alpha(Theme.error, 0.22)
                                        : (passed ? Theme.alpha(Theme.success, 0.20) : Theme.surfaceContainerHigh)
                                    border.width: 1
                                    border.color: failed ? Theme.error : (passed ? Theme.success : Theme.outline_variant)

                                    Text {
                                        id: statusLbl
                                        anchors.centerIn: parent
                                        text: String(smart.statusText || "Unavailable")
                                        color: failed ? Theme.error : (passed ? Theme.success : Theme.on_surface_variant)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(9)
                                        font.bold: true
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: {
                                    const parts = [
                                        String(modelData.device || ""),
                                        root.driveKindLabel(modelData),
                                        String(modelData.sizeText || "")
                                    ];
                                    if (smart.temperatureC !== null && smart.temperatureC !== undefined)
                                        parts.push(String(smart.temperatureC) + " °C");
                                    if (smart.powerOnHours !== null && smart.powerOnHours !== undefined)
                                        parts.push(String(smart.powerOnHours) + " h");
                                    if (smart.percentageUsed !== null && smart.percentageUsed !== undefined)
                                        parts.push("Wear " + String(smart.percentageUsed) + "%");
                                    return parts.filter(p => p.length > 0).join(" · ");
                                }
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                wrapMode: Text.WordWrap
                            }
                        }

                        BaseButton {
                            variant: "tonal"
                            size: "xs"
                            icon: "shield"
                            label: isBusy ? "Checking…" : "Run health check"
                            enabled: root.busySmartDevice.length === 0
                            onClicked: root.runSmartCheck(modelData.device)
                        }
                    }

                    Text {
                        visible: !smart.available && String(smart.error || "").length > 0
                        Layout.fillWidth: true
                        text: String(smart.error || "")
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        wrapMode: Text.WordWrap
                    }

                    Flow {
                        visible: Array.isArray(smart.attributes) && smart.attributes.length > 0
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: Array.isArray(smart.attributes) ? smart.attributes : []

                            delegate: Rectangle {
                                required property var modelData
                                implicitWidth: attrText.implicitWidth + 12
                                implicitHeight: 22
                                radius: Theme.windowRounding
                                color: Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: Theme.outline_variant

                                Text {
                                    id: attrText
                                    anchors.centerIn: parent
                                    text: String(modelData.name || "") + ": " + String(modelData.value || "")
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(9)
                                }
                            }
                        }
                    }
                }
            }

            Text {
                visible: !root.loading && root.drives.length === 0
                Layout.fillWidth: true
                text: "No physical block disks detected."
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(11)
            }
        }
    }
}
