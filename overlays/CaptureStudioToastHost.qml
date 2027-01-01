import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Owns the post-capture toast lifecycle and its optional trash integration.
Scope {
    id: host
    required property var studio

    property bool hasGioTrash: false
    property bool gioChecked: false
    property bool deleteConfirmArmed: false

    Process {
        id: gioCheckProc
        command: ["sh", "-c", "command -v gio >/dev/null 2>&1 && echo 1 || echo 0"]
        stdout: StdioCollector {
            onStreamFinished: {
                host.hasGioTrash = (String(text || "").trim() === "1");
                host.gioChecked = true;
            }
        }
    }

    Timer {
        id: deleteConfirmResetTimer
        interval: 4000
        repeat: false
        onTriggered: host.deleteConfirmArmed = false
    }

    Connections {
        target: host.studio
        function onToastVisibleChanged() {
            host.deleteConfirmArmed = false;
            deleteConfirmResetTimer.stop();
            if (host.studio.toastVisible && !host.gioChecked && !gioCheckProc.running) {
                gioCheckProc.running = true;
            }
        }
        function onToastPathChanged() {
            host.deleteConfirmArmed = false;
            deleteConfirmResetTimer.stop();
        }
    }

    LazyLoader {
        id: toastLoader
        active: host.studio.toastVisible

        CapturePostToast {
            targetScreen: host.studio.targetScreen
            toastKind: host.studio.toastKind
            toastPath: host.studio.toastPath
            toastThumbPath: host.studio.toastThumbPath
            toastSubtitle: host.studio.toastSubtitle
            toastSeq: host.studio.toastSeq
            gifConverting: host.studio.gifConverting
            deleteConfirmArmed: host.deleteConfirmArmed
            onHoverChanged: (hov) => {
                host.studio.toastHovered = hov;
                if (hov) host.studio.pauseToastAutoHide();
                else if (host.studio.toastVisible) host.studio.restartToastAutoHide();
            }
            onDismissed: host.studio.toastVisible = false
            onPreviewClicked: {
                if (host.studio.toastKind === "image" || host.studio.toastKind === "scroll") {
                    host.studio.openEditor(host.studio.toastPath);
                } else {
                    Quickshell.execDetached(["xdg-open", host.studio.toastPath]);
                }
            }
            onActionRequested: (a) => {
                if (a === "edit") host.studio.openEditor(host.studio.toastPath);
                else if (a === "pin") host.studio.pinImage(host.studio.toastPath);
                else if (a === "ocr") host.studio.runOcr(host.studio.toastPath);
                else if (a === "copy") host.studio.copyImageToClipboard(host.studio.toastPath);
                else if (a === "copy_path") {
                    Quickshell.execDetached(["wl-copy", "--", host.studio.toastPath]);
                    Notify.status("Copied path to clipboard");
                }
                else if (a === "open") { host.studio.toastVisible = false; Quickshell.execDetached(["xdg-open", host.studio.toastPath]); }
                else if (a === "gif") { host.studio.convertVideoToGif(host.studio.toastPath); }
                else if (a === "folder") {
                    host.studio.toastVisible = false;
                    const dir = host.studio.toastPath.replace(/\/[^\/]+$/, "");
                    Quickshell.execDetached(["xdg-open", dir]);
                } else if (a === "delete") {
                    if (host.hasGioTrash) {
                        Quickshell.execDetached(["gio", "trash", "--", host.studio.toastPath]);
                        host.studio.toastVisible = false;
                        Notify.status("Moved capture to Trash");
                    } else if (!host.deleteConfirmArmed) {
                        host.deleteConfirmArmed = true;
                        deleteConfirmResetTimer.restart();
                        host.studio.restartToastAutoHide();
                    } else {
                        host.deleteConfirmArmed = false;
                        deleteConfirmResetTimer.stop();
                        Quickshell.execDetached(["rm", "-f", "--", host.studio.toastPath]);
                        host.studio.toastVisible = false;
                        Notify.status("Deleted capture");
                    }
                }
            }
        }
    }
}
