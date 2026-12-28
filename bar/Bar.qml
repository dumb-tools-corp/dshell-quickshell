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

    anchors {
        top: true
        left: true
        right: true
    }
    margins {
        left: Theme.barMarginLeft
        right: Theme.barMarginRight
        top: Theme.barMargin
    }

    implicitHeight: Theme.barHeight
    color: "transparent"

    exclusionMode: ExclusionMode.Auto
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell"

    mask: Region { item: inputMaskItem }

    property string activePopup: ""
    property var _closingPopups: ({})
    property string _prevActivePopup: ""
    property var notifications: null
    property var trayItem: null
    property var trayAnchor: null
    readonly property bool pointerInsideBar: hoverSensor.hovered
    property Item hoveredItem: null

    function _itemContainsPoint(item, px, py) {
        if (!item || !item.visible || item.opacity <= 0 || item.width <= 0 || item.height <= 0) return false;
        let cur = item;
        while (cur && cur !== barContent) {
            if (!cur.visible || cur.opacity <= 0) return false;
            if (cur === item || cur.clip) {
                const pt = hoverSensorHost.mapToItem(cur, px, py);
                if (pt.x < 0 || pt.y < 0 || pt.x >= cur.width || pt.y >= cur.height) return false;
            }
            cur = cur.parent;
        }
        return cur === barContent;
    }

    function _findHoverTarget(container, px, py) {
        if (!container || !container.visible || container.opacity <= 0) return null;
        if (container.hasOwnProperty("barHoverTarget") && container.barHoverTarget) {
            return _itemContainsPoint(container, px, py) ? container : null;
        }
        if (container.clip) {
            if (container.width <= 0 || container.height <= 0) return null;
            const cpt = hoverSensorHost.mapToItem(container, px, py);
            if (cpt.x < 0 || cpt.y < 0 || cpt.x >= container.width || cpt.y >= container.height) return null;
        }
        const kids = container.children;
        if (!kids || kids.length === 0) return null;
        for (let i = kids.length - 1; i >= 0; i--) {
            const child = kids[i];
            if (!child || !child.visible || child.opacity <= 0) continue;
            if (child.width > 0 && child.height > 0) {
                const pt = hoverSensorHost.mapToItem(child, px, py);
                if (pt.x < 0 || pt.y < 0 || pt.x >= child.width || pt.y >= child.height) continue;
            } else if (child.clip || (child.hasOwnProperty("barHoverTarget") && child.barHoverTarget)) {
                continue;
            }
            const hit = _findHoverTarget(child, px, py);
            if (hit) return hit;
        }
        return null;
    }

    function updateHoveredItem() {
        if (!hoverSensor.hovered || !barWindow.visible) {
            if (barWindow.hoveredItem !== null) barWindow.hoveredItem = null;
            return;
        }
        const px = hoverSensor.point.position.x;
        const py = hoverSensor.point.position.y;
        if (px < 0 || py < 0 || px >= barContent.width || py >= barContent.height) {
            if (barWindow.hoveredItem !== null) barWindow.hoveredItem = null;
            return;
        }
        if (barWindow.hoveredItem && _itemContainsPoint(barWindow.hoveredItem, px, py)) {
            return;
        }
        const next = barModuleHost ? _findHoverTarget(barModuleHost, px, py) : null;
        if (barWindow.hoveredItem !== next) {
            barWindow.hoveredItem = next;
        }
    }

    function containsPointer(item) {
        if (!barWindow.pointerInsideBar) return false;
        const px = hoverSensor.point.position.x;
        const py = hoverSensor.point.position.y;
        if (px < 0 || py < 0) return false;
        return _itemContainsPoint(item, px, py);
    }

    function isPopupClosing(name) { return !!(barWindow._closingPopups && barWindow._closingPopups[name]); }
    function togglePopup(name) {
        const key = String(name || "");
        if (!key) return;
        barWindow.activePopup = (barWindow.activePopup === key) ? "" : key;
    }

    readonly property real baseBgAlpha: Math.max(0.0, Math.min(1.0, Config.barOpacity))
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
        if (barWindow.pointerInsideBar) barWindow.updateHoveredItem();
        if (barWindow.wallpaperSamplingActive) barWindow.scheduleContrastSample(false);
    }
    function unregisterModule(id, item) {
        const cur = barWindow.loadedModules || {};
        if (cur[id] !== item) return;
        const next = Object.assign({}, cur);
        delete next[id];
        barWindow.loadedModules = next;
        barWindow.loadedModulesRevision++;
        if (barWindow.pointerInsideBar) barWindow.updateHoveredItem();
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
            const ry = Math.max(0, Math.round(Theme.barMargin + p.y));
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
        const sig = outName + "|" + Theme.wallpaperRevision + "|" + Theme.outputWallpaperRevision(outName) + "|" + regs.map(r => r.id + ":" + Math.round(r.x / 16) + ":" + Math.round(r.w / 16)).join(",");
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
    onWidthChanged: {
        if (wallpaperSamplingActive) scheduleContrastSample(true);
        if (pointerInsideBar) updateHoveredItem();
    }
    onVisibleChanged: if (!visible) hoveredItem = null

    Connections {
        target: barWindow.hoveredItem
        ignoreUnknownSignals: true
        function onVisibleChanged() { barWindow.updateHoveredItem(); }
        function onWidthChanged() { barWindow.updateHoveredItem(); }
        function onHeightChanged() { barWindow.updateHoveredItem(); }
        function onXChanged() { barWindow.updateHoveredItem(); }
        function onYChanged() { barWindow.updateHoveredItem(); }
    }

    Connections {
        target: Config
        function onBarChanged() { if (barWindow.wallpaperSamplingActive) barWindow.scheduleContrastSample(true); }
    }

    Item {
        id: inputMaskItem
        anchors.fill: parent
    }

    Component.onCompleted: {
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
            if (barWindow.activePopup !== "traymenu" && !next["traymenu"]) {
                barWindow.trayItem = null;
                barWindow.trayAnchor = null;
            }
            if (soonest > 0) { popupUnloadTimer.interval = Math.max(30, soonest); popupUnloadTimer.restart(); }
        }
    }

    onActivePopupChanged: {
        if (activePopup !== "") {
            if (barWindow.notifications && barWindow.notifications.centerOpen) barWindow.notifications.closeCenter();
        }
        const prev = _prevActivePopup; _prevActivePopup = activePopup;
        const now = Date.now(), next = Object.assign({}, barWindow._closingPopups || {});
        let changed = false;
        if (prev !== "" && prev !== activePopup) {
            next[prev] = now + 125;
            changed = true;
        }
        if (activePopup !== "" && next[activePopup]) { delete next[activePopup]; changed = true; }
        if (changed) {
            barWindow._closingPopups = next;
            let soonest = 0;
            for (const key in next) { const rem = next[key] - now; if (soonest === 0 || rem < soonest) soonest = rem; }
            if (soonest > 0) { popupUnloadTimer.interval = Math.max(30, soonest); popupUnloadTimer.restart(); }
            else popupUnloadTimer.stop();
        }
    }

    MouseArea { anchors.fill: parent; z: -1; onClicked: barWindow.activePopup = "" }

    Item {
        id: hoverSensorHost
        anchors.fill: parent
        z: 10
        HoverHandler {
            id: hoverSensor
            onHoveredChanged: barWindow.updateHoveredItem()
            onPointChanged: barWindow.updateHoveredItem()
        }
    }

    Item {
        id: barContent
        width: parent.width
        height: parent.height

        // Minimal edge-to-edge Bar Surface
        Rectangle {
            anchors.fill: parent
            radius: Theme.barMargin > 0 ? Theme.barRadius : 0
            color: Theme.alpha(Theme.surface, barWindow.effectiveBgAlpha)
            border.width: 0
            border.color: Theme.popupBorderColor
            Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
        }

        BarModuleHost {
            id: barModuleHost
            parentBarWindow: barWindow
        }

        Item {
            id: settingsCornerHotspot
            anchors.top: parent.top
            anchors.right: parent.right
            width: 2
            height: parent.height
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
