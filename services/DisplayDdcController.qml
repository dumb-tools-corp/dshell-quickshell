import QtQuick
import Quickshell
import Quickshell.Io
import "DisplayHelper.js" as DisplayHelper

// Optional external monitor DDC/CI brightness controller used by Display.qml.
Scope {
    id: ddc

    property bool available: false
    property var ddcMap: ({})          // monitorName -> { bus, percent }
    property var _ddcPending: ({})

    function refresh(hasExternal) {
        if (!hasExternal || ddcProbeProc.running) return;
        ddcProbeProc.running = true;
    }

    function _flushDdcQueue() {
        if (ddcSetProc.running) return;
        const keys = Object.keys(ddc._ddcPending || ({}));
        if (keys.length === 0) return;
        const bus = keys[0];
        const p = ddc._ddcPending[bus];
        const next = Object.assign({}, ddc._ddcPending);
        delete next[bus];
        ddc._ddcPending = next;
        ddcSetProc.command = ["ddcutil", "--bus", String(bus), "--noverify", "setvcp", "10", String(p)];
        ddcSetProc.running = true;
    }

    function setExternalBrightness(bus, percent) {
        const b = String(bus || "").trim();
        if (!b || !ddc.available) return;
        const p = Math.max(0, Math.min(100, Math.round(percent)));
        const next = Object.assign({}, ddc.ddcMap);
        for (const k in next) {
            if (next[k] && String(next[k].bus) === b) {
                next[k] = { bus: next[k].bus, percent: p };
            }
        }
        ddc.ddcMap = next;
        const q = Object.assign({}, ddc._ddcPending || ({}));
        q[b] = p;
        ddc._ddcPending = q;
        ddcDebounceTimer.restart();
    }

    Timer {
        id: ddcDebounceTimer
        interval: 150
        repeat: false
        onTriggered: ddc._flushDdcQueue()
    }

    Process {
        id: ddcSetProc
        onExited: ddc._flushDdcQueue()
    }

    Process {
        id: ddcProbeProc
        command: ["sh", "-c", DisplayHelper.DDC_PROBE_SCRIPT]
        stdout: StdioCollector {
            onStreamFinished: {
                const res = DisplayHelper.parseDdcProbeOutput(text);
                ddc.available = res.available;
                ddc.ddcMap = res.map;
            }
        }
    }
}
