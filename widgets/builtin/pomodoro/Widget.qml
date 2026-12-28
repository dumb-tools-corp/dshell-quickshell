import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property int _rev: api ? api.revision : 0
    readonly property bool expanded: api ? !!api.expanded : false
    readonly property bool isCompact: api ? !!api.isCompact : false
    readonly property bool isTall: api ? !!api.isTall : false
    readonly property bool liveActive: api ? !!api.liveActive : false

    readonly property var pal: (api && api.theme) ? api.theme : ({
        foreground: "#eaeaea",
        surface: "#18181b",
        surface_variant: "#27272a",
        on_surface_variant: "#a1a1aa",
        primary: "#60a5fa",
        on_primary: "#09090b",
        secondary: "#818cf8",
        warning: "#f59e0b",
        error: "#ef4444",
        success: "#22c55e",
        outline: "#71717a",
        outline_variant: "#3f3f46",
        fontFamily: "monospace",
        fontSize: 12,
        fontSizeSmall: 11,
        fontScale: 1.0,
        cornerRadius: 4
    })

    readonly property int radiusCard: root.pal.cardRadius !== undefined
        ? Number(root.pal.cardRadius)
        : Number(root.pal.cornerRadius || 0)
    readonly property int radiusControl: root.pal.controlRadius !== undefined
        ? Number(root.pal.controlRadius)
        : root.radiusCard
    readonly property int radiusPill: root.radiusControl > 0 ? 999 : 0

    function alpha(c, a) {
        return api ? api.alpha(c, a) : c;
    }

    readonly property string headerBadgeText: (root.sessionsDone % root.longBreakInterval) + "/" + root.longBreakInterval + " · " + root.sessionsDone + " done"
    readonly property color headerBadgeColor: root.pal.outline

    property int modeIdx: 0 // 0=Focus, 1=Short, 2=Long
    readonly property int focusMins: {
        const _r = _rev;
        const v = api ? api.getSetting("focus", 25) : 25;
        return Math.max(1, Math.min(180, Math.round(Number(v) || 25)));
    }
    readonly property int shortBreakMins: {
        const _r = _rev;
        const v = api ? api.getSetting("shortBreak", 5) : 5;
        return Math.max(1, Math.min(60, Math.round(Number(v) || 5)));
    }
    readonly property int longBreakMins: {
        const _r = _rev;
        const v = api ? api.getSetting("longBreak", 15) : 15;
        return Math.max(1, Math.min(90, Math.round(Number(v) || 15)));
    }
    readonly property int longBreakInterval: {
        const _r = _rev;
        const v = api ? api.getSetting("longBreakInterval", 4) : 4;
        return Math.max(1, Math.min(12, Math.round(Number(v) || 4)));
    }
    readonly property bool autoStartBreak: {
        const _r = _rev;
        return api ? !!api.getSetting("autoStartBreak", false) : false;
    }
    readonly property bool autoStartFocus: {
        const _r = _rev;
        return api ? !!api.getSetting("autoStartFocus", false) : false;
    }
    readonly property var presets: [
        { label: "Focus", secs: focusMins * 60 },
        { label: "Short", secs: shortBreakMins * 60 },
        { label: "Long",  secs: longBreakMins * 60 }
    ]
    readonly property string _cfgSig: focusMins + ":" + shortBreakMins + ":" + longBreakMins

    property int totalSecs: 25 * 60
    property int remainingSecs: 25 * 60
    property double endTimeMs: 0
    property bool running: false
    property int sessionsDone: 0
    property bool _restored: false

    function presetSecs(idx) {
        const list = root.presets;
        if (!Array.isArray(list) || list.length === 0) return 25 * 60;
        const clamped = Math.max(0, Math.min(list.length - 1, idx));
        return list[clamped].secs;
    }

    function presetLabel(idx) {
        const list = root.presets;
        if (!Array.isArray(list) || list.length === 0) return "Focus";
        const clamped = Math.max(0, Math.min(list.length - 1, idx));
        return list[clamped].label;
    }

    function nextModeAfter(completedIdx, completedSessions) {
        if (completedIdx === 0) {
            return (completedSessions > 0 && (completedSessions % root.longBreakInterval) === 0) ? 2 : 1;
        }
        return 0;
    }

    function persistState() {
        if (!root._restored || !api) return;
        api.setData("state", {
            running: root.running,
            modeIdx: root.modeIdx,
            totalSecs: root.totalSecs,
            remainingSecs: root.remainingSecs,
            endTimeMs: root.running ? root.endTimeMs : 0,
            sessionsDone: root.sessionsDone
        });
    }

    function syncShellTimer() {
        if (!api) return;
        if (root.running) {
            api.syncBarTimer("pomodoro", true, root.presetLabel(root.modeIdx), root.remainingSecs, root.totalSecs);
        } else {
            api.clearBarTimer("pomodoro");
        }
    }

    function onBarTimerToggle(src) {
        if (src === "pomodoro") toggleRunning();
    }

    function restoreState() {
        if (!api || root._restored) return;
        const saved = api.getData("state", null);
        if (saved && typeof saved === "object") {
            const idx = Math.max(0, Math.min(2, Number(saved.modeIdx) || 0));
            root.modeIdx = idx;
            root.sessionsDone = Math.max(0, Number(saved.sessionsDone) || 0);
            root.totalSecs = Math.max(1, Number(saved.totalSecs) || presetSecs(idx));
            if (saved.running && Number(saved.endTimeMs) > 0) {
                const left = Math.ceil((Number(saved.endTimeMs) - Date.now()) / 1000);
                if (left > 0) {
                    root.remainingSecs = left;
                    root.endTimeMs = Number(saved.endTimeMs);
                    root.running = true;
                } else {
                    if (idx === 0) root.sessionsDone++;
                    root.running = false;
                    root.endTimeMs = 0;
                    const nextIdx = root.nextModeAfter(idx, root.sessionsDone);
                    root.modeIdx = nextIdx;
                    root.totalSecs = presetSecs(nextIdx);
                    root.remainingSecs = root.totalSecs;
                }
            } else {
                root.running = false;
                root.endTimeMs = 0;
                const rem = Number(saved.remainingSecs);
                root.remainingSecs = (rem > 0 && rem <= root.totalSecs) ? rem : root.totalSecs;
            }
        } else {
            root.totalSecs = presetSecs(root.modeIdx);
            root.remainingSecs = root.totalSecs;
        }
        root._restored = true;
        root.syncShellTimer();
    }

    function toggleRunning() {
        if (root.running) {
            root.running = false;
            root.endTimeMs = 0;
        } else {
            if (root.remainingSecs <= 0) root.remainingSecs = root.totalSecs;
            root.endTimeMs = Date.now() + root.remainingSecs * 1000;
            root.running = true;
        }
        root.syncShellTimer();
        root.persistState();
    }

    function selectPreset(idx, autoStart) {
        const clamped = Math.max(0, Math.min(2, Number(idx) || 0));
        modeIdx = clamped;
        totalSecs = presetSecs(clamped);
        remainingSecs = totalSecs;
        if (autoStart) {
            endTimeMs = Date.now() + totalSecs * 1000;
            running = true;
        } else {
            running = false;
            endTimeMs = 0;
        }
        root.syncShellTimer();
        root.persistState();
    }

    function completeCurrentPhase(manualSkip) {
        const finishedIdx = root.modeIdx;
        root.running = false;
        root.endTimeMs = 0;
        if (finishedIdx === 0 && !manualSkip) root.sessionsDone++;
        const nextIdx = root.nextModeAfter(finishedIdx, root.sessionsDone);
        const shouldAuto = !manualSkip && (nextIdx === 0 ? root.autoStartFocus : root.autoStartBreak);
        if (!manualSkip && api) {
            const nextName = root.presetLabel(nextIdx) + (nextIdx === 0 ? "" : " Break");
            api.notify(
                "Pomodoro: " + root.presetLabel(finishedIdx) + " complete!"
                + (shouldAuto ? (" Starting " + nextName) : (" Next: " + nextName))
            );
        }
        root.selectPreset(nextIdx, shouldAuto);
    }

    function fmtTime(s) {
        const m = Math.floor(s / 60);
        const r = s % 60;
        return String(m).padStart(2, "0") + ":" + String(r).padStart(2, "0");
    }

    function syncTickFromClock() {
        if (!root.running) return;
        const left = root.endTimeMs > 0
            ? Math.max(0, Math.ceil((root.endTimeMs - Date.now()) / 1000))
            : Math.max(0, root.remainingSecs - 1);
        if (left > 0) {
            root.remainingSecs = left;
            if (api) api.syncBarTimer("pomodoro", true, root.presetLabel(root.modeIdx), left, root.totalSecs);
        } else {
            root.completeCurrentPhase(false);
        }
    }

    on_CfgSigChanged: {
        if (root._restored && !root.running && root.remainingSecs === root.totalSecs) {
            root.totalSecs = presetSecs(root.modeIdx);
            root.remainingSecs = root.totalSecs;
        }
    }
    onRunningChanged: syncShellTimer()
    onWidgetApiChanged: restoreState()
    on_RevChanged: if (!root._restored) restoreState()
    onLiveActiveChanged: if (liveActive && root.running) syncTickFromClock()
    Component.onCompleted: restoreState()
    Component.onDestruction: {
        root.persistState();
        if (api) api.clearBarTimer("pomodoro");
    }

    Timer {
        interval: 1000
        running: root.running
        repeat: true
        onTriggered: root.syncTickFromClock()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: root.fmtTime(root.remainingSecs)
                color: root.running ? root.pal.primary : root.pal.foreground
                font.family: root.pal.fontFamily
                font.pixelSize: root.isCompact ? 28 : 34
                font.bold: true
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                radius: root.radiusPill
                color: playM.containsMouse ? root.pal.primary : root.pal.surface_variant
                border.width: 1
                border.color: root.running ? root.pal.primary : root.pal.outline_variant
                Behavior on color { ColorAnimation { duration: 120 } }
                Text {
                    anchors.centerIn: parent
                    text: root.widgetApi ? root.widgetApi.icon(root.running ? "pause" : "play") : (root.running ? "||" : ">")
                    color: playM.containsMouse ? root.pal.on_primary : root.pal.foreground
                    font.family: root.widgetApi ? root.widgetApi.iconFontFor(root.running ? "pause" : "play") : root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(15) : 15)
                }
                MouseArea {
                    id: playM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleRunning()
                }
            }

            Rectangle {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: root.radiusControl
                color: skipM.containsMouse ? root.alpha(root.pal.foreground, 0.08) : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }
                Text {
                    anchors.centerIn: parent
                    text: root.widgetApi ? root.widgetApi.icon("skip-forward") : ">>"
                    color: root.pal.on_surface_variant
                    font.family: root.widgetApi ? root.widgetApi.iconFontFor("skip-forward") : root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(14) : 14)
                }
                MouseArea {
                    id: skipM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.completeCurrentPhase(true)
                }
            }

            Rectangle {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: root.radiusControl
                color: rstM.containsMouse ? root.alpha(root.pal.foreground, 0.08) : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }
                Text {
                    anchors.centerIn: parent
                    text: root.widgetApi ? root.widgetApi.icon("rotate-ccw") : "R"
                    color: root.pal.on_surface_variant
                    font.family: root.widgetApi ? root.widgetApi.iconFontFor("rotate-ccw") : root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(14) : 14)
                }
                MouseArea {
                    id: rstM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selectPreset(root.modeIdx, false)
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 6
            radius: root.radiusPill
            color: root.pal.surface_variant
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, 1 - (root.remainingSecs / Math.max(1, root.totalSecs))))
                height: parent.height
                radius: root.radiusPill
                color: root.modeIdx === 0 ? root.pal.primary : root.pal.success
                Behavior on width { NumberAnimation { duration: 250 } }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: root.presets
                delegate: Rectangle {
                    id: pBtn
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    radius: root.radiusControl
                    color: root.modeIdx === pBtn.index
                        ? root.alpha(root.pal.primary, pMouse.containsMouse ? 0.30 : 0.22)
                        : (pMouse.containsMouse ? root.alpha(root.pal.foreground, 0.10) : root.alpha(root.pal.surface_variant, 0.6))
                    border.width: 1
                    border.color: root.modeIdx === pBtn.index ? root.pal.primary : root.pal.outline_variant
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Text {
                        anchors.centerIn: parent
                        text: pBtn.modelData.label
                        color: root.modeIdx === pBtn.index ? root.pal.primary : root.pal.on_surface_variant
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                        font.bold: root.modeIdx === pBtn.index
                    }
                    MouseArea {
                        id: pMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.selectPreset(pBtn.index, false)
                    }
                }
            }
        }

        Text {
            visible: root.expanded || root.isTall
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: {
                const cyclePos = root.sessionsDone % root.longBreakInterval;
                const dots = "●".repeat(cyclePos) + "○".repeat(Math.max(0, root.longBreakInterval - cyclePos));
                const flags = [];
                if (root.autoStartBreak) flags.push("Auto-break");
                if (root.autoStartFocus) flags.push("Auto-focus");
                return "Cycle " + dots + (flags.length > 0 ? (" · " + flags.join(" · ")) : "");
            }
            color: root.pal.on_surface_variant
            font.family: root.pal.fontFamily
            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
        }
    }
}
