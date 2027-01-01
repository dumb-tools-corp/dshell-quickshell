import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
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

    ScrollBar.vertical: BaseScrollBar {}

    // Inline connected segment group with smooth sliding active pill
    component ExpressiveSegGroup: Rectangle {
        id: segGroup
        property var options: []
        property string currentValue: ""
        property int buttonHeight: 34
        signal selected(string value)

        readonly property int activeIndex: {
            const list = segGroup.options || [];
            for (let i = 0; i < list.length; i++) {
                if (String(segGroup.currentValue) === String(list[i].id || "")) return i;
            }
            return -1;
        }
        property Item _activeBtn: null
        property bool _animatePill: false

        function _syncActiveBtn(allowAnimate) {
            const idx = segGroup.activeIndex;
            const nextItem = (idx >= 0 && idx < segRep.count) ? segRep.itemAt(idx) : null;
            const prevItem = segGroup._activeBtn;
            segGroup._animatePill = !!allowAnimate
                && segGroup.visible
                && !Config.reducedMotion
                && prevItem !== null
                && nextItem !== null
                && prevItem !== nextItem
                && prevItem.width > 0
                && nextItem.width > 0;
            segGroup._activeBtn = nextItem;
        }

        onActiveIndexChanged: segGroup._syncActiveBtn(true)
        onVisibleChanged: {
            if (!visible) segGroup._animatePill = false;
            else segGroup._syncActiveBtn(false);
        }
        Component.onCompleted: segGroup._syncActiveBtn(false)

        Layout.fillWidth: true
        implicitHeight: buttonHeight
        radius: Theme.controlRadius
        color: Theme.surfaceContainerHigh
        clip: true

        Rectangle {
            visible: segGroup._activeBtn !== null && segGroup._activeBtn.width > 0
            x: segGroup._activeBtn ? (segGroup._activeBtn.x + 2) : 2
            y: 2
            width: segGroup._activeBtn ? segGroup._activeBtn.width : 0
            height: parent.height - 4
            radius: Theme.controlRadius
            color: Theme.primary

            Behavior on x {
                enabled: segGroup._animatePill
                NumberAnimation { duration: Theme.durationNormal; easing.type: Theme.easingDecelerate }
            }
            Behavior on width {
                enabled: segGroup._animatePill
                NumberAnimation { duration: Theme.durationNormal; easing.type: Theme.easingDecelerate }
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 2
            spacing: 2

            Repeater {
                id: segRep
                model: segGroup.options
                onItemAdded: (index, item) => {
                    if (index === segGroup.activeIndex) {
                        segGroup._animatePill = false;
                        segGroup._activeBtn = item;
                    } else {
                        segGroup._syncActiveBtn(false);
                    }
                }
                onItemRemoved: (index, item) => {
                    if (segGroup._activeBtn === item) {
                        segGroup._animatePill = false;
                        segGroup._activeBtn = null;
                    }
                    segGroup._syncActiveBtn(false);
                }
                delegate: Rectangle {
                    id: segBtn
                    required property var modelData
                    required property int index
                    readonly property string val: String(modelData.id || "")
                    readonly property string lbl: String(modelData.label || "")
                    readonly property string icn: modelData.icon ? String(modelData.icon) : ""
                    readonly property bool active: segGroup.currentValue === val
                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    Layout.fillHeight: true
                    radius: Theme.controlRadius
                    color: (!active && segBtnM.containsMouse && segGroup.enabled)
                        ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.08 : 0.06)
                        : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
                    Accessible.role: Accessible.RadioButton
                    Accessible.checked: active
                    Accessible.name: lbl

                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        BaseIcon {
                            visible: segBtn.icn.length > 0
                            anchors.verticalCenter: parent.verticalCenter
                            icon: segBtn.icn
                            size: Theme.sf(13)
                            color: segBtn.active ? Theme.on_primary : Theme.on_surface_variant
                            Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: segBtn.lbl
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.weight: segBtn.active ? Font.DemiBold : Font.Medium
                            color: segBtn.active ? Theme.on_primary : Theme.on_surface
                            Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
                        }
                    }

                    MouseArea {
                        id: segBtnM
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: segGroup.enabled
                        cursorShape: segGroup.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: segGroup.selected(segBtn.val)
                    }
                }
            }
        }
    }

    ColumnLayout {
        id: settingsCol
        x: 18
        y: 16
        width: parent.width - 36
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

            ExpressiveSegGroup {
                enabled: opts.recordFormat !== "gif"
                currentValue: opts.audioMode
                options: [
                    { id: "system", label: "System", icon: "volume-2" },
                    { id: "mic",    label: "Mic",    icon: "mic" },
                    { id: "custom", label: "Device", icon: "sliders-horizontal" },
                    { id: "none",   label: "Off",    icon: "volume-x" }
                ]
                onSelected: (val) => opts.audioModeSelected(val)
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
                        height: 34
                        radius: Theme.windowRounding
                        color: sel
                            ? Theme.primary
                            : (srcM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                        Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 8

                            BaseIcon {
                                icon: srcRow.modelData.isMonitor ? "speaker" : "mic"
                                size: Theme.sf(13)
                                color: srcRow.sel ? Theme.on_primary : Theme.on_surface_variant
                            }

                            Text {
                                Layout.fillWidth: true
                                text: srcRow.modelData.label
                                elide: Text.ElideRight
                                color: srcRow.sel ? Theme.on_primary : Theme.on_surface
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
            color: Theme.alpha(Theme.outline_variant, 0.35)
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

            ExpressiveSegGroup {
                currentValue: opts.recordFormat
                options: [
                    { id: "mp4", label: "MP4" },
                    { id: "mkv", label: "MKV" },
                    { id: "gif", label: "GIF" }
                ]
                onSelected: (val) => opts.formatSelected(val)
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

            ExpressiveSegGroup {
                currentValue: opts.constantFps ? "constant" : String(opts.recordFps)
                options: [
                    { id: "30",       label: "30 fps" },
                    { id: "60",       label: "60 fps" },
                    { id: "constant", label: "Constant" },
                    { id: "0",        label: "Auto" }
                ]
                onSelected: (val) => {
                    if (val === "constant") {
                        opts.framerateModeSelected(30, true);
                    } else {
                        opts.framerateModeSelected(Number(val), false);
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

            ExpressiveSegGroup {
                enabled: opts.recordFormat !== "gif"
                currentValue: opts.recordQuality
                options: [
                    { id: "standard", label: "Standard" },
                    { id: "high",     label: "High" },
                    { id: "lossless", label: "Lossless" }
                ]
                onSelected: (val) => opts.qualitySelected(val)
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

            ExpressiveSegGroup {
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
            color: Theme.alpha(Theme.outline_variant, 0.35)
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

                // Monitor selector pill
                Rectangle {
                    readonly property bool sel: !opts.customRegion
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    radius: Theme.windowRounding
                    color: sel
                        ? Theme.primary
                        : (monAreaM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 8
                        BaseIcon {
                            icon: "monitor"
                            size: Theme.sf(15)
                            color: parent.parent.sel ? Theme.on_primary : Theme.on_surface_variant
                        }
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: opts.monitorDialogOpen
                                ? "Select Monitor"
                                : (opts.isDefaultMonitor
                                    ? "Recording default monitor"
                                    : ("Recording " + (opts.previewScreen ? opts.previewScreen.name : "monitor")))
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: parent.parent.sel ? Font.DemiBold : Font.Medium
                            color: parent.parent.sel ? Theme.on_primary : Theme.on_surface
                        }
                    }
                    MouseArea {
                        id: monAreaM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: opts.selectMonitorRequested()
                    }
                }

                // Region selector pill
                Rectangle {
                    readonly property bool sel: !!opts.customRegion
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    radius: Theme.windowRounding
                    color: sel
                        ? Theme.primary
                        : (regAreaM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 8
                        BaseIcon {
                            icon: "crop"
                            size: Theme.sf(15)
                            color: parent.parent.sel ? Theme.on_primary : Theme.on_surface_variant
                        }
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: opts.customRegion
                                ? ("Region (" + opts.customRegion.w + "×" + opts.customRegion.h + ")")
                                : "Select Region…"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: parent.parent.sel ? Font.DemiBold : Font.Medium
                            color: parent.parent.sel ? Theme.on_primary : Theme.on_surface
                        }
                    }
                    MouseArea {
                        id: regAreaM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: opts.pickRegionRequested()
                    }
                }
            }
        }
    }
}
