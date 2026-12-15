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


if __name__ == "__main__":
    unittest.main()
