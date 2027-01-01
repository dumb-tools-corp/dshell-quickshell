import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import ".."

// Lightweight, click-through overlay that animates minimized windows toward their
// matching application icon in the Dock (or toward the bottom edge when no dock is open).
Scope {
    id: root

    required property var docks

    property var activeScreen: null
    property var activeJobs: []
    property int _jobSeq: 0

    function _normAddr(raw) {
        const hex = String(raw || "").trim().replace(/^0x/i, "").replace(/[^0-9a-fA-F]/g, "").toLowerCase();
        return hex.length > 0 ? ("0x" + hex) : "";
    }

    function _findClient(normAddr) {
        const list = ShellState.dockClients || [];
        for (let i = 0; i < list.length; i++) {
            const c = list[i];
            if (c && _normAddr(c.address) === normAddr) return c;
        }
        return null;
    }

    function _findScreen(monName) {
        const screens = Quickshell.screens || [];
        if (monName) {
            for (let i = 0; i < screens.length; i++) {
                if (screens[i] && screens[i].name === monName) return screens[i];
            }
        }
        return ShellState.focusedScreen || (screens.length > 0 ? screens[0] : null);
    }

    function _findDockForScreen(screenObj) {
        if (!Config.showDock || !root.docks || !root.docks.instances || !screenObj) return null;
        const list = root.docks.instances;
        for (let i = 0; i < list.length; i++) {
            const d = list[i];
            if (d && d.screen && d.screen.name === screenObj.name) return d;
        }
        return null;
    }

    function _resolveIcon(cls, initialCls) {
        const tries = [cls, initialCls, String(cls || "").toLowerCase(), String(initialCls || "").toLowerCase()];
        for (let i = 0; i < tries.length; i++) {
            const t = String(tries[i] || "").trim();
            if (!t) continue;
            const p = Quickshell.iconPath(t, true);
            if (p && p.length > 0) return p;
        }
        return "";
    }

    function _removeJob(jobId) {
        const next = [];
        for (let i = 0; i < root.activeJobs.length; i++) {
            if (root.activeJobs[i].id !== jobId) next.push(root.activeJobs[i]);
        }
        root.activeJobs = next;
    }

    function triggerForAddress(rawAddr) {
        if (Config.reducedMotion || ShellState.screenLocked) return;
        const normAddr = _normAddr(rawAddr);
        if (!normAddr) return;
        const client = _findClient(normAddr);
        if (!client || client.minimized) return;

        const scr = _findScreen(client.monitorName);
        if (!scr || scr.width <= 0 || scr.height <= 0) return;

        const monX = Number(scr.x) || 0;
        const monY = Number(scr.y) || 0;
        const scrW = scr.width;
        const scrH = scr.height;

        let startX = Math.round(scrW * 0.2);
        let startY = Math.round(scrH * 0.15);
        let startW = Math.round(scrW * 0.6);
        let startH = Math.round(scrH * 0.6);
        if (Array.isArray(client.at) && client.at.length >= 2 && Array.isArray(client.size) && client.size.length >= 2) {
            const rx = Number(client.at[0]) - monX;
            const ry = Number(client.at[1]) - monY;
            const rw = Number(client.size[0]);
            const rh = Number(client.size[1]);
            if (rw > 40 && rh > 40) {
                startX = Math.max(0, Math.min(scrW - 40, rx));
                startY = Math.max(0, Math.min(scrH - 40, ry));
                startW = Math.min(scrW, rw);
                startH = Math.min(scrH, rh);
            }
        }

        // Resolve target: matching Dock icon if a dock is currently open on this screen,
        // otherwise glide toward the bottom edge aligned with the window center.
        const dock = _findDockForScreen(scr);
        const dockTarget = (dock && typeof dock.dockIconTargetForWindow === "function")
            ? dock.dockIconTargetForWindow(normAddr, client.className, client.initialClass)
            : null;

        let endSize = 36;
        let endX = Math.max(48, Math.min(scrW - 48, startX + startW * 0.5)) - endSize * 0.5;
        let endY = scrH - endSize - 6;
        let iconSrc = "";
        let targetSlot = null;

        if (dockTarget) {
            endSize = Math.max(24, Number(dockTarget.size) || 36);
            endX = Number(dockTarget.x) - endSize * 0.5;
            endY = Number(dockTarget.y) - endSize * 0.5;
            iconSrc = String(dockTarget.icon || "");
            targetSlot = dockTarget.slot || null;
        }
        if (!iconSrc) {
            iconSrc = _resolveIcon(client.className, client.initialClass);
        }

        root.activeScreen = scr;
        const job = {
            id: ++root._jobSeq,
            startX: startX,
            startY: startY,
            startW: startW,
            startH: startH,
            endX: endX,
            endY: endY,
            endW: endSize,
            endH: endSize,
            icon: iconSrc,
            title: String(client.title || client.className || ""),
            targetSlot: targetSlot
        };
        root.activeJobs = root.activeJobs.concat([job]);
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!event || String(event.name || "") !== "movewindowv2") return;
            const data = String(event.data || "");
            // Format: WINDOWADDRESS,WORKSPACEID,WORKSPACENAME
            const firstComma = data.indexOf(",");
            if (firstComma <= 0) return;
            const secondComma = data.indexOf(",", firstComma + 1);
            if (secondComma < 0) return;
            const wsName = data.slice(secondComma + 1).trim();
            if (wsName !== "special:minimized") return;
            const rawAddr = data.slice(0, firstComma).trim();
            root.triggerForAddress(rawAddr);
        }
    }

    LazyLoader {
        id: overlayLoader
        active: root.activeJobs.length > 0 && root.activeScreen !== null
        onActiveChanged: if (!active) Qt.callLater(gc)

        PanelWindow {
            id: overlayWin
            screen: root.activeScreen
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-minimize-fx"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            anchors { top: true; bottom: true; left: true; right: true }
            mask: Region {}

            Repeater {
                model: root.activeJobs
                delegate: Rectangle {
                    id: ghost
                    required property var modelData
                    property real progress: 0.0
                    property bool pulsed: false

                    x: modelData.startX + (modelData.endX - modelData.startX) * progress
                    y: modelData.startY + (modelData.endY - modelData.startY) * progress
                    width: Math.max(16, modelData.startW + (modelData.endW - modelData.startW) * progress)
                    height: Math.max(16, modelData.startH + (modelData.endH - modelData.startH) * progress)
                    radius: Theme.windowRounding
                    clip: true
                    color: Theme.alpha(Theme.surfaceContainer, 0.90)
                    border.width: 1
                    border.color: Theme.alpha(Theme.primary, 0.65)
                    opacity: progress < 0.55
                        ? 0.92
                        : Math.max(0.0, 0.92 * (1.0 - (progress - 0.55) / 0.45))

                    onProgressChanged: {
                        if (!pulsed && progress >= 0.72 && modelData.targetSlot) {
                            pulsed = true;
                            try { modelData.targetSlot.pulseSlot(); } catch (e) {}
                        }
                    }

                    // Top accent hairline
                    Rectangle {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 2
                        color: Theme.primary
                        opacity: 0.75
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: 6

                        AppIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            readonly property int dynSize: Math.max(20, Math.min(44, Math.round(Math.min(ghost.width, ghost.height) * 0.42)))
                            width: dynSize
                            height: dynSize
                            size: dynSize
                            source: ghost.modelData.icon
                            fallbackGlyph: "app-window"
                        }

                        Text {
                            visible: ghost.height >= 100 && ghost.width >= 140 && ghost.modelData.title.length > 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(220, ghost.width - 28)
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: ghost.modelData.title
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                            color: Theme.on_surface
                            opacity: Math.max(0.0, 1.0 - ghost.progress * 2.2)
                        }
                    }

                    NumberAnimation {
                        id: glideAnim
                        target: ghost
                        property: "progress"
                        from: 0.0
                        to: 1.0
                        duration: 230
                        easing.type: Easing.InOutCubic
                        running: true
                        onFinished: root._removeJob(ghost.modelData.id)
                    }
                }
            }
        }
    }
}
