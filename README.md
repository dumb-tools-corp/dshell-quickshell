# dotfiles-2

Personal Linux desktop configuration built around **Hyprland** and **Quickshell**. The repository contains a modular Quickshell shell, launcher, settings/control center, notification integration, scripts, and supporting configuration data.

## Overview

- Root keeps the core entry, config/layout, and appearance files: `shell.qml`, `qmldir`, `Config.qml`, `BarLayoutConfig.js`, `DesktopLayoutConfig.js`, and `Theme.qml`.
- `services/` holds all reactive domain singletons (`Battery`, `Audio`, `WifiState`, `BluetoothPower`, `Caffeine`, `Brightness`, `NightLight`, `Display`, `HyprSettings`, `Keybinds`, `CalendarService`, `Media`, `ShellHealth`, `RuntimeState`, `FocusModes`, `Notify`, `ShellState`) and background daemons (`NotificationDaemon`, `BatteryMonitor`).
- `bar/` (`Bar.qml`) and `modules/` (`BarIconModule` base + status/workspace/layout/tray/privacy modules) provide the top/bottom panel with optional hover auto-hide, smart contrast, and lazy-loaded popups.
- `popups/panels/` holds the reusable domain views (`BatteryPanel`, `WifiPanel`, `BluetoothPanel`, `AudioPanel`, `DisplayPanel`, and `*SettingsPanel`), composed identically by both the direct bar popups (`popups/*Popup.qml`), the unified Control Center (`popups/SettingsPopup.qml`), and `SettingsCenter.qml`.
- **Wi-Fi & Concurrent Hotspot**: `WifiState` + `WifiPanel` + `scripts/hotspot_ctl.sh` support starting a Wi-Fi AP hotspot while keeping wired Ethernet or an active managed Wi-Fi connection up (using a same-channel virtual AP interface via `iw` + NetworkManager `ipv4.method shared`), alongside inline QR sharing, Enterprise EAP (`PEAP`/`TTLS`/`PWD`), and captive-portal detection.
- `widgets/` (`Desktop.qml` + widget catalog) provides a per-monitor wallpaper-level surface with draggable, lock/occlusion-gated desktop widgets plus a right-click context menu.
- `launcher/` (`Launcher.qml` + subviews) provides application, open-window, and command search, hybrid file and image search, clipboard history (with pinning and incognito pause), emoji selection, snippets, wallpaper browser, desktop widget picker, calculator/unit/base conversion, configurable bangs, and file OCR.
- `overlays/` holds fullscreen/modal overlays: `LockScreen.qml` (replicated by the synced SDDM `quickshell-lock` theme), `OsdOverlay.qml`, `PowerMenu.qml`, `CaptureStudio.qml`, `WindowSwitcher.qml`, `SnapOverlay.qml`, `KeybindsOverlay.qml`, `SettingsCenter.qml`, `PolkitDialog.qml`, and `BluetoothPairingDialog.qml`.
- `scripts/` contains shell helpers (`atomic_write.py`, `hotspot_ctl.sh`, `bluez_agent.py`, `screensaver_bridge.py`, `graceful_sleep.sh`, `wifi_qr.py`, `wallpaper_contrast.py`, `fetch_stocks.py`, `pick_folder.py`, `battery_history.py`, `battery_limit.sh`, `list_wallpapers.py`, `doc_preview.py`, `dsearch_settings.py`, etc.); the `dtheme` theme engine lives in `~/Projects/dtheme/` (overrideable via `DTHEME_DIR` in `Makefile`; runtime config in `~/.config/theme/`).
- `docs/` contains architecture, theming, launcher, bangs, notification, and performance guides.

## Launcher

| Mode | Shortcut | Sigil in All mode | Purpose |
| --- | --- | --- | --- |
| All | `Alt+1` | Default | Search apps, open windows (window switching), commands, file contents, snippets, calculator/base conversions, and web/dsearch bangs |
| Files | `Alt+2` | `/` | Search filenames and indexed document/image content |
| Clipboard | `Alt+3` | `;` | Browse, preview, pin, incognito-pause, copy, and paste `cliphist` entries (with terminal-aware paste) |
| Emoji | `Alt+4` | `'` | Search and paste emoji |
| Snippets | `Alt+5` | `,` | Search, expand (`{clipboard}`), create, and delete text templates |
| Wallpapers | `Alt+6` | — | Visual wallpaper browser, search, randomizer, and per-monitor apply |
| Widgets | `Alt+7` | — | Interactive desktop widget picker and stored widget data browser |
| Hidden apps | Launcher action | — | View and unhide hidden desktop entries |

In All mode, `/`, `;`, `'`, and `,` switch to Files, Clipboard, Emoji, and Snippets, and `Tab`/`Shift+Tab` cycles modes. Use `Ctrl+N`/`Ctrl+P` for result navigation and `Alt+P` to pin apps/commands (or clipboard entries in Clipboard mode). The launcher also supports shell execution with `>`, calculator expressions (including hex/bin/base conversion and natural percentages like `20% of 150`) with `=`, and configurable `!` bangs.

Quickshell IPC:

```sh
quickshell ipc call launcher toggle all
quickshell ipc call launcher open files
quickshell ipc call launcher reindex
quickshell ipc call launcher reloadConfig
quickshell ipc call bar toggleAutoHide
quickshell ipc call bar setAutoHide true
quickshell ipc call bar getLayout
quickshell ipc call display cycle
```

The bar's hover auto-hide is a persisted preference (`autoHideBar`) in
`~/.config/quickshell/settings.json`. It is disabled by default. Enable it
with `quickshell ipc call bar setAutoHide true`, or toggle it with
`quickshell ipc call bar toggleAutoHide`. When enabled, the bar slides away
after the pointer leaves and reveals itself when the pointer reaches the thin
3-pixel strip at the edge. Open bar popups keep the bar revealed.

## dsearch integration

dsearch provides the local Rust backend for indexing, content search, visual retrieval and OCR. The launcher expects dsearch on PATH.

- `dsearch index sync` synchronises files and starts eligible image indexing.
- `dsearch query QUERY` performs file-content and visual retrieval.
- `dsearch search QUERY` combines indexed files with saved web articles, AI conversations and generated answers. The launcher displays saved conversations and articles alongside file matches and opens them in the dsearch frontend.
- After enabling semantic indexing, dsearch fuses lexical results with MiniLM document vectors and CLIP cross-modal image vectors.
- AI answering is explicitly on demand: the launcher shows an **Ask AI about this search** item and opens the persistent dsearch frontend only when selected.
- Image-file results expose **Find Visually Similar Images**, backed by `dsearch query --image PATH` (uses the configured default result limit).
- **Index Images (Rust OCR + Vision)** runs `dsearch index sync-images`.

### Enable semantic and visual search

Semantic indexing is deliberately opt-in. In the launcher, choose **Build Semantic & Visual Index**. This runs:

```sh
dsearch config set indexing.embeddings_enabled true
dsearch index sync
dsearch index embed
```

This downloads the local MiniLM and CLIP models, backfills vectors for existing documents and images, and stores the enabled state in the launcher state file. It can use additional CPU and RAM during the initial backfill. Once enabled, future launcher syncs keep embeddings updated. Search inference remains local.

To disable semantic search and future embedding updates, choose **Disable Semantic & Visual Search** in the launcher. This updates dsearch configuration. Existing vectors and downloaded model files are retained.

### OCR

The launcher uses dsearch's Rust-native OCR commands:

- **Extract Printed Text (Rust OCR)** runs `dsearch ocr file PATH`.
- **Recognise Formula as LaTeX** runs `dsearch ocr file PATH --math`.
- `Ctrl+O` runs printed-text OCR on the selected image file.
- dsearch copies and pastes the result into the previously focused window.

Clipboard images remain available for preview, copying and pasting. Clipboard-image OCR actions are intentionally not exposed. General handwritten prose does not yet have a dedicated handwriting model. See [dsearch model setup](https://github.com/oarabilekoore/dsearch/blob/main/docs/MODELS.md) for supported formats and limitations.

## Index state and searchable roots

dsearch stores its state under `~/.local/state/dsearch` by default. Search roots include Documents, Downloads, Pictures, Videos, and Projects. The launcher caches filenames in `file-index.txt` and watches `index.rev` while open, refreshing its cache and active search after a completed sync.

## Notifications and status messages

Quickshell owns `org.freedesktop.Notifications` via `NotificationDaemon.qml` (with `persistenceSupported: true`, `resident`/`transient` hint support, and lockscreen toast/sound gating) and renders notifications with `popups/NotificationCard.qml`, `popups/NotificationToasts.qml`, and `popups/NotificationCenter.qml`. See [Notifications guide](docs/NOTIFICATIONS.md) for behaviour, native OSD integration, and DND rules.

## Desktop widgets and context menu

The desktop layer runs below normal application windows and above the wallpaper, rendering each widget only on its assigned monitor and automatically pausing timers, pollers, and animations when locked or occluded by fullscreen/maximized windows. Right-click an empty desktop area to open the desktop menu. Widgets can be dragged independently; their layout geometry is saved atomically in `settings.json` while user content (notes, todos, habits, etc.) is persisted atomically in `widget-data.json`.

The menu can hide/show widgets, open the Wallpaper browser or Settings Center, open the Quickshell configuration in Neovim, and refresh the generated theme palette. Press `Esc` to dismiss the menu.

## Keyboard

`Esc` closes whatever is open: bar popups, the launcher (first closes its action menu or confirmation) and the active launcher or popup. `quickshell ipc call popup close` does the same from a keybind.

## Requirements

- Hyprland (`hyprctl`) and Quickshell with Qt Quick
- dsearch on `PATH`: launcher search, OCR and the calendar popup (`dsearch calendar list|add|open`)
- `libnotify` (`notify-send`) — Quickshell's built-in `NotificationDaemon` owns `org.freedesktop.Notifications` directly (no SwayNC required)
- `cliphist`, `wl-copy`, `wtype` for clipboard workflows
- `~/.config/hypr/scripts/caffeine.sh` (toggle script using `systemd-inhibit --what=idle` and creating/removing `$XDG_RUNTIME_DIR/dshell_caffeine_on` so `hypridle` pre-sleep locking stays active)
- `NetworkManager` (`nmcli`) and `iw` (for concurrent Wi-Fi + Hotspot via `scripts/hotspot_ctl.sh`)
- `powerprofilesctl`, `hyprsunset`, `xdg-open`, and a terminal (`terminalCmd`, default `ghostty`)
- To build the native `dtheme` helper: a C compiler, `make`, `stb` (`stb_image.h`), and the `dtheme` source repository (default `~/Projects/dtheme`, overrideable via `DTHEME_DIR`)

## Installation

This repository is a collection of desktop configuration files rather than a universal installer. Review the files and adapt paths and dependencies before deploying them.

The shell entry point is `shell.qml`. Quickshell should load the repository's shell entry point, with the repository's QML modules and supporting data kept together. dsearch must be installed and available on PATH.

Build and install the native `dtheme` helper into `~/.local/bin` with:

```sh
make install
# Or if dtheme is cloned elsewhere:
make DTHEME_DIR=/path/to/dtheme install
```

## Configuration and data

- `Config.qml` defines persisted preferences (fonts, bar size, bar layout zones, clock format, widget geometry, and `terminalCmd`) and writes atomically via temp-file + `os.replace` (`scripts/atomic_write.py`).
- Core shell preferences are stored at `~/.config/quickshell/settings.json`; user widget content (`desktopWidgetData`) is split into `~/.config/quickshell/widget-data.json`. Per-machine files (`settings.json`, `widget-data.json`, `palette.json`, `bangs.json`, `snippets.json`) are git-ignored.
- Launcher bangs merge bundled defaults from `~/.config/quickshell/data/bangs.json` with optional user overrides in `~/.config/quickshell/bangs.json`; snippets are stored in `~/.config/quickshell/snippets.json`.
- Launcher state (frecency, pinned entries, clipboard pins) is stored at `~/.local/state/quickshell-launcher/state.json`.

Do not commit personal tokens, API keys, private paths, or machine-specific secrets.

## Documentation

- [Shell architecture & developer guide](docs/ARCHITECTURE.md)
- [Theming guide](docs/THEMING.md) (companion `dtheme` engine defaults to `~/Projects/dtheme/`, runtime config in `~/.config/theme/`)
- [Launcher guide](docs/LAUNCHER.md)
- [Bangs guide](docs/BANGS.md)
- [Notifications guide](docs/NOTIFICATIONS.md)
- [Performance notes](docs/PERFORMANCE.md)

## Related project

[dsearch](https://github.com/oarabilekoore/dsearch) provides the launcher's indexing, hybrid search and OCR commands. Model setup and supported OCR capabilities are documented in its repository.

## License

No license is currently declared in this repository. Until one is added, assume the source is not licensed for redistribution or reuse beyond the rights granted by GitHub's terms.
