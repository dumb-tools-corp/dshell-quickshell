# Theming & Design System Guide (`dtheme` + Base UI)

This guide explains how **dtheme (`2.0.0-v`, written in V)** generates adaptive color palettes, matches wallpapers in **OKLab** color space, and drives Quickshell's visual modes (`Brutalist`, `M3`, `Expressive`, `Full`) across Hyprland, Quickshell, SDDM, GTK, Qt, Ghostty, and Firefox. Quickshell components use the shared Base UI system in `ui/`.

**Contents:** [Presets & OKLab Matching](#1-design-system-inspiration-presets--oklab-wallpaper-adaptation) · [Quickshell Design Tokens](#2-quickshell-design-tokens-themeqml-configqml-and-ui-primitives) · [Templates & Live Reload](#3-template-engine--live-reload)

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

## 2. Quickshell Design Tokens (`Theme.qml`, `Config.qml`, `ui/`)

### 2.1 Brutalist Visual System

Quickshell uses a single **Brutalist** visual system with zero rounded corners (`0px` across all shell surfaces, popups, dialogs, dock, widgets, SDDM, and Hyprland windows via `decoration.rounding = 0`):

- **Typography (`Theme.fontFamily`)**: `Config.fontFamily` (`JetBrainsMono Nerd Font Propo` by default).
- **Iconography**:
  - **Top Bar (`modules/*.qml`)**: ALWAYS uses **JetBrainsMono Nerd Font Propo** (`Theme.barIcon(...)` + `Theme.barIconFont` / `Theme.nerdIconFontFamily`, backed by `IconMap.resolveBarNerd(...)` / `BAR_NERD_BY_NAME`). Do **not** switch top-bar icons to Lucide.
  - **Popups, Settings, Launcher, Notifications, Overlays, LockScreen & SDDM**: Use **Lucide v1.96.0** (`~/.local/share/fonts/lucide.ttf` via `Theme.icon(...)` / `BaseIcon`, backed by `IconMap.resolveLucide(...)`).
- **Shared primitives (`ui/Base*.qml`)**: Build shell controls on the Base UI components and `Theme.qml` tokens instead of defining parallel component variants in feature folders.
- **Geometry**: All corner radius tokens (`cardRadius`, `popupRadius`, `dialogRadius`, `controlRadius`, `radiusPill`, `barRadius`, `notifRadius`, `osdRadius`, `Config.cornerRadius`, `listGap`) are locked to `0`, paired with crisp `1px` structural borders (`2px` in high-contrast mode).
- **Motion**: Crisp `Easing.OutCubic` curves with `0` spring overshoot (`Config.reducedMotion` zeroes all motion durations).
- **Surface Containers**: Palette-faithful steps (`background`, `surface`, `surface_variant`) from `dtheme`.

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
