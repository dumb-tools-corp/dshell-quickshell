pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "IconMap.js" as IconMap

Singleton {
    id: root

    readonly property string monoFontFamily: Config.fontFamily
    // Desktop widgets always use JetBrainsMono Nerd Font for crisp tabular typography.
    readonly property string widgetFontFamily: /jetbrains/i.test(String(Config.fontFamily || ""))
        ? String(Config.fontFamily).trim()
        : "JetBrainsMono Nerd Font Propo"
    // Proportional Nerd Font variant for standalone icons so glyphs center accurately inside icon boxes.
    readonly property string nerdIconFontFamily: {
        const f = String(Config.fontFamily || "JetBrainsMono Nerd Font Propo").trim();
        if (/Nerd Font(\s+Mono)?$/i.test(f)) return f.replace(/Nerd Font(\s+Mono)?$/i, "Nerd Font Propo");
        return f;
    }
    // Use Segoe UI Variable Static Text for UI prose/labels (Base UI Design System typography);
    // reserve Theme.monoFontFamily for values, keybinds, commands, and metrics.
    readonly property string fontFamily: /mono|code|fira|hack|iosevka|cascadia|consolas/i.test(String(Config.fontFamily || ""))
        ? "Segoe UI Variable Static Text"
        : String(Config.fontFamily || "Segoe UI Variable Static Text")
    // Lucide v1.96.0 icon font (~/.local/share/fonts/lucide.ttf) replaces both JetBrains Nerd & Material icons.
    FontLoader {
        id: lucideFontLoader
        source: "file://" + Quickshell.env("HOME") + "/.local/share/fonts/lucide.ttf"
    }
    readonly property string lucideIconFontFamily: lucideFontLoader.status === FontLoader.Ready ? lucideFontLoader.name : "lucide"
    readonly property string iconFontFamily: lucideIconFontFamily

    // Unified Lucide iconography for popups, Settings, Launcher, Notifications, Overlays & SDDM.
    function icon(str) { return IconMap.resolveLucide(str); }
    function iconFontFor(str) { return lucideIconFontFamily; }
    // Top Bar iconography: ALWAYS JetBrainsMono Nerd Font Propo (never Lucide).
    readonly property string barIconFont: nerdIconFontFamily
    function barIcon(str) { return IconMap.resolveBarNerd(str); }
    function escapeHtml(s) { return String(s === undefined || s === null ? "" : s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }
    // Inline icon + label for a single Text (set textFormat: Text.StyledText).
    // Deprecated: Lucide glyphs do not render reliably inside StyledText rich text
    // (they collapse/misalign against the system font). Prefer a Row of BaseIcon + Text.
    // Returning only the label keeps legacy callers readable until they are migrated.
    function iconLabel(str, label) {
        return escapeHtml(label);
    }
    function iconPx(str, px) { return px; }

    readonly property int fontSize: Math.max(10, Math.round(13 * Config.fontScale))
    readonly property int fontSizeSmall: Math.max(9, Math.round(11 * Config.fontScale))
    readonly property int fontSizeLarge: Math.max(12, Math.round(15 * Config.fontScale))
    function sf(px) { return Math.max(8, Math.round(Number(px) * Config.fontScale)); }

    // ---- Base UI Design System: typography ramp (scaled with the user font scale) ----
    readonly property int fontSizeCaption2: sf(10)
    readonly property int fontSizeCaption1: sf(11)
    readonly property int fontSizeBody1: sf(13)
    readonly property int fontSizeBody2: sf(15)
    readonly property int fontSizeSubtitle2: sf(15)
    readonly property int fontSizeSubtitle1: sf(18)
    readonly property int fontSizeTitle3: sf(22)
    readonly property int fontSizeTitle2: sf(26)

    readonly property int barHeight: Config.barHeight
    // Bar and popup geometry is driven by the user's persisted settings.
    readonly property int barMargin: Config.barMargin
    readonly property int barMarginLeft: Config.barMarginLeft
    readonly property int barMarginRight: Config.barMarginRight
    // Fixed width of every icon module on the right (like Waybar)
    readonly property int moduleWidth: 31

    // ---- Base UI Design System visual system ----
    // Single source of truth for every corner radius in the shell. All Base UI tokens
    // alias Hyprland's live window rounding so outer surfaces, inner cards, list items,
    // controls, menus, overlays, sliders and widgets share one consistent rounding value.
    // `isBrutalist` is a legacy alias for square Hyprland window chrome.
    readonly property bool isBrutalist: windowRounding === 0
    readonly property bool expressive: false

    readonly property int shapeNone: windowRounding
    readonly property int shapeExtraSmall: windowRounding
    readonly property int shapeSmall: windowRounding
    readonly property int shapeMedium: windowRounding
    readonly property int shapeLarge: windowRounding
    readonly property int shapeExtraLarge: windowRounding
    readonly property int shapeFull: windowRounding
    readonly property int iconMicroRadius: windowRounding
    readonly property int notifRadius: windowRounding
    readonly property int osdRadius: windowRounding

    readonly property int barRadius: windowRounding
    readonly property int popupRadius: windowRounding
    readonly property int dialogRadius: windowRounding
    readonly property int radiusLg: windowRounding
    readonly property int cardRadius: windowRounding
    readonly property int radiusMd: windowRounding
    readonly property int controlRadius: windowRounding
    readonly property int radiusSm: windowRounding
    readonly property int navRadius: windowRounding
    readonly property int trackRadius: windowRounding
    readonly property int toggleRadius: windowRounding
    readonly property int radiusPill: windowRounding
    readonly property int moduleRadius: windowRounding
    readonly property int pressMorphRadius: windowRounding
    readonly property int listOuterRadius: windowRounding
    readonly property int listInnerRadius: windowRounding
    readonly property int listGap: 3

    // Shared control heights so text buttons and icon buttons align in every row.
    readonly property int controlHeightXs: 24
    readonly property int controlHeightSm: 32
    readonly property int controlHeightMd: 38

    readonly property int dockRadius: windowRounding
    readonly property int dockPopupRadius: windowRounding
    readonly property int dockControlRadius: windowRounding
    readonly property int dockPillRadius: windowRounding

    readonly property int barPopupRadius: windowRounding
    readonly property int barPopupCardRadius: windowRounding
    readonly property int barPopupControlRadius: windowRounding

    readonly property int launcherRadius: windowRounding
    readonly property int launcherCardRadius: windowRounding
    readonly property int launcherControlRadius: windowRounding

    // Aliases kept for settings components (bound to centralized Base UI shape tokens).
    readonly property int appCardRadius: cardRadius
    readonly property int appPopupRadius: popupRadius
    readonly property int appDialogRadius: dialogRadius
    readonly property int appControlRadius: controlRadius
    readonly property int appSmallRadius: shapeSmall
    readonly property int appNavRadius: navRadius
    readonly property int appPillRadius: radiusPill
    readonly property int appTrackRadius: trackRadius
    readonly property int appListOuterRadius: listOuterRadius
    readonly property int appListInnerRadius: listInnerRadius
    readonly property int appListGap: listGap

    // Base UI Design System motion tokens: fast, crisp cubic deceleration with zero overshoot.
    readonly property int motionFastSpatialDuration: Config.reducedMotion ? 0 : 120
    readonly property int motionDefaultSpatialDuration: Config.reducedMotion ? 0 : 165
    readonly property int motionSlowSpatialDuration: Config.reducedMotion ? 0 : 220
    readonly property int motionFastEffectsDuration: Config.reducedMotion ? 0 : 100
    readonly property int motionDefaultEffectsDuration: Config.reducedMotion ? 0 : 140
    readonly property int motionSpatialEasing: Easing.OutCubic
    readonly property int motionEffectsEasing: Easing.InOutCubic
    readonly property real motionFastOvershoot: 0.0
    readonly property real motionDefaultOvershoot: 0.0

    // ---- Base UI Design System: radius scale (aliases of the single rounding token) ----
    readonly property int radiusNone: windowRounding
    readonly property int radiusSmall: windowRounding
    readonly property int radiusMedium: windowRounding
    readonly property int radiusLarge: windowRounding
    readonly property int radiusXLarge: windowRounding
    readonly property int radius2XLarge: windowRounding
    readonly property int radiusCircular: windowRounding

    // ---- Base UI Design System: stroke widths ----
    readonly property int strokeThin: 1
    readonly property int strokeThick: 2
    readonly property int strokeThicker: 3
    readonly property int strokeThickest: 4

    // ---- Base UI Design System: spacing scale (4px grid with 2px nudges) ----
    readonly property int spaceNone: 0
    readonly property int spaceXXS: 2
    readonly property int spaceXS: 4
    readonly property int spaceSNudge: 6
    readonly property int spaceS: 8
    readonly property int spaceMNudge: 10
    readonly property int spaceM: 12
    readonly property int spaceL: 16
    readonly property int spaceXL: 20
    readonly property int spaceXXL: 24
    readonly property int spaceXXXL: 32

    // ---- Base UI Design System: duration scale (ms; 0 under reduced motion) ----
    readonly property int durationUltraFast: Config.reducedMotion ? 0 : 50
    readonly property int durationFaster: Config.reducedMotion ? 0 : 100
    readonly property int durationFast: Config.reducedMotion ? 0 : 150
    readonly property int durationNormal: Config.reducedMotion ? 0 : 200
    readonly property int durationGentle: Config.reducedMotion ? 0 : 250
    readonly property int durationSlow: Config.reducedMotion ? 0 : 300

    // ---- Base UI Design System: easing curves ----
    readonly property int easingEasyEase: Easing.InOutCubic
    readonly property int easingDecelerate: Easing.OutCubic
    readonly property int easingAccelerate: Easing.InCubic

    // State Layer Opacities
    readonly property real stateHoverOpacity: 0.08
    readonly property real stateFocusOpacity: 0.10
    readonly property real statePressedOpacity: 0.12
    function stateLayer(contentColor, hovered, pressed, focused) {
        if (pressed) return alpha(contentColor, statePressedOpacity);
        if (focused) return alpha(contentColor, stateFocusOpacity);
        if (hovered) return alpha(contentColor, stateHoverOpacity);
        return "transparent";
    }

    // Palette-faithful Surface Containers (strictly opaque Qt colors)
    function mix(c1, c2, t) {
        const a = Qt.color(c1);
        const b = Qt.color(c2);
        const k = Math.max(0.0, Math.min(1.0, Number(t) || 0.0));
        return Qt.rgba(
            a.r * (1.0 - k) + b.r * k,
            a.g * (1.0 - k) + b.g * k,
            a.b * (1.0 - k) + b.b * k,
            a.a * (1.0 - k) + b.a * k
        );
    }
    readonly property color surfaceContainerLowest: background
    readonly property color surfaceContainerLow: isDark ? mix(background, surface_variant, 0.45) : mix(background, surface, 0.55)
    readonly property color surfaceContainer: isDark ? mix(surface, surface_variant, 0.65) : surface
    readonly property color surfaceContainerHigh: isDark ? mix(surface_variant, foreground, 0.04) : surface_variant
    readonly property color surfaceContainerHighest: mix(surface_variant, foreground, isDark ? 0.10 : 0.06)
    readonly property color primaryContainer: mix(surface_variant, primary, isDark ? 0.24 : 0.16)
    readonly property color on_primary_container: isDark ? mix(foreground, primary, 0.15) : mix(foreground, primary, 0.35)
    readonly property color secondaryContainer: mix(surface_variant, secondary, isDark ? 0.22 : 0.16)
    readonly property color on_secondary_container: isDark ? mix(foreground, secondary, 0.15) : mix(foreground, secondary, 0.32)
    readonly property color inverseSurface: isDark ? mix(foreground, surface, 0.08) : mix(foreground, background, 0.08)
    readonly property color on_inverse_surface: isDark ? background : surface
    readonly property color inverse_primary: isDark ? mix(primary, background, 0.22) : mix(primary, surface, 0.22)
    readonly property color popupBorderColor: Config.highContrast
        ? (isDark ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(0, 0, 0, 0.55))
        : (isDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.14))
    readonly property int popupBorderWidth: Config.highContrast ? 2 : 1
    // Synced with Hyprland general:gaps_out, general:border_size & decoration:rounding
    // so popups, dock, and launcher align cleanly with tiled windows.
    property int windowGapTop: 11
    property int windowGapRight: 11
    property int windowGapBottom: 11
    property int windowGapLeft: 11
    property int windowBorderSize: 1
    property int windowRounding: 0

    readonly property int popupGapTop: windowGapTop + windowBorderSize
    readonly property int popupGapRight: windowGapRight + windowBorderSize
    readonly property int popupGapBottom: windowGapBottom + windowBorderSize
    readonly property int popupGapLeft: windowGapLeft + windowBorderSize

    // Theme mode tracked from ~/.config/theme/state/mode (symlinked at ~/.config/hypr/theme-mode).
    readonly property string dthemeBin: Quickshell.env("HOME") + "/.local/bin/dtheme"
    readonly property string themeModePath: Quickshell.env("HOME") + "/.config/theme/state/mode"
    property string mode: "dark"
    property string inspiration: "vercel-black"
    property real accentStrength: 0.75
    readonly property bool isDark: mode !== "light"

    // Live smart-contrast telemetry updated by Bar when transparent mode is active
    property var barSmartState: ({
        active: false,
        leftLight: false, leftScore: 0.0,
        centerLight: false, centerScore: 0.0,
        rightLight: false, rightScore: 0.0
    })

    // Event-driven wallpaper change tracker (watched per-output via awww cache + dtheme palette reload,
    // zero polling so bar modules & desktop folder labels update ONCE per wallpaper change).
    property string awwwCachePath: ""
    property string activeWallpaperPath: ""
    property int wallpaperRevision: 0
    property var outputWallpaperRevisions: ({})

    signal outputWallpaperChanged(string outputName)
    signal awwwReloadRequested()

    function notifyWallpaperChanged() {
        root.wallpaperRevision += 1;
    }

    function outputWallpaperRevision(name) {
        const key = String(name || "");
        if (!key) return 0;
        const map = root.outputWallpaperRevisions;
        return (map && map[key] !== undefined) ? Number(map[key]) : 0;
    }

    function _recordOutputWallpaper(outputName, path, fromChangeEvent) {
        const key = String(outputName || "");
        if (key.length > 0) {
            const next = Object.assign({}, root.outputWallpaperRevisions || ({}));
            next[key] = Number(next[key] || 0) + 1;
            root.outputWallpaperRevisions = next;
            root.outputWallpaperChanged(key);
        }
        const wp = String(path || "").trim();
        const isPrimary = !key || key === root.primaryScreenName;
        if (wp.length > 0 && isPrimary && wp !== root.activeWallpaperPath) {
            root.activeWallpaperPath = wp;
            root.notifyWallpaperChanged();
        } else if (fromChangeEvent && isPrimary) {
            root.notifyWallpaperChanged();
        }
    }

    // Defaults mirror palette.json so there is no flash of another theme at startup.
    property color background: "#050505"
    property color foreground: "#ededed"
    property color cursor: "#4688df"
    property color surface: "#0a0a0a"
    property color on_surface: "#fafafa"
    property color surface_variant: "#141414"
    property color on_surface_variant: "#a1a1aa"
    property color primary: "#4688df"
    property color on_primary: "#fafafa"
    property color secondary: "#df8957"
    readonly property color on_secondary: {
        const lum = 0.2126 * secondary.r + 0.7152 * secondary.g + 0.0722 * secondary.b;
        return lum > 0.45 ? "#050505" : "#fafafa";
    }
    property color outline: "#52525b"
    property color outline_variant: "#262626"
    property color error: "#c91c51"
    property color on_error: "#fafafa"
    property color warning: "#f09434"
    property color on_warning: "#050505"
    property color success: "#15c988"
    property color on_success: "#050505"
    property color color0: "#0a0a0a"
    property color color1: "#c91c51"
    property color color2: "#15c988"
    property color color3: "#f09434"
    property color color4: "#4688df"
    property color color5: "#df8957"
    property color color6: "#52bad1"
    property color color7: "#a1a1aa"
    property color color8: "#52525b"
    property color color9: "#bf2443"
    property color color10: "#15c988"
    property color color11: "#f09434"
    property color color12: "#4688df"
    property color color13: "#df8957"
    property color color14: "#52bad1"
    property color color15: "#fafafa"

    function alpha(c, a) {
        const col = (typeof c === "string") ? Qt.color(c) : c;
        if (!col) return Qt.rgba(0, 0, 0, Number(a) || 0);
        return Qt.rgba(col.r, col.g, col.b, a);
    }

    // =====================================================================
    // Base UI Design System — semantic color tokens
    // Base UI semantic colors (Neutral/Brand backgrounds, strokes and
    // foregrounds) are derived from the active
    // dtheme palette via mix()/alpha(). Hover lightens toward the contrast
    // foreground in dark mode and darkens toward it in light mode; pressed
    // states recede toward the deepest neutral. Every preset and both modes
    // therefore stay harmonious with the generated palette.
    // =====================================================================

    // ---- Neutral backgrounds (bg1 = surface container) ----
    readonly property color bg1: surfaceContainer
    readonly property color bg1Hover: mix(bg1, foreground, isDark ? 0.18 : 0.05)
    readonly property color bg1Pressed: isDark ? mix(bg1, background, 0.28) : mix(bg1, foreground, 0.12)
    readonly property color bg1Selected: mix(bg1, foreground, isDark ? 0.10 : 0.08)

    // bg2 = lower surface container
    readonly property color bg2: surfaceContainerLow
    readonly property color bg2Hover: mix(bg2, foreground, isDark ? 0.18 : 0.05)
    readonly property color bg2Pressed: isDark ? mix(bg2, background, 0.30) : mix(bg2, foreground, 0.14)

    // bg3 = lowest/deepest surface; bg6 = progress track
    readonly property color bg3: surfaceContainerLowest
    readonly property color bg6: isDark ? mix(surface_variant, foreground, 0.14) : mix(background, foreground, 0.10)

    readonly property color bgDisabled: isDark ? surface_variant : mix(background, foreground, 0.05)
    readonly property color bgOverlay: alpha("#000000", isDark ? 0.50 : 0.40)

    // ---- Subtle (transparent-by-default) fills ----
    readonly property color subtleBg: "transparent"
    readonly property color subtleBgHover: mix(surface, foreground, isDark ? 0.20 : 0.05)
    readonly property color subtleBgPressed: mix(surface, foreground, isDark ? 0.15 : 0.12)
    readonly property color subtleBgSelected: mix(surface, foreground, isDark ? 0.17 : 0.08)

    // ---- Card surfaces ----
    readonly property color cardBg: mix(bg1, foreground, isDark ? 0.14 : 0.03)
    readonly property color cardBgHover: mix(cardBg, foreground, isDark ? 0.10 : 0.05)
    readonly property color cardBgPressed: isDark ? mix(cardBg, background, 0.22) : mix(cardBg, foreground, 0.10)
    readonly property color cardBgSelected: mix(cardBg, foreground, isDark ? 0.07 : 0.08)

    // ---- Brand backgrounds ----
    readonly property color brandBg: primary
    readonly property color brandBgHover: mix(primary, foreground, isDark ? 0.16 : 0.10)
    readonly property color brandBgPressed: mix(primary, isDark ? background : foreground, isDark ? 0.32 : 0.22)
    readonly property color brandBgSelected: mix(primary, isDark ? background : foreground, isDark ? 0.18 : 0.12)
    readonly property color brandBg2: primaryContainer
    readonly property color brandBg2Hover: mix(brandBg2, primary, isDark ? 0.32 : 0.20)
    readonly property color brandBg2Pressed: isDark ? mix(brandBg2, background, 0.30) : mix(brandBg2, primary, 0.42)

    // ---- Compound brand (brand-colored buttons, strokes & text) ----
    readonly property color compoundBrandBg: primary
    readonly property color compoundBrandBgHover: brandBgHover
    readonly property color compoundBrandBgPressed: brandBgPressed
    readonly property color compoundBrandStroke: primary
    readonly property color compoundBrandStrokeHover: brandBgHover
    readonly property color compoundBrandStrokePressed: brandBgPressed
    readonly property color compoundBrandFg: primary
    readonly property color compoundBrandFgHover: mix(primary, foreground, isDark ? 0.22 : 0.16)
    readonly property color compoundBrandFgPressed: mix(primary, isDark ? background : foreground, isDark ? 0.28 : 0.20)

    // ---- Strokes / borders ----
    // stroke1: control border (strongest neutral outline)
    readonly property color stroke1: mix(outline, foreground, isDark ? 0.12 : 0.0)
    readonly property color stroke1Hover: mix(outline, foreground, isDark ? 0.26 : 0.18)
    readonly property color stroke1Pressed: mix(outline, foreground, isDark ? 0.18 : 0.28)
    // stroke2: card / divider hairline; stroke3: fainter section divider
    readonly property color stroke2: outline_variant
    readonly property color stroke3: mix(outline_variant, background, isDark ? 0.40 : 0.30)
    // Accessible stroke: stronger bottom bevel on inputs/dropdowns and unchecked
    // checkbox / radio / switch borders.
    readonly property color strokeAccessible: on_surface_variant
    readonly property color strokeAccessibleHover: mix(on_surface_variant, foreground, isDark ? 0.28 : 0.20)
    readonly property color strokeAccessiblePressed: mix(on_surface_variant, foreground, isDark ? 0.12 : 0.34)
    // High-contrast aware keyboard focus ring.
    readonly property color strokeFocus: Config.highContrast
        ? (isDark ? Qt.rgba(1, 1, 1, 1) : Qt.rgba(0, 0, 0, 1))
        : primary
    readonly property color strokeDisabled: mix(outline, background, isDark ? 0.32 : 0.55)

    // ---- Foregrounds / text ----
    readonly property color fg1: foreground
    readonly property color fg2: mix(foreground, background, isDark ? 0.10 : 0.14)
    readonly property color fg2Hover: foreground
    readonly property color fg2Pressed: foreground
    readonly property color fg3: on_surface_variant
    readonly property color fg4: mix(on_surface_variant, background, isDark ? 0.06 : 0.10)
    readonly property color fgDisabled: mix(foreground, background, isDark ? 0.62 : 0.70)
    readonly property color fgOnBrand: on_primary
    readonly property color fgInverted: on_inverse_surface

    function _runDtheme(args, followUpArgs) {
        const a = (args || []).map(String);
        const hasFollow = Array.isArray(followUpArgs) && followUpArgs.length > 0;
        if (hasFollow) {
            const scriptSafe =
                "dt=\"$1\"; acc=\"$2\"; shift 2; " +
                "\"$dt\" \"$@\" >/dev/null 2>&1; " +
                "\"$dt\" strength set accents \"$acc\" >/dev/null 2>&1; " +
                "quickshell ipc call theme reload >/dev/null 2>&1 || true";
            Quickshell.execDetached(["sh", "-c", scriptSafe, "_", root.dthemeBin, String(followUpArgs[0])].concat(a));
        } else {
            Quickshell.execDetached([
                "sh", "-c",
                "\"$@\" >/dev/null 2>&1; quickshell ipc call theme reload >/dev/null 2>&1 || true",
                "_", root.dthemeBin
            ].concat(a));
        }
        dthemeReloadTimer.restart();
    }

    Timer {
        id: dthemeReloadTimer
        interval: 350
        repeat: false
        onTriggered: {
            root.lastText = "";
            paletteFile.reload();
            modeFile.reload();
        }
    }

    function toggleMode() {
        root.mode = root.isDark ? "light" : "dark";
        _runDtheme(["toggle"]);
    }

    function setMode(nextMode) {
        const m = String(nextMode || "").trim().toLowerCase();
        if (m !== "dark" && m !== "light") return;
        root.mode = m;
        _runDtheme([m]);
    }

    function setPreset(name, matchWallpaper) {
        const p = String(name || "").trim();
        if (p.length === 0) return;
        root.inspiration = p;
        const doMatch = (matchWallpaper !== undefined) ? !!matchWallpaper : !!Config.themeMatchWallpaper;
        const args = ["preset", "set", p];
        if (doMatch) args.push("--match-wallpaper");
        // dtheme's `preset set` resets low accent strengths (<0.55) to 0.75; preserve
        // the wallpaper-based accent blend so Palette Behaviour survives preset changes.
        const keepAccent = Number(root.accentStrength);
        const restoreAccents = !isNaN(keepAccent) && keepAccent >= 0 && keepAccent < 0.55;
        const clampedAccent = Math.max(0, Math.min(1, keepAccent));
        if (restoreAccents) root.accentStrength = clampedAccent;
        _runDtheme(args, restoreAccents ? [clampedAccent.toFixed(2)] : null);
        if (doMatch) wpPostApplyTimer.restart();
    }

    function setStrength(key, value) {
        const k = String(key || "").trim();
        if (k.length === 0) return;
        if (k === "accents") {
            const n = Number(value);
            if (!isNaN(n)) root.accentStrength = Math.max(0.0, Math.min(1.0, n));
        }
        _runDtheme(["strength", "set", k, String(value)]);
    }

    function reapply() {
        _runDtheme(["apply"]);
    }

    function applyWallpaper(path, outputName) {
        const p = String(path || "").trim();
        if (p.length === 0 || p.indexOf("\n") >= 0 || p.indexOf("\r") >= 0) return;
        const looksLikeImage = /\.(png|jpe?g|webp|avif|heic|heif|jxl|bmp|gif|tiff?)$/i.test(p);
        const out = String(outputName || "").trim();
        const isSingle = out.length > 0 && out.toLowerCase() !== "all";
        const primaryName = Quickshell.screens.length > 0 ? String(Quickshell.screens[0].name || "") : "";
        const updatePalette = !isSingle || out === primaryName;
        const script =
            "wp=\"$1\"; dt=\"$2\"; out=\"$3\"; run_dt=\"$4\"; " +
            "if [ ! -f \"$wp\" ]; then exit 1; fi; " +
            "if ! pgrep -x awww-daemon >/dev/null 2>&1; then (awww-daemon >/dev/null 2>&1 &); sleep 0.25; fi; " +
            "if [ -n \"$out\" ]; then " +
            "  awww img -o \"$out\" --transition-type grow --transition-pos 0.5,0.5 --transition-fps 60 --transition-duration 1.2 -- \"$wp\" >/dev/null 2>&1; " +
            "else " +
            "  awww img --transition-type grow --transition-pos 0.5,0.5 --transition-fps 60 --transition-duration 1.2 -- \"$wp\" >/dev/null 2>&1; " +
            "fi; " +
            "if [ \"$run_dt\" = \"1\" ] && [ -x \"$dt\" ]; then \"$dt\" apply -- \"$wp\" >/dev/null 2>&1; fi";
        Quickshell.execDetached(["sh", "-c", script, "_", p, root.dthemeBin, isSingle ? out : "", updatePalette ? "1" : "0"]);
        if (updatePalette && looksLikeImage) root.activeWallpaperPath = p;
        root.notifyWallpaperChanged();
        wpPostApplyTimer.restart();
    }

    readonly property var defaultOnColors: ({
        on_error: "#fafafa",
        on_warning: "#050505",
        on_success: "#050505"
    })

    readonly property var paletteKeys: [
        "background", "foreground", "cursor", "surface", "on_surface",
        "surface_variant", "on_surface_variant", "primary", "on_primary",
        "secondary", "outline", "outline_variant",
        "error", "on_error", "warning", "on_warning", "success", "on_success",
        "color0", "color1", "color2", "color3", "color4", "color5", "color6", "color7",
        "color8", "color9", "color10", "color11", "color12", "color13", "color14", "color15"
    ]

    property string lastText: ""

    function loadPalette(txt) {
        if (!txt || txt === root.lastText) return;
        try {
            const p = JSON.parse(txt);
            if (typeof p.inspiration === "string" && p.inspiration.length > 0) {
                root.inspiration = p.inspiration;
            }
            if (p.mode === "dark" || p.mode === "light") {
                root.mode = p.mode;
            }
            for (const k of root.paletteKeys) {
                if (typeof p[k] === "string" && p[k].trim().length > 0) {
                    root[k] = p[k].trim();
                } else if (root.defaultOnColors.hasOwnProperty(k)) {
                    root[k] = root.defaultOnColors[k];
                }
            }
            root.lastText = txt;
        } catch (e) {
            console.warn("Theme: could not parse palette.json:", e);
        }
    }

    FileView {
        id: paletteFile
        path: Quickshell.shellPath("palette.json")
        watchChanges: true
        printErrors: false   // palette.json is generated; the built-in colours cover a fresh install
        onFileChanged: reload()
        onLoaded: root.loadPalette(text())
    }

    // Persisted accent blend strength lives in dtheme's config.toml ([strength] accents).
    FileView {
        id: dthemeConfigFile
        path: Quickshell.env("HOME") + "/.config/dtheme/config.toml"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const txt = String(text() || "");
            const sec = txt.split(/^\[strength\]\s*$/m)[1];
            if (!sec) return;
            const m = sec.split(/^\[/m)[0].match(/^\s*accents\s*=\s*([0-9.]+)/m);
            if (m) {
                const n = Number(m[1]);
                if (!isNaN(n)) root.accentStrength = Math.max(0.0, Math.min(1.0, n));
            }
        }
    }

    FileView {
        id: modeFile
        path: root.themeModePath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const m = String(text() || "").trim().toLowerCase();
            if (m === "dark" || m === "light") root.mode = m;
        }
    }

    function _splitJsonObjects(raw) {
        const s = String(raw || "");
        const out = [];
        let depth = 0;
        let inStr = false;
        let esc = false;
        let start = -1;
        for (let i = 0; i < s.length; i++) {
            const ch = s[i];
            if (inStr) {
                if (esc) esc = false;
                else if (ch === "\\") esc = true;
                else if (ch === "\"") inStr = false;
                continue;
            }
            if (ch === "\"") {
                inStr = true;
                continue;
            }
            if (ch === "{") {
                if (depth === 0) start = i;
                depth++;
            } else if (ch === "}") {
                depth--;
                if (depth === 0 && start >= 0) {
                    out.push(s.slice(start, i + 1));
                    start = -1;
                }
            }
        }
        return out;
    }

    function applyWindowMetrics(raw) {
        const parts = _splitJsonObjects(raw);
        const gapsRaw = (parts[0] || "").trim();
        const borderRaw = (parts[1] || "").trim();
        const roundingRaw = (parts[2] || "").trim();
        try {
            const obj = JSON.parse(gapsRaw || "{}");
            const spec = typeof obj.css === "string" ? obj.css
                       : (typeof obj.custom === "string" ? obj.custom : "");
            let vals = [];
            if (spec.length > 0) {
                vals = spec.trim().split(/[\s,]+/).map(Number).filter(n => !isNaN(n) && n >= 0);
            } else if (typeof obj.int === "number" && obj.int >= 0) {
                vals = [obj.int];
            }
            if (vals.length === 1) {
                root.windowGapTop = vals[0];
                root.windowGapRight = vals[0];
                root.windowGapBottom = vals[0];
                root.windowGapLeft = vals[0];
            } else if (vals.length === 2) {
                root.windowGapTop = vals[0];
                root.windowGapBottom = vals[0];
                root.windowGapRight = vals[1];
                root.windowGapLeft = vals[1];
            } else if (vals.length === 3) {
                root.windowGapTop = vals[0];
                root.windowGapRight = vals[1];
                root.windowGapLeft = vals[1];
                root.windowGapBottom = vals[2];
            } else if (vals.length >= 4) {
                root.windowGapTop = vals[0];
                root.windowGapRight = vals[1];
                root.windowGapBottom = vals[2];
                root.windowGapLeft = vals[3];
            }
        } catch (e) {}
        try {
            const bObj = JSON.parse(borderRaw || "{}");
            if (typeof bObj.int === "number" && bObj.int >= 0) {
                root.windowBorderSize = Math.round(bObj.int);
            }
        } catch (e) {}
        try {
            const rObj = JSON.parse(roundingRaw || "{}");
            if (typeof rObj.int === "number" && rObj.int >= 0) {
                root.windowRounding = Math.round(rObj.int);
            }
        } catch (e) {}
    }

    function refreshWindowGaps() {
        if (!gapsProc.running) gapsProc.running = true;
    }

    Process {
        id: gapsProc
        command: [
            "hyprctl", "--batch",
            "j/getoption general:gaps_out;j/getoption general:border_size;j/getoption decoration:rounding"
        ]
        stdout: StdioCollector {
            onStreamFinished: root.applyWindowMetrics(text)
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = event ? String(event.name || "") : "";
            if (name === "configreloaded") {
                root.refreshWindowGaps();
            } else if (name === "monitoradded" || name === "monitorremoved") {
                root.awwwReloadRequested();
            }
        }
    }

    readonly property string primaryScreenName: Quickshell.screens.length > 0 ? String(Quickshell.screens[0].name || "") : ""
    onPrimaryScreenNameChanged: {
        root.awwwReloadRequested();
    }

    Timer {
        id: wpPostApplyTimer
        interval: 450
        repeat: false
        onTriggered: {
            root.awwwReloadRequested();
            root.notifyWallpaperChanged();
        }
    }

    ThemeAwwwWatchers {
        id: awwwScreenWatchers
        theme: root
    }

    ThemeSddmSync {
        id: sddmSync
        theme: root
    }

    function scheduleSddmSync() { sddmSync.schedule(); }
    function syncSddmAssets() { sddmSync.runSync(); }

    onModeChanged: scheduleSddmSync()
    onLastTextChanged: scheduleSddmSync()
    onActiveWallpaperPathChanged: scheduleSddmSync()

    Component.onCompleted: {
        root.refreshWindowGaps();
        root.scheduleSddmSync();
    }

    // dtheme requests an immediate refresh after writing palette.json.
    // Hyprland keybinds can also toggle or set theme mode/preset directly through Quickshell.
    IpcHandler {
        target: "theme"
        function reload(): void {
            paletteFile.reload();
            modeFile.reload();
            root.awwwReloadRequested();
            root.refreshWindowGaps();
            root.notifyWallpaperChanged();
        }
        function toggle(): void { root.toggleMode(); }
        function setMode(mode: string): void { root.setMode(mode); }
        function setPreset(name: string): void { root.setPreset(name); }
        function setStrength(key: string, value: string): void { root.setStrength(key, value); }
        function apply(path: string): void { root.applyWallpaper(path, ""); }
        function applyOn(path: string, output: string): void { root.applyWallpaper(path, output); }
        function reapply(): void { root.reapply(); }
    }
}
