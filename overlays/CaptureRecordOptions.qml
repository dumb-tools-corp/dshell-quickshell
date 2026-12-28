import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../m3"
import ".."

// Right column of CaptureRecordModal: Audio source, Format, Framerate (including Constant),
// Video Quality, and Countdown timer controls.
Flickable {
    id: opts

    property string audioMode: "system"
    property string customAudioSource: ""
    property var audioSources: []
    property int recordFps: 30
    property string recordFormat: "mp4"
    property string recordQuality: "high"
    property int countdownSecs: 3
    property bool constantFps: false
    property var previewScreen: null
    property var customRegion: null
    property bool isDefaultMonitor: true
    property bool monitorDialogOpen: false

    signal selectMonitorRequested()
    signal pickRegionRequested()
    signal audioModeSelected(string mode)
    signal customAudioSourceSelected(string src)
    signal formatSelected(string fmt)
    signal framerateModeSelected(int fps, bool constant)
    signal qualitySelected(string quality)
    signal countdownSelected(int secs)

    contentWidth: width
    contentHeight: settingsCol.implicitHeight + 32
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    ScrollBar.vertical: M3ScrollBar {}

    ColumnLayout {
        id: settingsCol
        x: 16
        y: 16
        width: parent.width - 32
        spacing: 14

        // 1. Audio Source
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 7
            opacity: opts.recordFormat === "gif" ? 0.45 : 1.0

            Text {
                text: opts.recordFormat === "gif" ? "AUDIO (DISABLED FOR GIF)" : "AUDIO"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.7
            }

            M3ConnectedButtonGroup {
                Layout.fillWidth: true
                fillWidth: true
                showCheckIcon: false
                buttonHeight: 32
                horizontalPadding: 7
                enabled: opts.recordFormat !== "gif"
                currentValue: opts.audioMode
                options: [
                    { id: "system", label: "System", icon: "volume_up" },
                    { id: "mic",    label: "Mic",    icon: "mic" },
                    { id: "custom", label: "Device", icon: "tune" },
                    { id: "none",   label: "Off",    icon: "volume_off" }
                ]
                onSelected: (val) => opts.audioModeSelected(String(val))
            }

            // Device picker when Custom audio source is chosen
            ColumnLayout {
                visible: opts.audioMode === "custom" && opts.recordFormat !== "gif"
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: opts.audioSources
                    delegate: Rectangle {
                        id: srcRow
                        required property var modelData
                        readonly property bool sel: opts.customAudioSource === modelData.name
                        Layout.fillWidth: true
                        height: 30
                        radius: Theme.controlRadius
                        color: sel
                            ? Theme.primaryContainer
                            : (srcM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow)
                        border.width: 1
                        border.color: sel ? Theme.primary : Theme.popupBorderColor

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 7

                            M3Icon {
                                icon: srcRow.modelData.isMonitor ? "speaker" : "mic"
                                size: Theme.sf(13)
                                color: srcRow.sel ? Theme.primary : Theme.on_surface_variant
                            }

                            Text {
                                Layout.fillWidth: true
                                text: srcRow.modelData.label
                                elide: Text.ElideRight
                                color: srcRow.sel ? Theme.on_primary_container : Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                font.weight: srcRow.sel ? Font.DemiBold : Font.Normal
                            }
                        }

                        MouseArea {
                            id: srcM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: opts.customAudioSourceSelected(srcRow.modelData.name)
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Theme.alpha(Theme.outline_variant, 0.55)
        }

        // 2. Output Format
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 7

            Text {
                text: "FORMAT"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.7
            }

            M3ConnectedButtonGroup {
                Layout.fillWidth: true
                fillWidth: true
                showCheckIcon: false
                buttonHeight: 32
                horizontalPadding: 10
                currentValue: opts.recordFormat
                options: [
                    { id: "mp4", label: "MP4" },
                    { id: "mkv", label: "MKV" },
                    { id: "gif", label: "GIF" }
                ]
                onSelected: (val) => opts.formatSelected(String(val))
            }
        }

        // 3. Framerate (Constant is an option directly inside the selector)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 7

            Text {
                text: "FRAMERATE"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.7
            }

            M3ConnectedButtonGroup {
                Layout.fillWidth: true
                fillWidth: true
                showCheckIcon: false
                buttonHeight: 32
                horizontalPadding: 7
                currentValue: opts.constantFps ? "constant" : String(opts.recordFps)
                options: [
                    { id: "30",       label: "30 fps" },
                    { id: "60",       label: "60 fps" },
                    { id: "constant", label: "Constant" },
                    { id: "0",        label: "Auto" }
                ]
                onSelected: (val) => {
                    const key = String(val);
                    if (key === "constant") {
                        opts.framerateModeSelected(30, true);
                    } else {
                        opts.framerateModeSelected(Number(key), false);
                    }
                }
            }

            Text {
                visible: opts.constantFps
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: "Records continuous 30 fps frames even when the screen is static."
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
            }
        }

        // 4. Video Quality
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 7
            opacity: opts.recordFormat === "gif" ? 0.45 : 1.0

            Text {
                text: "QUALITY"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.7
            }

            M3ConnectedButtonGroup {
                Layout.fillWidth: true
                fillWidth: true
                showCheckIcon: false
                buttonHeight: 32
                horizontalPadding: 8
                enabled: opts.recordFormat !== "gif"
                currentValue: opts.recordQuality
                options: [
                    { id: "standard", label: "Standard" },
                    { id: "high",     label: "High" },
                    { id: "lossless", label: "Lossless" }
                ]
                onSelected: (val) => opts.qualitySelected(String(val))
            }
        }

        // 5. Countdown Timer (displays in Bar Pill)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 7

            Text {
                text: "COUNTDOWN"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.7
            }

            M3ConnectedButtonGroup {
                Layout.fillWidth: true
                fillWidth: true
                showCheckIcon: false
                buttonHeight: 32
                horizontalPadding: 10
                currentValue: String(opts.countdownSecs)
                options: [
                    { id: "0", label: "Off" },
                    { id: "3", label: "3s" },
                    { id: "5", label: "5s" }
                ]
                onSelected: (val) => opts.countdownSelected(Number(val))
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Theme.alpha(Theme.outline_variant, 0.55)
        }

        // 6. Capture Area (Monitor & Region)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 7

            Text {
                text: "CAPTURE AREA"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.7
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                M3Chip {
                    Layout.fillWidth: true
                    variant: "suggestion"
                    icon: "monitor"
                    label: opts.monitorDialogOpen
                        ? "Select Monitor"
                        : (opts.isDefaultMonitor
                            ? "Recording default monitor"
                            : ("Recording " + (opts.previewScreen ? opts.previewScreen.name : "monitor")))
                    chipHeight: 32
                    selected: !opts.customRegion
                    onClicked: opts.selectMonitorRequested()
                }

                M3Chip {
                    Layout.fillWidth: true
                    variant: "suggestion"
                    icon: "crop_free"
                    label: opts.customRegion
                        ? ("Region (" + opts.customRegion.w + "×" + opts.customRegion.h + ")")
                        : "Select Region…"
                    chipHeight: 32
                    selected: !!opts.customRegion
                    onClicked: opts.pickRegionRequested()
                }
            }
        }
    }
}
