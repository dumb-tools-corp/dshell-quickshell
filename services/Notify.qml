pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import ".."

// One-line status feedback and dsearch daemon event notifications.
// When Config.nativeOsdEnabled is on, transient shell status messages route directly
// into the in-process native OsdOverlay pill (zero notify-send spawn, zero overlap,
// and no Notification Center clutter).
Singleton {
    function inferGlyphAndTone(msg) {
        const low = String(msg || "").toLowerCase();
        if (low.indexOf("fail") >= 0 || low.indexOf("error") >= 0 || low.indexOf("cancel") >= 0
            || low.indexOf("did not") >= 0 || low.indexOf("could not") >= 0 || low.indexOf("couldn't") >= 0
            || low.indexOf("unable") >= 0 || low.indexOf("not supported") >= 0 || low.indexOf("unsupported") >= 0
            || low.indexOf("rejected") >= 0) {
            return { glyph: "circle-alert", tone: "error" };
        }
        if (low.indexOf("power profile") >= 0 || low.indexOf("power saver") >= 0 || low.indexOf("performance") >= 0 || low.indexOf("balanced") >= 0) {
            if (low.indexOf("performance") >= 0) return { glyph: "zap", tone: "error" };
            if (low.indexOf("saver") >= 0) return { glyph: "leaf", tone: "success" };
            return { glyph: "battery", tone: "primary" };
        }
        if (low.indexOf("battery") >= 0 || low.indexOf("charge") >= 0 || low.indexOf("top-up") >= 0 || low.indexOf("topping") >= 0) {
            return { glyph: "battery", tone: "success" };
        }
        if (low.indexOf("copied") >= 0 || low.indexOf("clipboard") >= 0) {
            return { glyph: "clipboard-check", tone: "primary" };
        }
        if (low.indexOf("output:") >= 0 || low.indexOf("volume") >= 0 || low.indexOf("audio") >= 0) {
            return { glyph: "volume-2", tone: "primary" };
        }
        if (low.indexOf("bluetooth") >= 0 || low.indexOf("pair") >= 0) {
            return { glyph: "bluetooth", tone: "primary" };
        }
        if (low.indexOf("wi-fi") >= 0 || low.indexOf("wifi") >= 0 || low.indexOf("vpn") >= 0 || low.indexOf("hotspot") >= 0) {
            return { glyph: "wifi-high", tone: "primary" };
        }
        if (low.indexOf("stack") >= 0) {
            return { glyph: "layers", tone: "primary" };
        }
        if (low.indexOf("undo") >= 0 || low.indexOf("redo") >= 0 || low.indexOf("revert") >= 0 || low.indexOf("reset") >= 0) {
            return { glyph: "undo-2", tone: "warning" };
        }
        if (low.indexOf("folder") >= 0 || low.indexOf("pinned") >= 0 || low.indexOf("unpin") >= 0) {
            return { glyph: "folder", tone: "primary" };
        }
        if (low.indexOf("focus") >= 0 || low.indexOf("timer") >= 0 || low.indexOf("pomodoro") >= 0) {
            return { glyph: "hourglass", tone: "primary" };
        }
        if (low.indexOf("night") >= 0 || low.indexOf("presentation") >= 0) {
            return { glyph: "moon", tone: "warning" };
        }
        if (low.indexOf("sync") >= 0 || low.indexOf("reload") >= 0 || low.indexOf("index") >= 0) {
            return { glyph: "refresh-cw", tone: "primary" };
        }
        if (low.indexOf("removed") >= 0 || low.indexOf("deleted") >= 0 || low.indexOf("cleared") >= 0) {
            return { glyph: "trash-2", tone: "warning" };
        }
        return { glyph: "check", tone: "primary" };
    }

    function status(message) {
        if (!message) return;
        const msg = String(message);
        const meta = inferGlyphAndTone(msg);
        if (Config.nativeOsdEnabled) {
            ShellState.osdRequested(meta.glyph, msg, -1, meta.tone);
            return;
        }
        const nd = ShellState.notificationDaemon;
        if (nd && typeof nd.upsertLocal === "function") {
            nd.upsertLocal({
                key: "dshell-status",
                appName: "Quickshell",
                summary: msg,
                body: "",
                glyph: meta.glyph,
                urgency: NotificationUrgency.Low,
                timeout: 2000,
                transient: true
            });
            return;
        }
        Quickshell.execDetached([
            "notify-send", "--app-name=Quickshell", "--expire-time=2000", "--", msg
        ]);
    }

    function send(summary, body, opts) {
        const sum = String(summary || "").trim();
        const b = String(body || "").trim();
        if (!sum && !b) return;
        const o = (opts && typeof opts === "object") ? opts : ({});
        const nd = ShellState.notificationDaemon;
        if (nd && typeof nd.upsertLocal === "function") {
            let urg = NotificationUrgency.Normal;
            if (o.urgency !== undefined && o.urgency !== null) {
                if (typeof o.urgency === "string") {
                    const u = o.urgency.toLowerCase();
                    if (u === "low") urg = NotificationUrgency.Low;
                    else if (u === "critical") urg = NotificationUrgency.Critical;
                    else urg = NotificationUrgency.Normal;
                } else {
                    urg = Math.round(Number(o.urgency));
                }
            }
            const inferred = inferGlyphAndTone(sum + " " + b);
            const spec = {
                key: String(o.key || ""),
                appName: String(o.appName || "Quickshell"),
                summary: sum || b,
                body: sum ? b : "",
                icon: String(o.icon || ""),
                glyph: String(o.glyph || inferred.glyph || "bell"),
                urgency: urg,
                value: -1,
                timeout: (o.timeout !== undefined && o.timeout !== null) ? Number(o.timeout) : 6000,
                bypassDnd: !!o.bypassDnd
            };
            if (Array.isArray(o.actions)) spec.actions = o.actions;
            if (typeof o.onAction === "function") spec.onAction = o.onAction;
            if (typeof o.onDismiss === "function") spec.onDismiss = o.onDismiss;
            if (typeof o.onExpire === "function") spec.onExpire = o.onExpire;
            nd.upsertLocal(spec);
            return;
        }
        status(sum && b ? (sum + " — " + b) : (sum || b));
    }

    function dsearch(title, body, urgency, syncKey) {
        if (!title && !body) return;
        const urg = (urgency === "critical" || urgency === "low") ? urgency : "normal";
        const nd = ShellState.notificationDaemon;
        if (nd && typeof nd.upsertLocal === "function") {
            const urgEnum = urg === "critical" ? NotificationUrgency.Critical
                          : (urg === "low" ? NotificationUrgency.Low : NotificationUrgency.Normal);
            const sum = String(title || "dsearch");
            const b = String(body || "");
            const low = (sum + " " + b).toLowerCase();
            const glyph = low.indexOf("inotify") >= 0 ? "bell"
                        : (low.indexOf("browser") >= 0 || low.indexOf("conversation") >= 0) ? "globe"
                        : "search";
            nd.upsertLocal({
                key: String(syncKey || ""),
                appName: "dsearch",
                summary: sum,
                body: b,
                glyph: glyph,
                urgency: urgEnum,
                timeout: urg === "critical" ? 0 : (urg === "low" ? 2600 : 4500),
                recordHistory: true
            });
            return;
        }
        const args = [
            "notify-send",
            "--app-name=dsearch",
            "--urgency=" + urg,
            "--expire-time=" + (urg === "critical" ? "0" : (urg === "low" ? "2600" : "4500"))
        ];
        if (syncKey) {
            args.push("-h", "string:x-canonical-private-synchronous:" + String(syncKey));
        }
        args.push("--", String(title || "dsearch"));
        if (body) args.push(String(body));
        Quickshell.execDetached(args);
    }
}
