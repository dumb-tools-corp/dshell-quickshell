import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Screenshot, scroll-capture, GIF, OCR and clipboard process plumbing
// extracted from CaptureStudio.qml.
Scope {
    id: pipeline
    required property var studio

    readonly property bool busy: prepProc.running || fullShotProc.running || cropProc.running
        || colorSampleProc.running || gifProc.running || scrollProc.running
        || ocrProc.running || clipReadProc.running || scrollStartTimer.running

    function cancelPending() {
        if (prepProc.running) prepProc.running = false;
        scrollStartTimer.stop();
    }

    function startPrep() {
        if (prepProc.running || !studio.runtimeDir) return;
        prepProc.running = true;
    }

    function captureFullscreenNow() {
        if (fullShotProc.running) return;
        const scr = studio.resolveFocusedScreen();
        const mon = scr ? scr.name : "";
        const out = studio.nextShotPath("shot");
        fullShotProc.outPath = out;
        fullShotProc.command = [
            "sh", "-c",
            "mkdir -p -- \"$(dirname -- \"$1\")\" && " +
            (mon ? "grim -o \"$2\" -- \"$1\"" : "grim -- \"$1\"") +
            " && wl-copy -t image/png < \"$1\" && echo OK",
            "sh", out, mon
        ];
        fullShotProc.running = true;
    }

    function startCrop(outPath, srcFreeze, x, y, w, h, monW, monH) {
        if (cropProc.running) return;
        cropProc.outPath = outPath;
        cropProc.command = [
            studio.helperBin, "annotate-image", "crop",
            "--src", srcFreeze,
            "--out", outPath,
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

    function startColorSample(srcFreeze, nx, ny) {
        if (colorSampleProc.running) return;
        colorSampleProc.command = [studio.helperBin, "sample-color", srcFreeze, String(nx), String(ny)];
        colorSampleProc.running = true;
    }

    function convertVideoToGif(mp4Path, removeSource) {
        if (!mp4Path || studio.gifConverting || gifProc.running) return;
        const src = String(mp4Path);
        const gifPath = src.replace(/\.[^.\/]+$/, "") + ".gif";
        if (gifPath === src) {
            Notify.status("File is already a GIF");
            return;
        }
        studio.gifConverting = true;
        Notify.status("Converting recording to GIF…");
        gifProc.outPath = gifPath;
        gifProc.command = [
            "sh", "-c",
            "if [ ! -s \"$1\" ]; then echo FAIL; exit 0; fi; " +
            "ffmpeg -y -i \"$1\" -vf \"fps=15,scale='min(960,iw)':-1:flags=lanczos,split[s0][s1];[s0]palettegen=max_colors=128[p];[s1][p]paletteuse=dither=bayer\" \"$2\" >/dev/null 2>&1 " +
            "&& [ -s \"$2\" ] && wl-copy -t image/gif < \"$2\" && { [ \"$3\" = \"1\" ] && rm -f -- \"$1\" || true; } && echo OK || echo FAIL",
            "sh", src, gifPath, removeSource ? "1" : "0"
        ];
        gifProc.running = true;
    }

    function startScroll(geometry) {
        if (scrollProc.running) return;
        const out = studio.nextShotPath("scroll");
        studio.scrollOutPath = out;
        studio.scrollPreviewSeq = 0;
        studio.scrollFrames = 0;
        studio.scrollWidth = 0;
        studio.scrollHeight = 0;
        studio.scrollWarnMsg = "";
        studio.scrollActive = true;

        ShellState.scrollCapturing = true;
        ShellState.scrollFrames = 0;
        ShellState.scrollHeight = 0;
        ShellState.scrollStatus = "Scrolling…";

        // Small delay so overlay finishes unmapping before first frame grab
        scrollStartTimer.geometry = geometry;
        scrollStartTimer.outPath = out;
        scrollStartTimer.restart();
    }

    function sendScroll(cmd) {
        if (scrollProc.running) {
            scrollProc.write(cmd + "\n");
        }
    }

    function finishScroll() {
        if (!studio.scrollActive) return;
        if (scrollStartTimer.running || !scrollProc.running) {
            scrollStartTimer.stop();
            studio.scrollActive = false;
            ShellState.scrollCapturing = false;
            return;
        }
        sendScroll("DONE");
    }

    function cancelScroll() {
        if (!studio.scrollActive) return;
        if (scrollStartTimer.running || !scrollProc.running) {
            scrollStartTimer.stop();
            studio.scrollActive = false;
            ShellState.scrollCapturing = false;
            Notify.status("Scrolling capture cancelled");
            return;
        }
        sendScroll("CANCEL");
    }

    function runOcr(path) {
        if (!path || ocrProc.running) return;
        Notify.status("Running OCR…");
        ocrProc.command = [
            "sh", "-c",
            "if command -v dsearch >/dev/null 2>&1; then " +
            "  dsearch ocr file \"$1\"; " +
            "elif command -v tesseract >/dev/null 2>&1; then " +
            "  tesseract \"$1\" stdout 2>/dev/null; " +
            "else echo '__NO_OCR__'; fi",
            "sh", path
        ];
        ocrProc.running = true;
    }

    function openClipboardEditor() {
        if (clipReadProc.running || !studio.runtimeDir) return;
        const tmp = studio.runtimeDir + "/qs_clip_edit_" + studio.timestampStr() + ".png";
        clipReadProc.outPath = tmp;
        clipReadProc.command = [
            "sh", "-c",
            "mkdir -m 700 -p -- \"$2\" && wl-paste -t image/png > \"$1\" 2>/dev/null && [ -s \"$1\" ] && echo OK || (rm -f -- \"$1\"; echo EMPTY)",
            "sh", tmp, studio.runtimeDir
        ];
        clipReadProc.running = true;
    }

    // ---- Step 1: Query all monitors + visible windows + grab per-monitor freeze frames in parallel ----
    Process {
        id: prepProc
        command: [studio.helperBin, "capture-prep", studio.runtimeDir]
        stdout: StdioCollector {
            onStreamFinished: {
                if (ShellState.screenLocked) {
                    studio.cleanupFreezeFiles();
                    return;
                }
                try {
                    const data = JSON.parse(String(text || "{}"));
                    const monMap = (data && typeof data.monitors === "object" && data.monitors) ? data.monitors : ({});
                    const focusedKey = String(data.focused || "");
                    const primary = monMap[focusedKey] || monMap[Object.keys(monMap)[0]] || null;
                    if (!primary) throw new Error("no monitors");
                    studio.monitorSnapshots = monMap;
                    studio.activeFreezePaths = Array.isArray(data.freezePaths) ? data.freezePaths : [String(primary.freezePath || studio.freezePath)];
                    studio.monitorName = String(primary.name || "");
                    studio.monitorX = Number(primary.x) || 0;
                    studio.monitorY = Number(primary.y) || 0;
                    studio.monitorW = Number(primary.w) || 1920;
                    studio.monitorH = Number(primary.h) || 1080;
                    studio.monitorScale = Number(primary.scale) || 1.0;
                    studio.freezePath = String(primary.freezePath || (studio.runtimeDir + "/qs_capture_freeze.png"));
                    studio.visibleWindows = Array.isArray(primary.windows) ? primary.windows : [];
                    studio.targetScreen = studio.screenByName(studio.monitorName);
                    studio.activeHoverMonitor = studio.monitorName;
                    studio._freezeInUse = false;
                    studio.freezeSeq++;
                    studio.overlayOpen = true;
                } catch (e) {
                    console.warn("CaptureStudio prep parse error:", e);
                    studio.cleanupFreezeFiles();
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
                    studio.showToast(fullShotProc.outPath, "image", "Fullscreen · Copied");
                } else {
                    Notify.status("Fullscreen capture failed");
                }
            }
        }
    }

    Process {
        id: cropProc
        property string outPath: ""
        property bool _handled: false
        stdout: StdioCollector {
            onStreamFinished: {
                cropProc._handled = true;
                studio._freezeInUse = false;
                studio.cleanupFreezeFiles();
                const raw = String(text || "").trim();
                try {
                    const info = JSON.parse(raw);
                    if (info && info.ok !== false && (info.path || Number(info.width) > 0)) {
                        studio.showToast(info.path || cropProc.outPath, "image",
                            (info.width || 0) + "×" + (info.height || 0) + " · Copied");
                    } else {
                        Notify.status("Capture crop failed");
                    }
                } catch (e) {
                    Notify.status("Capture crop failed");
                }
            }
        }
        onStarted: cropProc._handled = false
        onExited: (code) => {
            if (studio._freezeInUse) {
                studio._freezeInUse = false;
                studio.cleanupFreezeFiles();
            }
            if (code !== 0 && !cropProc._handled) {
                Notify.status("Capture crop failed");
            }
        }
    }

    Process {
        id: colorSampleProc
        stdout: StdioCollector {
            onStreamFinished: {
                studio._freezeInUse = false;
                studio.cleanupFreezeFiles();
                try {
                    const c = JSON.parse(String(text || "{}"));
                    const r = Math.max(0, Math.min(255, Number(c.r) || 0));
                    const g = Math.max(0, Math.min(255, Number(c.g) || 0));
                    const b = Math.max(0, Math.min(255, Number(c.b) || 0));
                    const h2 = n => n.toString(16).padStart(2, "0").toUpperCase();
                    const hex = "#" + h2(r) + h2(g) + h2(b);
                    const rgb = "rgb(" + r + ", " + g + ", " + b + ")";
                    const oklch = studio.rgbToOklch(r, g, b);
                    const entry = { hex: hex, rgb: rgb, oklch: oklch };
                    studio.pickedColor = entry;
                    const next = [entry].concat(studio.recentColors.filter(x => x && x.hex !== hex)).slice(0, 10);
                    studio.recentColors = next;
                    RuntimeState.set("capture_recent_colors", next, false);
                    studio.copyColorValue(hex, "HEX");
                    studio.colorToastVisible = true;
                    studio.restartColorToastTimer();
                } catch (e) {
                    Notify.status("Color pick failed");
                }
            }
        }
        onExited: {
            if (studio._freezeInUse) {
                studio._freezeInUse = false;
                studio.cleanupFreezeFiles();
            }
        }
    }

    Process {
        id: gifProc
        property string outPath: ""
        stdout: StdioCollector {
            onStreamFinished: {
                studio.gifConverting = false;
                if (String(text || "").indexOf("OK") !== -1) {
                    studio.showToast(gifProc.outPath, "gif", "GIF Exported · Copied");
                } else {
                    Notify.status("GIF conversion failed (ffmpeg error)");
                }
            }
        }
    }

    Timer {
        id: scrollStartTimer
        property string geometry: ""
        property string outPath: ""
        interval: 140
        repeat: false
        onTriggered: {
            if (!studio.scrollActive) return;
            scrollProc.command = [
                studio.helperBin, "scroll-capture",
                "--geometry", geometry,
                "--out", outPath,
                "--preview", studio.scrollPreviewPath,
                "--interval", "0.09"
            ];
            scrollProc.running = true;
        }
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
                        studio.scrollFrames = Number(msg.frames) || studio.scrollFrames;
                        studio.scrollWidth = Number(msg.width) || studio.scrollWidth;
                        studio.scrollHeight = Number(msg.height) || studio.scrollHeight;
                        studio.scrollWarnMsg = "";
                        studio.scrollPreviewSeq++;
                        ShellState.scrollFrames = studio.scrollFrames;
                        ShellState.scrollHeight = studio.scrollHeight;
                        ShellState.scrollStatus = studio.scrollFrames + " frames";
                    } else if (msg.type === "status") {
                        studio.scrollWarnMsg = String(msg.message || "");
                        ShellState.scrollStatus = studio.scrollWarnMsg || "Scroll slower";
                    } else if (msg.type === "done") {
                        studio.scrollActive = false;
                        studio.scrollPreviewSeq = 0;
                        ShellState.scrollCapturing = false;
                        Quickshell.execDetached(["rm", "-f", "--", studio.scrollPreviewPath]);
                        studio.showToast(msg.path || studio.scrollOutPath, "scroll",
                            (msg.width || 0) + "×" + (msg.height || 0) + " (" + (msg.frames || 1) + " frames) · Copied");
                    } else if (msg.type === "cancelled") {
                        studio.scrollActive = false;
                        studio.scrollPreviewSeq = 0;
                        ShellState.scrollCapturing = false;
                        Quickshell.execDetached(["rm", "-f", "--", studio.scrollPreviewPath]);
                        Notify.status("Scrolling capture cancelled");
                    } else if (msg.type === "error") {
                        studio.scrollActive = false;
                        studio.scrollPreviewSeq = 0;
                        ShellState.scrollCapturing = false;
                        Quickshell.execDetached(["rm", "-f", "--", studio.scrollPreviewPath]);
                        Notify.status("Scroll capture error: " + String(msg.message || ""));
                    }
                } catch (e) {}
            }
        }
        onExited: {
            studio.scrollPreviewSeq = 0;
            Quickshell.execDetached(["rm", "-f", "--", studio.scrollPreviewPath]);
            if (studio.scrollActive) {
                studio.scrollActive = false;
                ShellState.scrollCapturing = false;
            }
        }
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

    Process {
        id: clipReadProc
        property string outPath: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (String(text || "").indexOf("OK") !== -1) {
                    studio.openEditor(clipReadProc.outPath, true);
                } else {
                    Notify.status("Clipboard does not contain a PNG image");
                }
            }
        }
    }
}
