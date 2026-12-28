import QtQuick
import ".."

// Reusable sustained-hover dwell controller: flips `ready` to true only after
// staying continuously hovered on the same `targetKey` for `delayMs`, canceling
// immediately when hover ends, eligibility drops, or the pointer moves to a new key.
QtObject {
    id: ctrl

    property bool active: false
    property string targetKey: ""
    property int delayMs: UxTokens.previewHoverDelayMs
    property bool ready: false
    property string _pendingKey: ""

    readonly property Timer _timer: Timer {
        interval: Math.max(0, ctrl.delayMs)
        repeat: false
        onTriggered: {
            if (ctrl.active && ctrl.targetKey.length > 0 && ctrl.targetKey === ctrl._pendingKey) {
                ctrl.ready = true;
            }
        }
    }

    function sync() {
        if (!ctrl.active || ctrl.targetKey.length === 0) {
            ctrl._timer.stop();
            ctrl.ready = false;
            ctrl._pendingKey = "";
            return;
        }
        if (ctrl.targetKey !== ctrl._pendingKey) {
            ctrl._pendingKey = ctrl.targetKey;
            ctrl.ready = false;
            ctrl._timer.restart();
        } else if (!ctrl.ready && !ctrl._timer.running) {
            ctrl._timer.restart();
        }
    }

    onActiveChanged: sync()
    onTargetKeyChanged: sync()
    onDelayMsChanged: if (ctrl._timer.running) ctrl._timer.restart()
}
