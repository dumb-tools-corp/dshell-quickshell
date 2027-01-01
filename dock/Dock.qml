import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import ".."
import "DockProjection.js" as Projection

// Desktop Application Dock.
PanelWindow {
    id: dockWindow

    required property var modelData
    screen: modelData

    // ---- Mode & orientation ----
    readonly property bool edgeToEdge: String(Config.dockStyle || "panel").toLowerCase() !== "floating"
    readonly property string dockPosition: {
        const p = String(Config.dockPosition || "bottom").toLowerCase();
        return (p === "left" || p === "right") ? p : "bottom";
    }
    readonly property string dockAlignment: {
        const a = String(Config.dockAlignment || "center").toLowerCase();
        return (a === "left" || a === "right") ? a : "center";
    }
    readonly property bool vertical: dockWindow.dockPosition !== "bottom"
    readonly property bool offsetEnabled: !dockWindow.edgeToEdge && !!Config.dockOffset

    // ---- Sizing with graceful auto-fit when many apps are open ----
    readonly property int requestedIconSize: Math.max(28, Math.min(56, Math.round(Number(Config.dockIconSize) || 40)))
    readonly property int itemSpacing: dockWindow.edgeToEdge ? 5 : 4
    readonly property int _itemAppCount: {
        const list = dockWindow.dockItems || [];
        let c = 0;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].kind !== "divider") c++;
        }
        return c;
    }
    readonly property int _itemDivCount: {
        const list = dockWindow.dockItems || [];
        let c = 0;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].kind === "divider") c++;
        }
        return c;
    }
    readonly property int availableMainSpan: {
        if (dockWindow.vertical) {
            const h = dockWindow.height > 0
                ? dockWindow.height
                : (dockWindow.screen ? Math.max(240, dockWindow.screen.height - dockWindow.barTopClearance) : 800);
            return Math.max(200, h - 16);
        }
        const w = dockWindow.width > 0
            ? dockWindow.width
            : (dockWindow.screen ? dockWindow.screen.width : 1280);
        return Math.max(300, w - 16);
    }
    readonly property int baseIconSize: {
        const req = dockWindow.requestedIconSize;
        const n = dockWindow._itemAppCount;
        if (n <= 0) return req;
        const edgeReserve = 24;
        const divReserve = dockWindow._itemDivCount * (dockWindow.edgeToEdge ? 12 : 10);
        const totalSlots = n + dockWindow._itemDivCount;
        const spacingReserve = Math.max(0, totalSlots - 1) * dockWindow.itemSpacing;
        const availForTiles = Math.max(120, dockWindow.availableMainSpan - edgeReserve - divReserve - spacingReserve);
        const maxTilePerApp = Math.floor(availForTiles / n);
        const fittedIcon = maxTilePerApp - 6;
        return Math.max(22, Math.min(req, fittedIcon));
    }
    readonly property int tileSize: dockWindow.baseIconSize + 6
    readonly property int maxTileSize: dockWindow.tileSize
    readonly property int dockThickness: dockWindow.tileSize + 14

    // ---- Surface color & transparency ----
    readonly property color dockSurfaceColor: Theme.surface
    readonly property real surfaceOpacity: Config.dockTransparent ? 0.0 : 1.0

    // Hyprland offsets surfaces with exclusiveZone >= 0 below Bar.qml automatically on both
    // Top and Overlay layers, so margins.top stays 0 for a flush join below the top bar.
    readonly property int barTopClearance: Theme.barHeight + Theme.barMargin
    readonly property bool reservesSpace: (!!Config.dockPinned || (!Config.dockAutoHide && !Config.dockDodgeWindows))
        && !dockWindow.activeWsFullscreen
    readonly property bool autoHideActive: !dockWindow.reservesSpace && (Config.dockAutoHide
        || dockWindow.activeWsFullscreen
        || (Config.dockDodgeWindows && dockWindow.hasBlockingWindow))
    readonly property int reservedEdgeSpace: dockWindow.reservesSpace
        ? (dockWindow.dockThickness + (dockWindow.edgeToEdge ? 0 : dockWindow.windowOffset))
        : 0

    anchors {
        top: dockWindow.vertical
        bottom: true
        left: !dockWindow.vertical || dockWindow.dockPosition === "left"
        right: !dockWindow.vertical || dockWindow.dockPosition === "right"
    }
    margins.top: 0
    margins.bottom: 0
    margins.left: 0
    margins.right: 0

    // Wide/tall enough so live window preview cards never clip (extra area is click-through via dockHitbox)
    implicitWidth: dockWindow.vertical
        ? Math.max(360, dockWindow.dockThickness + dockWindow.windowOffset + dockWindow.maxTileSize + 256)
        : 0
    implicitHeight: dockWindow.vertical
        ? 0
        : Math.max(288, dockWindow.maxTileSize + dockWindow.windowOffset + 236)
    color: "transparent"

    exclusionMode: dockWindow.reservesSpace ? ExclusionMode.Normal : ExclusionMode.Ignore
    exclusiveZone: dockWindow.reservedEdgeSpace
    WlrLayershell.layer: (autoHideActive || activeWsFullscreen || peekActive) ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.keyboardFocus: dockWindow.peekActive ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "quickshell-dock"

    // Live Wayland toplevel lookup for ScreencopyView window previews in DockTooltip.
    readonly property var _toplevelValues: (Hyprland.toplevels && Hyprland.toplevels.values)
        ? Hyprland.toplevels.values
        : []
    function waylandHandleFor(addr) {
        const clean = formatHyprAddr(addr);
        if (!clean) return null;
        const vals = dockWindow._toplevelValues || [];
        for (let i = 0; i < vals.length; i++) {
            const tl = vals[i];
            if (tl && tl.address && tl.wayland && formatHyprAddr(tl.address) === clean) {
                return tl.wayland;
            }
        }
        return null;
    }

    // Dynamic window displacement & restoration when reserving/releasing dock space:
    // - Tiled & snapped windows automatically resize via Hyprland's exclusiveZone.
    // - Overlapping floating windows (including maximized floating windows in lua:floating)
    //   are dynamically resized/moved out of the dock band and restored when space is released.
    property double _lastPinDisplaceMs: 0
    property string _lastDisplacedEdge: ""
    Timer {
        id: pinDisplaceTimer
        interval: 110
        repeat: false
        onTriggered: {
            if (dockWindow.reservesSpace) dockWindow.displaceOverlappingFloatingWindows();
            else dockWindow.restoreDisplacedFloatingWindows();
        }
    }

    function schedulePinDisplacement() {
        if (!dockWindow.reservesSpace) return;
        const now = Date.now();
        if (now - dockWindow._lastPinDisplaceMs < 360) return;
        pinDisplaceTimer.restart();
    }

    onReservesSpaceChanged: {
        dockWindow._lastPinDisplaceMs = 0;
        if (reservesSpace) {
            hideTimer.stop();
            peekTimer.stop();
            peekActive = false;
            dockShown = true;
            pinDisplaceTimer.restart();
        } else {
            pinDisplaceTimer.stop();
            restoreDisplacedFloatingWindows();
        }
    }
    onReservedEdgeSpaceChanged: {
        if (reservesSpace) {
            dockWindow._lastPinDisplaceMs = 0;
            pinDisplaceTimer.restart();
        }
    }
    onDockPositionChanged: {
        if (dockWindow._lastDisplacedEdge.length > 0 && dockWindow._lastDisplacedEdge !== dockWindow.dockPosition) {
            restoreDisplacedFloatingWindows();
        }
        if (reservesSpace) {
            dockWindow._lastPinDisplaceMs = 0;
            pinDisplaceTimer.restart();
        }
    }
    onActiveWsIdChanged: schedulePinDisplacement()

    Connections {
        target: ShellState
        function onDockClientsChanged() {
            if (Hyprland.refreshToplevels) Hyprland.refreshToplevels();
            dockWindow.schedulePinDisplacement();
        }
    }

    function displaceOverlappingFloatingWindows() {
        if (!dockWindow.reservesSpace || !dockWindow.screen) return;
        const monName = String(dockWindow.screen.name || "").replace(/[^A-Za-z0-9_.:-]/g, "");
        if (!monName) return;
        const edge = dockWindow.dockPosition; // "bottom" | "left" | "right"
        const res = Math.max(0, Math.round(dockWindow.reservedEdgeSpace));
        const gapTop = Math.max(0, Math.round(Theme.windowGapTop));
        const gapRight = Math.max(0, Math.round(Theme.windowGapRight));
        const gapBottom = Math.max(0, Math.round(Theme.windowGapBottom));
        const gapLeft = Math.max(0, Math.round(Theme.windowGapLeft));
        const barTop = Math.max(0, Math.round(dockWindow.barTopClearance));
        dockWindow._lastPinDisplaceMs = Date.now();
        dockWindow._lastDisplacedEdge = edge;

        const lua =
            "_G.__dshell_dock_saved = _G.__dshell_dock_saved or {}; " +
            "local saved = _G.__dshell_dock_saved; " +
            "local target_mon = nil; " +
            "for _, m in ipairs(hl.get_monitors() or {}) do if m and m.name == '" + monName + "' then target_mon = m; break end end; " +
            "if not target_mon then return end; " +
            "local mx = tonumber(target_mon.x) or 0; local my = tonumber(target_mon.y) or 0; " +
            "local sc = tonumber(target_mon.scale) or 1; if sc <= 0 then sc = 1 end; " +
            "local lw = math.floor(((tonumber(target_mon.width) or 1280) / sc) + 0.5); " +
            "local lh = math.floor(((tonumber(target_mon.height) or 720) / sc) + 0.5); " +
            "local tr = tonumber(target_mon.transform) or 0; if tr % 2 == 1 then lw, lh = lh, lw end; " +
            "local rv = type(target_mon.reserved) == 'table' and target_mon.reserved or {}; " +
            "local rl = tonumber(rv[1] or rv.left) or 0; local rt = math.max(" + barTop + ", tonumber(rv[2] or rv.top) or 0); " +
            "local rr = tonumber(rv[3] or rv.right) or 0; local rb = tonumber(rv[4] or rv.bottom) or 0; " +
            "if '" + edge + "' == 'left' then rl = math.max(rl, " + res + ") " +
            "elseif '" + edge + "' == 'right' then rr = math.max(rr, " + res + ") " +
            "else rb = math.max(rb, " + res + ") end; " +
            "local leftSafe = math.floor(mx + rl + " + gapLeft + " + 0.5); " +
            "local topSafe = math.floor(my + rt + " + gapTop + " + 0.5); " +
            "local rightSafe = math.floor(mx + lw - rr - " + gapRight + " + 0.5); " +
            "local bottomSafe = math.floor(my + lh - rb - " + gapBottom + " + 0.5); " +
            "local availW = math.max(240, rightSafe - leftSafe); " +
            "local availH = math.max(180, bottomSafe - topSafe); " +
            "local flushL = math.floor(mx + rl + 0.5); local flushT = math.floor(my + rt + 0.5); " +
            "local flushR = math.floor(mx + lw - rr + 0.5); local flushB = math.floor(my + lh - rb + 0.5); " +
            "local flushW = math.max(240, flushR - flushL); local flushH = math.max(180, flushB - flushT); " +
            "local function has_solo_tag(win) local ts = win and win.tags; if type(ts) ~= 'table' then return false end; for _, t in ipairs(ts) do if tostring(t or ''):gsub('%*$', '') == 'dshell-solo-fill' then return true end end; return false end; " +
            "for _, w in ipairs(hl.get_windows() or {}) do " +
            "  if w and w.mapped and w.floating and (not w.fullscreen or w.fullscreen == 0) then " +
            "    local ws = w.workspace; local ws_id = ws and tonumber(ws.id) or 0; " +
            "    local wmon = w.monitor; local wmon_name = wmon and wmon.name or ''; " +
            "    local pos = w.position or w.at; local sz = w.size; " +
            "    if ws_id > 0 and (wmon_name == '' or wmon_name == '" + monName + "') and pos and sz then " +
            "      local wx = math.floor((tonumber(pos.x or pos[1]) or 0) + 0.5); " +
            "      local wy = math.floor((tonumber(pos.y or pos[2]) or 0) + 0.5); " +
            "      local ww = math.floor((tonumber(sz.x or sz.w or sz[1]) or 0) + 0.5); " +
            "      local wh = math.floor((tonumber(sz.y or sz.h or sz[2]) or 0) + 0.5); " +
            "      local solo = has_solo_tag(w); " +
            "      local lS = solo and flushL or leftSafe; local tS = solo and flushT or topSafe; " +
            "      local rS = solo and flushR or rightSafe; local bS = solo and flushB or bottomSafe; " +
            "      local aW = solo and flushW or availW; local aH = solo and flushH or availH; " +
            "      local nx, ny, nw, nh = wx, wy, ww, wh; " +
            "      local hit = false; " +
            "      if '" + edge + "' == 'left' and wx < lS then " +
            "        hit = true; nw = math.min(ww, aW); nx = lS; if nx + nw > rS then nx = math.max(lS, rS - nw) end; " +
            "      elseif '" + edge + "' == 'right' and (wx + ww) > rS then " +
            "        hit = true; nw = math.min(ww, aW); nx = math.max(lS, rS - nw); " +
            "      elseif '" + edge + "' == 'bottom' and (wy + wh) > bS then " +
            "        hit = true; nh = math.min(wh, aH); ny = math.max(tS, bS - nh); " +
            "      end; " +
            "      if hit and (nx ~= wx or ny ~= wy or nw ~= ww or nh ~= wh) then " +
            "        local key = tostring(w.address); " +
            "        if not saved[key] then saved[key] = { mon = '" + monName + "', x = wx, y = wy, w = ww, h = wh } end; " +
            "        saved[key].nx = nx; saved[key].ny = ny; saved[key].nw = nw; saved[key].nh = nh; saved[key].edge = '" + edge + "'; " +
            "        local ref = 'address:' .. key; " +
            "        if nw ~= ww or nh ~= wh then pcall(hl.dispatch, hl.dsp.window.resize({ x = nw, y = nh, relative = false, window = ref })) end; " +
            "        if nx ~= wx or ny ~= wy then pcall(hl.dispatch, hl.dsp.window.move({ x = nx, y = ny, relative = false, window = ref })) end; " +
            "      end; " +
            "    end; " +
            "  end; " +
            "end; " +
            "if _G.__dshell_sync_solo_borders then pcall(_G.__dshell_sync_solo_borders) end";
        Quickshell.execDetached(["hyprctl", "eval", lua]);
        ShellState.scheduleOcclusionRefresh();
    }

    function restoreDisplacedFloatingWindows() {
        if (!dockWindow.screen) return;
        const monName = String(dockWindow.screen.name || "").replace(/[^A-Za-z0-9_.:-]/g, "");
        if (!monName) return;
        dockWindow._lastDisplacedEdge = "";
        const lua =
            "local saved = _G.__dshell_dock_saved; " +
            "if type(saved) ~= 'table' then return end; " +
            "local live = {}; " +
            "for _, w in ipairs(hl.get_windows() or {}) do if w and w.address then live[tostring(w.address)] = w end end; " +
            "for key, rec in pairs(saved) do " +
            "  if rec and rec.mon == '" + monName + "' then " +
            "    local w = live[key]; " +
            "    if w and w.mapped and w.floating and (not w.fullscreen or w.fullscreen == 0) then " +
            "      local pos = w.position or w.at; local sz = w.size; " +
            "      if pos and sz then " +
            "        local wx = math.floor((tonumber(pos.x or pos[1]) or 0) + 0.5); " +
            "        local wy = math.floor((tonumber(pos.y or pos[2]) or 0) + 0.5); " +
            "        local ww = math.floor((tonumber(sz.x or sz.w or sz[1]) or 0) + 0.5); " +
            "        local wh = math.floor((tonumber(sz.y or sz.h or sz[2]) or 0) + 0.5); " +
            "        local tol = 24; " +
            "        if math.abs(wx - (rec.nx or wx)) <= tol and math.abs(wy - (rec.ny or wy)) <= tol " +
            "           and math.abs(ww - (rec.nw or ww)) <= tol and math.abs(wh - (rec.nh or wh)) <= tol then " +
            "          local ref = 'address:' .. key; " +
            "          if rec.w and rec.h and (rec.w ~= ww or rec.h ~= wh) then pcall(hl.dispatch, hl.dsp.window.resize({ x = rec.w, y = rec.h, relative = false, window = ref })) end; " +
            "          if rec.x and rec.y and (rec.x ~= wx or rec.y ~= wy) then pcall(hl.dispatch, hl.dsp.window.move({ x = rec.x, y = rec.y, relative = false, window = ref })) end; " +
            "        end; " +
            "      end; " +
            "    end; " +
            "    saved[key] = nil; " +
            "  end; " +
            "end; " +
            "if _G.__dshell_sync_solo_borders then pcall(_G.__dshell_sync_solo_borders) end";
        Quickshell.execDetached(["hyprctl", "eval", lua]);
        ShellState.scheduleOcclusionRefresh();
    }

    mask: Region {
        item: dockHitbox
        regions: [
            Region {
                item: dockTooltip.interactiveRegionItem
            }
        ]
    }
    readonly property Item hitboxItem: dockHitbox

    // ---- Floating dock gap offset ----
    readonly property int sideGapSetting: dockWindow.vertical
        ? (dockWindow.dockPosition === "left" ? Theme.windowGapLeft : Theme.windowGapRight)
        : Theme.windowGapBottom
    readonly property int minSideOffset: Math.max(12, dockWindow.sideGapSetting + Theme.windowBorderSize * 2, Config.floatSnapGap)
    readonly property int measuredWindowGap: {
        const list = ShellState.dockClients || [];
        const wsId = dockWindow.activeWsId;
        const monW = dockWindow.screen ? dockWindow.screen.width : 0;
        const monH = dockWindow.screen ? dockWindow.screen.height : 0;
        const monX = Number(dockWindow.screen && dockWindow.screen.x) || 0;
        const monY = Number(dockWindow.screen && dockWindow.screen.y) || 0;
        if (monW <= 0 || monH <= 0) return -1;
        let best = -1;
        for (let i = 0; i < list.length; i++) {
            const c = list[i];
            if (!c || c.floating || c.fullscreen || c.minimized) continue;
            if (wsId > 0 && Number(c.wsId) !== wsId) continue;
            if (c.at && c.size) {
                let gap;
                if (dockWindow.vertical && dockWindow.dockPosition === "left") {
                    gap = Math.round(Number(c.at[0]) - monX);
                } else if (dockWindow.vertical) {
                    gap = Math.round((monX + monW) - (Number(c.at[0]) + Number(c.size[0])));
                } else {
                    gap = Math.round((monY + monH) - (Number(c.at[1]) + Number(c.size[1])));
                }
                if (gap >= 0 && gap <= 48 && (best < 0 || gap < best)) best = gap;
            }
        }
        return best;
    }
    readonly property int windowOffset: {
        if (!dockWindow.offsetEnabled) return 0;
        if (dockWindow.activeWsFullscreen) return dockWindow.minSideOffset;
        if (dockWindow.measuredWindowGap > 0) return Math.max(dockWindow.measuredWindowGap, dockWindow.minSideOffset);
        return dockWindow.minSideOffset;
    }

    Component.onCompleted: {
        restorePinnedIconCache();
        refreshFileThumbs();
        if (Hyprland.refreshToplevels) Hyprland.refreshToplevels();
        ShellState.scheduleOcclusionRefresh();
        publishDockInset();
        syncDockModel();
        if (dockWindow.reservesSpace) pinDisplaceTimer.restart();
    }
    Component.onDestruction: {
        if (dockWindow._insetScreenName.length > 0) {
            ShellState.setDockInset(dockWindow._insetScreenName, 0);
        }
    }

    readonly property var hyprMonitor: {
        if (!dockWindow.screen) return null;
        if (Hyprland.monitorFor) {
            const m = Hyprland.monitorFor(dockWindow.screen);
            if (m) return m;
        }
        if (Hyprland.monitors && Hyprland.monitors.values) {
            const vals = Hyprland.monitors.values;
            for (let i = 0; i < vals.length; i++) {
                if (vals[i] && vals[i].name === dockWindow.screen.name) return vals[i];
            }
        }
        return null;
    }

    readonly property int activeWsId: (hyprMonitor && hyprMonitor.activeWorkspace) ? hyprMonitor.activeWorkspace.id : -1

    // Derived per-monitor from ShellState.dockClients (zero hyprctl subprocess forks).
    readonly property bool activeWsFullscreen: {
        const list = ShellState.dockClients || [];
        const wsId = dockWindow.activeWsId;
        const monName = dockWindow.screen ? dockWindow.screen.name : "";
        for (let i = 0; i < list.length; i++) {
            const c = list[i];
            if (!c || c.minimized || !c.fullscreen) continue;
            const onWs = (wsId > 0 && Number(c.wsId) === wsId)
                || (wsId <= 0 && monName && c.monitorName === monName);
            if (onWs) return true;
        }
        return false;
    }

    readonly property bool hasBlockingWindow: {
        if (dockWindow.activeWsFullscreen) return true;
        const list = ShellState.dockClients || [];
        const wsId = dockWindow.activeWsId;
        const monName = dockWindow.screen ? dockWindow.screen.name : "";
        const monW = dockWindow.screen ? dockWindow.screen.width : 0;
        const monH = dockWindow.screen ? dockWindow.screen.height : 0;
        const monX = Number(dockWindow.screen && dockWindow.screen.x) || 0;
        const monY = Number(dockWindow.screen && dockWindow.screen.y) || 0;
        if (monW <= 0 || monH <= 0) return false;
        const offset = dockWindow.windowOffset;
        const thickness = dockWindow.dockThickness;
        const bandBottom = monH - thickness - offset;
        const bandSide = thickness + offset;
        for (let i = 0; i < list.length; i++) {
            const c = list[i];
            if (!c || c.minimized) continue;
            const onWs = (wsId > 0 && Number(c.wsId) === wsId)
                || (wsId <= 0 && monName && c.monitorName === monName);
            if (!onWs) continue;
            if (c.fullscreen) return true;
            if (!c.at || !c.size) continue;
            const wx = Number(c.at[0]) - monX;
            const wy = Number(c.at[1]) - monY;
            const ww = Number(c.size[0]);
            const wh = Number(c.size[1]);
            if (dockWindow.vertical) {
                if (dockWindow.dockPosition === "left") {
                    if (wx < bandSide) return true;
                } else {
                    if (wx + ww > monW - bandSide) return true;
                }
            } else if (wy + wh > bandBottom) {
                return true;
            }
        }
        return false;
    }

    readonly property bool pointerInside: hoverSensor.hovered || dockTooltip.pointerInPreviewZone
    readonly property real pointerX: hoverSensor.hovered ? (dockHitbox.x + hoverSensor.point.position.x) : -1
    readonly property real pointerY: hoverSensor.hovered ? (dockHitbox.y + hoverSensor.point.position.y) : -1
    readonly property bool softwareRendering: String(Quickshell.env("QT_QUICK_BACKEND") || "").trim().toLowerCase() === "software"
        || GraphicsInfo.api === GraphicsInfo.Software

    // Shared gliding tooltip state with grace period + safe-triangle aim-lock
    property var hoveredTip: null
    property var _pendingTip: null

    Timer {
        id: tipGraceTimer
        interval: 260
        repeat: false
        onTriggered: {
            if (!dockWindow.pointerInside) {
                dockWindow.hoveredTip = null;
                dockWindow._pendingTip = null;
            } else if (!dockTooltip.pointerInPreviewZone && dockWindow._pendingTip) {
                dockWindow.hoveredTip = dockWindow._pendingTip;
                dockWindow._pendingTip = null;
            }
        }
    }

    Timer {
        id: aimSwitchTimer
        interval: 320
        repeat: false
        onTriggered: {
            if (dockWindow._pendingTip && !dockTooltip.pointerInPreviewZone) {
                dockWindow.hoveredTip = dockWindow._pendingTip;
                dockWindow._pendingTip = null;
            }
        }
    }

    function setHoveredTip(info) {
        tipGraceTimer.stop();
        if (dockTooltip.interactiveOpen
                && dockWindow.hoveredTip
                && info
                && info.key !== dockWindow.hoveredTip.key
                && dockWindow.pointerX >= 0
                && dockTooltip.isPointInSafeTriangle(dockWindow.pointerX, dockWindow.pointerY)) {
            dockWindow._pendingTip = info;
            aimSwitchTimer.restart();
            return;
        }
        aimSwitchTimer.stop();
        dockWindow._pendingTip = null;
        dockWindow.hoveredTip = info;
    }

    function clearHoveredTipImmediate() {
        tipGraceTimer.stop();
        aimSwitchTimer.stop();
        dockWindow._pendingTip = null;
        dockWindow.hoveredTip = null;
    }

    function clearHoveredTip(key) {
        if (!key) {
            clearHoveredTipImmediate();
            return;
        }
        if (dockWindow.hoveredTip && dockWindow.hoveredTip.key === key) {
            if (dockTooltip.interactiveOpen) tipGraceTimer.restart();
            else dockWindow.hoveredTip = null;
        }
    }

    function onPreviewZoneEntered() {
        tipGraceTimer.stop();
        aimSwitchTimer.stop();
        hideTimer.stop();
        dockWindow._pendingTip = null;
    }

    function onPreviewZoneExited() {
        if (!hoverSensor.hovered) {
            tipGraceTimer.restart();
            if (dockWindow.autoHideActive && dockWindow.contextMenuMode === "") {
                hideTimer.restart();
            }
        }
    }

    onPointerInsideChanged: {
        if (pointerInside) {
            tipGraceTimer.stop();
            hideTimer.stop();
        } else {
            if (dockTooltip.interactiveOpen) tipGraceTimer.restart();
            else dockWindow.hoveredTip = null;
            if (dockWindow.autoHideActive && dockWindow.contextMenuMode === "") {
                hideTimer.restart();
            }
        }
    }
    onDockShownChanged: if (!dockShown) clearHoveredTipImmediate()

    // Drag-to-reorder state
    property string draggingKind: ""
    property int draggingIndex: -1
    property int dragTargetIndex: -1

    // Right-click app/file context menu state
    property string contextMenuMode: "" // "" | "item"
    property var contextMenuItem: null
    property real contextMenuX: 0
    property real contextMenuY: 0

    property bool dockShown: !autoHideActive
    property bool peekActive: false

    function activateDockSlot(slotNumber) {
        const idx = Number(slotNumber);
        if (isNaN(idx) || idx < 1 || idx > 35) return false;
        const items = dockWindow.dockItems || [];
        for (let i = 0; i < items.length; i++) {
            const it = items[i];
            if (it && it.kind !== "divider" && Number(it.slotNumber) === idx) {
                dockWindow.dismissPeek();
                dockWindow.activateItem(it, false);
                return true;
            }
        }
        dockWindow.dismissPeek();
        return false;
    }

    function peek(durationMs) {
        if (!Config.showDock) return;
        if (dockWindow.peekActive && dockWindow.contextMenuMode === "") {
            dockWindow.dismissPeek();
            return;
        }
        hideTimer.stop();
        dockWindow.dockShown = true;
        dockWindow.peekActive = true;
        ShellState.scheduleOcclusionRefresh();
        const ms = Math.max(800, Math.min(10000, Math.round(Number(durationMs) || 3500)));
        peekTimer.interval = ms;
        peekTimer.restart();
        Qt.callLater(() => dockPeekKeyScope.forceActiveFocus());
    }

    function dismissPeek() {
        peekTimer.stop();
        dockWindow.peekActive = false;
        if (dockWindow.autoHideActive && !dockWindow.pointerInside && dockWindow.contextMenuMode === "") {
            dockWindow.dockShown = false;
        }
    }

    // Publish the visible bottom dock inset so OSD and notifications stack above it.
    readonly property int dockReservedBottom: (dockWindow.dockShown && !dockWindow.vertical)
        ? (dockWindow.windowOffset + dockWindow.dockThickness + 8)
        : 0
    property string _insetScreenName: ""

    function publishDockInset() {
        const name = dockWindow.screen ? String(dockWindow.screen.name || "") : "";
        if (dockWindow._insetScreenName.length > 0 && dockWindow._insetScreenName !== name) {
            ShellState.setDockInset(dockWindow._insetScreenName, 0);
        }
        dockWindow._insetScreenName = name;
        if (name.length > 0) ShellState.setDockInset(name, dockWindow.dockReservedBottom);
    }

    onScreenChanged: publishDockInset()
    onDockReservedBottomChanged: publishDockInset()

    onAutoHideActiveChanged: {
        if (autoHideActive) {
            if (!pointerInside && contextMenuMode === "" && !peekActive) dockShown = false;
        } else {
            hideTimer.stop();
            peekTimer.stop();
            peekActive = false;
            dockShown = true;
        }
    }

    onContextMenuModeChanged: {
        if (contextMenuMode !== "") {
            dockWindow.hoveredTip = null;
            hideTimer.stop();
            peekTimer.stop();
            peekActive = false;
        } else if (dockWindow.autoHideActive && !dockWindow.pointerInside) {
            hideTimer.restart();
        }
    }

    Timer {
        id: hideTimer
        interval: 350
        repeat: false
        onTriggered: if (dockWindow.autoHideActive && !dockWindow.pointerInside && dockWindow.contextMenuMode === "" && !dockWindow.peekActive) dockWindow.dockShown = false
    }

    Timer {
        id: peekTimer
        interval: 2600
        repeat: false
        onTriggered: {
            dockWindow.peekActive = false;
            if (dockWindow.autoHideActive && !dockWindow.pointerInside && dockWindow.contextMenuMode === "") {
                dockWindow.dockShown = false;
            }
        }
    }

    // ---- File thumbnails (persistent XDG cache via dctl thumbnail) ----
    property var fileThumbCache: ({})
    property int _thumbRev: 0
    property bool _thumbRefreshPending: false

    Process {
        id: thumbProc
        stdout: StdioCollector {
            onStreamFinished: {
                let parsed = null;
                try { parsed = JSON.parse(String(text || "{}")); } catch (e) { return; }
                const items = (parsed && Array.isArray(parsed.items)) ? parsed.items : [];
                const next = Object.assign({}, dockWindow.fileThumbCache || {});
                let changed = false;
                for (let i = 0; i < items.length; i++) {
                    const item = items[i];
                    if (!item) continue;
                    const src = String(item.path || "");
                    if (!src) continue;
                    const rawThumb = String(item.thumbPath || "");
                    const url = rawThumb.length > 0
                        ? (rawThumb.startsWith("file://") ? rawThumb : ("file://" + rawThumb))
                        : "";
                    if (next[src] !== url) {
                        next[src] = url;
                        changed = true;
                    }
                }
                if (changed) {
                    dockWindow.fileThumbCache = next;
                    dockWindow._thumbRev++;
                    dockWindow._schedulePinnedIconCacheSave();
                }
            }
        }
        onRunningChanged: {
            if (!running && dockWindow._thumbRefreshPending) {
                dockWindow._thumbRefreshPending = false;
                Qt.callLater(() => dockWindow.refreshFileThumbs());
            }
        }
    }

    function refreshFileThumbs() {
        const files = Config.dockPinnedFiles || [];
        const targets = [];
        for (let i = 0; i < files.length; i++) {
            const raw = String(files[i] || "").trim();
            if (!raw || isFolderPath(raw)) continue;
            const p = Config.expandHome(raw);
            if (targets.indexOf(p) < 0) targets.push(p);
        }
        if (targets.length === 0) return;
        if (thumbProc.running) {
            dockWindow._thumbRefreshPending = true;
            return;
        }
        thumbProc.command = [Config.helperBin, "thumbnail", "--scale", "128"].concat(targets);
        thumbProc.running = true;
    }

    Connections {
        target: Config
        function onDockPinnedFilesChanged() {
            dockWindow.refreshFileThumbs();
            dockWindow._schedulePinnedIconCacheSave();
        }
        function onDockPinnedAppsChanged() { dockWindow._schedulePinnedIconCacheSave(); }
    }

    // ---- Persistent pinned item icon cache ----
    property bool _pinnedIconCacheReady: false
    property int _pinnedIconCacheRev: 0
    readonly property var _pinnedIconCacheState: ({
        apps: {},
        files: {},
        savedIconsJson: "",
        savedThumbsJson: ""
    })

    Timer {
        id: pinnedIconCacheSaveTimer
        interval: 500
        repeat: false
        onTriggered: dockWindow.savePinnedIconCache()
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() {
            if (RuntimeState.isLoaded) dockWindow.restorePinnedIconCache();
        }
    }

    function restorePinnedIconCache() {
        if (dockWindow._pinnedIconCacheReady || !RuntimeState.isLoaded) return;
        const state = dockWindow._pinnedIconCacheState;
        const cachedIcons = RuntimeState.getCache("dock_pinned_icons", 30 * 24 * 60 * 60 * 1000, "v1");
        if (cachedIcons && cachedIcons.hit && cachedIcons.data && typeof cachedIcons.data === "object") {
            const data = cachedIcons.data;
            const apps = (data.apps && typeof data.apps === "object") ? data.apps : {};
            for (const id in apps) {
                if (!Object.prototype.hasOwnProperty.call(state.apps, id)) {
                    state.apps[id] = apps[id];
                }
            }
            const files = (data.files && typeof data.files === "object") ? data.files : {};
            for (const path in files) {
                if (!Object.prototype.hasOwnProperty.call(state.files, path)) {
                    state.files[path] = files[path];
                }
            }
            state.savedIconsJson = JSON.stringify({ apps: apps, files: files });
        }
        const cachedThumbs = RuntimeState.getCache("dock_pinned_thumbs", 30 * 24 * 60 * 60 * 1000, "v1");
        if (cachedThumbs && cachedThumbs.hit && cachedThumbs.data && typeof cachedThumbs.data === "object") {
            const current = dockWindow.fileThumbCache || {};
            const merged = Object.assign({}, current);
            let added = false;
            for (const path in cachedThumbs.data) {
                const url = String(cachedThumbs.data[path] || "");
                if (url.length > 0 && !merged[path]) {
                    merged[path] = url;
                    added = true;
                }
            }
            if (added) {
                dockWindow.fileThumbCache = merged;
                dockWindow._thumbRev++;
            }
            state.savedThumbsJson = JSON.stringify(cachedThumbs.data);
        }
        dockWindow._pinnedIconCacheReady = true;
        dockWindow._pinnedIconCacheRev++;
    }

    function _schedulePinnedIconCacheSave() {
        if (!RuntimeState.isLoaded || !dockWindow._pinnedIconCacheReady) return;
        pinnedIconCacheSaveTimer.restart();
    }

    function savePinnedIconCache() {
        if (!RuntimeState.isLoaded || !dockWindow._pinnedIconCacheReady) return;
        const state = dockWindow._pinnedIconCacheState;
        const pinnedApps = Config.dockPinnedApps || [];
        const pinnedFiles = Config.dockPinnedFiles || [];
        const allowedApps = {};
        for (let i = 0; i < pinnedApps.length; i++) {
            const id = normalizeId(pinnedApps[i]);
            if (id) allowedApps[id] = true;
        }
        const allowedFiles = {};
        for (let i = 0; i < pinnedFiles.length; i++) {
            const path = String(pinnedFiles[i] || "").trim();
            if (path) allowedFiles[path] = true;
        }
        const apps = {};
        for (const id in state.apps) {
            if (allowedApps[id]) apps[id] = state.apps[id];
        }
        const files = {};
        for (const path in state.files) {
            if (allowedFiles[path]) files[path] = state.files[path];
        }
        state.apps = apps;
        state.files = files;
        const iconsJson = JSON.stringify({ apps: apps, files: files });
        if (iconsJson !== state.savedIconsJson) {
            state.savedIconsJson = iconsJson;
            RuntimeState.setCache("dock_pinned_icons", { apps: apps, files: files }, "v1");
        }
        const thumbs = {};
        const fileThumbs = dockWindow.fileThumbCache || {};
        for (const path in allowedFiles) {
            const url = String(fileThumbs[path] || "");
            if (url.length > 0) thumbs[path] = url;
        }
        const thumbsJson = JSON.stringify(thumbs);
        if (thumbsJson !== state.savedThumbsJson) {
            state.savedThumbsJson = thumbsJson;
            RuntimeState.setCache("dock_pinned_thumbs", thumbs, "v1");
        }
    }

    // ---- Desktop entry, icon & window resolution helpers (delegated to DockProjection.js) ----
    function normalizeId(raw) { return Projection.normalizeId(raw); }

    function resolveEntry(appId) {
        if (!appId || typeof DesktopEntries === "undefined") return null;
        return DesktopEntries.heuristicLookup(appId) || null;
    }

    function canonicalKey(raw, entry) { return Projection.canonicalKey(raw, entry); }
    function appAliasKeys(raw, entry) { return Projection.appAliasKeys(raw, entry); }
    function aliasSetsOverlap(a, b) { return Projection.aliasSetsOverlap(a, b); }

    function resolveIcon(appId, entry) {
        if (entry && entry.icon) {
            const p = Quickshell.iconPath(entry.icon, true);
            if (p) return p;
        }
        return Quickshell.iconPath(appId, true) || "";
    }

    readonly property var _desktopEntries: (typeof DesktopEntries !== "undefined" && DesktopEntries && DesktopEntries.applications)
        ? DesktopEntries.applications.values
        : []

    function resolvePinnedAppIcon(appId, entry) {
        const id = normalizeId(appId);
        const state = dockWindow._pinnedIconCacheState;
        const iconName = (entry && entry.icon) ? String(entry.icon) : "";
        const rec = id ? state.apps[id] : null;
        if (rec && typeof rec === "object") {
            const cachedPath = String(rec.path || "");
            const cachedIcon = String(rec.icon || "");
            if (cachedPath.length > 0 && (!iconName || cachedIcon === iconName)) {
                return cachedPath;
            }
        }
        const resolved = dockWindow.resolveIcon(appId, entry);
        if (id && resolved) {
            state.apps[id] = { icon: iconName, path: resolved };
            dockWindow._schedulePinnedIconCacheSave();
        }
        return resolved;
    }

    function fileDisplayName(path) {
        const clean = String(path || "").replace(/\/+$/, "");
        const idx = clean.lastIndexOf("/");
        return idx >= 0 ? clean.slice(idx + 1) : clean;
    }

    function isImageFile(path) {
        return /\.(png|jpe?g|webp|svg|gif|bmp)$/i.test(String(path || ""));
    }

    function isFolderPath(path) {
        const lower = String(path || "").toLowerCase();
        const name = fileDisplayName(path);
        return lower.endsWith("/") || name.lastIndexOf(".") <= 0;
    }

    function firstThemeIcon(names) {
        for (let i = 0; i < names.length; i++) {
            const p = Quickshell.iconPath(names[i], true);
            if (p && p.length > 0) return p;
        }
        return "";
    }

    function resolveFileIcon(path) {
        const _tr = dockWindow._thumbRev;
        const lower = String(path || "").toLowerCase();
        const state = dockWindow._pinnedIconCacheState;
        const cachedIcon = String(state.files[path] || "");
        if (isImageFile(lower)) {
            const imageUrl = "file://" + path;
            if (cachedIcon === imageUrl) return imageUrl;
            state.files[path] = imageUrl;
            dockWindow._schedulePinnedIconCacheSave();
            return imageUrl;
        }
        if (dockWindow.fileThumbCache && dockWindow.fileThumbCache[path]) return dockWindow.fileThumbCache[path];
        if (cachedIcon.length > 0) return cachedIcon;
        const name = fileDisplayName(path);
        let resolved = "";
        if (isFolderPath(path)) {
            const n = name.toLowerCase();
            if (n === "downloads") resolved = firstThemeIcon(["folder-download", "folder", "inode-directory"]);
            else if (n === "documents") resolved = firstThemeIcon(["folder-documents", "folder", "inode-directory"]);
            else if (n === "pictures") resolved = firstThemeIcon(["folder-pictures", "folder", "inode-directory"]);
            else if (n === "music") resolved = firstThemeIcon(["folder-music", "folder", "inode-directory"]);
            else if (n === "videos") resolved = firstThemeIcon(["folder-videos", "folder", "inode-directory"]);
            else if (n === "desktop") resolved = firstThemeIcon(["user-desktop", "folder", "inode-directory"]);
            else resolved = firstThemeIcon(["folder", "inode-directory", "folder-symbolic"]);
        } else if (/\.(mp4|mkv|webm|mov)$/.test(lower)) {
            resolved = firstThemeIcon(["video-x-generic", "media-playback-start"]);
        } else if (/\.(mp3|flac|ogg|wav)$/.test(lower)) {
            resolved = firstThemeIcon(["audio-x-generic"]);
        } else if (/\.(zip|tar|gz|xz|zst|7z)$/.test(lower)) {
            resolved = firstThemeIcon(["package-x-generic", "application-x-archive"]);
        } else if (/\.(csv|xls|xlsx|ods)$/.test(lower)) {
            resolved = firstThemeIcon(["x-office-spreadsheet", "text-x-generic"]);
        } else {
            resolved = firstThemeIcon(["x-office-document", "text-x-generic", "application-x-generic"]);
        }
        if (resolved) {
            state.files[path] = resolved;
            dockWindow._schedulePinnedIconCacheSave();
        }
        return resolved;
    }

    function resolveFileFallbackGlyph(path) {
        const lower = String(path || "").toLowerCase();
        if (isFolderPath(path)) return "folder";
        if (isImageFile(lower)) return "image";
        if (/\.(mp4|mkv|webm|mov)$/.test(lower)) return "film";
        if (/\.(mp3|flac|ogg|wav)$/.test(lower)) return "file-audio";
        if (/\.(zip|tar|gz|xz|zst|7z)$/.test(lower)) return "folder-archive";
        if (/\.(csv|xls|xlsx|ods)$/.test(lower)) return "table";
        return "file-text";
    }

    function togglePinApp(appId) {
        const targetAliases = appAliasKeys(appId, resolveEntry(appId));
        if (targetAliases.length === 0) return;
        const cur = (Config.dockPinnedApps || []).slice();
        const idx = cur.findIndex(x => aliasSetsOverlap(appAliasKeys(x, resolveEntry(x)), targetAliases));
        if (idx >= 0) cur.splice(idx, 1);
        else cur.push(appId);
        Config.set("dockPinnedApps", cur);
    }

    function addPinnedFile(rawUrl) {
        let path = String(rawUrl || "").trim();
        if (!path) return;
        if (path.startsWith("file://")) {
            const rawPath = path.slice(7);
            try { path = decodeURIComponent(rawPath); } catch (e) { path = rawPath; }
        }
        if (path.endsWith(".desktop")) {
            const base = fileDisplayName(path).replace(/\.desktop$/, "");
            togglePinApp(base);
            return;
        }
        const cur = (Config.dockPinnedFiles || []).slice();
        if (cur.indexOf(path) === -1) {
            cur.push(path);
            Config.set("dockPinnedFiles", cur);
        }
    }

    function removePinnedFile(path) {
        const cur = (Config.dockPinnedFiles || []).filter(p => p !== path);
        Config.set("dockPinnedFiles", cur);
    }

    function movePinnedItem(kind, fromIdx, toIdx) {
        if (fromIdx < 0 || toIdx < 0 || fromIdx === toIdx) return;
        const key = (kind === "file") ? "dockPinnedFiles" : "dockPinnedApps";
        const cur = (kind === "file" ? (Config.dockPinnedFiles || []) : (Config.dockPinnedApps || [])).slice();
        if (fromIdx >= cur.length || toIdx >= cur.length) return;
        const moved = cur.splice(fromIdx, 1)[0];
        cur.splice(toIdx, 0, moved);
        Config.set(key, cur);
    }

    function formatHyprAddr(raw) { return Projection.formatHyprAddr(raw); }

    readonly property var runningGroups: {
        const _de = dockWindow._desktopEntries;
        return Projection.buildRunningGroups(
            ShellState.dockClients || [],
            ShellState.activeWindowAddress,
            dockWindow.resolveEntry
        );
    }

    function runningGroupForAliases(aliases) {
        const groups = dockWindow.runningGroups || [];
        for (let i = 0; i < groups.length; i++) {
            if (aliasSetsOverlap(groups[i].aliases || [], aliases)) return groups[i];
        }
        return null;
    }

    readonly property var runningTrayItems: {
        const _de = dockWindow._desktopEntries;
        const vals = (SystemTray.items && SystemTray.items.values) ? SystemTray.items.values : [];
        const out = [];
        for (let i = 0; i < vals.length; i++) {
            const it = vals[i];
            if (!it) continue;
            const rawId = String(it.id || "").trim();
            const rawTitle = String(it.title || "").trim();
            const primary = rawId || rawTitle;
            if (!primary) continue;
            const entry = resolveEntry(primary) || (rawTitle && rawTitle !== primary ? resolveEntry(rawTitle) : null);
            const aliases = appAliasKeys(primary, entry);
            if (rawTitle && rawTitle !== primary) {
                const ta = appAliasKeys(rawTitle, entry);
                for (let k = 0; k < ta.length; k++) {
                    if (aliases.indexOf(ta[k]) < 0) aliases.push(ta[k]);
                }
            }
            out.push({ item: it, aliases: aliases });
        }
        return out;
    }

    function trayItemForAliases(aliases) {
        const list = dockWindow.runningTrayItems || [];
        for (let i = 0; i < list.length; i++) {
            if (aliasSetsOverlap(list[i].aliases || [], aliases)) return list[i].item;
        }
        return null;
    }

    // Stable first-seen order for unpinned running apps so focusing between them
    // never swaps their positions on the dock. Stored inside a plain JS object so
    // mutating order/seq inside bindings does not emit change signals or loop.
    readonly property var _unpinnedTracker: ({ order: {}, seq: 0 })

    readonly property var dockItems: {
        if (!dockWindow._pinnedIconCacheReady) return [];
        const _de = dockWindow._desktopEntries;
        const _tr = dockWindow._thumbRev;
        const _ir = dockWindow._pinnedIconCacheRev;
        return Projection.buildDockItems({
            pinnedApps: Config.dockPinnedApps || [],
            pinnedFiles: Config.dockPinnedFiles || [],
            runningGroups: dockWindow.runningGroups || [],
            unpinnedTracker: dockWindow._unpinnedTracker,
            resolveEntry: dockWindow.resolveEntry,
            resolvePinnedAppIcon: dockWindow.resolvePinnedAppIcon,
            resolveIcon: dockWindow.resolveIcon,
            resolveTrayItem: dockWindow.trayItemForAliases,
            resolveFileIcon: dockWindow.resolveFileIcon,
            resolveFileFallbackGlyph: dockWindow.resolveFileFallbackGlyph,
            fileDisplayName: dockWindow.fileDisplayName
        });
    }

    // Incremental ListModel backing dock Repeaters so focus/window updates never recreate icon delegates.
    ListModel { id: dockModel }
    property var _dockItemMap: ({})
    property int _dockDataRev: 0
    readonly property var _emptyDockItem: ({
        kind: "divider", key: "", appId: "", path: "", name: "",
        entry: null, icon: "", fallbackGlyph: "file-text",
        running: false, focused: false, windows: [], trayItem: null,
        pinned: false, pinnedIndex: -1, slotNumber: 0
    })

    function syncDockModel() {
        const items = dockWindow.dockItems || [];
        const nextMap = {};
        const nextKeys = [];
        for (let i = 0; i < items.length; i++) {
            const it = items[i];
            if (!it || !it.key) continue;
            nextMap[it.key] = it;
            nextKeys.push(it.key);
        }
        dockWindow._dockItemMap = nextMap;
        dockWindow._dockDataRev++;

        if (dockModel.count === nextKeys.length) {
            let same = true;
            for (let i = 0; i < nextKeys.length; i++) {
                if (dockModel.get(i).key !== nextKeys[i]) { same = false; break; }
            }
            if (same) return;
        }

        for (let i = dockModel.count - 1; i >= 0; i--) {
            if (!nextMap[dockModel.get(i).key]) dockModel.remove(i, 1);
        }
        for (let i = 0; i < nextKeys.length; i++) {
            const want = nextKeys[i];
            if (i < dockModel.count && dockModel.get(i).key === want) continue;
            let found = -1;
            for (let j = i + 1; j < dockModel.count; j++) {
                if (dockModel.get(j).key === want) { found = j; break; }
            }
            if (found >= 0) dockModel.move(found, i, 1);
            else dockModel.insert(i, { key: want });
        }
    }

    onDockItemsChanged: syncDockModel()

    // ---- App launching & window actions ----
    readonly property var _scrubEnvArgs: [
        "env",
        "-u", "QT_QUICK_BACKEND",
        "-u", "QSG_RENDER_LOOP",
        "-u", "QT_LOGGING_RULES",
        "-u", "MALLOC_CONF",
        "-u", "MALLOC_TRIM_THRESHOLD_",
        "-u", "MEMORY_PRESSURE_WATCH",
        "-u", "MEMORY_PRESSURE_WRITE",
        "--"
    ]

    function terminalExecArgs(cmd) {
        const term = String(Config.terminalCmd || "ghostty").trim() || "ghostty";
        const base = term.slice(term.lastIndexOf("/") + 1).toLowerCase();
        if (base === "wezterm") return [term, "start", "--"].concat(cmd);
        if (base === "kitty") return [term, "--"].concat(cmd);
        return [term, "-e"].concat(cmd);
    }

    function _cleanDesktopArgs(args) {
        const cleaned = [];
        for (let i = 0; i < args.length; i++) {
            const tok = String(args[i] || "");
            if (tok === "%u" || tok === "%U" || tok === "%f" || tok === "%F"
                    || tok === "%i" || tok === "%c" || tok === "%k"
                    || tok === "@@" || tok === "@@u") continue;
            cleaned.push(tok);
        }
        return cleaned;
    }

    function spawnScoped(args, workDir) {
        if (!args || args.length === 0) return;
        const cleaned = dockWindow._cleanDesktopArgs(args);
        if (cleaned.length === 0) return;
        const isFlatpak = cleaned.some(a => {
            const s = String(a || "").toLowerCase();
            return s === "flatpak" || s.endsWith("/flatpak");
        });
        const isAppImage = cleaned.some(a => /\.appimage$/i.test(String(a || "")));
        if (isFlatpak) {
            const fpCmd = [
                "sh", "-c",
                "if [ -n \"$XDG_RUNTIME_DIR\" ] && [ -d \"$XDG_RUNTIME_DIR/.flatpak-helper\" ]; then " +
                "  _fp_ok=0; for _fp_p in \"$XDG_RUNTIME_DIR/.flatpak-helper\"/pkcs11-flatpak-*; do [ -e \"$_fp_p\" ] && _fp_ok=1 && break; done; " +
                "  [ \"$_fp_ok\" -eq 1 ] || systemctl --user restart flatpak-session-helper.service >/dev/null 2>&1 || true; " +
                "fi; exec \"$@\"",
                "_"
            ];
            for (let i = 0; i < dockWindow._scrubEnvArgs.length; i++) fpCmd.push(dockWindow._scrubEnvArgs[i]);
            for (let i = 0; i < cleaned.length; i++) fpCmd.push(cleaned[i]);
            Quickshell.execDetached(fpCmd);
            return;
        }
        if (isAppImage) {
            const direct = [];
            for (let i = 0; i < dockWindow._scrubEnvArgs.length; i++) direct.push(dockWindow._scrubEnvArgs[i]);
            for (let i = 0; i < cleaned.length; i++) direct.push(cleaned[i]);
            Quickshell.execDetached(direct);
            return;
        }
        const cmd = ["systemd-run", "--user", "--scope", "--slice=app.slice", "--collect"];
        if (workDir && String(workDir).length > 0) cmd.push("--working-directory=" + String(workDir));
        cmd.push("--");
        for (let i = 0; i < dockWindow._scrubEnvArgs.length; i++) cmd.push(dockWindow._scrubEnvArgs[i]);
        for (let i = 0; i < cleaned.length; i++) cmd.push(cleaned[i]);
        Quickshell.execDetached(cmd);
    }

    function launchApp(item) {
        if (!item) return;
        if (item.kind === "file") {
            const p = String(item.path || "");
            if (/\.appimage$/i.test(p)) {
                Quickshell.execDetached(
                    dockWindow._scrubEnvArgs.concat([
                        "sh", "-c",
                        "if [ -x \"$1\" ]; then exec \"$1\"; elif command -v gio >/dev/null 2>&1; then exec gio open -- \"$1\"; else exec xdg-open \"$1\"; fi",
                        "_", p
                    ])
                );
                return;
            }
            dockWindow.spawnScoped([
                "sh", "-c",
                'if command -v gio >/dev/null 2>&1; then exec gio open "$1"; else exec xdg-open "$1"; fi',
                "_", p
            ]);
            return;
        }
        const entry = item.entry || dockWindow.resolveEntry(item.appId);
        const cmd = (entry && entry.command && entry.command.length > 0) ? Array.from(entry.command) : null;
        if (cmd) {
            dockWindow.spawnScoped(entry.runInTerminal ? dockWindow.terminalExecArgs(cmd) : cmd, entry.workingDirectory || "");
        } else {
            dockWindow.spawnScoped(["gtk-launch", String(item.appId || "")]);
        }
    }

    function focusWindowAddr(addr, isMin) {
        const cleanAddr = formatHyprAddr(addr);
        if (!cleanAddr) return;
        if (isMin) {
            Quickshell.execDetached([
                "hyprctl", "eval",
                "if hypr_floating_layout and hypr_floating_layout.restore_minimized then "
                    + "hypr_floating_layout.restore_minimized('" + cleanAddr + "') "
                    + "else hl.dispatch(hl.dsp.focus({ window = 'address:" + cleanAddr + "' })); "
                    + "hl.dispatch(hl.dsp.window.bring_to_top()) end"
            ]);
        } else {
            Quickshell.execDetached([
                "hyprctl", "eval",
                "hl.dispatch(hl.dsp.focus({ window = 'address:" + cleanAddr + "' })); "
                    + "hl.dispatch(hl.dsp.window.bring_to_top())"
            ]);
        }
        ShellState.scheduleOcclusionRefresh();
    }

    function minimizeWindowAddr(addr) {
        const cleanAddr = formatHyprAddr(addr);
        if (!cleanAddr) return;
        Quickshell.execDetached([
            "hyprctl", "eval",
            "local w = hl.get_window('address:" + cleanAddr + "'); "
                + "if w and hypr_floating_layout and hypr_floating_layout.minimize_window then "
                + "hypr_floating_layout.minimize_window(w) end"
        ]);
        ShellState.scheduleOcclusionRefresh();
    }

    function dockIconTargetForWindow(addr, className, initialClass) {
        if (!dockWindow.visible || !dockWindow.dockShown || !dockWindow.screen || !dockWindow.contentItem) return null;
        const rep = dockWindow.vertical ? colRepeater : rowRepeater;
        if (!rep || rep.count <= 0) return null;
        const cleanAddr = formatHyprAddr(addr);
        const normCls = Projection.normalizeAppId(className || "");
        const normInit = Projection.normalizeAppId(initialClass || "");
        const normClsTail = normCls.indexOf(".") >= 0 ? normCls.slice(normCls.lastIndexOf(".") + 1) : normCls;
        const normInitTail = normInit.indexOf(".") >= 0 ? normInit.slice(normInit.lastIndexOf(".") + 1) : normInit;

        let matchedSlot = null;
        let fallbackSlot = null;
        for (let i = 0; i < rep.count; i++) {
            const slot = rep.itemAt(i);
            if (!slot || slot.isDivider) continue;
            const it = slot.itemData;
            if (!it || it.kind !== "app") continue;
            if (cleanAddr && Array.isArray(it.windows)) {
                for (let j = 0; j < it.windows.length; j++) {
                    if (it.windows[j] && formatHyprAddr(it.windows[j].address) === cleanAddr) {
                        matchedSlot = slot;
                        break;
                    }
                }
            }
            if (matchedSlot) break;
            if (!fallbackSlot && (normCls || normInit)) {
                const itId = Projection.normalizeAppId(it.appId || it.key || "");
                const itTail = itId.indexOf(".") >= 0 ? itId.slice(itId.lastIndexOf(".") + 1) : itId;
                if (itId && (itId === normCls || itId === normInit
                    || (itTail.length >= 2 && (itTail === normClsTail || itTail === normInitTail)))) {
                    fallbackSlot = slot;
                }
            }
        }
        const chosen = matchedSlot || fallbackSlot;
        if (!chosen) return null;
        const pt = chosen.mapToItem(dockWindow.contentItem, chosen.width * 0.5, chosen.height * 0.5);
        const scrW = dockWindow.screen.width || 0;
        const scrH = dockWindow.screen.height || 0;
        const winOffX = (dockWindow.vertical && dockWindow.dockPosition === "right") ? (scrW - dockWindow.width) : 0;
        const winOffY = dockWindow.vertical ? dockWindow.barTopClearance : (scrH - dockWindow.height);
        return {
            x: winOffX + pt.x,
            y: winOffY + pt.y,
            size: dockWindow.tileSize,
            icon: (chosen.itemData && chosen.itemData.icon) ? String(chosen.itemData.icon) : "",
            slot: chosen
        };
    }

    function closeAppWindows(item) {
        if (!item || !item.windows || item.windows.length === 0) return;
        const cmds = [];
        for (let i = 0; i < item.windows.length; i++) {
            const cleanAddr = formatHyprAddr(item.windows[i] ? item.windows[i].address : "");
            if (cleanAddr) {
                cmds.push("hl.dispatch(hl.dsp.window.close({ window = 'address:" + cleanAddr + "' }))");
            }
        }
        if (cmds.length > 0) {
            Quickshell.execDetached(["hyprctl", "eval", cmds.join("; ")]);
            ShellState.scheduleOcclusionRefresh();
        }
    }

    property string _pendingFocusAddr: ""
    property bool _pendingFocusMinimized: false

    Timer {
        id: activationCommitTimer
        interval: 24
        repeat: false
        onTriggered: {
            const addr = dockWindow._pendingFocusAddr;
            const isMin = dockWindow._pendingFocusMinimized;
            dockWindow._pendingFocusAddr = "";
            dockWindow._pendingFocusMinimized = false;
            if (!addr) return;
            dockWindow.focusWindowAddr(addr, isMin);
        }
    }

    function focusWindowDeferred(addr, isMin) {
        const clean = formatHyprAddr(addr);
        if (!clean) return;
        dockWindow._pendingFocusAddr = clean;
        dockWindow._pendingFocusMinimized = !!isMin;
        activationCommitTimer.restart();
    }

    function cycleAppWindow(item, delta) {
        if (!item || !item.windows || item.windows.length === 0) return;
        const n = item.windows.length;
        const focusedAddr = formatHyprAddr(ShellState.activeWindowAddress);
        let curIdx = -1;
        for (let i = 0; i < n; i++) {
            if (item.windows[i] && formatHyprAddr(item.windows[i].address) === focusedAddr) {
                curIdx = i;
                break;
            }
        }
        const step = delta < 0 ? -1 : 1;
        const nextIdx = curIdx < 0 ? 0 : ((curIdx + step + n) % n);
        const target = item.windows[nextIdx];
        if (target && target.address) {
            dockWindow.focusWindowAddr(target.address, !!target.minimized);
        }
    }

    function activateItem(item, deferForMenu) {
        if (!item) return;
        if (item.kind === "file") {
            launchApp(item);
            return;
        }
        if (item.windows && item.windows.length > 0) {
            const focusedAddr = formatHyprAddr(ShellState.activeWindowAddress);
            let idx = 0;
            for (let i = 0; i < item.windows.length; i++) {
                if (item.windows[i] && formatHyprAddr(item.windows[i].address) === focusedAddr) {
                    idx = (i + 1) % item.windows.length;
                    break;
                }
            }
            const target = item.windows[idx];
            if (target) {
                const addr = formatHyprAddr(target.address);
                if (addr.length > 0) {
                    const minimized = !!target.minimized;
                    if (deferForMenu) dockWindow.focusWindowDeferred(addr, minimized);
                    else dockWindow.focusWindowAddr(addr, minimized);
                    return;
                }
            }
        }
        if (item.trayItem && typeof item.trayItem.activate === "function") {
            item.trayItem.activate();
            ShellState.scheduleOcclusionRefresh();
            return;
        }
        launchApp(item);
    }

    function runAppAction(item, action) {
        if (!action) return;
        const cmd = (action.command && action.command.length > 0) ? Array.from(action.command) : null;
        if (cmd) {
            const entry = item.entry || dockWindow.resolveEntry(item.appId);
            dockWindow.spawnScoped(
                (entry && entry.runInTerminal) ? dockWindow.terminalExecArgs(cmd) : cmd,
                (entry && entry.workingDirectory) ? entry.workingDirectory : ""
            );
        } else if (action.execute) {
            action.execute();
        }
    }

    // ---- Context menu (App / File) ----
    function openItemContextMenu(item, anchorX, anchorY) {
        if (!item || item.kind === "divider") return;
        dockWindow.contextMenuX = Number(anchorX) || 0;
        dockWindow.contextMenuY = Number(anchorY) || 0;
        dockWindow.contextMenuItem = item;
        dockWindow.contextMenuMode = "item";
    }

    function closeContextMenu() {
        dockWindow.contextMenuMode = "";
        dockWindow.contextMenuItem = null;
    }

    readonly property string contextMenuTitle: (dockWindow.contextMenuMode === "item" && dockWindow.contextMenuItem)
        ? String(dockWindow.contextMenuItem.name || "")
        : ""
    readonly property string contextMenuSubtitle: {
        if (dockWindow.contextMenuMode === "item" && dockWindow.contextMenuItem) {
            const it = dockWindow.contextMenuItem;
            if (it.kind === "file") return "File";
            const n = (it.windows && it.windows.length) ? it.windows.length : 0;
            if (n > 1) return n + " open";
        }
        return "";
    }
    readonly property string contextMenuIconPath: (dockWindow.contextMenuMode === "item" && dockWindow.contextMenuItem && dockWindow.contextMenuItem.icon)
        ? String(dockWindow.contextMenuItem.icon)
        : ""
    readonly property string contextMenuGlyph: (dockWindow.contextMenuMode === "item" && dockWindow.contextMenuItem && dockWindow.contextMenuItem.fallbackGlyph)
        ? String(dockWindow.contextMenuItem.fallbackGlyph)
        : "layout-grid"

    readonly property var contextMenuEntries: {
        const item = dockWindow.contextMenuItem;
        if (dockWindow.contextMenuMode !== "item" || !item) return [];
        const out = [];
        if (item.kind === "file") {
            out.push({ label: "Open", icon: "folder-open", run: () => dockWindow.launchApp(item) });
            out.push({ kind: "divider" });
            out.push({ label: "Unpin from Dock", icon: "pin", run: () => dockWindow.removePinnedFile(item.path) });
            return out;
        }
        if (item.kind !== "app") return [];
        const entry = item.entry || dockWindow.resolveEntry(item.appId);
        const pinId = (entry && entry.id) ? entry.id : item.appId;
        const wins = Array.isArray(item.windows) ? item.windows : [];
        const focusedAddr = formatHyprAddr(ShellState.activeWindowAddress);

        // Multi-window direct picker when 2+ windows are open
        if (wins.length > 1) {
            const lim = Math.min(5, wins.length);
            for (let i = 0; i < lim; i++) {
                const w = wins[i];
                if (!w) continue;
                const wAddr = formatHyprAddr(w.address);
                const wMin = !!w.minimized;
                const wWs = (w.wsId !== undefined && Number(w.wsId) > 0) ? String(w.wsId) : "·";
                out.push({
                    label: String(w.title || w.className || ("Window " + (i + 1))),
                    icon: wMin ? "eye-off" : "app-window",
                    badge: wWs,
                    checked: focusedAddr.length > 0 && wAddr === focusedAddr,
                    run: () => dockWindow.focusWindowDeferred(wAddr, wMin)
                });
            }
            out.push({ kind: "divider" });
        }

        if (item.running) {
            const firstWin = wins.length > 0 ? wins[0] : null;
            const anyMin = wins.some(w => w && w.minimized);
            if (wins.length <= 1) {
                out.push({ label: anyMin ? "Restore" : "Focus", icon: "external-link", run: () => dockWindow.activateItem(item, true) });
            }
            if (firstWin && !firstWin.minimized && firstWin.address) {
                out.push({ label: "Minimize", icon: "minus", run: () => dockWindow.minimizeWindowAddr(firstWin.address) });
            }
            out.push({ label: "New Window", icon: "square-plus", run: () => dockWindow.launchApp(item) });
        } else {
            out.push({ label: "Open", icon: "external-link", run: () => dockWindow.launchApp(item) });
        }

        const da = (entry && entry.actions) ? entry.actions : [];
        if (da.length > 0) {
            out.push({ kind: "divider" });
            for (let i = 0; i < da.length; i++) {
                const action = da[i];
                if (!action) continue;
                const aLabel = String(action.name || "Action");
                const isQuit = /\b(quit|exit)\b/i.test(aLabel);
                out.push({
                    label: aLabel,
                    icon: isQuit ? "log-out" : "chevron-right",
                    run: () => dockWindow.runAppAction(item, action)
                });
            }
        }

        out.push({ kind: "divider" });
        if (item.pinned) {
            out.push({ label: "Unpin from Dock", icon: "pin", run: () => dockWindow.togglePinApp(pinId) });
        } else {
            out.push({ label: "Pin to Dock", icon: "pin", run: () => dockWindow.togglePinApp(pinId) });
        }

        if (item.running) {
            const closeLabel = wins.length > 1
                ? ("Close All (" + wins.length + ")")
                : "Close";
            out.push({ label: closeLabel, icon: "x", danger: true, run: () => dockWindow.closeAppWindows(item) });
        }
        return out;
    }

    // ---- Keyboard peek handler (1-9 slot activation & Esc) ----
    FocusScope {
        id: dockPeekKeyScope
        width: 0
        height: 0
        focus: dockWindow.peekActive
        Keys.onPressed: (ev) => {
            if (!dockWindow.peekActive) return;
            if (ev.key === Qt.Key_Escape) {
                ev.accepted = true;
                dockWindow.dismissPeek();
                return;
            }
            if (ev.key >= Qt.Key_1 && ev.key <= Qt.Key_9) {
                ev.accepted = true;
                dockWindow.activateDockSlot(ev.key - Qt.Key_0);
                return;
            }
            if (ev.key >= Qt.Key_A && ev.key <= Qt.Key_Z) {
                ev.accepted = true;
                dockWindow.activateDockSlot(10 + (ev.key - Qt.Key_A));
                return;
            }
            if (ev.key === Qt.Key_Super_L || ev.key === Qt.Key_Super_R
                || ev.key === Qt.Key_Meta || ev.key === Qt.Key_Control
                || ev.key === Qt.Key_Alt || ev.key === Qt.Key_Shift
                || ev.key === Qt.Key_Space) {
                return;
            }
            dockWindow.dismissPeek();
        }
    }

    // ---- Pointer mask / trigger hitbox ----
    Item {
        id: dockHitbox
        readonly property int magnifyHeadroom: (dockWindow.pointerInside && !Config.reducedMotion)
            ? Math.max(0, dockWindow.maxTileSize - dockWindow.tileSize)
            : 0
        x: {
            if (!dockWindow.dockShown) {
                return (dockWindow.vertical && dockWindow.dockPosition === "right") ? parent.width - 4 : 0;
            }
            if (dockWindow.edgeToEdge) {
                return (dockWindow.vertical && dockWindow.dockPosition === "right")
                    ? Math.max(0, dockPill.x - magnifyHeadroom)
                    : dockPill.x;
            }
            if (!dockWindow.vertical) {
                return Math.max(0, Math.min(parent.width - width, dockPill.x - 8));
            }
            return dockWindow.dockPosition === "left" ? 0 : Math.max(0, parent.width - width);
        }
        y: {
            if (!dockWindow.dockShown) {
                return dockWindow.vertical ? 0 : parent.height - 4;
            }
            if (dockWindow.edgeToEdge) {
                return dockWindow.vertical ? dockPill.y : Math.max(0, dockPill.y - magnifyHeadroom);
            }
            if (dockWindow.vertical) {
                return Math.max(0, Math.min(parent.height - height, dockPill.y - 8));
            }
            return Math.max(0, parent.height - height);
        }
        width: {
            if (!dockWindow.dockShown) return dockWindow.vertical ? 4 : parent.width;
            if (dockWindow.edgeToEdge) {
                return dockWindow.vertical ? Math.min(parent.width, dockPill.width + magnifyHeadroom) : dockPill.width;
            }
            if (dockWindow.vertical) {
                return Math.min(parent.width, dockPill.width + dockWindow.windowOffset + 24);
            }
            return Math.min(parent.width, dockPill.width + 16);
        }
        height: {
            if (!dockWindow.dockShown) return dockWindow.vertical ? parent.height : 4;
            if (dockWindow.edgeToEdge) {
                return dockWindow.vertical ? dockPill.height : Math.min(parent.height, dockPill.height + magnifyHeadroom);
            }
            if (dockWindow.vertical) {
                return Math.min(parent.height, dockPill.height + 16);
            }
            return Math.min(parent.height, dockPill.height + dockWindow.windowOffset + 24);
        }
        z: 10

        HoverHandler {
            id: hoverSensor
            onHoveredChanged: {
                if (hovered) {
                    hideTimer.stop();
                    peekTimer.stop();
                    dockWindow.peekActive = false;
                    dockWindow.dockShown = true;
                    ShellState.scheduleOcclusionRefresh();
                } else if (dockWindow.autoHideActive) {
                    dockWindow.peekActive = false;
                    peekTimer.stop();
                    if (dockWindow.contextMenuMode === "") hideTimer.restart();
                }
            }
        }
    }

    // ---- Main Dock Surface (Full-Edge Panel OR Brutalist Floating Bar) ----
    Rectangle {
        id: dockPill

        width: dockWindow.vertical
            ? dockWindow.dockThickness
            : (dockWindow.edgeToEdge ? dockWindow.width : (iconRow.implicitWidth + 16))
        height: dockWindow.vertical
            ? (dockWindow.edgeToEdge ? dockWindow.height : (iconColumn.implicitHeight + 16))
            : dockWindow.dockThickness
        x: {
            if (!dockWindow.vertical) {
                if (dockWindow.edgeToEdge) return 0;
                const off = dockWindow.windowOffset;
                if (dockWindow.dockAlignment === "left") return off;
                if (dockWindow.dockAlignment === "right") return Math.max(off, dockWindow.width - width - off);
                return Math.round((dockWindow.width - width) / 2);
            }
            return dockWindow.dockPosition === "left"
                ? dockWindow.windowOffset
                : (dockWindow.width - width - dockWindow.windowOffset);
        }
        y: {
            if (!dockWindow.vertical) return dockWindow.height - height - dockWindow.windowOffset;
            if (dockWindow.edgeToEdge) return 0;
            const off = dockWindow.windowOffset;
            if (dockWindow.dockAlignment === "left") return off;
            if (dockWindow.dockAlignment === "right") return Math.max(off, dockWindow.height - height - off);
            return Math.round((dockWindow.height - height) / 2);
        }

        radius: Theme.windowRounding

        color: dropArea.containsDrag
            ? Theme.alpha(Theme.mix(dockWindow.dockSurfaceColor, Theme.primaryContainer, 0.42), Math.max(0.85, dockWindow.surfaceOpacity))
            : Theme.alpha(dockWindow.dockSurfaceColor, dockWindow.surfaceOpacity)
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

        border.width: dockWindow.edgeToEdge
            ? (dropArea.containsDrag ? 2 : 0)
            : (dropArea.containsDrag ? Theme.popupBorderWidth + 1 : Theme.popupBorderWidth)
        border.color: {
            if (dropArea.containsDrag) return Theme.primary;
            if (dockWindow.surfaceOpacity < 0.05) return "transparent";
            return Theme.popupBorderColor;
        }
        opacity: dockWindow.dockShown ? 1.0 : 0.0

        transform: Translate {
            x: dockWindow.dockShown ? 0 : (dockWindow.vertical
                ? (dockWindow.dockPosition === "left" ? -(dockPill.width + 16) : (dockPill.width + 16))
                : 0)
            y: dockWindow.dockShown ? 0 : (dockWindow.vertical ? 0 : (dockPill.height + 16))
            Behavior on x {
                NumberAnimation {
                    duration: Theme.motionFastSpatialDuration
                    easing.type: Theme.motionSpatialEasing
                    easing.overshoot: Theme.motionFastOvershoot * 0.25
                }
            }
            Behavior on y {
                NumberAnimation {
                    duration: Theme.motionFastSpatialDuration
                    easing.type: Theme.motionSpatialEasing
                    easing.overshoot: Theme.motionFastOvershoot * 0.25
                }
            }
        }
        Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }

        DropArea {
            id: dropArea
            anchors.fill: parent
            onDropped: (drop) => {
                if (drop.hasUrls && drop.urls.length > 0) {
                    for (let i = 0; i < drop.urls.length; i++) {
                        dockWindow.addPinnedFile(drop.urls[i]);
                    }
                    drop.acceptProposedAction();
                }
            }
        }

        // Dismiss open app context menu when clicking empty dock surface
        MouseArea {
            anchors.fill: parent
            z: 0
            enabled: dockWindow.contextMenuMode !== ""
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            onClicked: dockWindow.closeContextMenu()
        }

        // ---- Horizontal icon strip (Bottom dock) ----
        // Uses maxTileSize cross-axis height so rest tiles sit dead-centered (7px top & bottom)
        // while magnified tiles smoothly expand upward above the panel bar.
        Row {
            id: iconRow
            visible: !dockWindow.vertical
            z: 5
            height: dockWindow.maxTileSize
            x: {
                if (!dockWindow.edgeToEdge) return 8;
                const pad = 10;
                const maxX = Math.max(pad, dockPill.width - implicitWidth - pad);
                if (dockWindow.dockAlignment === "left") return pad;
                if (dockWindow.dockAlignment === "right") return maxX;
                return Math.round((dockPill.width - implicitWidth) / 2);
            }
            y: dockPill.height - height - 7
            spacing: dockWindow.itemSpacing

            Repeater {
                id: rowRepeater
                model: dockWindow.vertical ? null : dockModel
                delegate: DockItemDelegate {
                    dock: dockWindow
                    stripContainer: iconRow
                }
            }
        }

        // ---- Vertical icon strip (Left / Right dock) ----
        // Uses maxTileSize cross-axis width so rest tiles sit dead-centered (7px left & right)
        // while magnified tiles smoothly expand inward out of the panel rail.
        Column {
            id: iconColumn
            visible: dockWindow.vertical
            z: 5
            width: dockWindow.maxTileSize
            x: dockWindow.dockPosition === "left"
                ? 7
                : (dockPill.width - width - 7)
            y: {
                if (!dockWindow.edgeToEdge) return 8;
                const pad = 0;
                const maxY = Math.max(pad, dockPill.height - implicitHeight - pad);
                if (dockWindow.dockAlignment === "left") return pad;
                if (dockWindow.dockAlignment === "right") return maxY;
                return Math.round((dockPill.height - implicitHeight) / 2);
            }
            spacing: dockWindow.itemSpacing

            Repeater {
                id: colRepeater
                model: dockWindow.vertical ? dockModel : null
                delegate: DockItemDelegate {
                    dock: dockWindow
                    stripContainer: iconColumn
                }
            }
        }
    }

    // ---- Shared Gliding Material 3 Expressive Tooltip ----
    DockTooltip {
        id: dockTooltip
        dock: dockWindow
        dockSurface: dockPill
    }

    // ---- Right-Click Context Menu (Item & Dock Background) ----
    DockContextMenu {
        dock: dockWindow
    }
}
