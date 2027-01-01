import QtQuick
import Quickshell
import Quickshell.Io

// Coalescing single-slot atomic file writer backed by `dctl atomic-write`.
// Serializes rapid saves while guaranteeing the latest payload is always flushed.
QtObject {
    id: writer

    // Default fallback without importing Config (AtomicFileWriter is instantiated inside Config & RuntimeState).
    property string helperBin: Quickshell.env("HOME") + "/.local/bin/dctl"
    property string targetPath: ""
    property string label: ""
    readonly property bool busy: _proc.running

    property string _activePayload: ""
    property string _queuedPayload: ""
    property bool _hasQueued: false
    property bool _draining: false

    signal finished(bool ok, int exitCode)

    function _startNext() {
        if (_proc.running || !writer._hasQueued) return;
        writer._hasQueued = false;
        writer._activePayload = writer._queuedPayload;
        writer._queuedPayload = "";
        _proc.stdinEnabled = true;
        _proc.running = true;
    }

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
            writer._draining = true;
            if (exitCode !== 0 && writer.label.length > 0) {
                console.warn(writer.label + ": atomic_write failed with exit", exitCode);
            }
            writer.finished(exitCode === 0, exitCode);
            writer._startNext();
            writer._draining = false;
        }
        onRunningChanged: {
            if (!running && !writer._draining && writer._hasQueued) {
                Qt.callLater(writer._startNext);
            }
        }
    }
}
