import QtQuick
import QtQuick.Layouts
import "../popups"
import ".."

// Right column of CaptureRecordModal: Audio source, Format, Framerate,
// Video Quality, Countdown timer, and Constant Frame Rate controls.
Flickable {
    id: opts

    property string audioMode: "none"
    property string customAudioSource: ""
    property var audioSources: []
    property int recordFps: 60
    property string recordFormat: "mp4"
    property string recordQuality: "high"
    property int countdownSecs: 3
    property bool constantFps: false

    signal audioModeSelected(string mode)
    signal customAudioSourceSelected(string src)
    signal formatSelected(string fmt)
    signal fpsSelected(int fps)
    signal qualitySelected(string quality)
    signal countdownSelected(int secs)
    signal constantFpsToggled()

    contentWidth: width
    contentHeight: settingsCol.implicitHeight + 28
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    ColumnLayout {
        id: settingsCol
        x: 14
        y: 14
        width: parent.width - 28
        spacing: 12

        // 1. Audio Source
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            opacity: opts.recordFormat === "gif" ? 0.45 : 1.0

            Text {
                text: opts.recordFormat === "gif" ? "AUDIO (DISABLED FOR GIF)" : "AUDIO"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
                font.letterSpacing: 0.6
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 5
                Repeater {
                    model: [
                        { id: "none",   label: "󰖁 Off" },
                        { id: "system", label: "󰕾 System" },
                        { id: "mic",    label: "󰍬 Mic" },
                        { id: "custom", label: "󰒓 Device" }
                    ]
                    delegate: Rectangle {
                        id: aChip
                        required property var modelData
                        readonly property bool sel: opts.audioMode === modelData.id
                        Layout.fillWidth: true
                        height: 28
                        radius: Config.cornerRadius
                        activeFocusOnTab: opts.recordFormat !== "gif"
                        color: sel ? Theme.primary : ((aM.containsMouse || activeFocus) ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.5))
                        border.width: activeFocus ? 2 : 1
                        border.color: activeFocus ? Theme.foreground : (sel ? Theme.primary : Theme.outline_variant)
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: "Audio " + modelData.label
                        Keys.onReturnPressed: (ev) => { if (opts.recordFormat !== "gif") opts.audioModeSelected(aChip.modelData.id); ev.accepted = true; }
                        Keys.onSpacePressed: (ev) => { if (opts.recordFormat !== "gif") opts.audioModeSelected(aChip.modelData.id); ev.accepted = true; }
                        Text {
                            anchors.centerIn: parent
                            text: aChip.modelData.label
                            color: aChip.sel ? Theme.on_primary : Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                            font.bold: aChip.sel
                        }
                        MouseArea {
                            id: aM
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: opts.recordFormat !== "gif"
                            cursorShape: Qt.PointingHandCursor
                            onClicked: opts.audioModeSelected(aChip.modelData.id)
                        }
                    }
                }
            }

            // Device picker when Custom audio source is chosen
            ColumnLayout {
                visible: opts.audioMode === "custom" && opts.recordFormat !== "gif"
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: opts.audioSources.slice(0, 5)
                    delegate: Rectangle {
                        id: srcRow
                        required property var modelData
                        readonly property bool sel: opts.customAudioSource === modelData.name
                        Layout.fillWidth: true
                        height: 26
                        radius: Config.cornerRadius
                        color: sel ? Theme.alpha(Theme.primary, 0.20) : Theme.alpha(Theme.surface_variant, 0.4)
                        border.width: 1
                        border.color: sel ? Theme.primary : Theme.outline_variant
                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            verticalAlignment: Text.AlignVCenter
                            text: srcRow.modelData.label
                            elide: Text.ElideRight
                            color: srcRow.sel ? Theme.primary : Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: srcRow.sel
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: opts.customAudioSourceSelected(srcRow.modelData.name)
                        }
                    }
                }
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

        // 2. Output Format
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            Text {
                text: "FORMAT"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
                font.letterSpacing: 0.6
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: [
                        { id: "mp4", label: "MP4" },
                        { id: "mkv", label: "MKV" },
                        { id: "gif", label: "GIF" }
                    ]
                    delegate: Rectangle {
                        id: fChip
                        required property var modelData
                        readonly property bool sel: opts.recordFormat === modelData.id
                        Layout.fillWidth: true
                        height: 28
                        radius: Config.cornerRadius
                        activeFocusOnTab: true
                        color: sel ? Theme.primary : ((fM.containsMouse || activeFocus) ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.5))
                        border.width: activeFocus ? 2 : 1
                        border.color: activeFocus ? Theme.foreground : (sel ? Theme.primary : Theme.outline_variant)
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: "Format " + modelData.label
                        Keys.onReturnPressed: (ev) => { opts.formatSelected(fChip.modelData.id); ev.accepted = true; }
                        Keys.onSpacePressed: (ev) => { opts.formatSelected(fChip.modelData.id); ev.accepted = true; }
                        Text {
                            anchors.centerIn: parent
                            text: fChip.modelData.label
                            color: fChip.sel ? Theme.on_primary : Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                            font.bold: fChip.sel
                        }
                        MouseArea {
                            id: fM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: opts.formatSelected(fChip.modelData.id)
                        }
                    }
                }
            }
        }

        // 3. Framerate
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            Text {
                text: "FRAMERATE"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
                font.letterSpacing: 0.6
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: [
                        { val: 60, label: "60 fps" },
                        { val: 30, label: "30 fps" },
                        { val: 0,  label: "Auto" }
                    ]
                    delegate: Rectangle {
                        id: rChip
                        required property var modelData
                        readonly property bool sel: opts.recordFps === modelData.val
                        Layout.fillWidth: true
                        height: 28
                        radius: Config.cornerRadius
                        activeFocusOnTab: true
                        color: sel ? Theme.primary : ((rM.containsMouse || activeFocus) ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.5))
                        border.width: activeFocus ? 2 : 1
                        border.color: activeFocus ? Theme.foreground : (sel ? Theme.primary : Theme.outline_variant)
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: "Framerate " + modelData.label
                        Keys.onReturnPressed: (ev) => { opts.fpsSelected(rChip.modelData.val); ev.accepted = true; }
                        Keys.onSpacePressed: (ev) => { opts.fpsSelected(rChip.modelData.val); ev.accepted = true; }
                        Text {
                            anchors.centerIn: parent
                            text: rChip.modelData.label
                            color: rChip.sel ? Theme.on_primary : Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                            font.bold: rChip.sel
                        }
                        MouseArea {
                            id: rM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: opts.fpsSelected(rChip.modelData.val)
                        }
                    }
                }
            }
        }

        // 4. Video Quality
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            opacity: opts.recordFormat === "gif" ? 0.45 : 1.0
            Text {
                text: "QUALITY"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
                font.letterSpacing: 0.6
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: [
                        { id: "standard", label: "Standard" },
                        { id: "high",     label: "High" },
                        { id: "lossless", label: "Lossless" }
                    ]
                    delegate: Rectangle {
                        id: qChip
                        required property var modelData
                        readonly property bool sel: opts.recordQuality === modelData.id
                        Layout.fillWidth: true
                        height: 28
                        radius: Config.cornerRadius
                        activeFocusOnTab: opts.recordFormat !== "gif"
                        color: sel ? Theme.primary : ((qM.containsMouse || activeFocus) ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.5))
                        border.width: activeFocus ? 2 : 1
                        border.color: activeFocus ? Theme.foreground : (sel ? Theme.primary : Theme.outline_variant)
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: "Quality " + modelData.label
                        Keys.onReturnPressed: (ev) => { if (opts.recordFormat !== "gif") opts.qualitySelected(qChip.modelData.id); ev.accepted = true; }
                        Keys.onSpacePressed: (ev) => { if (opts.recordFormat !== "gif") opts.qualitySelected(qChip.modelData.id); ev.accepted = true; }
                        Text {
                            anchors.centerIn: parent
                            text: qChip.modelData.label
                            color: qChip.sel ? Theme.on_primary : Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                            font.bold: qChip.sel
                        }
                        MouseArea {
                            id: qM
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: opts.recordFormat !== "gif"
                            cursorShape: Qt.PointingHandCursor
                            onClicked: opts.qualitySelected(qChip.modelData.id)
                        }
                    }
                }
            }
        }

        // 5. Countdown Timer (displays in Bar Pill)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            Text {
                text: "COUNTDOWN (BAR PILL)"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
                font.letterSpacing: 0.6
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: [
                        { val: 0, label: "Off" },
                        { val: 3, label: "3s" },
                        { val: 5, label: "5s" }
                    ]
                    delegate: Rectangle {
                        id: cdChip
                        required property var modelData
                        readonly property bool sel: opts.countdownSecs === modelData.val
                        Layout.fillWidth: true
                        height: 28
                        radius: Config.cornerRadius
                        activeFocusOnTab: true
                        color: sel ? Theme.primary : ((cdM.containsMouse || activeFocus) ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.5))
                        border.width: activeFocus ? 2 : 1
                        border.color: activeFocus ? Theme.foreground : (sel ? Theme.primary : Theme.outline_variant)
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: "Countdown " + modelData.label
                        Keys.onReturnPressed: (ev) => { opts.countdownSelected(cdChip.modelData.val); ev.accepted = true; }
                        Keys.onSpacePressed: (ev) => { opts.countdownSelected(cdChip.modelData.val); ev.accepted = true; }
                        Text {
                            anchors.centerIn: parent
                            text: cdChip.modelData.label
                            color: cdChip.sel ? Theme.on_primary : Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                            font.bold: cdChip.sel
                        }
                        MouseArea {
                            id: cdM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: opts.countdownSelected(cdChip.modelData.val)
                        }
                    }
                }
            }
        }

        // 6. Constant Frame Rate (--no-damage)
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    text: "Constant frame rate"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
                Text {
                    text: "Record continuous frames even when static"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                }
            }
            ToggleSwitch {
                checked: opts.constantFps
                onToggled: opts.constantFpsToggled()
            }
        }
    }
}
