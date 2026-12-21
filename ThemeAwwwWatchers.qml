import QtQuick
import Quickshell
import Quickshell.Io

// Centralized per-output awww cache watcher shared by Theme, Bar, and DesktopFolderContrast.
Variants {
    id: watchers

    property var theme: null
    model: Quickshell.screens

    Scope {
        id: screenWatch
        required property var modelData
        readonly property string screenName: modelData ? String(modelData.name || "") : ""
        property string cachePath: ""

        Process {
            id: finder
            command: [
                Config.helperBin,
                "wallpaper-contrast",
                "--cache-file",
                screenWatch.screenName
            ]
            stdout: StdioCollector {
                onStreamFinished: {
                    const p = String(text || "").trim();
                    if (p.length > 0 && p !== screenWatch.cachePath) {
                        screenWatch.cachePath = p;
                        if (watchers.theme && screenWatch.screenName === watchers.theme.primaryScreenName) {
                            watchers.theme.awwwCachePath = p;
                        }
                    }
                }
            }
        }

        FileView {
            id: cacheFile
            path: screenWatch.cachePath
            watchChanges: screenWatch.cachePath.length > 0
            printErrors: false
            property bool _fromChangeEvent: false
            onFileChanged: {
                cacheFile._fromChangeEvent = true;
                reload();
            }
            onLoaded: {
                const fromChange = cacheFile._fromChangeEvent;
                cacheFile._fromChangeEvent = false;
                const raw = String(text() || "");
                const m = raw.match(/\/[^\x00-\x1f\x7f]+/);
                if (watchers.theme) {
                    watchers.theme._recordOutputWallpaper(screenWatch.screenName, (m && m[0]) ? m[0].trim() : "", fromChange);
                }
            }
        }

        Connections {
            target: watchers.theme
            function onAwwwReloadRequested() {
                if (cacheFile.path.length > 0) cacheFile.reload();
                else if (screenWatch.screenName.length > 0 && !finder.running) finder.running = true;
            }
        }

        Component.onCompleted: {
            if (screenWatch.screenName.length > 0) finder.running = true;
        }
    }
}
