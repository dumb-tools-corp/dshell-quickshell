import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Per-monitor wallpaper contrast sampler & awww cache watcher for desktop folder labels
// (extracted from Desktop.qml).
Item {
    id: sampler
    visible: false
    required property var desktop
    required property var folderRepeater
    property string screenName: ""

    property var folderContrast: ({})
    property string _lastFolderContrastSig: ""
    property bool _pendingFolderContrast: false

    function entryFor(fid) {
        const m = sampler.folderContrast;
        return (m && m[fid]) ? m[fid] : null;
    }

    function schedule(force) {
        if (force) sampler._pendingFolderContrast = true;
        folderContrastDebounce.restart();
    }

    function sample(force) {
        if (!desktop || !folderRepeater) return;
        if (!Config.desktopWidgetsEnabled || !Config.folderSmartContrast || desktop.width < 120 || desktop.height < 120) return;
        const regs = [];
        for (let j = 0; j < folderRepeater.count; j++) {
            const fc = folderRepeater.itemAt(j);
            if (!fc || !fc.visible) continue;
            regs.push({
                id: String(fc.folderId),
                x: Math.max(0, Math.round(fc.x + 5)),
                y: Math.max(0, Math.round(fc.y + 66)),
                w: Math.max(20, Math.round(fc.width - 10)),
                h: 24
            });
        }
        if (regs.length === 0) return;

        const sigParts = [];
        for (let i = 0; i < regs.length; i++) {
            const r = regs[i];
            sigParts.push(r.id + ":" + Math.round(r.x / 8) + "," + Math.round(r.y / 8));
        }
        const sig = sampler.screenName + "|" + Theme.wallpaperRevision + "|" + Theme.outputWallpaperRevision(sampler.screenName) + "|" + sigParts.join(";");
        if (!force && sig === sampler._lastFolderContrastSig) return;

        if (folderContrastProc.running) {
            sampler._pendingFolderContrast = true;
            return;
        }
        sampler._lastFolderContrastSig = sig;
        sampler._pendingFolderContrast = false;

        const payload = {
            monitor: sampler.screenName,
            screenW: Math.round(desktop.width),
            screenH: Math.round(desktop.height),
            regions: regs
        };
        folderContrastProc.command = [
            Config.helperBin,
            "wallpaper-contrast",
            "--spec", JSON.stringify(payload)
        ];
        folderContrastProc.running = true;
    }

    Process {
        id: folderContrastProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const res = JSON.parse(text);
                    if (res && res.ok && res.regions) {
                        sampler.folderContrast = res.regions;
                    }
                } catch (e) {}
                if (sampler._pendingFolderContrast) {
                    folderContrastDebounce.restart();
                }
            }
        }
    }

    Timer {
        id: folderContrastDebounce
        interval: 150
        repeat: false
        onTriggered: sampler.sample(sampler._pendingFolderContrast)
    }

    Connections {
        target: Theme
        function onWallpaperRevisionChanged() { sampler.schedule(true); }
        function onOutputWallpaperChanged(outputName) {
            if (outputName === sampler.screenName) sampler.schedule(true);
        }
        function onLastTextChanged() { sampler.schedule(true); }
        function onModeChanged() { sampler.schedule(true); }
    }

    Connections {
        target: Config
        function onFolderSmartContrastChanged() {
            if (Config.folderSmartContrast) sampler.schedule(true);
        }
    }

    Component.onCompleted: {
        schedule(true);
    }
}
