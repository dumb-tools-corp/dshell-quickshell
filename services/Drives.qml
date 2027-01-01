pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Shared removable-media service backed by a single direct `lsblk -J` invocation.
// Consumed by DrivesModule, DrivesPopup, and SettingsPopup without duplicate pollers.
Singleton {
    id: root

    property int driveCount: 0
    property var drives: []         // All removable partitions/disks for DrivesPopup
    property var mountedDrives: []  // Mounted non-root/boot removable partitions for SettingsPopup
    property bool loading: false
    property int _pollConsumers: 0

    function acquirePolling() {
        root._pollConsumers++;
        if (root._pollConsumers === 1 && !ShellState.screenLocked) {
            root.refresh();
        }
    }

    function releasePolling() {
        root._pollConsumers = Math.max(0, root._pollConsumers - 1);
    }

    function refresh() {
        if (scanProc.running) return;
        root.loading = true;
        scanTimeoutTimer.restart();
        scanProc.running = true;
    }

    function scheduleRefresh(delayMs) {
        delayedRefreshTimer.interval = Math.max(100, Math.round(Number(delayMs) || 900));
        delayedRefreshTimer.restart();
    }

    function _isRemovable(d) {
        return !!d && (d.rm === true || d.rm === 1 || d.rm === "1" || String(d.tran || "").toLowerCase() === "usb");
    }

    function _parseLsblk(raw) {
        try {
            const obj = JSON.parse(String(raw || "{}"));
            const devs = Array.isArray(obj.blockdevices) ? obj.blockdevices : [];
            let topCount = 0;
            const allOut = [];
            const mountedOut = [];

            for (let i = 0; i < devs.length; i++) {
                const d = devs[i];
                if (!root._isRemovable(d)) continue;
                topCount++;
                const model = String(d.model || d.name || "Removable Drive").trim();
                const parentPath = "/dev/" + String(d.kname || d.name);
                const kids = Array.isArray(d.children) ? d.children : [];
                if (kids.length > 0) {
                    for (let j = 0; j < kids.length; j++) {
                        const c = kids[j];
                        if (!c || !c.fstype) continue;
                        const mp = String(c.mountpoint || "");
                        allOut.push({
                            devPath: "/dev/" + String(c.kname || c.name),
                            parentDev: parentPath,
                            label: String(c.label || model),
                            model: model,
                            size: String(c.size || d.size || ""),
                            fstype: String(c.fstype || ""),
                            mountpoint: mp,
                            usePct: parseInt(String(c["fsuse%"] || "0").replace("%", ""), 10) || 0,
                            avail: String(c.fsavail || "")
                        });
                    }
                } else {
                    allOut.push({
                        devPath: parentPath,
                        parentDev: parentPath,
                        label: String(d.label || model),
                        model: model,
                        size: String(d.size || ""),
                        fstype: String(d.fstype || ""),
                        mountpoint: String(d.mountpoint || ""),
                        usePct: parseInt(String(d["fsuse%"] || "0").replace("%", ""), 10) || 0,
                        avail: String(d.fsavail || "")
                    });
                }
            }

            function walkMounted(list, parentRem) {
                for (let i = 0; i < list.length; i++) {
                    const d = list[i];
                    if (!d) continue;
                    const isRem = parentRem || root._isRemovable(d);
                    const mp = String(d.mountpoint || "");
                    if (isRem && mp.length > 0 && mp !== "/" && mp.indexOf("/boot") !== 0) {
                        mountedOut.push({
                            dev: "/dev/" + String(d.name || d.kname || ""),
                            parentDev: d.pkname ? ("/dev/" + String(d.pkname)) : ("/dev/" + String(d.name || d.kname || "")),
                            label: String(d.label || d.name || "Drive"),
                            mount: mp,
                            size: String(d.size || "")
                        });
                    }
                    if (Array.isArray(d.children)) walkMounted(d.children, isRem);
                }
            }
            walkMounted(devs, false);

            root.driveCount = topCount;
            root.drives = allOut;
            root.mountedDrives = mountedOut;
        } catch (e) {
            root.driveCount = 0;
            root.drives = [];
            root.mountedDrives = [];
        }
    }

    Timer {
        id: scanTimeoutTimer
        interval: 10000
        repeat: false
        onTriggered: {
            if (scanProc.running) {
                scanProc.running = false;
                root.loading = false;
            }
        }
    }

    Timer {
        id: delayedRefreshTimer
        interval: 900
        repeat: false
        onTriggered: root.refresh()
    }

    Timer {
        id: pollTimer
        interval: 8000
        running: root._pollConsumers > 0 && !ShellState.screenLocked
        repeat: true
        onTriggered: root.refresh()
    }

    Process {
        id: scanProc
        command: [
            "lsblk", "-J", "-o",
            "NAME,KNAME,PKNAME,LABEL,MODEL,SIZE,MOUNTPOINT,FSTYPE,RM,TRAN,FSUSE%,FSAVAIL,TYPE"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                root._parseLsblk(text);
            }
        }
        onExited: {
            scanTimeoutTimer.stop();
            root.loading = false;
        }
    }
}
