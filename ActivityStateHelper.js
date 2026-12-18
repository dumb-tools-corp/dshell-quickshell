.pragma library

// Prioritized active desktop states shared by ActivityPillModule (bar icon)
// and ActivityMenuPopup (tray-style expandable menu).
function firstAlertSummary(issues, count) {
    if (Array.isArray(issues)) {
        for (let i = 0; i < issues.length; i++) {
            const it = issues[i];
            if (it && (it.severity === "error" || it.severity === "warning")) {
                const msg = String(it.message || "Issue detected");
                return count > 1 ? (msg + " (+" + (count - 1) + ")") : msg;
            }
        }
    }
    return count === 1 ? "1 alert" : (count + " alerts");
}

function collect(ctx) {
    const items = [];
    if (!ctx) return items;

    if (ctx.recordCountdownActive && !ctx.recording) {
        items.push({
            id: "countdown",
            barGlyph: "󰑋",
            m3Icon: "videocam",
            tone: "warning",
            pulse: true,
            title: "Starting Recording",
            detail: "in " + ctx.recordCountdownRemaining + "s",
            tooltip: "Recording in " + ctx.recordCountdownRemaining + "s",
            quickAction: "cancel_countdown",
            actions: [
                { id: "cancel_countdown", icon: "close", label: "Cancel countdown", tone: "error" }
            ]
        });
    }

    if (ctx.recording) {
        const paused = !!ctx.recordingPaused;
        const marks = Number(ctx.recordingMarks) || 0;
        const markSuffix = marks > 0 ? (" · " + marks + (marks === 1 ? " mark" : " marks")) : "";
        items.push({
            id: "recording",
            barGlyph: paused ? "󰏤" : "󰑋",
            m3Icon: paused ? "pause_circle" : "videocam",
            tone: paused ? "warning" : "error",
            pulse: !paused,
            title: paused ? "Recording Paused" : "Screen Recording",
            detail: ctx.recordingTime + markSuffix,
            tooltip: (paused ? "Recording paused · " : "Recording · ") + ctx.recordingTime + markSuffix,
            quickAction: "stop_recording",
            actions: [
                paused
                    ? { id: "resume_recording", icon: "play_arrow", label: "Resume recording", tone: "primary" }
                    : { id: "pause_recording", icon: "pause", label: "Pause recording", tone: "default" },
                { id: "add_record_mark", icon: "bookmark_add", label: "Add mark at " + ctx.recordingTime, tone: "default" },
                { id: "stop_recording", icon: "cancel", label: "Stop recording", tone: "error" }
            ]
        });
    }

    if (ctx.scrollCapturing) {
        items.push({
            id: "scroll",
            barGlyph: "󰹑",
            m3Icon: "screenshot_monitor",
            tone: "primary",
            pulse: false,
            title: "Scroll Capture",
            detail: ctx.scrollFrames + " frames",
            tooltip: "Scroll capture · " + ctx.scrollFrames + " frames",
            quickAction: "finish_scroll",
            actions: [
                { id: "finish_scroll", icon: "check", label: "Finish & stitch", tone: "primary" },
                { id: "cancel_scroll", icon: "close", label: "Cancel capture", tone: "error" }
            ]
        });
    }

    if (ctx.cameraInUse) {
        const apps = Array.isArray(ctx.cameraApps) ? ctx.cameraApps : [];
        items.push({
            id: "camera",
            barGlyph: "󰄀",
            m3Icon: "photo_camera",
            tone: "error",
            pulse: false,
            title: "Camera Active",
            detail: apps.length > 0 ? apps.join(", ") : "In use",
            tooltip: apps.length > 0 ? ("Camera: " + apps.join(", ")) : "Camera in use",
            quickAction: "open_status",
            actions: [
                { id: "open_status", icon: "info", label: "Inspect in System Status", tone: "default" }
            ]
        });
    }

    if (ctx.screenShareActive) {
        const apps = Array.isArray(ctx.screenShareApps) ? ctx.screenShareApps : [];
        items.push({
            id: "screenshare",
            barGlyph: "󱒃",
            m3Icon: "desktop_windows",
            tone: "warning",
            pulse: true,
            title: "Screen Sharing",
            detail: apps.length > 0 ? apps.join(", ") : "Active",
            tooltip: apps.length > 0 ? ("Screen share: " + apps.join(", ")) : "Screen sharing active",
            quickAction: "open_status",
            actions: [
                { id: "open_status", icon: "info", label: "Inspect in System Status", tone: "default" }
            ]
        });
    }

    if (ctx.micInUse) {
        const apps = Array.isArray(ctx.micApps) ? ctx.micApps : [];
        items.push({
            id: "mic",
            barGlyph: ctx.micMuted ? "󰍭" : "󰍬",
            m3Icon: ctx.micMuted ? "mic_off" : "mic",
            tone: ctx.micMuted ? "error" : "warning",
            pulse: false,
            title: ctx.micMuted ? "Microphone Muted" : "Microphone Active",
            detail: apps.length > 0 ? apps.join(", ") : (ctx.micMuted ? "Muted" : "Listening"),
            tooltip: (apps.length > 0 ? ("Microphone: " + apps.join(", ")) : "Microphone in use") + (ctx.micMuted ? " (Muted)" : ""),
            quickAction: "toggle_mic",
            actions: [
                { id: "toggle_mic", icon: ctx.micMuted ? "mic" : "mic_off", label: ctx.micMuted ? "Unmute microphone" : "Mute microphone", tone: ctx.micMuted ? "primary" : "warning" },
                { id: "open_audio", icon: "volume_up", label: "Open Audio Mixer", tone: "default" }
            ]
        });
    }

    if (ctx.updatesInstalling) {
        items.push({
            id: "updates",
            barGlyph: "󰚰",
            m3Icon: "update",
            tone: "primary",
            pulse: true,
            title: "Installing Updates",
            detail: ctx.updatesStage || "In progress…",
            tooltip: ctx.updatesStage || "Installing system updates…",
            quickAction: "open_status",
            actions: [
                { id: "open_status", icon: "info", label: "View update progress", tone: "primary" }
            ]
        });
    }

    if (ctx.hasAlert) {
        const tone = ctx.alertSeverity === "error" ? "error" : "warning";
        const summary = firstAlertSummary(ctx.alertIssues, ctx.alertCount);
        items.push({
            id: "health",
            barGlyph: "󰀦",
            m3Icon: "warning",
            tone: tone,
            pulse: false,
            title: "Shell Health",
            detail: summary,
            tooltip: "Health: " + summary,
            quickAction: "open_status",
            actions: [
                { id: "open_status", icon: "settings", label: "Inspect in System Status", tone: tone }
            ]
        });
    }

    if (ctx.activeMode && ctx.activeMode.length > 0) {
        const modeActions = [
            { id: "exit_mode", icon: "close", label: "Exit " + (ctx.modeLabel || "Mode"), tone: "error" }
        ];
        const allModes = [
            { id: "focus",        label: "Switch to Focus",        icon: "track_changes" },
            { id: "presentation", label: "Switch to Presentation", icon: "smart_display" },
            { id: "night",        label: "Switch to Night",        icon: "bedtime" }
        ];
        for (let i = 0; i < allModes.length; i++) {
            if (allModes[i].id !== ctx.activeMode) {
                modeActions.push({ id: "mode:" + allModes[i].id, icon: allModes[i].icon, label: allModes[i].label, tone: "default" });
            }
        }
        items.push({
            id: "mode",
            barGlyph: ctx.modeGlyph || "󰔟",
            m3Icon: ctx.activeMode === "night" ? "bedtime" : (ctx.activeMode === "presentation" ? "smart_display" : "track_changes"),
            tone: "primary",
            pulse: false,
            title: ctx.modeLabel || "Focus Mode",
            detail: "Active mode",
            tooltip: (ctx.modeLabel || "Focus") + " active",
            quickAction: "exit_mode",
            actions: modeActions
        });
    }

    if (ctx.timerRunning) {
        const isFocus = ctx.timerSource === "focus";
        items.push({
            id: "timer",
            barGlyph: "󰔟",
            m3Icon: "timer",
            tone: "primary",
            pulse: false,
            title: ctx.timerLabel || "Timer",
            detail: ctx.timerRemaining,
            tooltip: (ctx.timerLabel || "Timer") + " · " + ctx.timerRemaining,
            quickAction: isFocus ? "stop_timer" : "toggle_timer",
            actions: [
                isFocus
                    ? { id: "stop_timer", icon: "close", label: "Stop focus timer", tone: "error" }
                    : { id: "toggle_timer", icon: "pause", label: "Pause / resume timer", tone: "primary" }
            ]
        });
    }

    return items;
}

function buildTooltip(items) {
    if (!Array.isArray(items) || items.length === 0) return "";
    const lines = [];
    for (let i = 0; i < items.length; i++) {
        if (items[i] && items[i].tooltip) lines.push(items[i].tooltip);
    }
    lines.push("Click for actions");
    return lines.join("\n");
}
