import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import ".."

// Minimal top-bar Keyboard Layout (XKB) indicator + 1-click layout switcher with OSD feedback.
// Also probes optional Fcitx5 / IBus input methods (only when installed) and shows an IME badge.
// Left-click: cycle layout · Right-click: accent picker · Middle-click: on-screen keyboard.
Item {
    id: root

    property var parentBar: null
    property color fgColor: Theme.foreground
    property color hoverColor: Theme.alpha(Theme.foreground, 0.1)

    property string activeLayoutName: ""
    property string shortCode: "US"
    property bool hovered: false

    property string imeBackend: ""
    property string imeEngine: ""
    property string imeBadge: ""

    readonly property string tooltipText: {
        let t = "Keyboard layout: " + (root.activeLayoutName.length > 0 ? root.activeLayoutName : root.shortCode);
        if (root.imeEngine.length > 0) {
            const label = root.imeBackend === "fcitx5" ? "Fcitx5" : "IBus";
            t += " · IME: " + root.imeEngine + " (" + label + ")";
        }
        t += " · Left-click: cycle layout · Right-click: accent picker · Middle-click: on-screen keyboard";
        return t;
    }

    implicitWidth: Math.max(26, contentRow.implicitWidth + 10)
    implicitHeight: Theme.barHeight
    width: implicitWidth
    height: implicitHeight
    Accessible.role: Accessible.Button
    Accessible.name: root.tooltipText
    Accessible.description: root.tooltipText

    function computeCode(name) {
        const s = String(name || "").trim();
        if (!s) return String(HyprSettings.kbLayout || "us").split(",")[0].trim().slice(0, 2).toUpperCase() || "US";
        const m = s.match(/\(([A-Za-z]{2,3})\)/);
        if (m) return m[1].toUpperCase();
        const low = s.toLowerCase();
        if (low.indexOf("english (uk)") >= 0 || low.indexOf("british") >= 0) return "GB";
        if (low.indexOf("english") >= 0) return "US";
        if (low.indexOf("german") >= 0) return "DE";
        if (low.indexOf("french") >= 0) return "FR";
        if (low.indexOf("spanish") >= 0) return "ES";
        if (low.indexOf("portuguese") >= 0) return "PT";
        if (low.indexOf("russian") >= 0) return "RU";
        if (low.indexOf("japanese") >= 0) return "JP";
        if (low.indexOf("korean") >= 0) return "KR";
        if (low.indexOf("arabic") >= 0) return "AR";
        return s.slice(0, 2).toUpperCase();
    }

    function computeImeBadge(engine, backend) {
        const s = String(engine || "").trim();
        if (s.length === 0) return "";
        const low = s.toLowerCase();
        const fallback = backend === "fcitx5" ? "FC" : "IB";
        if (low === "keyboard-us" || low === "us" || low === "xkb:us::eng" || low === "keyboard" || low === "default")
            return fallback;
        const clean = s.replace(/^.*:/, "").replace(/[^A-Za-z0-9]+/g, " ").trim();
        if (clean.length === 0) return fallback;
        const parts = clean.split(/\s+/);
        if (parts.length > 1) return (parts[0].charAt(0) + parts[1].charAt(0)).toUpperCase();
        return clean.slice(0, 3).toUpperCase();
    }

    function refreshLayout() {
        if (!devProc.running) devProc.running = true;
    }

    function refreshIme() {
        if (!imeProc.running) imeProc.running = true;
    }

    function cycleLayout() {
        Quickshell.execDetached(["hyprctl", "switchxkblayout", "current", "next"]);
    }

    Process {
        id: devProc
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(text || "{}");
                    const kbs = Array.isArray(obj.keyboards) ? obj.keyboards : [];
                    for (let i = 0; i < kbs.length; i++) {
                        if (kbs[i] && kbs[i].main && kbs[i].active_keymap) {
                            root.activeLayoutName = String(kbs[i].active_keymap);
                            root.shortCode = root.computeCode(root.activeLayoutName);
                            return;
                        }
                    }
                    if (kbs.length > 0 && kbs[0] && kbs[0].active_keymap) {
                        root.activeLayoutName = String(kbs[0].active_keymap);
                        root.shortCode = root.computeCode(kbs[0].active_keymap);
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: imeProc
        command: [
            "sh", "-c",
            "f=''; i=''; " +
            "if command -v fcitx5-remote >/dev/null 2>&1; then f=$(fcitx5-remote -n 2>/dev/null || true); fi; " +
            "if command -v ibus >/dev/null 2>&1; then i=$(ibus engine 2>/dev/null || true); fi; " +
            "printf 'F%s\\nI%s\\n' \"$f\" \"$i\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").split("\n");
                let f = "";
                let i = "";
                for (let n = 0; n < lines.length; n++) {
                    const ln = String(lines[n]);
                    if (ln.charAt(0) === "F") f = ln.slice(1).trim();
                    else if (ln.charAt(0) === "I") i = ln.slice(1).trim();
                }
                if (f.length > 0) {
                    root.imeBackend = "fcitx5";
                    root.imeEngine = f;
                } else if (i.length > 0) {
                    root.imeBackend = "ibus";
                    root.imeEngine = i;
                } else {
                    root.imeBackend = "";
                    root.imeEngine = "";
                }
                root.imeBadge = root.computeImeBadge(root.imeEngine, root.imeBackend);
            }
        }
    }

    Timer {
        interval: 4000
        running: true
        repeat: true
        onTriggered: root.refreshIme()
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!event || String(event.name || "") !== "activelayout") return;
            const raw = String(event.data || "");
            const comma = raw.indexOf(",");
            const layoutName = comma >= 0 ? raw.slice(comma + 1).trim() : raw.trim();
            if (layoutName.length > 0) {
                root.activeLayoutName = layoutName;
                root.shortCode = root.computeCode(layoutName);
                if (Config.nativeOsdEnabled) {
                    ShellState.osdRequested("keyboard", "Layout · " + root.shortCode, -1, "primary");
                }
            }
        }
    }

    Component.onCompleted: {
        refreshLayout();
        refreshIme();
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.moduleRadius
        color: root.hovered ? root.hoverColor : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 3

        Text {
            id: lbl
            anchors.verticalCenter: parent.verticalCenter
            text: root.shortCode
            color: root.fgColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
            font.letterSpacing: 0.6
        }

        Rectangle {
            visible: root.imeBadge.length > 0
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: imeTxt.implicitWidth + 6
            height: 12
            radius: Theme.controlRadius
            color: Theme.alpha(Theme.primary, 0.16)
            border.width: 1
            border.color: Theme.alpha(Theme.primary, 0.45)

            Text {
                id: imeTxt
                anchors.centerIn: parent
                text: root.imeBadge
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(7)
                font.bold: true
                font.letterSpacing: 0.4
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onEntered: {
            root.hovered = true;
            root.refreshIme();
        }
        onExited: root.hovered = false
        onClicked: (m) => {
            if (m.button === Qt.RightButton) {
                Quickshell.execDetached(["quickshell", "ipc", "call", "accent", "toggle"]);
            } else if (m.button === Qt.MiddleButton) {
                Quickshell.execDetached(["quickshell", "ipc", "call", "osk", "toggle"]);
            } else {
                root.cycleLayout();
            }
        }
    }
}
