import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../popups"
import ".."
import "../services"

// Base UI Gesture Editor pane for Settings.
// Features a live real-time touchpad preview (driven by real physical touchpad
// gestures via Hyprland's dshell-gestures.lua IPC during recording, direct pad
// dragging, or hover previews), action assignment, and instant persistence.
ColumnLayout {
    id: root

    spacing: 20

    readonly property string gesturesLuaPath: Quickshell.env("HOME") + "/.config/hypr/conf/dshell-gestures.lua"

    // Recording & live preview state
    property bool recording: false
    property int previewFingers: 3
    property string previewDirection: "up" // left | right | up | down | pinchin | pinchout
    property real previewProgress: 0.0
    property bool previewLiveActive: false
    property string previewSourceLabel: "Hover a gesture or click Record"

    // Recorded / selected gesture waiting for action assignment
    property bool hasRecorded: false
    property int recordedFingers: 3
    property string recordedDirection: "up"
    property string selectedAction: "overview"
    property string customCommand: ""

    // Hover-to-preview loop state
    property bool hoverPreviewing: false
    property int hoverFingers: 3
    property string hoverDirection: ""

    readonly property var defaultGestures: [
        { id: "g_overview",  fingers: 3, direction: "up",    action: "overview",     enabled: true, customCmd: "" },
        { id: "g_move_next", fingers: 4, direction: "right", action: "move_ws_next", enabled: true, customCmd: "" },
        { id: "g_move_prev", fingers: 4, direction: "left",  action: "move_ws_prev", enabled: true, customCmd: "" }
    ]

    readonly property var actionCatalog: [
        { id: "overview",      label: "Mission Control (Window Overview)", group: "Windowing" },
        { id: "launcher",      label: "Toggle App Launcher",               group: "Shell" },
        { id: "switcher",      label: "Window Switcher (Alt+Tab)",         group: "Windowing" },
        { id: "ws_next",       label: "Next Workspace",                    group: "Workspaces" },
        { id: "ws_prev",       label: "Previous Workspace",                group: "Workspaces" },
        { id: "move_ws_next",  label: "Move Window to Next Workspace",     group: "Workspaces" },
        { id: "move_ws_prev",  label: "Move Window to Previous Workspace", group: "Workspaces" },
        { id: "close_window",  label: "Close Active Window",               group: "Windowing" },
        { id: "fullscreen",    label: "Toggle Fullscreen",                 group: "Windowing" },
        { id: "maximize",      label: "Toggle Maximize",                   group: "Windowing" },
        { id: "toggle_float",  label: "Toggle Floating Mode",              group: "Windowing" },
        { id: "vol_up",        label: "Volume Up (+5%)",                   group: "Media & Hardware" },
        { id: "vol_down",      label: "Volume Down (-5%)",                 group: "Media & Hardware" },
        { id: "vol_mute",      label: "Toggle Mute",                       group: "Media & Hardware" },
        { id: "bright_up",     label: "Brightness Up (+5%)",               group: "Media & Hardware" },
        { id: "bright_down",   label: "Brightness Down (-5%)",             group: "Media & Hardware" },
        { id: "media_toggle",  label: "Media Play / Pause",                group: "Media & Hardware" },
        { id: "media_next",    label: "Media Next Track",                  group: "Media & Hardware" },
        { id: "media_prev",    label: "Media Previous Track",              group: "Media & Hardware" },
        { id: "notifications", label: "Toggle Notification Center",        group: "Shell" },
        { id: "dock",          label: "Peek Application Dock",             group: "Shell" },
        { id: "screenshot",    label: "Smart Screenshot / Capture",        group: "Shell" },
        { id: "lock",          label: "Lock Screen",                       group: "System" },
        { id: "custom",        label: "Custom Shell Command…",             group: "Custom" },
        { id: "none",          label: "Disabled (No Action)",              group: "System" }
    ]

    readonly property var directionMeta: ({
        left:     { label: "Swipe Left",  shortLabel: "Left",      icon: "arrow-left" },
        right:    { label: "Swipe Right", shortLabel: "Right",     icon: "arrow-right" },
        up:       { label: "Swipe Up",    shortLabel: "Up",        icon: "arrow-up" },
        down:     { label: "Swipe Down",  shortLabel: "Down",      icon: "arrow-down" },
        pinchin:  { label: "Pinch In",    shortLabel: "Pinch In",  icon: "x" },
        pinchout: { label: "Pinch Out",   shortLabel: "Pinch Out", icon: "plus" }
    })

    readonly property var gesturesList: Array.isArray(Config.customGestures) ? Config.customGestures : root.defaultGestures

    function dirInfo(dir) {
        return root.directionMeta[String(dir || "up")] || { label: String(dir || ""), shortLabel: String(dir || ""), icon: "hand" };
    }

    function actionLabel(act, customCmd) {
        const a = String(act || "none");
        if (a === "custom") {
            const c = String(customCmd || "").trim();
            return c.length > 0 ? ("Run: " + c) : "Custom Shell Command";
        }
        for (let i = 0; i < root.actionCatalog.length; i++) {
            if (root.actionCatalog[i].id === a) return root.actionCatalog[i].label;
        }
        return a;
    }

    function findBinding(fingers, direction) {
        const list = root.gesturesList;
        for (let i = 0; i < list.length; i++) {
            const g = list[i];
            if (g && Number(g.fingers) === Number(fingers) && String(g.direction) === String(direction)) {
                return g;
            }
        }
        return null;
    }

    function setHyprRecording(on) {
        const expr = "if _G.dshell_gestures and _G.dshell_gestures.set_recording then _G.dshell_gestures.set_recording(" + (on ? "true" : "false") + ") end";
        Quickshell.execDetached(["hyprctl", "eval", expr]);
    }

    function startRecording() {
        root.hoverPreviewing = false;
        hoverLoopAnim.stop();
        root.recording = true;
        root.previewLiveActive = false;
        root.previewProgress = 0.0;
        root.previewSourceLabel = "Listening — swipe or pinch on your touchpad…";
        root.setHyprRecording(true);
    }

    function stopRecording() {
        if (!root.recording) return;
        root.recording = false;
        root.previewLiveActive = false;
        root.setHyprRecording(false);
        if (!root.hasRecorded) {
            root.previewSourceLabel = "Hover a gesture or click Record";
        }
    }

    function selectRecordedGesture(fingers, direction, sourceText) {
        const f = Math.max(3, Math.min(4, Number(fingers) || 3));
        const d = String(direction || "up").toLowerCase();
        root.recordedFingers = f;
        root.recordedDirection = d;
        root.previewFingers = f;
        root.previewDirection = d;
        root.hasRecorded = true;
        const existing = root.findBinding(f, d);
        root.selectedAction = existing ? String(existing.action || "overview") : "overview";
        root.customCommand = existing ? String(existing.customCmd || "") : "";
        root.previewSourceLabel = sourceText || (f + "-Finger " + root.dirInfo(d).label + " recorded");
        // Play a crisp confirmation pulse on the touchpad
        oneShotAnim.restart();
    }

    function luaStr(s) {
        return "\"" + String(s || "").replace(/\\/g, "\\\\").replace(/"/g, "\\\"").replace(/\n/g, " ") + "\"";
    }

    function buildBindingsLuaTable(list) {
        const lines = [];
        for (let i = 0; i < list.length; i++) {
            const g = list[i];
            if (!g) continue;
            const key = Number(g.fingers) + ":" + String(g.direction);
            lines.push(
                "\t[" + root.luaStr(key) + "] = { action = " + root.luaStr(g.action || "none")
                + ", enabled = " + (g.enabled !== false ? "true" : "false")
                + ", customCmd = " + root.luaStr(g.customCmd || "") + " },"
            );
        }
        return "{\n" + lines.join("\n") + "\n}";
    }

    function buildGesturesLuaFile(list) {
        return [
            "-- Managed by Quickshell Settings -> Gesture Editor.",
            "-- Safe to edit via Settings; overwritten automatically when gestures change.",
            "-- Workspace swipe gesture is disabled unless explicitly added.",
            "",
            "local G = _G.dshell_gestures or {}",
            "_G.dshell_gestures = G",
            "",
            "G.recording = false",
            "G._started_while_recording = false",
            "G._rec_guard_until = 0",
            "G._last_ipc_t = 0",
            "G._progress = 0",
            "",
            "-- Active gesture bindings keyed by \"<fingers>:<direction>\"",
            "G.bindings = " + root.buildBindingsLuaTable(list),
            "",
            "local function emit_live(fingers, dir, phase, progress)",
            "\tlocal pct = math.max(0, math.min(100, math.floor((tonumber(progress) or 0) * 100 + 0.5)))",
            "\tpcall(hl.exec_cmd, string.format(\"quickshell ipc call gestures live %d %s %s %d\", fingers, dir, phase, pct))",
            "end",
            "",
            "function G.run_action(action, custom_cmd)",
            "\tif not action or action == \"\" or action == \"none\" then",
            "\t\treturn",
            "\telseif action == \"overview\" then",
            "\t\thl.exec_cmd(\"quickshell ipc call overview toggle\")",
            "\telseif action == \"launcher\" then",
            "\t\thl.exec_cmd(\"quickshell ipc call launcher toggle all\")",
            "\telseif action == \"switcher\" then",
            "\t\thl.exec_cmd(\"quickshell ipc call switcher next\")",
            "\telseif action == \"ws_next\" then",
            "\t\thl.dispatch(hl.dsp.focus({ workspace = \"r+1\" }))",
            "\telseif action == \"ws_prev\" then",
            "\t\thl.dispatch(hl.dsp.focus({ workspace = \"r-1\" }))",
            "\telseif action == \"move_ws_next\" then",
            "\t\thl.dispatch(hl.dsp.window.move({ workspace = \"r+1\" }))",
            "\telseif action == \"move_ws_prev\" then",
            "\t\thl.dispatch(hl.dsp.window.move({ workspace = \"r-1\" }))",
            "\telseif action == \"close_window\" then",
            "\t\thl.dispatch(hl.dsp.window.close())",
            "\telseif action == \"fullscreen\" then",
            "\t\thl.dispatch(hl.dsp.window.fullscreen({ mode = 0 }))",
            "\telseif action == \"maximize\" then",
            "\t\thl.dispatch(hl.dsp.window.fullscreen({ mode = 1 }))",
            "\telseif action == \"toggle_float\" then",
            "\t\thl.dispatch(hl.dsp.window.toggle_floating())",
            "\telseif action == \"vol_up\" then",
            "\t\thl.exec_cmd(\"wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+\")",
            "\telseif action == \"vol_down\" then",
            "\t\thl.exec_cmd(\"wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-\")",
            "\telseif action == \"vol_mute\" then",
            "\t\thl.exec_cmd(\"wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle\")",
            "\telseif action == \"bright_up\" then",
            "\t\thl.exec_cmd(\"brightnessctl set 5%+\")",
            "\telseif action == \"bright_down\" then",
            "\t\thl.exec_cmd(\"brightnessctl set 5%-\")",
            "\telseif action == \"media_toggle\" then",
            "\t\thl.exec_cmd(\"playerctl play-pause\")",
            "\telseif action == \"media_next\" then",
            "\t\thl.exec_cmd(\"playerctl next\")",
            "\telseif action == \"media_prev\" then",
            "\t\thl.exec_cmd(\"playerctl previous\")",
            "\telseif action == \"lock\" then",
            "\t\thl.exec_cmd(\"pidof hyprlock || hyprlock --immediate-render\")",
            "\telseif action == \"screenshot\" then",
            "\t\thl.exec_cmd(\"quickshell ipc call capture toggle smart\")",
            "\telseif action == \"notifications\" then",
            "\t\thl.exec_cmd(\"quickshell ipc call notifications toggleCenter\")",
            "\telseif action == \"dock\" then",
            "\t\thl.exec_cmd(\"quickshell ipc call dock peek\")",
            "\telseif action == \"custom\" and type(custom_cmd) == \"string\" and #custom_cmd > 0 then",
            "\t\thl.exec_cmd(custom_cmd)",
            "\tend",
            "end",
            "",
            "local function register_active(fingers, dir, key)",
            "\tpcall(hl.gesture, {",
            "\t\tfingers = fingers,",
            "\t\tdirection = dir,",
            "\t\taction = function()",
            "\t\t\tif G.recording or (os.clock() < G._rec_guard_until) then",
            "\t\t\t\tif G.recording then emit_live(fingers, dir, \"finish\", 1.0) end",
            "\t\t\t\treturn",
            "\t\t\tend",
            "\t\t\tlocal b = G.bindings[key]",
            "\t\t\tif b and b.enabled ~= false and b.action and b.action ~= \"none\" then",
            "\t\t\t\tG.run_action(b.action, b.customCmd)",
            "\t\t\tend",
            "\t\tend,",
            "\t})",
            "end",
            "",
            "function G.set_recording(on)",
            "\tif on == true then",
            "\t\tG.recording = true",
            "\t\tG._started_while_recording = false",
            "\t\tG._rec_guard_until = 0",
            "\t\tlocal DIRS = { \"left\", \"right\", \"up\", \"down\", \"pinchin\", \"pinchout\" }",
            "\t\tfor _, fingers in ipairs({ 3, 4 }) do",
            "\t\t\tfor _, dir in ipairs(DIRS) do",
            "\t\t\t\tlocal k = tostring(fingers) .. \":\" .. dir",
            "\t\t\t\tif not (G.bindings[k] and G.bindings[k].enabled ~= false and G.bindings[k].action ~= \"none\") then",
            "\t\t\t\t\tpcall(hl.gesture, {",
            "\t\t\t\t\t\tfingers = fingers,",
            "\t\t\t\t\t\tdirection = dir,",
            "\t\t\t\t\t\taction = function()",
            "\t\t\t\t\t\t\tif G.recording then emit_live(fingers, dir, \"finish\", 1.0) end",
            "\t\t\t\t\t\tend,",
            "\t\t\t\t\t})",
            "\t\t\t\tend",
            "\t\t\tend",
            "\t\tend",
            "\telse",
            "\t\tG.recording = false",
            "\t\tG._rec_guard_until = os.clock() + 0.40",
            "\t\tpcall(hl.exec_cmd, \"hyprctl reload\")",
            "\tend",
            "end",
            "",
            "for key, b in pairs(G.bindings) do",
            "\tif b and b.enabled ~= false and b.action and b.action ~= \"none\" then",
            "\t\tlocal f, d = key:match(\"^(%d+):(.+)$\")",
            "\t\tif f and d then register_active(tonumber(f), d, key) end",
            "\tend",
            "end",
            ""
        ].join("\n");
    }

    function persistGestures(nextList, statusMsg) {
        Config.set("customGestures", nextList);
        root._reloadAfterGestureWrite = true;
        gesturesWriter.write(root.buildGesturesLuaFile(nextList));
        if (statusMsg) Notify.status(statusMsg);
    }

    property bool _reloadAfterGestureWrite: false

    function saveRecordedBinding() {
        const f = root.recordedFingers;
        const d = root.recordedDirection;
        const act = root.selectedAction;
        const cmd = root.customCommand.trim();
        const next = [];
        let replaced = false;
        for (let i = 0; i < root.gesturesList.length; i++) {
            const g = root.gesturesList[i];
            if (g && Number(g.fingers) === f && String(g.direction) === d) {
                next.push({ id: g.id || ("g_" + f + "_" + d), fingers: f, direction: d, action: act, enabled: true, customCmd: cmd });
                replaced = true;
            } else if (g) {
                next.push(Object.assign({}, g));
            }
        }
        if (!replaced) {
            next.push({ id: "g_" + f + "_" + d, fingers: f, direction: d, action: act, enabled: true, customCmd: cmd });
        }
        root.stopRecording();
        root.hasRecorded = false;
        root.persistGestures(next, f + "-Finger " + root.dirInfo(d).label + " → " + root.actionLabel(act, cmd));
    }

    function updateGestureAt(idx, patch) {
        const next = [];
        for (let i = 0; i < root.gesturesList.length; i++) {
            const g = root.gesturesList[i];
            if (i === idx) next.push(Object.assign({}, g, patch));
            else next.push(Object.assign({}, g));
        }
        root.persistGestures(next, "");
    }

    function removeGestureAt(idx) {
        const next = [];
        let removedLabel = "";
        for (let i = 0; i < root.gesturesList.length; i++) {
            if (i === idx) {
                const g = root.gesturesList[i];
                if (g) removedLabel = g.fingers + "-Finger " + root.dirInfo(g.direction).label;
                continue;
            }
            next.push(Object.assign({}, root.gesturesList[i]));
        }
        root.persistGestures(next, removedLabel ? ("Removed " + removedLabel) : "Gesture removed");
    }

    function resetDefaults() {
        root.stopRecording();
        root.hasRecorded = false;
        root.persistGestures(root.defaultGestures.map(g => Object.assign({}, g)), "Gestures reset to defaults (workspace swipe disabled)");
    }

    Component.onDestruction: root.stopRecording()

    AtomicFileWriter {
        id: gesturesWriter
        targetPath: root.gesturesLuaPath
        label: "Gestures"
        onFinished: (ok) => {
            if (ok && root._reloadAfterGestureWrite) {
                root._reloadAfterGestureWrite = false;
                Quickshell.execDetached(["hyprctl", "reload"]);
            }
        }
    }

    // Receive live real-time gesture events from Hyprland while Recording is active!
    Connections {
        target: ShellState
        function onGestureLiveReceived(fingers, direction, phase, progress) {
            if (!root.recording) return;
            oneShotAnim.stop();
            hoverLoopAnim.stop();
            root.previewFingers = Math.max(3, Math.min(4, fingers));
            root.previewDirection = direction;
            root.previewProgress = progress;
            root.previewLiveActive = (phase !== "finish");
            const dName = root.dirInfo(direction).label;
            if (phase === "finish") {
                root.selectRecordedGesture(fingers, direction, "Recorded: " + fingers + "-Finger " + dName);
                root.stopRecording();
            } else {
                root.previewSourceLabel = "Live: " + fingers + "-Finger " + dName + " (" + Math.round(progress * 100) + "%)";
            }
        }
    }

    // One-shot animation after selecting/recording a gesture
    SequentialAnimation {
        id: oneShotAnim
        NumberAnimation { target: root; property: "previewProgress"; from: 0.0; to: 1.0; duration: 480; easing.type: Easing.OutCubic }
        PauseAnimation { duration: 420 }
        NumberAnimation { target: root; property: "previewProgress"; to: 0.5; duration: 240; easing.type: Easing.OutCubic }
    }

    // Looping animation while hovering a configured gesture row
    SequentialAnimation {
        id: hoverLoopAnim
        loops: Animation.Infinite
        running: root.hoverPreviewing && !root.recording
        NumberAnimation { target: root; property: "previewProgress"; from: 0.0; to: 1.0; duration: 750; easing.type: Easing.InOutCubic }
        PauseAnimation { duration: 350 }
        NumberAnimation { target: root; property: "previewProgress"; to: 0.0; duration: 260; easing.type: Easing.OutCubic }
        PauseAnimation { duration: 180 }
    }

    // =========================================================================
    // 1. LIVE INTERACTIVE TOUCHPAD PREVIEW & RECORDER (Base UI Card)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                text: "Touchpad Gesture Preview"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            BaseButton {
                variant: root.recording ? "tonal" : "filled"
                size: "sm"
                icon: root.recording ? "x" : "circle-dot"
                label: root.recording ? "Stop Recording" : "Record Gesture"
                onClicked: {
                    if (root.recording) root.stopRecording();
                    else root.startRecording();
                }
            }
        }

        BaseCard {
            variant: "elevated"
            padding: 18
            spacing: 14

            // Status strip above touchpad
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    width: 10; height: 10
                    radius: Theme.shapeFull
                    color: root.recording ? Theme.error : (root.hasRecorded ? Theme.primary : Theme.outline)

                    SequentialAnimation on opacity {
                        running: root.recording
                        loops: Animation.Infinite
                        NumberAnimation { from: 1.0; to: 0.25; duration: 500 }
                        NumberAnimation { from: 0.25; to: 1.0; duration: 500 }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: root.previewSourceLabel
                    color: root.recording ? Theme.foreground : Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: root.recording || root.hasRecorded
                    elide: Text.ElideRight
                }

                // Active gesture chip
                Rectangle {
                    Layout.preferredWidth: badgeLbl.implicitWidth + 18
                    Layout.preferredHeight: 24
                    radius: Theme.appPillRadius
                    color: root.recording || root.hasRecorded ? Theme.primaryContainer : Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: root.recording || root.hasRecorded ? Theme.primary : Theme.outline_variant

                    Text {
                        id: badgeLbl
                        anchors.centerIn: parent
                        text: root.previewFingers + "F · " + root.dirInfo(root.previewDirection).shortLabel
                        color: root.recording || root.hasRecorded ? Theme.primary : Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                    }
                }
            }

            // ---- Realistic Touchpad Chassis with Real-Time Finger & Motion Preview ----
            Rectangle {
                id: touchpadFrame
                Layout.fillWidth: true
                Layout.preferredHeight: 224
                radius: Theme.appCardRadius
                color: Theme.background
                border.width: root.recording ? 2 : 1.5
                border.color: root.recording
                    ? Theme.primary
                    : (padDragArea.containsMouse ? Theme.alpha(Theme.primary, 0.7) : Theme.outline)
                clip: true

                Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                // Subtle touchpad grid & center crosshair
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.margins: 18
                    width: 1
                    color: Theme.alpha(Theme.outline_variant, 0.28)
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 28
                    height: 1
                    color: Theme.alpha(Theme.outline_variant, 0.28)
                }

                // Bottom tactile left/right click zone divider
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 8
                    width: 1.5
                    height: 20
                    color: Theme.alpha(Theme.outline_variant, 0.45)
                }

                // Subtle corner label
                Text {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.leftMargin: 12
                    anchors.topMargin: 10
                    text: root.recording ? "TOUCHPAD · LIVE CAPTURE" : "TOUCHPAD · DRAG OR RECORD"
                    color: Theme.alpha(Theme.on_surface_variant, 0.55)
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    font.letterSpacing: 0.9
                }

                // ---- Live Multi-Finger & Motion Vector Visualizer ----
                Item {
                    id: gestureStage
                    anchors.fill: parent

                    readonly property real cx: width * 0.5
                    readonly property real cy: height * 0.5
                    readonly property real p: root.previewProgress // 0.0 -> 1.0
                    readonly property bool isPinch: root.previewDirection === "pinchin" || root.previewDirection === "pinchout"
                    readonly property real travelX: root.previewDirection === "right" ? 72 : (root.previewDirection === "left" ? -72 : 0)
                    readonly property real travelY: root.previewDirection === "down" ? 56 : (root.previewDirection === "up" ? -56 : 0)

                    // Swipe motion trail bar (for directional swipes)
                    Rectangle {
                        visible: !gestureStage.isPinch && gestureStage.p > 0.02
                        readonly property bool horiz: Math.abs(gestureStage.travelX) > 0
                        readonly property real startX: gestureStage.cx - gestureStage.travelX * 0.5
                        readonly property real startY: gestureStage.cy - gestureStage.travelY * 0.5
                        readonly property real curX: startX + gestureStage.travelX * gestureStage.p
                        readonly property real curY: startY + gestureStage.travelY * gestureStage.p

                        x: horiz ? Math.min(startX, curX) : (gestureStage.cx - (root.previewFingers * 16) / 2)
                        y: horiz ? (gestureStage.cy - 18) : Math.min(startY, curY)
                        width: horiz ? Math.max(8, Math.abs(curX - startX)) : (root.previewFingers * 16)
                        height: horiz ? 36 : Math.max(8, Math.abs(curY - startY))
                        radius: Theme.shapeMedium
                        color: Theme.alpha(Theme.primary, 0.16)
                        border.width: 1
                        border.color: Theme.alpha(Theme.primary, 0.35)
                    }

                    // Pinch ring indicator (for pinch in / pinch out)
                    Rectangle {
                        visible: gestureStage.isPinch
                        anchors.centerIn: parent
                        readonly property real ringScale: root.previewDirection === "pinchin"
                            ? (1.0 - gestureStage.p * 0.58)
                            : (0.42 + gestureStage.p * 0.58)
                        width: Math.round(138 * ringScale)
                        height: width
                        radius: Theme.shapeFull
                        color: Theme.alpha(Theme.primary, 0.10)
                        border.width: 2
                        border.color: Theme.alpha(Theme.primary, 0.65)
                    }

                    // Direction arrow icon at center-front of gesture
                    BaseIcon {
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: gestureStage.isPinch ? 0 : Math.round(gestureStage.travelX * 0.92)
                        anchors.verticalCenterOffset: gestureStage.isPinch ? 0 : Math.round(gestureStage.travelY * 0.92)
                        icon: root.dirInfo(root.previewDirection).icon
                        size: Theme.sf(20)
                        color: Theme.alpha(Theme.primary, 0.72)
                    }

                    // Individual animated finger contact points (3 or 4 fingers)
                    Repeater {
                        model: root.previewFingers
                        delegate: Item {
                            id: fingerDot
                            required property int index

                            readonly property int count: root.previewFingers
                            readonly property real spreadAngle: (index / Math.max(1, count)) * Math.PI * 2 - Math.PI / 2
                            readonly property real pinchRadius: root.previewDirection === "pinchin"
                                ? (62 - gestureStage.p * 40)
                                : (22 + gestureStage.p * 40)

                            // Swipe finger cluster offsets (slight natural arc like real fingertips)
                            readonly property real relIdx: index - (count - 1) / 2.0
                            readonly property real fingerSpacing: 26
                            readonly property real swipeBaseX: gestureStage.cx + relIdx * fingerSpacing
                            readonly property real swipeBaseY: gestureStage.cy + Math.abs(relIdx) * 5

                            readonly property real curX: gestureStage.isPinch
                                ? (gestureStage.cx + Math.cos(spreadAngle) * pinchRadius)
                                : (swipeBaseX + gestureStage.travelX * (gestureStage.p - 0.5))
                            readonly property real curY: gestureStage.isPinch
                                ? (gestureStage.cy + Math.sin(spreadAngle) * pinchRadius)
                                : (swipeBaseY + gestureStage.travelY * (gestureStage.p - 0.5))

                            x: Math.round(curX - 15)
                            y: Math.round(curY - 15)
                            width: 30
                            height: 30

                            // Outer touch halo
                            Rectangle {
                                anchors.centerIn: parent
                                width: root.previewLiveActive || root.recording ? 30 : 26
                                height: width
                                radius: Theme.shapeFull
                                color: Theme.alpha(Theme.primary, 0.22)
                                border.width: 1
                                border.color: Theme.alpha(Theme.primary, 0.55)
                            }

                            // Inner fingertip core
                            Rectangle {
                                anchors.centerIn: parent
                                width: 14
                                height: 14
                                radius: Theme.shapeFull
                                color: Theme.primary

                                Text {
                                    anchors.centerIn: parent
                                    text: String(fingerDot.index + 1)
                                    color: Theme.on_primary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }
                        }
                    }
                }

                // Direct drag-on-touchpad gesture simulator (works with mouse or 1-finger touch)
                MouseArea {
                    id: padDragArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.OpenHandCursor

                    property real sx: 0
                    property real sy: 0
                    property bool draggingPad: false

                    onPressed: (m) => {
                        sx = m.x;
                        sy = m.y;
                        draggingPad = true;
                        oneShotAnim.stop();
                        root.hoverPreviewing = false;
                        root.previewLiveActive = true;
                        root.previewProgress = 0.1;
                    }
                    onPositionChanged: (m) => {
                        if (!draggingPad) return;
                        const dx = m.x - sx;
                        const dy = m.y - sy;
                        const dist = Math.sqrt(dx * dx + dy * dy);
                        if (dist < 10) return;
                        const dir = Math.abs(dx) >= Math.abs(dy)
                            ? (dx > 0 ? "right" : "left")
                            : (dy > 0 ? "down" : "up");
                        root.previewDirection = dir;
                        root.previewProgress = Math.min(1.0, dist / 90.0);
                        root.previewSourceLabel = "Previewing: " + root.previewFingers + "-Finger " + root.dirInfo(dir).label;
                    }
                    onReleased: (m) => {
                        if (!draggingPad) return;
                        draggingPad = false;
                        root.previewLiveActive = false;
                        const dx = m.x - sx;
                        const dy = m.y - sy;
                        if (Math.sqrt(dx * dx + dy * dy) >= 18) {
                            const dir = Math.abs(dx) >= Math.abs(dy)
                                ? (dx > 0 ? "right" : "left")
                                : (dy > 0 ? "down" : "up");
                            root.selectRecordedGesture(root.previewFingers, dir, "Selected: " + root.previewFingers + "-Finger " + root.dirInfo(dir).label);
                            if (root.recording) root.stopRecording();
                        }
                    }
                }
            }

            // Finger selector + quick directional gesture picker (responsive wrap, zero horizontal clipping)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                BaseConnectedButtonGroup {
                    buttonHeight: 30
                    horizontalPadding: 12
                    showCheckIcon: false
                    currentValue: root.previewFingers
                    options: [
                        { value: 3, label: "3 Fingers" },
                        { value: 4, label: "4 Fingers" }
                    ]
                    onSelected: (v) => {
                        root.previewFingers = Number(v);
                        if (root.hasRecorded) {
                            root.selectRecordedGesture(root.previewFingers, root.recordedDirection);
                        }
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: ["left", "right", "up", "down", "pinchin", "pinchout"]
                        delegate: BaseChip {
                            required property string modelData
                            readonly property var info: root.dirInfo(modelData)
                            label: info.shortLabel
                            icon: info.icon
                            selected: root.hasRecorded && root.recordedDirection === modelData && root.recordedFingers === root.previewFingers
                            onClicked: {
                                root.selectRecordedGesture(root.previewFingers, modelData);
                                if (root.recording) root.stopRecording();
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 2. ASSIGN ACTION TO RECORDED / SELECTED GESTURE (Base UI Card)
    // =========================================================================
    BaseCard {
        visible: root.hasRecorded
        variant: "outlined"
        padding: 16
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                radius: Theme.appControlRadius
                color: Theme.primaryContainer
                border.width: 1
                border.color: Theme.primary

                BaseIcon {
                    anchors.centerIn: parent
                    icon: root.dirInfo(root.recordedDirection).icon
                    size: Theme.sf(18)
                    color: Theme.primary
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: "Assign Action · " + root.recordedFingers + "-Finger " + root.dirInfo(root.recordedDirection).label
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }

                Text {
                    readonly property var existing: root.findBinding(root.recordedFingers, root.recordedDirection)
                    text: existing
                        ? ("Currently bound to: " + root.actionLabel(existing.action, existing.customCmd))
                        : "Not yet bound — pick an action below to activate this gesture"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            BaseListItem {
                Layout.fillWidth: true
                position: "single"
                interactive: true
                headline: root.actionLabel(root.selectedAction, root.customCommand)
                supportingText: "Click to choose action"
                onClicked: gestureActionDialog.openForNew(
                    root.recordedFingers + "-Finger " + root.dirInfo(root.recordedDirection).label,
                    root.selectedAction,
                    root.customCommand
                )

                BaseIcon {
                    icon: "chevron-right"
                    size: Theme.sf(14)
                    color: Theme.fg3
                }
            }

            BaseButton {
                variant: "filled"
                size: "sm"
                icon: "check"
                label: "Save Gesture"
                onClicked: root.saveRecordedBinding()
            }

            BaseButton {
                variant: "outlined"
                size: "sm"
                label: "Cancel"
                onClicked: {
                    root.hasRecorded = false;
                    root.previewSourceLabel = "Hover a gesture or click Record";
                }
            }
        }

        BaseTextField {
            visible: root.selectedAction === "custom"
            Layout.fillWidth: true
            placeholder: "Shell command (e.g. ghostty, firefox, quickshell ipc call launcher toggle all)"
            text: root.customCommand
            onEdited: (v) => root.customCommand = v
        }
    }

    // =========================================================================
    // 3. CONFIGURED GESTURES LIST (Base UI Segmented List)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                text: "Configured Gestures (" + root.gesturesList.length + ")"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            BaseButton {
                variant: "tonal"
                size: "xs"
                icon: "refresh-cw"
                label: "Reset Defaults"
                onClicked: root.resetDefaults()
            }
        }

        BaseCard {
            visible: root.gesturesList.length === 0
            variant: "outlined"
            padding: 18

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: "No touchpad gestures configured. Click Record Gesture above to add one."
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            Repeater {
                model: root.gesturesList
                delegate: BaseListItem {
                    id: gRow
                    required property var modelData
                    required property int index
                    readonly property int totalCount: root.gesturesList.length
                    readonly property var dInfo: root.dirInfo(modelData.direction)

                    position: totalCount <= 1 ? "single"
                        : (index === 0 ? "first" : (index === totalCount - 1 ? "last" : "middle"))
                    showDivider: index < totalCount - 1
                    interactive: true
                    headline: modelData.fingers + "-Finger " + dInfo.label
                    supportingText: root.actionLabel(modelData.action, modelData.customCmd)
                    leadingIcon: dInfo.icon
                    leadingIconBadge: true
                    onClicked: gestureActionDialog.openFor(gRow.index, gRow.headline, gRow.modelData)

                    onHoveredChanged: {
                        if (hovered && !root.recording) {
                            root.previewFingers = Number(modelData.fingers) || 3;
                            root.previewDirection = String(modelData.direction || "up");
                            root.previewSourceLabel = "Preview: " + gRow.headline + " → " + gRow.supportingText;
                            root.hoverPreviewing = true;
                        } else if (!hovered) {
                            root.hoverPreviewing = false;
                            if (!root.recording && !root.hasRecorded) {
                                root.previewSourceLabel = "Hover a gesture or click Record";
                            }
                        }
                    }

                    BaseSwitch {
                        checked: gRow.modelData.enabled !== false
                        onToggled: root.updateGestureAt(gRow.index, { enabled: !(gRow.modelData.enabled !== false) })
                    }

                    BaseIconButton {
                        icon: "trash-2"
                        variant: "standard"
                        buttonSize: 28
                        iconSize: Theme.sf(14)
                        danger: true
                        accessibleName: "Remove gesture"
                        onClicked: root.removeGestureAt(gRow.index)
                    }

                    BaseIcon {
                        icon: "chevron-right"
                        size: Theme.sf(14)
                        color: Theme.fg3
                    }
                }
            }
        }
    }

    // OS Radio List Dialog for changing a gesture's action (existing or newly recorded)
    BaseDialog {
        id: gestureActionDialog
        property int editIndex: -1
        property bool forNewGesture: false
        property string editTitle: ""
        property string pendingAction: "none"
        property string pendingCustomCmd: ""

        function openFor(idx, titleText, item) {
            forNewGesture = false;
            editIndex = idx;
            editTitle = titleText;
            pendingAction = String((item && item.action) || "none");
            pendingCustomCmd = String((item && item.customCmd) || "");
        }

        function openForNew(titleText, currentAct, currentCmd) {
            editIndex = -1;
            forNewGesture = true;
            editTitle = titleText;
            pendingAction = String(currentAct || "overview");
            pendingCustomCmd = String(currentCmd || "");
        }

        open: editIndex >= 0 || forNewGesture
        title: editTitle
        supportingText: "Select the action triggered by this touchpad gesture."
        confirmLabel: forNewGesture ? "Select" : "Save"
        cancelLabel: "Cancel"
        dialogWidth: 420
        onAccepted: {
            if (forNewGesture) {
                root.selectedAction = pendingAction;
                if (pendingAction === "custom") root.customCommand = pendingCustomCmd.trim();
            } else if (editIndex >= 0) {
                const patch = { action: pendingAction };
                if (pendingAction === "custom") patch.customCmd = pendingCustomCmd.trim();
                root.updateGestureAt(editIndex, patch);
                Notify.status(editTitle + " → " + root.actionLabel(pendingAction, patch.customCmd || ""));
            }
            editIndex = -1;
            forNewGesture = false;
        }
        onRejected: {
            editIndex = -1;
            forNewGesture = false;
        }

        Flickable {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(320, gRadioCol.implicitHeight)
            contentWidth: width
            contentHeight: gRadioCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: gRadioCol
                width: parent.width
                spacing: 2

                Repeater {
                    model: root.actionCatalog

                    delegate: Rectangle {
                        id: gOptRow
                        required property var modelData
                        readonly property string optVal: String(modelData.value !== undefined ? modelData.value : (modelData.id || ""))
                        readonly property bool isSel: gestureActionDialog.pendingAction === optVal
                        Layout.fillWidth: true
                        implicitHeight: 36
                        radius: Theme.controlRadius
                        color: gOptM.pressed
                            ? Theme.subtleBgPressed
                            : (isSel ? Theme.subtleBgSelected : (gOptM.containsMouse ? Theme.subtleBgHover : "transparent"))
                        Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 10
                            spacing: 8

                            BaseRadioButton {
                                checked: gOptRow.isSel
                                onClicked: gestureActionDialog.pendingAction = gOptRow.optVal
                            }

                            Text {
                                Layout.fillWidth: true
                                text: String(gOptRow.modelData.label || gOptRow.optVal)
                                elide: Text.ElideRight
                                color: gOptRow.isSel ? Theme.fg1 : Theme.fg2
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: gOptRow.isSel ? Font.DemiBold : Font.Normal
                            }
                        }

                        MouseArea {
                            id: gOptM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: gestureActionDialog.pendingAction = gOptRow.optVal
                        }
                    }
                }
            }
        }

        BaseTextField {
            visible: gestureActionDialog.pendingAction === "custom"
            Layout.fillWidth: true
            placeholder: "Shell command (e.g. ghostty, firefox, quickshell ipc call launcher toggle all)"
            text: gestureActionDialog.pendingCustomCmd
            onEdited: (v) => gestureActionDialog.pendingCustomCmd = v
        }
    }
}
