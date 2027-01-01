"""Unit tests for scripts/cursor-theme.py (XCursor codec, color painter, discovery)."""

from __future__ import annotations

import importlib.util
import struct
import tempfile
import unittest
from pathlib import Path

SCRIPT_PATH = Path(__file__).resolve().parent.parent / "scripts" / "cursor-theme.py"


def _load_module():
    spec = importlib.util.spec_from_file_location("cursor_theme", SCRIPT_PATH)
    assert spec and spec.loader
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _make_sample_xcursor(w: int = 8, h: int = 8, body_rgba=(250, 250, 250, 255), outline_rgba=(30, 30, 30, 255)) -> bytes:
    """Build a minimal valid 1-frame XCursor file with outline border, body fill, and soft shadow."""
    pixels = bytearray()
    for y in range(h):
        for x in range(w):
            if y == h - 1:
                r, g, b, a = (0, 0, 0, 90)  # drop shadow
            elif x in (0, w - 1) or y in (0, h - 2):
                r, g, b, a = outline_rgba
            else:
                r, g, b, a = body_rgba
            # Premultiply BGRA
            pr = int(round(r * a / 255.0))
            pg = int(round(g * a / 255.0))
            pb = int(round(b * a / 255.0))
            pixels.extend((pb, pg, pr, a))
    chunk = struct.pack("<IIIIIIIII", 36, 0xFFFD0002, 32, 1, w, h, 1, 1, 0) + bytes(pixels)
    header = struct.pack("<4sIII", b"Xcur", 16, 0x00010000, 1)
    toc = struct.pack("<III", 0xFFFD0002, 32, 28)
    return header + toc + chunk


class CursorThemeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.mod = _load_module()

    def test_xcursor_roundtrip(self):
        raw = _make_sample_xcursor()
        ver, chunks = self.mod.parse_xcursor(raw)
        self.assertEqual(ver, 0x00010000)
        self.assertEqual(len(chunks), 1)
        rebuilt = self.mod.write_xcursor(ver, chunks)
        self.assertEqual(raw, rebuilt)

    def test_resolve_paint_colors_enforces_contrast(self):
        palette = {
            "primary": "#4688df",
            "secondary": "#df8957",
            "background": "#0a0a0a",
            "foreground": "#f4f4f6",
            "surface": "#16161a",
            "on_primary": "#fafafa",
            "mode": "dark",
        }
        for style in ("accent", "surface", "duo"):
            body, outline, _accent = self.mod.resolve_paint_colors(palette, style)
            ratio = self.mod.contrast_ratio(body, outline)
            self.assertGreaterEqual(ratio, 3.8, f"Low contrast for style={style}: {ratio:.2f}")

        # Dark vs Light variants should produce visibly distinct painted results
        light_b, light_o, _ = self.mod.resolve_paint_colors(palette, "accent", base_id="Win11Concept-Light")
        dark_b, dark_o, _ = self.mod.resolve_paint_colors(palette, "accent", base_id="Win11Concept-Dark")
        self.assertNotEqual(
            (self.mod.rgb_to_hex(light_b), self.mod.rgb_to_hex(light_o)),
            (self.mod.rgb_to_hex(dark_b), self.mod.rgb_to_hex(dark_o)),
        )

    def test_paint_preserves_alpha_and_recolors_body_both_polarities(self):
        for name, body_px, outline_px, expected_light in (
            ("light", (250, 250, 250, 255), (30, 30, 30, 255), True),
            ("dark", (15, 15, 15, 255), (245, 245, 245, 255), False),
        ):
            with tempfile.TemporaryDirectory() as td:
                src = Path(td) / f"{name}_src"
                dst = Path(td) / f"{name}_dst"
                src.write_bytes(_make_sample_xcursor(body_rgba=body_px, outline_rgba=outline_px))
                is_light, lo, hi = self.mod.detect_theme_polarity(src)
                self.assertEqual(is_light, expected_light)
                self.mod.paint_xcursor_file(
                    src,
                    dst,
                    body_rgb=(210.0, 70.0, 80.0),
                    outline_rgb=(12.0, 12.0, 16.0),
                    accent_rgb=(80.0, 170.0, 220.0),
                    is_light_base=is_light,
                    lum_lo=lo,
                    lum_hi=hi,
                )
                _v, chunks = self.mod.parse_xcursor(dst.read_bytes())
                px = chunks[0][2][36:]
                # Center pixel (3, 3) should be painted reddish body
                idx = (3 * 8 + 3) * 4
                b, g, r, a = px[idx : idx + 4]
                self.assertEqual(a, 255)
                self.assertGreater(r, 180)
                self.assertLess(b, 110)
                # Bottom shadow row (3, 7) should preserve dark shadow alpha without turning bright red
                sidx = (7 * 8 + 3) * 4
                sb, sg, sr, sa = px[sidx : sidx + 4]
                self.assertEqual(sa, 90)
                self.assertLess(sr, 20)

    def test_discover_themes_returns_list(self):
        themes = self.mod.discover_themes(refresh_previews=False)
        self.assertIsInstance(themes, list)
        for item in themes:
            self.assertIn("id", item)
            self.assertFalse(item["id"].startswith(self.mod.GENERATED_PREFIX))


if __name__ == "__main__":
    unittest.main()
