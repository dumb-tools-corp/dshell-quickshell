import QtQuick
import Quickshell.Io
import ".."

// Native folder picker & external widget package installer helper for WidgetsView.
Item {
    id: installer

    property string _pickerTarget: ""
    readonly property bool installing: installWidgetProc.running

    signal schemaPathPicked(string key, string path)
    signal widgetInstalled(string widgetId, string widgetName)

    function openFolderPicker(target, title, acceptLabel, single, currentPath) {
        if (nativeFolderProc.running) return;
        installer._pickerTarget = target;
        const cmd = [Config.helperBin, "pick-folder"];
        if (single) cmd.push("--single");
        if (title) { cmd.push("--title"); cmd.push(title); }
        if (acceptLabel) { cmd.push("--accept"); cmd.push(acceptLabel); }
        const cur = Config.expandHome(String(currentPath || "").trim());
        if (cur.length > 0) { cmd.push("--current"); cmd.push(cur); }
        ShellState.nativePickerActive = true;
        nativeFolderProc.command = cmd;
        nativeFolderProc.running = true;
    }

    Process {
        id: nativeFolderProc
        stdout: StdioCollector {
            onStreamFinished: {
                ShellState.nativePickerActive = false;
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    const paths = Array.isArray(obj.paths) ? obj.paths : [];
                    if (paths.length === 0) return;
                    if (installer._pickerTarget === "installWidget") {
                        const chosen = String(paths[0] || "").trim();
                        if (chosen.length > 0 && !installWidgetProc.running) {
                            installWidgetProc.command = [Config.helperBin, "widget", "register", chosen, "--no-notify"];
                            installWidgetProc.running = true;
                        }
                    } else if (installer._pickerTarget.indexOf("schema:") === 0) {
                        const skey = installer._pickerTarget.slice(7);
                        const chosen = Config.tildePath(String(paths[0]));
                        installer.schemaPathPicked(skey, chosen);
                    }
                } catch (e) {}
            }
        }
        onExited: ShellState.nativePickerActive = false
    }

    Process {
        id: installWidgetProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    if (obj && obj.ok && obj.widget) {
                        const wid = String(obj.widget.id || "");
                        const wname = String(obj.widget.name || wid || "Widget");
                        WidgetRegistry.refresh();
                        installer.widgetInstalled(wid, wname);
                        Notify.status("Installed widget: " + wname);
                        if (wid && (obj.widget.status === "pending" || obj.widget.status === "needs_review")) {
                            WidgetRegistry.requestReview(wid);
                        }
                    } else {
                        const err = (obj && obj.error) ? String(obj.error) : "Invalid widget package (missing manifest.json)";
                        Notify.status("Install failed: " + err);
                    }
                } catch (e) {
                    Notify.status("Install failed: invalid manifest or package directory");
                }
            }
        }
    }

    Component.onDestruction: {
        if (nativeFolderProc.running) ShellState.nativePickerActive = false;
    }
}
