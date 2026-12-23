import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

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
            Brightness.refresh();
            root.syncDraftFromDisplay();
        }
    }

    Component.onCompleted: {
        root.syncDraftFromDisplay();
        if (active) {
            Display.refresh();
            Display.refreshDdc();
            Brightness.refresh();
        }
    }

    PanelHeader {
        visible: !root.embeddedInSettings
        showBack: root.showBack
        glyph: "󰍹"
        title: "Displays"
        onBackClicked: root.backClicked()

        IconButton {
            glyph: "󰆓"
            accessibleName: "Save display layout"
            onClicked: Display.saveLayout()
        }

        IconButton {
            glyph: "󰑐"
            accessibleName: "Refresh displays"
            active: Display.busy
            onClicked: {
                Display.refresh();
                Display.refreshDdc();
            }
        }
    }

    Divider { visible: !root.embeddedInSettings }

    // ---- 15-Second Revert Confirmation Banner ----
    Rectangle {
        visible: !!Display.pendingRevert
        Layout.fillWidth: true
        implicitHeight: revertBannerCol.implicitHeight + 16
        radius: Config.cornerRadius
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

                Text {
                    text: Theme.icon("󰀦")
                    font.family: Theme.iconFontFor("󰀦")
                    font.pixelSize: Theme.fontSizeLarge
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
                    radius: Config.cornerRadius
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
                    radius: Config.cornerRadius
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

    EmptyState {
        visible: Display.monitors.length === 0
        glyph: "󰍹"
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

    // Shell UI Font Scale (shown in popup mode; in SettingsApp it lives in Appearance & Color)
    Divider { visible: !root.embeddedInSettings }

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
                radius: Config.cornerRadius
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
            glyph: "󰆓"
            label: "Save Layout"
            onClicked: Display.saveLayout()
        }

        Rectangle {
            visible: root.embeddedInSettings
            Layout.preferredWidth: 88
            Layout.preferredHeight: 32
            radius: Config.cornerRadius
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
            radius: Config.cornerRadius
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
