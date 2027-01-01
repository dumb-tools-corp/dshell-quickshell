import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

// Interactive multi-monitor freeze-frame region / window / color selector overlay
// extracted from CaptureStudio.qml.
Variants {
    id: selectorRoot
    required property var studio
    model: Quickshell.screens

    PanelWindow {
        id: capWin
        required property var modelData
        screen: modelData
        readonly property string monName: modelData && modelData.name ? String(modelData.name) : ""
        readonly property var monInfo: selectorRoot.studio ? selectorRoot.studio.monitorInfoFor(modelData) : null
        readonly property var monWindows: (monInfo && Array.isArray(monInfo.windows)) ? monInfo.windows : []
        readonly property string monFreezePath: (monInfo && monInfo.freezePath)
            ? String(monInfo.freezePath)
            : (selectorRoot.studio ? selectorRoot.studio.freezePath : "")
        readonly property bool isActiveMonitor: selectorRoot.studio && selectorRoot.studio.activeHoverMonitor.length > 0
            ? (selectorRoot.studio.activeHoverMonitor === monName)
            : (selectorRoot.studio && selectorRoot.studio.targetScreen
                ? (modelData && modelData.name === selectorRoot.studio.targetScreen.name)
                : (Quickshell.screens.length > 0 && modelData === Quickshell.screens[0]))

        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-capture"
        WlrLayershell.keyboardFocus: capWin.isActiveMonitor ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        property bool dragging: false
        property bool fullscreenTarget: false
        property bool optionsOpen: false
        property bool recordSettingsOpen: false
        property real startX: 0
        property real startY: 0
        property real curX: 0
        property real curY: 0
        property real mouseX: -1
        property real mouseY: -1
        property var hoveredWin: null

        readonly property real selX: dragging ? Math.min(startX, curX) : (hoveredWin ? hoveredWin.x : 0)
        readonly property real selY: dragging ? Math.min(startY, curY) : (hoveredWin ? hoveredWin.y : 0)
        readonly property real selW: dragging ? Math.abs(curX - startX) : (hoveredWin ? hoveredWin.w : 0)
        readonly property real selH: dragging ? Math.abs(curY - startY) : (hoveredWin ? hoveredWin.h : 0)
        readonly property bool hasSelection: (dragging && selW >= 6 && selH >= 6)
                                          || (!dragging && hoveredWin !== null)

        function hitTestWindow(mx, my) {
            if (!selectorRoot.studio || selectorRoot.studio.captureMode === "region") return null;
            const wins = capWin.monWindows;
            for (let i = 0; i < wins.length; i++) {
                const w = wins[i];
                if (mx >= w.x && mx <= w.x + w.w && my >= w.y && my <= w.y + w.h) {
                    return w;
                }
            }
            return null;
        }

        FocusScope {
            id: capKeyScope
            anchors.fill: parent
            focus: capWin.isActiveMonitor
            Component.onCompleted: if (capWin.isActiveMonitor) Qt.callLater(() => capKeyScope.forceActiveFocus())
            Connections {
                target: capWin
                function onIsActiveMonitorChanged() {
                    if (capWin.isActiveMonitor) Qt.callLater(() => capKeyScope.forceActiveFocus());
                }
            }

            Keys.onPressed: (ev) => {
                const st = selectorRoot.studio;
                if (!st) return;
                if (ev.key === Qt.Key_Escape) {
                    st.overlayOpen = false;
                    ev.accepted = true;
                } else if (ev.key === Qt.Key_Tab || ev.key === Qt.Key_Backtab) {
                    const modes = ["smart", "scroll", "color"];
                    const curMode = (st.captureMode === "region" || st.captureMode === "window")
                        ? "smart" : st.captureMode;
                    const idx = modes.indexOf(curMode);
                    const step = (ev.key === Qt.Key_Backtab || (ev.modifiers & Qt.ShiftModifier)) ? -1 : 1;
                    st.captureMode = modes[(idx >= 0 ? idx + step + modes.length : 0) % modes.length];
                    ev.accepted = true;
                } else if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_A) {
                    st.commitSelection(0, 0, capWin.width, capWin.height, capWin.monInfo);
                    ev.accepted = true;
                } else if (ev.key === Qt.Key_1) {
                    st.captureMode = "smart";
                    ev.accepted = true;
                } else if (ev.key === Qt.Key_2 || ev.key === Qt.Key_S) {
                    st.captureMode = "scroll";
                    ev.accepted = true;
                } else if (ev.key === Qt.Key_3 || ev.key === Qt.Key_R) {
                    capWin.optionsOpen = false;
                    capWin.recordSettingsOpen = false;
                    st.quickStartRecording(capWin.monInfo, null);
                    ev.accepted = true;
                } else if (ev.key === Qt.Key_4 || ev.key === Qt.Key_C) {
                    st.captureMode = "color";
                    ev.accepted = true;
                } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                    st.commitSelection(0, 0, capWin.width, capWin.height, capWin.monInfo);
                    ev.accepted = true;
                }
            }

            // Per-monitor frozen background
            Image {
                anchors.fill: parent
                source: (selectorRoot.studio && selectorRoot.studio.freezeSeq > 0 && capWin.monFreezePath.length > 0)
                    ? ("file://" + capWin.monFreezePath + "?s=" + selectorRoot.studio.freezeSeq)
                    : ""
                sourceSize: (capWin.width > 0 && capWin.height > 0)
                    ? Qt.size(Math.round(capWin.width * Math.max(1, capWin.monInfo ? Number(capWin.monInfo.scale || 1) : 1)),
                              Math.round(capWin.height * Math.max(1, capWin.monInfo ? Number(capWin.monInfo.scale || 1) : 1)))
                    : undefined
                cache: false
                fillMode: Image.Stretch
                smooth: false
            }

            // 4-rect dim scrim leaving the active selection crystal-clear (un-dimmed in Color Picker mode)
            Item {
                anchors.fill: parent
                visible: capWin.hasSelection && (!selectorRoot.studio || selectorRoot.studio.captureMode !== "color")
                Rectangle { x: 0; y: 0; width: parent.width; height: Math.max(0, capWin.selY); color: Qt.rgba(0, 0, 0, 0.48) }
                Rectangle { x: 0; y: capWin.selY + capWin.selH; width: parent.width; height: Math.max(0, parent.height - (capWin.selY + capWin.selH)); color: Qt.rgba(0, 0, 0, 0.48) }
                Rectangle { x: 0; y: capWin.selY; width: Math.max(0, capWin.selX); height: capWin.selH; color: Qt.rgba(0, 0, 0, 0.48) }
                Rectangle { x: capWin.selX + capWin.selW; y: capWin.selY; width: Math.max(0, parent.width - (capWin.selX + capWin.selW)); height: capWin.selH; color: Qt.rgba(0, 0, 0, 0.48) }
            }
            Rectangle {
                anchors.fill: parent
                visible: !capWin.hasSelection && (!selectorRoot.studio || selectorRoot.studio.captureMode !== "color")
                color: Qt.rgba(0, 0, 0, 0.36)
            }

            // Crosshair guides while positioning
            Rectangle {
                visible: capWin.mouseX >= 0 && !capWin.dragging
                x: capWin.mouseX; y: 0; width: 1; height: parent.height
                color: Theme.alpha(Theme.primary, 0.45)
            }
            Rectangle {
                visible: capWin.mouseY >= 0 && !capWin.dragging
                x: 0; y: capWin.mouseY; width: parent.width; height: 1
                color: Theme.alpha(Theme.primary, 0.45)
            }

            // Crisp selection outline + dimension badge
            Rectangle {
                visible: capWin.hasSelection && (!selectorRoot.studio || selectorRoot.studio.captureMode !== "color")
                x: capWin.selX
                y: capWin.selY
                width: capWin.selW
                height: capWin.selH
                color: "transparent"
                border.width: 2
                border.color: (selectorRoot.studio && (selectorRoot.studio.captureMode === "record" || selectorRoot.studio.captureMode === "recordRegion"))
                    ? Theme.error
                    : (selectorRoot.studio && selectorRoot.studio.captureMode === "scroll" ? Theme.warning : Theme.primary)

                Rectangle {
                    x: 0
                    y: (capWin.selY > 30) ? -28 : 6
                    width: dimLbl.implicitWidth + 16
                    height: 22
                    radius: Theme.windowRounding
                    color: Theme.alpha(Theme.surface, 0.94)
                    border.width: 1
                    border.color: parent.border.color

                    Text {
                        id: dimLbl
                        anchors.centerIn: parent
                        text: {
                            const sz = Math.round(capWin.selW) + " × " + Math.round(capWin.selH);
                            if (!capWin.dragging && capWin.hoveredWin) {
                                return sz + "  ·  " + String(capWin.hoveredWin.title).slice(0, 32);
                            }
                            return sz;
                        }
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                    }
                }
            }

            // Pointer selection area
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.CrossCursor

                onEntered: {
                    if (selectorRoot.studio && capWin.monName) selectorRoot.studio.activeHoverMonitor = capWin.monName;
                }

                onExited: {
                    capWin.mouseX = -1;
                    capWin.mouseY = -1;
                    if (!capWin.dragging) capWin.hoveredWin = null;
                }

                onPositionChanged: (m) => {
                    if (selectorRoot.studio && capWin.monName && selectorRoot.studio.activeHoverMonitor !== capWin.monName) {
                        selectorRoot.studio.activeHoverMonitor = capWin.monName;
                    }
                    capWin.mouseX = m.x;
                    capWin.mouseY = m.y;
                    if (capWin.dragging) {
                        capWin.curX = m.x;
                        capWin.curY = m.y;
                    } else {
                        capWin.hoveredWin = capWin.hitTestWindow(m.x, m.y);
                    }
                }

                onPressed: (m) => {
                    const st = selectorRoot.studio;
                    if (!st) return;
                    if (capWin.monName) st.activeHoverMonitor = capWin.monName;
                    if (m.button === Qt.RightButton) {
                        st.overlayOpen = false;
                        return;
                    }
                    if (st.captureMode === "color") {
                        st.pickColorAt(m.x, m.y, capWin.monInfo);
                        return;
                    }
                    capWin.dragging = true;
                    capWin.startX = m.x;
                    capWin.startY = m.y;
                    capWin.curX = m.x;
                    capWin.curY = m.y;
                }

                onReleased: (m) => {
                    const st = selectorRoot.studio;
                    if (!st || m.button !== Qt.LeftButton || !capWin.dragging) return;
                    capWin.dragging = false;
                    const dx = Math.abs(m.x - capWin.startX);
                    const dy = Math.abs(m.y - capWin.startY);

                    if (dx >= 10 && dy >= 10) {
                        st.commitSelection(
                            Math.min(capWin.startX, m.x),
                            Math.min(capWin.startY, m.y),
                            dx, dy,
                            capWin.monInfo
                        );
                    } else {
                        const win = capWin.hitTestWindow(m.x, m.y);
                        if (win) {
                            st.commitSelection(win.x, win.y, win.w, win.h, capWin.monInfo);
                        } else {
                            st.commitSelection(0, 0, capWin.width, capWin.height, capWin.monInfo);
                        }
                    }
                }
            }

            // Compact inline Recording Settings popover anchored above the Record split button
            Rectangle {
                id: recordSettingsPopover
                visible: capWin.isActiveMonitor && capWin.recordSettingsOpen && !capWin.dragging
                anchors.bottom: hudBar.top
                anchors.bottomMargin: 8
                anchors.right: hudBar.right
                width: 316
                height: recPopCol.implicitHeight + 24
                radius: Theme.popupRadius
                color: Theme.alpha(Theme.surfaceContainer, 0.97)
                border.width: Theme.popupBorderWidth
                border.color: Theme.popupBorderColor
                z: 22

                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    id: recPopCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    spacing: 10

                    // Header + Full Studio link
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        BaseIcon {
                            Layout.alignment: Qt.AlignVCenter
                            icon: "disc"
                            size: Theme.sf(14)
                            color: Theme.error
                        }

                        Text {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            text: "Recording Settings"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.DemiBold
                            color: Theme.fg1
                        }

                        Rectangle {
                            implicitWidth: studioLbl.implicitWidth + 14
                            implicitHeight: 24
                            radius: Theme.controlRadius
                            color: studioBtnM.containsMouse ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.12 : 0.08) : Theme.alpha(Theme.fg1, Theme.isDark ? 0.06 : 0.04)
                            Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                            Text {
                                id: studioLbl
                                anchors.centerIn: parent
                                text: "Full Studio…"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                font.weight: Font.Medium
                                color: studioBtnM.containsMouse ? Theme.fg1 : Theme.fg2
                            }

                            MouseArea {
                                id: studioBtnM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    capWin.recordSettingsOpen = false;
                                    if (selectorRoot.studio) selectorRoot.studio.openRecordModal();
                                }
                            }
                        }
                    }

                    // Audio row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        opacity: (selectorRoot.studio && selectorRoot.studio.recordFormat === "gif") ? 0.45 : 1.0

                        Text {
                            Layout.preferredWidth: 64
                            text: "Audio"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(11)
                            color: Theme.fg3
                        }

                        BaseConnectedButtonGroup {
                            Layout.fillWidth: true
                            fillWidth: true
                            showCheckIcon: false
                            buttonHeight: 28
                            horizontalPadding: 6
                            enabled: !(selectorRoot.studio && selectorRoot.studio.recordFormat === "gif")
                            currentValue: selectorRoot.studio ? selectorRoot.studio.audioMode : "system"
                            options: [
                                { id: "system", label: "System" },
                                { id: "mic",    label: "Mic" },
                                { id: "none",   label: "Off" }
                            ]
                            onSelected: (v) => { if (selectorRoot.studio) selectorRoot.studio.audioMode = String(v); }
                        }
                    }

                    // Format row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.preferredWidth: 64
                            text: "Format"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(11)
                            color: Theme.fg3
                        }

                        BaseConnectedButtonGroup {
                            Layout.fillWidth: true
                            fillWidth: true
                            showCheckIcon: false
                            buttonHeight: 28
                            horizontalPadding: 6
                            currentValue: selectorRoot.studio ? selectorRoot.studio.recordFormat : "mp4"
                            options: [
                                { id: "mp4", label: "MP4" },
                                { id: "mkv", label: "MKV" },
                                { id: "gif", label: "GIF" }
                            ]
                            onSelected: (v) => { if (selectorRoot.studio) selectorRoot.studio.recordFormat = String(v); }
                        }
                    }

                    // Framerate row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.preferredWidth: 64
                            text: "Framerate"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(11)
                            color: Theme.fg3
                        }

                        BaseConnectedButtonGroup {
                            Layout.fillWidth: true
                            fillWidth: true
                            showCheckIcon: false
                            buttonHeight: 28
                            horizontalPadding: 6
                            currentValue: selectorRoot.studio ? String(selectorRoot.studio.recordFps) : "30"
                            options: [
                                { id: "30", label: "30 fps" },
                                { id: "60", label: "60 fps" },
                                { id: "0",  label: "Auto" }
                            ]
                            onSelected: (v) => {
                                if (selectorRoot.studio) {
                                    selectorRoot.studio.recordFps = Number(v);
                                    selectorRoot.studio.recordConstantFps = false;
                                }
                            }
                        }
                    }

                    // Countdown row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.preferredWidth: 64
                            text: "Countdown"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(11)
                            color: Theme.fg3
                        }

                        BaseConnectedButtonGroup {
                            Layout.fillWidth: true
                            fillWidth: true
                            showCheckIcon: false
                            buttonHeight: 28
                            horizontalPadding: 6
                            currentValue: selectorRoot.studio ? String(selectorRoot.studio.recordCountdownSecs) : "3"
                            options: [
                                { id: "0", label: "Off" },
                                { id: "3", label: "3s" },
                                { id: "5", label: "5s" }
                            ]
                            onSelected: (v) => { if (selectorRoot.studio) selectorRoot.studio.recordCountdownSecs = Number(v); }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.08 : 0.07)
                    }

                    // Quick start actions
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 0
                            implicitHeight: 30
                            radius: Theme.controlRadius
                            color: pickRegM.containsMouse ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.12 : 0.08) : Theme.alpha(Theme.fg1, Theme.isDark ? 0.06 : 0.04)
                            Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                            Row {
                                anchors.centerIn: parent
                                spacing: 5
                                BaseIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: "crop"
                                    size: Theme.sf(13)
                                    color: pickRegM.containsMouse ? Theme.fg1 : Theme.fg2
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Record Region"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(11)
                                    font.weight: Font.Medium
                                    color: pickRegM.containsMouse ? Theme.fg1 : Theme.fg2
                                }
                            }

                            MouseArea {
                                id: pickRegM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    capWin.recordSettingsOpen = false;
                                    capWin.optionsOpen = false;
                                    if (selectorRoot.studio) {
                                        selectorRoot.studio.recordRegionImmediate = true;
                                        selectorRoot.studio.captureMode = "recordRegion";
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 0
                            implicitHeight: 30
                            radius: Theme.controlRadius
                            color: startNowM.pressed ? Theme.mix(Theme.error, Theme.bg3, 0.2) : (startNowM.containsMouse ? Theme.mix(Theme.error, Theme.fg1, 0.12) : Theme.error)
                            Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                            Row {
                                anchors.centerIn: parent
                                spacing: 5
                                BaseIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: "disc"
                                    size: Theme.sf(13)
                                    color: Theme.on_error
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Start Recording"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(11)
                                    font.weight: Font.DemiBold
                                    color: Theme.on_error
                                }
                            }

                            MouseArea {
                                id: startNowM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    capWin.recordSettingsOpen = false;
                                    capWin.optionsOpen = false;
                                    if (selectorRoot.studio) selectorRoot.studio.quickStartRecording(capWin.monInfo, null);
                                }
                            }
                        }
                    }
                }
            }

            // Floating options popover above the gear button
            // (houses Scroll Capture & Color Picker so the main toolbar stays minimal)
            Rectangle {
                id: optionsPopover
                visible: capWin.isActiveMonitor && capWin.optionsOpen && !capWin.dragging
                anchors.bottom: hudBar.top
                anchors.bottomMargin: 8
                anchors.left: hudBar.left
                width: optionsRow.implicitWidth + 16
                height: 44
                radius: Theme.popupRadius
                color: Theme.alpha(Theme.surfaceContainer, 0.96)
                border.width: 1
                border.color: Theme.alpha(Theme.outline_variant, 0.55)
                z: 21

                MouseArea { anchors.fill: parent }

                Row {
                    id: optionsRow
                    anchors.centerIn: parent
                    spacing: 4

                    // Scroll capture
                    Rectangle {
                        readonly property bool sel: !!selectorRoot.studio && selectorRoot.studio.captureMode === "scroll"
                        width: optScrollRow.implicitWidth + 20
                        height: 32
                        radius: Theme.windowRounding
                        color: sel ? Theme.primary : (optScrollM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                        Row {
                            id: optScrollRow
                            anchors.centerIn: parent
                            spacing: 6
                            BaseIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                icon: "scroll"
                                size: Theme.sf(15)
                                color: parent.parent.sel ? Theme.on_primary : Theme.on_surface
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Scroll"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: parent.parent.sel ? Font.DemiBold : Font.Medium
                                color: parent.parent.sel ? Theme.on_primary : Theme.on_surface
                            }
                        }
                        MouseArea {
                            id: optScrollM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                capWin.optionsOpen = false;
                                capWin.fullscreenTarget = false;
                                if (selectorRoot.studio) selectorRoot.studio.captureMode = "scroll";
                            }
                        }
                    }

                    // Color Picker (Eyedropper)
                    Rectangle {
                        readonly property bool sel: !!selectorRoot.studio && selectorRoot.studio.captureMode === "color"
                        width: optColorRow.implicitWidth + 20
                        height: 32
                        radius: Theme.windowRounding
                        color: sel ? Theme.primary : (optColorM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                        Row {
                            id: optColorRow
                            anchors.centerIn: parent
                            spacing: 6
                            BaseIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                icon: "pipette"
                                size: Theme.sf(15)
                                color: parent.parent.sel ? Theme.on_primary : Theme.on_surface
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Color Picker"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: parent.parent.sel ? Font.DemiBold : Font.Medium
                                color: parent.parent.sel ? Theme.on_primary : Theme.on_surface
                            }
                        }
                        MouseArea {
                            id: optColorM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                capWin.optionsOpen = false;
                                capWin.fullscreenTarget = false;
                                if (selectorRoot.studio) selectorRoot.studio.captureMode = "color";
                            }
                        }
                    }
                }
            }

            // Material 3 Expressive floating pill toolbar (active monitor; hides while dragging)
            Rectangle {
                id: hudBar
                visible: capWin.isActiveMonitor
                opacity: capWin.dragging ? 0.0 : 1.0
                Behavior on opacity { NumberAnimation { duration: 100 } }
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: hintPill.top
                anchors.bottomMargin: 8
                width: hudRow.implicitWidth + 16
                height: 54
                radius: Theme.popupRadius
                color: Theme.alpha(Theme.surfaceContainer, 0.96)
                border.width: 1
                border.color: Theme.alpha(Theme.outline_variant, 0.5)
                z: 20

                MouseArea {
                    anchors.fill: parent
                    enabled: !capWin.dragging
                }

                RowLayout {
                    id: hudRow
                    anchors.centerIn: parent
                    spacing: 6

                    // 1. Close button (circular ghost icon button)
                    Rectangle {
                        Layout.preferredWidth: 38
                        Layout.preferredHeight: 38
                        radius: Theme.windowRounding
                        color: escM.containsMouse ? Theme.alpha(Theme.foreground, 0.10) : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                        Accessible.role: Accessible.Button
                        Accessible.name: "Cancel capture"
                        BaseIcon {
                            anchors.centerIn: parent
                            icon: "x"
                            size: Theme.sf(17)
                            color: Theme.on_surface
                        }
                        MouseArea {
                            id: escM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (selectorRoot.studio) selectorRoot.studio.overlayOpen = false
                        }
                    }

                    // 2. Options / Settings gear button (toggles Scroll / Color Picker popover)
                    Rectangle {
                        Layout.preferredWidth: 38
                        Layout.preferredHeight: 38
                        radius: Theme.windowRounding
                        color: capWin.optionsOpen
                            ? Theme.primaryContainer
                            : (gearM.containsMouse ? Theme.alpha(Theme.foreground, 0.10) : "transparent")
                        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                        Accessible.role: Accessible.Button
                        Accessible.name: "Capture options"
                        BaseIcon {
                            anchors.centerIn: parent
                            icon: "settings"
                            size: Theme.sf(17)
                            color: capWin.optionsOpen ? Theme.on_primary_container : Theme.on_surface
                        }
                        MouseArea {
                            id: gearM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                capWin.recordSettingsOpen = false;
                                capWin.optionsOpen = !capWin.optionsOpen;
                            }
                        }
                    }

                    // 3. Connected Button Group with smooth sliding active highlight: Window / Region / Fullscreen
                    Rectangle {
                        id: modeGroup
                        readonly property int activeIdx: {
                            if (capWin.fullscreenTarget) return 2;
                            if (selectorRoot.studio && selectorRoot.studio.captureMode === "region") return 1;
                            if (selectorRoot.studio && (selectorRoot.studio.captureMode === "smart" || selectorRoot.studio.captureMode === "window")) return 0;
                            return -1;
                        }
                        implicitWidth: modeRow.implicitWidth + 4
                        Layout.preferredHeight: 40
                        radius: Theme.controlRadius
                        color: Theme.surfaceContainerHigh
                        clip: true

                        Rectangle {
                            visible: modeGroup.activeIdx >= 0
                            x: 2 + Math.max(0, modeGroup.activeIdx) * 48
                            y: 2
                            width: 46
                            height: parent.height - 4
                            radius: Theme.controlRadius
                            color: Theme.primary
                            Behavior on x { NumberAnimation { duration: Theme.durationNormal; easing.type: Theme.easingDecelerate } }
                        }

                        Row {
                            id: modeRow
                            anchors.centerIn: parent
                            spacing: 2

                            // 3a. Window capture
                            Rectangle {
                                readonly property bool sel: modeGroup.activeIdx === 0
                                width: 46
                                height: 36
                                radius: Theme.controlRadius
                                color: (!sel && winBtnM.containsMouse) ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.08 : 0.06) : "transparent"
                                Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }
                                Accessible.role: Accessible.RadioButton
                                Accessible.checked: sel
                                Accessible.name: "Window capture mode"
                                BaseIcon {
                                    anchors.centerIn: parent
                                    icon: "app-window"
                                    size: Theme.sf(17)
                                    color: parent.sel ? Theme.on_primary : Theme.on_surface
                                    Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
                                }
                                MouseArea {
                                    id: winBtnM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        capWin.fullscreenTarget = false;
                                        capWin.optionsOpen = false;
                                        capWin.recordSettingsOpen = false;
                                        if (selectorRoot.studio) selectorRoot.studio.captureMode = "smart";
                                    }
                                }
                            }

                            // 3b. Region capture
                            Rectangle {
                                readonly property bool sel: modeGroup.activeIdx === 1
                                width: 46
                                height: 36
                                radius: Theme.controlRadius
                                color: (!sel && regBtnM.containsMouse) ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.08 : 0.06) : "transparent"
                                Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }
                                Accessible.role: Accessible.RadioButton
                                Accessible.checked: sel
                                Accessible.name: "Region capture mode"
                                BaseIcon {
                                    anchors.centerIn: parent
                                    icon: "crop"
                                    size: Theme.sf(17)
                                    color: parent.sel ? Theme.on_primary : Theme.on_surface
                                    Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
                                }
                                MouseArea {
                                    id: regBtnM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        capWin.fullscreenTarget = false;
                                        capWin.optionsOpen = false;
                                        capWin.recordSettingsOpen = false;
                                        if (selectorRoot.studio) selectorRoot.studio.captureMode = "region";
                                    }
                                }
                            }

                            // 3c. Fullscreen capture
                            Rectangle {
                                readonly property bool sel: modeGroup.activeIdx === 2
                                width: 46
                                height: 36
                                radius: Theme.controlRadius
                                color: (!sel && fullM.containsMouse) ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.08 : 0.06) : "transparent"
                                Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }
                                Accessible.role: Accessible.RadioButton
                                Accessible.checked: sel
                                Accessible.name: "Fullscreen capture mode"
                                BaseIcon {
                                    anchors.centerIn: parent
                                    icon: "fullscreen"
                                    size: Theme.sf(17)
                                    color: parent.sel ? Theme.on_primary : Theme.on_surface
                                    Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
                                }
                                MouseArea {
                                    id: fullM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        capWin.fullscreenTarget = true;
                                        capWin.optionsOpen = false;
                                        capWin.recordSettingsOpen = false;
                                        if (selectorRoot.studio) selectorRoot.studio.captureMode = "smart";
                                    }
                                }
                            }
                        }
                    }

                    // 4. Split Quick-Record button: left starts recording immediately with defaults; right toggles inline settings
                    Rectangle {
                        implicitWidth: recSplitRow.implicitWidth
                        Layout.preferredHeight: 40
                        radius: Theme.controlRadius
                        color: Theme.surfaceContainerHigh
                        clip: true

                        Row {
                            id: recSplitRow
                            height: parent.height
                            spacing: 0

                            Rectangle {
                                width: recRow.implicitWidth + 22
                                height: parent.height
                                color: recM.pressed
                                    ? Theme.alpha(Theme.error, 0.24)
                                    : (recM.containsMouse ? Theme.surfaceContainerHighest : "transparent")
                                Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }
                                Accessible.role: Accessible.Button
                                Accessible.name: "Start recording with default settings"

                                Row {
                                    id: recRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    BaseIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        icon: "disc"
                                        size: Theme.sf(15)
                                        color: Theme.error
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Record"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSize
                                        font.weight: Font.Medium
                                        color: Theme.on_surface
                                    }
                                }

                                MouseArea {
                                    id: recM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        capWin.optionsOpen = false;
                                        capWin.recordSettingsOpen = false;
                                        if (selectorRoot.studio) {
                                            selectorRoot.studio.quickStartRecording(capWin.monInfo, null);
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                width: 1
                                height: parent.height - 14
                                anchors.verticalCenter: parent.verticalCenter
                                color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.12 : 0.10)
                            }

                            Rectangle {
                                width: 32
                                height: parent.height
                                color: capWin.recordSettingsOpen
                                    ? Theme.primaryContainer
                                    : (recOptsM.containsMouse ? Theme.surfaceContainerHighest : "transparent")
                                Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }
                                Accessible.role: Accessible.Button
                                Accessible.name: "Recording settings"

                                BaseIcon {
                                    anchors.centerIn: parent
                                    icon: capWin.recordSettingsOpen ? "chevron-down" : "chevron-up"
                                    size: Theme.sf(14)
                                    color: capWin.recordSettingsOpen ? Theme.on_primary_container : Theme.fg2
                                }

                                MouseArea {
                                    id: recOptsM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        capWin.optionsOpen = false;
                                        capWin.recordSettingsOpen = !capWin.recordSettingsOpen;
                                    }
                                }
                            }
                        }
                    }

                    // 5. Screenshot primary filled pill button
                    Rectangle {
                        implicitWidth: shotRow.implicitWidth + 30
                        Layout.preferredHeight: 40
                        radius: Theme.windowRounding
                        color: shotM.containsMouse ? Qt.lighter(Theme.primary, 1.07) : Theme.primary
                        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                        Accessible.role: Accessible.Button
                        Accessible.name: "Take screenshot"
                        Row {
                            id: shotRow
                            anchors.centerIn: parent
                            spacing: 7
                            BaseIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                icon: "camera"
                                size: Theme.sf(16)
                                color: Theme.on_primary
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Screenshot"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize
                                font.weight: Font.DemiBold
                                color: Theme.on_primary
                            }
                        }
                        MouseArea {
                            id: shotM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                capWin.optionsOpen = false;
                                if (!selectorRoot.studio) return;
                                if (capWin.hoveredWin && !capWin.fullscreenTarget) {
                                    selectorRoot.studio.commitSelection(
                                        capWin.hoveredWin.x, capWin.hoveredWin.y,
                                        capWin.hoveredWin.w, capWin.hoveredWin.h,
                                        capWin.monInfo
                                    );
                                } else {
                                    selectorRoot.studio.commitSelection(0, 0, capWin.width, capWin.height, capWin.monInfo);
                                }
                            }
                        }
                    }
                }
            }

            // Bottom helper hint tucked below the HUD dock (active monitor)
            Rectangle {
                id: hintPill
                visible: capWin.isActiveMonitor
                opacity: capWin.dragging ? 0.0 : 1.0
                Behavior on opacity { NumberAnimation { duration: 100 } }
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 20
                width: hintTxt.implicitWidth + 24
                height: 24
                radius: Theme.windowRounding
                color: Theme.alpha(Theme.surfaceContainer, 0.86)
                border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.45)
                z: 20
                Text {
                    id: hintTxt
                    anchors.centerIn: parent
                    text: {
                        const st = selectorRoot.studio;
                        if (st && st.captureMode === "color")
                            return "Color Picker · Click any pixel to sample #HEX / rgb() / oklch() · Tab Mode · Esc cancel";
                        if (st && st.captureMode === "scroll")
                            return "Scroll mode · Drag or click a scrollable area, scroll slowly downwards, then Finish · Tab Mode";
                        if (st && st.captureMode === "recordRegion")
                            return "Drag region or click a window to record immediately · Esc cancel";
                        const fmt = st ? st.recordFormat.toUpperCase() : "MP4";
                        const fps = st ? (st.recordFps > 0 ? (st.recordFps + "fps") : "Auto") : "30fps";
                        const aud = st ? (st.audioMode === "none" ? "Muted" : (st.audioMode === "mic" ? "Mic" : "System")) : "System";
                        const cd = (st && st.recordCountdownSecs > 0) ? (" · " + st.recordCountdownSecs + "s") : "";
                        return "Drag region · Click window · R Record (" + fmt + " · " + fps + " · " + aud + cd + ") · Esc cancel";
                    }
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                }
            }
        }
    }
}
