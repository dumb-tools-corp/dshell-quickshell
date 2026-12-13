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
- **Bar & Modules (`bar/Bar.qml`, `modules/`):** Top/bottom panel with configurable left/center/right module zones, hover auto-hide, dynamic background opacity for readability, right-click clock format cycling, layout switcher (`Dwindle` / `Floating` / `Scrolling`), proactive `ShellHealth` alerts, and lazy-loaded popups.
- **Popups & Panels (`popups/`, `popups/panels/`):** Reusable domain panels (`WifiPanel` + `WifiWiredCard`/`WifiVpnSection`/`WifiHotspotCard`, `BluetoothPanel`, `AudioPanel`, `DisplayPanel`, `BatteryPanel`, `AppearancePanel`, `PowerPanel`, `SystemStatusPanel`, and `GeneralSettingsPanel` (Bar Settings), `LauncherSettingsPanel`) shared across direct bar popups (`WifiPopup`, `BluetoothPopup`, `VolumePopup`, `BatteryPopup`, `AppearancePopup`, `PowerPopup`) and the keyboard-navigable Control Center (`SettingsPopup` with `0`–`9` & `P` quick jumps).
- **Launcher (`launcher/`):** Fast search across apps (launched in independent `systemd-run` `app.slice` scopes so apps survive shell reloads), open windows, commands, files/content (`dsearch`), `cliphist` clipboard entries, emoji, wallpapers, widgets (`WidgetsView` + `WidgetEditorView` with one-click folder install), calculator/base conversions, and configurable `!` bangs.
- **Desktop Layer (`widgets/Desktop.qml`, `widgets/builtin/`, `widgets/ExternalWidgetHost.qml`):** 43 SQLite-backed, capability-gated pure-QML built-in desktop widgets + external user widget packages with per-widget permissions, drag/stack support, lock/occlusion pausing, and a right-click context menu.
- **Overlays (`overlays/`):** `LockScreen` (with `sddm/quickshell-lock` parity), `CaptureStudio`, `WindowSwitcher`, `SnapOverlay`, `KeybindsOverlay`, `OsdOverlay`, `PolkitDialog`, `BluetoothPairingDialog`, and `WidgetPermissionDialog`.
- **Services & Native Helper (`services/`, `tools/dshell-ctl/`):** Reactive state singletons (`Audio`, `Battery`, `BatteryMonitor`, `WifiState`, `BluetoothPower`, `Display`, `HyprSettings`, `ShellHealth`, `RuntimeState`, `NotificationDaemon`, `WidgetRegistry`, etc.) backed by the single zero-GC C++20 binary **`dshell-ctl`** (atomic writes, hotspot, Wi-Fi QR, wallpaper thumbnails & contrast, battery history, doc preview, portal pickers, BlueZ agent, screensaver/pre-sleep audio guard, and SQLite widget registry).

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
- **Concurrent Wi-Fi & Hotspot:** `WifiState` + `WifiPanel` + `dshell-ctl hotspot-ctl` manage Wi-Fi connections, Enterprise EAP, captive portals, QR sharing (`dshell-ctl wifi-qr`), VPN/Tailscale tunnels, and simultaneous AP hotspot sharing via `iw` and `NetworkManager`.
- **Notifications & Desktop:** `NotificationDaemon` owns `org.freedesktop.Notifications` with app grouping, reload persistence, and toast/sound lockscreen gating; `Desktop.qml` persists widget geometry in `settings.json` and per-widget settings/data in SQLite via `dshell-ctl widget`.

## Installation, Verification & Performance Tuning

1. **Install dependencies (Arch Linux):**
   ```fish
   pacman -S quickshell hyprland networkmanager iw cliphist wl-copy wtype powerprofilesctl libnotify sqlite
   ```
2. **Build & install `dshell-ctl` (and optional `dtheme`):**
   ```fish
   make install
   # Run full static QML lint, JSON validation & widget registry checks:
   make check
   # Sync SDDM lockscreen theme (requires sudo):
   sudo make install-sddm
   ```
3. **Recommended service settings (`~/.config/systemd/user/quickshell.service`):**
   ```ini
   [Service]
   KillMode=process
   Environment=QSG_RENDER_LOOP=basic
   Environment=MALLOC_ARENA_MAX=2
   Environment=MALLOC_TRIM_THRESHOLD_=65536
   Environment=QT_ACCESSIBILITY=0
   ```
   `KillMode=process` combined with `systemd-run --user --scope` app launches ensures GUI apps opened from the launcher survive `systemctl --user restart quickshell.service`. Remember to rebuild `quickshell` if your system Qt version advances past the version Quickshell was built against.

## Documentation

- [Architecture](docs/ARCHITECTURE.md)
- [Widget Platform](docs/WIDGETS_PLATFORM.md)
- [Theming](docs/THEMING.md)
- [Launcher](docs/LAUNCHER.md)
- [Bangs](docs/BANGS.md)
- [Notifications](docs/NOTIFICATIONS.md)
- [Performance](docs/PERFORMANCE.md)
