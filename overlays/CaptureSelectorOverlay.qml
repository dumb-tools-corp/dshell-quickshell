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
                    st.openRecordModal();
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
                    radius: Config.cornerRadius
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

            // Floating ergonomic bottom-center mode & action HUD dock (active monitor; hides while dragging)
            Rectangle {
                id: hudBar
                visible: capWin.isActiveMonitor
                opacity: capWin.dragging ? 0.0 : 1.0
                Behavior on opacity { NumberAnimation { duration: 100 } }
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: hintPill.top
                anchors.bottomMargin: 8
                width: hudRow.implicitWidth + 24
                height: 40
                radius: Theme.popupRadius
                color: Theme.alpha(Theme.surface, 0.96)
                border.width: 1
                border.color: Theme.popupBorderColor
                z: 20

                MouseArea {
                    anchors.fill: parent
                    enabled: !capWin.dragging
                }

                RowLayout {
                    id: hudRow
                    anchors.centerIn: parent
                    spacing: 6

                    // 1. Snap (Region / Window)
                    Rectangle {
                        readonly property bool sel: !!selectorRoot.studio && (selectorRoot.studio.captureMode === "smart" || selectorRoot.studio.captureMode === "region" || selectorRoot.studio.captureMode === "window")
                        implicitWidth: snapRow.implicitWidth + 14
                        height: 26
                        radius: Config.cornerRadius
                        color: sel ? Theme.primary : (hudSnapM.containsMouse ? Theme.surface_variant : "transparent")
                        Accessible.role: Accessible.Button
                        Accessible.name: "Snap capture mode"
                        Row {
                            id: snapRow
                            anchors.centerIn: parent
                            spacing: 5
                            Text { text: Theme.icon("󰄀"); font.family: Theme.iconFontFor("󰄀"); font.pixelSize: Theme.sf(12); color: parent.parent.sel ? Theme.on_primary : Theme.foreground }
                            Text { text: "Snap"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: parent.parent.sel; color: parent.parent.sel ? Theme.on_primary : Theme.foreground }
                        }
                        MouseArea {
                            id: hudSnapM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (selectorRoot.studio) selectorRoot.studio.captureMode = "smart"
                        }
                    }

                    // 2. Fullscreen capture
                    Rectangle {
                        implicitWidth: fullRow.implicitWidth + 14
                        height: 26
                        radius: Config.cornerRadius
                        color: fullM.containsMouse ? Theme.surface_variant : "transparent"
                        Accessible.role: Accessible.Button
                        Accessible.name: "Capture fullscreen"
                        Row {
                            id: fullRow
                            anchors.centerIn: parent
                            spacing: 5
                            Text { text: Theme.icon("󰍹"); font.family: Theme.iconFontFor("󰍹"); font.pixelSize: Theme.sf(12); color: Theme.foreground }
                            Text { text: "Fullscreen"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
                        }
                        MouseArea {
                            id: fullM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (selectorRoot.studio) selectorRoot.studio.commitSelection(0, 0, capWin.width, capWin.height, capWin.monInfo)
                        }
                    }

                    // 3. Scrolling screenshot
                    Rectangle {
                        readonly property bool sel: !!selectorRoot.studio && selectorRoot.studio.captureMode === "scroll"
                        implicitWidth: scrollRow.implicitWidth + 14
                        height: 26
                        radius: Config.cornerRadius
                        color: sel ? Theme.primary : (scrollM.containsMouse ? Theme.surface_variant : "transparent")
                        Accessible.role: Accessible.Button
                        Accessible.name: "Scrolling screenshot mode"
                        Row {
                            id: scrollRow
                            anchors.centerIn: parent
                            spacing: 5
                            Text { text: Theme.icon("󰹑"); font.family: Theme.iconFontFor("󰹑"); font.pixelSize: Theme.sf(12); color: parent.parent.sel ? Theme.on_primary : Theme.foreground }
                            Text { text: "Scroll"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: parent.parent.sel; color: parent.parent.sel ? Theme.on_primary : Theme.foreground }
                        }
                        MouseArea {
                            id: scrollM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (selectorRoot.studio) selectorRoot.studio.captureMode = "scroll"
                        }
                    }

                    Rectangle { width: 1; height: 18; color: Theme.outline_variant }

                    // 4. Record Screen
                    Rectangle {
                        implicitWidth: recRow.implicitWidth + 14
                        height: 26
                        radius: Config.cornerRadius
                        color: recM.containsMouse ? Theme.alpha(Theme.error, 0.22) : "transparent"
                        Accessible.role: Accessible.Button
                        Accessible.name: "Open screen recorder"
                        Row {
                            id: recRow
                            anchors.centerIn: parent
                            spacing: 5
                            Text { text: Theme.icon("󰑋"); font.family: Theme.iconFontFor("󰑋"); font.pixelSize: Theme.sf(12); color: Theme.error }
                            Text { text: "Record"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: recM.containsMouse; color: Theme.foreground }
                        }
                        MouseArea {
                            id: recM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (selectorRoot.studio) selectorRoot.studio.openRecordModal()
                        }
                    }

                    // 5. Color Picker (Eyedropper)
                    Rectangle {
                        id: colorModeBtn
                        readonly property bool sel: !!selectorRoot.studio && selectorRoot.studio.captureMode === "color"
                        readonly property color onSecColor: Theme.on_secondary !== undefined ? Theme.on_secondary : Theme.background
                        implicitWidth: clrRow.implicitWidth + 14
                        height: 26
                        radius: Config.cornerRadius
                        color: sel ? Theme.secondary : (clrM.containsMouse ? Theme.surface_variant : "transparent")
                        Accessible.role: Accessible.Button
                        Accessible.name: "Color Picker mode"
                        Row {
                            id: clrRow
                            anchors.centerIn: parent
                            spacing: 5
                            Text { text: Theme.icon("󰈊"); font.family: Theme.iconFontFor("󰈊"); font.pixelSize: Theme.fontSizeSmall + 1; color: colorModeBtn.sel ? colorModeBtn.onSecColor : Theme.foreground }
                            Text { text: "Color"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: colorModeBtn.sel; color: colorModeBtn.sel ? colorModeBtn.onSecColor : Theme.foreground }
                        }
                        MouseArea {
                            id: clrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (selectorRoot.studio) selectorRoot.studio.captureMode = "color"
                        }
                    }

                    Rectangle { width: 1; height: 18; color: Theme.outline_variant }

                    // Cancel button
                    Rectangle {
                        width: 26; height: 26; radius: Config.cornerRadius
                        color: escM.containsMouse ? Theme.alpha(Theme.error, 0.22) : "transparent"
                        Accessible.role: Accessible.Button
                        Accessible.name: "Cancel capture"
                        Text { anchors.centerIn: parent; text: Theme.icon("󰅖"); font.family: Theme.iconFontFor("󰅖"); font.pixelSize: Theme.sf(12); color: Theme.on_surface_variant }
                        MouseArea {
                            id: escM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (selectorRoot.studio) selectorRoot.studio.overlayOpen = false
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
                radius: Theme.controlRadius
                color: Theme.alpha(Theme.surface, 0.88)
                border.width: 1; border.color: Theme.outline_variant
                z: 20
                Text {
                    id: hintTxt
                    anchors.centerIn: parent
                    text: (selectorRoot.studio && selectorRoot.studio.captureMode === "color")
                        ? "Color Picker · Click any pixel to sample #HEX / rgb() / oklch() · Tab Mode · Esc cancel"
                        : (selectorRoot.studio && selectorRoot.studio.captureMode === "scroll"
                            ? "Scroll mode · Drag or click a scrollable area, scroll slowly downwards, then Finish · Tab Mode"
                            : (selectorRoot.studio && selectorRoot.studio.captureMode === "recordRegion"
                                ? "Drag region or click a window to set recording area · Esc cancel"
                                : "Drag for region · Click window · Tab Mode · Ctrl+A Fullscreen · R Record · Esc cancel"))
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                }
            }
        }
    }
}
