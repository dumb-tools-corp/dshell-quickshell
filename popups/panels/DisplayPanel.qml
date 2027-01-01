import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."
import "../../services"

// Reusable Display & Monitor Manager panel: interactive drag-and-snap arrangement canvas,
// multi-monitor presets (2, 3+ displays), resolution/Hz, scale, rotation, VRR, HDR / 10-bit,
// and internal/DDC brightness.
ColumnLayout {
    id: root

    property bool showBack: false
    property bool embeddedInSettings: false
    property bool active: false
    signal backClicked()

    property alias draftPositions: arrangementSection.draftPositions
    property alias layoutDirty: arrangementSection.layoutDirty
    property alias draggingMonitor: arrangementSection.draggingMonitor
    property string selectedMonitorName: ""
    property bool hdrTuningExpanded: false

    readonly property var selectedMonitor: Display.findMonitor(root.selectedMonitorName)
        || (Display.monitors.length > 0 ? Display.monitors[0] : null)
    readonly property bool selectedMonitorWideOrHdr: {
        const m = root.selectedMonitor;
        if (!m) return false;
        const cm = String(m.colorManagementPreset || "auto").toLowerCase();
        return cm === "hdr" || cm === "hdredid" || cm === "wide";
    }
    readonly property var iccProfileOptions: {
        const profs = Array.isArray(Display.iccProfiles) ? Display.iccProfiles : [];
        const out = [];
        for (let i = 0; i < profs.length; i++) {
            const p = profs[i];
            if (!p || !p.id) continue;
            out.push({ value: p.id, label: p.title || p.id });
        }
        return out;
    }
    readonly property var selectedIccDevice: root.selectedMonitor
        ? Display.iccDeviceForMonitor(root.selectedMonitor.name) : null
    readonly property bool topologyAutoRestore: Config.monitorTopologyAutoRestore !== undefined
        ? !!Config.monitorTopologyAutoRestore : true
    readonly property var nightLightPresets: ["2700K", "3400K", "4200K", "5000K"]

    readonly property var scaleChoices: [1.0, 1.2, 1.25, 1.5, 2.0]
    readonly property var rotationChoices: [
        { val: 0, label: "0°" },
        { val: 1, label: "90°" },
        { val: 2, label: "180°" },
        { val: 3, label: "270°" }
    ]
    readonly property var vrrChoices: [
        { val: 0, label: "Off" },
        { val: 1, label: "On" },
        { val: 2, label: "Fullscreen" }
    ]
    readonly property var bitdepthChoices: [
        { val: 8,  label: "8-bit" },
        { val: 10, label: "10-bit" }
    ]
    readonly property var cmChoices: [
        { val: "auto", label: "Auto" },
        { val: "wide", label: "Wide" },
        { val: "hdr",  label: "HDR" }
    ]

    spacing: 12

    function syncDraftFromDisplay() { arrangementSection.syncDraftFromDisplay(); }
    function draftPosFor(mon) { return arrangementSection.draftPosFor(mon); }
    function computeSnappedPos(monName, rawX, rawY, snapThreshold) { return arrangementSection.computeSnappedPos(monName, rawX, rawY, snapThreshold); }
    function applyDraftLayout() { arrangementSection.applyDraftLayout(); }

    Connections {
        target: Display
        function onMonitorsChanged() {
            if (!root.draggingMonitor) root.syncDraftFromDisplay();
        }
    }

    onActiveChanged: {
        if (active) {
            Display.refresh();
            Display.refreshDdc();
            Display.refreshColorProfiles();
            Brightness.refresh();
            root.syncDraftFromDisplay();
        }
    }

    Component.onCompleted: {
        root.syncDraftFromDisplay();
        if (active) {
            Display.refresh();
            Display.refreshDdc();
            Display.refreshColorProfiles();
            Brightness.refresh();
        }
    }

    PanelHeader {
        visible: !root.embeddedInSettings
        showBack: root.showBack
        glyph: "monitor"
        title: "Displays"
        onBackClicked: root.backClicked()

        BaseIconButton {
            variant: "outlined"
            iconSize: Math.max(12, Theme.sf(14))
            icon: "save"
            accessibleName: "Save display layout"
            onClicked: Display.saveLayout()
        }

        BaseIconButton {
            variant: "outlined"
            iconSize: Math.max(12, Theme.sf(14))
            icon: "refresh-cw"
            accessibleName: "Refresh displays"
            checkable: Display.busy
            checked: Display.busy
            onClicked: {
                Display.refresh();
                Display.refreshDdc();
            }
        }
    }

    BaseDivider { visible: !root.embeddedInSettings }

    // ---- 15-Second Revert Confirmation Banner ----
    Rectangle {
        visible: !!Display.pendingRevert
        Layout.fillWidth: true
        implicitHeight: revertBannerCol.implicitHeight + 16
        radius: Theme.windowRounding
        color: Theme.alpha(Theme.warning, 0.16)
        border.width: 1
        border.color: Theme.warning

        ColumnLayout {
            id: revertBannerCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                BaseIcon {
                    icon: "triangle-alert"
                    size: Theme.fontSizeLarge
                    color: Theme.warning
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: "Keep display changes?"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        color: Theme.foreground
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Reverting in " + Math.max(0, Number(Display.revertSecondsLeft) || 0) + "s"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        color: Theme.on_surface_variant
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 26
                    radius: Theme.windowRounding
                    Accessible.role: Accessible.Button
                    Accessible.name: "Keep display changes"
                    color: keepDispM.containsMouse ? Qt.lighter(Theme.primary, 1.08) : Theme.primary
                    border.width: 1
                    border.color: Theme.primary

                    Text {
                        anchors.centerIn: parent
                        text: "Keep"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        font.bold: true
                        color: Theme.on_primary
                    }

                    MouseArea {
                        id: keepDispM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (typeof Display.confirmPendingLayout === "function") Display.confirmPendingLayout()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 26
                    radius: Theme.windowRounding
                    Accessible.role: Accessible.Button
                    Accessible.name: "Revert display changes"
                    color: revertDispM.containsMouse ? Theme.error : Theme.surface
                    border.width: 1
                    border.color: revertDispM.containsMouse ? Theme.error : Theme.outline_variant

                    Text {
                        anchors.centerIn: parent
                        text: "Revert"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        font.bold: true
                        color: revertDispM.containsMouse ? Theme.on_error : Theme.foreground
                    }

                    MouseArea {
                        id: revertDispM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (typeof Display.revertPendingLayout === "function") Display.revertPendingLayout()
                    }
                }
            }
        }
    }

    // ---- Interactive Monitor Arrangement Canvas (extracted to DisplayArrangementCanvas.qml) ----
    DisplayArrangementCanvas {
        id: arrangementSection
        panel: root
    }

    // ---- Multi-Monitor Layout Presets (extracted to DisplayPresetsRow.qml) ----
    DisplayPresetsRow {
        panel: root
    }

    BaseEmptyState {
        visible: Display.monitors.length === 0
        icon: "monitor"
        title: "No displays detected"
        subtitle: "Click refresh to query Hyprland monitors"
    }

    // ---- Per-Monitor Cards (extracted to DisplayMonitorEditor.qml) ----
    Repeater {
        model: Display.monitors
        delegate: DisplayMonitorEditor {
            panel: root
        }
    }

    // ---- Color Profile (ICC) & HDR/SDR Tuning Card (per selected monitor) ----
    readonly property bool iccAvailable: Display.colormgrAvailable && root.selectedIccDevice !== null && root.iccProfileOptions.length > 0

    Rectangle {
        visible: root.selectedMonitor !== null && !root.selectedMonitor.disabled && (root.iccAvailable || root.selectedMonitorWideOrHdr)
        Layout.fillWidth: true
        implicitHeight: colorCardCol.implicitHeight + 20
        radius: Theme.windowRounding
        color: Theme.surface_variant
        border.width: 1
        border.color: Theme.outline_variant

        ColumnLayout {
            id: colorCardCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                BaseIcon {
                    icon: "palette"
                    size: Theme.sf(14)
                    color: Theme.primary
                }

                Text {
                    Layout.fillWidth: true
                    text: (root.iccAvailable ? "COLOR PROFILE & HDR TUNING" : "HDR / SDR TUNING")
                        + (root.selectedMonitor ? (" · " + root.selectedMonitor.name) : "")
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    font.bold: true
                    font.letterSpacing: 0.6
                    color: Theme.fg3
                }

                Rectangle {
                    visible: root.iccAvailable
                    width: 24
                    height: 22
                    radius: Theme.controlRadius
                    color: iccRefM.containsMouse ? Theme.subtleBgHover : "transparent"
                    border.width: 1
                    border.color: Theme.stroke2
                    BaseIcon {
                        anchors.centerIn: parent
                        icon: "refresh-cw"
                        size: Theme.sf(12)
                        color: Theme.fg3
                    }
                    MouseArea {
                        id: iccRefM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Display.refreshColorProfiles()
                    }
                }
            }

            // Monitor selector pills when multiple monitors are connected
            RowLayout {
                visible: Display.monitors.length > 1
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: Display.monitors
                    delegate: Rectangle {
                        id: monSelChip
                        required property var modelData
                        readonly property bool sel: root.selectedMonitor && root.selectedMonitor.name === modelData.name
                        Layout.fillWidth: true
                        implicitHeight: 22
                        radius: Theme.windowRounding
                        color: sel ? Theme.primary : (monSelM.containsMouse ? Theme.surface : "transparent")
                        border.width: 1
                        border.color: sel ? Theme.primary : Theme.outline_variant

                        Text {
                            anchors.centerIn: parent
                            text: monSelChip.modelData.name
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                            font.bold: monSelChip.sel
                            color: monSelChip.sel ? Theme.on_primary : Theme.foreground
                        }

                        MouseArea {
                            id: monSelM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectedMonitorName = monSelChip.modelData.name
                        }
                    }
                }
            }

            // ICC Color Profile dropdown (hidden when no colord device / ICC profiles exist)
            ColumnLayout {
                visible: root.iccAvailable
                Layout.fillWidth: true
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: "ICC Color Profile"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.foreground
                    }
                    Text {
                        text: "colord ready"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        color: Theme.primary
                    }
                }

                BaseDropdown {
                    Layout.fillWidth: true
                    fillWidth: true
                    icon: "palette"
                    options: root.iccProfileOptions
                    currentValue: root.selectedIccDevice ? root.selectedIccDevice.activeProfileId : ""
                    placeholder: "Select ICC profile…"
                    accessibleName: "Color profile for " + (root.selectedMonitor ? root.selectedMonitor.name : "display")
                    onSelected: (val) => {
                        if (root.selectedMonitor && val) {
                            Display.assignColorProfile(root.selectedMonitor.name, String(val));
                        }
                    }
                }
            }

            // HDR / SDR Brightness & Saturation tuning (shown automatically in Wide/HDR mode or expandable)
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                BaseIcon {
                    icon: "sliders-horizontal"
                    size: Theme.sf(13)
                    color: root.selectedMonitorWideOrHdr ? Theme.primary : Theme.fg3
                }

                Text {
                    Layout.fillWidth: true
                    text: root.selectedMonitorWideOrHdr ? "HDR / SDR Tuning (Active)" : "HDR / SDR Brightness & Saturation"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    font.bold: root.selectedMonitorWideOrHdr
                    color: root.selectedMonitorWideOrHdr ? Theme.foreground : Theme.on_surface_variant
                }

                Rectangle {
                    visible: !root.selectedMonitorWideOrHdr
                    implicitWidth: sdrTogLbl.implicitWidth + 14
                    implicitHeight: 20
                    radius: Theme.windowRounding
                    color: sdrTogM.containsMouse ? Theme.surface : "transparent"
                    border.width: 1
                    border.color: Theme.outline_variant

                    Text {
                        id: sdrTogLbl
                        anchors.centerIn: parent
                        text: root.hdrTuningExpanded ? "Hide" : "Tune"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        font.bold: true
                        color: Theme.primary
                    }

                    MouseArea {
                        id: sdrTogM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.hdrTuningExpanded = !root.hdrTuningExpanded
                    }
                }
            }

            ColumnLayout {
                visible: root.selectedMonitorWideOrHdr || root.hdrTuningExpanded
                Layout.fillWidth: true
                spacing: 6

                // SDR Brightness (0.50 .. 2.00)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    readonly property real curVal: root.selectedMonitor ? Display.sdrBrightnessFor(root.selectedMonitor.name) : 1.0

                    BaseIcon {
                        icon: "sun-medium"
                        size: Theme.sf(14)
                        color: Theme.fg3
                    }
                    Text {
                        Layout.preferredWidth: 78
                        text: "SDR Bright"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        color: Theme.fg1
                    }
                    BaseSlider {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 24
                        minValue: 0.5
                        maxValue: 2.0
                        stepSize: 0.05
                        nominalTick: (1.0 - 0.5) / (2.0 - 0.5)
                        value: parent.curVal
                        valueLabel: parent.curVal.toFixed(2) + "×"
                        accessibleName: "SDR brightness"
                        onMoved: (v) => {
                            if (root.selectedMonitor) Display.setSdrBrightness(root.selectedMonitor.name, v);
                        }
                    }
                    Text {
                        Layout.preferredWidth: 34
                        horizontalAlignment: Text.AlignRight
                        text: parent.curVal.toFixed(2) + "×"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        color: Theme.fg3
                    }
                }

                // SDR Saturation (0.50 .. 1.50)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    readonly property real curVal: root.selectedMonitor ? Display.sdrSaturationFor(root.selectedMonitor.name) : 1.0

                    BaseIcon {
                        icon: "contrast"
                        size: Theme.sf(14)
                        color: Theme.fg3
                    }
                    Text {
                        Layout.preferredWidth: 78
                        text: "SDR Satur."
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        color: Theme.fg1
                    }
                    BaseSlider {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 24
                        minValue: 0.5
                        maxValue: 1.5
                        stepSize: 0.05
                        nominalTick: (1.0 - 0.5) / (1.5 - 0.5)
                        value: parent.curVal
                        valueLabel: parent.curVal.toFixed(2) + "×"
                        accessibleName: "SDR saturation"
                        onMoved: (v) => {
                            if (root.selectedMonitor) Display.setSdrSaturation(root.selectedMonitor.name, v);
                        }
                    }
                    Text {
                        Layout.preferredWidth: 34
                        horizontalAlignment: Text.AlignRight
                        text: parent.curVal.toFixed(2) + "×"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        color: Theme.on_surface_variant
                    }
                }
            }
        }
    }

    // ---- Night Light Controls ----
    Rectangle {
        objectName: "setting-item:night_light"
        Layout.fillWidth: true
        implicitHeight: nlCol.implicitHeight + 20
        radius: Theme.cardRadius
        color: Theme.surfaceContainer
        border.width: 1
        border.color: NightLight.enabled ? Theme.alpha(Theme.primary, 0.55) : Theme.outline_variant

        ColumnLayout {
            id: nlCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                BaseIcon {
                    icon: "moon"
                    size: Theme.sf(16)
                    color: NightLight.enabled ? Theme.primary : Theme.fg3
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        Layout.fillWidth: true
                        text: "Night Light"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        color: Theme.fg1
                    }
                    Text {
                        Layout.fillWidth: true
                        text: NightLight.enabled
                            ? ("Warm display color temperature · Active (" + NightLight.temp + ")")
                            : ("Warm display color temperature · Off (" + NightLight.temp + ")")
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        color: Theme.fg3
                    }
                }

                Item { Layout.fillWidth: true }

                BaseSwitch {
                    checked: NightLight.enabled
                    onToggled: NightLight.toggle()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: root.nightLightPresets
                    delegate: Rectangle {
                        id: nlChip
                        required property string modelData
                        readonly property bool sel: String(NightLight.temp).toUpperCase() === modelData
                        Layout.fillWidth: true
                        implicitHeight: 24
                        radius: Theme.windowRounding
                        color: sel ? Theme.primary : (nlM.containsMouse ? Theme.surface : "transparent")
                        border.width: 1
                        border.color: sel ? Theme.primary : Theme.outline_variant

                        Text {
                            anchors.centerIn: parent
                            text: nlChip.modelData
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                            font.bold: nlChip.sel
                            color: nlChip.sel ? Theme.on_primary : Theme.foreground
                        }

                        MouseArea {
                            id: nlM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                NightLight.setTemp(nlChip.modelData);
                                if (!NightLight.enabled) NightLight.setEnabled(true);
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- Saved Display Topologies (Multi-Monitor Topology Memory) ----
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: topoCol.implicitHeight + 20
        radius: Theme.windowRounding
        color: Theme.surface_variant
        border.width: 1
        border.color: Theme.outline_variant

        ColumnLayout {
            id: topoCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                BaseIcon {
                    icon: "monitor"
                    size: Theme.sf(14)
                    color: Theme.primary
                }

                Text {
                    Layout.fillWidth: true
                    text: "SAVED DISPLAY TOPOLOGIES"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    font.bold: true
                    font.letterSpacing: 0.6
                    color: Theme.fg3
                }

                Text {
                    text: "Auto-restore"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    color: Theme.fg3
                }

                BaseSwitch {
                    checked: root.topologyAutoRestore
                    onToggled: Config.set("monitorTopologyAutoRestore", !root.topologyAutoRestore)
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: MonitorTopology.currentFingerprint.length > 0
                        ? ("Active: " + MonitorTopology.defaultLabelForMonitors(Display.monitors))
                        : "No monitors detected"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    color: Theme.foreground
                }

                Rectangle {
                    visible: Display.monitors.length > 0
                    implicitWidth: saveTopoRow.implicitWidth + 14
                    implicitHeight: 24
                    radius: Theme.windowRounding
                    color: saveTopoM.containsMouse ? Qt.lighter(Theme.primary, 1.08) : Theme.primary
                    border.width: 1
                    border.color: Theme.primary

                    RowLayout {
                        id: saveTopoRow
                        anchors.centerIn: parent
                        spacing: 4
                        BaseIcon {
                            icon: "save"
                            size: Theme.sf(11)
                            color: Theme.on_primary
                        }
                        Text {
                            text: "Save Topology"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                            font.bold: true
                            color: Theme.on_primary
                        }
                    }

                    MouseArea {
                        id: saveTopoM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: MonitorTopology.saveCurrentTopology("")
                    }
                }
            }

            Text {
                visible: MonitorTopology.savedTopologyList.length === 0
                Layout.fillWidth: true
                text: "No saved topologies yet. Save your current monitor arrangement to auto-restore it when reconnecting."
                wrapMode: Text.WordWrap
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                color: Theme.on_surface_variant
            }

            Repeater {
                model: MonitorTopology.savedTopologyList
                delegate: Rectangle {
                    id: topoRow
                    required property var modelData
                    readonly property bool isCurrent: modelData.fingerprint === MonitorTopology.currentFingerprint

                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: Theme.windowRounding
                    color: isCurrent ? Theme.alpha(Theme.primary, 0.14) : Theme.surface
                    border.width: 1
                    border.color: isCurrent ? Theme.primary : Theme.outline_variant

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 6
                        spacing: 6

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: topoRow.modelData.label + (topoRow.isCurrent ? " (Current)" : "")
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                font.bold: topoRow.isCurrent
                                color: Theme.foreground
                            }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: topoRow.modelData.monitors.length + (topoRow.modelData.monitors.length === 1 ? " display" : " displays")
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(8)
                                color: Theme.on_surface_variant
                            }
                        }

                        Rectangle {
                            implicitWidth: restLbl.implicitWidth + 12
                            implicitHeight: 22
                            radius: Theme.windowRounding
                            color: restM.containsMouse ? Theme.primary : Theme.surface_variant
                            border.width: 1
                            border.color: restM.containsMouse ? Theme.primary : Theme.outline_variant

                            Text {
                                id: restLbl
                                anchors.centerIn: parent
                                text: "Restore"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                                font.bold: true
                                color: restM.containsMouse ? Theme.on_primary : Theme.foreground
                            }

                            MouseArea {
                                id: restM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: MonitorTopology.restoreTopology(topoRow.modelData.fingerprint)
                            }
                        }

                        Rectangle {
                            width: 22
                            height: 22
                            radius: Theme.windowRounding
                            color: delTopoM.containsMouse ? Theme.error : "transparent"
                            border.width: 1
                            border.color: delTopoM.containsMouse ? Theme.error : Theme.outline_variant

                            BaseIcon {
                                anchors.centerIn: parent
                                icon: "trash-2"
                                size: Theme.sf(12)
                                color: delTopoM.containsMouse ? Theme.on_error : Theme.fg3
                            }

                            MouseArea {
                                id: delTopoM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: MonitorTopology.deleteTopology(topoRow.modelData.fingerprint)
                            }
                        }
                    }
                }
            }
        }
    }

    // Shell UI Font Scale (shown in popup mode; in SettingsApp it lives in Appearance & Color)
    BaseDivider { visible: !root.embeddedInSettings }

    RowLayout {
        visible: !root.embeddedInSettings
        Layout.fillWidth: true
        spacing: 4

        Text {
            Layout.fillWidth: true
            text: "UI Font Scale"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.foreground
        }

        Repeater {
            model: [
                { val: 0.9, label: "90%" },
                { val: 1.0, label: "100%" },
                { val: 1.1, label: "110%" },
                { val: 1.2, label: "120%" }
            ]
            delegate: Rectangle {
                id: fsPill
                required property var modelData
                readonly property bool sel: Math.abs(Config.fontScale - modelData.val) < 0.03
                implicitWidth: 42
                implicitHeight: 24
                radius: Theme.windowRounding
                color: sel ? Theme.primary : (fsM.containsMouse ? Theme.surface_variant : Theme.surface)
                border.width: 1
                border.color: sel ? Theme.primary : Theme.outline_variant

                Text {
                    anchors.centerIn: parent
                    text: fsPill.modelData.label
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                    font.bold: fsPill.sel
                    color: fsPill.sel ? Theme.on_primary : Theme.foreground
                }

                MouseArea {
                    id: fsM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: HyprSettings.setConfig("fontScale", fsPill.modelData.val, "UI Font Scale")
                }
            }
        }
    }

    // Save / Reset persistent monitor layout bar
    RowLayout {
        visible: Display.monitors.length > 0
        Layout.fillWidth: true
        spacing: 6

        FooterButton {
            Layout.fillWidth: true
            glyph: "save"
            label: "Save Hyprland Config"
            onClicked: Display.saveLayout()
        }

        Rectangle {
            visible: root.embeddedInSettings
            Layout.preferredWidth: 88
            Layout.preferredHeight: 32
            radius: Theme.windowRounding
            color: refLM.containsMouse ? Theme.surfaceContainerHigh : "transparent"
            border.width: 1
            border.color: Theme.outline_variant
            Text {
                anchors.centerIn: parent
                text: Display.busy ? "Scanning…" : "Refresh"
                color: Theme.foreground
                font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true
            }
            MouseArea {
                id: refLM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: { Display.refresh(); Display.refreshDdc(); }
            }
        }

        Rectangle {
            Layout.preferredWidth: 82
            Layout.preferredHeight: 32
            radius: Theme.windowRounding
            color: rstLM.containsMouse ? Theme.alpha(Theme.error, 0.2) : "transparent"
            border.width: 1
            border.color: Theme.outline_variant
            Text {
                anchors.centerIn: parent
                text: "Reset"
                color: rstLM.containsMouse ? Theme.error : Theme.on_surface_variant
                font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true
            }
            MouseArea {
                id: rstLM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: Display.resetSavedLayout()
            }
        }
    }
}
