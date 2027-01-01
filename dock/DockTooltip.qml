import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

// Shared Material 3 Expressive gliding tooltip & live ScreencopyView window preview card.
// Lives in dockWindow coordinates so it smoothly glides between icons and clamps cleanly
// inside screen edges without ever clipping.
Item {
    id: tipRoot

    required property var dock
    required property Item dockSurface

    readonly property var tipData: dock ? dock.hoveredTip : null
    readonly property bool interactiveOpen: shouldShow && isRich && card.opacity > 0.01
    readonly property bool pointerInPreviewZone: interactiveOpen && (cardHover.hovered || bridgeHover.hovered)
    readonly property alias interactiveRegionItem: interactiveZone
    readonly property bool hoverEligible: !!dock
        && dock.dockShown
        && (dock.pointerInside || tipRoot.pointerInPreviewZone)
        && dock.draggingIndex < 0
        && dock.contextMenuMode === ""
        && tipData !== null
        && String(tipData.name || "").length > 0
    readonly property bool tipHasLiveWindows: hoverEligible
        && Array.isArray(tipData.windows)
        && tipData.windows.length > 0

    // Window previews appear only after a sustained hover on the same item (not while sweeping).
    HoverDwellController {
        id: previewDwell
        active: tipRoot.hoverEligible && Config.dockShowPreviews && tipRoot.tipHasLiveWindows
        targetKey: (tipRoot.tipData && tipRoot.tipData.key) ? String(tipRoot.tipData.key) : ""
        delayMs: UxTokens.previewHoverDelayMs
    }
    readonly property bool previewReady: previewDwell.ready

    readonly property bool shouldShow: hoverEligible
        && (!!Config.dockShowTooltips
            || (!!Config.dockShowPreviews && previewReady && tipHasLiveWindows)
            || matchedPlayer !== null)

    // Preserve last valid content during fade-out so the card doesn't collapse mid-animation.
    property string shownName: ""
    property string shownAppId: ""
    property string shownIcon: ""
    property string shownSubtitle: ""
    property var shownWindows: []
    property bool shownRunning: false
    property bool shownFocused: false
    property real shownAxisPos: 0
    property real shownAnchorX: 0
    property real shownAnchorY: 0
    property string hoveredWinAddr: ""

    onPointerInPreviewZoneChanged: {
        if (!dock) return;
        if (pointerInPreviewZone) {
            if (typeof dock.onPreviewZoneEntered === "function") dock.onPreviewZoneEntered();
        } else {
            if (typeof dock.onPreviewZoneExited === "function") dock.onPreviewZoneExited();
        }
    }

    function _ptInTriangle(px, py, ax, ay, bx, by, cx, cy) {
        const d1 = (px - bx) * (ay - by) - (ax - bx) * (py - by);
        const d2 = (px - cx) * (by - cy) - (bx - cx) * (py - cy);
        const d3 = (px - ax) * (cy - ay) - (cx - ax) * (py - ay);
        const hasNeg = (d1 < 0) || (d2 < 0) || (d3 < 0);
        const hasPos = (d1 > 0) || (d2 > 0) || (d3 > 0);
        return !(hasNeg && hasPos);
    }

    // Safe-triangle ("gray zone") cone between the active dock icon and the preview card.
    // Moving diagonally across neighboring icons inside this cone keeps the current preview locked.
    function isPointInSafeTriangle(px, py) {
        if (!interactiveOpen || !dock || !dockSurface) return false;
        if (dock.vertical) {
            if (dock.dockPosition === "left") {
                return _ptInTriangle(
                    px, py,
                    dockSurface.x, shownAnchorY,
                    card.x + 6, card.y - 16,
                    card.x + 6, card.y + card.height + 16
                );
            }
            return _ptInTriangle(
                px, py,
                dockSurface.x + dockSurface.width, shownAnchorY,
                card.x + card.width - 6, card.y - 16,
                card.x + card.width - 6, card.y + card.height + 16
            );
        }
        return _ptInTriangle(
            px, py,
            shownAnchorX, dockSurface.y + dockSurface.height,
            card.x - 16, card.y + card.height - 6,
            card.x + card.width + 16, card.y + card.height - 6
        );
    }

    onTipDataChanged: {
        if (tipData && String(tipData.name || "").length > 0) {
            const nextWins = Array.isArray(tipData.windows) ? tipData.windows : [];
            shownName = String(tipData.name || "");
            shownAppId = String(tipData.appId || "");
            shownIcon = String(tipData.icon || "");
            shownSubtitle = String(tipData.subtitle || "");
            shownWindows = nextWins;
            shownRunning = !!tipData.running;
            shownFocused = !!tipData.focused;
            shownAxisPos = Number(tipData.axisPos) || 0;
            shownAnchorX = tipData.anchorX !== undefined ? Number(tipData.anchorX) : shownAxisPos;
            shownAnchorY = tipData.anchorY !== undefined ? Number(tipData.anchorY) : shownAxisPos;
            hoveredWinAddr = "";
        }
        previewDwell.sync();
    }

    function _normKey(s) {
        return String(s || "").trim().toLowerCase().replace(/\.desktop$/, "");
    }

    function _matchMprisPlayer(appName, appId, windows) {
        const list = Media.players;
        if (!list || list.length === 0) return null;
        const tokens = [];
        const addTok = (v) => {
            const t = _normKey(v);
            if (t.length >= 2 && tokens.indexOf(t) < 0) tokens.push(t);
            const dot = t.lastIndexOf(".");
            if (dot >= 0) {
                const tail = t.slice(dot + 1);
                if (tail.length >= 2 && tokens.indexOf(tail) < 0) tokens.push(tail);
            }
        };
        addTok(appName);
        addTok(appId);
        if (Array.isArray(windows)) {
            for (let i = 0; i < windows.length; i++) {
                const w = windows[i];
                if (!w) continue;
                addTok(w.className);
                addTok(w.initialClass);
            }
        }
        if (tokens.length === 0) return null;

        let best = null;
        for (let i = 0; i < list.length; i++) {
            const p = list[i];
            if (!p) continue;
            const pTokens = [];
            const addP = (v) => {
                const t = _normKey(v);
                if (t.length >= 2 && pTokens.indexOf(t) < 0) pTokens.push(t);
                const dot = t.lastIndexOf(".");
                if (dot >= 0) {
                    const tail = t.slice(dot + 1);
                    if (tail.length >= 2 && pTokens.indexOf(tail) < 0) pTokens.push(tail);
                }
            };
            addP(p.desktopEntry);
            addP(p.identity);
            const dbus = String(p.dbusName || "").replace(/^org\.mpris\.MediaPlayer2\./i, "").replace(/\.instance\d+$/i, "");
            addP(dbus);

            let matched = false;
            for (let a = 0; a < tokens.length && !matched; a++) {
                for (let b = 0; b < pTokens.length; b++) {
                    if (tokens[a] === pTokens[b]
                            || (tokens[a].length >= 4 && pTokens[b].indexOf(tokens[a]) >= 0)
                            || (pTokens[b].length >= 4 && tokens[a].indexOf(pTokens[b]) >= 0)) {
                        matched = true;
                        break;
                    }
                }
            }
            if (matched) {
                if (p.isPlaying || p === Media.activePlayer) return p;
                if (!best) best = p;
            }
        }
        return best;
    }

    function _togglePlayer(p) {
        if (!p) return;
        if (typeof p.togglePlaying === "function") {
            p.togglePlaying();
        } else if (p.isPlaying && p.canPause) {
            p.pause();
        } else if (!p.isPlaying && p.canPlay) {
            p.play();
        }
    }

    function _minimizeWin(addr) {
        if (!addr) return;
        if (tipRoot.dock && typeof tipRoot.dock.minimizeWindowAddr === "function") {
            tipRoot.dock.minimizeWindowAddr(addr);
            return;
        }
        Quickshell.execDetached([
            "hyprctl", "eval",
            "local w = hl.get_window('address:" + addr + "'); "
                + "if w and hypr_floating_layout and hypr_floating_layout.minimize_window then "
                + "hypr_floating_layout.minimize_window(w) end"
        ]);
    }

    function _maximizeWin(addr, isMin) {
        const clean = String(addr || "").replace(/[^0-9a-fA-Fx]/g, "");
        if (!clean) return;
        if (isMin && tipRoot.dock && typeof tipRoot.dock.focusWindowAddr === "function") {
            tipRoot.dock.focusWindowAddr(clean, true);
        }
        Quickshell.execDetached([
            "hyprctl", "eval",
            "local w = hl.get_window('address:" + clean + "'); "
                + "if w then "
                + "if w.floating and hypr_floating_layout and hypr_floating_layout.toggle_maximize then "
                + "hypr_floating_layout.toggle_maximize(w) "
                + "else hl.dispatch(hl.dsp.window.focus('address:" + clean + "')); "
                + "hl.dispatch(hl.dsp.window.fullscreen({ mode = 'maximized', action = 'toggle' })) end "
                + "end"
        ]);
    }

    function _closeWin(addr) {
        if (!addr) return;
        Quickshell.execDetached(["hyprctl", "dispatch", "closewindow", "address:" + addr]);
    }

    readonly property var targetWindow: {
        const list = shownWindows;
        if (!Array.isArray(list) || list.length === 0) return null;
        if (hoveredWinAddr.length > 0 && dock) {
            for (let i = 0; i < list.length; i++) {
                const w = list[i];
                if (w && w.address && dock.formatHyprAddr(w.address) === hoveredWinAddr) return w;
            }
        }
        if (activeAddr.length > 0 && dock) {
            for (let i = 0; i < list.length; i++) {
                const w = list[i];
                if (w && w.address && dock.formatHyprAddr(w.address) === activeAddr) return w;
            }
        }
        return list[0];
    }
    readonly property string targetWinAddr: (dock && targetWindow && targetWindow.address)
        ? dock.formatHyprAddr(targetWindow.address)
        : ""
    readonly property bool targetWinMin: !!(targetWindow && targetWindow.minimized)

    readonly property var matchedPlayer: (shownRunning || shownWindows.length > 0)
        ? _matchMprisPlayer(shownName, shownAppId, shownWindows)
        : null
    readonly property bool hasMediaBar: matchedPlayer !== null

    readonly property bool hasWindows: !!Config.dockShowPreviews && previewReady && shownWindows && shownWindows.length > 0
    readonly property int previewCount: hasWindows ? Math.min(3, shownWindows.length) : 0
    readonly property bool horizontalPreviews: dock && !dock.vertical && previewCount > 1
    readonly property int thumbW: previewCount > 1 ? (dock && dock.vertical ? 196 : 164) : 216
    readonly property int thumbH: previewCount > 1 ? (dock && dock.vertical ? 102 : 94) : 122
    readonly property int thumbTileH: thumbH + 24
    readonly property bool isRich: hasWindows || hasMediaBar || shownSubtitle.length > 0
    readonly property string activeAddr: dock ? dock.formatHyprAddr(ShellState.activeWindowAddress) : ""

    readonly property real cardWidth: {
        if (hasWindows) {
            const previewsW = horizontalPreviews
                ? (previewCount * thumbW + (previewCount - 1) * 8)
                : thumbW;
            const titleW = titleText.implicitWidth + 96;
            return Math.max(216, Math.max(previewsW, titleW) + 20);
        }
        if (hasMediaBar) {
            return Math.max(220, Math.min(270, titleText.implicitWidth + 44));
        }
        if (shownSubtitle.length > 0) {
            return Math.max(112, Math.min(220, Math.max(titleText.implicitWidth, subText.implicitWidth) + 24));
        }
        return Math.max(56, Math.min(220, titleText.implicitWidth + 22));
    }
    readonly property real cardHeight: isRich ? (richCol.implicitHeight + 18) : 28

    readonly property int magLift: (dock && !Config.reducedMotion)
        ? Math.max(0, dock.maxTileSize - dock.tileSize)
        : 0

    readonly property real targetX: {
        if (!dock || !dockSurface) return 0;
        if (dock.vertical) {
            return dock.dockPosition === "left"
                ? (dockSurface.x + dockSurface.width + magLift + 10)
                : (dockSurface.x - magLift - cardWidth - 10);
        }
        const raw = shownAxisPos - cardWidth * 0.5;
        return Math.round(Math.max(8, Math.min(dock.width - cardWidth - 8, raw)));
    }

    readonly property real targetY: {
        if (!dock || !dockSurface) return 0;
        if (dock.vertical) {
            const raw = shownAxisPos - cardHeight * 0.5;
            return Math.round(Math.max(8, Math.min(dock.height - cardHeight - 8, raw)));
        }
        return Math.max(4, dockSurface.y - magLift - cardHeight - 10);
    }

    visible: card.opacity > 0.01
    anchors.fill: parent
    z: 40

    // Release preview window references once fade-out finishes so ScreencopyViews tear down cleanly.
    onVisibleChanged: {
        if (!visible && !shouldShow) {
            shownWindows = [];
            hoveredWinAddr = "";
        }
    }

    // Invisible hover bridge ("gray zone") included in Dock's Wayland input Region whenever
    // previews or media controls are visible so the cursor can cross the gap cleanly.
    Item {
        id: interactiveZone
        z: 1
        visible: tipRoot.interactiveOpen
        x: {
            if (!tipRoot.interactiveOpen || !tipRoot.dock || !tipRoot.dockSurface) return 0;
            if (tipRoot.dock.vertical) {
                return tipRoot.dock.dockPosition === "left"
                    ? Math.max(0, tipRoot.dockSurface.x + tipRoot.dockSurface.width - 2)
                    : Math.max(0, card.x);
            }
            return Math.max(0, Math.min(card.x, tipRoot.shownAnchorX - 24) - 8);
        }
        y: {
            if (!tipRoot.interactiveOpen || !tipRoot.dock || !tipRoot.dockSurface) return 0;
            if (tipRoot.dock.vertical) {
                return Math.max(0, Math.min(card.y, tipRoot.shownAnchorY - 24) - 8);
            }
            return Math.max(0, card.y);
        }
        width: {
            if (!tipRoot.interactiveOpen || !tipRoot.dock || !tipRoot.dockSurface) return 0;
            if (tipRoot.dock.vertical) {
                return tipRoot.dock.dockPosition === "left"
                    ? Math.max(0, (card.x + card.width) - x)
                    : Math.max(0, (tipRoot.dockSurface.x + 2) - x);
            }
            return Math.max(0, Math.min(tipRoot.width - x, Math.max(card.x + card.width, tipRoot.shownAnchorX + 24) + 8 - x));
        }
        height: {
            if (!tipRoot.interactiveOpen || !tipRoot.dock || !tipRoot.dockSurface) return 0;
            if (tipRoot.dock.vertical) {
                return Math.max(0, Math.min(tipRoot.height - y, Math.max(card.y + card.height, tipRoot.shownAnchorY + 24) + 8 - y));
            }
            return Math.max(0, (tipRoot.dockSurface.y + 2) - y);
        }

        HoverHandler {
            id: bridgeHover
            enabled: tipRoot.interactiveOpen
        }
    }

    Rectangle {
        id: card
        z: 5
        x: tipRoot.targetX
        y: tipRoot.targetY
        width: tipRoot.cardWidth
        height: tipRoot.cardHeight
        clip: true

        HoverHandler {
            id: cardHover
        }

        Behavior on width {
            enabled: tipRoot.shouldShow && !Config.reducedMotion
            NumberAnimation {
                duration: Theme.motionFastSpatialDuration
                easing.type: Easing.OutCubic
            }
        }
        Behavior on height {
            enabled: tipRoot.shouldShow && !Config.reducedMotion
            NumberAnimation {
                duration: Theme.motionFastSpatialDuration
                easing.type: Easing.OutCubic
            }
        }

        Behavior on x {
            enabled: tipRoot.shouldShow && !Config.reducedMotion
            NumberAnimation {
                duration: Theme.motionFastSpatialDuration
                easing.type: Theme.motionSpatialEasing
                easing.overshoot: Theme.motionFastOvershoot * 0.4
            }
        }
        Behavior on y {
            enabled: tipRoot.shouldShow && !Config.reducedMotion
            NumberAnimation {
                duration: Theme.motionFastSpatialDuration
                easing.type: Theme.motionSpatialEasing
                easing.overshoot: Theme.motionFastOvershoot * 0.4
            }
        }

        radius: Theme.dockPopupRadius
        color: Theme.surfaceContainer
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor

        opacity: tipRoot.shouldShow ? 1.0 : 0.0
        scale: 1.0
        transformOrigin: {
            if (!tipRoot.dock) return Item.Center;
            if (tipRoot.dock.vertical) {
                return tipRoot.dock.dockPosition === "left" ? Item.Left : Item.Right;
            }
            return Item.Bottom;
        }

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionFastEffectsDuration
                easing.type: Easing.OutCubic
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.motionFastSpatialDuration
                easing.type: Theme.motionSpatialEasing
                easing.overshoot: Theme.motionFastOvershoot * 0.45
            }
        }

        Column {
            id: richCol
            anchors.centerIn: parent
            width: parent.width - 20
            spacing: 7

            // Header row: app icon + title + window count badge (Windows 11 / macOS preview header)
            RowLayout {
                width: parent.width
                spacing: 6

                AppIcon {
                    visible: tipRoot.isRich && status === Image.Ready && tipRoot.shownIcon.length > 0
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    size: 16
                    source: tipRoot.shownIcon
                }

                Text {
                    id: titleText
                    Layout.fillWidth: true
                    horizontalAlignment: tipRoot.isRich ? Text.AlignLeft : Text.AlignHCenter
                    elide: Text.ElideRight
                    text: tipRoot.shownName
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(11)
                    font.weight: tipRoot.isRich ? Font.DemiBold : Font.Medium
                    color: Theme.foreground
                }

                Rectangle {
                    visible: tipRoot.hasWindows && tipRoot.shownWindows.length > 1
                    Layout.preferredWidth: winCntTxt.implicitWidth + 10
                    Layout.preferredHeight: 16
                    radius: Theme.dockControlRadius
                    color: Theme.alpha(Theme.primary, 0.16)
                    border.width: 1
                    border.color: Theme.alpha(Theme.primary, 0.45)

                    Text {
                        id: winCntTxt
                        anchors.centerIn: parent
                        text: tipRoot.shownWindows.length + " WIN"
                        color: Theme.primary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(8)
                        font.bold: true
                        font.letterSpacing: 0.5
                    }
                }

                // Header window controls (Minimize / Maximize / Close)
                Row {
                    visible: tipRoot.hasWindows && tipRoot.targetWinAddr.length > 0
                    spacing: 4

                    Rectangle {
                        width: 20
                        height: 20
                        radius: Theme.windowRounding
                        color: hdrMinMouse.containsMouse
                            ? Theme.surfaceContainerHighest
                            : "transparent"
                        border.width: 1
                        border.color: hdrMinMouse.containsMouse ? Theme.primary : Theme.outline_variant

                        BaseIcon {
                            anchors.centerIn: parent
                            icon: tipRoot.targetWinMin ? "arrow-up" : "minus"
                            size: Theme.sf(11)
                            color: hdrMinMouse.containsMouse ? Theme.primary : Theme.on_surface_variant
                        }

                        MouseArea {
                            id: hdrMinMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (tipRoot.targetWinMin && tipRoot.dock) {
                                    tipRoot.dock.focusWindowAddr(tipRoot.targetWinAddr, true);
                                    tipRoot.dock.clearHoveredTipImmediate();
                                } else {
                                    tipRoot._minimizeWin(tipRoot.targetWinAddr);
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: 20
                        height: 20
                        radius: Theme.windowRounding
                        color: hdrMaxMouse.containsMouse
                            ? Theme.surfaceContainerHighest
                            : "transparent"
                        border.width: 1
                        border.color: hdrMaxMouse.containsMouse ? Theme.primary : Theme.outline_variant

                        BaseIcon {
                            anchors.centerIn: parent
                            icon: "square"
                            size: Theme.sf(11)
                            color: hdrMaxMouse.containsMouse ? Theme.primary : Theme.on_surface_variant
                        }

                        MouseArea {
                            id: hdrMaxMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: tipRoot._maximizeWin(tipRoot.targetWinAddr, tipRoot.targetWinMin)
                        }
                    }

                    Rectangle {
                        width: 20
                        height: 20
                        radius: Theme.windowRounding
                        color: hdrCloseMouse.containsMouse
                            ? Theme.error
                            : "transparent"
                        border.width: 1
                        border.color: hdrCloseMouse.containsMouse ? Theme.error : Theme.outline_variant

                        BaseIcon {
                            anchors.centerIn: parent
                            icon: "x"
                            size: Theme.sf(11)
                            color: hdrCloseMouse.containsMouse ? Theme.on_error : Theme.on_surface_variant
                        }

                        MouseArea {
                            id: hdrCloseMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: tipRoot._closeWin(tipRoot.targetWinAddr)
                        }
                    }
                }
            }

            Text {
                id: subText
                visible: !tipRoot.hasWindows && tipRoot.shownSubtitle.length > 0
                width: parent.width
                elide: Text.ElideRight
                text: tipRoot.shownSubtitle
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                color: Theme.on_surface_variant
            }

            // Live window preview cards (side-by-side on bottom dock, stacked on vertical dock)
            Grid {
                id: previewGrid
                visible: tipRoot.hasWindows
                columns: tipRoot.horizontalPreviews ? tipRoot.previewCount : 1
                spacing: 8
                width: parent.width

                Repeater {
                    model: tipRoot.hasWindows ? tipRoot.shownWindows.slice(0, 3) : []
                    delegate: Rectangle {
                        id: pvTile
                        required property var modelData
                        readonly property string winAddr: (tipRoot.dock && modelData && modelData.address)
                            ? tipRoot.dock.formatHyprAddr(modelData.address)
                            : ""
                        readonly property var wlHandle: (tipRoot.shouldShow && tipRoot.dock && winAddr.length > 0)
                            ? tipRoot.dock.waylandHandleFor(winAddr)
                            : null
                        readonly property bool isWinFocused: tipRoot.activeAddr.length > 0 && winAddr === tipRoot.activeAddr
                        readonly property bool isMin: !!(modelData && modelData.minimized)
                        readonly property string wsLabel: {
                            if (modelData && modelData.wsId !== undefined && Number(modelData.wsId) > 0) {
                                return String(modelData.wsId);
                            }
                            if (modelData && modelData.workspace && modelData.workspace.id) {
                                return String(modelData.workspace.id);
                            }
                            return "·";
                        }

                        width: tipRoot.thumbW
                        height: tipRoot.thumbTileH
                        radius: Theme.windowRounding
                        color: isWinFocused ? Theme.primaryContainer : Theme.surfaceContainer
                        border.width: isWinFocused ? 2 : Theme.popupBorderWidth
                        border.color: isWinFocused ? Theme.primary : Theme.alpha(Theme.outline_variant, 0.7)

                        readonly property bool tileHovered: pvTileMouse.containsMouse

                        MouseArea {
                            id: pvTileMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onContainsMouseChanged: {
                                if (containsMouse) tipRoot.hoveredWinAddr = pvTile.winAddr;
                                else if (tipRoot.hoveredWinAddr === pvTile.winAddr) tipRoot.hoveredWinAddr = "";
                            }
                            onClicked: {
                                if (tipRoot.dock && pvTile.winAddr.length > 0) {
                                    tipRoot.dock.focusWindowAddr(pvTile.winAddr, pvTile.isMin);
                                    tipRoot.dock.clearHoveredTipImmediate();
                                }
                            }
                        }

                        // Live ScreencopyView thumbnail (re-instantiated per winAddr so stale frames never bleed across apps)
                        Item {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 4
                            anchors.rightMargin: 4
                            anchors.topMargin: 4
                            height: tipRoot.thumbH - 6

                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.windowRounding
                                color: Theme.background
                            }

                            Loader {
                                id: scLoader
                                anchors.fill: parent
                                readonly property string boundAddr: pvTile.winAddr
                                active: tipRoot.shouldShow && pvTile.wlHandle !== null && !pvTile.isMin
                                onBoundAddrChanged: {
                                    if (active) {
                                        active = false;
                                        active = Qt.binding(() => tipRoot.shouldShow && pvTile.wlHandle !== null && !pvTile.isMin);
                                    }
                                }
                                sourceComponent: ScreencopyView {
                                    captureSource: pvTile.wlHandle
                                    live: tipRoot.shouldShow && pvTile.wlHandle !== null && !pvTile.isMin
                                    paintCursor: false
                                    constraintSize: Qt.size(Math.max(80, width), Math.max(60, height))
                                }
                            }

                            readonly property bool hasLiveFrame: !!(scLoader.item && scLoader.item.hasContent)

                            // Fallback app icon when minimized or before first frame arrives
                            Item {
                                visible: !parent.hasLiveFrame
                                anchors.fill: parent

                                AppIcon {
                                    id: fbImg
                                    visible: status === Image.Ready && tipRoot.shownIcon.length > 0
                                    anchors.centerIn: parent
                                    width: 32
                                    height: 32
                                    size: 32
                                    source: tipRoot.shownIcon
                                }

                                BaseIcon {
                                    visible: !fbImg.visible
                                    anchors.centerIn: parent
                                    icon: pvTile.isMin ? "eye-off" : "app-window"
                                    size: Theme.sf(22)
                                    color: Theme.on_surface_variant
                                }
                            }
                        }

                        // Compact bottom window caption strip (transparent so pvTile's rounded corners never clip sharply)
                        Item {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 26

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 7
                                anchors.rightMargin: 7
                                spacing: 6

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 18
                                    height: 16
                                    radius: Theme.shapeSmall
                                    color: pvTile.isWinFocused ? Theme.primary : Theme.surfaceContainerHighest

                                    Text {
                                        anchors.centerIn: parent
                                        text: pvTile.wsLabel
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(8)
                                        font.bold: true
                                        color: pvTile.isWinFocused ? Theme.on_primary : Theme.on_surface_variant
                                    }
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(40, parent.width - 24 - (pvTile.isMin ? 14 : 0) - (pvTile.isWinFocused ? 10 : 0))
                                    elide: Text.ElideRight
                                    text: String((pvTile.modelData && (pvTile.modelData.title || pvTile.modelData.className)) || "Window")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(9)
                                    font.weight: pvTile.isWinFocused ? Font.DemiBold : Font.Normal
                                    color: pvTile.isWinFocused ? Theme.on_primary_container : Theme.foreground
                                }

                                Rectangle {
                                    visible: pvTile.isWinFocused
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 5
                                    height: 5
                                    radius: Theme.radiusPill
                                    color: Theme.primary
                                }

                                BaseIcon {
                                    visible: pvTile.isMin && !pvTile.isWinFocused
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: "eye-off"
                                    size: Theme.sf(10)
                                    color: Theme.outline
                                }
                            }
                        }
                    }
                }
            }

            Text {
                visible: tipRoot.shownWindows.length > 3
                text: "+" + (tipRoot.shownWindows.length - 3) + " more windows"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                color: Theme.on_surface_variant
            }

            // Inline MPRIS media transport bar when hovered app matches an active player
            Rectangle {
                visible: tipRoot.hasMediaBar
                width: parent.width
                height: 30
                radius: Theme.windowRounding
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.outline_variant

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 4
                    spacing: 4

                    BaseIcon {
                        icon: "music"
                        size: Theme.sf(12)
                        color: Theme.primary
                    }

                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: {
                            const p = tipRoot.matchedPlayer;
                            if (!p) return "";
                            const t = String(p.trackTitle || "").trim();
                            const a = String(p.trackArtist || "").trim();
                            if (t.length > 0 && a.length > 0) return t + " · " + a;
                            return t || a || String(p.identity || "Media");
                        }
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        font.weight: Font.Medium
                        color: Theme.foreground
                    }

                    Rectangle {
                        Layout.preferredWidth: 20
                        Layout.preferredHeight: 20
                        radius: Theme.windowRounding
                        opacity: (tipRoot.matchedPlayer && tipRoot.matchedPlayer.canGoPrevious) ? 1.0 : 0.4
                        color: prevM.containsMouse ? Theme.surfaceContainerHighest : "transparent"
                        BaseIcon {
                            anchors.centerIn: parent
                            icon: "skip-back"
                            size: Theme.sf(13)
                            color: Theme.foreground
                        }
                        MouseArea {
                            id: prevM
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !!(tipRoot.matchedPlayer && tipRoot.matchedPlayer.canGoPrevious)
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (tipRoot.matchedPlayer) tipRoot.matchedPlayer.previous()
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        radius: Theme.windowRounding
                        color: playM.containsMouse ? Theme.primary : Theme.primaryContainer
                        BaseIcon {
                            anchors.centerIn: parent
                            icon: (tipRoot.matchedPlayer && tipRoot.matchedPlayer.isPlaying) ? "pause" : "play"
                            size: Theme.sf(13)
                            color: playM.containsMouse ? Theme.on_primary : Theme.on_primary_container
                        }
                        MouseArea {
                            id: playM
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !!(tipRoot.matchedPlayer && (tipRoot.matchedPlayer.canTogglePlaying || tipRoot.matchedPlayer.canPlay || tipRoot.matchedPlayer.canPause))
                            cursorShape: Qt.PointingHandCursor
                            onClicked: tipRoot._togglePlayer(tipRoot.matchedPlayer)
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 20
                        Layout.preferredHeight: 20
                        radius: Theme.windowRounding
                        opacity: (tipRoot.matchedPlayer && tipRoot.matchedPlayer.canGoNext) ? 1.0 : 0.4
                        color: nextM.containsMouse ? Theme.surfaceContainerHighest : "transparent"
                        BaseIcon {
                            anchors.centerIn: parent
                            icon: "skip-forward"
                            size: Theme.sf(13)
                            color: Theme.foreground
                        }
                        MouseArea {
                            id: nextM
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !!(tipRoot.matchedPlayer && tipRoot.matchedPlayer.canGoNext)
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (tipRoot.matchedPlayer) tipRoot.matchedPlayer.next()
                        }
                    }
                }
            }
        }
    }
}
