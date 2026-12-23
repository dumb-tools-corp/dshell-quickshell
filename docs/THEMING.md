# Theming & Design System Guide (`dtheme` + Material 3)

This guide explains how **dtheme (`2.0.0-v`, written in V)** generates adaptive color palettes, matches wallpapers in **OKLab** color space, and drives Quickshell's four Material 3 shape levels (`Brutalist`, `M3`, `Expressive`, `Full`) across Hyprland, Quickshell, SDDM, GTK, Qt, Ghostty, and Firefox.

**Contents:** [Presets & OKLab Matching](#1-design-system-inspiration-presets--oklab-wallpaper-adaptation) · [Quickshell Design Tokens](#2-quickshell-design-tokens-themeqml-configqml-m3iconqml) · [Templates & Live Reload](#3-template-engine--live-reload)

> **Companion repository:** The V-native `dtheme` source and CLI live in `~/Projects/dtheme` (override with `make DTHEME_DIR=/path/to/dtheme install`). Runtime config and templates live in `~/.config/theme/`. For shell setup and screenshots, see [README.md](../README.md).

---

## 1. Design System: Inspiration Presets + OKLab Wallpaper Adaptation

The `dtheme` engine combines **14 built-in theme presets** with **OKLab perceptual wallpaper extraction & classification**:

### 1.1 Built-in Inspiration Presets (14)

Every preset includes both **dark** and **light** palettes (`background`, `foreground`, `surface`, `surface_variant`, `outline`, `primary`, `secondary`, `tertiary`, `error`, `warning`, `success`), with `on_*` contrast pairs and ANSI `color0`–`color15` computed automatically:

| Preset | Dark / Light Character |
| --- | --- |
| `vercel-black` *(default)* | Pitch-black `#050505` / `#0a0a0a` / `#141414` dark and `#fafafa` / `#ffffff` light |
| `nord` | Polar Night, Snow Storm, Frost, and Aurora |
| `catppuccin` | Mocha (dark) and Latte (light) |
| `tokyo-night` | Tokyo Night (dark) and Tokyo Day (light) |
| `gruvbox` | Warm retro Gruvbox Dark & Light |
| `rose-pine` | Rose Pine Main (dark) and Dawn (light) |
| `dracula` | Dracula (dark) and Alucard (light) |
| `kanagawa` | Kanagawa Wave (dark) and Lotus (light) |
| `everforest` | Everforest Dark & Light |
| `one-dark` | Atom One Dark & One Light |
| `solarized` | Precision CIELAB Solarized Dark & Light |
| `monokai` | Classic Monokai Pro charcoal & neon accents |
| `ayu` | Warm-gold Ayu Mirage/Dark & Ayu Light |
| `oxocarbon` | IBM Carbon deep obsidian with magenta & cyan pops |

Custom presets live in `~/.config/theme/presets/<name>.toml` (scaffold one via `dtheme preset export <name>`).

### 1.2 OKLab Wallpaper Extraction & Theme Matching

1. **Decoding**: PNG, JPEG, and BMP load natively via V's `stbi` module; `.webp` falls back to `magick`.
2. **Feature Extraction**: Sampled pixels convert to **OKLab** to compute dominant background tone (`bg_hex`), average lightness/chroma, and up to 4 hue-binned accents (`chroma^1.35` weighting, minimum OKLab separation `0.085`). Extracted features cache in `~/.cache/dtheme/wallpaper-index.json`.
3. **Classification & Auto-Pairing**:
   - `dtheme classify [IMAGE|--all]` ranks every wallpaper against all presets in OKLab space.
   - `dtheme match-wallpaper <NAME> [--apply]` finds the closest wallpaper for a preset in `wallpaper_dir` (default `~/Pictures/Wallpapers`).
   - `dtheme preset set <NAME> --match-wallpaper` (wired to the **Match wallpaper** toggle in **Control Center → Appearance → Theme Presets**) switches the preset, applies the best-matching wallpaper via `awww`, and regenerates all templates in one step.

### 1.3 Per-Color Inspiration Strength (`0.00` – `1.00`)

Every role blends in OKLab between the **wallpaper-derived value (`0.00`)** and the **inspiration preset (`1.00`)**, with automatic WCAG contrast enforcement (`>= 3.2:1` against `surface`, iterating up to `3.6:1`) and automatic dark/light `on_*` ink selection:

- Resolution precedence: per-color override in `[strength]` → group default (`surfaces`, `text`, `accents`, `semantic`, `ansi`) → global `[theme].strength`.
- Default group strengths: `surfaces = 1.00`, `text = 1.00`, `accents = 0.55` (`0.65` from `init`), `semantic = 0.65`, `ansi = 0.45`.

---

## 2. Quickshell Design Tokens (`Theme.qml`, `Config.qml`, `M3Icon.qml`)

### 2.1 Material 3 Shape Levels (`Brutalist` → `M3` → `Expressive` → `Full`)

Configured in **Settings → Appearance & Color → Shape & Rounding** (`Config.designLevel`, persisted in `settings.json`). Legacy numeric `Config.cornerRadius` values are migrated to the matching level on load. **Material You 3** is a one-click toggle for `full` (also enabling smooth spring motion, Hyprland animations/blur/shadows, and softer accent blending); turning it off selects `brutalist`.

| Token | `brutalist` | `material3` | `expressive` | `full` |
| --- | --- | --- | --- | --- |
| `Config.cornerRadius` (legacy derived) | `0` | `12` | `16` | `24` |
| `shapeExtraSmall` | `0` | `4` | `6` | `8` |
| `shapeSmall` (`barRadius`, `controlRadius`) | `0` | `8` | `10` | `16` |
| `shapeMedium` (`cardRadius`) | `0` | `12` | `16` | `24` |
| `shapeLarge` (`popupRadius`, `notifRadius`) | `0` | `16` | `22` | `32` |
| `shapeExtraLarge` (`dialogRadius`) | `0` | `28` | `32` | `38` |
| `shapeFull` (`radiusPill`, `osdRadius`, nav/toggle) | `0` | `999` | `999` | `999` |

- **Window rounding sync**: `HyprSettings` keeps `decoration.rounding` aligned with `Theme.shapeMedium` (0px at Brutalist, 12px M3, 16px Expressive, 24px Full).
- **Motion**: `material3` uses smooth `Easing.OutCubic` transitions; `expressive` and `full` enable `springMotion` overshoot (`Easing.OutBack` + overshoot); `Config.reducedMotion` zeroes all motion durations.
- **Opaque overlays**: OSD pills use solid `surfaceContainerHigh` and notification cards/toast edges use solid `surfaceContainer` / `surfaceContainerHigh` rather than alpha colors.
- **Icon fallback**: `IconMap.js` maps Material Symbol names and PUA glyphs so unmapped icons resolve consistently through `M3Icon`.

### 2.2 Motion & Tonal Surface Containers

- **Motion Tokens** (`Theme.qml`): spatial durations (`motionFastSpatialDuration`, `motionDefaultSpatialDuration`, `motionSlowSpatialDuration`), effect durations (`motionFastEffectsDuration`, `motionDefaultEffectsDuration`), and easing (`motionSpatialEasing`: `Easing.OutBack` with overshoot for `expressive`/`full`, `Easing.OutCubic` otherwise). All durations collapse to `0` when `Config.reducedMotion` is enabled.
- **Tonal Containers** (`Theme.qml`): `surfaceContainerLowest`, `surfaceContainerLow`, `surfaceContainer`, `surfaceContainerHigh`, `surfaceContainerHighest`, `primaryContainer`, and `on_primary_container` *(snake_case avoids Qt 6 QML's `on<Property>` signal-handler name clash with `primaryContainer`)*.

### 2.3 Iconography Split (`M3Icon.qml` & `IconMap.js`)

- **UI Surfaces** (popups, Control Center, launcher, overlays, desktop widgets): Render crisp **Material Symbols Rounded** (`~/.local/share/fonts/MaterialSymbolsRounded.ttf`) via `M3Icon` and `Theme.icon(...)`.
- **Top Bar Only** (`modules/*`): Retains the original **Nerd Font** glyphs (`Theme.fontFamily`) for crisp monospace bar alignment.

---

## 3. Template Engine & Live Reload

Templates live in `~/.config/theme/templates/` and register under `[templates]` in `~/.config/theme/config.toml`.

- **Variables**: `inspiration`, `mode`, `background`, `foreground`, `cursor`, `surface`, `on_surface`, `surface_variant`, `on_surface_variant`, `primary`, `on_primary`, `secondary`, `tertiary`, `outline`, `outline_variant`, `error`, `on_error`, `warning`, `on_warning`, `success`, `on_success`, and `color0`–`color15`.
- **Filters (`|`)**: `strip`, `rgb`, `rgba(a)`, `lighten(t)`, `darken(t)`, `blend(other, t)`.
- **Live Reloads**: Quickshell (`quickshell ipc call theme reload` + `FileView` on `palette.json`), Hyprland (`hyprctl reload`), Ghostty (`SIGUSR2`), Firefox (`dtheme-host` via `inotify`), GTK/portal (`gsettings color-scheme`), and SDDM (`dtheme sync-sddm`).

### Quickshell Theme IPC

```sh
quickshell ipc call theme reload
quickshell ipc call theme toggle
quickshell ipc call theme setMode dark
quickshell ipc call theme setPreset gruvbox
quickshell ipc call theme setStrength primary 0.35
quickshell ipc call theme apply /path/to/wallpaper.jpg
quickshell ipc call theme applyOn /path/to/wallpaper.jpg DP-1
quickshell ipc call theme reapply
```

For full `dtheme` CLI reference, OKLab scoring equations, and adding new app templates, see `~/Projects/dtheme/docs/THEMING.md`.
