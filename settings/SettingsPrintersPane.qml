import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."
import "../popups"

// Printers & CUPS Queue preferences pane (#18):
// CUPS service status banner (with 1-click Start CUPS), installed printers cards,
// active print queue with Cancel Job, and Discover Network/USB Printers drawer
// with inline Add Printer form.
ColumnLayout {
    id: root

    property string highlightedItemId: ""

    readonly property string helperScript: Quickshell.shellPath("scripts/printers-info.py")

    property bool loading: false
    property string cupsActive: "unknown"
    property bool cupsRunning: false
    property bool schedulerRunning: false
    property string defaultPrinter: ""
    property var printers: []
    property var jobs: []
    property var warnings: []

    property bool busyAction: false
    property string pendingRemovePrinter: ""

    // Discover & Add Printer drawer state
    property bool discoverOpen: false
    property bool discovering: false
    property string discoverError: ""
    property var discoveredPrinters: []
    property string newPrinterName: ""
    property string newPrinterUri: ""

    spacing: 16

    function refreshStatus() {
        if (statusProc.running) return;
        root.loading = true;
        statusProc.running = true;
    }

    function applyStatus(data) {
        root.loading = false;
        if (!data || !data.ok) {
            root.warnings = [String((data && data.error) || "Failed to query CUPS status")];
            return;
        }
        root.cupsActive = String(data.cupsActive || "unknown");
        root.cupsRunning = !!data.cupsRunning;
        root.schedulerRunning = !!data.schedulerRunning;
        root.defaultPrinter = String(data.defaultPrinter || "");
        root.printers = Array.isArray(data.printers) ? data.printers : [];
        root.jobs = Array.isArray(data.jobs) ? data.jobs : [];
        root.warnings = Array.isArray(data.warnings) ? data.warnings : [];
    }

    function runAction(args) {
        if (actionProc.running) return;
        root.busyAction = true;
        actionProc.command = ["python3", root.helperScript].concat(args);
        actionProc.running = true;
    }

    function startCups() {
        root.runAction(["start-cups"]);
    }

    function setDefaultPrinter(name) {
        root.runAction(["set-default", "--name", String(name)]);
    }

    function setPaused(name, paused) {
        root.runAction(["set-paused", "--name", String(name), "--paused", paused ? "true" : "false"]);
    }

    function printTestPage(name) {
        root.runAction(["print-test", "--name", String(name)]);
    }

    function removePrinter(name) {
        root.pendingRemovePrinter = "";
        root.runAction(["remove-printer", "--name", String(name)]);
    }

    function cancelJob(jobId) {
        root.runAction(["cancel-job", "--id", String(jobId)]);
    }

    function discoverPrinters() {
        if (discoverProc.running) return;
        root.discovering = true;
        root.discoverError = "";
        discoverProc.running = true;
    }

    function submitAddPrinter() {
        const name = root.newPrinterName.trim();
        const uri = root.newPrinterUri.trim();
        if (name.length === 0 || uri.length === 0) {
            Notify.status("Enter both a printer name and URI");
            return;
        }
        root.runAction(["add-printer", "--name", name, "--uri", uri]);
    }

    function printerStateColor(printer) {
        if (!printer) return Theme.on_surface_variant;
        if (printer.paused || printer.state === "stopped") return Theme.warning;
        if (printer.state === "printing") return Theme.primary;
        if (printer.state === "idle") return Theme.success;
        return Theme.on_surface_variant;
    }

    function printerStateLabel(printer) {
        if (!printer) return "Unknown";
        if (printer.paused) return "Paused";
        switch (String(printer.state || "")) {
        case "printing": return "Printing";
        case "idle": return "Ready";
        case "stopped": return "Stopped";
        default: return "Unknown";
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
        id: statusProc
        command: ["python3", root.helperScript, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.applyStatus(JSON.parse(String(text || "")));
                } catch (e) {
                    root.loading = false;
                    root.warnings = ["Failed to parse CUPS status"];
                }
            }
        }
        onExited: root.loading = false
    }

    Process {
        id: actionProc
        command: ["python3", root.helperScript, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.busyAction = false;
                try {
                    const data = JSON.parse(String(text || ""));
                    if (data && data.ok) {
                        Notify.status(String(data.message || "Printer action completed"));
                        if (data.action === "add-printer") {
                            root.newPrinterName = "";
                            root.newPrinterUri = "";
                        }
                    } else {
                        Notify.status(String((data && (data.error || data.message)) || "Printer action failed"));
                    }
                } catch (e) {
                    Notify.status("Printer action failed");
                }
                root.refreshStatus();
            }
        }
        onExited: root.busyAction = false
    }

    Process {
        id: discoverProc
        command: ["python3", root.helperScript, "discover"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.discovering = false;
                try {
                    const data = JSON.parse(String(text || ""));
                    if (data && data.ok) {
                        root.discoveredPrinters = Array.isArray(data.printers) ? data.printers : [];
                        root.discoverError = "";
                    } else {
                        root.discoveredPrinters = [];
                        root.discoverError = String((data && data.error) || "Discovery failed");
                    }
                } catch (e) {
                    root.discoveredPrinters = [];
                    root.discoverError = "Failed to parse discovered printers";
                }
            }
        }
        onExited: root.discovering = false
    }

    Component.onCompleted: root.refreshStatus()

    // =========================================================================
    // CUPS SERVICE STATUS BANNER
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            SectionHeader {
                Layout.fillWidth: true
                labelText: "CUPS PRINT SERVICE"
            }

            BaseButton {
                variant: "outlined"
                size: "xs"
                icon: "refresh-cw"
                label: root.loading ? "Refreshing…" : "Refresh"
                enabled: !root.loading && !root.busyAction
                onClicked: root.refreshStatus()
            }
        }

        BaseCard {
            objectName: "setting-item:printers_cups"
            variant: "outlined"
            padding: 16
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                BaseIcon {
                    icon: root.cupsRunning && root.schedulerRunning ? "check" : "triangle-alert"
                    size: Theme.sf(18)
                    color: root.cupsRunning && root.schedulerRunning ? Theme.success : Theme.warning
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: root.cupsRunning && root.schedulerRunning
                            ? "CUPS print scheduler is running"
                            : "CUPS print service is stopped (" + root.cupsActive + ")"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.cupsRunning && root.schedulerRunning
                            ? (root.printers.length + " installed printer(s) · " + root.jobs.length + " active job(s)")
                            : "Start CUPS to discover network/USB printers and manage print queues."
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        wrapMode: Text.WordWrap
                    }
                }

                BaseButton {
                    visible: !root.cupsRunning || !root.schedulerRunning
                    variant: "filled"
                    size: "sm"
                    icon: "power"
                    label: root.busyAction ? "Starting…" : "Start CUPS"
                    enabled: !root.busyAction
                    onClicked: root.startCups()
                }
            }

            Text {
                visible: root.warnings.length > 0
                Layout.fillWidth: true
                text: root.warnings.join(" · ")
                color: Theme.warning
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                wrapMode: Text.WordWrap
            }
        }
    }

    // =========================================================================
    // UNIFIED EMPTY STATE (when CUPS has 0 printers and 0 active jobs)
    // =========================================================================
    BaseCard {
        visible: !root.loading && root.printers.length === 0 && root.jobs.length === 0
        variant: "elevated"
        padding: 28
        spacing: 10

        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 48
            Layout.preferredHeight: 48
            radius: Theme.radiusPill
            color: Theme.surfaceContainerHigh

            BaseIcon {
                anchors.centerIn: parent
                icon: "printer"
                size: Theme.sf(22)
                color: root.cupsRunning ? Theme.primary : Theme.on_surface_variant
            }
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.cupsRunning ? "No printers configured" : "Print service is not running"
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            font.bold: true
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: root.cupsRunning
                ? "Connect a USB printer or scan your local network to discover and add printers."
                : "Start the CUPS print service above to discover printers and manage print queues."
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }

        BaseButton {
            visible: root.cupsRunning && !root.discoverOpen
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 4
            variant: "filled"
            size: "sm"
            icon: "plus"
            label: "Discover & Add Printer"
            onClicked: {
                root.discoverOpen = true;
                if (root.discoveredPrinters.length === 0) root.discoverPrinters();
            }
        }
    }

    // =========================================================================
    // INSTALLED PRINTERS
    // =========================================================================
    ColumnLayout {
        visible: root.loading || root.printers.length > 0
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "INSTALLED PRINTERS (" + root.printers.length + ")" }

        BaseCard {
            objectName: "setting-item:printers_list"
            variant: "outlined"
            padding: 16
            spacing: 12

            Repeater {
                model: root.printers

                delegate: ColumnLayout {
                    required property var modelData
                    required property int index
                    readonly property bool isArmed: root.pendingRemovePrinter === modelData.name

                    Layout.fillWidth: true
                    spacing: 8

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
                            icon: "monitor-smartphone"
                            size: Theme.sf(18)
                            color: root.printerStateColor(modelData)
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: String(modelData.name || "")
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    visible: !!modelData.isDefault
                                    Layout.preferredHeight: 18
                                    Layout.preferredWidth: defLbl.implicitWidth + 10
                                    radius: Theme.windowRounding
                                    color: Theme.primaryContainer
                                    border.width: 1
                                    border.color: Theme.primary

                                    Text {
                                        id: defLbl
                                        anchors.centerIn: parent
                                        text: "DEFAULT"
                                        color: Theme.on_primary_container
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(9)
                                        font.bold: true
                                    }
                                }

                                Rectangle {
                                    Layout.preferredHeight: 18
                                    Layout.preferredWidth: stLbl.implicitWidth + 10
                                    radius: Theme.windowRounding
                                    color: Theme.surfaceContainerHigh
                                    border.width: 1
                                    border.color: root.printerStateColor(modelData)

                                    Text {
                                        id: stLbl
                                        anchors.centerIn: parent
                                        text: root.printerStateLabel(modelData).toUpperCase()
                                        color: root.printerStateColor(modelData)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(9)
                                        font.bold: true
                                    }
                                }
                            }

                            Text {
                                visible: String(modelData.uri || "").length > 0
                                Layout.fillWidth: true
                                text: String(modelData.uri || "")
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                elide: Text.ElideMiddle
                            }

                            Text {
                                visible: String(modelData.reason || "").length > 0
                                Layout.fillWidth: true
                                text: "Status: " + String(modelData.reason || "")
                                color: Theme.warning
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                wrapMode: Text.WordWrap
                            }
                        }
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 6

                        BaseButton {
                            visible: !modelData.isDefault
                            variant: "tonal"
                            size: "xs"
                            icon: "star"
                            label: "Set Default"
                            enabled: !root.busyAction
                            onClicked: root.setDefaultPrinter(modelData.name)
                        }

                        BaseButton {
                            variant: "outlined"
                            size: "xs"
                            icon: modelData.paused ? "play" : "pause"
                            label: modelData.paused ? "Resume" : "Pause"
                            enabled: !root.busyAction
                            onClicked: root.setPaused(modelData.name, !modelData.paused)
                        }

                        BaseButton {
                            variant: "outlined"
                            size: "xs"
                            icon: "file-text"
                            label: "Test Page"
                            enabled: !root.busyAction
                            onClicked: root.printTestPage(modelData.name)
                        }

                        BaseButton {
                            visible: !isArmed
                            variant: "outlined"
                            size: "xs"
                            icon: "trash-2"
                            label: "Remove"
                            enabled: !root.busyAction
                            onClicked: root.pendingRemovePrinter = modelData.name
                        }

                        BaseButton {
                            visible: isArmed
                            variant: "danger"
                            size: "xs"
                            icon: "check"
                            label: "Confirm Remove"
                            enabled: !root.busyAction
                            onClicked: root.removePrinter(modelData.name)
                        }

                        BaseButton {
                            visible: isArmed
                            variant: "outlined"
                            size: "xs"
                            label: "Cancel"
                            onClicked: root.pendingRemovePrinter = ""
                        }
                    }
                }
            }

            Text {
                visible: !root.loading && root.printers.length === 0
                Layout.fillWidth: true
                text: root.cupsRunning
                    ? "No printers installed yet. Use Discover & Add Printer below."
                    : "Start CUPS above to inspect installed printers."
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }
    }

    // =========================================================================
    // ACTIVE PRINT QUEUE
    // =========================================================================
    ColumnLayout {
        visible: root.printers.length > 0 || root.jobs.length > 0
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "ACTIVE PRINT QUEUE (" + root.jobs.length + ")" }

        BaseCard {
            objectName: "setting-item:printers_queue"
            variant: "outlined"
            padding: 16
            spacing: 8

            Repeater {
                model: root.jobs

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
                            icon: "file-text"
                            size: Theme.sf(16)
                            color: Theme.primary
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: String(modelData.files || "Print job") + " (#" + String(modelData.id || "") + ")"
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: [
                                    String(modelData.printer || ""),
                                    String(modelData.rank || ""),
                                    String(modelData.owner || ""),
                                    String(modelData.sizeText || ""),
                                    String(modelData.date || "")
                                ].filter(p => p.length > 0).join(" · ")
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                elide: Text.ElideRight
                            }
                        }

                        BaseButton {
                            variant: "danger"
                            size: "xs"
                            icon: "circle-x"
                            label: "Cancel Job"
                            enabled: !root.busyAction
                            onClicked: root.cancelJob(modelData.id)
                        }
                    }
                }
            }

            Text {
                visible: root.jobs.length === 0
                Layout.fillWidth: true
                text: "No active print jobs in the queue."
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }
    }

    // =========================================================================
    // DISCOVER & ADD PRINTER DRAWER
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            SectionHeader {
                Layout.fillWidth: true
                labelText: "DISCOVER & ADD PRINTER"
            }

            BaseButton {
                variant: "outlined"
                size: "xs"
                icon: root.discoverOpen ? "chevron-up" : "chevron-down"
                label: root.discoverOpen ? "Hide Drawer" : "Add Printer"
                onClicked: {
                    root.discoverOpen = !root.discoverOpen;
                    if (root.discoverOpen && root.cupsRunning && root.discoveredPrinters.length === 0)
                        root.discoverPrinters();
                }
            }
        }

        BaseCard {
            visible: root.discoverOpen
            objectName: "setting-item:printers_discover"
            variant: "outlined"
            padding: 16
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "Network & USB Discovery"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }

                BaseButton {
                    variant: "tonal"
                    size: "xs"
                    icon: "search"
                    label: root.discovering ? "Scanning…" : "Scan Printers"
                    enabled: !root.discovering && !root.busyAction
                    onClicked: root.discoverPrinters()
                }
            }

            BaseProgressBar {
                visible: root.discovering
                Layout.fillWidth: true
                indeterminate: true
                trackHeight: 4
            }

            Text {
                visible: root.discoverError.length > 0
                Layout.fillWidth: true
                text: root.discoverError
                color: Theme.error
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                wrapMode: Text.WordWrap
            }

            Repeater {
                model: root.discoveredPrinters

                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 8

                    BaseIcon {
                        icon: String(modelData.kind || "") === "USB" ? "usb" : "network"
                        size: Theme.sf(15)
                        color: Theme.primary
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: String(modelData.suggestedName || "printer") + " (" + String(modelData.kind || "Device") + ")"
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: String(modelData.uri || "")
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            elide: Text.ElideMiddle
                        }
                    }

                    BaseButton {
                        variant: "outlined"
                        size: "xs"
                        icon: "plus"
                        label: "Use"
                        onClicked: {
                            root.newPrinterName = String(modelData.suggestedName || "");
                            root.newPrinterUri = String(modelData.uri || "");
                        }
                    }
                }
            }

            Text {
                visible: !root.discovering && root.discoverError.length === 0 && root.discoveredPrinters.length === 0
                Layout.fillWidth: true
                text: "No printers discovered automatically. You can still enter a printer URI manually below."
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                wrapMode: Text.WordWrap
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.outline_variant
            }

            Text {
                Layout.fillWidth: true
                text: "Add Printer (IPP Everywhere)"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            BaseTextField {
                placeholder: "Printer name (e.g. Office_Laser)"
                text: root.newPrinterName
                onEdited: (v) => root.newPrinterName = v
            }

            BaseTextField {
                placeholder: "Device URI (e.g. ipp://192.168.1.50/ipp/print)"
                text: root.newPrinterUri
                onEdited: (v) => root.newPrinterUri = v
                onAccepted: root.submitAddPrinter()
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item { Layout.fillWidth: true }

                BaseButton {
                    variant: "filled"
                    size: "sm"
                    icon: "plus"
                    label: root.busyAction ? "Adding…" : "Add Printer"
                    enabled: !root.busyAction && root.newPrinterName.trim().length > 0 && root.newPrinterUri.trim().length > 0
                    onClicked: root.submitAddPrinter()
                }
            }
        }
    }
}
