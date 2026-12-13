import QtQuick
import Quickshell
import Quickshell.Io

// Automatic sync of theme tokens, settings, wallpaper, and avatar to /var/lib/sddm-quickshell
// (group-writable by wheel; no sudo needed) so the SDDM login screen always matches LockScreen.qml.
Item {
    id: sync

    property var theme: null
    property bool _pending: false

    Timer {
        id: syncTimer
        interval: 450
        repeat: false
        onTriggered: sync.runSync()
    }

    function schedule() {
        syncTimer.restart();
    }

    function _hexColor(c, fallback) {
        const s = String(c || "").trim();
        if (/^#[0-9a-fA-F]{6}$/.test(s)) return s;
        if (/^#[0-9a-fA-F]{8}$/.test(s)) return "#" + s.slice(3);
        return fallback || "#000000";
    }

    function runSync() {
        if (!sync.theme) return;
        if (sddmSyncProc.running) {
            sync._pending = true;
            return;
        }
        const t = sync.theme;
        const confLines = [
            "[General]",
            "background=/var/lib/sddm-quickshell/wallpaper",
            "avatar=/var/lib/sddm-quickshell/face",
            "fontFamily=" + String(Config.fontFamily || "JetBrainsMono Nerd Font"),
            "fontScale=" + String(Number(Config.fontScale || 1.0).toFixed(2)),
            "cornerRadius=" + String(Math.round(Number(Config.cornerRadius || 0))),
            "lockScreenAllowPowerActions=" + ((Config.lockScreenAllowPowerActions !== false) ? "true" : "false"),
            "mode=" + String(t.mode || "dark"),
            "inspiration=" + String(t.inspiration || "vercel-black"),
            "colorBackground=" + _hexColor(t.background, "#050505"),
            "colorForeground=" + _hexColor(t.foreground, "#ededed"),
            "colorSurface=" + _hexColor(t.surface, "#0a0a0a"),
            "colorOnSurface=" + _hexColor(t.on_surface, "#fafafa"),
            "colorSurfaceVariant=" + _hexColor(t.surface_variant, "#141414"),
            "colorOnSurfaceVariant=" + _hexColor(t.on_surface_variant, "#a1a1aa"),
            "colorPrimary=" + _hexColor(t.primary, "#4688df"),
            "colorOnPrimary=" + _hexColor(t.on_primary, "#fafafa"),
            "colorSecondary=" + _hexColor(t.secondary, "#df8957"),
            "colorOutline=" + _hexColor(t.outline, "#52525b"),
            "colorOutlineVariant=" + _hexColor(t.outline_variant, "#262626"),
            "colorError=" + _hexColor(t.error, "#eb413a"),
            "colorOnError=" + _hexColor(t.on_error, "#fafafa"),
            "colorWarning=" + _hexColor(t.warning, "#f2a420"),
            "colorOnWarning=" + _hexColor(t.on_warning, "#050505"),
            "colorSuccess=" + _hexColor(t.success, "#2ab94d")
        ];
        const confPayload = confLines.join("\n") + "\n";
        const wpPath = String(t.activeWallpaperPath || "").trim();
        const script =
            "DIR=/var/lib/sddm-quickshell; " +
            "if [ ! -d \"$DIR\" ] || [ ! -w \"$DIR\" ]; then exit 0; fi; " +
            "printf '%s' \"$1\" > \"$DIR/theme.conf.tmp\" && chmod 664 \"$DIR/theme.conf.tmp\" && mv -f \"$DIR/theme.conf.tmp\" \"$DIR/theme.conf\"; " +
            "if [ -n \"$2\" ] && [ -f \"$2\" ]; then " +
            "  if [ ! -f \"$DIR/wallpaper\" ] || ! cmp -s \"$2\" \"$DIR/wallpaper\"; then " +
            "    cp -f \"$2\" \"$DIR/wallpaper.tmp\" && chmod 664 \"$DIR/wallpaper.tmp\" && mv -f \"$DIR/wallpaper.tmp\" \"$DIR/wallpaper\"; " +
            "  fi; " +
            "fi; " +
            "if [ -f \"$HOME/.face\" ]; then " +
            "  if [ ! -f \"$DIR/face\" ] || ! cmp -s \"$HOME/.face\" \"$DIR/face\"; then " +
            "    cp -f \"$HOME/.face\" \"$DIR/face.tmp\" && chmod 664 \"$DIR/face.tmp\" && mv -f \"$DIR/face.tmp\" \"$DIR/face\"; " +
            "  fi; " +
            "fi";
        sddmSyncProc.command = ["sh", "-c", script, "_", confPayload, wpPath];
        sddmSyncProc.running = true;
    }

    Process {
        id: sddmSyncProc
        onExited: {
            if (sync._pending) {
                sync._pending = false;
                syncTimer.restart();
            }
        }
    }

    Connections {
        target: Config
        function onFontFamilyChanged() { sync.schedule(); }
        function onFontScaleChanged() { sync.schedule(); }
        function onCornerRadiusChanged() { sync.schedule(); }
        function onLockScreenAllowPowerActionsChanged() { sync.schedule(); }
    }
}
