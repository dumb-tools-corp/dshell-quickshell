# dshell — Hyprland & Quickshell Desktop Shell

Personal desktop shell and configuration for **Hyprland** on Arch Linux, built with **Quickshell** (`QtQuick`), a Rust **dsearch** backend, and the companion **dtheme** palette engine.

## Screenshots

Screenshots are under `screenshots/` in the repository root but here is a few:

- **Desktop Widgets & Context Menu:**
  ![Wallpaper-level desktop widgets and context menu](screenshots/desktop-widgets.png)
- **Settings:**
  ![general settings](screenshots/settings.png)
- **Launcher:**
  ![Application, file, clipboard, and emoji launcher](screenshots/launcher.png)

- **Lock Screen & Capture Studio:**
  ![Lock screen and capture overlays](screenshots/overlays.png)

## Architecture

- **Root (`shell.qml`, `Config.qml`, `Theme.qml`, `BarLayoutConfig.js`, `DesktopLayoutConfig.js`, `qmldir`):** Core entry point, persisted configuration, theme tokens, and bar/desktop layout helpers.
- **Bar & Modules (`bar/Bar.qml`, `modules/`):** Top/bottom panel with configurable left/center/right module zones, hover auto-hide, smart contrast, and lazy-loaded popups.
- **Popups & Panels (`popups/`, `popups/panels/`):** Reusable domain panels (`WifiPanel`, `BluetoothPanel`, `AudioPanel`, `DisplayPanel`, `BatteryPanel`, and `*SettingsPanel`) shared across bar popups, `SettingsPopup`, and `SettingsCenter`.
- **Launcher (`launcher/`):** Fast search across apps, open windows, commands, files/content (`dsearch`), `cliphist` clipboard entries, emoji, wallpapers, widgets, calculator/base conversions, and configurable `!` bangs.
- **Desktop Layer (`widgets/Desktop.qml`, `widgets/`):** Per-monitor widgets with drag/stack support, lock/occlusion pausing, and a right-click context menu.
- **Overlays (`overlays/`):** `LockScreen`, `SettingsCenter`, `CaptureStudio`, `WindowSwitcher`, `SnapOverlay`, `KeybindsOverlay`, `PowerMenu`, `OsdOverlay`, `PolkitDialog`, and `BluetoothPairingDialog`.
- **Services & Scripts (`services/`, `scripts/`):** Reactive state singletons (`Audio`, `Battery`, `BatteryMonitor`, `WifiState`, `BluetoothPower`, `Display`, `HyprSettings`, `ShellHealth`, `RuntimeState`, `NotificationDaemon`, etc.) and helper scripts (`hotspot_ctl.sh`, `wifi_qr.py`, `list_wallpapers.py`, `atomic_write.py`, `doc_preview.py`, etc.).

## Launcher Modes & IPC

| Mode | Shortcut | Sigil in All mode | Notes |
| --- | --- | --- | --- |
| All | `Alt+1` | Default | Apps, open windows, commands, files, math/conversions, and bangs |
| Files | `Alt+2` | `/` | Filenames and `dsearch` indexed content, OCR, and visual search |
| Clipboard | `Alt+3` | `;` | `cliphist` history with preview, pinning, and incognito pause |
| Emoji | `Alt+4` | `'` | Emoji search and paste |
| Wallpapers | `Alt+6` | — | Visual wallpaper picker and per-monitor apply |
| Widgets | `Alt+7` | — | Desktop widget picker and stored widget data inspector |
| Hidden apps | Action | — | Manage hidden desktop entries |

Navigation and sigils:
- `Tab` / `Shift+Tab` cycles modes; `Ctrl+N` / `Ctrl+P` moves selection; `Alt+P` toggles pins; `Esc` closes menus/popups.
- Prefixes in All mode: `>` shell command, `=` calculator/unit/base conversion, `!` configured bangs.

Useful IPC commands:

```fish
quickshell ipc call launcher toggle all
quickshell ipc call launcher open files
quickshell ipc call launcher reindex
quickshell ipc call bar toggleAutoHide
quickshell ipc call bar setAutoHide true
quickshell ipc call bar getLayout
quickshell ipc call popup close
```

## Search (`dsearch`), Wi-Fi Hotspot & Notifications

- **`dsearch`:** Expects `dsearch` on `PATH` for file/content indexing, `dsearch ocr` (printed text and `--math` LaTeX), `dsearch query --image`, optional semantic/CLIP embeddings, and calendar integration.
- **Concurrent Wi-Fi & Hotspot:** `WifiState` + `WifiPanel` + `scripts/hotspot_ctl.sh` manage Wi-Fi connections, Enterprise EAP, captive portals, QR sharing (`scripts/wifi_qr.py`), and simultaneous AP hotspot sharing via `iw` and `NetworkManager`.
- **Notifications & Desktop:** `NotificationDaemon` owns `org.freedesktop.Notifications` with toast/sound lockscreen gating; `Desktop.qml` persists widget layout in `settings.json` and widget content in `widget-data.json`.

## Installation & Performance Tuning

1. **Install dependencies (Arch Linux):**
   ```fish
   pacman -S quickshell hyprland networkmanager iw cliphist wl-copy wtype powerprofilesctl libnotify
   ```
2. **Build `dtheme` helper:**
   ```fish
   make install
   # Or specify a custom path:
   make DTHEME_DIR=/path/to/dtheme install
   ```
3. **Recommended service environment (`systemctl --user edit quickshell.service`):**
   ```ini
   [Service]
   Environment=QSG_RENDER_LOOP=basic
   Environment=MALLOC_ARENA_MAX=2
   Environment=MALLOC_TRIM_THRESHOLD_=65536
   Environment=QT_ACCESSIBILITY=0
   ```
   Remember to rebuild `quickshell` if your system Qt version advances past the version Quickshell was built against.

## Documentation

- [Architecture](docs/ARCHITECTURE.md)
- [Theming](docs/THEMING.md)
- [Launcher](docs/LAUNCHER.md)
- [Bangs](docs/BANGS.md)
- [Notifications](docs/NOTIFICATIONS.md)
- [Performance](docs/PERFORMANCE.md)
