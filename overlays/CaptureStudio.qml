import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."
import "CaptureStudioLogic.js" as CaptureStudioLogic

// Native Wayland Capture Studio (replaces omasnap):
//   - Instant freeze-frame Region / Window / Fullscreen screenshot (Ctrl+A for Fullscreen)
//   - Live Vertical Scrolling Screenshot with overlap stitching + floating HUD
//   - Screen Recording (MP4 via wf-recorder) with audio toggle
//   - Post-Capture Preview Toast (Copy, Pin, Annotate, OCR, Open Folder, Delete)
//   - Floating always-on-top Pinned Images (drag, zoom, opacity)
//   - Built-in Annotation Editor (Arrow, Rect, Pen, Highlight, Blur/Redact, Text, Undo)
//
// IPC:
//   quickshell ipc call capture toggle [smart|region|window|fullscreen|scroll|record]
//   quickshell ipc call capture open [mode]
//   quickshell ipc call capture region | window | fullscreen | scroll | record
//   quickshell ipc call capture stop | finishScroll | cancel
//   quickshell ipc call capture pin <path>
//   quickshell ipc call capture edit <path>
//   quickshell ipc call capture clipboardEdit
Scope {
    id: root

    // ---- Overlay state ----
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    property bool overlayOpen: false
    property string captureMode: "smart" // "smart" | "region" | "window" | "scroll" | "record"
    property string audioMode: "none"    // "none" | "system" | "mic"
    property string freezePath: runtimeDir + "/qs_capture_freeze.png"
    property int freezeSeq: 0
    property var monitorSnapshots: ({})
    property var activeFreezePaths: []
    property string activeHoverMonitor: ""
    property bool _freezeInUse: false

    // Target monitor geometry (logical coords from hyprctl monitors -j)
    property var targetScreen: null
    property string monitorName: ""
    property real monitorX: 0
    property real monitorY: 0
    property real monitorW: 1920
    property real monitorH: 1080
    property real monitorScale: 1.0
    property var visibleWindows: []

    onOverlayOpenChanged: {
        if (!overlayOpen && !_freezeInUse) {
            cleanupFreezeFiles();
        }
    }

    Component.onDestruction: cleanupFreezeFiles()

    // ---- Scroll capture state ----
    property bool scrollActive: false
    property string scrollOutPath: ""
    property string scrollPreviewPath: runtimeDir + "/qs_scroll_preview.png"
    property int scrollPreviewSeq: 0
    property int scrollFrames: 0
    property int scrollWidth: 0
    property int scrollHeight: 0
    property string scrollWarnMsg: ""
    property bool scrollHudRight: true
    property bool scrollHudVisible: true

    // ---- Screen recording state ----
    property bool recordModalOpen: false
    property string recordTargetMonitor: ""
    property var recordCustomRegion: null // null or { x, y, w, h, gx, gy, monName, monW, monH }
    property string customAudioSource: ""
    property string recordQuality: "high"  // "standard" | "high" | "lossless"
    property int recordCountdownSecs: 3    // 0 | 3 | 5
    property bool recordConstantFps: false
    property bool recordActive: false
    property string recordPath: ""
    property int recordSeconds: 0
    property int recordFps: 60             // 60 | 30 | 0 (Auto)
    property string recordFormat: "mp4"    // "mp4" | "mkv" | "gif"
    property bool recordCountdownEnabled: recordCountdownSecs > 0
    property bool countdownActive: false
    property int countdownRemaining: 0
    property string countdownGeometry: ""
    property string countdownOutput: ""
    readonly property string recordStatePath: runtimeDir + "/quickshell-recording.json"
    property int recordPid: 0
    property double recordStartMs: 0
    property bool _recordStopping: false

    // ---- GIF export state ----
    property bool gifConverting: false

    // ---- Color Picker (Eyedropper) state ----
    property bool colorToastVisible: false
    property bool colorToastHovered: false
    property var pickedColor: ({ hex: "#FFFFFF", rgb: "rgb(255, 255, 255)", oklch: "oklch(100% 0 0)" })
    property var recentColors: []
    property bool _colorsLoaded: false

    // ---- Post-capture toast state ----
    property bool toastVisible: false
    property string toastPath: ""
    property string toastKind: "image" // "image" | "scroll" | "video"
    property string toastSubtitle: ""
    property int toastSeq: 0
    property bool toastHovered: false

    // ---- Pinned floating images ----
    property var pinnedImages: [] // [{ id, path, seq, x, y, w, h, opacity }]
    property int pinIdCounter: 1

    // ---- Annotation editor state ----
    property bool editorOpen: false
    property string editorPath: ""
    property int editorSeq: 0

    // Keep CaptureRecordModal alive briefly after close so ScreencopyView frees its GL texture.
    property bool _recordModalKeepAlive: false
    Timer {
        id: recordModalUnloadTimer
        interval: 180
        repeat: false
        onTriggered: {
            if (!root.recordModalOpen) root._recordModalKeepAlive = false;
        }
    }
    onRecordModalOpenChanged: {
        if (recordModalOpen) {
            recordModalUnloadTimer.stop();
            _recordModalKeepAlive = true;
        } else if (_recordModalKeepAlive) {
            recordModalUnloadTimer.restart();
        }
    }

    // Signals shell.qml whether CaptureStudio has any active UI, session, or background job.
    readonly property bool busy: overlayOpen || recordModalOpen || _recordModalKeepAlive
        || scrollActive || recordActive || countdownActive || gifConverting
        || colorToastVisible || toastVisible || editorOpen
        || (pinnedImages && pinnedImages.length > 0)
        || capturePipeline.busy || recordEngine.busy

    readonly property string helperBin: Config.helperBin

    function timestampStr() {
        const d = new Date();
        const pad = n => String(n).padStart(2, "0");
        return d.getFullYear() + pad(d.getMonth() + 1) + pad(d.getDate())
            + "-" + pad(d.getHours()) + pad(d.getMinutes()) + pad(d.getSeconds());
    }

    function nextShotPath(prefix) {
        return Config.expandHome(Config.captureSaveDir) + "/" + (prefix || "shot") + "-" + timestampStr() + ".png";
    }

    function nextRecordPath(ext) {
        return Config.expandHome(Config.recordingSaveDir) + "/rec-" + timestampStr() + "." + (ext || "mp4");
    }

    function resolveFocusedScreen() {
        return ShellState.focusedScreen;
    }

    function screenByName(name) {
        if (name) {
            for (let i = 0; i < Quickshell.screens.length; i++) {
                if (Quickshell.screens[i] && Quickshell.screens[i].name === name) return Quickshell.screens[i];
            }
        }
        return resolveFocusedScreen();
    }

    function monitorInfoFor(screenObj) {
        const name = screenObj && screenObj.name ? String(screenObj.name) : root.monitorName;
        if (name && root.monitorSnapshots && root.monitorSnapshots[name]) {
            return root.monitorSnapshots[name];
        }
        return {
            name: name || "",
            x: root.monitorX,
            y: root.monitorY,
            w: (screenObj && screenObj.width > 0) ? screenObj.width : root.monitorW,
            h: (screenObj && screenObj.height > 0) ? screenObj.height : root.monitorH,
            scale: root.monitorScale,
            freezePath: root.freezePath,
            windows: root.visibleWindows
        };
    }

    function cleanupFreezeFiles() {
        const paths = [];
        const seen = {};
        const list = Array.isArray(root.activeFreezePaths) ? root.activeFreezePaths : [];
        for (let i = 0; i < list.length; i++) {
            const p = String(list[i] || "").trim();
            if (p && !seen[p]) { seen[p] = true; paths.push(p); }
        }
        if (root.freezePath && !seen[root.freezePath]) {
            seen[root.freezePath] = true;
            paths.push(root.freezePath);
        }
        root.activeFreezePaths = [];
        if (paths.length > 0) {
            Quickshell.execDetached(["rm", "-f"].concat(paths));
        }
    }

    // ---- Public entrypoints (logic lives in CaptureStudioLogic.js) ----
    function openRecordModal() { return CaptureStudioLogic.openRecordModal(root); }
    function launchRecordingFromModal() { return CaptureStudioLogic.launchRecordingFromModal(root); }
    function startCapture(mode, toggleIfOpen) { return CaptureStudioLogic.startCapture(root, mode, toggleIfOpen); }
    function commitSelection(rx, ry, rw, rh, monInfo) { return CaptureStudioLogic.commitSelection(root, rx, ry, rw, rh, monInfo); }
    function pickColorAt(mx, my, monInfo) { return CaptureStudioLogic.pickColorAt(root, mx, my, monInfo); }
    function handleStop() { return CaptureStudioLogic.handleStop(root); }
    function handleCancel() { return CaptureStudioLogic.handleCancel(root); }

    // ---- Pipeline entrypoints (process/timer plumbing lives in CaptureStudioPipeline.qml) ----
    function startPrep() { return capturePipeline.startPrep(); }
    function captureFullscreenNow() { return capturePipeline.captureFullscreenNow(); }
    function startCrop(out, srcFreeze, x, y, w, h, monW, monH) { return capturePipeline.startCrop(out, srcFreeze, x, y, w, h, monW, monH); }
    function startColorSample(srcFreeze, nx, ny) { return capturePipeline.startColorSample(srcFreeze, nx, ny); }
    function convertVideoToGif(mp4Path, removeSource) { return capturePipeline.convertVideoToGif(mp4Path, removeSource); }
    function startScrollCapture(geometry) { return capturePipeline.startScroll(geometry); }
    function sendScrollCmd(cmd) { return capturePipeline.sendScroll(cmd); }
    function finishScrollCapture() { return capturePipeline.finishScroll(); }
    function cancelScrollCapture() { return capturePipeline.cancelScroll(); }
    function runOcr(path) { return capturePipeline.runOcr(path); }
    function openClipboardEditor() { return capturePipeline.openClipboardEditor(); }

    // ---- Recording entrypoints (plumbing lives in CaptureStudioRecording.qml) ----
    function startRecording(geometry, outputName) { return recordEngine.start(geometry, outputName); }
    function stopRecording() { return recordEngine.stop(); }
    function startRecordCountdown(geometry, outputName, seconds) { return recordEngine.startCountdown(geometry, outputName, seconds); }
    function cancelRecordCountdown() { return recordEngine.cancelCountdown(); }

    // =========================================================================
    // SCREEN COLOR PICKER (EYEDROPPER) + OKLCH CONVERSION
    // =========================================================================
    function restoreRecentColors() {
        if (!RuntimeState.isLoaded || root._colorsLoaded) return;
        const saved = RuntimeState.get("capture_recent_colors", []);
        if (Array.isArray(saved)) root.recentColors = saved.slice(0, 10);
        root._colorsLoaded = true;
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() { if (RuntimeState.isLoaded) root.restoreRecentColors(); }
    }

    function rgbToOklch(r8, g8, b8) {
        return CaptureStudioLogic.rgbToOklch(r8, g8, b8);
    }

    function copyColorValue(val, tag) {
        if (!val) return;
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", String(val)]);
        Notify.status("Copied " + (tag || "color") + ": " + val);
    }

    function notifyStatus(msg) {
        Notify.status(msg);
    }

    Timer {
        id: colorToastTimer
        interval: 12000
        repeat: false
        onTriggered: { if (!root.colorToastHovered) root.colorToastVisible = false; }
    }

    function restartColorToastTimer() {
        colorToastTimer.restart();
    }

    // =========================================================================
    // POST-CAPTURE ACTIONS (Toast, OCR, Pin, Annotate, Clipboard Edit)
    // =========================================================================
    function showToast(path, kind, subtitle) {
        root.toastPath = String(path || "");
        root.toastKind = String(kind || "image");
        root.toastSubtitle = (subtitle === undefined || subtitle === null) ? "Saved" : String(subtitle);
        root.toastSeq++;
        root.toastVisible = true;
        toastAutoHide.restart();
    }

    Timer {
        id: toastAutoHide
        interval: 8000
        repeat: false
        onTriggered: {
            if (!root.toastHovered) root.toastVisible = false;
        }
    }

    function copyImageToClipboard(path) {
        if (!path) return;
        const isGif = String(path).toLowerCase().endsWith(".gif");
        const mime = isGif ? "image/gif" : "image/png";
        Quickshell.execDetached(["sh", "-c", "wl-copy -t \"$1\" < \"$2\"", "sh", mime, path]);
        Notify.status(isGif ? "Copied GIF to clipboard" : "Copied image to clipboard");
    }

    function pinImage(path) {
        if (!path) return;
        const list = root.pinnedImages.slice();
        const offset = (list.length % 5) * 28;
        const scr = root.targetScreen || resolveFocusedScreen();
        list.push({
            id: root.pinIdCounter++,
            path: String(path),
            seq: Date.now(),
            screenName: scr && scr.name ? String(scr.name) : "",
            x: 80 + offset,
            y: 80 + offset,
            w: 420,
            h: 280,
            opacity: 1.0
        });
        root.pinnedImages = list;
        root.toastVisible = false;
    }

    function removePin(pinId) {
        root.pinnedImages = root.pinnedImages.filter(p => p.id !== pinId);
    }

    function openEditor(path) {
        if (!path) return;
        root.toastVisible = false;
        root.editorPath = String(path);
        root.editorSeq++;
        root.editorOpen = true;
    }

    // =========================================================================
    // EXTRACTED CAPTURE PIPELINE / RECORDING ENGINE
    // =========================================================================
    CaptureStudioPipeline {
        id: capturePipeline
        studio: root
    }

    CaptureStudioRecording {
        id: recordEngine
        studio: root
    }

    Component.onCompleted: {
        restoreRecentColors();
    }

    // ---- Wire ShellState bar-pill signals ----
    Connections {
        target: ShellState
        function onStopRecordingRequested() { root.stopRecording(); }
        function onFinishScrollRequested() { root.finishScrollCapture(); }
        function onCancelScrollRequested() { root.cancelScrollCapture(); }
    }

    // =========================================================================
    // UI 1: INTERACTIVE MULTI-MONITOR FREEZE-FRAME CAPTURE OVERLAY (extracted to CaptureSelectorOverlay.qml)
    // =========================================================================
    LazyLoader {
        id: overlayLoader
        active: root.overlayOpen

        CaptureSelectorOverlay {
            studio: root
        }
    }

    // =========================================================================
    // UI 1B: DEDICATED 760x520 SCREEN RECORDER STUDIO MODAL
    // =========================================================================
    LazyLoader {
        id: recordModalLoader
        active: root.recordModalOpen || root._recordModalKeepAlive

        CaptureRecordModal {
            id: recordModal
            open: root.recordModalOpen
            targetScreen: root.targetScreen
            selectedMonitorName: root.recordTargetMonitor
            customRegion: root.recordCustomRegion
            audioMode: root.audioMode
            customAudioSource: root.customAudioSource
            recordFps: root.recordFps
            recordFormat: root.recordFormat
            recordQuality: root.recordQuality
            countdownSecs: root.recordCountdownSecs
            constantFps: root.recordConstantFps

            onSelectedMonitorNameChanged: root.recordTargetMonitor = selectedMonitorName
            onClearCustomRegionRequested: root.recordCustomRegion = null
            onAudioModeChanged: root.audioMode = audioMode
            onCustomAudioSourceChanged: root.customAudioSource = customAudioSource
            onRecordFpsChanged: root.recordFps = recordFps
            onRecordFormatChanged: root.recordFormat = recordFormat
            onRecordQualityChanged: root.recordQuality = recordQuality
            onCountdownSecsChanged: root.recordCountdownSecs = countdownSecs
            onConstantFpsChanged: root.recordConstantFps = constantFps

            onClosed: root.recordModalOpen = false
            onPickRegionRequested: {
                root.recordModalOpen = false;
                root.startCapture("recordRegion", false);
            }
            onStartRequested: root.launchRecordingFromModal()
        }
    }

    // =========================================================================
    // UI 2: NON-BLOCKING FLOATING SCROLLING CAPTURE HUD (extracted to CaptureScrollHud.qml)
    // =========================================================================
    LazyLoader {
        id: scrollHudLoader
        active: root.scrollActive && root.scrollHudVisible

        CaptureScrollHud {
            targetScreen: root.targetScreen
            hudRight: root.scrollHudRight
            warnMsg: root.scrollWarnMsg
            frames: root.scrollFrames
            stitchHeight: root.scrollHeight
            previewPath: root.scrollPreviewPath
            previewSeq: root.scrollPreviewSeq
            onFinishRequested: root.finishScrollCapture()
            onSnapRequested: root.sendScrollCmd("SNAP")
            onCancelRequested: root.cancelScrollCapture()
        }
    }

    // =========================================================================
    // UI 3: POST-CAPTURE PREVIEW TOAST
    // =========================================================================
    property bool _hasGioTrash: false
    property bool _gioChecked: false
    property bool _deleteConfirmArmed: false

    Process {
        id: gioCheckProc
        command: ["sh", "-c", "command -v gio >/dev/null 2>&1 && echo 1 || echo 0"]
        stdout: StdioCollector {
            onStreamFinished: {
                root._hasGioTrash = (String(text || "").trim() === "1");
                root._gioChecked = true;
            }
        }
    }

    Timer {
        id: deleteConfirmResetTimer
        interval: 4000
        repeat: false
        onTriggered: root._deleteConfirmArmed = false
    }

    onToastVisibleChanged: {
        root._deleteConfirmArmed = false;
        deleteConfirmResetTimer.stop();
        if (toastVisible && !root._gioChecked && !gioCheckProc.running) {
            gioCheckProc.running = true;
        }
    }
    onToastPathChanged: {
        root._deleteConfirmArmed = false;
        deleteConfirmResetTimer.stop();
    }

    LazyLoader {
        id: toastLoader
        active: root.toastVisible

        CapturePostToast {
            targetScreen: root.targetScreen
            toastKind: root.toastKind
            toastPath: root.toastPath
            toastSubtitle: root.toastSubtitle
            toastSeq: root.toastSeq
            gifConverting: root.gifConverting
            deleteConfirmArmed: root._deleteConfirmArmed
            onHoverChanged: (hov) => {
                root.toastHovered = hov;
                if (!hov && root.toastVisible) toastAutoHide.restart();
            }
            onDismissed: root.toastVisible = false
            onPreviewClicked: {
                if (root.toastKind === "image" || root.toastKind === "scroll") {
                    root.openEditor(root.toastPath);
                } else {
                    Quickshell.execDetached(["xdg-open", root.toastPath]);
                }
            }
            onActionRequested: (a) => {
                if (a === "edit") root.openEditor(root.toastPath);
                else if (a === "pin") root.pinImage(root.toastPath);
                else if (a === "ocr") root.runOcr(root.toastPath);
                else if (a === "copy") root.copyImageToClipboard(root.toastPath);
                else if (a === "open") { root.toastVisible = false; Quickshell.execDetached(["xdg-open", root.toastPath]); }
                else if (a === "gif") { root.convertVideoToGif(root.toastPath); }
                else if (a === "folder") {
                    root.toastVisible = false;
                    const dir = root.toastPath.replace(/\/[^\/]+$/, "");
                    Quickshell.execDetached(["xdg-open", dir]);
                } else if (a === "delete") {
                    if (root._hasGioTrash) {
                        Quickshell.execDetached(["gio", "trash", root.toastPath]);
                        root.toastVisible = false;
                        Notify.status("Moved capture to Trash");
                    } else if (!root._deleteConfirmArmed) {
                        root._deleteConfirmArmed = true;
                        deleteConfirmResetTimer.restart();
                        toastAutoHide.restart();
                    } else {
                        root._deleteConfirmArmed = false;
                        deleteConfirmResetTimer.stop();
                        Quickshell.execDetached(["rm", "-f", root.toastPath]);
                        root.toastVisible = false;
                        Notify.status("Deleted capture");
                    }
                }
            }
        }
    }

    // =========================================================================
    // UI 3B: PRE-RECORD 3-2-1 COUNTDOWN (rendered as a bar pill in ActivityPillModule)
    // =========================================================================
    Connections {
        target: ShellState
        function onCancelRecordCountdownRequested() {
            if (root.countdownActive) {
                root.cancelRecordCountdown();
                Notify.status("Recording cancelled");
            }
        }
    }

    // =========================================================================
    // UI 3C: COLOR PICKER RESULT TOAST (extracted to CaptureColorToast.qml)
    // =========================================================================
    LazyLoader {
        id: colorToastLoader
        active: root.colorToastVisible

        CaptureColorToast {
            targetScreen: root.targetScreen
            pickedColor: root.pickedColor
            recentColors: root.recentColors
            onCopyRequested: (val, tag) => root.copyColorValue(val, tag)
            onSelectSwatch: (entry) => { root.pickedColor = entry; }
            onPickAgainRequested: {
                root.colorToastVisible = false;
                root.startCapture("color", false);
            }
            onDismissed: root.colorToastVisible = false
            onHoverChanged: (hov) => {
                root.colorToastHovered = hov;
                if (!hov && root.colorToastVisible) colorToastTimer.restart();
            }
        }
    }

    // =========================================================================
    // UI 4: FLOATING PINNED IMAGES (extracted to CapturePinWindow.qml)
    // =========================================================================
    Variants {
        model: root.pinnedImages
        CapturePinWindow {
            onCopyRequested: (p) => root.copyImageToClipboard(p)
            onEditRequested: (p) => root.openEditor(p)
            onCloseRequested: (id) => root.removePin(id)
        }
    }

    // =========================================================================
    // UI 5: BUILT-IN ANNOTATION EDITOR (extracted to CaptureAnnotatorWindow.qml)
    // =========================================================================
    LazyLoader {
        id: editorLoader
        active: root.editorOpen

        CaptureAnnotatorWindow {
            targetScreen: root.targetScreen
            editorPath: root.editorPath
            editorSeq: root.editorSeq
            helperBin: root.helperBin
            onDismissed: root.editorOpen = false
            onCopyRequested: (p) => root.copyImageToClipboard(p)
            onSaved: (p, alsoPin) => {
                root.editorOpen = false;
                if (alsoPin) root.pinImage(p);
                else root.showToast(p, "image", "Annotated & Copied");
            }
        }
    }
}
