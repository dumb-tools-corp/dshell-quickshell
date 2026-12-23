#!/usr/bin/env python3
"""Unit tests for pure QML .js helper modules (run via bun or node)."""

import json
import os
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


def _run_qml_js(rel_path: str, expr: str):
    runtime = _find_js_runtime()
    if not runtime:
        raise unittest.SkipTest("Neither bun nor node is available to run JS helper tests")
    full_path = os.path.join(REPO_ROOT, rel_path)
    with open(full_path, "r", encoding="utf-8") as f:
        src = f.read()
    # Strip QML-specific `.pragma library` directive before evaluating in JS runtime.
    cleaned = "\n".join(
        line for line in src.splitlines() if not line.strip().startswith(".pragma")
    )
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
        self.assertNotEqual(out["gHigh"], out["gLow"])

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
                { id: "general-dock", title: "Dock Settings", subtitle: "Bar & Shell › Dock", view: "general", page: "dock", glyph: "󰘔", kw: "dock dodge windows icon size pinned apps" },
                { id: "launcher-folders", title: "Folders & Exclusions", subtitle: "Launcher › dsearch", view: "launcher", page: "folders", glyph: "󰉋", kw: "folders excluded ignored file types extensions" },
                { id: "display", title: "Display & Monitors", subtitle: "Control Center", view: "display", page: "", glyph: "󰍹", kw: "display monitor refresh rate night light" }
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
        self.assertEqual(out["layoutGroupTitles"], ["Workspace Layout", "Floating Window Snapping"])
        self.assertIn("natural_scroll", out["searchMatches"])
        self.assertIn("tp_scroll", out["searchMatches"])
        self.assertEqual(out["fmtPct"], "55%")
        self.assertEqual(out["fmtBool"], "ON")


if __name__ == "__main__":
    unittest.main()
