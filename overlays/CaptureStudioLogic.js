.pragma library

// Root-level orchestration helpers extracted from CaptureStudio.qml.
// Every function takes the CaptureStudio root object as its first parameter.

function openRecordModal(root) {
    root.overlayOpen = false;
    root.toastVisible = false;
    root.colorToastVisible = false;
    root.recordRegionImmediate = false;
    root.targetScreen = root.resolveFocusedScreen();
    if (!root.recordTargetMonitor && root.targetScreen && root.targetScreen.name) {
        root.recordTargetMonitor = root.targetScreen.name;
    }
    root.recordModalOpen = true;
}

function quickStartRecording(root, monInfo, customRect) {
    root._freezeInUse = false;
    root.overlayOpen = false;
    root.recordModalOpen = false;
    root.toastVisible = false;
    root.colorToastVisible = false;
    root.recordRegionImmediate = false;

    const info = monInfo || root.monitorInfoFor(root.targetScreen);
    const monName = String((info && info.name) || root.recordTargetMonitor || (root.targetScreen ? root.targetScreen.name : "") || "");
    if (monName) {
        root.targetScreen = root.screenByName(monName);
        root.recordTargetMonitor = monName;
    }

    let geom = "";
    let outputName = "";
    if (customRect && customRect.w >= 8 && customRect.h >= 8) {
        geom = Math.round(customRect.gx) + "," + Math.round(customRect.gy) + " " + Math.round(customRect.w) + "x" + Math.round(customRect.h);
    } else {
        outputName = monName;
    }

    const cd = Math.max(0, Math.round(Number(root.recordCountdownSecs) || 0));
    if (cd > 0) {
        root.startRecordCountdown(geom, outputName, cd);
    } else {
        root.startRecording(geom, outputName);
    }
}

function launchRecordingFromModal(root) {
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
        root.startRecordCountdown(geom, outputName, cd);
    } else {
        root.startRecording(geom, outputName);
    }
}

function startCapture(root, mode, toggleIfOpen) {
    const m = String(mode || "smart").trim().toLowerCase();
    if (m === "fullscreen" || m === "full") {
        if (root.overlayOpen) { root.overlayOpen = false; return; }
        root.captureFullscreenNow();
        return;
    }
    if (m === "scroll" && root.scrollActive) {
        root.finishScrollCapture();
        return;
    }
    if (m === "record") {
        if (root.countdownActive) { root.cancelRecordCountdown(); root.notifyStatus("Recording cancelled"); return; }
        if (root.recordActive) { root.stopRecording(); return; }
        if (toggleIfOpen && root.recordModalOpen) { root.recordModalOpen = false; return; }
        root.openRecordModal();
        return;
    }
    if (toggleIfOpen && root.overlayOpen) {
        root.overlayOpen = false;
        return;
    }
    if (root.scrollActive) {
        root.finishScrollCapture();
        return;
    }
    // Pressing Print Screen while recording should allow taking screenshots without stopping recording.

    const normalized = (m === "colorpicker" || m === "eyedropper" || m === "picker") ? "color" : m;
    root.captureMode = (normalized === "smart" || normalized === "region" || normalized === "window" || normalized === "scroll" || normalized === "recordRegion" || normalized === "color")
        ? normalized : "smart";
    root.recordModalOpen = false;
    root.targetScreen = root.resolveFocusedScreen();
    root.toastVisible = false;
    root.colorToastVisible = false;
    root.startPrep();
}

function commitSelection(root, rx, ry, rw, rh, monInfo) {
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
            root.notifyStatus("Scrolling capture started · Scroll down, then click bar pill or press Print to finish");
        }
        root.startScrollCapture(gx + "," + gy + " " + w + "x" + h);
        return;
    }

    if (root.captureMode === "recordRegion") {
        root._freezeInUse = false;
        root.overlayOpen = false;
        const gx = Math.round(monX + x);
        const gy = Math.round(monY + y);
        root.recordTargetMonitor = monName;
        const rect = {
            x: x, y: y, w: w, h: h,
            gx: gx, gy: gy,
            monName: monName,
            monW: monW,
            monH: monH
        };
        root.recordCustomRegion = rect;
        root.captureMode = "smart";
        if (root.recordRegionImmediate) {
            root.recordRegionImmediate = false;
            quickStartRecording(root, info, rect);
        } else {
            root.recordModalOpen = true;
        }
        return;
    }

    // Snapshot (smart / region / window) -> crop selected monitor's freeze frame
    root._freezeInUse = true;
    root.overlayOpen = false;
    const out = root.nextShotPath("shot");
    root.startCrop(out, srcFreeze, x, y, w, h, monW, monH);
}

function pickColorAt(root, mx, my, monInfo) {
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
    root.startColorSample(srcFreeze, nx, ny);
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

function handleStop(root) {
    if (root.countdownActive) root.cancelRecordCountdown();
    else if (root.recordActive) root.stopRecording();
    else if (root.scrollActive) root.finishScrollCapture();
    else root.overlayOpen = false;
}

function handleCancel(root) {
    if (typeof root.cancelPendingWork === "function") root.cancelPendingWork();
    if (root.countdownActive) root.cancelRecordCountdown();
    if (root.scrollActive) root.cancelScrollCapture();
    if (root.recordActive) root.stopRecording();
    root.overlayOpen = false;
    root.recordModalOpen = false;
    root.editorOpen = false;
    root.colorToastVisible = false;
}
