import QtQuick
import Quickshell
import Quickshell.Io

// Bounded, zero-poll watcher for dsearch's events.jsonl. Owns the Process/Timer/FileView
// plumbing and reports raw output through outputCallback; the daemon parses it and owns
// the persisted byte/event offsets. All cooperation is via explicit properties/callbacks.
Scope {
    id: tail

    property string eventsPath: ""
    property string helperBin: ""
    property double byteOffset: -1
    property var outputCallback: null

    property bool _pending: false

    function schedule() {
        if (tailProc.running) {
            tail._pending = true;
            return;
        }
        tailProc.command = [
            tail.helperBin,
            "tail-jsonl",
            tail.eventsPath,
            String(tail.byteOffset)
        ];
        tailProc.running = true;
    }

    Process {
        id: tailProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (tail.outputCallback) tail.outputCallback(text);
            }
        }
        onExited: {
            if (tail._pending) {
                tail._pending = false;
                debounce.restart();
            }
        }
    }

    Timer {
        id: debounce
        interval: 150
        repeat: false
        onTriggered: tail.schedule()
    }

    FileView {
        path: tail.eventsPath
        watchChanges: true
        preload: false
        printErrors: false
        onFileChanged: debounce.restart()
    }

    Timer {
        id: initTimer
        interval: 400
        repeat: false
        running: true
        onTriggered: tail.schedule()
    }
}
