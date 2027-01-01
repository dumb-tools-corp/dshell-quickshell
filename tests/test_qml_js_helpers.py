#!/usr/bin/env python3
"""Unit tests for pure QML .js helper modules (run via bun or node)."""

import json
import os
import re
import shutil
import subprocess
import unittest


REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _find_js_runtime():
    for candidate in ("bun", "node"):
        path = shutil.which(candidate)
        if path:
            return path
    return None


def _load_qml_js_source(full_path: str) -> str:
    with open(full_path, "r", encoding="utf-8") as f:
        src = f.read()
    base_dir = os.path.dirname(full_path)
    out_lines = []
    for line in src.splitlines():
        stripped = line.strip()
        if stripped.startswith(".pragma"):
            continue
        m = re.match(r'^\.import\s+"([^"]+)"\s+as\s+([A-Za-z0-9_]+)\s*$', stripped)
        if m:
            imp_path = os.path.normpath(os.path.join(base_dir, m.group(1)))
            alias = m.group(2)
            with open(imp_path, "r", encoding="utf-8") as imp_f:
                raw_imp_src = imp_f.read()
            imp_src = _load_qml_js_source(imp_path)
            fn_names = re.findall(r'^function\s+([A-Za-z0-9_]+)\s*\(', raw_imp_src, flags=re.M)
            var_names = re.findall(r'^(?:var|let|const)\s+([A-Za-z0-9_]+)\s*=', raw_imp_src, flags=re.M)
            exports = ", ".join(dict.fromkeys(fn_names + var_names))
            out_lines.append(f"const {alias} = (() => {{\n{imp_src}\nreturn {{ {exports} }};\n}})();")
            continue
        out_lines.append(line)
    return "\n".join(out_lines)


def _run_qml_js(rel_path: str, expr: str):
    runtime = _find_js_runtime()
    if not runtime:
        raise unittest.SkipTest("Neither bun nor node is available to run JS helper tests")
    full_path = os.path.join(REPO_ROOT, rel_path)
    cleaned = _load_qml_js_source(full_path)
    script = f"{cleaned}\nconsole.log(JSON.stringify((() => {{ {expr} }})()));\n"
    res = subprocess.run(
        [runtime, "-e", script],
        capture_output=True,
        text=True,
        check=True,
    )
    return json.loads(res.stdout.strip().splitlines()[-1])


class TestQmlJsHelpers(unittest.TestCase):
    def test_lockscreen_parse_awww_query(self):
        out = _run_qml_js(
            "overlays/LockScreenLogic.js",
            r'''
            const sample = ": eDP-1: 1600x900, scale: 1.2, currently displaying: image: /home/user/wp.png\n" +
                           "DP-1: 2560x1440, scale: 1.0, image: /home/user/wp2.jpg\n";
            return parseAwwwQuery(sample);
            ''',
        )
        self.assertEqual(out["firstUrl"], "file:///home/user/wp.png")
        self.assertEqual(out["map"]["eDP-1"], "file:///home/user/wp.png")
        self.assertEqual(out["map"]["DP-1"], "file:///home/user/wp2.jpg")

    def test_lockscreen_wallpaper_for_screen_fallback(self):
        out = _run_qml_js(
            "overlays/LockScreenLogic.js",
            '''
            const root = { wallpaperUrl: "file:///fallback.png", wallpaperByOutput: { "DP-1": "file:///dp1.png" } };
            return {
                matched: wallpaperForScreen(root, { name: "DP-1" }),
                fallback: wallpaperForScreen(root, { name: "HDMI-A-1" }),
            };
            ''',
        )
        self.assertEqual(out["matched"], "file:///dp1.png")
        self.assertEqual(out["fallback"], "file:///fallback.png")

    def test_lockscreen_grace_window_expires_across_suspend(self):
        out = _run_qml_js(
            "overlays/LockScreenLogic.js",
            '''
            const t0 = 1798402660000;
            return {
                active: isGraceWindowValid(5, t0, t0 + 2000, true),
                expiredAfterSuspend: isGraceWindowValid(5, t0, t0 + 3600000, true),
                expiredAtBoundary: isGraceWindowValid(5, t0, t0 + 5000, true),
                backwardJumpFailClosed: isGraceWindowValid(5, t0, t0 - 5000, true),
                timerStopped: isGraceWindowValid(5, t0, t0 + 1000, false),
                zeroGrace: isGraceWindowValid(0, t0, t0 + 1000, true),
            };
            ''',
        )
        self.assertTrue(out["active"])
        self.assertFalse(out["expiredAfterSuspend"])
        self.assertFalse(out["expiredAtBoundary"])
        self.assertFalse(out["backwardJumpFailClosed"])
        self.assertFalse(out["timerStopped"])
        self.assertFalse(out["zeroGrace"])

    def test_wifi_helper_signal_and_channel(self):
        out = _run_qml_js(
            "services/WifiHelper.js",
            '''
            return {
                ch5: formatChannelInfo(36, "a"),
                ch24: formatChannelInfo(6, "bg"),
                chZero: formatChannelInfo(0, "a"),
                gHigh: signalGlyph(0.9),
                gLow: signalGlyph(0.1),
            };
            ''',
        )
        self.assertEqual(out["ch5"], "Ch 36 (5 GHz)")
        self.assertEqual(out["ch24"], "Ch 6 (2.4 GHz)")
        self.assertEqual(out["chZero"], "")
        self.assertEqual(out["gHigh"], "wifi-high")
        self.assertEqual(out["gLow"], "wifi-low")

    def test_notification_status_icons_use_lucide_names(self):
        out = _run_qml_js(
            "services/NotificationDaemonHelpers.js",
            '''
            return {
                volumeMuted: statusGlyph({}, {}, { summary: "Volume", body: "Muted" }),
                volumeLow: statusGlyph({}, {}, { summary: "Volume", body: "20%" }),
                brightness: statusGlyph({}, {}, { summary: "Brightness", body: "45%" }),
                microphone: statusGlyph({}, {}, { summary: "Microphone", body: "Muted" }),
                airplane: statusGlyph({}, {}, { summary: "Flight mode", body: "" }),
            };
            ''',
        )
        self.assertEqual(out["volumeMuted"], "volume-x")
        self.assertEqual(out["volumeLow"], "volume-1")
        self.assertEqual(out["brightness"], "sun-medium")
        self.assertEqual(out["microphone"], "mic-off")
        self.assertEqual(out["airplane"], "plane")

    def test_clipboard_link_detection_and_metadata(self):
        out = _run_qml_js(
            "launcher/LauncherHelpers.js",
            r"""
            const html = '<html><head><title>Example &amp; Demo</title>' +
                '<meta property="og:title" content="OG Title" />' +
                '<meta name="description" content="A short description." />' +
                '<meta property="og:image" content="/img/preview.png" />' +
                '<link rel="icon" href="/favicon.ico" /></head></html>';
            const meta = parseLinkMeta(html);
            return {
                url: detectUrl("https://example.com/path?a=1"),
                notUrl: detectUrl("hello https://example.com"),
                swatch: detectUrl("#aabbcc"),
                domain: linkDomain("https://www.Example.com:443/path"),
                resolvedRoot: resolveLinkUrl("https://example.com/path/page", "/favicon.ico"),
                resolvedRel: resolveLinkUrl("https://example.com/path/page", "img/a.png"),
                meta: meta,
            };
            """,
        )
        self.assertEqual(out["url"], "https://example.com/path?a=1")
        self.assertEqual(out["notUrl"], "")
        self.assertEqual(out["swatch"], "")
        self.assertEqual(out["domain"], "example.com")
        self.assertEqual(out["resolvedRoot"], "https://example.com/favicon.ico")
        self.assertEqual(out["resolvedRel"], "https://example.com/img/a.png")
        self.assertEqual(out["meta"]["title"], "Example & Demo")
        self.assertEqual(out["meta"]["description"], "A short description.")
        self.assertEqual(out["meta"]["image"], "/img/preview.png")
        self.assertEqual(out["meta"]["favicon"], "/favicon.ico")

    def test_launcher_key_handler_plain_jk_reaches_search(self):
        out = _run_qml_js(
            "launcher/LauncherKeyHandler.js",
            r"""
            const Q = {
                ControlModifier: 0x04000000,
                AltModifier: 0x08000000,
                ShiftModifier: 0x02000000,
                Key_J: 0x4a, Key_K: 0x4b, Key_H: 0x48, Key_L: 0x4c,
                Key_B: 0x42, Key_P: 0x50, Key_N: 0x4e, Key_E: 0x45,
                Key_C: 0x43, Key_Y: 0x59, Key_O: 0x4f, Key_D: 0x44,
                Key_Return: 0x01000004, Key_Enter: 0x01000005, Key_Escape: 0x01000000,
                Key_Tab: 0x01000001, Key_Backtab: 0x01000002,
                Key_Down: 0x01000015, Key_Up: 0x01000016,
                Key_Left: 0x01000012, Key_Right: 0x01000014,
                Key_PageDown: 0x01000017, Key_PageUp: 0x01000018,
                Key_Backspace: 0x01000003, Key_Delete: 0x01000007,
                Key_Home: 0x01000010, Key_End: 0x01000011,
                Key_1: 0x31, Key_7: 0x37, Key_Q: 0x51, Key_R: 0x52, Key_S: 0x53,
                Key_T: 0x54, Key_F: 0x46, Key_Slash: 0x2f, Key_Space: 0x20,
                Key_A: 0x41, Key_I: 0x49, Key_M: 0x4d, Key_U: 0x55,
                Key_W: 0x57, Key_X: 0x58, Key_V: 0x56, Key_Z: 0x5a, Key_G: 0x47,
                Key_0: 0x30
            };
            function makeCtx() {
                return {
                    confirmKey: "", collapsed: false, widgetsMode: false, widgetDataMode: false,
                    wallpaperGrid: false, actionsOpen: false, mode: "all", grid: false,
                    searchText: "", actions: [], current: null, resultsLength: 0,
                    moved: [], move(n) { this.moved.push(n); },
                    expandCollapsed() {}, setMode() {}, dismiss() {}, cycleMode() {},
                    moveToCtx() {}, toggleActionsOpen() {}, setActionsOpen() {},
                    runAction() {}, currentActionsLength: 0,
                };
            }
            const plainCtx = makeCtx();
            const plain = { key: Q.Key_K, modifiers: 0, accepted: true, text: "k" };
            handleKey(plain, plainCtx, Q);
            const altCtx = makeCtx();
            const alt = { key: Q.Key_K, modifiers: Q.AltModifier, accepted: true, text: "" };
            handleKey(alt, altCtx, Q);
            return { plainAccepted: plain.accepted, plainMoved: plainCtx.moved, altAccepted: alt.accepted, altMoved: altCtx.moved };
            """,
        )
        self.assertFalse(out["plainAccepted"])
        self.assertEqual(out["plainMoved"], [])
        self.assertTrue(out["altAccepted"])
        self.assertEqual(out["altMoved"], [-1])

    def test_bar_contrast_wcag_math(self):
        out = _run_qml_js(
            "bar/BarContrastHelper.js",
            '''
            return {
                bwRatio: Math.round(contrastRatio(1.0, 0.0) * 10) / 10,
                sameRatio: contrastRatio(0.5, 0.5),
                stop0: snapToOpacityStop(0.1),
                stop35: snapToOpacityStop(0.4),
                stop70: snapToOpacityStop(0.72),
                stop100: snapToOpacityStop(0.95),
            };
            ''',
        )
        self.assertEqual(out["bwRatio"], 21.0)
        self.assertEqual(out["sameRatio"], 1.0)
        self.assertEqual(out["stop0"], 0.0)
        self.assertEqual(out["stop35"], 0.35)
        self.assertEqual(out["stop70"], 0.70)
        self.assertEqual(out["stop100"], 1.0)

    def test_shell_state_dock_clients_and_active_address(self):
        out = _run_qml_js(
            "services/ShellStateHelper.js",
            r"""
            const monitors = [{
                id: 0, name: "eDP-1", width: 1920, height: 1080, scale: 1.0,
                transform: 0, reserved: [0, 22, 0, 0], focused: true,
                activeWorkspace: { id: 1, name: "1" }
            }];
            const clients = [
                {
                    address: "0x55E5FCB505A0", mapped: true, hidden: false,
                    class: "spotifast", initialClass: "spotifast", title: "Music",
                    workspace: { id: 2, name: "2" }, monitor: 0, floating: true,
                    fullscreen: 0, at: [12, 34], size: [1200, 800], focusHistoryID: 2
                },
                {
                    address: "55e5fac5abe0", mapped: true, hidden: false,
                    class: "com.t3tools.T3Code", initialClass: "com.t3tools.T3Code", title: "T3",
                    workspace: { id: 1, name: "1" }, monitor: 0, floating: false,
                    fullscreen: 0, at: [0, 22], size: [1920, 1058], focusHistoryID: 0
                },
                {
                    address: "0xabc123", mapped: true, hidden: true,
                    class: "org.gnome.Nautilus", initialClass: "org.gnome.Nautilus", title: "Files",
                    workspace: { id: -99, name: "special:minimized" }, monitor: 0, floating: true,
                    fullscreen: 0, at: [50, 50], size: [800, 600], focusHistoryID: 1
                }
            ];
            const active = { address: "55E5FAC5ABE0", fullscreen: 0 };
            const raw = JSON.stringify(monitors) + "\n" + JSON.stringify(clients) + "\n" + JSON.stringify(active);
            return parseOcclusionBatch(raw);
            """,
        )
        self.assertEqual(out["activeWindowAddress"], "0x55e5fac5abe0")
        self.assertEqual(len(out["dockClients"]), 3)
        self.assertEqual(out["dockClients"][0]["address"], "0x55e5fac5abe0")
        self.assertEqual(out["dockClients"][0]["monitorName"], "eDP-1")
        self.assertEqual(out["dockClients"][1]["address"], "0xabc123")
        self.assertTrue(out["dockClients"][1]["minimized"])
        self.assertEqual(out["dockClients"][2]["address"], "0x55e5fcb505a0")
        self.assertEqual(len(out["hyprClients"]), 2)

    def test_launcher_settings_search_deep_links(self):
        out = _run_qml_js(
            "launcher/LauncherItemsBuilder.js",
            r"""
            const catalog = [
                { id: "general-dock", title: "Dock Settings", subtitle: "Bar & Shell › Dock", view: "general", page: "dock", glyph: "panel-bottom", kw: "dock dodge windows icon size pinned apps" },
                { id: "launcher-folders", title: "Folders & Exclusions", subtitle: "Launcher › dsearch", view: "launcher", page: "folders", glyph: "folder", kw: "folders excluded ignored file types extensions" },
                { id: "display", title: "Display & Monitors", subtitle: "Control Center", view: "display", page: "", glyph: "monitor", kw: "display monitor refresh rate night light" }
            ];
            const opened = [];
            const ctx = {
                settingsCatalog: catalog,
                helpers: {
                    scoreText: (txt, terms) => {
                        const low = String(txt || "").toLowerCase();
                        for (let i = 0; i < terms.length; i++) if (low.indexOf(terms[i]) < 0) return null;
                        return { s: 400, hits: [] };
                    }
                },
                isPinned: () => false,
                togglePinned: () => {},
                frecencyBoost: () => 0,
                openSettings: (v, p) => opened.push([v, p])
            };
            const byTitle = settingsItems(["dock"], 6, ctx);
            const byKw = settingsItems(["ignored", "file"], 6, ctx);
            byTitle[0].actions[0].run();
            byKw[0].actions[0].run();
            return {
                titleMatch: byTitle.map(x => x.key),
                kwMatch: byKw.map(x => x.key),
                opened: opened
            };
            """,
        )
        self.assertEqual(out["titleMatch"], ["setting:general-dock"])
        self.assertEqual(out["kwMatch"], ["setting:launcher-folders"])
        self.assertEqual(out["opened"], [["general", "dock"], ["launcher", "folders"]])

    def test_shell_state_memoization_helpers(self):
        out = _run_qml_js(
            "services/ShellStateHelper.js",
            r"""
            const c1 = [{ address: "0x1", monitorName: "eDP-1", wsId: 1, title: "A", className: "foot", initialClass: "foot", floating: false, fullscreen: false, minimized: false, at: [0, 0], size: [100, 100], focusHistoryID: 0 }];
            const c2 = [{ address: "0x1", monitorName: "eDP-1", wsId: 1, title: "A", className: "foot", initialClass: "foot", floating: false, fullscreen: false, minimized: false, at: [0, 0], size: [100, 100], focusHistoryID: 0 }];
            const c3 = [{ address: "0x1", monitorName: "eDP-1", wsId: 1, title: "B", className: "foot", initialClass: "foot", floating: false, fullscreen: false, minimized: false, at: [0, 0], size: [100, 100], focusHistoryID: 0 }];
            return {
                boolEqSame: shallowBoolMapEqual({ "eDP-1": true, "DP-1": false }, { "eDP-1": true, "DP-1": false }),
                boolEqDiffVal: shallowBoolMapEqual({ "eDP-1": true }, { "eDP-1": false }),
                boolEqDiffLen: shallowBoolMapEqual({ "eDP-1": true }, { "eDP-1": true, "DP-1": false }),
                sigSame: clientsSignature(c1) === clientsSignature(c2),
                sigDiff: clientsSignature(c1) !== clientsSignature(c3),
            };
            """,
        )
        self.assertTrue(out["boolEqSame"])
        self.assertFalse(out["boolEqDiffVal"])
        self.assertFalse(out["boolEqDiffLen"])
        self.assertTrue(out["sigSame"])
        self.assertTrue(out["sigDiff"])

    def test_hypr_settings_prototype_pollution_and_nan_guards(self):
        out = _run_qml_js(
            "services/HyprSettingsHelper.js",
            r"""
            const lua = formatOverridesLua({
                "__proto__.polluted": 1,
                "constructor.bad": 2,
                "general.prototype": 3,
                "general.gaps_in": 6,
                "decoration.active_opacity": NaN,
                "decoration.inactive_opacity": Infinity,
            });
            return {
                protoValid: isValidLuaPath("__proto__.x"),
                ctorValid: isValidLuaPath("constructor.x"),
                protoLeafValid: isValidLuaPath("a.prototype"),
                normalValid: isValidLuaPath("general.gaps_in"),
                nanLit: luaLiteral(NaN),
                infLit: luaLiteral(Infinity),
                lua: lua,
                polluted: ({}).polluted === 1,
            };
            """,
        )
        self.assertFalse(out["protoValid"])
        self.assertFalse(out["ctorValid"])
        self.assertFalse(out["protoLeafValid"])
        self.assertTrue(out["normalValid"])
        self.assertEqual(out["nanLit"], "0")
        self.assertEqual(out["infLit"], "0")
        self.assertNotIn("__proto__", out["lua"])
        self.assertNotIn("NaN", out["lua"])
        self.assertNotIn("Infinity", out["lua"])
        self.assertIn("gaps_in = 6", out["lua"])
        self.assertFalse(out["polluted"])

    def test_widget_registry_security_guards(self):
        out = _run_qml_js(
            "services/WidgetRegistryHelper.js",
            r"""
            const built = buildSaveSettingsShell({
                goodKey: "val",
                undefKey: undefined,
                "bad;key": "x",
            });
            return {
                launchHighRisk: isHighRiskPermission("launch"),
                execHighRisk: isHighRiskPermission("exec"),
                storageHighRisk: isHighRiskPermission("storage"),
                tokenGood: isSafeToken("widget_1.a-b"),
                tokenBad: isSafeToken("../evil"),
                built: built,
            };
            """,
        )
        self.assertTrue(out["launchHighRisk"])
        self.assertTrue(out["execHighRisk"])
        self.assertFalse(out["storageHighRisk"])
        self.assertTrue(out["tokenGood"])
        self.assertFalse(out["tokenBad"])
        self.assertIn("goodKey", out["built"])
        self.assertNotIn("undefKey", out["built"])
        self.assertNotIn("bad;key", out["built"])

    def test_launcher_public_host_and_file_uri_encoding(self):
        out = _run_qml_js(
            "launcher/LauncherHelpers.js",
            r"""
            return {
                pub: isPublicWebHost("example.com"),
                pubSub: isPublicWebHost("docs.archlinux.org"),
                localhost: isPublicWebHost("localhost"),
                ip4: isPublicWebHost("127.0.0.1"),
                lan: isPublicWebHost("192.168.1.1"),
                ipv6: isPublicWebHost("[::1]"),
                singleLabel: isPublicWebHost("intranet"),
                localTld: isPublicWebHost("router.local"),
                encoded: encodeFileUriPath("/home/u/My #1 Doc 50%.pdf"),
            };
            """,
        )
        self.assertTrue(out["pub"])
        self.assertTrue(out["pubSub"])
        self.assertFalse(out["localhost"])
        self.assertFalse(out["ip4"])
        self.assertFalse(out["lan"])
        self.assertFalse(out["ipv6"])
        self.assertFalse(out["singleLabel"])
        self.assertFalse(out["localTld"])
        self.assertEqual(out["encoded"], "/home/u/My%20%231%20Doc%2050%25.pdf")

    def test_settings_catalog_grouping_and_search(self):
        out = _run_qml_js(
            "settings/SettingsCatalog.js",
            r"""
            const layoutGroups = groupItems("layout", "", false);
            const searchGroups = groupItems("layout", "touchpad scroll", false);
            return {
                catIds: CATEGORIES.map(c => c.id),
                validHit: validCategoryId("input"),
                validKb: validCategoryId("keyboard"),
                validFallback: validCategoryId("about"),
                layoutGroupTitles: layoutGroups.map(g => g.title),
                searchMatches: searchGroups.reduce((acc, g) => acc.concat(g.items.map(i => i.id)), []),
                fmtPct: formatValue({ kind: "float", pct: true, step: 0.05 }, 0.55),
                fmtBool: formatValue({ kind: "bool" }, true),
            };
            """,
        )
        self.assertNotIn("about", out["catIds"])
        self.assertIn("mouse", out["catIds"])
        self.assertIn("keyboard", out["catIds"])
        self.assertEqual(out["validHit"], "mouse")
        self.assertEqual(out["validKb"], "keyboard")
        self.assertEqual(out["validFallback"], "appearance")
        self.assertEqual(
            out["layoutGroupTitles"],
            ["Workspace Layout", "Dwindle Layout", "Master Layout", "Scrolling Layout", "Floating Window Snapping"],
        )
        self.assertIn("natural_scroll", out["searchMatches"])
        self.assertIn("tp_scroll", out["searchMatches"])
        self.assertEqual(out["fmtPct"], "55%")
        self.assertEqual(out["fmtBool"], "ON")

    def test_desktop_stack_hydration_ignores_active_drag(self):
        out = _run_qml_js(
            "widgets/DesktopStackHelpers.js",
            r"""
            let switches = 0;
            const weatherItem = {
                x: 500, y: 300, width: 268, height: 132,
                dragging: true, resizing: false, hasData: false,
                stackId: "s1", stackCount: 2, stackIndex: 0,
                stackMemberNames: [], stackSwitchDir: 1, isStackTop: true,
            };
            const mediaItem = {
                x: 500, y: 300, width: 268, height: 132,
                dragging: false, resizing: false, hasData: true,
                stackId: "s1", stackCount: 2, stackIndex: 0,
                stackMemberNames: [], stackSwitchDir: 1, isStackTop: false,
            };
            const loaders = [
                { active: true, modelData: { id: "weather" }, item: weatherItem, z: 10 },
                { active: true, modelData: { id: "media" }, item: mediaItem, z: 1 },
            ];
            const root = {
                screenName: "eDP-1", isPrimaryScreen: true, topZ: 10,
                stackSwitchDirs: {}, _prevHasData: { media: false, weather: true },
            };
            const ctx = {
                config: {
                    desktopWidgetStacks: [{ id: "s1", members: ["weather", "media"], activeIndex: 0, screen: "eDP-1" }],
                    setStackActiveIndex: () => { switches += 1; },
                },
                widgetRegistry: { byId: (id) => ({ id, name: id }) },
                widgetRepeater: { count: 2, itemAt: (i) => loaders[i] },
            };
            handleWidgetHydrationChange(root, ctx, "media", true);
            weatherItem.dragging = false;
            root._prevHasData = { media: false, weather: true };
            handleWidgetHydrationChange(root, ctx, "media", true);
            return { switches };
            """,
        )
        self.assertEqual(out["switches"], 1)

    def test_desktop_clamped_spacing_prevents_bottom_stacking(self):
        out = _run_qml_js(
            "widgets/DesktopStackHelpers.js",
            r"""
            // Two 102px tall desktop file icons near the bottom of a 1080p screen (topSafe=50, maxY=1072)
            const bottomTwo = computeClampedLinearLayout([102, 102], 950, 16, 50, 1072);
            // Overflowing total height shrinks gap instead of overlapping items
            const tight = computeClampedLinearLayout([100, 100, 100], 200, 40, 50, 380);
            // Grid near bottom-right shifts origin inward so rows/columns don't stack
            const grid = computeClampedGridLayout(1800, 960, 2, 2, 96, 102, 16, 8, 1912, 50, 1072);
            return { bottomTwo, tight, grid };
            """,
        )
        pos = out["bottomTwo"]["positions"]
        self.assertEqual(out["bottomTwo"]["gap"], 16)
        self.assertEqual(pos[1] - (pos[0] + 102), 16)
        self.assertLessEqual(pos[1] + 102, 1072)
        self.assertGreaterEqual(pos[0], 50)

        tight_pos = out["tight"]["positions"]
        self.assertEqual(out["tight"]["gap"], 15)
        self.assertEqual(tight_pos[0], 50)
        self.assertEqual(tight_pos[1], 165)
        self.assertEqual(tight_pos[2], 280)

        g = out["grid"]
        self.assertLessEqual(g["originX"] + 2 * 96 + g["gapX"], 1912)
        self.assertLessEqual(g["originY"] + 2 * 102 + g["gapY"], 1072)

    def test_sync_desktop_dir_entries_adds_preserves_and_prunes(self):
        out = _run_qml_js(
            "ConfigDesktopHelper.js",
            r"""
            let saves = 0;
            const root = {
                homeDir: "/home/u",
                desktopWidgets: {},
                desktopWidgetsByMonitor: {},
                desktopFolders: [],
                desktopWidgetStacks: [],
                desktopClockX: 40, desktopClockY: 80,
                desktopSystemX: 40, desktopSystemY: 220,
                desktopLayoutRevision: 0,
                save: () => { saves += 1; },
            };
            const screens = [{ name: "eDP-1", width: 1920, height: 1080 }];
            const entries1 = [
                { name: "steam.desktop", path: "/home/u/Desktop/steam.desktop", isDir: false },
                { name: "Notes", path: "/home/u/Desktop/Notes", isDir: true },
            ];
            const changed1 = syncDesktopDirEntries(root, screens, entries1, "eDP-1");
            const countAfterAdd = root.desktopFolders.length;
            // Move steam.desktop to a custom dragged position
            root.desktopFolders[0].x = 777;
            root.desktopFolders[0].y = 444;
            // Re-sync with same files -> no-op, preserves position, zero extra saves
            const changed2 = syncDesktopDirEntries(root, screens, entries1, "eDP-1");
            const movedPos = { x: root.desktopFolders[0].x, y: root.desktopFolders[0].y };
            // Delete Notes from ~/Desktop -> pruned automatically
            const changed3 = syncDesktopDirEntries(root, screens, [entries1[0]], "eDP-1");
            const remaining = root.desktopFolders.map(f => ({ label: f.label, isFile: f.isFile, sync: !!f.desktopDirSync }));
            return { changed1, changed2, changed3, countAfterAdd, movedPos, remaining, saves };
            """,
        )
        self.assertTrue(out["changed1"])
        self.assertFalse(out["changed2"])
        self.assertTrue(out["changed3"])
        self.assertEqual(out["countAfterAdd"], 2)
        self.assertEqual(out["movedPos"], {"x": 777, "y": 444})
        self.assertEqual(out["remaining"], [{"label": "steam.desktop", "isFile": True, "sync": True}])
        self.assertEqual(out["saves"], 2)

    def test_parse_desktop_entry_and_exec_args(self):
        out = _run_qml_js(
            "widgets/WidgetUtils.js",
            r"""
            const sample = [
                "[Desktop Entry]",
                "Name=Steam",
                "Name[fr]=Steam FR",
                "Comment=Application for playing games",
                "Comment[de]=Deutsch",
                'Exec=/usr/bin/steam --title "My Game" %U %i %c %%',
                "Icon=steam",
                "Terminal=false",
                "Type=Application",
                "Path=/home/u/Games",
                "Actions=Store;BigPicture;",
                "",
                "[Desktop Action Store]",
                "Name=Store",
                "Exec=steam steam://store",
                "",
                "[Desktop Action BigPicture]",
                "Name=Big Picture",
                "Exec=steam -tenfoot",
            ].join("\n");
            const parsed = parseDesktopEntry(sample);
            const argv = parseDesktopExecArgs(parsed.exec, "/home/u/Desktop/steam.desktop", parsed.name, parsed.icon);
            return { parsed, argv };
            """,
        )
        p = out["parsed"]
        self.assertTrue(p["valid"])
        self.assertEqual(p["name"], "Steam")
        self.assertEqual(p["comment"], "Application for playing games")
        self.assertEqual(p["icon"], "steam")
        self.assertEqual(p["workDir"], "/home/u/Games")
        self.assertFalse(p["terminal"])
        self.assertEqual([a["name"] for a in p["actions"]], ["Store", "Big Picture"])
        self.assertEqual(
            out["argv"],
            ["/usr/bin/steam", "--title", "My Game", "--icon", "steam", "Steam", "%"],
        )

    def test_desktop_non_overlapping_pos_avoids_docks_widgets_and_files(self):
        out = _run_qml_js(
            "widgets/DesktopStackHelpers.js",
            r"""
            const obstacles = [
                { x: 100, y: 100, w: 268, h: 132 }, // a desktop widget
                { x: 400, y: 300, w: 96, h: 102 },  // another desktop file
            ];
            // Dropping a 96x102 file right on top of the widget pushes it cleanly outside with zero overlap
            const onWidget = resolveNonOverlappingPos(150, 120, 96, 102, obstacles, 72, 1848, 48, 1012, 8);
            // Dropping a file behind a left dock (x=10) clamps it clear of the left safe bound (72)
            const behindLeftDock = resolveNonOverlappingPos(10, 500, 96, 102, obstacles, 72, 1848, 48, 1012, 8);
            // Dropping a file behind a bottom dock (y=980) clamps it above bottom safe bound (1012 - 102 = 910)
            const behindBottomDock = resolveNonOverlappingPos(600, 980, 96, 102, obstacles, 72, 1848, 48, 1012, 8);
            return { onWidget, behindLeftDock, behindBottomDock };
            """,
        )
        ow = out["onWidget"]
        # Must not overlap widget {100..368, 100..232}
        overlaps_widget = (ow["x"] < 368 and ow["x"] + 96 > 100 and ow["y"] < 232 and ow["y"] + 102 > 100)
        self.assertFalse(overlaps_widget)
        self.assertGreaterEqual(ow["x"], 72)
        self.assertGreaterEqual(ow["y"], 48)
        self.assertEqual(out["behindLeftDock"]["x"], 72)
        self.assertEqual(out["behindBottomDock"]["y"], 910)

    def test_shell_geometry_popup_anchor_and_osd_alignment(self):
        out = _run_qml_js(
            "services/PopupAnchor.js",
            r"""
            const bottomDock = computeSafeMetrics({
                showDock: true,
                dockPosition: "bottom",
                dockIconSize: 28,
                dockStyle: "panel",
                dockOffset: false,
                barHeight: 32,
                barMargin: 0,
                popupGapTop: 12,
                popupGapRight: 12,
                popupGapLeft: 12,
                windowGapBottom: 11,
            });
            const osdNoDock = computeOsdBottomMargin(bottomDock, 0);
            const osdAboveDock = computeOsdBottomMargin(bottomDock, 48);

            const rightDock = computeSafeMetrics({
                showDock: true,
                dockPosition: "right",
                dockIconSize: 36,
                dockStyle: "floating",
                dockOffset: true,
                barHeight: 32,
                barMargin: 4,
                popupGapTop: 12,
                popupGapRight: 12,
                popupGapLeft: 12,
                windowGapBottom: 11,
            });

            // Top bar right-tray module anchors near right edge, never center
            const trayPopup = computePopupAnchor({
                barEdge: "top",
                anchorX: 1480,
                anchorY: 0,
                anchorW: 90,
                anchorH: 32,
                popupW: 340,
                popupH: 420,
                screenW: 1600,
                screenH: 900,
                gravity: "left",
                gapTop: 12,
                gapLeft: 12,
                gapRight: 12,
            });
            // Context menu near bottom-right clamps cleanly above bottom dock
            const ctxClamped = clampContextMenu(1550, 880, 240, 300, 1600, 900, {
                top: bottomDock.desktopSafeTop,
                bottom: bottomDock.desktopSafeBottom,
                left: bottomDock.desktopSafeLeft,
                right: bottomDock.desktopSafeRight,
            });
            return { bottomDock, osdNoDock, osdAboveDock, rightDock, trayPopup, ctxClamped };
            """,
        )
        b = out["bottomDock"]
        self.assertEqual(b["effectiveDockPos"], "bottom")
        self.assertEqual(b["dockBarThickness"], 48)
        self.assertEqual(b["dockWindowOffset"], 0)
        self.assertEqual(b["dockReservedBand"], 48)
        self.assertFalse(b["notificationsAtBottom"])
        self.assertEqual(b["notificationTopMargin"], 44)
        self.assertEqual(b["desktopSafeBottom"], 60)
        # OSD clears bottom dock inset cleanly
        self.assertEqual(out["osdNoDock"], 15)
        self.assertEqual(out["osdAboveDock"], 63)
        # Right floating dock puts notifications top-right clear of dock
        rd = out["rightDock"]
        self.assertFalse(rd["notificationsAtBottom"])
        self.assertEqual(rd["notificationTopMargin"], 48)
        self.assertEqual(rd["notificationRightMargin"], 76)
        # Tray popup aligns under right-side module (1480 + 90 - 340 = 1230), not centered
        self.assertEqual(out["trayPopup"]["left"], 1230)
        # Context menu clamped clear of right edge & 60px bottom safe band
        self.assertEqual(out["ctxClamped"]["x"], 1348)
        self.assertEqual(out["ctxClamped"]["y"], 540)

    def test_desktop_entity_model_classification_and_menu_clamping(self):
        out = _run_qml_js(
            "widgets/DesktopEntityModel.js",
            r"""
            const pdf = classifyDesktopEntry(true, "/home/u/Desktop/notes.pdf", null);
            const app = classifyDesktopEntry(true, "/home/u/Desktop/steam.desktop", { valid: true, name: "Steam" });
            const dir = classifyDesktopEntry(false, "/home/u/Desktop/Projects", null);
            const clamped = clampMenuRelativeToAnchor(
                1480, 780, 96, 248, 300, 1600, 900,
                { top: 12, bottom: 60, left: 12, right: 12 }, 10
            );
            return { pdf, app, dir, clamped };
            """,
        )
        # PDF file NEVER gets folder style editor or folder peek
        self.assertEqual(out["pdf"]["kind"], "file")
        self.assertFalse(out["pdf"]["canEditFolderStyle"])
        self.assertFalse(out["pdf"]["canPeekFolder"])
        self.assertTrue(out["pdf"]["hasNativeFileMenu"])
        # .desktop entry gets native desktop_app classification
        self.assertEqual(out["app"]["kind"], "desktop_app")
        self.assertTrue(out["app"]["canLaunchDesktopApp"])
        self.assertFalse(out["app"]["canEditFolderStyle"])
        # Folder gets folder editor & quick-peek
        self.assertEqual(out["dir"]["kind"], "folder")
        self.assertTrue(out["dir"]["canEditFolderStyle"])
        self.assertTrue(out["dir"]["canPeekFolder"])
        self.assertFalse(out["dir"]["hasNativeFileMenu"])
        # Menu near bottom-right flips left and clamps above the 60px bottom safe zone
        self.assertTrue(out["clamped"]["opensLeft"])
        self.assertEqual(out["clamped"]["x"], -258)
        # absY = 780 + y -> must satisfy absY + 300 <= 900 - 60 = 840 => y <= -240
        self.assertEqual(out["clamped"]["y"], -240)

    def test_dock_projection_unpinned_order_stable_on_focus_and_peek_labels(self):
        out = _run_qml_js(
            "dock/DockProjection.js",
            r"""
            const tracker = { order: {}, seq: 0 };
            const makeItems = (clients, activeAddr) => {
                const groups = buildRunningGroups(clients, activeAddr, () => null);
                return buildDockItems({
                    pinnedApps: ["ghostty"],
                    pinnedFiles: ["/home/u/notes.pdf"],
                    runningGroups: groups,
                    unpinnedTracker: tracker,
                    fileDisplayName: (p) => p.split("/").pop(),
                });
            };
            // Frame 1: Spotify focused first, then T3Code, then Scrivano
            const frame1 = makeItems([
                { address: "0x1", className: "Spotify", focusHistoryID: 0 },
                { address: "0x2", className: "T3Code", focusHistoryID: 1 },
                { address: "0x3", className: "Scrivano", focusHistoryID: 2 },
            ], "0x1");
            // Frame 2: Focus switches to Scrivano (now focusHistoryID=0 -> first in dockClients!)
            const frame2 = makeItems([
                { address: "0x3", className: "Scrivano", focusHistoryID: 0 },
                { address: "0x1", className: "Spotify", focusHistoryID: 1 },
                { address: "0x2", className: "T3Code", focusHistoryID: 2 },
            ], "0x3");
            // Frame 3: Spotify closes, then reopens in Frame 4 -> rejoins at the end
            const frame3 = makeItems([
                { address: "0x3", className: "Scrivano", focusHistoryID: 0 },
                { address: "0x2", className: "T3Code", focusHistoryID: 1 },
            ], "0x3");
            const frame4 = makeItems([
                { address: "0x4", className: "Spotify", focusHistoryID: 0 },
                { address: "0x3", className: "Scrivano", focusHistoryID: 1 },
                { address: "0x2", className: "T3Code", focusHistoryID: 2 },
            ], "0x4");

            const unpinnedKeys = (items) => items.filter(x => x.kind === "app" && !x.pinned).map(x => x.key);
            const labels = [1, 9, 10, 11, 35, 36].map(slotNumberToLabel);
            return {
                f1: unpinnedKeys(frame1),
                f2: unpinnedKeys(frame2),
                f2Focused: frame2.find(x => x.key === "scrivano").focused,
                f3: unpinnedKeys(frame3),
                f4: unpinnedKeys(frame4),
                slots: frame1.filter(x => x.kind !== "divider").map(x => x.slotNumber),
                labels,
            };
            """,
        )
        # Focus switch MUST NOT swap unpinned positions!
        self.assertEqual(out["f1"], ["spotify", "t3code", "scrivano"])
        self.assertEqual(out["f2"], ["spotify", "t3code", "scrivano"])
        self.assertTrue(out["f2Focused"])
        # Closing Spotify prunes it; reopening places it cleanly at the end
        self.assertEqual(out["f3"], ["t3code", "scrivano"])
        self.assertEqual(out["f4"], ["t3code", "scrivano", "spotify"])
        # Slot numbers skip dividers (1 pinned + 3 unpinned + 1 file = slots 1..5)
        self.assertEqual(out["slots"], [1, 2, 3, 4, 5])
        # Peek labels cover 1..9 then A..Z (slots 1..35)
        self.assertEqual(out["labels"], ["1", "9", "A", "B", "Z", ""])

    def test_launcher_sub_settings_search_covers_all_tabs(self):
        out = _run_qml_js(
            "launcher/LauncherConstants.js",
            r"""
            const find = (q) => {
                const toks = q.toLowerCase().split(/\s+/);
                const matches = SETTINGS_CATALOG.filter(st => {
                    const hay = (st.title + " " + (st.subtitle || "") + " " + (st.kw || "")).toLowerCase();
                    return toks.every(t => hay.indexOf(t) >= 0);
                });
                matches.sort((a, b) => {
                    const at = a.title.toLowerCase();
                    const bt = b.title.toLowerCase();
                    const aTitle = toks.every(t => at.indexOf(t) >= 0) ? 1 : 0;
                    const bTitle = toks.every(t => bt.indexOf(t) >= 0) ? 1 : 0;
                    return bTitle - aTitle;
                });
                return matches[0] || null;
            };
            return {
                totalCount: SETTINGS_CATALOG.length,
                barLayout: find("bar layout"),
                openedSquare: find("opened item square"),
                dockVis: find("auto hide dock"),
                hotspot: find("hotspot repeater"),
                overAmp: find("over amplification"),
                chargeLimit: find("charge threshold"),
                borderless: find("borderless solo"),
                windowRules: find("window rules"),
                gestures: find("touchpad multi finger gestures"),
                shortcuts: find("custom keybinds"),
                dictation: find("whisperflow tinyasr"),
                backup: find("restore settings backup"),
            };
            """,
        )
        self.assertGreaterEqual(out["totalCount"], 70)
        self.assertEqual(out["barLayout"]["cat"], "bar")
        self.assertEqual(out["openedSquare"]["cat"], "dock")
        self.assertEqual(out["openedSquare"]["subTab"], "")
        self.assertEqual(out["dockVis"]["cat"], "dock")
        self.assertEqual(out["dockVis"]["subTab"], "")
        self.assertEqual(out["hotspot"]["cat"], "wifi")
        self.assertEqual(out["overAmp"]["cat"], "audio")
        self.assertEqual(out["chargeLimit"]["cat"], "power")
        self.assertEqual(out["borderless"]["cat"], "layout")
        self.assertEqual(out["windowRules"]["cat"], "layout")
        self.assertEqual(out["windowRules"]["subTab"], "rules")
        self.assertEqual(out["gestures"]["cat"], "mouse")
        self.assertEqual(out["gestures"]["subTab"], "gestures")
        self.assertEqual(out["shortcuts"]["cat"], "shortcuts")
        self.assertEqual(out["shortcuts"]["subTab"], "")
        self.assertEqual(out["dictation"]["cat"], "dictation")
        self.assertEqual(out["dictation"]["subTab"], "")
        self.assertEqual(out["backup"]["cat"], "backup")

    def test_dictation_helper_commands_injection_and_history(self):
        out = _run_qml_js(
            "services/DictationHelper.js",
            r"""
            const vocab = parseVocabulary("Quickshell, Hyprland, quickshell\nTinyASR");
            const cmd = buildStartCommand({
                model: "en-es-it-pt",
                lang: "en",
                vocabulary: vocab,
                snippets: [{ trigger: "my email", value: "a@b.com" }],
                cleanFillers: true,
                voiceCommands: true,
                autoStopMs: 3000,
            });
            const h1 = appendHistory([], { text: "Hello world.", lang: "en", words: 2, durationMs: 1200 }, 2);
            const h2 = appendHistory(h1, { text: "Second entry.", lang: "es", words: 2, durationMs: 2400 }, 2);
            const h3 = appendHistory(h2, { text: "Third entry.", lang: "en", words: 2, durationMs: 900 }, 2);
            return {
                vocab,
                cmd,
                stratGhostty: resolveInjectStrategy("auto", "com.mitchellh.ghostty"),
                stratBrowser: resolveInjectStrategy("auto", "helium-browser"),
                stratCopy: resolveInjectStrategy("copy", "com.mitchellh.ghostty"),
                stratType: resolveInjectStrategy("type", "helium-browser"),
                elapsed: formatElapsed(65400),
                badgeAuto: langBadge("auto"),
                badgePt: langBadge("pt-BR"),
                histLen: h3.length,
                histTexts: h3.map(x => x.text),
            };
            """,
        )
        self.assertEqual(out["vocab"], ["Quickshell", "Hyprland", "TinyASR"])
        self.assertEqual(out["cmd"]["cmd"], "start")
        self.assertEqual(out["cmd"]["model"], "en-es-it-pt")
        self.assertEqual(out["cmd"]["context_words"], ["Quickshell", "Hyprland", "TinyASR", "my email"])
        self.assertEqual(out["cmd"]["replacements"], {"my email": "a@b.com"})
        self.assertEqual(out["cmd"]["auto_stop_silence_ms"], 3000)
        self.assertEqual(out["stratGhostty"], "paste_terminal")
        self.assertEqual(out["stratBrowser"], "paste_gui")
        self.assertEqual(out["stratCopy"], "copy")
        self.assertEqual(out["stratType"], "type")
        self.assertEqual(out["elapsed"], "1:05")
        self.assertEqual(out["badgeAuto"], "AUTO")
        self.assertEqual(out["badgePt"], "PT")
        self.assertEqual(out["histLen"], 2)
        self.assertEqual(out["histTexts"], ["Third entry.", "Second entry."])

    def test_bang_store_merge_edit_delete_and_rename(self):
        out = _run_qml_js(
            "launcher/BangStoreHelper.js",
            r"""
            const bundled = [
                { bang: "yt", label: "YouTube", type: "url", template: "https://youtube.com/?q={query}" },
                { bang: "sh", label: "Shell", type: "sh" }
            ];
            let user = [];

            // Add custom bang
            const addRes = upsertBangInUserList(bundled, user, "", {
                bang: "!GH", label: "GitHub", type: "url", template: "https://github.com/search?q={query}", aliases: "git, github"
            });
            user = addRes.userList;

            // Edit bundled bang
            const editRes = upsertBangInUserList(bundled, user, "yt", {
                bang: "yt", label: "YT Music", type: "url", template: "https://music.youtube.com/search?q={query}"
            });
            user = editRes.userList;
            const afterEdit = annotateBangs(bundled, user);

            // Delete custom bang (no tombstone expected)
            user = deleteBangInUserList(bundled, user, "gh");
            const ghTombstone = user.some(x => x.bang === "gh" && x.deleted);

            // Delete bundled bang (tombstone expected, removed from merge)
            user = deleteBangInUserList(bundled, user, "yt");
            const afterDelYt = mergeBangs(bundled, user).map(x => x.bang);
            const ytTombstone = user.some(x => x.bang === "yt" && x.deleted);

            // Rename remaining bundled bang (old key tombstoned, new key active)
            const renRes = upsertBangInUserList(bundled, user, "sh", { bang: "run", label: "Run Shell", type: "sh" });
            user = renRes.userList;
            const afterRename = mergeBangs(bundled, user).map(x => x.bang);
            const shTombstone = user.some(x => x.bang === "sh" && x.deleted);

            // Restore defaults
            const afterRestore = mergeBangs(bundled, []).map(x => x.bang);

            // Validation failure
            const badRes = upsertBangInUserList(bundled, [], "", { bang: "bad key!", type: "url", template: "https://a.test/{query}" });

            return {
                addOk: addRes.ok,
                editOrigins: Object.fromEntries(afterEdit.map(x => [x.bang, x._origin])),
                editLabel: afterEdit.find(x => x.bang === "yt").label,
                ghTombstone,
                afterDelYt,
                ytTombstone,
                afterRename,
                shTombstone,
                afterRestore,
                badOk: badRes.ok,
            };
            """,
        )
        self.assertTrue(out["addOk"])
        self.assertEqual(out["editOrigins"], {"yt": "edited", "sh": "bundled", "gh": "custom"})
        self.assertEqual(out["editLabel"], "YT Music")
        self.assertFalse(out["ghTombstone"])
        self.assertEqual(out["afterDelYt"], ["sh"])
        self.assertTrue(out["ytTombstone"])
        self.assertEqual(out["afterRename"], ["run"])
        self.assertTrue(out["shTombstone"])
        self.assertEqual(out["afterRestore"], ["yt", "sh"])
        self.assertFalse(out["badOk"])

    def test_bluetooth_curate_audio_profiles_dedupes_and_caps_to_three(self):
        out = _run_qml_js(
            "services/BluetoothHelper.js",
            r"""
            // Mirrors TECNO Buds 3 PipeWire card with duplicate SBC and HFP variants
            const budsProfiles = [
                { name: "off", description: "Off", available: true },
                { name: "a2dp-sink", description: "High Fidelity Playback (A2DP Sink)", available: true },
                { name: "a2dp-sink-sbc", description: "High Fidelity Playback (A2DP Sink, codec SBC)", available: true },
                { name: "a2dp-sink-sbc_xq", description: "High Fidelity Playback (A2DP Sink, codec SBC-XQ)", available: true },
                { name: "headset-head-unit", description: "Headset Head Unit (HSP/HFP)", available: true },
                { name: "headset-head-unit-cvsd", description: "Headset Head Unit (HSP/HFP, codec CVSD)", available: true },
                { name: "headset-head-unit-msbc", description: "Headset Head Unit (HSP/HFP, codec mSBC)", available: true },
            ];
            const budsCurated = curateAudioProfiles(budsProfiles, "a2dp-sink-sbc_xq", 3);

            // Rich headset with 5 codecs + HFP still caps at 3 and preserves active codec
            const richProfiles = [
                { name: "a2dp-sink-ldac", available: true },
                { name: "a2dp-sink-aptx_hd", available: true },
                { name: "a2dp-sink-aac", available: true },
                { name: "a2dp-sink-sbc", available: true },
                { name: "headset-head-unit-msbc", available: true },
            ];
            const richCurated = curateAudioProfiles(richProfiles, "a2dp-sink-aac", 3);

            // SBC-only headset labels SBC as Hi-Fi (SBC)
            const sbcOnly = curateAudioProfiles([
                { name: "a2dp-sink-sbc", available: true },
                { name: "headset-head-unit", available: true },
            ], "headset-head-unit", 3);

            return { budsCurated, richCurated, sbcOnly };
            """,
        )
        buds = out["budsCurated"]
        self.assertEqual(len(buds), 3)
        self.assertEqual([p["label"] for p in buds], ["Hi-Fi (SBC-XQ)", "Standard (SBC)", "Headset + Mic"])
        self.assertEqual([p["name"] for p in buds], ["a2dp-sink-sbc_xq", "a2dp-sink-sbc", "headset-head-unit-msbc"])
        self.assertTrue(buds[0]["active"])
        self.assertFalse(buds[1]["active"])
        self.assertFalse(buds[2]["active"])

        rich = out["richCurated"]
        self.assertEqual(len(rich), 3)
        self.assertEqual([p["name"] for p in rich], ["a2dp-sink-ldac", "a2dp-sink-aac", "headset-head-unit-msbc"])
        self.assertTrue(rich[1]["active"])

        sbc = out["sbcOnly"]
        self.assertEqual([p["label"] for p in sbc], ["Hi-Fi (SBC)", "Headset + Mic"])
        self.assertTrue(sbc[1]["active"])

    def test_bluetooth_device_icon_mapping(self):
        out = _run_qml_js(
            "services/BluetoothHelper.js",
            r"""
            return {
                buds: deviceIconName("audio-headset", "TECNO Buds 3"),
                airpods: deviceIconName("audio-headphones", "AirPods Pro"),
                speaker: deviceIconName("audio-card", "JBL Flip 6"),
                headphones: deviceIconName("audio-headphones", "WH-1000XM5"),
                iphone: deviceIconName("phone", "iPhone 16"),
                iphoneByName: deviceIconName("", "Oarabile's iPhone"),
                mouse: deviceIconName("input-mouse", "MX Master 3S"),
                keyboard: deviceIconName("input-keyboard", "Keychron K2"),
                gamepad: deviceIconName("input-gaming", "Xbox Wireless Controller"),
                watch: deviceIconName("", "Galaxy Watch 6"),
                fallback: deviceIconName("", "Unknown Device"),
            };
            """,
        )
        self.assertEqual(out["buds"], "earbuds")
        self.assertEqual(out["airpods"], "earbuds")
        self.assertEqual(out["speaker"], "speaker")
        self.assertEqual(out["headphones"], "headphones")
        self.assertEqual(out["iphone"], "smartphone")
        self.assertEqual(out["iphoneByName"], "smartphone")
        self.assertEqual(out["mouse"], "mouse")
        self.assertEqual(out["keyboard"], "keyboard")
        self.assertEqual(out["gamepad"], "gamepad-2")
        self.assertEqual(out["watch"], "watch")
        self.assertEqual(out["fallback"], "bluetooth")

    def test_desktop_peek_toggle_skips_minimized_and_restores_across_restart(self):
        out = _run_qml_js(
            "services/ShellStateHelper.js",
            r"""
            const hyprClients = [
                { address: "0xaaa", wsId: 2, wsName: "2", hidden: false, minimized: false },
                { address: "0xbbb", wsId: 2, wsName: "2", hidden: false, minimized: false },
                { address: "0xccc", wsId: 3, wsName: "3", hidden: false, minimized: false }
            ];
            const dockClientsBefore = [
                { address: "0xaaa", wsId: 2, wsName: "2", hidden: false, minimized: false },
                { address: "0xbbb", wsId: 2, wsName: "2", hidden: false, minimized: false },
                { address: "0xmin", wsId: 2, wsName: "special:minimized", hidden: true, minimized: true }
            ];
            const peekPlan = planDesktopPeekToggle(hyprClients, dockClientsBefore, [], -1, 2, "0xaaa");

            // Simulate shell restart (savedAddresses lost) and one peeked window closed externally
            const dockClientsAfter = [
                { address: "0xaaa", wsId: -98, wsName: "special:desktop_peek", hidden: false, minimized: false },
                { address: "0xmin", wsId: 2, wsName: "special:minimized", hidden: true, minimized: true }
            ];
            const restorePlan = planDesktopPeekToggle([], dockClientsAfter, [], 2, 1, "");

            // All peeked windows closed externally -> clear stale state cleanly
            const clearPlan = planDesktopPeekToggle([], [], ["0xdead"], 2, 1, "");

            return { peekPlan, restorePlan, clearPlan };
            """,
        )
        self.assertEqual(out["peekPlan"]["mode"], "peek")
        self.assertEqual(out["peekPlan"]["targetWs"], 2)
        self.assertEqual(out["peekPlan"]["addresses"], ["0xaaa", "0xbbb"])
        self.assertNotIn("0xmin", out["peekPlan"]["addresses"])
        self.assertEqual(out["restorePlan"]["mode"], "restore")
        self.assertEqual(out["restorePlan"]["targetWs"], 2)
        self.assertEqual(out["restorePlan"]["addresses"], ["0xaaa"])
        self.assertEqual(out["clearPlan"]["mode"], "clear")
        self.assertEqual(out["clearPlan"]["commands"], [])

    def test_shared_lua_escape_consistency(self):
        disp = _run_qml_js(
            "services/DisplayHelper.js",
            r'''
            return { esc: escapeLua("a\\b'c\"d\re\nf\tg") };
            ''',
        )
        kb = _run_qml_js(
            "services/KeybindsParser.js",
            r'''
            const raw = "a\\b'c\"d\re\nf\tg";
            const esc = escapeLua(raw);
            return { esc: esc, roundtrip: unescapeLua(esc) === raw };
            ''',
        )
        hs = _run_qml_js(
            "services/HyprSettingsHelper.js",
            r'''
            return { lit: luaLiteral("a\\b'c\"d\re\nf\tg") };
            ''',
        )
        expected = r"""a\\b\'c\"d\re\nf\tg"""
        self.assertEqual(disp["esc"], expected)
        self.assertEqual(kb["esc"], expected)
        self.assertTrue(kb["roundtrip"])
        self.assertEqual(hs["lit"], "'" + expected + "'")


if __name__ == "__main__":
    unittest.main()
