import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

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
        || prepProc.running || fullShotProc.running || cropProc.running
        || colorSampleProc.running || gifProc.running || scrollProc.running
        || recordVerifyProc.running || recordLaunchProc.running || recordStopProc.running
        || recordRecoverProc.running || ocrProc.running || clipReadProc.running
        || scrollStartTimer.running || recordStartTimer.running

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

    function openRecordModal() {
        root.overlayOpen = false;
        root.toastVisible = false;
        root.colorToastVisible = false;
        root.targetScreen = resolveFocusedScreen();
        if (!root.recordTargetMonitor && root.targetScreen && root.targetScreen.name) {
            root.recordTargetMonitor = root.targetScreen.name;
        }
        root.recordModalOpen = true;
    }

    function launchRecordingFromModal() {
        root.recordModalOpen = false;
        let geom = "";
        let outputName = "";
        if (root.recordCustomRegion) {
            const r = root.recordCustomRegion;
            geom = r.gx + "," + r.gy + " " + r.w + "x" + r.h;
        } else {
            outputName = root.recordTargetMonitor || (root.targetScreen ? root.targetScreen.name : "");
        }
        const cd = Math.max(0, Math.round(Number(root.recordCountdownSecs) || 0));
        if (cd > 0) {
            startRecordCountdown(geom, outputName, cd);
        } else {
            startRecording(geom, outputName);
        }
    }

    // ---- Public entrypoints ----
    function startCapture(mode, toggleIfOpen) {
        const m = String(mode || "smart").trim().toLowerCase();
        if (m === "fullscreen" || m === "full") {
            if (root.overlayOpen) { root.overlayOpen = false; return; }
            captureFullscreenNow();
            return;
        }
        if (m === "scroll" && root.scrollActive) {
            finishScrollCapture();
            return;
        }
        if (m === "record") {
            if (root.countdownActive) { cancelRecordCountdown(); Notify.status("Recording cancelled"); return; }
            if (root.recordActive) { stopRecording(); return; }
            if (toggleIfOpen && root.recordModalOpen) { root.recordModalOpen = false; return; }
            openRecordModal();
            return;
        }
        if (toggleIfOpen && root.overlayOpen) {
            root.overlayOpen = false;
            return;
        }
        if (root.scrollActive) {
            finishScrollCapture();
            return;
        }
        // Pressing Print Screen while recording should allow taking screenshots without stopping recording.

        const normalized = (m === "colorpicker" || m === "eyedropper" || m === "picker") ? "color" : m;
        root.captureMode = (normalized === "smart" || normalized === "region" || normalized === "window" || normalized === "scroll" || normalized === "recordRegion" || normalized === "color")
            ? normalized : "smart";
        root.recordModalOpen = false;
        root.targetScreen = resolveFocusedScreen();
        root.toastVisible = false;
        root.colorToastVisible = false;
        prepProc.running = true;
    }

    function captureFullscreenNow() {
        const scr = resolveFocusedScreen();
        const mon = scr ? scr.name : "";
        const out = nextShotPath("shot");
        fullShotProc.outPath = out;
        fullShotProc.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && " +
            (mon ? "grim -o \"$2\" \"$1\"" : "grim \"$1\"") +
            " && wl-copy -t image/png < \"$1\" && echo OK",
            "sh", out, mon
        ];
        fullShotProc.running = true;
    }

    // ---- Step 1: Query all monitors + visible windows + grab per-monitor freeze frames in parallel ----
    Process {
        id: prepProc
        command: [root.helperBin, "capture-prep", root.runtimeDir]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(String(text || "{}"));
                    const monMap = (data && typeof data.monitors === "object" && data.monitors) ? data.monitors : ({});
                    const focusedKey = String(data.focused || "");
                    const primary = monMap[focusedKey] || monMap[Object.keys(monMap)[0]] || null;
                    if (!primary) throw new Error("no monitors");
                    root.monitorSnapshots = monMap;
                    root.activeFreezePaths = Array.isArray(data.freezePaths) ? data.freezePaths : [String(primary.freezePath || root.freezePath)];
                    root.monitorName = String(primary.name || "");
                    root.monitorX = Number(primary.x) || 0;
                    root.monitorY = Number(primary.y) || 0;
                    root.monitorW = Number(primary.w) || 1920;
                    root.monitorH = Number(primary.h) || 1080;
                    root.monitorScale = Number(primary.scale) || 1.0;
                    root.freezePath = String(primary.freezePath || (root.runtimeDir + "/qs_capture_freeze.png"));
                    root.visibleWindows = Array.isArray(primary.windows) ? primary.windows : [];
                    root.targetScreen = root.screenByName(root.monitorName);
                    root.activeHoverMonitor = root.monitorName;
                    root._freezeInUse = false;
                    root.freezeSeq++;
                    root.overlayOpen = true;
                } catch (e) {
                    console.warn("CaptureStudio prep parse error:", e);
                    root.cleanupFreezeFiles();
                    Notify.status("Capture failed to initialize");
                }
            }
        }
    }

    // ---- Fullscreen shot process ----
    Process {
        id: fullShotProc
        property string outPath: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (String(text || "").indexOf("OK") !== -1) {
                    root.showToast(fullShotProc.outPath, "image", "Fullscreen · Copied");
                } else {
                    Notify.status("Fullscreen capture failed");
                }
            }
        }
    }

    // ---- Region crop from per-monitor freeze frame (instant, zero flicker) ----
    function commitSelection(rx, ry, rw, rh, monInfo) {
        const info = monInfo || root.monitorInfoFor(root.targetScreen);
        const monName = String(info.name || root.monitorName || "");
        const monX = Number(info.x) || 0;
        const monY = Number(info.y) || 0;
        const monW = Number(info.w) || 1920;
        const monH = Number(info.h) || 1080;
        const srcFreeze = String(info.freezePath || root.freezePath);

        if (monName) root.targetScreen = root.screenByName(monName);

        const rawX = Math.round(rx);
        const rawY = Math.round(ry);
        const rawW = Math.round(rw);
        const rawH = Math.round(rh);
        const x = Math.max(0, Math.min(Math.round(monW) - 8, rawX));
        const y = Math.max(0, Math.min(Math.round(monH) - 8, rawY));
        const w = Math.max(8, Math.min(Math.round(monW) - x, (rawX + rawW) - x));
        const h = Math.max(8, Math.min(Math.round(monH) - y, (rawY + rawH) - y));

        if (root.captureMode === "scroll") {
            root._freezeInUse = false;
            root.overlayOpen = false;
            const gx = Math.round(monX + x);
            const gy = Math.round(monY + y);
            // Only show the floating scroll HUD when it can sit completely outside the captured region;
            // otherwise rely on the top-bar Scroll pill so grim never captures the HUD inside the frames.
            const hudFootprint = 260;
            if (x >= hudFootprint) {
                root.scrollHudRight = false;
                root.scrollHudVisible = true;
            } else if ((x + w) <= (monW - hudFootprint)) {
                root.scrollHudRight = true;
                root.scrollHudVisible = true;
            } else {
                root.scrollHudRight = true;
                root.scrollHudVisible = false;
                Notify.status("Scrolling capture started · Scroll down, then click bar pill or press Print to finish");
            }
            startScrollCapture(gx + "," + gy + " " + w + "x" + h);
            return;
        }

        if (root.captureMode === "recordRegion") {
            root._freezeInUse = false;
            root.overlayOpen = false;
            const gx = Math.round(monX + x);
            const gy = Math.round(monY + y);
            root.recordTargetMonitor = monName;
            root.recordCustomRegion = {
                x: x, y: y, w: w, h: h,
                gx: gx, gy: gy,
                monName: monName,
                monW: monW,
                monH: monH
            };
            root.captureMode = "smart";
            root.recordModalOpen = true;
            return;
        }

        // Snapshot (smart / region / window) -> crop selected monitor's freeze frame
        root._freezeInUse = true;
        root.overlayOpen = false;
        const out = nextShotPath("shot");
        cropProc.outPath = out;
        cropProc.command = [
            root.helperBin, "annotate-image", "crop",
            "--src", srcFreeze,
            "--out", out,
            "--x", String(x),
            "--y", String(y),
            "--w", String(w),
            "--h", String(h),
            "--logical-w", String(monW),
            "--logical-h", String(monH),
            "--copy"
        ];
        cropProc.running = true;
    }

    Process {
        id: cropProc
        property string outPath: ""
        stdout: StdioCollector {
            onStreamFinished: {
                root._freezeInUse = false;
                root.cleanupFreezeFiles();
                try {
                    const info = JSON.parse(String(text || "{}"));
                    root.showToast(info.path || cropProc.outPath, "image",
                        (info.width || 0) + "×" + (info.height || 0) + " · Copied");
                } catch (e) {
                    root.showToast(cropProc.outPath, "image", "Saved & Copied");
                }
            }
        }
        onExited: {
            if (root._freezeInUse) {
                root._freezeInUse = false;
                root.cleanupFreezeFiles();
            }
        }
    }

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
        function toLin(c) {
            const v = c / 255.0;
            return v <= 0.04045 ? (v / 12.92) : Math.pow((v + 0.055) / 1.055, 2.4);
        }
        const r = toLin(r8), g = toLin(g8), b = toLin(b8);
        const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
        const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
        const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
        const L = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s;
        const a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
        const bk = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
        const C = Math.sqrt(a * a + bk * bk);
        let H = Math.atan2(bk, a) * (180.0 / Math.PI);
        if (H < 0) H += 360.0;
        const lPct = (Math.max(0, Math.min(1, L)) * 100).toFixed(1);
        const cStr = C.toFixed(3);
        const hStr = C < 0.0005 ? "0" : H.toFixed(1);
        return "oklch(" + lPct + "% " + cStr + " " + hStr + ")";
    }

    function pickColorAt(mx, my, monInfo) {
        const info = monInfo || root.monitorInfoFor(root.targetScreen);
        const monName = String(info.name || root.monitorName || "");
        const monW = Number(info.w) || 1920;
        const monH = Number(info.h) || 1080;
        const srcFreeze = String(info.freezePath || root.freezePath);
        if (monName) root.targetScreen = root.screenByName(monName);

        root._freezeInUse = true;
        root.overlayOpen = false;
        const nx = Math.max(0, Math.min(0.9999, mx / Math.max(1, monW)));
        const ny = Math.max(0, Math.min(0.9999, my / Math.max(1, monH)));
        colorSampleProc.command = [root.helperBin, "sample-color", srcFreeze, String(nx), String(ny)];
        colorSampleProc.running = true;
    }

    function copyColorValue(val, tag) {
        if (!val) return;
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", String(val)]);
        Notify.status("Copied " + (tag || "color") + ": " + val);
    }

    Process {
        id: colorSampleProc
        stdout: StdioCollector {
            onStreamFinished: {
                root._freezeInUse = false;
                root.cleanupFreezeFiles();
                try {
                    const c = JSON.parse(String(text || "{}"));
                    const r = Math.max(0, Math.min(255, Number(c.r) || 0));
                    const g = Math.max(0, Math.min(255, Number(c.g) || 0));
                    const b = Math.max(0, Math.min(255, Number(c.b) || 0));
                    const h2 = n => n.toString(16).padStart(2, "0").toUpperCase();
                    const hex = "#" + h2(r) + h2(g) + h2(b);
                    const rgb = "rgb(" + r + ", " + g + ", " + b + ")";
                    const oklch = root.rgbToOklch(r, g, b);
                    const entry = { hex: hex, rgb: rgb, oklch: oklch };
                    root.pickedColor = entry;
                    const next = [entry].concat(root.recentColors.filter(x => x && x.hex !== hex)).slice(0, 10);
                    root.recentColors = next;
                    RuntimeState.set("capture_recent_colors", next, false);
                    root.copyColorValue(hex, "HEX");
                    root.colorToastVisible = true;
                    colorToastTimer.restart();
                } catch (e) {
                    Notify.status("Color pick failed");
                }
            }
        }
        onExited: {
            if (root._freezeInUse) {
                root._freezeInUse = false;
                root.cleanupFreezeFiles();
            }
        }
    }

    Timer {
        id: colorToastTimer
        interval: 12000
        repeat: false
        onTriggered: { if (!root.colorToastHovered) root.colorToastVisible = false; }
    }

    // =========================================================================
    // 3-SECOND PRE-RECORD COUNTDOWN & GIF EXPORT
    // =========================================================================
    function startRecordCountdown(geometry, outputName, seconds) {
        const secs = Math.max(1, Math.round(Number(seconds) || 3));
        root.countdownGeometry = geometry || "";
        root.countdownOutput = outputName || "";
        root.countdownRemaining = secs;
        root.countdownActive = true;
        ShellState.recordCountdownRemaining = secs;
        ShellState.recordCountdownActive = true;
        recordCountdownTimer.restart();
    }

    function cancelRecordCountdown() {
        recordCountdownTimer.stop();
        root.countdownActive = false;
        root.countdownRemaining = 0;
        root.countdownGeometry = "";
        root.countdownOutput = "";
        ShellState.recordCountdownActive = false;
        ShellState.recordCountdownRemaining = 0;
    }

    Timer {
        id: recordCountdownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            if (root.countdownRemaining > 1) {
                root.countdownRemaining--;
                ShellState.recordCountdownRemaining = root.countdownRemaining;
            } else {
                const geom = root.countdownGeometry;
                const outMon = root.countdownOutput;
                root.cancelRecordCountdown();
                root.startRecording(geom, outMon);
            }
        }
    }

    function convertVideoToGif(mp4Path, removeSource) {
        if (!mp4Path || root.gifConverting) return;
        const gifPath = String(mp4Path).replace(/\.[^.\/]+$/, "") + ".gif";
        root.gifConverting = true;
        Notify.status("Converting recording to GIF…");
        gifProc.outPath = gifPath;
        gifProc.command = [
            "sh", "-c",
            "if [ ! -s \"$1\" ]; then echo FAIL; exit 0; fi; " +
            "ffmpeg -y -i \"$1\" -vf \"fps=15,scale='min(960,iw)':-1:flags=lanczos,split[s0][s1];[s0]palettegen=max_colors=128[p];[s1][p]paletteuse=dither=bayer\" \"$2\" >/dev/null 2>&1 " +
            "&& [ -s \"$2\" ] && wl-copy -t image/gif < \"$2\" && { [ \"$3\" = \"1\" ] && rm -f \"$1\" || true; } && echo OK || echo FAIL",
            "sh", String(mp4Path), gifPath, removeSource ? "1" : "0"
        ];
        gifProc.running = true;
    }

    Process {
        id: gifProc
        property string outPath: ""
        stdout: StdioCollector {
            onStreamFinished: {
                root.gifConverting = false;
                if (String(text || "").indexOf("OK") !== -1) {
                    root.showToast(gifProc.outPath, "gif", "GIF Exported · Copied");
                } else {
                    Notify.status("GIF conversion failed (ffmpeg error)");
                }
            }
        }
    }

    // =========================================================================
    // SCROLLING SCREENSHOT ENGINE
    // =========================================================================
    function startScrollCapture(geometry) {
        const out = nextShotPath("scroll");
        root.scrollOutPath = out;
        root.scrollFrames = 0;
        root.scrollWidth = 0;
        root.scrollHeight = 0;
        root.scrollWarnMsg = "";
        root.scrollActive = true;

        ShellState.scrollCapturing = true;
        ShellState.scrollFrames = 0;
        ShellState.scrollHeight = 0;
        ShellState.scrollStatus = "Scrolling…";

        // Small delay so overlay finishes unmapping before first frame grab
        scrollStartTimer.geometry = geometry;
        scrollStartTimer.outPath = out;
        scrollStartTimer.restart();
    }

    Timer {
        id: scrollStartTimer
        property string geometry: ""
        property string outPath: ""
        interval: 140
        repeat: false
        onTriggered: {
            if (!root.scrollActive) return;
            scrollProc.command = [
                root.helperBin, "scroll-capture",
                "--geometry", geometry,
                "--out", outPath,
                "--preview", root.scrollPreviewPath,
                "--interval", "0.09"
            ];
            scrollProc.running = true;
        }
    }

    function sendScrollCmd(cmd) {
        if (scrollProc.running) {
            scrollProc.write(cmd + "\n");
        }
    }

    function finishScrollCapture() {
        if (!root.scrollActive) return;
        if (scrollStartTimer.running || !scrollProc.running) {
            scrollStartTimer.stop();
            root.scrollActive = false;
            ShellState.scrollCapturing = false;
            return;
        }
        sendScrollCmd("DONE");
    }

    function cancelScrollCapture() {
        if (!root.scrollActive) return;
        if (scrollStartTimer.running || !scrollProc.running) {
            scrollStartTimer.stop();
            root.scrollActive = false;
            ShellState.scrollCapturing = false;
            Notify.status("Scrolling capture cancelled");
            return;
        }
        sendScrollCmd("CANCEL");
    }

    Process {
        id: scrollProc
        stdinEnabled: true
        stdout: SplitParser {
            onRead: data => {
                const line = String(data || "").trim();
                if (!line) return;
                try {
                    const msg = JSON.parse(line);
                    if (msg.type === "progress") {
                        root.scrollFrames = Number(msg.frames) || root.scrollFrames;
                        root.scrollWidth = Number(msg.width) || root.scrollWidth;
                        root.scrollHeight = Number(msg.height) || root.scrollHeight;
                        root.scrollWarnMsg = "";
                        root.scrollPreviewSeq++;
                        ShellState.scrollFrames = root.scrollFrames;
                        ShellState.scrollHeight = root.scrollHeight;
                        ShellState.scrollStatus = root.scrollFrames + " frames";
                    } else if (msg.type === "status") {
                        root.scrollWarnMsg = String(msg.message || "");
                        ShellState.scrollStatus = root.scrollWarnMsg || "Scroll slower";
                    } else if (msg.type === "done") {
                        root.scrollActive = false;
                        ShellState.scrollCapturing = false;
                        Quickshell.execDetached(["rm", "-f", root.scrollPreviewPath]);
                        root.showToast(msg.path || root.scrollOutPath, "scroll",
                            (msg.width || 0) + "×" + (msg.height || 0) + " (" + (msg.frames || 1) + " frames) · Copied");
                    } else if (msg.type === "cancelled") {
                        root.scrollActive = false;
                        ShellState.scrollCapturing = false;
                        Quickshell.execDetached(["rm", "-f", root.scrollPreviewPath]);
                        Notify.status("Scrolling capture cancelled");
                    } else if (msg.type === "error") {
                        root.scrollActive = false;
                        ShellState.scrollCapturing = false;
                        Quickshell.execDetached(["rm", "-f", root.scrollPreviewPath]);
                        Notify.status("Scroll capture error: " + String(msg.message || ""));
                    }
                } catch (e) {}
            }
        }
        onExited: {
            Quickshell.execDetached(["rm", "-f", root.scrollPreviewPath]);
            if (root.scrollActive) {
                root.scrollActive = false;
                ShellState.scrollCapturing = false;
            }
        }
    }

    // =========================================================================
    // SCREEN RECORDING ENGINE (detached wf-recorder MP4 — survives shell reloads)
    // =========================================================================
    readonly property string recordStatePath: runtimeDir + "/quickshell-recording.json"
    property int recordPid: 0
    property double recordStartMs: 0
    property bool _recordStopping: false

    function startRecording(geometry, outputName) {
        root.recordSeconds = 0;

        const saveDir = Config.expandHome(Config.recordingSaveDir);
        const ext = (root.recordFormat === "mkv") ? "mkv" : "mp4";
        const outPath = nextRecordPath(ext);
        root.recordPath = outPath;

        recordStartTimer.geometry = geometry || "";
        recordStartTimer.outputName = outputName || "";
        recordStartTimer.saveDir = saveDir;
        recordStartTimer.outPath = outPath;
        recordStartTimer.restart();
    }

    function finalizeRecording() {
        const wasActive = root.recordActive;
        const savedPath = root.recordPath;
        const elapsed = root.recordSeconds;
        const fmt = root.recordFormat;
        const fps = root.recordFps;
        root.recordActive = false;
        root._recordStopping = false;
        root.recordPid = 0;
        root.recordStartMs = 0;
        ShellState.recording = false;
        Quickshell.execDetached(["rm", "-f", root.recordStatePath]);
        if (!wasActive || !savedPath) return;

        recordVerifyProc.savedPath = savedPath;
        recordVerifyProc.elapsed = elapsed;
        recordVerifyProc.fmt = fmt;
        recordVerifyProc.fps = fps;
        recordVerifyProc.command = [
            "sh", "-c",
            "if [ -s \"$1\" ]; then " +
            "  if [ \"$2\" != \"gif\" ]; then printf 'file://%s\\n' \"$1\" | wl-copy -t text/uri-list; fi; " +
            "  echo OK; " +
            "else rm -f \"$1\"; echo EMPTY; fi",
            "sh", savedPath, fmt
        ];
        recordVerifyProc.running = true;
    }

    Process {
        id: recordVerifyProc
        property string savedPath: ""
        property int elapsed: 0
        property string fmt: "mp4"
        property int fps: 60
        stdout: StdioCollector {
            onStreamFinished: {
                if (String(text || "").indexOf("OK") === -1) {
                    Notify.status("Recording failed (no video saved)");
                    return;
                }
                if (recordVerifyProc.fmt === "gif") {
                    root.convertVideoToGif(recordVerifyProc.savedPath, true);
                    return;
                }
                root.showToast(recordVerifyProc.savedPath, "video", "");
            }
        }
    }

    Timer {
        id: recordStartTimer
        property string geometry: ""
        property string outputName: ""
        property string saveDir: ""
        property string outPath: ""
        interval: 150
        repeat: false
        onTriggered: {
            const startMs = Date.now();
            root.recordStartMs = startMs;
            root._recordStopping = false;

            const fpsFlag = root.recordFps > 0 ? (" -r " + String(root.recordFps)) : "";
            const dmgFlag = root.recordConstantFps ? " -D" : "";
            const targetFlag = geometry.length > 0 ? " -g \"$2\"" : (outputName.length > 0 ? " -o \"$6\"" : "");
            let qualityFlags = "";
            if (root.recordFormat !== "gif") {
                if (root.recordQuality === "lossless") qualityFlags = " -c libx264 -p crf=0 -p preset=ultrafast";
                else if (root.recordQuality === "high") qualityFlags = " -c libx264 -p crf=18 -p preset=veryfast";
                else qualityFlags = " -c libx264 -p crf=24 -p preset=veryfast";
            }

            let recCmd = "setsid wf-recorder" + fpsFlag + dmgFlag + qualityFlags + targetFlag + " -f \"$3\" </dev/null >/dev/null 2>&1 &";
            if (root.recordFormat !== "gif" && root.audioMode === "system") {
                recCmd = "MON=$(pactl get-default-sink 2>/dev/null).monitor; setsid wf-recorder" + fpsFlag + dmgFlag + qualityFlags + targetFlag + " --audio=\"$MON\" -f \"$3\" </dev/null >/dev/null 2>&1 &";
            } else if (root.recordFormat !== "gif" && root.audioMode === "mic") {
                recCmd = "setsid wf-recorder" + fpsFlag + dmgFlag + qualityFlags + targetFlag + " --audio -f \"$3\" </dev/null >/dev/null 2>&1 &";
            } else if (root.recordFormat !== "gif" && root.audioMode === "custom" && root.customAudioSource.length > 0) {
                recCmd = "setsid wf-recorder" + fpsFlag + dmgFlag + qualityFlags + targetFlag + " --audio=\"$7\" -f \"$3\" </dev/null >/dev/null 2>&1 &";
            }
            const script =
                "mkdir -p \"$1\"; " + recCmd + " " +
                "echo \"$!\"";

            recordLaunchProc.command = [
                "sh", "-c", script, "sh",
                saveDir, geometry, outPath, String(startMs), root.recordStatePath, outputName, root.customAudioSource
            ];
            root.recordActive = true;
            ShellState.recording = true;
            ShellState.recordingSeconds = 0;
            ShellState.recordingPath = root.recordPath;
            recordLaunchProc.running = true;
        }
    }

    AtomicFileWriter {
        id: recordStateWriter
        helperBin: Config.helperBin
        targetPath: root.recordStatePath
        label: "CaptureStudio (record-state)"
    }

    function stopRecording() {
        if (!root.recordActive || root._recordStopping) return;
        root._recordStopping = true;
        if (root.recordPid > 0) {
            recordStopProc.command = [
                "sh", "-c",
                "PID=\"$1\"; kill -INT \"$PID\" 2>/dev/null || true; " +
                "for i in 1 2 3 4 5 6 7 8 9 10; do kill -0 \"$PID\" 2>/dev/null || break; sleep 0.15; done",
                "sh", String(root.recordPid)
            ];
            recordStopProc.running = true;
        } else {
            root.finalizeRecording();
        }
    }

    Process {
        id: recordLaunchProc
        stdout: StdioCollector {
            onStreamFinished: {
                const pid = parseInt(String(text || "").trim());
                if (!isNaN(pid) && pid > 0) {
                    root.recordPid = pid;
                    recordStateWriter.write(JSON.stringify({
                        pid: pid,
                        path: root.recordPath,
                        startMs: root.recordStartMs
                    }));
                }
            }
        }
    }

    Process {
        id: recordStopProc
        onExited: root.finalizeRecording()
    }

    // Re-attach to any running detached wf-recorder session after a Quickshell reload/restart.
    Process {
        id: recordRecoverProc
        command: [
            "sh", "-c",
            "if [ -f \"$1\" ]; then " +
            "  raw=$(cat \"$1\" 2>/dev/null); " +
            "  pid=$(printf '%s' \"$raw\" | sed -n 's/.*\"pid\"[[:space:]]*:[[:space:]]*\\([0-9][0-9]*\\).*/\\1/p'); " +
            "  if [ -n \"$pid\" ] && kill -0 \"$pid\" 2>/dev/null; then printf '%s\\n' \"$raw\"; " +
            "  else rm -f \"$1\"; echo '{}'; fi; " +
            "else echo '{}'; fi",
            "sh", root.recordStatePath
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(String(text || "{}"));
                    const pid = Number(d.pid) || 0;
                    const path = String(d.path || "");
                    const startMs = Number(d.startMs) || 0;
                    if (pid > 0 && path.length > 0 && startMs > 0) {
                        root.recordPid = pid;
                        root.recordPath = path;
                        root.recordStartMs = startMs;
                        const secs = Math.max(0, Math.floor((Date.now() - startMs) / 1000));
                        root.recordSeconds = secs;
                        root.recordActive = true;
                        ShellState.recording = true;
                        ShellState.recordingPath = path;
                        ShellState.recordingSeconds = secs;
                    }
                } catch (e) {}
            }
        }
    }

    // Detect if the detached wf-recorder process exits externally.
    Process {
        id: recordAliveProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.recordActive && !root._recordStopping && String(text || "").trim() === "dead") {
                    root.finalizeRecording();
                }
            }
        }
    }

    Timer {
        id: recordClock
        interval: 1000
        repeat: true
        running: root.recordActive
        onTriggered: {
            if (root.recordStartMs > 0) {
                root.recordSeconds = Math.max(0, Math.floor((Date.now() - root.recordStartMs) / 1000));
            } else {
                root.recordSeconds++;
            }
            ShellState.recordingSeconds = root.recordSeconds;
            if (root.recordPid > 0 && !root._recordStopping && !recordAliveProc.running && (root.recordSeconds % 2 === 0)) {
                recordAliveProc.command = [
                    "sh", "-c",
                    "kill -0 \"$1\" 2>/dev/null && echo alive || echo dead",
                    "sh", String(root.recordPid)
                ];
                recordAliveProc.running = true;
            }
        }
    }

    Component.onCompleted: {
        recordRecoverProc.running = true;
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

    function runOcr(path) {
        if (!path) return;
        Notify.status("Running OCR…");
        ocrProc.command = [
            "sh", "-c",
            "if command -v dsearch >/dev/null 2>&1; then " +
            "  dsearch ocr file \"$1\"; " +
            "elif command -v tesseract >/dev/null 2>&1; then " +
            "  TXT=$(tesseract \"$1\" stdout 2>/dev/null); printf '%s' \"$TXT\" | wl-copy; echo \"$TXT\"; " +
            "else echo '__NO_OCR__'; fi",
            "sh", path
        ];
        ocrProc.running = true;
    }

    Process {
        id: ocrProc
        stdout: StdioCollector {
            onStreamFinished: {
                const out = String(text || "").trim();
                if (out === "__NO_OCR__") {
                    Notify.status("No OCR backend found (dsearch/tesseract)");
                } else if (out.length > 0) {
                    // Ensure text is on clipboard if printed
                    Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", out]);
                    const snippet = out.replace(/\s+/g, " ").slice(0, 64);
                    Notify.status("OCR copied: " + snippet);
                } else {
                    Notify.status("OCR finished");
                }
            }
        }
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

    function openClipboardEditor() {
        const tmp = root.runtimeDir + "/qs_clip_edit_" + timestampStr() + ".png";
        clipReadProc.outPath = tmp;
        clipReadProc.command = [
            "sh", "-c",
            "wl-paste -t image/png > \"$1\" 2>/dev/null && [ -s \"$1\" ] && echo OK || (rm -f \"$1\"; echo EMPTY)",
            "sh", tmp
        ];
        clipReadProc.running = true;
    }

    Process {
        id: clipReadProc
        property string outPath: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (String(text || "").indexOf("OK") !== -1) {
                    root.openEditor(clipReadProc.outPath);
                } else {
                    Notify.status("Clipboard does not contain a PNG image");
                }
            }
        }
    }

    // ---- IPC Entry Helpers (dispatched from shell.qml lazy loader) ----
    function handleStop() {
        if (root.countdownActive) root.cancelRecordCountdown();
        else if (root.recordActive) root.stopRecording();
        else if (root.scrollActive) root.finishScrollCapture();
        else root.overlayOpen = false;
    }

    function handleCancel() {
        if (root.countdownActive) root.cancelRecordCountdown();
        if (root.scrollActive) root.cancelScrollCapture();
        else if (root.recordActive) root.stopRecording();
        root.overlayOpen = false;
        root.recordModalOpen = false;
        root.editorOpen = false;
        root.colorToastVisible = false;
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
