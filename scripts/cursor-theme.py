#!/usr/bin/env python3
"""Cursor theme discovery, wallpaper-palette cursor painter, and live applier.

Subcommands:
  list   [--refresh]
         Scan installed XCursor themes across standard XDG/icon directories,
         generate cached PNG previews, and emit JSON.
  apply  --theme NAME [--size PX] [--follow-theme] [--style accent|surface|duo]
         [--primary HEX] [--secondary HEX] [--background HEX]
         [--foreground HEX] [--surface HEX] [--on-primary HEX] [--mode dark|light]
         [--palette-file PATH] [--no-hyprctl]
         Apply either the raw installed cursor theme or a freshly painted
         theme derived from the current wallpaper/dtheme palette.
"""

from __future__ import annotations

import argparse
import configparser
import hashlib
import json
import math
import os
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

_np_loaded = False
_np_mod = None
_pil_loaded = False
_pil_image_mod = None


def _get_numpy():
    global _np_loaded, _np_mod
    if not _np_loaded:
        _np_loaded = True
        try:
            import numpy as _np
            _np_mod = _np
        except ImportError:  # pragma: no cover
            _np_mod = None
    return _np_mod


def _get_pil_image():
    global _pil_loaded, _pil_image_mod
    if not _pil_loaded:
        _pil_loaded = True
        try:
            from PIL import Image as _Image
            _pil_image_mod = _Image
        except ImportError:  # pragma: no cover
            _pil_image_mod = None
    return _pil_image_mod

XCUR_MAGIC = b"Xcur"
XCUR_TYPE_IMAGE = 0xFFFD0002

GENERATED_PREFIX = "dshell-themed-cursor"
SLOT_NAMES = (f"{GENERATED_PREFIX}-a", f"{GENERATED_PREFIX}-b")
IGNORED_THEMES = {"default", "hicolor", "locolor"}
PRIMARY_CURSOR_NAMES = ("default", "left_ptr", "arrow", "pointer", "top_left_arrow")
SPINNER_CURSOR_NAMES = {
    "progress",
    "wait",
    "watch",
    "left_ptr_watch",
    "half-busy",
    "busy",
    "00000000000000020006000e7e9ffc3f",
    "08e8e1c95fe2fc01f976f1e063a24ccd",
    "3ecb610c1bf2410f44200f48c40d3599",
}

HOME = Path.home()
LOCAL_ICONS = HOME / ".local" / "share" / "icons"
LEGACY_ICONS = HOME / ".icons"
CACHE_DIR = HOME / ".cache" / "quickshell" / "cursor-previews"
STATE_DIR = HOME / ".local" / "state" / "quickshell"
STATE_FILE = STATE_DIR / "cursor_theme_state.json"
DEFAULT_PALETTE_FILE = HOME / ".config" / "quickshell" / "palette.json"
HYPR_CURSOR_CONF = HOME / ".config" / "hypr" / "conf" / "dshell-cursor.lua"


def search_roots() -> list[tuple[Path, str]]:
    return [
        (LOCAL_ICONS, "user"),
        (LEGACY_ICONS, "user"),
        (Path("/usr/local/share/icons"), "system"),
        (Path("/usr/share/icons"), "system"),
    ]


def parse_hex_color(value: str | None, fallback: tuple[int, int, int]) -> tuple[int, int, int]:
    if not value:
        return fallback
    s = str(value).strip().lstrip("#")
    if len(s) == 8:
        s = s[2:]
    if len(s) == 3:
        s = "".join(c * 2 for c in s)
    if len(s) != 6:
        return fallback
    try:
        return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16))
    except ValueError:
        return fallback


def rgb_to_hex(rgb: tuple[int, int, int]) -> str:
    r, g, b = (max(0, min(255, int(round(c)))) for c in rgb)
    return f"#{r:02x}{g:02x}{b:02x}"


def rel_luminance(rgb: tuple[float, float, float]) -> float:
    def lin(c: float) -> float:
        x = max(0.0, min(1.0, c / 255.0))
        return x / 12.92 if x <= 0.03928 else ((x + 0.055) / 1.055) ** 2.4

    r, g, b = rgb
    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)


def contrast_ratio(c1: tuple[float, float, float], c2: tuple[float, float, float]) -> float:
    l1 = rel_luminance(c1)
    l2 = rel_luminance(c2)
    hi, lo = (l1, l2) if l1 >= l2 else (l2, l1)
    return (hi + 0.05) / (lo + 0.05)


def mix_rgb(
    a: tuple[float, float, float], b: tuple[float, float, float], t: float
) -> tuple[float, float, float]:
    k = max(0.0, min(1.0, float(t)))
    return (
        a[0] * (1.0 - k) + b[0] * k,
        a[1] * (1.0 - k) + b[1] * k,
        a[2] * (1.0 - k) + b[2] * k,
    )


def ensure_contrast(
    fill_rgb: tuple[float, float, float],
    outline_rgb: tuple[float, float, float],
    min_ratio: float = 4.6,
) -> tuple[float, float, float]:
    if contrast_ratio(fill_rgb, outline_rgb) >= min_ratio:
        return outline_rgb
    fill_lum = rel_luminance(fill_rgb)
    # Try pulling outline toward pure black if fill is bright, or pure white if fill is dark
    target = (8.0, 8.0, 10.0) if fill_lum > 0.30 else (248.0, 248.0, 250.0)
    cand = outline_rgb
    for step in range(1, 21):
        cand = mix_rgb(outline_rgb, target, step / 20.0)
        if contrast_ratio(fill_rgb, cand) >= min_ratio:
            return cand
    # If the chosen polarity couldn't hit min_ratio (mid-tone fill), try the opposite extreme
    alt_target = (248.0, 248.0, 250.0) if target[0] < 128 else (8.0, 8.0, 10.0)
    if contrast_ratio(fill_rgb, alt_target) > contrast_ratio(fill_rgb, cand):
        for step in range(1, 21):
            cand2 = mix_rgb(outline_rgb, alt_target, step / 20.0)
            if contrast_ratio(fill_rgb, cand2) >= min_ratio:
                return cand2
        return alt_target
    return cand


def resolve_paint_colors(
    palette: dict[str, Any], style: str, base_id: str = ""
) -> tuple[tuple[float, float, float], tuple[float, float, float], tuple[float, float, float]]:
    primary = parse_hex_color(palette.get("primary"), (70, 136, 223))
    secondary = parse_hex_color(palette.get("secondary"), (223, 137, 87))
    background = parse_hex_color(palette.get("background"), (12, 12, 14))
    foreground = parse_hex_color(palette.get("foreground"), (240, 240, 244))
    surface = parse_hex_color(palette.get("surface"), (22, 22, 26))
    on_primary = parse_hex_color(palette.get("on_primary"), (248, 248, 250))
    mode = str(palette.get("mode", "dark")).strip().lower()

    base_low = str(base_id or "").strip().lower()
    is_dark_variant = "dark" in base_low
    is_light_variant = "light" in base_low

    style_norm = str(style or "accent").strip().lower()
    if style_norm == "surface":
        if is_light_variant:
            body = mix_rgb(foreground, primary, 0.12)
        elif is_dark_variant or mode == "dark":
            body = surface
            if rel_luminance(body) < 0.02:
                body = mix_rgb(body, foreground, 0.08)
        else:
            body = background
        outline = ensure_contrast(body, primary, 4.2)
        accent = secondary
    elif style_norm == "duo":
        if is_dark_variant:
            body = secondary
            outline = ensure_contrast(body, primary, 4.2)
        else:
            body = primary
            outline = ensure_contrast(body, secondary, 4.2)
        accent = on_primary if contrast_ratio(body, on_primary) >= 3.5 else foreground
    else:  # "accent" (default)
        if is_dark_variant:
            if rel_luminance(primary) <= 0.42:
                # Dark-variant cursor with accent fill + crisp light outline
                body = primary
                outline = ensure_contrast(body, foreground, 4.2)
            else:
                # Very bright accent: keep dark-variant dark-bodied with bright accent outline
                body = mix_rgb(surface, primary, 0.22)
                outline = ensure_contrast(body, primary, 4.2)
        else:
            body = primary
            outline_base = background if rel_luminance(body) > 0.12 else foreground
            outline = ensure_contrast(body, outline_base, 4.6)
        accent = secondary

    return (
        (float(body[0]), float(body[1]), float(body[2])),
        (float(outline[0]), float(outline[1]), float(outline[2])),
        (float(accent[0]), float(accent[1]), float(accent[2])),
    )


def parse_xcursor(data: bytes) -> tuple[int, list[tuple[int, int, bytes]]]:
    """Return (version, chunks) where each chunk is (ctype, subtype, raw_chunk_bytes)."""
    if len(data) < 16 or data[:4] != XCUR_MAGIC:
        raise ValueError("Not a valid XCursor file")
    _magic, header_len, version, ntoc = struct.unpack_from("<4sIII", data, 0)
    if header_len < 16 or len(data) < header_len + ntoc * 12:
        raise ValueError("Truncated XCursor TOC")

    toc = []
    pos = header_len
    for _ in range(ntoc):
        ctype, subtype, offset = struct.unpack_from("<III", data, pos)
        pos += 12
        toc.append((ctype, subtype, offset))

    chunks: list[tuple[int, int, bytes]] = []
    for idx, (ctype, subtype, offset) in enumerate(toc):
        if offset >= len(data):
            continue
        if ctype == XCUR_TYPE_IMAGE:
            if offset + 36 > len(data):
                continue
            chlen, _t, _st, _cv, w, h, _hx, _hy, _delay = struct.unpack_from("<IIIIIIIII", data, offset)
            end = offset + chlen + (w * h * 4)
            chunks.append((ctype, subtype, data[offset:end]))
        else:
            next_off = toc[idx + 1][2] if idx + 1 < len(toc) else len(data)
            chunks.append((ctype, subtype, data[offset:next_off]))
    return version, chunks


def write_xcursor(version: int, chunks: list[tuple[int, int, bytes]]) -> bytes:
    header_len = 16
    ntoc = len(chunks)
    out = bytearray()
    out.extend(struct.pack("<4sIII", XCUR_MAGIC, header_len, version, ntoc))
    offset = header_len + ntoc * 12
    for ctype, subtype, payload in chunks:
        out.extend(struct.pack("<III", ctype, subtype, offset))
        offset += len(payload)
    for _ctype, _subtype, payload in chunks:
        out.extend(payload)
    return bytes(out)


def extract_preview_image(xcur_path: Path, preferred_size: int = 48) -> tuple[int, int, bytes] | None:
    """Extract (w, h, straight_rgba_bytes) for the best nominal size."""
    try:
        data = xcur_path.read_bytes()
        _ver, chunks = parse_xcursor(data)
    except Exception:
        return None

    best = None
    best_score = 10**9
    for ctype, subtype, payload in chunks:
        if ctype != XCUR_TYPE_IMAGE or len(payload) < 36:
            continue
        chlen, _t, nominal, _cv, w, h, _hx, _hy, _delay = struct.unpack_from("<IIIIIIIII", payload, 0)
        if w <= 0 or h <= 0 or len(payload) < chlen + w * h * 4:
            continue
        score = abs(nominal - preferred_size) + (0 if nominal >= 32 else 40)
        if score < best_score:
            best_score = score
            best = (w, h, payload[chlen : chlen + w * h * 4])

    if not best:
        return None
    w, h, bgra = best
    np = _get_numpy()
    if np is not None:
        arr = np.frombuffer(bgra, dtype=np.uint8).reshape((h, w, 4)).astype(np.float32)
        b = arr[:, :, 0]
        g = arr[:, :, 1]
        r = arr[:, :, 2]
        a = arr[:, :, 3]
        inv_a = np.where(a > 0, 255.0 / np.maximum(a, 1.0), 0.0)
        rgba = np.empty((h, w, 4), dtype=np.uint8)
        rgba[:, :, 0] = np.clip(r * inv_a, 0, 255).astype(np.uint8)
        rgba[:, :, 1] = np.clip(g * inv_a, 0, 255).astype(np.uint8)
        rgba[:, :, 2] = np.clip(b * inv_a, 0, 255).astype(np.uint8)
        rgba[:, :, 3] = a.astype(np.uint8)
        return (w, h, rgba.tobytes())

    rgba_out = bytearray(w * h * 4)
    for i in range(0, len(bgra), 4):
        b, g, r, a = bgra[i], bgra[i + 1], bgra[i + 2], bgra[i + 3]
        if a > 0:
            rgba_out[i] = min(255, int(r * 255 / a))
            rgba_out[i + 1] = min(255, int(g * 255 / a))
            rgba_out[i + 2] = min(255, int(b * 255 / a))
            rgba_out[i + 3] = a
    return (w, h, bytes(rgba_out))


def save_preview_png(xcur_path: Path, dest_png: Path, force: bool = False) -> str:
    try:
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        src_mtime = xcur_path.stat().st_mtime
        if not force and dest_png.exists() and dest_png.stat().st_mtime >= src_mtime:
            return str(dest_png)
        Image = _get_pil_image()
        if Image is None:
            return ""
        extracted = extract_preview_image(xcur_path, preferred_size=48)
        if not extracted:
            return ""
        w, h, rgba = extracted
        img = Image.frombytes("RGBA", (w, h), rgba)
        # Crop cleanly around visible pixels with balanced padding onto a 64x64 transparent canvas
        bbox = img.getbbox()
        if bbox:
            cropped = img.crop(bbox)
            cw, ch = cropped.size
            scale = min(52.0 / max(1, cw), 52.0 / max(1, ch))
            nw = max(1, int(round(cw * scale)))
            nh = max(1, int(round(ch * scale)))
            resized = cropped.resize((nw, nh), Image.Resampling.LANCZOS)
            canvas = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
            canvas.paste(resized, ((64 - nw) // 2, (64 - nh) // 2), resized)
            img = canvas
        tmp = dest_png.with_suffix(".tmp.png")
        img.save(tmp, format="PNG")
        os.replace(tmp, dest_png)
        return str(dest_png)
    except Exception:
        return ""


def detect_theme_polarity(primary_cursor: Path) -> tuple[bool, float, float]:
    """Inspect default cursor to detect whether body is light or dark and its luminance range."""
    try:
        data = primary_cursor.read_bytes()
        _ver, chunks = parse_xcursor(data)
    except Exception:
        return (True, 0.25, 0.96)

    for ctype, subtype, payload in chunks:
        if ctype != XCUR_TYPE_IMAGE or len(payload) < 36:
            continue
        if subtype < 24:
            continue
        chlen, _t, _nom, _cv, w, h, _hx, _hy, _delay = struct.unpack_from("<IIIIIIIII", payload, 0)
        px = payload[chlen : chlen + w * h * 4]
        np = _get_numpy()
        if np is not None:
            arr = np.frombuffer(px, dtype=np.uint8).reshape((-1, 4)).astype(np.float32)
            a = arr[:, 3]
            mask = a >= 220
            if not np.any(mask):
                continue
            sub = arr[mask]
            inv_a = 1.0 / np.maximum(sub[:, 3:4], 1.0)
            b = np.clip(sub[:, 0:1] * inv_a, 0.0, 1.0)
            g = np.clip(sub[:, 1:2] * inv_a, 0.0, 1.0)
            r = np.clip(sub[:, 2:3] * inv_a, 0.0, 1.0)
            sat = np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b)
            neutral = (sat[:, 0] < 0.20)
            if np.sum(neutral) >= 8:
                lum = (0.299 * r + 0.587 * g + 0.114 * b)[neutral, 0]
            else:
                lum = (0.299 * r + 0.587 * g + 0.114 * b)[:, 0]
            p10 = float(np.percentile(lum, 10))
            p50 = float(np.percentile(lum, 50))
            p90 = float(np.percentile(lum, 90))
            is_light = p50 >= 0.48
            lo = min(p10, 0.35) if is_light else min(p10, 0.15)
            hi = max(p90, 0.85) if is_light else max(p90, 0.60)
            return (is_light, lo, hi)
        break
    return (True, 0.25, 0.96)


def recolor_bgra_pixels(
    bgra: bytes,
    w: int,
    h: int,
    body_rgb: tuple[float, float, float],
    outline_rgb: tuple[float, float, float],
    accent_rgb: tuple[float, float, float],
    is_light_base: bool,
    lum_lo: float,
    lum_hi: float,
    is_spinner: bool,
) -> bytes:
    body = (body_rgb[0] / 255.0, body_rgb[1] / 255.0, body_rgb[2] / 255.0)
    outline = (outline_rgb[0] / 255.0, outline_rgb[1] / 255.0, outline_rgb[2] / 255.0)
    accent = (accent_rgb[0] / 255.0, accent_rgb[1] / 255.0, accent_rgb[2] / 255.0)
    span = max(0.28, lum_hi - lum_lo)
    np = _get_numpy()

    if np is not None:
        arr = np.frombuffer(bgra, dtype=np.uint8).reshape((h * w, 4)).astype(np.float32)
        a_byte = arr[:, 3]
        visible = a_byte > 0
        if not np.any(visible):
            return bgra

        a = a_byte / 255.0
        inv_a = np.where(a_byte > 0, 1.0 / np.maximum(a_byte, 1.0), 0.0)
        b = np.clip(arr[:, 0] * inv_a, 0.0, 1.0)
        g = np.clip(arr[:, 1] * inv_a, 0.0, 1.0)
        r = np.clip(arr[:, 2] * inv_a, 0.0, 1.0)

        lum = 0.299 * r + 0.587 * g + 0.114 * b
        cmax = np.maximum(np.maximum(r, g), b)
        cmin = np.minimum(np.minimum(r, g), b)
        sat = cmax - cmin

        # Map neutral cursor luminance to body (t=1) vs outline (t=0)
        u = np.clip((lum - lum_lo) / span, 0.0, 1.0)
        t = u if is_light_base else (1.0 - u)
        # Mild S-curve push near endpoints keeps body crisp and outline defined
        t = np.clip(t * t * (3.0 - 2.0 * t), 0.0, 1.0)

        nr = outline[0] * (1.0 - t) + body[0] * t
        ng = outline[1] * (1.0 - t) + body[1] * t
        nb = outline[2] * (1.0 - t) + body[2] * t

        # Soft drop shadows (semi-transparent dark pixels) remain clean dark shadows
        # rather than glowing in the outline/body color.
        shadow_mask = np.clip((0.68 - a) / 0.24, 0.0, 1.0) * np.clip((0.40 - lum) / 0.22, 0.0, 1.0)
        nr = nr * (1.0 - shadow_mask) + r * shadow_mask
        ng = ng * (1.0 - shadow_mask) + g * shadow_mask
        nb = nb * (1.0 - shadow_mask) + b * shadow_mask

        # Chromatic pixels (e.g. progress/wait spinner rings or semantic badges)
        chroma_w = np.clip((sat - 0.14) / 0.22, 0.0, 1.0)
        if np.any(chroma_w > 0.001):
            if is_spinner:
                # Repaint spinner rings in the theme's secondary accent preserving shading
                shade = np.clip(0.35 + 0.78 * cmax, 0.25, 1.15)
                ar = np.clip(accent[0] * shade, 0.0, 1.0)
                ag = np.clip(accent[1] * shade, 0.0, 1.0)
                ab = np.clip(accent[2] * shade, 0.0, 1.0)
                nr = nr * (1.0 - chroma_w) + ar * chroma_w
                ng = ng * (1.0 - chroma_w) + ag * chroma_w
                nb = nb * (1.0 - chroma_w) + ab * chroma_w
            else:
                # Keep semantic icons (not-allowed red, copy green) recognizable with subtle theme harmony
                hr = r * 0.82 + accent[0] * 0.18
                hg = g * 0.82 + accent[1] * 0.18
                hb = b * 0.82 + accent[2] * 0.18
                nr = nr * (1.0 - chroma_w) + hr * chroma_w
                ng = ng * (1.0 - chroma_w) + hg * chroma_w
                nb = nb * (1.0 - chroma_w) + hb * chroma_w

        out = np.empty_like(arr, dtype=np.uint8)
        out[:, 0] = np.clip(np.round(nb * a_byte), 0, 255).astype(np.uint8)
        out[:, 1] = np.clip(np.round(ng * a_byte), 0, 255).astype(np.uint8)
        out[:, 2] = np.clip(np.round(nr * a_byte), 0, 255).astype(np.uint8)
        out[:, 3] = a_byte.astype(np.uint8)
        return out.tobytes()

    # Pure-Python fallback (when numpy is unavailable)
    out_bytes = bytearray(len(bgra))
    for i in range(0, len(bgra), 4):
        ab = bgra[i + 3]
        if ab == 0:
            continue
        inv = 1.0 / ab
        b = min(1.0, bgra[i] * inv)
        g = min(1.0, bgra[i + 1] * inv)
        r = min(1.0, bgra[i + 2] * inv)
        lum = 0.299 * r + 0.587 * g + 0.114 * b
        cmax = max(r, g, b)
        sat = cmax - min(r, g, b)
        u = max(0.0, min(1.0, (lum - lum_lo) / span))
        t = u if is_light_base else (1.0 - u)
        t = t * t * (3.0 - 2.0 * t)
        nr = outline[0] * (1.0 - t) + body[0] * t
        ng = outline[1] * (1.0 - t) + body[1] * t
        nb = outline[2] * (1.0 - t) + body[2] * t
        af = ab / 255.0
        sm = max(0.0, min(1.0, (0.68 - af) / 0.24)) * max(0.0, min(1.0, (0.40 - lum) / 0.22))
        nr = nr * (1.0 - sm) + r * sm
        ng = ng * (1.0 - sm) + g * sm
        nb = nb * (1.0 - sm) + b * sm
        cw = max(0.0, min(1.0, (sat - 0.14) / 0.22))
        if cw > 0.001:
            if is_spinner:
                shade = max(0.25, min(1.15, 0.35 + 0.78 * cmax))
                nr = nr * (1.0 - cw) + min(1.0, accent[0] * shade) * cw
                ng = ng * (1.0 - cw) + min(1.0, accent[1] * shade) * cw
                nb = nb * (1.0 - cw) + min(1.0, accent[2] * shade) * cw
            else:
                nr = nr * (1.0 - cw) + (r * 0.82 + accent[0] * 0.18) * cw
                ng = ng * (1.0 - cw) + (g * 0.82 + accent[1] * 0.18) * cw
                nb = nb * (1.0 - cw) + (b * 0.82 + accent[2] * 0.18) * cw
        out_bytes[i] = max(0, min(255, int(round(nb * ab))))
        out_bytes[i + 1] = max(0, min(255, int(round(ng * ab))))
        out_bytes[i + 2] = max(0, min(255, int(round(nr * ab))))
        out_bytes[i + 3] = ab
    return bytes(out_bytes)


def paint_xcursor_file(
    src_file: Path,
    dst_file: Path,
    body_rgb: tuple[float, float, float],
    outline_rgb: tuple[float, float, float],
    accent_rgb: tuple[float, float, float],
    is_light_base: bool,
    lum_lo: float,
    lum_hi: float,
) -> None:
    raw = src_file.read_bytes()
    if len(raw) < 16 or raw[:4] != XCUR_MAGIC:
        dst_file.write_bytes(raw)
        return
    version, chunks = parse_xcursor(raw)
    is_spinner = src_file.name.lower() in SPINNER_CURSOR_NAMES
    new_chunks: list[tuple[int, int, bytes]] = []
    for ctype, subtype, payload in chunks:
        if ctype == XCUR_TYPE_IMAGE and len(payload) >= 36:
            chlen, _t, _nom, _cv, w, h, _hx, _hy, _delay = struct.unpack_from("<IIIIIIIII", payload, 0)
            if w > 0 and h > 0 and len(payload) >= chlen + w * h * 4:
                px = payload[chlen : chlen + w * h * 4]
                recolored = recolor_bgra_pixels(
                    px, w, h, body_rgb, outline_rgb, accent_rgb, is_light_base, lum_lo, lum_hi, is_spinner
                )
                new_chunks.append((ctype, subtype, payload[:chlen] + recolored))
                continue
        new_chunks.append((ctype, subtype, payload))
    dst_file.write_bytes(write_xcursor(version, new_chunks))


def read_index_theme(theme_dir: Path) -> tuple[str, str]:
    idx = theme_dir / "index.theme"
    name = theme_dir.name
    comment = ""
    if not idx.is_file():
        return name, comment
    try:
        parser = configparser.ConfigParser(interpolation=None)
        parser.read(idx, encoding="utf-8")
        if parser.has_section("Icon Theme"):
            n = parser.get("Icon Theme", "Name", fallback="").strip()
            c = parser.get("Icon Theme", "Comment", fallback="").strip()
            if n:
                name = n
            if c:
                comment = c
    except Exception:
        pass
    return name, comment


def find_primary_cursor(cursors_dir: Path) -> Path | None:
    for cand in PRIMARY_CURSOR_NAMES:
        p = cursors_dir / cand
        if p.exists():
            return p.resolve()
    try:
        for entry in sorted(cursors_dir.iterdir()):
            if entry.is_file():
                return entry.resolve()
    except OSError:
        pass
    return None


def inspect_cursor_sizes(cursor_path: Path) -> list[int]:
    try:
        _ver, chunks = parse_xcursor(cursor_path.read_bytes())
        sizes = sorted({subtype for ctype, subtype, _ in chunks if ctype == XCUR_TYPE_IMAGE and 12 <= subtype <= 128})
        return sizes
    except Exception:
        return []


def discover_themes(refresh_previews: bool = False) -> list[dict[str, Any]]:
    seen_ids: set[str] = set()
    seen_realpaths: set[str] = set()
    themes: list[dict[str, Any]] = []

    for root_dir, source in search_roots():
        if not root_dir.is_dir():
            continue
        try:
            entries = sorted(root_dir.iterdir(), key=lambda p: p.name.lower())
        except OSError:
            continue
        for entry in entries:
            tid = entry.name
            if tid in IGNORED_THEMES or tid.startswith(GENERATED_PREFIX) or tid.startswith("."):
                continue
            if tid in seen_ids:
                continue
            cursors_dir = entry / "cursors"
            if not cursors_dir.is_dir():
                continue
            primary = find_primary_cursor(cursors_dir)
            if not primary:
                continue
            real_cursors = str(cursors_dir.resolve())
            if real_cursors in seen_realpaths:
                # Same physical directory symlinked across ~/.icons and ~/.local/share/icons
                seen_ids.add(tid)
                continue
            seen_ids.add(tid)
            seen_realpaths.add(real_cursors)

            name, comment = read_index_theme(entry)
            try:
                count = sum(1 for _ in cursors_dir.iterdir())
            except OSError:
                count = 0
            sizes = inspect_cursor_sizes(primary)
            safe_key = hashlib.sha1(f"{tid}|{real_cursors}".encode()).hexdigest()[:12]
            preview_png = CACHE_DIR / f"{tid}-{safe_key}.png"
            preview_path = save_preview_png(primary, preview_png, force=refresh_previews)

            themes.append(
                {
                    "id": tid,
                    "name": name,
                    "comment": comment,
                    "path": str(entry.resolve()),
                    "source": source,
                    "count": count,
                    "sizes": sizes,
                    "preview": preview_path,
                }
            )

    themes.sort(key=lambda item: (0 if item["source"] == "user" else 1, item["name"].lower()))
    return themes


def find_theme_dir(theme_id: str) -> Path | None:
    clean = str(theme_id or "").strip()
    if not clean or "/" in clean or clean.startswith("."):
        return None
    for root_dir, _ in search_roots():
        cand = root_dir / clean
        if (cand / "cursors").is_dir():
            return cand.resolve()
    return None


def load_state() -> dict[str, Any]:
    if not STATE_FILE.is_file():
        return {}
    try:
        return json.loads(STATE_FILE.read_text(encoding="utf-8"))
    except Exception:
        return {}


def save_state(state: dict[str, Any]) -> None:
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    tmp = STATE_FILE.with_suffix(".tmp")
    tmp.write_text(json.dumps(state, indent=2) + "\n", encoding="utf-8")
    os.replace(tmp, STATE_FILE)


def update_default_index(directory: Path, effective_theme: str) -> None:
    try:
        default_dir = directory / "default"
        default_dir.mkdir(parents=True, exist_ok=True)
        idx = default_dir / "index.theme"
        content = (
            "[Icon Theme]\n"
            "Name=Default\n"
            "Comment=Default Cursor Theme\n"
            f"Inherits={effective_theme}\n"
        )
        tmp = idx.with_suffix(".tmp")
        tmp.write_text(content, encoding="utf-8")
        os.replace(tmp, idx)
    except OSError:
        pass


def update_gtk_settings(ini_path: Path, effective_theme: str, size: int) -> None:
    try:
        ini_path.parent.mkdir(parents=True, exist_ok=True)
        lines = ini_path.read_text(encoding="utf-8").splitlines() if ini_path.is_file() else ["[Settings]"]
        if not any(line.strip().lower() == "[settings]" for line in lines):
            lines.insert(0, "[Settings]")
        out: list[str] = []
        set_theme = False
        set_size = False
        for line in lines:
            stripped = line.strip()
            if stripped.startswith("gtk-cursor-theme-name="):
                out.append(f"gtk-cursor-theme-name={effective_theme}")
                set_theme = True
            elif stripped.startswith("gtk-cursor-theme-size="):
                out.append(f"gtk-cursor-theme-size={int(size)}")
                set_size = True
            else:
                out.append(line)
        if not set_theme:
            out.append(f"gtk-cursor-theme-name={effective_theme}")
        if not set_size:
            out.append(f"gtk-cursor-theme-size={int(size)}")
        tmp = ini_path.with_suffix(".tmp")
        tmp.write_text("\n".join(out) + "\n", encoding="utf-8")
        os.replace(tmp, ini_path)
    except OSError:
        pass


def write_hypr_cursor_conf(effective_theme: str, size: int) -> None:
    try:
        if not HYPR_CURSOR_CONF.parent.is_dir():
            return
        safe_theme = effective_theme.replace("\\", "\\\\").replace('"', '\\"')
        content = (
            "-- Auto-managed by Quickshell Cursor Theme service.\n"
            f'hl.env("XCURSOR_THEME", "{safe_theme}")\n'
            f'hl.env("XCURSOR_SIZE", "{int(size)}")\n'
            'hl.on("hyprland.start", function()\n'
            f'\thl.exec_cmd("hyprctl setcursor {safe_theme} {int(size)}")\n'
            "end)\n"
        )
        tmp = HYPR_CURSOR_CONF.with_suffix(".tmp")
        tmp.write_text(content, encoding="utf-8")
        os.replace(tmp, HYPR_CURSOR_CONF)
    except OSError:
        pass


def apply_system_cursor(effective_theme: str, size: int, run_hyprctl: bool = True) -> None:
    update_default_index(LOCAL_ICONS, effective_theme)
    update_default_index(LEGACY_ICONS, effective_theme)
    update_gtk_settings(HOME / ".config" / "gtk-3.0" / "settings.ini", effective_theme, size)
    update_gtk_settings(HOME / ".config" / "gtk-4.0" / "settings.ini", effective_theme, size)
    write_hypr_cursor_conf(effective_theme, size)

    if run_hyprctl:
        try:
            subprocess.run(
                ["hyprctl", "setcursor", effective_theme, str(int(size))],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=3,
                check=False,
            )
        except Exception:
            pass
        try:
            subprocess.run(
                ["gsettings", "set", "org.gnome.desktop.interface", "cursor-theme", effective_theme],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=2,
                check=False,
            )
            subprocess.run(
                ["gsettings", "set", "org.gnome.desktop.interface", "cursor-size", str(int(size))],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=2,
                check=False,
            )
        except Exception:
            pass


def build_themed_cursor(
    base_dir: Path,
    base_id: str,
    palette: dict[str, Any],
    style: str,
    prev_state: dict[str, Any],
) -> tuple[str, str, dict[str, str]]:
    body_rgb, outline_rgb, accent_rgb = resolve_paint_colors(palette, style, base_id=base_id)
    colors_meta = {
        "body": rgb_to_hex(body_rgb),
        "outline": rgb_to_hex(outline_rgb),
        "accent": rgb_to_hex(accent_rgb),
    }

    src_cursors = base_dir / "cursors"
    primary_cursor = find_primary_cursor(src_cursors)
    if not primary_cursor:
        raise RuntimeError(f"Cursor theme '{base_id}' has no cursor files")

    sig_payload = json.dumps(
        {
            "base": str(base_dir),
            "mtime": int(src_cursors.stat().st_mtime),
            "style": style,
            "colors": colors_meta,
        },
        sort_keys=True,
    )
    signature = hashlib.sha1(sig_payload.encode()).hexdigest()[:16]

    prev_slot = str(prev_state.get("slot") or "")
    prev_sig = str(prev_state.get("signature") or "")
    if prev_slot in SLOT_NAMES and prev_sig == signature and (LOCAL_ICONS / prev_slot / "cursors").is_dir():
        preview_png = CACHE_DIR / f"_themed_preview_{signature}.png"
        p_cur = find_primary_cursor(LOCAL_ICONS / prev_slot / "cursors")
        preview = save_preview_png(p_cur, preview_png, force=False) if p_cur else ""
        return prev_slot, preview, colors_meta

    # Alternate A/B slots so Hyprland and Wayland clients always reload updated pixels immediately
    next_slot = SLOT_NAMES[1] if prev_slot == SLOT_NAMES[0] else SLOT_NAMES[0]
    old_slot = SLOT_NAMES[0] if next_slot == SLOT_NAMES[1] else SLOT_NAMES[1]

    LOCAL_ICONS.mkdir(parents=True, exist_ok=True)
    LEGACY_ICONS.mkdir(parents=True, exist_ok=True)

    is_light_base, lum_lo, lum_hi = detect_theme_polarity(primary_cursor)

    staging_dir = Path(tempfile.mkdtemp(prefix=f".{next_slot}-", dir=str(LOCAL_ICONS)))
    try:
        os.chmod(staging_dir, 0o755)
        out_cursors = staging_dir / "cursors"
        out_cursors.mkdir(parents=True, exist_ok=True)
        os.chmod(out_cursors, 0o755)

        # Paint real cursor files first, then replicate symlinks cleanly
        symlinks: list[tuple[str, str]] = []
        for entry in src_cursors.iterdir():
            if entry.is_symlink():
                target = os.readlink(entry)
                symlinks.append((entry.name, target))
            elif entry.is_file():
                dst = out_cursors / entry.name
                paint_xcursor_file(
                    entry,
                    dst,
                    body_rgb,
                    outline_rgb,
                    accent_rgb,
                    is_light_base,
                    lum_lo,
                    lum_hi,
                )
                os.chmod(dst, 0o644)

        for name, target in symlinks:
            try:
                os.symlink(target, out_cursors / name)
            except OSError:
                pass

        # Ensure standard Wayland cursor-shape aliases exist if their counterpart is present
        for alias, target in (
            ("default", "left_ptr"),
            ("left_ptr", "default"),
            ("pointer", "hand2"),
            ("hand2", "pointer"),
            ("text", "xterm"),
            ("xterm", "text"),
        ):
            if not (out_cursors / alias).exists() and (out_cursors / target).exists():
                try:
                    os.symlink(target, out_cursors / alias)
                except OSError:
                    pass

        # Omit Inherits=<base_id> so loaders never fall back to uncolored base cursor files
        idx_content = (
            "[Icon Theme]\n"
            f"Name=dshell Themed ({base_id})\n"
            f"Comment=Auto-painted from {base_id} ({colors_meta['body']} / {colors_meta['outline']})\n"
        )
        idx_path = staging_dir / "index.theme"
        idx_path.write_text(idx_content, encoding="utf-8")
        os.chmod(idx_path, 0o644)

        dest_dir = LOCAL_ICONS / next_slot
        backup_dir = LOCAL_ICONS / f".{next_slot}.old"
        if backup_dir.exists():
            shutil.rmtree(backup_dir, ignore_errors=True)
        if dest_dir.exists() or dest_dir.is_symlink():
            if dest_dir.is_symlink():
                dest_dir.unlink()
            else:
                dest_dir.rename(backup_dir)
        staging_dir.rename(dest_dir)
        if backup_dir.exists():
            shutil.rmtree(backup_dir, ignore_errors=True)
    except Exception:
        shutil.rmtree(staging_dir, ignore_errors=True)
        raise

    # Mirror symlink in ~/.icons so XWayland / legacy XCursor loaders see the exact same slot
    legacy_link = LEGACY_ICONS / next_slot
    try:
        if legacy_link.is_symlink() or legacy_link.exists():
            if legacy_link.is_dir() and not legacy_link.is_symlink():
                shutil.rmtree(legacy_link, ignore_errors=True)
            else:
                legacy_link.unlink()
        os.symlink(LOCAL_ICONS / next_slot, legacy_link)
    except OSError:
        pass

    preview_png = CACHE_DIR / f"_themed_preview_{signature}.png"
    painted_primary = find_primary_cursor(LOCAL_ICONS / next_slot / "cursors")
    preview = save_preview_png(painted_primary, preview_png, force=True) if painted_primary else ""
    try:
        for old_prev in CACHE_DIR.glob("_themed_preview*.png"):
            if old_prev != preview_png:
                old_prev.unlink(missing_ok=True)
    except OSError:
        pass

    save_state(
        {
            "slot": next_slot,
            "signature": signature,
            "baseTheme": base_id,
            "style": style,
            "colors": colors_meta,
            "preview": preview,
        }
    )

    # Clean up the previous slot after we're ready to switch (caller applies next_slot right after)
    return next_slot, preview, colors_meta


def cleanup_inactive_slot(active_slot: str) -> None:
    for slot in SLOT_NAMES:
        if slot == active_slot:
            continue
        for base in (LOCAL_ICONS, LEGACY_ICONS):
            p = base / slot
            try:
                if p.is_symlink():
                    p.unlink()
                elif p.is_dir():
                    shutil.rmtree(p, ignore_errors=True)
            except OSError:
                pass


def load_palette(args: argparse.Namespace) -> dict[str, Any]:
    palette: dict[str, Any] = {}
    pfile = Path(args.palette_file).expanduser() if args.palette_file else DEFAULT_PALETTE_FILE
    if pfile.is_file():
        try:
            data = json.loads(pfile.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                palette.update(data)
        except Exception:
            pass
    for key, arg_name in (
        ("primary", "primary"),
        ("secondary", "secondary"),
        ("background", "background"),
        ("foreground", "foreground"),
        ("surface", "surface"),
        ("on_primary", "on_primary"),
        ("mode", "mode"),
    ):
        val = getattr(args, arg_name, None)
        if val:
            palette[key] = val
    return palette


def cmd_list(args: argparse.Namespace) -> int:
    themes = discover_themes(refresh_previews=args.refresh)
    state = load_state()
    state_prev = str(state.get("preview") or "")
    themed_preview = state_prev if (state_prev and Path(state_prev).is_file()) else ""
    out = {
        "ok": True,
        "themes": themes,
        "currentEnvTheme": os.environ.get("XCURSOR_THEME", ""),
        "currentEnvSize": int(os.environ.get("XCURSOR_SIZE", "32") or "32"),
        "themedPreview": themed_preview,
        "state": state,
    }
    print(json.dumps(out))
    return 0


def cmd_apply(args: argparse.Namespace) -> int:
    size = max(16, min(64, int(args.size or 32)))
    requested = str(args.theme or "").strip()
    if requested.startswith(GENERATED_PREFIX):
        requested = str(load_state().get("baseTheme") or "")
    base_dir = find_theme_dir(requested) if requested else None
    if base_dir is None:
        themes = discover_themes(refresh_previews=False)
        if not themes:
            print(json.dumps({"ok": False, "error": "No installed cursor themes found"}))
            return 1
        requested = themes[0]["id"]
        base_dir = Path(themes[0]["path"])

    style = str(args.style or "accent").strip().lower()
    if style not in ("accent", "surface", "duo"):
        style = "accent"

    if args.follow_theme:
        palette = load_palette(args)
        prev_state = load_state()
        effective_theme, preview, colors_meta = build_themed_cursor(
            base_dir, requested, palette, style, prev_state
        )
        cur_state = load_state()
        already_applied = (
            bool(prev_state.get("appliedFollowTheme")) is True
            and str(prev_state.get("appliedTheme") or "") == effective_theme
            and int(prev_state.get("appliedSize") or 0) == size
            and str(prev_state.get("signature") or "") == str(cur_state.get("signature") or "")
            and HYPR_CURSOR_CONF.is_file()
        )
        if not already_applied:
            apply_system_cursor(effective_theme, size, run_hyprctl=not args.no_hyprctl)
            cur_state["appliedTheme"] = effective_theme
            cur_state["appliedSize"] = size
            cur_state["appliedFollowTheme"] = True
            save_state(cur_state)
        cleanup_inactive_slot(effective_theme)
        print(
            json.dumps(
                {
                    "ok": True,
                    "baseTheme": requested,
                    "effectiveTheme": effective_theme,
                    "size": size,
                    "followTheme": True,
                    "style": style,
                    "colors": colors_meta,
                    "preview": preview,
                }
            )
        )
        return 0

    prev_state = load_state()
    already_applied = (
        prev_state.get("appliedFollowTheme") is False
        and str(prev_state.get("appliedTheme") or "") == requested
        and int(prev_state.get("appliedSize") or 0) == size
        and HYPR_CURSOR_CONF.is_file()
    )
    if not already_applied:
        apply_system_cursor(requested, size, run_hyprctl=not args.no_hyprctl)
        prev_state["appliedTheme"] = requested
        prev_state["appliedSize"] = size
        prev_state["appliedFollowTheme"] = False
        save_state(prev_state)
    primary_cur = find_primary_cursor(base_dir / "cursors")
    preview = ""
    if primary_cur:
        safe_key = hashlib.sha1(f"{requested}|{(base_dir / 'cursors').resolve()}".encode()).hexdigest()[:12]
        preview = save_preview_png(primary_cur, CACHE_DIR / f"{requested}-{safe_key}.png", force=False)
    print(
        json.dumps(
            {
                "ok": True,
                "baseTheme": requested,
                "effectiveTheme": requested,
                "size": size,
                "followTheme": False,
                "style": style,
                "colors": {},
                "preview": preview,
            }
        )
    )
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="dshell cursor theme switcher and palette painter")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_list = sub.add_parser("list", help="List installed cursor themes")
    p_list.add_argument("--refresh", action="store_true", help="Regenerate cached cursor preview PNGs")

    p_apply = sub.add_parser("apply", help="Apply or paint and apply a cursor theme")
    p_apply.add_argument("--theme", default="", help="Base cursor theme directory name")
    p_apply.add_argument("--size", type=int, default=32, help="Cursor size in px")
    p_apply.add_argument("--follow-theme", action="store_true", help="Paint cursor with current theme colors")
    p_apply.add_argument("--style", default="accent", choices=["accent", "surface", "duo"])
    p_apply.add_argument("--palette-file", default="", help="Path to palette.json")
    p_apply.add_argument("--primary", default="")
    p_apply.add_argument("--secondary", default="")
    p_apply.add_argument("--background", default="")
    p_apply.add_argument("--foreground", default="")
    p_apply.add_argument("--surface", default="")
    p_apply.add_argument("--on-primary", default="")
    p_apply.add_argument("--mode", default="")
    p_apply.add_argument("--no-hyprctl", action="store_true", help="Skip live hyprctl/gsettings calls")

    args = parser.parse_args(argv)
    if args.cmd == "list":
        return cmd_list(args)
    return cmd_apply(args)


if __name__ == "__main__":
    sys.exit(main())
