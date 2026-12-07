import QtQuick
import Quickshell
import Quickshell.Io

// Coalescing single-slot atomic file writer backed by `dshell-ctl atomic-write`.
// Serializes rapid saves while guaranteeing the latest payload is always flushed.
QtObject {
    id: writer

    property string helperBin: Quickshell.env("HOME") + "/.local/bin/dshell-ctl"
    property string targetPath: ""
    property string label: ""
    readonly property bool busy: _proc.running

    property string _activePayload: ""
    property string _queuedPayload: ""
    property bool _hasQueued: false

    signal finished(bool ok, int exitCode)

    function write(payload) {
        if (!writer.targetPath) return;
        const text = String(payload === undefined || payload === null ? "" : payload);
        if (_proc.running) {
            writer._queuedPayload = text;
            writer._hasQueued = true;
            return;
        }
        writer._activePayload = text;
        _proc.stdinEnabled = true;
        _proc.running = true;
    }

    property Process _proc: Process {
        command: [writer.helperBin, "atomic-write", writer.targetPath]
        stdinEnabled: true
        onStarted: {
            _proc.write(writer._activePayload);
            _proc.stdinEnabled = false;
        }
        onExited: function (exitCode) {
            if (exitCode !== 0 && writer.label.length > 0) {
                console.warn(writer.label + ": atomic_write failed with exit", exitCode);
            }
            writer.finished(exitCode === 0, exitCode);
            if (writer._hasQueued) {
                writer._hasQueued = false;
                writer._activePayload = writer._queuedPayload;
                writer._queuedPayload = "";
                _proc.stdinEnabled = true;
                _proc.running = true;
            }
        }
    }
}
