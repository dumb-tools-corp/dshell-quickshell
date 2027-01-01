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

    function _cleanIniVal(v, fallback) {
        const s = String(v === undefined || v === null ? "" : v).replace(/[\r\n]+/g, " ").trim();
        return s.length > 0 ? s : String(fallback || "");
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
            "avatar=/var/lib/sddm-quickshell/face.png",
            "iconFont=/var/lib/sddm-quickshell/lucide.ttf",
            "fontFamily=" + _cleanIniVal(Config.fontFamily, "JetBrainsMono Nerd Font"),
            "fontScale=" + String(Number(Config.fontScale || 1.0).toFixed(2)),
            "cornerRadius=" + String(Math.round(Number(Theme.windowRounding || 0))),
            "highContrast=" + (Config.highContrast ? "true" : "false"),
            "lockScreenAllowPowerActions=" + ((Config.lockScreenAllowPowerActions !== false) ? "true" : "false"),
            "mode=" + _cleanIniVal(t.mode, "dark"),
            "inspiration=" + _cleanIniVal(t.inspiration, "vercel-black"),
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
            "set -u; DIR=/var/lib/sddm-quickshell; " +
            "if [ ! -d \"$DIR\" ] || [ ! -w \"$DIR\" ]; then exit 0; fi; " +
            "TMP_ACTIVE=''; cleanup() { [ -n \"$TMP_ACTIVE\" ] && rm -f -- \"$TMP_ACTIVE\"; }; trap cleanup EXIT; " +
            "write_atomic() { " +
            "  dest=\"$1\"; shift; " +
            "  TMP_ACTIVE=$(mktemp \"$DIR/.sync.XXXXXX\") || return 1; " +
            "  if \"$@\" \"$TMP_ACTIVE\" && chmod 664 -- \"$TMP_ACTIVE\" && mv -f -- \"$TMP_ACTIVE\" \"$dest\"; then " +
            "    TMP_ACTIVE=''; return 0; " +
            "  fi; " +
            "  rm -f -- \"$TMP_ACTIVE\"; TMP_ACTIVE=''; return 1; " +
            "}; " +
            "if [ ! -f \"$DIR/theme.conf\" ] || ! printf '%s' \"$1\" | cmp -s - \"$DIR/theme.conf\"; then " +
            "  TMP_ACTIVE=$(mktemp \"$DIR/.conf.XXXXXX\") && printf '%s' \"$1\" > \"$TMP_ACTIVE\" && chmod 664 -- \"$TMP_ACTIVE\" && mv -f -- \"$TMP_ACTIVE\" \"$DIR/theme.conf\" && TMP_ACTIVE=''; " +
            "fi; " +
            "if [ -n \"$2\" ] && [ -f \"$2\" ] && [ ! -L \"$2\" ]; then " +
            "  MIME=''; if command -v file >/dev/null 2>&1; then MIME=$(file -b --mime-type -- \"$2\" 2>/dev/null || true); fi; " +
            "  IS_IMG=0; " +
            "  case \"$MIME\" in image/png|image/jpeg|image/webp|image/avif|image/heif|image/heic|image/jxl|image/tiff|image/bmp|image/gif) IS_IMG=1 ;; esac; " +
            "  if [ \"$IS_IMG\" = 1 ] || { [ -z \"$MIME\" ] && command -v magick >/dev/null 2>&1 && magick identify -- \"$2\" >/dev/null 2>&1; }; then " +
            "    STAMP=$(stat -c '%s:%Y' -- \"$2\" 2>/dev/null || echo ''); " +
            "    SIG=\"$2|$STAMP\"; " +
            "    PREV=$(cat \"$DIR/wallpaper.src\" 2>/dev/null || true); " +
            "    if [ ! -f \"$DIR/wallpaper\" ] || [ \"$SIG\" != \"$PREV\" ]; then " +
            "      SZ=$(stat -c '%s' -- \"$2\" 2>/dev/null || echo 0); " +
            "      CONVERT=1; " +
            "      case \"$MIME\" in image/png|image/jpeg) [ \"${SZ:-0}\" -le 10485760 ] && CONVERT=0 ;; esac; " +
            "      TMP_ACTIVE=$(mktemp \"$DIR/.wp.XXXXXX\") || exit 0; " +
            "      OK=0; " +
            "      if [ \"$CONVERT\" = 1 ]; then " +
            "        if command -v magick >/dev/null 2>&1; then " +
            "          magick -- \"$2\" -auto-orient -depth 8 -strip \"png:$TMP_ACTIVE\" 2>/dev/null && OK=1; " +
            "        elif command -v ffmpeg >/dev/null 2>&1; then " +
            "          ffmpeg -y -loglevel error -i \"$2\" -frames:v 1 -f image2 -vcodec png \"$TMP_ACTIVE\" 2>/dev/null && OK=1; " +
            "        fi; " +
            "      else " +
            "        cp -f -- \"$2\" \"$TMP_ACTIVE\" && OK=1; " +
            "      fi; " +
            "      if [ \"$OK\" = 1 ] && [ -s \"$TMP_ACTIVE\" ]; then " +
            "        chmod 664 -- \"$TMP_ACTIVE\" && mv -f -- \"$TMP_ACTIVE\" \"$DIR/wallpaper\" && TMP_ACTIVE=''; " +
            "        TMP_ACTIVE=$(mktemp \"$DIR/.wpsrc.XXXXXX\") && printf '%s' \"$SIG\" > \"$TMP_ACTIVE\" && chmod 664 -- \"$TMP_ACTIVE\" && mv -f -- \"$TMP_ACTIVE\" \"$DIR/wallpaper.src\" && TMP_ACTIVE=''; " +
            "      else " +
            "        rm -f -- \"$TMP_ACTIVE\"; TMP_ACTIVE=''; " +
            "      fi; " +
            "    fi; " +
            "  fi; " +
            "fi; " +
            "if [ -f \"$HOME/.face\" ]; then " +
            "  if [ ! -f \"$DIR/face.png\" ] || ! cmp -s -- \"$HOME/.face\" \"$DIR/face.png\"; then " +
            "    write_atomic \"$DIR/face.png\" cp -f -- \"$HOME/.face\" || true; " +
            "  fi; " +
            "  if [ ! -f \"$DIR/face\" ] || ! cmp -s -- \"$HOME/.face\" \"$DIR/face\"; then " +
            "    write_atomic \"$DIR/face\" cp -f -- \"$HOME/.face\" || true; " +
            "  fi; " +
            "fi; " +
            "if [ -f \"$HOME/.local/share/fonts/lucide.ttf\" ]; then " +
            "  if [ ! -f \"$DIR/lucide.ttf\" ] || ! cmp -s -- \"$HOME/.local/share/fonts/lucide.ttf\" \"$DIR/lucide.ttf\"; then " +
            "    write_atomic \"$DIR/lucide.ttf\" cp -f -- \"$HOME/.local/share/fonts/lucide.ttf\" || true; " +
            "  fi; " +
            "fi; " +
            "TDIR=/usr/share/sddm/themes/quickshell-lock; " +
            "SDIR=\"$3\"; " +
            "if [ -d \"$TDIR\" ] && [ -w \"$TDIR\" ] && [ -d \"$SDIR\" ]; then " +
            "  for f in \"$SDIR\"/*.qml \"$SDIR\"/*.js; do " +
            "    [ -f \"$f\" ] || continue; " +
            "    bn=$(basename -- \"$f\"); " +
            "    if [ ! -f \"$TDIR/$bn\" ] || ! cmp -s -- \"$f\" \"$TDIR/$bn\"; then " +
            "      TMP_ACTIVE=$(mktemp \"$TDIR/.sync.XXXXXX\") && cp -f -- \"$f\" \"$TMP_ACTIVE\" && chmod 664 -- \"$TMP_ACTIVE\" && mv -f -- \"$TMP_ACTIVE\" \"$TDIR/$bn\" && TMP_ACTIVE=''; " +
            "    fi; " +
            "  done; " +
            "  if [ -f \"$HOME/.local/share/fonts/lucide.ttf\" ]; then " +
            "    if [ ! -f \"$TDIR/lucide.ttf\" ] || ! cmp -s -- \"$HOME/.local/share/fonts/lucide.ttf\" \"$TDIR/lucide.ttf\"; then " +
            "      TMP_ACTIVE=$(mktemp \"$TDIR/.sync.XXXXXX\") && cp -f -- \"$HOME/.local/share/fonts/lucide.ttf\" \"$TMP_ACTIVE\" && chmod 664 -- \"$TMP_ACTIVE\" && mv -f -- \"$TMP_ACTIVE\" \"$TDIR/lucide.ttf\" && TMP_ACTIVE=''; " +
            "    fi; " +
            "  fi; " +
            "fi";
        sddmSyncProc.command = ["sh", "-c", script, "_", confPayload, wpPath, Quickshell.shellPath("sddm/quickshell-lock")];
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
        function onHighContrastChanged() { sync.schedule(); }
        function onLockScreenAllowPowerActionsChanged() { sync.schedule(); }
    }
}
