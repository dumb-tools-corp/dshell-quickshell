# dshell — Hyprland & Quickshell Desktop Shell

Personal desktop shell and configuration for **Hyprland** on Arch Linux, built with **Quickshell** (`QtQuick`), a Rust **dsearch** backend, and the companion V-native **dtheme** (`2.0.0-v`) palette engine & OKLab wallpaper classifier.

## Screenshots

Screenshots are under `screenshots/` in the repository root:

- **Desktop Widgets & Context Menu:**
  ![Wallpaper-level desktop widgets and context menu](screenshots/desktop-widgets.png)
- **Control Center:**
  ![Control Center settings](screenshots/settings.png)
- **Launcher:**
  ![Application, file, clipboard, and emoji launcher](screenshots/launcher.png)
- **Lock Screen & Capture Studio:**
  ![Lock screen and capture overlays](screenshots/overlays.png)

## Architecture

- **Root (`shell.qml`, `Config.qml`, `Theme.qml`, `M3Icon.qml`, `IconMap.js`, `BarLayoutConfig.js`, `DesktopLayoutConfig.js`, `qmldir`):** Core entry point, persisted configuration, calibrated Material 3 Expressive / Subtle / Brutalist design tokens, Material Symbols Rounded UI icons, and bar/desktop layout helpers. Every `.qml` module is kept modular (`<= 502` lines).
- **Minimal Top Bar & Modules (`bar/Bar.qml`, `bar/BarModuleHost.qml`, `bar/BarPopupsHost.qml`, `modules/`):** Clean top-only minimal bar with configurable left/center/right module zones, Roman numeral workspaces, original Nerd Font bar glyphs, tray-style Activity state icon with expandable `ActivityMenuPopup`, hover auto-hide, dynamic background opacity for readability, right-click clock format cycling, layout switcher (`Dwindle` / `Floating` / `Scrolling`), proactive `ShellHealth` alerts, and lazy-loaded popups.
- **Control Center & Drill-In Panels (`popups/`, `popups/panels/`):** Reusable domain panels (`WifiPanel`, `BluetoothPanel`, `AudioPanel`, `DisplayPanel`, `BatteryPanel`, `AppearancePanel` + drill-in `AppearancePresetsPage`/`AppearanceStyleWindowPage`, `GeneralSettingsPanel` + drill-in `GeneralBarPage`/`GeneralDesktopLockPage`, `LauncherSettingsPanel`, `PowerPanel`, `SystemStatusPanel`) shared between direct bar popups (`WifiPopup`, `BluetoothPopup`, `VolumePopup`, `BatteryPopup`, `AppearancePopup`, `PowerPopup`, `ActivityMenuPopup`) and the top-right-pinned Control Center (`SettingsPopup` with `0`–`9` & `P` quick jumps and `Esc`/`Backspace` drill-in back navigation).
- **Launcher (`launcher/`):** Fast search across apps (launched in independent `systemd-run` `app.slice` scopes so apps survive shell reloads), open windows, commands, files/content (`dsearch`) with **HTML rendered preview (`Preview | Source`)**, `cliphist` clipboard history with pinning and preview, enlarged emoji picker (copies silently without polluting clipboard history), wallpapers, widgets (`WidgetsView` + `WidgetEditorView` with one-click folder install), calculator/base conversions, and configurable `!` bangs.
- **Desktop Layer (`widgets/Desktop.qml`, `widgets/DesktopWidgetLayer.qml`, `widgets/DesktopFolderLayer.qml`, `widgets/builtin/`, `widgets/ExternalWidgetHost.qml`):** 43 SQLite-backed, capability-gated pure-QML built-in desktop widgets + external user widget packages mounted via incremental `ListModel`s (adding/removing one widget never reloads siblings), with per-widget permissions, drag/stack support, lock/occlusion pausing, and a streamlined right-click context menu.
- **Overlays (`overlays/`):** `LockScreen` (with `sddm/quickshell-lock` parity), `CaptureStudio`, `WindowSwitcher`, `SnapOverlay`, `KeybindsOverlay`, `OsdOverlay` (unrounded `0px` silhouette), `PolkitDialog`, `BluetoothPairingDialog`, and `WidgetPermissionDialog`.
- **Services & Native Helper (`services/`, `tools/dshell-ctl/`):** Reactive state singletons (`Audio`, `Battery`, `BatteryMonitor`, `WifiState`, `BluetoothPower`, `Display`, `HyprSettings`, `ShellHealth`, `RuntimeState`, `NotificationDaemon`, `WidgetRegistry`, etc.) backed by the single zero-GC C++20 binary **`dshell-ctl`** (atomic writes, hotspot, Wi-Fi QR, wallpaper thumbnails & contrast, battery history, PDF/Office/code/HTML doc preview, portal pickers, BlueZ agent, screensaver/pre-sleep audio guard, and SQLite widget registry).

## Design System & Theming

- **Three UI styles** in **Control Center → Appearance → Design Style & Motion**: `Brutalist` (`0px`), `Subtle` (tight crisp corners), and `Expressive` (calibrated Material 3 Expressive shape scale & spring motion).
- **Protected surfaces**: Hyprland window rounding stays brutalist (`0px`) regardless of UI corner style; OSD pills and notification toasts/cards stay crisp unrounded (`0px`) with no left-only accent stripe.
- **Iconography**: Bar icons use original Nerd Font glyphs (`Theme.fontFamily`), while popups, launcher, overlays, and widgets use Material Symbols Rounded (`M3Icon` + `IconMap.js`).
- **V-native `dtheme` (`2.0.0-v`)**: 14 built-in dark/light presets (`vercel-black`, `nord`, `catppuccin`, `tokyo-night`, `gruvbox`, `rose-pine`, `dracula`, `kanagawa`, `everforest`, `one-dark`, `solarized`, `monokai`, `ayu`, `oxocarbon`) with OKLab wallpaper extraction, wallpaper classification, and `--match-wallpaper` auto-pairing.

## Launcher Modes & IPC

| Mode | Shortcut | Sigil in All mode | Notes |
| --- | --- | --- | --- |
| All | `Alt+1` | Default | Apps, open windows, commands, files, math/conversions, and bangs |
| Files | `Alt+2` | `/` | Filenames, `dsearch` indexed content, OCR, visual search, and HTML live preview |
| Clipboard | `Alt+3` | `;` | `cliphist` history with preview and pinning |
| Emoji | `Alt+4` | `'` | Enlarged emoji grid; pastes silently without adding to `cliphist` history |
| Snippets | `Alt+5` | `,` | Text snippets with `{clipboard}` expansion |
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
quickshell ipc call popup toggle settings
quickshell ipc call popup close
```

## Search (`dsearch`), Wi-Fi Hotspot & Notifications

- **`dsearch`:** Expects `dsearch` on `PATH` for file/content indexing, `dsearch ocr` (printed text and `--math` LaTeX), `dsearch query --image`, optional semantic/CLIP embeddings, and calendar integration.
- **Concurrent Wi-Fi & Hotspot:** `WifiState` + `WifiPanel` + `dshell-ctl hotspot-ctl` manage Wi-Fi connections, Enterprise EAP, captive portals, QR sharing (`dshell-ctl wifi-qr`), VPN/Tailscale tunnels, and simultaneous AP hotspot sharing via `iw` and `NetworkManager`.
- **Notifications & Desktop:** `NotificationDaemon` owns `org.freedesktop.Notifications` with app grouping, reload persistence, lockscreen toast/sound gating, and automatic filtering of noisy browser `"Settings"` action buttons; `Desktop.qml` persists widget geometry in `settings.json` and per-widget settings/data in SQLite via `dshell-ctl widget`.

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
