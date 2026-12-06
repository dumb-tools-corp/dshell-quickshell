import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."
import "../modules"
import "../popups"

PanelWindow {
    id: barWindow

    required property var modelData
    screen: modelData

    readonly property bool isBottom: Config.barPosition === "bottom"

    anchors {
        top: !barWindow.isBottom
        bottom: barWindow.isBottom
        left: true
        right: true
    }
    margins {
        left: Theme.barMarginLeft
        right: Theme.barMarginRight
        top: barWindow.isBottom ? 0 : Theme.barMargin
        bottom: barWindow.isBottom ? Theme.barMargin : 0
    }

    implicitHeight: Theme.barHeight
    color: "transparent"

    // In auto-hide mode, reserve zero screen space so tiled/maximized apps never
    // resize, and float on Overlay so the sliding bar sits cleanly on top of apps.
    exclusionMode: Config.autoHideBar ? ExclusionMode.Ignore : ExclusionMode.Auto
    WlrLayershell.layer: Config.autoHideBar ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.namespace: "quickshell"

    // When auto-hidden, shrink the Wayland input region to a 2px top hover edge
    // so clicks pass straight through to browser tabs / app titlebars underneath.
    mask: Region {
        item: inputMaskItem
    }

    property string activePopup: ""
    property var _closingPopups: ({})
    property string _prevActivePopup: ""

    function isPopupClosing(name) {
        return !!(barWindow._closingPopups && barWindow._closingPopups[name]);
    }
    property var notifications: null
    property var trayItem: null
    property var trayAnchor: null
    readonly property bool pointerInsideBar: hoverSensor.hovered

    // ---- Shared lightweight bar hover tooltip host ----
    property var tooltipAnchor: null
    property string tooltipText: ""
    property bool tooltipVisible: false

    Timer {
        id: tooltipDelay
        interval: 320
        repeat: false
        onTriggered: {
            if (barWindow.tooltipAnchor && barWindow.tooltipText.length > 0
                    && barWindow.activePopup === "" && barWindow.pointerInsideBar) {
                barWindow.tooltipVisible = true;
            }
        }
    }

    function showTooltip(anchor, text) {
        if (!anchor || !text || barWindow.activePopup !== "") {
            hideTooltip(anchor);
            return;
        }
        const alreadyShowing = barWindow.tooltipVisible;
        barWindow.tooltipAnchor = anchor;
        barWindow.tooltipText = String(text);
        if (alreadyShowing) {
            tooltipDelay.stop();
            barWindow.tooltipVisible = true;
        } else {
            tooltipDelay.restart();
        }
    }

    function updateTooltip(anchor, text) {
        if (barWindow.tooltipAnchor === anchor) {
            barWindow.tooltipText = String(text || "");
            if (barWindow.tooltipText.length === 0) barWindow.tooltipVisible = false;
        }
    }

    function hideTooltip(anchor) {
        if (anchor && barWindow.tooltipAnchor && barWindow.tooltipAnchor !== anchor) return;
        tooltipDelay.stop();
        barWindow.tooltipVisible = false;
        barWindow.tooltipAnchor = null;
    }

    onPointerInsideBarChanged: if (!pointerInsideBar) hideTooltip(null)

    // Auto-hide keeps a tiny hover target at the top edge so the bar can
    // always be revealed without reserving the full bar height.
    property bool barShown: !Config.autoHideBar
    readonly property int revealHeight: 2

    // ---- Transparent Bar: Dynamic Opacity & Light-Mode Ink Adaptation ----
    // - Dark mode: preserves theme text colors; dynamically raises surface opacity only when
    //   the wallpaper behind the bar reduces text visibility.
    // - Light mode on a transparent bar: prefers staying transparent by switching bar text
    //   between dark theme ink (over light wallpapers) and light ink (over dark wallpapers),
    //   only adding dynamic surface opacity when a mid-tone/split wallpaper has low contrast
    //   for BOTH inks (and only when Config.barDynamicOpacity is enabled).
    readonly property real baseBgAlpha: Config.autoHideBar
        ? Math.min(0.95, Math.max(0.0, Config.barOpacity))
        : Math.max(0.0, Math.min(1.0, Config.barOpacity))

    readonly property bool dynamicOpacityActive: Config.barTransparent && Config.barDynamicOpacity
    readonly property bool wallpaperSamplingActive: (Config.barTransparent || baseBgAlpha < 0.75) && (Config.barDynamicOpacity || !Theme.isDark)

    property bool lightModeUseLightInk: false
    property real dynamicBgAlpha: 0.0
    Behavior on dynamicBgAlpha { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

    readonly property real effectiveBgAlpha: dynamicOpacityActive
        ? dynamicBgAlpha
        : baseBgAlpha

    function snapToOpacityStop(alpha) {
        const stops = [0.0, 0.35, 0.70, 1.0];
        const a = Math.max(0.0, Math.min(1.0, Number(alpha) || 0.0));
        let best = stops[0];
        let bestDist = Math.abs(a - best);
        for (let i = 1; i < stops.length; i++) {
            const d = Math.abs(a - stops[i]);
            if (d < bestDist) {
                bestDist = d;
                best = stops[i];
            }
        }
        return best;
    }

    property var _lastRegionMetrics: ({})
    property string _lastLayoutSig: ""
    property bool _pendingForceSample: false

    function _srgbToLinear(c) {
        const v = Math.max(0.0, Math.min(1.0, Number(c) || 0.0));
        return v <= 0.04045 ? (v / 12.92) : Math.pow((v + 0.055) / 1.055, 2.4);
    }

    function _colorRelLuma(col) {
        if (!col) return 0.5;
        return 0.2126 * _srgbToLinear(col.r) + 0.7152 * _srgbToLinear(col.g) + 0.0722 * _srgbToLinear(col.b);
    }

    function _contrastRatio(l1, l2) {
        const hi = Math.max(l1, l2);
        const lo = Math.min(l1, l2);
        return (hi + 0.05) / (lo + 0.05);
    }

    function _minContrastForInk(regs, keys, inkLuma, inkIsLight, baseA, surfLuma) {
        let minCR = 21.0;
        for (let i = 0; i < keys.length; i++) {
            const r = regs[keys[i]];
            if (!r) continue;
            const rawScore = Math.max(0.0, Math.min(1.0, Number(r.score !== undefined ? r.score : (r.luma !== undefined ? r.luma : 0.1))));
            const spread = Math.max(0.0, Math.min(1.0, Number(r.spread || 0.0)));
            const isSplit = !!r.split;
            const worstSrgb = inkIsLight
                ? Math.min(1.0, rawScore + spread * 0.45 + (isSplit ? 0.25 : 0.0))
                : Math.max(0.0, rawScore - spread * 0.45 - (isSplit ? 0.25 : 0.0));
            const wpLin = _srgbToLinear(worstSrgb);
            const blended = wpLin * (1.0 - baseA) + surfLuma * baseA;
            const cr = _contrastRatio(inkLuma, blended);
            if (cr < minCR) minCR = cr;
        }
        return minCR;
    }

    function _solveMinAlpha(regs, keys, inkLuma, inkIsLight, baseA, maxA, surfLuma, targetCR) {
        let neededAlpha = baseA;
        for (let i = 0; i < keys.length; i++) {
            const r = regs[keys[i]];
            if (!r) continue;
            const rawScore = Math.max(0.0, Math.min(1.0, Number(r.score !== undefined ? r.score : (r.luma !== undefined ? r.luma : 0.1))));
            const spread = Math.max(0.0, Math.min(1.0, Number(r.spread || 0.0)));
            const isSplit = !!r.split;
            const isBusy = !!r.busy;
            const worstSrgb = inkIsLight
                ? Math.min(1.0, rawScore + spread * 0.45 + (isSplit ? 0.25 : 0.0))
                : Math.max(0.0, rawScore - spread * 0.45 - (isSplit ? 0.25 : 0.0));
            const wpLin = _srgbToLinear(worstSrgb);
            const baseBlend = wpLin * (1.0 - baseA) + surfLuma * baseA;
            let regAlpha = baseA;
            if (_contrastRatio(inkLuma, baseBlend) < targetCR) {
                const maxBlend = wpLin * (1.0 - maxA) + surfLuma * maxA;
                if (_contrastRatio(inkLuma, maxBlend) < targetCR) {
                    regAlpha = maxA;
                } else {
                    let lo = baseA;
                    let hi = maxA;
                    for (let step = 0; step < 18; step++) {
                        const mid = 0.5 * (lo + hi);
                        const bl = wpLin * (1.0 - mid) + surfLuma * mid;
                        if (_contrastRatio(inkLuma, bl) >= targetCR) hi = mid;
                        else lo = mid;
                    }
                    regAlpha = hi;
                }
            }
            if (isSplit) regAlpha = Math.max(regAlpha, Math.min(maxA, 0.34));
            else if (isBusy) regAlpha = Math.max(regAlpha, Math.min(maxA, 0.22));
            if (regAlpha > neededAlpha) neededAlpha = regAlpha;
        }
        return Math.min(maxA, Math.round(neededAlpha * 50) / 50);
    }

    function recomputeDynamicOpacity() {
        if (!barWindow.wallpaperSamplingActive) {
            barWindow.lightModeUseLightInk = false;
            barWindow.dynamicBgAlpha = 0.0;
            Theme.barSmartState = {
                active: false,
                leftLight: false, leftScore: 0,
                centerLight: false, centerScore: 0,
                rightLight: false, rightScore: 0
            };
            return;
        }
        const regs = barWindow._lastRegionMetrics || ({});
        const keys = Object.keys(regs);
        if (keys.length === 0) {
            barWindow.lightModeUseLightInk = false;
            barWindow.dynamicBgAlpha = barWindow.dynamicOpacityActive ? barWindow.snapToOpacityStop(0.0) : barWindow.baseBgAlpha;
            Theme.barSmartState = {
                active: true,
                dynamicOpacity: barWindow.dynamicBgAlpha,
                lightInk: false,
                leftLight: false, leftScore: 0,
                centerLight: false, centerScore: 0,
                rightLight: false, rightScore: 0
            };
            return;
        }

        const fgLuma = _colorRelLuma(Theme.foreground);
        const surfLuma = _colorRelLuma(Theme.surface);
        const baseA = barWindow.dynamicOpacityActive ? 0.0 : barWindow.baseBgAlpha;
        const maxA = 1.0;
        const targetCR = 5.0;

        if (!Theme.isDark) {
            // Light mode: prefer keeping the bar transparent by adapting text color to wallpaper polarity.
            // Only add dynamic white surface opacity if NEITHER dark nor light text can read clearly
            // against a mid-tone / busy / split wallpaper.
            const lightInkLuma = _colorRelLuma(Qt.color("#f8f8fc"));
            const minCrDark = _minContrastForInk(regs, keys, fgLuma, false, baseA, surfLuma);
            const minCrLight = _minContrastForInk(regs, keys, lightInkLuma, true, baseA, surfLuma);

            if (minCrDark >= 4.5) {
                barWindow.lightModeUseLightInk = false;
                barWindow.dynamicBgAlpha = barWindow.dynamicOpacityActive ? barWindow.snapToOpacityStop(baseA) : baseA;
            } else if (minCrLight >= 4.5) {
                barWindow.lightModeUseLightInk = true;
                barWindow.dynamicBgAlpha = barWindow.dynamicOpacityActive ? barWindow.snapToOpacityStop(baseA) : baseA;
            } else if (!barWindow.dynamicOpacityActive) {
                // Dynamic bar opacity disabled by user: stay transparent and use whichever ink is more legible.
                barWindow.lightModeUseLightInk = (minCrLight > minCrDark);
                barWindow.dynamicBgAlpha = baseA;
            } else {
                // Mid-tone / split wallpaper: keep native dark text and snap to closest opacity stop.
                barWindow.lightModeUseLightInk = false;
                const solved = _solveMinAlpha(regs, keys, fgLuma, false, baseA, maxA, surfLuma, targetCR);
                barWindow.dynamicBgAlpha = barWindow.snapToOpacityStop(solved);
            }
        } else {
            // Dark mode: always keep native light theme text; snap dynamic dark surface opacity to closest stop.
            barWindow.lightModeUseLightInk = false;
            barWindow.dynamicBgAlpha = barWindow.dynamicOpacityActive
                ? barWindow.snapToOpacityStop(_solveMinAlpha(regs, keys, fgLuma, fgLuma >= 0.35, baseA, maxA, surfLuma, targetCR))
                : baseA;
        }

        const l = regs.ws || regs.mpris || { isLight: !Theme.isDark, score: 0 };
        const c = regs.clock || { isLight: !Theme.isDark, score: 0 };
        const rt = regs.bat || regs.vol || regs.net || { isLight: !Theme.isDark, score: 0 };
        Theme.barSmartState = {
            active: true,
            dynamicOpacity: barWindow.dynamicBgAlpha,
            lightInk: barWindow.lightModeUseLightInk,
            leftLight: !!l.isLight, leftScore: Math.round((l.score || 0) * 100),
            centerLight: !!c.isLight, centerScore: Math.round((c.score || 0) * 100),
            rightLight: !!rt.isLight, rightScore: Math.round((rt.score || 0) * 100)
        };
    }

    function modIsSplit(key) { return false; }
    function modIsBusy(key) { return false; }
    function modFg(key) { return barWindow.lightModeUseLightInk ? "#f8f8fc" : Theme.foreground; }
    function modMuted(key) { return barWindow.lightModeUseLightInk ? "#d4d4de" : Theme.color7; }
    function modWsMuted(key) { return barWindow.lightModeUseLightInk ? "#e4e4ee" : Theme.color15; }
    function modHover(key) { return barWindow.lightModeUseLightInk ? Qt.rgba(1, 1, 1, 0.14) : Theme.alpha(Theme.foreground, 0.08); }
    function modHalo(key) { return "transparent"; }
    function modScrimBg(key) { return "transparent"; }
    function modScrimBorder(key) { return "transparent"; }
    function modDividerColor(key) { return barWindow.lightModeUseLightInk ? Qt.rgba(1, 1, 1, 0.32) : Theme.outline; }

    property var loadedModules: ({})
    property int loadedModulesRevision: 0

    function registerModule(id, item) {
        if (!id || !item) return;
        const next = Object.assign({}, barWindow.loadedModules || {});
        next[id] = item;
        barWindow.loadedModules = next;
        barWindow.loadedModulesRevision++;
        if (barWindow.wallpaperSamplingActive) barWindow.scheduleContrastSample(false);
    }

    function unregisterModule(id, item) {
        const cur = barWindow.loadedModules || {};
        if (cur[id] !== item) return;
        const next = Object.assign({}, cur);
        delete next[id];
        barWindow.loadedModules = next;
        barWindow.loadedModulesRevision++;
        if (barWindow.wallpaperSamplingActive) barWindow.scheduleContrastSample(false);
    }

    function moduleItem(id) {
        const _rev = barWindow.loadedModulesRevision;
        const m = barWindow.loadedModules;
        return (m && m[id]) ? m[id] : null;
    }

    function collectBarRegions() {
        const mods = barWindow.loadedModules || {};
        const keys = Object.keys(mods);
        const sh = Math.max(120, Math.round(barWindow.screen ? barWindow.screen.height : 900));
        const regs = [];
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            const it = mods[k];
            if (!it || !it.visible || it.width <= 0 || it.height <= 0) continue;
            const p = it.mapToItem(barContent, 0, 0);
            const ry = barWindow.isBottom
                ? Math.max(0, Math.round(sh - Theme.barMargin - barWindow.height + p.y))
                : Math.max(0, Math.round(Theme.barMargin + p.y));
            regs.push({
                id: k,
                x: Math.max(0, Math.round(Theme.barMargin + p.x)),
                y: ry,
                w: Math.max(4, Math.round(it.width)),
                h: Math.max(8, Math.round(it.height))
            });
        }
        return regs;
    }

    function buildLayoutSig(regs) {
        // Quantize positions/widths to 16px buckets so minute ticks (e.g. 11:59 -> 12:00)
        // never trigger redundant re-sampling, while real module toggles/changes do.
        const parts = [];
        for (let i = 0; i < regs.length; i++) {
            const r = regs[i];
            parts.push(r.id + ":" + Math.round(r.x / 16) + ":" + Math.round(r.w / 16));
        }
        return (barWindow.screen ? barWindow.screen.name : "") + "|" + Config.barPosition + "|" + Theme.wallpaperRevision + "|" + barWindow.screenWallpaperRevision + "|" + parts.join(",");
    }

    function scheduleContrastSample(force) {
        if (force) barWindow._pendingForceSample = true;
        lumaDebounce.restart();
    }

    function requestLumaSample(force) {
        if (!barWindow.wallpaperSamplingActive || !barWindow.visible) {
            barWindow.recomputeDynamicOpacity();
            return;
        }
        const sw = Math.max(120, Math.round(barWindow.screen ? barWindow.screen.width : (barWindow.width + Theme.barMargin * 2)));
        const sh = Math.max(120, Math.round(barWindow.screen ? barWindow.screen.height : 900));
        const regs = barWindow.collectBarRegions();
        if (regs.length === 0) return;

        const sig = barWindow.buildLayoutSig(regs);
        if (!force && sig === barWindow._lastLayoutSig) return;

        if (lumaProc.running) {
            barWindow._pendingForceSample = true;
            return;
        }
        barWindow._lastLayoutSig = sig;
        barWindow._pendingForceSample = false;

        const payload = {
            monitor: barWindow.screen ? String(barWindow.screen.name || "") : "",
            screenW: sw,
            screenH: sh,
            regions: regs
        };
        lumaProc.command = [
            Config.helperBin,
            "wallpaper-contrast",
            "--spec", JSON.stringify(payload)
        ];
        lumaProc.running = true;
    }

    Process {
        id: lumaProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const res = JSON.parse(text);
                    if (res && res.ok && res.regions) {
                        barWindow._lastRegionMetrics = res.regions;
                        barWindow.recomputeDynamicOpacity();
                    }
                } catch (e) {}
                if (barWindow._pendingForceSample) {
                    lumaDebounce.restart();
                }
            }
        }
    }

    Timer {
        id: lumaDebounce
        interval: 140
        repeat: false
        onTriggered: barWindow.requestLumaSample(barWindow._pendingForceSample)
    }

    // Per-monitor independent awww wallpaper cache watcher (for multi-monitor setups)
    property string screenAwwwCachePath: ""
    property int screenWallpaperRevision: 0

    Process {
        id: barAwwwCacheFinder
        command: [
            Config.helperBin,
            "wallpaper-contrast",
            "--cache-file",
            barWindow.screen ? String(barWindow.screen.name || "") : ""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = String(text || "").trim();
                if (p.length > 0 && p !== barWindow.screenAwwwCachePath) {
                    barWindow.screenAwwwCachePath = p;
                }
            }
        }
    }

    FileView {
        id: barAwwwCacheFile
        path: barWindow.screenAwwwCachePath
        watchChanges: barWindow.screenAwwwCachePath.length > 0
        printErrors: false
        onFileChanged: {
            reload();
            barWindow.screenWallpaperRevision++;
            if (barWindow.wallpaperSamplingActive) barWindow.scheduleContrastSample(true);
        }
    }

    Connections {
        target: Theme
        function onWallpaperRevisionChanged() { if (barWindow.wallpaperSamplingActive) barWindow.scheduleContrastSample(true); }
        function onLastTextChanged() { if (barWindow.wallpaperSamplingActive) barWindow.recomputeDynamicOpacity(); }
        function onModeChanged() {
            if (barWindow.wallpaperSamplingActive) {
                if (Object.keys(barWindow._lastRegionMetrics || {}).length > 0) barWindow.recomputeDynamicOpacity();
                else barWindow.scheduleContrastSample(true);
            } else {
                barWindow.recomputeDynamicOpacity();
            }
        }
    }

    onWallpaperSamplingActiveChanged: {
        if (wallpaperSamplingActive) scheduleContrastSample(true);
        else recomputeDynamicOpacity();
    }
    onDynamicOpacityActiveChanged: recomputeDynamicOpacity()
    onBaseBgAlphaChanged: if (wallpaperSamplingActive) recomputeDynamicOpacity()
    onWidthChanged: if (wallpaperSamplingActive) scheduleContrastSample(true)
    onIsBottomChanged: if (wallpaperSamplingActive) scheduleContrastSample(true)

    Connections {
        target: Config
        function onBarChanged() { if (barWindow.wallpaperSamplingActive) barWindow.scheduleContrastSample(true); }
        function onBarLeftOrderChanged() { if (barWindow.wallpaperSamplingActive) barWindow.scheduleContrastSample(true); }
        function onBarRightOrderChanged() { if (barWindow.wallpaperSamplingActive) barWindow.scheduleContrastSample(true); }
    }

    Item {
        id: inputMaskItem
        anchors.top: barWindow.isBottom ? undefined : parent.top
        anchors.bottom: barWindow.isBottom ? parent.bottom : undefined
        anchors.left: parent.left
        anchors.right: parent.right
        height: (Config.autoHideBar && !barWindow.barShown) ? barWindow.revealHeight : barWindow.height
    }

    Timer {
        id: hideTimer
        interval: 380
        repeat: false
        onTriggered: {
            if (Config.autoHideBar
                    && !hoverSensor.hovered
                    && barWindow.activePopup === "") {
                barWindow.barShown = false;
            }
        }
    }

    Component.onCompleted: {
        if (Config.autoHideBar) {
            barShown = false;
            hideTimer.start();
        }
        if (barWindow.screen && String(barWindow.screen.name || "").length > 0) {
            barAwwwCacheFinder.running = true;
        }
        if (wallpaperSamplingActive) {
            scheduleContrastSample(true);
        }
    }

    Connections {
        target: Config

        function onAutoHideBarChanged() {
            if (!Config.autoHideBar) {
                hideTimer.stop();
                barWindow.barShown = true;
            } else if (!hoverSensor.hovered && barWindow.activePopup === "") {
                hideTimer.restart();
            }
        }
    }

    Timer {
        id: popupUnloadTimer
        interval: 180
        repeat: false
        onTriggered: {
            const now = Date.now();
            const cur = barWindow._closingPopups || {};
            const next = {};
            let soonest = 0;
            for (const key in cur) {
                if (cur[key] > now) {
                    next[key] = cur[key];
                    const rem = cur[key] - now;
                    if (soonest === 0 || rem < soonest) soonest = rem;
                }
            }
            barWindow._closingPopups = next;
            if (soonest > 0) {
                popupUnloadTimer.interval = Math.max(30, soonest);
                popupUnloadTimer.restart();
            } else {
                Qt.callLater(gc);
            }
        }
    }

    onActivePopupChanged: {
        if (activePopup !== "") {
            hideTooltip(null);
            if (barWindow.notifications && barWindow.notifications.centerOpen) {
                barWindow.notifications.closeCenter();
            }
        }
        const prev = _prevActivePopup;
        _prevActivePopup = activePopup;
        const now = Date.now();
        const next = Object.assign({}, barWindow._closingPopups || {});
        let changed = false;
        if (prev !== "" && prev !== activePopup) {
            next[prev] = now + 180;
            changed = true;
        }
        if (activePopup !== "" && next[activePopup]) {
            delete next[activePopup];
            changed = true;
        }
        if (changed) {
            barWindow._closingPopups = next;
            let soonest = 0;
            for (const key in next) {
                const rem = next[key] - now;
                if (soonest === 0 || rem < soonest) soonest = rem;
            }
            if (soonest > 0) {
                popupUnloadTimer.interval = Math.max(30, soonest);
                popupUnloadTimer.restart();
            } else {
                popupUnloadTimer.stop();
            }
        }

        if (activePopup !== "") {
            hideTimer.stop();
            barWindow.barShown = true;
        } else if (Config.autoHideBar && !hoverSensor.hovered) {
            hideTimer.restart();
        }
    }

    // Clicks pass through the transparent bar area except where modules
    // provide their own controls. This area only handles empty-space clicks.
    MouseArea {
        anchors.fill: parent
        z: -1
        onClicked: barWindow.activePopup = ""
    }

    // HoverHandler observes pointer movement without sitting above the
    // modules or intercepting their hover and click interactions.
    Item {
        anchors.top: barWindow.isBottom ? undefined : parent.top
        anchors.bottom: barWindow.isBottom ? parent.bottom : undefined
        anchors.left: parent.left
        anchors.right: parent.right
        height: (Config.autoHideBar && !barWindow.barShown) ? barWindow.revealHeight : parent.height
        z: 10

        HoverHandler {
            id: hoverSensor

            onHoveredChanged: {
                if (hovered) {
                    hideTimer.stop();
                    barWindow.barShown = true;
                } else if (Config.autoHideBar && barWindow.activePopup === "") {
                    hideTimer.restart();
                }
            }
        }
    }

    Item {
        id: barContent
        width: parent.width
        height: parent.height
        y: (Config.autoHideBar && !barWindow.barShown) ? (barWindow.isBottom ? Theme.barHeight : -Theme.barHeight) : 0
        opacity: (Config.autoHideBar && !barWindow.barShown) ? 0.0 : 1.0

        Behavior on y {
            NumberAnimation {
                duration: 200
                easing.type: Easing.OutCubic
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: 160
                easing.type: Easing.OutCubic
            }
        }

        // Background surface slides with barContent so hidden state is completely invisible.
        Rectangle {
            anchors.fill: parent
            radius: Theme.barMargin > 0 ? Theme.barRadius : 0
            color: Theme.alpha(Theme.surface, barWindow.effectiveBgAlpha)
            border.width: (Config.autoHideBar && barWindow.effectiveBgAlpha > 0.15) ? 1 : 0
            border.color: Theme.outline_variant
            Behavior on color { ColorAnimation { duration: 180 } }
        }

        // Dynamic module component registry for Repeater + Loader zone rendering
        function moduleComponent(id) {
            if (id === "ws") return compWs;
            if (id === "layout") return compLayout;
            if (id === "mpris") return compMpris;
            if (id === "activity") return compActivity;
            if (id === "clock") return compClock;
            if (id === "tray") return compTray;
            if (id === "bt") return compBt;
            if (id === "caffeine") return compCaffeine;
            if (id === "net") return compNet;
            if (id === "vol") return compVol;
            if (id === "bell") return compBell;
            if (id === "bat") return compBat;
            if (id === "appearance") return compAppearance;
            if (id === "sep") return compSep;
            return null;
        }

        Component {
            id: compWs
            Workspaces {
                parentBar: barWindow
                visible: true
                fgColor: barWindow.modFg("ws")
                mutedColor: barWindow.modWsMuted("ws")
                hoverColor: barWindow.modHover("ws")
                textHalo: barWindow.modIsBusy("ws")
                haloColor: barWindow.modHalo("ws")
                useScrim: barWindow.modIsSplit("ws")
                scrimColor: barWindow.modScrimBg("ws")
                scrimBorder: barWindow.modScrimBorder("ws")
            }
        }
        Component {
            id: compLayout
            LayoutModule {
                parentBar: barWindow
                fgColor: barWindow.modFg("layout")
                mutedColor: barWindow.modWsMuted("layout")
                hoverColor: barWindow.modHover("layout")
                useScrim: barWindow.modIsSplit("layout")
                scrimColor: barWindow.modScrimBg("layout")
                scrimBorder: barWindow.modScrimBorder("layout")
            }
        }
        Component {
            id: compMpris
            MprisModule {
                parentBar: barWindow
                fgColor: barWindow.modFg("mpris")
                mutedColor: barWindow.modMuted("mpris")
                hoverColor: barWindow.modHover("mpris")
                textHalo: barWindow.modIsBusy("mpris")
                haloColor: barWindow.modHalo("mpris")
                useScrim: barWindow.modIsSplit("mpris")
                scrimColor: barWindow.modScrimBg("mpris")
                scrimBorder: barWindow.modScrimBorder("mpris")
            }
        }
        Component {
            id: compActivity
            ActivityPillModule {
                parentBar: barWindow
                fgColor: barWindow.modFg("activity")
                hoverColor: barWindow.modHover("activity")
                textHalo: barWindow.modIsBusy("activity")
                haloColor: barWindow.modHalo("activity")
            }
        }
        Component {
            id: compClock
            ClockModule {
                parentBar: barWindow
                visible: true
                fgColor: barWindow.modFg("clock")
                hoverColor: barWindow.modHover("clock")
                textHalo: barWindow.modIsBusy("clock")
                haloColor: barWindow.modHalo("clock")
                useScrim: barWindow.modIsSplit("clock")
                scrimColor: barWindow.modScrimBg("clock")
                scrimBorder: barWindow.modScrimBorder("clock")
                onWidthChanged: if (barWindow.wallpaperSamplingActive) barWindow.scheduleContrastSample(false)
            }
        }
        Component {
            id: compTray
            SystemTrayModule {
                parentBar: barWindow
                fgColor: barWindow.modFg("tray")
                hoverColor: barWindow.modHover("tray")
            }
        }
        Component {
            id: compBt
            BluetoothModule {
                parentBar: barWindow
                visible: true
                fgColor: barWindow.modFg("bt")
                mutedColor: barWindow.modMuted("bt")
                hoverColor: barWindow.modHover("bt")
                textHalo: barWindow.modIsBusy("bt")
                haloColor: barWindow.modHalo("bt")
                useScrim: barWindow.modIsSplit("bt")
                scrimColor: barWindow.modScrimBg("bt")
                scrimBorder: barWindow.modScrimBorder("bt")
            }
        }
        Component {
            id: compCaffeine
            CaffeineModule {
                parentBar: barWindow
                visible: true
                fgColor: barWindow.modFg("caffeine")
                mutedColor: barWindow.modMuted("caffeine")
                hoverColor: barWindow.modHover("caffeine")
                textHalo: barWindow.modIsBusy("caffeine")
                haloColor: barWindow.modHalo("caffeine")
                useScrim: barWindow.modIsSplit("caffeine")
                scrimColor: barWindow.modScrimBg("caffeine")
                scrimBorder: barWindow.modScrimBorder("caffeine")
            }
        }
        Component {
            id: compNet
            NetworkModule {
                parentBar: barWindow
                visible: true
                fgColor: barWindow.modFg("net")
                mutedColor: barWindow.modMuted("net")
                hoverColor: barWindow.modHover("net")
                textHalo: barWindow.modIsBusy("net")
                haloColor: barWindow.modHalo("net")
                useScrim: barWindow.modIsSplit("net")
                scrimColor: barWindow.modScrimBg("net")
                scrimBorder: barWindow.modScrimBorder("net")
            }
        }
        Component {
            id: compVol
            VolumeModule {
                parentBar: barWindow
                fgColor: barWindow.modFg("vol")
                mutedColor: barWindow.modMuted("vol")
                hoverColor: barWindow.modHover("vol")
                textHalo: barWindow.modIsBusy("vol")
                haloColor: barWindow.modHalo("vol")
                useScrim: barWindow.modIsSplit("vol")
                scrimColor: barWindow.modScrimBg("vol")
                scrimBorder: barWindow.modScrimBorder("vol")
            }
        }
        Component {
            id: compBell
            NotificationBellModule {
                parentBar: barWindow
                notifications: barWindow.notifications
                visible: true
                fgColor: barWindow.modFg("bell")
                mutedColor: barWindow.modMuted("bell")
                hoverColor: barWindow.modHover("bell")
                textHalo: barWindow.modIsBusy("bell")
                haloColor: barWindow.modHalo("bell")
                useScrim: barWindow.modIsSplit("bell")
                scrimColor: barWindow.modScrimBg("bell")
                scrimBorder: barWindow.modScrimBorder("bell")
            }
        }
        Component {
            id: compBat
            BatteryModule {
                parentBar: barWindow
                visible: true
                fgColor: barWindow.modFg("bat")
                hoverColor: barWindow.modHover("bat")
                textHalo: barWindow.modIsBusy("bat")
                haloColor: barWindow.modHalo("bat")
                useScrim: barWindow.modIsSplit("bat")
                scrimColor: barWindow.modScrimBg("bat")
                scrimBorder: barWindow.modScrimBorder("bat")
            }
        }
        Component {
            id: compAppearance
            AppearanceModule {
                parentBar: barWindow
                visible: true
                fgColor: barWindow.modFg("appearance")
                hoverColor: barWindow.modHover("appearance")
                textHalo: barWindow.modIsBusy("appearance")
                haloColor: barWindow.modHalo("appearance")
                useScrim: barWindow.modIsSplit("appearance")
                scrimColor: barWindow.modScrimBg("appearance")
                scrimBorder: barWindow.modScrimBorder("appearance")
            }
        }
        Component {
            id: compSep
            Item {
                property string contrastKey: "sep"
                width: 10
                height: Theme.barHeight
                Rectangle {
                    anchors.centerIn: parent
                    width: 1
                    height: 14
                    radius: Config.cornerRadius
                    color: barWindow.modDividerColor(parent.contrastKey)
                    Behavior on color { ColorAnimation { duration: 200 } }
                }
            }
        }

        // Reusable zone slot delegate: Repeater -> Row -> optional gap + Loader
        Component {
            id: zoneSlotDelegate
            Row {
                id: slotWrap
                required property string modelData
                required property int index
                readonly property string regId: modelData === "sep"
                    ? ("sep_" + (parent && parent.objectName ? parent.objectName : "z") + "_" + index)
                    : modelData
                readonly property bool modVisible: modLoader.item ? (modLoader.item.visible && modLoader.item.width > 0) : false
                readonly property bool showGap: index > 0 && modVisible && modelData === "activity"
                height: Theme.barHeight

                Item {
                    visible: slotWrap.showGap
                    width: visible ? 6 : 0
                    height: Theme.barHeight
                }

                Loader {
                    id: modLoader
                    anchors.verticalCenter: parent.verticalCenter
                    property var _registeredItem: null
                    property string _registeredKey: ""
                    sourceComponent: barContent.moduleComponent(slotWrap.modelData)
                    onLoaded: {
                        if (slotWrap.modelData === "sep" && item && item.hasOwnProperty("contrastKey")) {
                            item.contrastKey = slotWrap.regId;
                        }
                        _registeredItem = item;
                        _registeredKey = slotWrap.regId;
                        barWindow.registerModule(slotWrap.regId, item);
                    }
                    Component.onDestruction: {
                        if (_registeredItem && _registeredKey) {
                            barWindow.unregisterModule(_registeredKey, _registeredItem);
                            _registeredItem = null;
                            _registeredKey = "";
                        }
                    }
                }
            }
        }

        // Left Zone (clipped before centerZone so long MPRIS titles never overlap center)
        Item {
            id: leftZoneClip
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: centerZone.width > 0
                ? Math.max(0, Math.floor(centerZone.x - 8))
                : Math.max(0, Math.floor(barContent.width - rightZone.width - 10))
            clip: true

            Row {
                id: leftZone
                objectName: "left"
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                height: Theme.barHeight
                onWidthChanged: if (barWindow.wallpaperSamplingActive) barWindow.scheduleContrastSample(false)

                Repeater {
                    model: (Config.bar && Array.isArray(Config.bar.left)) ? Config.bar.left : []
                    delegate: zoneSlotDelegate
                }
            }
        }

        // Center Zone
        Row {
            id: centerZone
            objectName: "center"
            anchors.centerIn: parent
            height: Theme.barHeight
            onWidthChanged: if (barWindow.wallpaperSamplingActive) barWindow.scheduleContrastSample(false)

            Repeater {
                model: (Config.bar && Array.isArray(Config.bar.center)) ? Config.bar.center : []
                delegate: zoneSlotDelegate
            }
        }

        // Right Zone (clipped after centerZone so right modules never overlap center)
        Item {
            id: rightZoneClip
            anchors.right: parent.right
            anchors.rightMargin: 2
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: centerZone.width > 0
                ? Math.max(0, Math.floor(barContent.width - 2 - (centerZone.x + centerZone.width) - 8))
                : Math.max(0, Math.floor(barContent.width - 2))
            clip: true

            Row {
                id: rightZone
                objectName: "right"
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: Theme.barHeight
                onWidthChanged: if (barWindow.wallpaperSamplingActive) barWindow.scheduleContrastSample(false)

                Repeater {
                    model: (Config.bar && Array.isArray(Config.bar.right)) ? Config.bar.right : []
                    delegate: zoneSlotDelegate
                }
            }
        }

        // Visually and spatially invisible 2px extreme right-edge corner trigger
        // (sits strictly inside rightZone's 2px rightMargin so it never overlaps the rightmost bar module).
        Item {
            id: settingsCornerHotspot
            anchors.top: parent.top
            anchors.right: parent.right
            width: 2
            height: parent.height
            z: 25

            MouseArea {
                anchors.fill: parent
                hoverEnabled: false
                onClicked: barWindow.activePopup = (barWindow.activePopup === "settings" ? "" : "settings")
            }
        }
    }

    // Lazy-load all bar popups on demand (and unload after their close animation completes)
    // to minimize idle memory, tracking concurrent closing popups cleanly during rapid switches.
    LazyLoader {
        activeAsync: barWindow.activePopup === "wifi" || barWindow.isPopupClosing("wifi")
        onActiveChanged: if (!active) Qt.callLater(gc)
        WifiPopup {
            parentBar: barWindow
            anchorItem: barWindow.moduleItem("net")
            open: barWindow.activePopup === "wifi"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "volume" || barWindow.isPopupClosing("volume")
        onActiveChanged: if (!active) Qt.callLater(gc)
        VolumePopup {
            parentBar: barWindow
            anchorItem: barWindow.moduleItem("vol")
            open: barWindow.activePopup === "volume"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "bluetooth" || barWindow.isPopupClosing("bluetooth")
        onActiveChanged: if (!active) Qt.callLater(gc)
        BluetoothPopup {
            parentBar: barWindow
            anchorItem: barWindow.moduleItem("bt")
            open: barWindow.activePopup === "bluetooth"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "battery" || barWindow.isPopupClosing("battery")
        onActiveChanged: if (!active) Qt.callLater(gc)
        BatteryPopup {
            parentBar: barWindow
            anchorItem: barWindow.moduleItem("bat")
            open: barWindow.activePopup === "battery"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "traymenu" || barWindow.isPopupClosing("traymenu")
        onActiveChanged: if (!active) Qt.callLater(gc)
        TrayMenuPopup {
            parentBar: barWindow
            anchorItem: barWindow.trayAnchor
            open: barWindow.activePopup === "traymenu"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "calendar" || barWindow.isPopupClosing("calendar")
        onActiveChanged: if (!active) Qt.callLater(gc)
        CalendarPopup {
            parentBar: barWindow
            anchorItem: barWindow.moduleItem("clock")
            open: barWindow.activePopup === "calendar"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "mpris" || barWindow.isPopupClosing("mpris")
        onActiveChanged: if (!active) Qt.callLater(gc)
        MprisPopup {
            parentBar: barWindow
            anchorItem: barWindow.moduleItem("mpris")
            player: barWindow.moduleItem("mpris") ? barWindow.moduleItem("mpris").activePlayer : null
            open: barWindow.activePopup === "mpris"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "settings" || barWindow.isPopupClosing("settings")
        onActiveChanged: if (!active) Qt.callLater(gc)
        SettingsPopup {
            parentBar: barWindow
            anchorItem: settingsCornerHotspot
            open: barWindow.activePopup === "settings"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "appearance" || barWindow.isPopupClosing("appearance")
        onActiveChanged: if (!active) Qt.callLater(gc)
        AppearancePopup {
            parentBar: barWindow
            anchorItem: barWindow.moduleItem("appearance") || settingsCornerHotspot
            open: barWindow.activePopup === "appearance"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "power" || barWindow.isPopupClosing("power")
        onActiveChanged: if (!active) Qt.callLater(gc)
        PowerPopup {
            parentBar: barWindow
            anchorItem: settingsCornerHotspot
            open: barWindow.activePopup === "power"
        }
    }

    // Shared bar icon hover tooltip (lazy-loaded, non-interactive click-through overlay)
    LazyLoader {
        active: barWindow.tooltipVisible && barWindow.tooltipAnchor !== null && barWindow.tooltipText.length > 0

        PanelWindow {
            id: tooltipWin
            screen: barWindow.screen
            anchors {
                top: !barWindow.isBottom
                bottom: barWindow.isBottom
                left: true
            }
            margins.top: barWindow.isBottom ? 0 : (barWindow.margins.top + barWindow.height + Theme.popupGapTop)
            margins.bottom: barWindow.isBottom ? (barWindow.margins.bottom + barWindow.height + Theme.popupGapBottom) : 0
            margins.left: {
                if (!barWindow.tooltipAnchor) return Theme.popupGapLeft;
                const p = barWindow.tooltipAnchor.mapToItem(null, 0, 0);
                const screenW = barWindow.width + barWindow.margins.left + barWindow.margins.right;
                const desired = p.x + barWindow.margins.left + barWindow.tooltipAnchor.width / 2 - implicitWidth / 2;
                return Math.round(Math.max(Theme.popupGapLeft, Math.min(screenW - implicitWidth - Theme.popupGapRight, desired)));
            }
            readonly property int contentW: Math.min(280, Math.ceil(tipMeasure.implicitWidth))
            implicitWidth: contentW + 20
            implicitHeight: Math.ceil(tipText.implicitHeight) + 14
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-tooltip"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            // Unwrapped text probe breaks the width <-> implicitWidth binding loop on wrapped tipText.
            Text {
                id: tipMeasure
                visible: false
                text: barWindow.tooltipText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }

            Rectangle {
                anchors.fill: parent
                radius: Theme.popupRadius
                color: Theme.alpha(Theme.surface, 0.96)
                border.width: Theme.popupBorderWidth
                border.color: Theme.popupBorderColor

                Text {
                    id: tipText
                    anchors.centerIn: parent
                    width: tooltipWin.contentW
                    text: barWindow.tooltipText
                    wrapMode: Text.WordWrap
                    lineHeight: 1.25
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.foreground
                }
            }
        }
    }
}
