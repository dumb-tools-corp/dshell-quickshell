import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import ".."
import "BarContrastHelper.js" as Contrast

PanelWindow {
    id: barWindow

    required property var modelData
    screen: modelData

    readonly property bool isSidebar: Config.barStyle === "sidebar"
    readonly property bool isClassic: Config.barStyle === "classic"
    readonly property bool isRightSidebar: isSidebar && Config.sidebarPosition === "right"
    readonly property bool isBottom: !isSidebar && Config.barPosition === "bottom"

    anchors {
        top: barWindow.isSidebar ? true : !barWindow.isBottom
        bottom: barWindow.isSidebar ? true : barWindow.isBottom
        left: barWindow.isSidebar ? !barWindow.isRightSidebar : true
        right: barWindow.isSidebar ? barWindow.isRightSidebar : true
    }
    margins {
        left: barWindow.isSidebar ? 0 : Theme.barMarginLeft
        right: barWindow.isSidebar ? 0 : Theme.barMarginRight
        top: barWindow.isSidebar ? 0 : (barWindow.isBottom ? 0 : Theme.barMargin)
        bottom: barWindow.isSidebar ? 0 : (barWindow.isBottom ? Theme.barMargin : 0)
    }

    implicitHeight: barWindow.isSidebar ? 0 : Theme.barHeight
    implicitWidth: barWindow.isSidebar ? Theme.sidebarWidth : 0
    color: "transparent"

    exclusionMode: Config.autoHideBar ? ExclusionMode.Ignore : ExclusionMode.Auto
    WlrLayershell.layer: Config.autoHideBar ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.namespace: "quickshell"

    mask: Region { item: inputMaskItem }

    property string activePopup: ""
    property var _closingPopups: ({})
    property string _prevActivePopup: ""
    property var notifications: null
    property var trayItem: null
    property var trayAnchor: null
    readonly property bool pointerInsideBar: hoverSensor.hovered

    function isPopupClosing(name) { return !!(barWindow._closingPopups && barWindow._closingPopups[name]); }

    // ---- Shared lightweight bar hover tooltip host ----
    property var tooltipAnchor: null
    property string tooltipText: ""
    property bool tooltipVisible: false

    Timer {
        id: tooltipDelay
        interval: 320
        repeat: false
        onTriggered: {
            if (barWindow.tooltipAnchor && barWindow.tooltipText.length > 0 && barWindow.activePopup === "" && barWindow.pointerInsideBar) {
                barWindow.tooltipVisible = true;
            }
        }
    }

    function showTooltip(anchor, text) {
        if (!anchor || !text || barWindow.activePopup !== "") { hideTooltip(anchor); return; }
        const alreadyShowing = barWindow.tooltipVisible;
        barWindow.tooltipAnchor = anchor;
        barWindow.tooltipText = String(text);
        if (alreadyShowing) { tooltipDelay.stop(); barWindow.tooltipVisible = true; }
        else tooltipDelay.restart();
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

    property bool barShown: !Config.autoHideBar
    readonly property int revealHeight: 2

    readonly property real baseBgAlpha: Config.autoHideBar
        ? Math.min(0.95, Math.max(0.0, Config.barOpacity))
        : Math.max(0.0, Math.min(1.0, Config.barOpacity))
    readonly property bool dynamicOpacityActive: Config.barTransparent && Config.barDynamicOpacity
    readonly property bool wallpaperSamplingActive: (Config.barTransparent || baseBgAlpha < 0.75) && (Config.barDynamicOpacity || !Theme.isDark)

    property bool lightModeUseLightInk: false
    property real dynamicBgAlpha: 0.0
    Behavior on dynamicBgAlpha { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    readonly property real effectiveBgAlpha: dynamicOpacityActive ? dynamicBgAlpha : baseBgAlpha

    property var _lastRegionMetrics: ({})
    property string _lastLayoutSig: ""
    property bool _pendingForceSample: false

    function recomputeDynamicOpacity() {
        const isPrimary = !ShellState.focusedScreen || barWindow.screen === ShellState.focusedScreen;
        const res = Contrast.computeOpacityState({
            samplingActive: barWindow.wallpaperSamplingActive,
            dynamicActive: barWindow.dynamicOpacityActive,
            baseAlpha: barWindow.baseBgAlpha,
            isDark: Theme.isDark,
            fgColor: Theme.foreground,
            surfColor: Theme.surface,
            lightInkColor: Qt.color("#f8f8fc"),
            regs: barWindow._lastRegionMetrics
        });
        barWindow.lightModeUseLightInk = res.lightInk;
        barWindow.dynamicBgAlpha = res.alpha;
        if (isPrimary) Theme.barSmartState = res.smartState;
    }

    function modFg(key) { return barWindow.lightModeUseLightInk ? "#f8f8fc" : Theme.foreground; }
    function modMuted(key) { return barWindow.lightModeUseLightInk ? "#d4d4de" : Theme.color7; }
    function modWsMuted(key) { return barWindow.lightModeUseLightInk ? "#e4e4ee" : Theme.color15; }
    function modHover(key) { return barWindow.lightModeUseLightInk ? Qt.rgba(1, 1, 1, 0.14) : Theme.alpha(Theme.foreground, 0.08); }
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
            const it = mods[keys[i]];
            if (!it || !it.visible || it.width <= 0 || it.height <= 0) continue;
            const p = it.mapToItem(barContent, 0, 0);
            const ry = barWindow.isBottom
                ? Math.max(0, Math.round(sh - Theme.barMargin - barWindow.height + p.y))
                : Math.max(0, Math.round(Theme.barMargin + p.y));
            regs.push({ id: keys[i], x: Math.max(0, Math.round(Theme.barMarginLeft + p.x)), y: ry, w: Math.max(4, Math.round(it.width)), h: Math.max(8, Math.round(it.height)) });
        }
        return regs;
    }

    function scheduleContrastSample(force) {
        if (force) barWindow._pendingForceSample = true;
        lumaDebounce.restart();
    }

    function requestLumaSample(force) {
        if (!barWindow.wallpaperSamplingActive || !barWindow.visible) { barWindow.recomputeDynamicOpacity(); return; }
        const sw = Math.max(120, Math.round(barWindow.screen ? barWindow.screen.width : (barWindow.width + Theme.barMargin * 2)));
        const sh = Math.max(120, Math.round(barWindow.screen ? barWindow.screen.height : 900));
        const regs = barWindow.collectBarRegions();
        if (regs.length === 0) return;
        const outName = barWindow.screen ? String(barWindow.screen.name || "") : "";
        const sig = outName + "|" + Config.barStyle + "|" + Config.barPosition + "|" + Theme.wallpaperRevision + "|" + Theme.outputWallpaperRevision(outName) + "|" + regs.map(r => r.id + ":" + Math.round(r.x / 16) + ":" + Math.round(r.w / 16)).join(",");
        if (!force && sig === barWindow._lastLayoutSig) return;
        if (lumaProc.running) { barWindow._pendingForceSample = true; return; }
        barWindow._lastLayoutSig = sig;
        barWindow._pendingForceSample = false;
        lumaProc.command = [Config.helperBin, "wallpaper-contrast", "--spec", JSON.stringify({ monitor: outName, screenW: sw, screenH: sh, regions: regs })];
        lumaProc.running = true;
    }

    Process {
        id: lumaProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const res = JSON.parse(text);
                    if (res && res.ok && res.regions) { barWindow._lastRegionMetrics = res.regions; barWindow.recomputeDynamicOpacity(); }
                } catch (e) {}
                if (barWindow._pendingForceSample) lumaDebounce.restart();
            }
        }
    }

    Timer { id: lumaDebounce; interval: 140; repeat: false; onTriggered: barWindow.requestLumaSample(barWindow._pendingForceSample) }

    Connections {
        target: Theme
        function onWallpaperRevisionChanged() { if (barWindow.wallpaperSamplingActive) barWindow.scheduleContrastSample(true); }
        function onOutputWallpaperChanged(outputName) { if (barWindow.wallpaperSamplingActive && barWindow.screen && String(barWindow.screen.name || "") === outputName) barWindow.scheduleContrastSample(true); }
        function onLastTextChanged() { if (barWindow.wallpaperSamplingActive) barWindow.recomputeDynamicOpacity(); }
        function onModeChanged() {
            if (barWindow.wallpaperSamplingActive && Object.keys(barWindow._lastRegionMetrics || {}).length === 0) barWindow.scheduleContrastSample(true);
            else barWindow.recomputeDynamicOpacity();
        }
    }

    onWallpaperSamplingActiveChanged: if (wallpaperSamplingActive) scheduleContrastSample(true); else recomputeDynamicOpacity()
    onDynamicOpacityActiveChanged: recomputeDynamicOpacity()
    onBaseBgAlphaChanged: if (wallpaperSamplingActive) recomputeDynamicOpacity()
    onWidthChanged: if (wallpaperSamplingActive) scheduleContrastSample(true)
    onIsBottomChanged: if (wallpaperSamplingActive) scheduleContrastSample(true)

    Connections {
        target: Config
        function onBarChanged() { if (barWindow.wallpaperSamplingActive) barWindow.scheduleContrastSample(true); }
        function onBarStyleChanged() { barWindow.activePopup = ""; if (barWindow.wallpaperSamplingActive) barWindow.scheduleContrastSample(true); }
        function onAutoHideBarChanged() {
            if (!Config.autoHideBar) { hideTimer.stop(); barWindow.barShown = true; }
            else if (!hoverSensor.hovered && barWindow.activePopup === "") hideTimer.restart();
        }
    }

    Item {
        id: inputMaskItem
        anchors.top: barWindow.isSidebar ? parent.top : (barWindow.isBottom ? undefined : parent.top)
        anchors.bottom: barWindow.isSidebar ? parent.bottom : (barWindow.isBottom ? parent.bottom : undefined)
        anchors.left: (barWindow.isSidebar && barWindow.isRightSidebar) ? undefined : parent.left
        anchors.right: (barWindow.isSidebar && !barWindow.isRightSidebar) ? undefined : parent.right
        width: (barWindow.isSidebar && Config.autoHideBar && !barWindow.barShown) ? barWindow.revealHeight : barWindow.width
        height: (!barWindow.isSidebar && Config.autoHideBar && !barWindow.barShown) ? barWindow.revealHeight : barWindow.height
    }

    Timer {
        id: hideTimer
        interval: 380; repeat: false
        onTriggered: if (Config.autoHideBar && !hoverSensor.hovered && barWindow.activePopup === "") barWindow.barShown = false
    }

    Component.onCompleted: {
        if (Config.autoHideBar) { barShown = false; hideTimer.start(); }
        if (wallpaperSamplingActive) scheduleContrastSample(true);
    }

    Timer {
        id: popupUnloadTimer
        interval: 180; repeat: false
        onTriggered: {
            const now = Date.now(), cur = barWindow._closingPopups || {}, next = {};
            let soonest = 0;
            for (const key in cur) {
                if (cur[key] > now) { next[key] = cur[key]; const rem = cur[key] - now; if (soonest === 0 || rem < soonest) soonest = rem; }
            }
            barWindow._closingPopups = next;
            if (soonest > 0) { popupUnloadTimer.interval = Math.max(30, soonest); popupUnloadTimer.restart(); }
            else Qt.callLater(gc);
        }
    }

    onActivePopupChanged: {
        if (activePopup !== "") {
            hideTooltip(null);
            if (barWindow.notifications && barWindow.notifications.centerOpen) barWindow.notifications.closeCenter();
        }
        const prev = _prevActivePopup; _prevActivePopup = activePopup;
        const now = Date.now(), next = Object.assign({}, barWindow._closingPopups || {});
        let changed = false;
        if (prev !== "" && prev !== activePopup) { next[prev] = now + 180; changed = true; }
        if (activePopup !== "" && next[activePopup]) { delete next[activePopup]; changed = true; }
        if (changed) {
            barWindow._closingPopups = next;
            let soonest = 0;
            for (const key in next) { const rem = next[key] - now; if (soonest === 0 || rem < soonest) soonest = rem; }
            if (soonest > 0) { popupUnloadTimer.interval = Math.max(30, soonest); popupUnloadTimer.restart(); }
            else popupUnloadTimer.stop();
        }
        if (activePopup !== "") { hideTimer.stop(); barWindow.barShown = true; }
        else if (Config.autoHideBar && !hoverSensor.hovered) hideTimer.restart();
    }

    MouseArea { anchors.fill: parent; z: -1; onClicked: barWindow.activePopup = "" }

    Item {
        anchors.top: barWindow.isSidebar ? parent.top : (barWindow.isBottom ? undefined : parent.top)
        anchors.bottom: barWindow.isSidebar ? parent.bottom : (barWindow.isBottom ? parent.bottom : undefined)
        anchors.left: (barWindow.isSidebar && barWindow.isRightSidebar) ? undefined : parent.left
        anchors.right: (barWindow.isSidebar && !barWindow.isRightSidebar) ? undefined : parent.right
        width: (barWindow.isSidebar && Config.autoHideBar && !barWindow.barShown) ? barWindow.revealHeight : parent.width
        height: (!barWindow.isSidebar && Config.autoHideBar && !barWindow.barShown) ? barWindow.revealHeight : parent.height
        z: 10
        HoverHandler {
            id: hoverSensor
            onHoveredChanged: {
                if (hovered) { hideTimer.stop(); barWindow.barShown = true; }
                else if (Config.autoHideBar && barWindow.activePopup === "") hideTimer.restart();
            }
        }
    }

    Item {
        id: barContent
        width: parent.width
        height: parent.height
        x: (barWindow.isSidebar && Config.autoHideBar && !barWindow.barShown) ? (barWindow.isRightSidebar ? Theme.sidebarWidth : -Theme.sidebarWidth) : 0
        y: (!barWindow.isSidebar && Config.autoHideBar && !barWindow.barShown) ? (barWindow.isBottom ? Theme.barHeight : -Theme.barHeight) : 0
        opacity: (Config.autoHideBar && !barWindow.barShown) ? 0.0 : 1.0

        Behavior on x { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionDefaultOvershoot * 0.4 } }
        Behavior on y { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionDefaultOvershoot * 0.4 } }
        Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }

        // Unified Bar Surface (Minimal = sleek edge-to-edge, Classic = ChromeOS M3 translucent shelf, Sidebar = flush vertical rail)
        Rectangle {
            anchors.fill: parent
            radius: (!barWindow.isSidebar && !barWindow.isClassic && Theme.barMargin > 0) ? Theme.barRadius : 0
            color: barWindow.isClassic
                ? Theme.alpha(Theme.surfaceContainer, Math.max(0.88, barWindow.effectiveBgAlpha))
                : Theme.alpha(Theme.surface, barWindow.effectiveBgAlpha)
            border.width: (Config.autoHideBar && barWindow.effectiveBgAlpha > 0.15) ? 1 : 0
            border.color: Theme.popupBorderColor
            Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

            // Subtle ChromeOS shelf inner hairline border
            Rectangle {
                visible: barWindow.isClassic
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: barWindow.isBottom ? parent.top : undefined
                anchors.bottom: barWindow.isBottom ? undefined : parent.bottom
                height: 1
                color: Theme.alpha(Theme.outline_variant, 0.75)
            }
        }

        Loader {
            anchors.fill: parent
            active: !barWindow.isSidebar
            sourceComponent: BarModuleHost { parentBarWindow: barWindow }
        }

        Loader {
            anchors.fill: parent
            active: barWindow.isSidebar
            sourceComponent: BarSidebarView { parentBarWindow: barWindow }
        }

        Item {
            id: settingsCornerHotspot
            anchors.top: barWindow.isSidebar ? undefined : parent.top
            anchors.bottom: barWindow.isSidebar ? parent.bottom : undefined
            anchors.right: parent.right
            width: barWindow.isSidebar ? parent.width : 2
            height: barWindow.isSidebar ? 2 : parent.height
            z: 25
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton) {
                        ShellHealth.pendingSettingsView = "general";
                        if (barWindow.activePopup === "settings") barWindow.activePopup = "";
                        Qt.callLater(() => { barWindow.activePopup = "settings"; });
                    } else {
                        ShellHealth.pendingSettingsView = "";
                        barWindow.activePopup = (barWindow.activePopup === "settings" ? "" : "settings");
                    }
                }
            }
        }
    }

    BarPopupsHost {
        parentBarWindow: barWindow
        cornerHotspot: settingsCornerHotspot
    }
}
