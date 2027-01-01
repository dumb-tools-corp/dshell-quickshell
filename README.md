# dshell — Hyprland & Quickshell Desktop Shell

A fast, modular desktop shell for **Hyprland** on Arch Linux, built with **Quickshell** (`QtQuick`), a Rust **dsearch** search/OCR backend, and two V-native companion tools: **dctl** (system & widget helper) and **dtheme** (OKLab adaptive theming engine).

[Screenshots](#screenshots) · [Features](#features) · [Quick Start](#installation--setup) · [Launcher & Shortcuts](#launcher--shortcuts) · [IPC](#common-ipc-commands) · [Docs](#documentation)

---

## Screenshots

| Desktop & Widgets | Control Center |
| :---: | :---: |
| ![Desktop with top bar and widgets](screenshots/desktop-widgets.png) | ![Control Center](screenshots/settings.png) |
| **Launcher** | **Widget Center** |
| ![Application, file, and command launcher](screenshots/launcher.png) | ![Desktop widget manager](screenshots/widgets-center.png) |

---

## Features

- **Minimal Top Bar & Dock:** 3-zone configurable bar with Roman numeral workspaces, auto-hide, adaptive opacity, lazy-loaded popups, drag-to-reorder dock, minimization/restoration (`special:minimized`), and `Super+Space` peek with `1`–`9` quick-select.
- **Standalone Settings & Control Center:** GNOME-inspired Settings app with visual keyboard layout schematics, live-editable Hyprland keybinds (`conf/keymaps.lua`), Base-styled Window Rules editor, per-workspace layouts & workspace count slider, per-layout focus policies, custom window border color picker, and full launcher settings search.
- **Launcher & Search:** Keyboard-driven search for apps, Flatpaks/AppImages, settings, files (`dsearch` + OCR + HTML previews), clipboard, emoji, wallpapers, calculator, and `!` bangs.
- **Desktop Widgets:** 7 built-in widgets plus installable SQLite-backed external widgets with per-widget permissions and occlusion pausing.
- **Theming & Overlays:** Adaptive OKLab palettes (`dtheme`), sharp geometry with shared Base UI primitives, Lucide icons, PAM lock screen (+ SDDM theme), Capture Studio, floating CSD-aware titlebars (`dshell-titlebars`), and native OSD.

---

## Installation & Setup

### 1. Install Dependencies (Arch Linux)

```fish
pacman -S quickshell hyprland networkmanager iw cliphist wl-copy wtype powerprofilesctl libnotify sqlite
```

Optional companions on `PATH`:
- **`dsearch`** — file/content indexing, semantic/visual search, OCR, and local RAG.
- **`dctl`** (`~/Projects/dctl`) — V-native helper binary for atomic writes, Wi-Fi QR/hotspot, wallpaper thumbnails, battery history, doc previews, and the SQLite widget registry.
- **`dtheme`** (`~/Projects/dtheme`) — V-native OKLab palette generator and template engine.
- **`dshell-titlebars`** (`~/Projects/dshell-titlebars`) — patched `omarchy-hyprland-titlebars` Hyprland plugin providing CSD-aware floating titlebars with fullscreen auto-hide, snap-offset queries, and live dark/light theme syncing.

### 2. Build, Install & Verify

```fish
# Build and install dctl (and dtheme if present at ~/Projects/dtheme) into ~/.local/bin
make install

# Run full verification: dctl tests, qmllint, software-backend check, JSON/script validation, widget registry audit & SDDM drift check
make check

# Sync the matching SDDM lockscreen theme (optional, requires sudo)
sudo make install-sddm
```

### 3. Recommended User Service (`~/.config/systemd/user/quickshell.service`)

```ini
[Unit]
Description=Quickshell Desktop Shell (dshell)
PartOf=graphical-session.target
After=graphical-session.target
Wants=cliphist.service

[Service]
Type=simple
Environment=QSG_RENDER_LOOP=basic
Environment=QT_QUICK_BACKEND=software
Environment=QT_LOGGING_RULES=qt.svg.draw.warning=false
Environment=MALLOC_CONF=narenas:2,dirty_decay_ms:500,muzzy_decay_ms:500,tcache_max:4096
ExecStart=/usr/bin/quickshell
KillMode=process
Restart=on-failure
RestartSec=1

[Install]
WantedBy=graphical-session.target
```

> **Tips:**
> - `KillMode=process` paired with `systemd-run --user --scope` app launches ensures GUI apps opened from the launcher stay alive when you restart `quickshell.service`.
> - `QT_QUICK_BACKEND=software` avoids ~200+ MB of Vulkan DRM buffers for always-on bar/desktop layers (see [Performance Guide](docs/PERFORMANCE.md) for trade-offs).
> - Rebuild `quickshell` whenever your system Qt version updates past the version it was compiled against.

---

## Launcher & Shortcuts

| Mode | Shortcut | Prefix in All Mode | What It Does |
| --- | --- | --- | --- |
| **All** | `Alt+1` | *(default)* | Apps, open windows, commands, files, math/conversions, and `!` bangs |
| **Files** | `Alt+2` | `/` | Filenames, `dsearch` content, OCR, visual search, and HTML live preview |
| **Clipboard** | `Alt+3` | `;` | Browse, preview, pin, and paste `cliphist` history |
| **Emoji** | `Alt+4` | `'` | Emoji grid that pastes silently without polluting clipboard history |
| **Snippets** | `Alt+5` | `,` | Expandable text snippets with `{clipboard}` support |
| **Wallpapers** | `Alt+6` | — | Visual wallpaper browser with global or per-monitor apply |
| **Widgets** | `Alt+7` | — | Enable, configure, install, and inspect desktop widgets |
| **Hidden Apps** | Action | — | View and restore hidden desktop entries |

**Keybindings & Prefixes:**
- `Tab` / `Shift+Tab` — cycle modes
- `Ctrl+N` / `Ctrl+P` (or `Down` / `Up`) — move selection
- `Alt+P` — pin or unpin the selected app, command, or clipboard entry
- `Ctrl+K` / `Ctrl+B` — open item actions menu
- `Ctrl+O` — run printed-text OCR on the selected image
- `>` — run a shell command (`Enter` detached, `Ctrl+Enter` in terminal)
- `=` — calculator, percentages, unit & base conversions
- `!` — run a configured bang (see [Bangs Guide](docs/BANGS.md))

---

## Common IPC Commands

Use `qs ipc call` (or `quickshell ipc call`) from keybinds or scripts:

```fish
# Launcher
qs ipc call launcher toggle all
qs ipc call launcher open files
qs ipc call launcher reindex

# Top bar
qs ipc call bar toggleAutoHide
qs ipc call bar setAutoHide true
qs ipc call bar getLayout

# Popups & Notifications
qs ipc call popup toggle settings
qs ipc call popup close
qs ipc call notifications toggleCenter
qs ipc call notifications toggleDnd
```

See [Architecture & Developer Guide](docs/ARCHITECTURE.md#4-complete-ipc-reference) for the full IPC table.

---

## Project Layout

| Path | Responsibility |
| --- | --- |
| `shell.qml`, `ShellIpcHandlers.qml`, `Config.qml`, `Theme.qml` | Shell root, IPC targets, atomic settings persistence, and design tokens |
| `bar/`, `modules/`, `dock/` | Minimal top bar, 3-zone module host, lazy popup host, status pills, and application dock |
| `ui/` | Shared Base UI primitives and design-system components used throughout the shell |
| `settings/` | Standalone Settings app (Layout & Snap, Window Rules, Mouse/Touchpad, Keyboard schematics, Editable Shortcuts) |
| `popups/`, `popups/panels/` | Shared UI primitives, direct bar popups, Control Center, and reusable panels |
| `launcher/` | Multi-mode launcher UI, `dsearch` integration, previews, wallpapers, and widgets manager |
| `widgets/` | Desktop widget layer, `ExternalWidgetHost`, and 7 built-in pure-QML widgets |
| `overlays/` | Lock screen, Capture Studio, Window Switcher, Snap Overlay, Keybinds, OSD, Polkit & BlueZ dialogs |
| `services/` | Event-driven hardware, network, audio, display, media, drives, notification, and registry singletons |
| `assets/`, `data/`, `scripts/` | Bundled local SVG icons/QR assets, static bangs/emoji/codepoint data, and local Python helper/cache scripts |
| `sddm/quickshell-lock/` | SDDM login theme synced with `overlays/LockScreen.qml` |

---

## Documentation

| Guide | Topics Covered |
| --- | --- |
| [Architecture & Developer Guide](docs/ARCHITECTURE.md) | System diagram, directory map, lifecycle strategy, complete IPC reference, and extension recipes |
| [Launcher Guide](docs/LAUNCHER.md) | Modes, shortcuts, `dsearch` semantic/visual indexing, OCR, HTML previews, and local RAG |
| [Bangs Guide](docs/BANGS.md) | Built-in `!` bangs, custom URL/command/shell bangs, and live reload |
| [Theming & Design System](docs/THEMING.md) | `dtheme` presets, OKLab wallpaper matching, Base UI tokens, Lucide and top-bar icon rules, and templates |
| [Widget Platform](docs/WIDGETS_PLATFORM.md) | Package layout, `manifest.json`, permissions, SQLite schema, `dctl widget` CLI, and `widgetApi` |
| [Notifications & Native OSD](docs/NOTIFICATIONS.md) | `NotificationDaemon` vs. `OsdOverlay`, hardware keybinds, privacy gating, and IPC |
| [Performance & Memory Tuning](docs/PERFORMANCE.md) | Lazy loading, warm caches, occlusion gating, software backend trade-offs, and RSS measurement |
