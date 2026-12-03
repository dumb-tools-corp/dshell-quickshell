# Quickshell Architecture & Developer Guide

This document explains how `~/.config/quickshell` is structured, how state flows from system services into the UI, how shared panels eliminate duplication between the top bar and Control Center, and how to extend the shell cleanly.

---

## 1. High-Level Architecture

The shell follows a **unidirectional, component-composed architecture** familiar from modern web apps:

```text
System Services (UPower, PipeWire, NetworkManager, BlueZ, Hyprland, awww, dsearch)
                                   │
                                   ▼
           Core & Domain Singletons (qmldir: root + services/*.qml)
  Config · Theme · Battery · Audio · WifiState · BluetoothPower · Caffeine · Brightness
  NightLight · Display · HyprSettings · Keybinds · CalendarService · Media · ShellHealth
                   RuntimeState · FocusModes · Notify · ShellState
                                   │
          ┌────────────────────────┼────────────────────────┐
          ▼                        ▼                        ▼
   Bar Modules              Shared Domain Panels       Overlays & Surfaces
  (modules/*.qml)          (popups/panels/*.qml)     LockScreen · Launcher
  BarIconModule base        BatteryPanel · WifiPanel  NotificationDaemon
  Battery/Network/BT/       BluetoothPanel · AudioPanel  Desktop · CaptureStudio
  Volume/Caffeine/Clock     DisplayPanel · Settings*  WindowSwitcher · SnapOverlay
  Workspaces/Layout/Tray                              PolkitDialog · BluetoothPairingDialog
                                                      OsdOverlay · PowerMenu · SettingsCenter
                                   │
                        ┌──────────┴──────────┐
                        ▼                     ▼
                Direct Bar Popups       Control Center
             (popups/*Popup.qml)     (popups/SettingsPopup.qml)
```

### Core Design Rules

1. **Single source of truth for hardware & system state**: No UI component spawns its own `powerprofilesctl`, `nmcli`, `PwObjectTracker`, or `$XDG_RUNTIME_DIR/dshell_caffeine_on` watcher. All state lives in singletons registered in `qmldir` (`Config`, `Theme`, and `services/*.qml`).
2. **One Panel, Two Hosts**: Every system submenu (`Battery`, `Wi-Fi`, `Bluetooth`, `Audio`) is authored **once** in `popups/panels/`. Direct bar popups (`BatteryPopup`, `WifiPopup`, `BluetoothPopup`, `VolumePopup`) are thin ~25-line window wrappers (`PopupBase` + `PopupSurface`), and `SettingsPopup` embeds the exact same panel components inline with `showBack: true`.
3. **Shared UI primitives**: Popups and panels compose `PopupSurface`, `PanelHeader`, `SectionLabel`, `EmptyState`, `Divider`, `ToggleSwitch`, `IconButton`, `QuickTile`, `QsSlider`, `FooterButton`, and `Setting*` rows instead of repeating layout/animation styles.
4. **Theme-token only**: Components bind exclusively to `Theme.*` and `Config.cornerRadius` — never hardcode palette hex colors.
5. **Atomic split persistence**: Core shell settings (`settings.json`) and desktop widget user content (`widget-data.json`) are stored separately and written atomically via temp-file + `os.replace` (`scripts/atomic_write.py`), while transient runtime state lives in `RuntimeState`.

---

## 2. Directory Map

```text
~/.config/quickshell/
├── shell.qml                   # ShellRoot: spawns per-screen Bars & Desktops, global daemons, overlays, IPC
├── qmldir                      # Registers all core and services/ singletons
├── Config.qml                  # Core persisted settings (settings.json) & separated widget-data.json persistence
├── BarLayoutConfig.js          # Bar zone module catalog, defaults & reorder helpers
├── DesktopLayoutConfig.js      # Per-monitor desktop widget layout maps, presets & geometry helpers
├── Theme.qml                   # Core live theme palette (palette.json + ~/.config/theme/state/mode)
├── Makefile                    # Delegates dtheme build/install to DTHEME_DIR (default: ~/Projects/dtheme)
├── settings.json               # Persisted user preferences, bar layout & widget geometry (git-ignored, atomic)
├── widget-data.json            # Separated desktop widget user content (desktopWidgetData, git-ignored, atomic)
├── palette.json                # Generated live theme palette (written by dtheme, git-ignored)
│
├── services/                   # Domain state singletons & background daemons
│   ├── Battery.qml             # UPower laptop & peripheral batteries, on-demand 24h history, 80% charge limit, powerprofilesctl
│   ├── BatteryMonitor.qml      # Low/critical battery alerts, auto-sleep, 100% top-up auto-restore
│   ├── Audio.qml               # PipeWire default sink/source, devices, output/input streams, per-app sink routing & card profiles
│   ├── WifiState.qml           # NetworkManager Wi-Fi device, sorted networks, Enterprise EAP, captive-portal check, concurrent Wi-Fi + Hotspot
│   ├── BluetoothPower.qml      # BlueZ adapter, sorted devices, rfkill-safe power toggle, discovery & pairing queue (bluez_agent.py)
│   ├── Caffeine.qml            # $XDG_RUNTIME_DIR/dshell_caffeine_on FileView watcher + caffeine.sh (systemd-inhibit) toggle
│   ├── Brightness.qml          # Backlight brightnessctl state
│   ├── NightLight.qml          # hyprsunset colour temperature control
│   ├── Display.qml             # Hyprland monitor topology, layout presets, 15s auto-revert confirmation, display.cycle IPC, DDC brightness
│   ├── HyprSettings.qml        # Live Hyprland config engine (hyprctl --batch), safe overrides & session undo stack
│   ├── Keybinds.qml            # Categorized Hyprland-Lua keymap parser, conflict detection & custom binds
│   ├── CalendarService.qml     # Proactive upcoming event reminders & Clock tooltip preview
│   ├── Media.qml               # Centralized MPRIS active-player discovery, selection & playback state
│   ├── ShellHealth.qml         # Startup dependency probe & background daemon watchdog
│   ├── RuntimeState.qml        # Persisted runtime state (timers, FocusModes, notifications, snooze state, SWR widget caches)
│   ├── FocusModes.qml          # Focus mode orchestration, optional Focus widget preset & day/night scheduler
│   ├── NotificationDaemon.qml  # org.freedesktop.Notifications server (persistenceSupported, resident/transient hints), grouping & history
│   ├── Notify.qml              # In-process status/notification helper (routes to OsdOverlay or NotificationDaemon.upsertLocal())
│   └── ShellState.qml          # Shared reactive bus (OSD visibility, Caps/Num Lock, XKB layout, screenLocked, privacy indicators, monitor occlusion)
│
├── bar/                        # Top/bottom panel shell
│   └── Bar.qml                 # Wayland panel, auto-hide, per-monitor wallpaper contrast, lazy-loaded popup host
│
├── modules/                    # Bar modules
│   ├── BarIconModule.qml       # Shared pill base for status icons
│   ├── BatteryModule.qml       # Thin Battery icon pill -> BatteryPopup
│   ├── NetworkModule.qml       # Thin Wi-Fi icon pill -> WifiPopup
│   ├── BluetoothModule.qml     # Thin Bluetooth icon pill -> BluetoothPopup (right-click toggles)
│   ├── VolumeModule.qml        # Thin Volume icon pill -> VolumePopup (scroll, right-click mute, middle-click sink cycle)
│   ├── CaffeineModule.qml      # Thin Caffeine icon pill (click toggles)
│   ├── Workspaces.qml          # Hyprland workspace strip, live previews & scratchpad badge
│   ├── LayoutModule.qml        # Hyprland layout switcher pill & picker popover
│   ├── MprisModule.qml         # Media playback bar module (backed by Media.qml)
│   ├── ActivityPillModule.qml  # Active capture/focus/privacy/XKB activity indicator
│   ├── ClockModule.qml         # Clock pill -> CalendarPopup / ClockFormatPopup
│   ├── NotificationBellModule.qml
│   ├── SystemTrayModule.qml    # Collapsible StatusNotifier tray with per-app hiding
│   └── DsearchModule.qml       # Launcher / search trigger
│
├── popups/                     # Bar popups, Control Center, notifications UI & shared UI primitives
│   ├── PopupBase.qml           # Layer-shell popup window, positioning, animations, Escape & focus grab
│   ├── PopupSurface.qml        # Animated outer surface card (slide/scale/opacity)
│   ├── PanelHeader.qml         # Back button + icon + title/subtitle + trailing slot
│   ├── SectionLabel.qml        # Uppercase tracked section heading + right metadata
│   ├── EmptyState.qml          # Centered icon + title + subtitle for disabled/empty states
│   ├── Divider.qml             # 1px horizontal rule (Theme.outline_variant)
│   ├── ToggleSwitch.qml        # Animated toggle control
│   ├── IconButton.qml          # Square bordered glyph button
│   ├── FooterButton.qml        # Full-width action button
│   ├── QuickTile.qml           # 2-column Control Center quick-setting tile
│   ├── QsSlider.qml            # Slider with clickable mute/toggle glyph & over-amplification maxValue support
│   ├── Setting*.qml            # Shared settings row primitives (SettingCard, SettingChoiceRow, SettingStepperRow, SettingTextRow, SettingToggleRow)
│   ├── SettingsPopup.qml       # Unified Control Center composing popups/panels/*
│   ├── BatteryPopup.qml        # Thin wrapper around panels/BatteryPanel
│   ├── WifiPopup.qml           # Thin wrapper around panels/WifiPanel
│   ├── BluetoothPopup.qml      # Thin wrapper around panels/BluetoothPanel
│   ├── VolumePopup.qml         # Thin wrapper around panels/AudioPanel
│   ├── MprisPopup.qml          # Media player popup (seek bar, shuffle/loop toggles, multi-player tabs)
│   ├── CalendarPopup.qml       # Calendar + dsearch agenda popup
│   ├── ClockFormatPopup.qml    # Quick clock format switcher
│   ├── TrayMenuPopup.qml       # Keyboard-navigable D-Bus menu for system tray items
│   ├── NotificationCard.qml    # Shared notification toast/history card
│   ├── NotificationToasts.qml  # Floating toast layer (gated on !ShellState.screenLocked)
│   ├── NotificationCenter.qml  # Slide-over notification history drawer with grouping & keyboard navigation
│   └── panels/                 # Single-source reusable domain panels (also lazy-loaded by SettingsCenter)
│       ├── BatteryPanel.qml    # 24h chart (on-demand), hardware & peripheral stats, 80% saver, top-up once, power profiles
│       ├── WifiPanel.qml       # Connected card, inline QR share, concurrent Hotspot, Enterprise EAP, hidden networks & list
│       ├── BluetoothPanel.qml  # Device list, battery %, connect/disconnect, scan
│       ├── AudioPanel.qml      # Output/input sliders, over-amplification, sink routing, recording streams & card profiles
│       ├── DisplayPanel.qml    # Multi-monitor drag canvas, presets, 15s revert banner, scale/mode/rotation & DDC brightness
│       ├── GeneralSettingsPanel.qml     # Bar behaviour, position, module toggles & hidden tray restore
│       ├── AppearanceSettingsPanel.qml  # Theme mode, wallpaper presets, slideshow, corners & Night Light
│       ├── BarDesktopSettingsPanel.qml  # Bar top/bottom position, BarLayoutEditor, desktop widgets, tray & OSD
│       ├── BarLayoutEditor.qml          # Interactive 3-zone bar module layout editor
│       ├── HyprlandSettingsPanel.qml    # Live Hyprland gaps, borders, blur, layout & animation tuning
│       ├── WindowRulesPanel.qml         # Visual per-app Hyprland window rules editor (dshell-windowrules.lua)
│       ├── InputSettingsPanel.qml       # Keyboard repeat, touchpad gestures & pointer sensitivity
│       ├── LauncherSearchPanel.qml      # dsearch semantic/index settings with native folder pickers
│       └── KeybindsPanel.qml            # Interactive Hyprland keybind editor & conflict inspector
│
├── overlays/                   # Fullscreen & modal overlays
│   ├── LockScreen.qml          # Two-stage ext-session-lock-v1 + PAM lockscreen with media controls, XKB layout & Caps/Num Lock
│   ├── OsdOverlay.qml          # Native click-through OSD pill (volume, mic, brightness, power, Night Light, Caps/Num Lock)
│   ├── PowerMenu.qml           # Centered keyboard-driven session power menu (Lock, Sleep, Logout, Reboot, Shutdown)
│   ├── CaptureStudio.qml       # Screenshot (region/window/fullscreen/scroll), MP4 recording & Color Picker (+ Capture* helper windows)
│   ├── WindowSwitcher.qml      # Super+Tab live-thumbnail switcher with type-to-filter, close & Roman WS badges
│   ├── SnapOverlay.qml         # Windows 11-style floating window snap preview, top snap bar & Snap Assist
│   ├── KeybindsOverlay.qml     # Searchable Hyprland keybind cheatsheet
│   ├── SettingsCenter.qml      # Modular lazy-loaded All Settings modal (Hyprland + Shell + 1-click dshell sync)
│   ├── PolkitDialog.qml        # Native Polkit authentication prompt (multi-identity, lock-gated)
│   └── BluetoothPairingDialog.qml # Native BlueZ PIN/passkey/confirmation pairing dialog
│
├── launcher/                   # Launcher.qml + BangCalcProvider, ClipboardProvider, DsearchProvider, EmojiSnippetProvider, WallpaperPickerView, WidgetsView, WidgetDataView, PreviewPane, ResultDelegate
├── widgets/                    # Desktop.qml (per-monitor, lock/occlusion gated) + WidgetFrame, DesktopContextMenu, FolderWidget, WidgetCatalog.js, StocksWidget...
├── scripts/                    # Shell helpers:
│   ├── atomic_write.py         # Atomic temp-file + os.replace persistence helper for JSON/Lua configs
│   ├── hotspot_ctl.sh          # Concurrent Wi-Fi + virtual AP hotspot controller (iw + NetworkManager shared mode)
│   ├── bluez_agent.py          # D-Bus BlueZ pairing agent backing BluetoothPairingDialog
│   ├── screensaver_bridge.py   # org.freedesktop.ScreenSaver bridge & pre-sleep audio guard
│   ├── graceful_sleep.sh       # Clean pre-suspend hook
│   ├── wifi_qr.py              # Wi-Fi QR code SVG/PNG generator
│   ├── wallpaper_contrast.py   # Per-monitor bar/folder luminance sampler
│   ├── battery_history.py      # UPower 24h charge/discharge history builder
│   ├── battery_limit.sh        # Sysfs charge threshold helper with readback verification
│   ├── list_wallpapers.py      # Wallpaper scanner & thumbnail precacher
│   ├── doc_preview.py          # PDF/Office/code preview renderer
│   ├── dsearch_settings.py     # dsearch TOML settings bridge
│   ├── annotate_image.py       # CaptureStudio annotation exporter
│   ├── scroll_capture.py       # Scrolling screenshot stitcher
│   ├── pick_folder.py          # Native folder picker bridge
│   ├── clipboard_folders.py    # Desktop folder clipboard helper
│   └── fetch_stocks.py         # StocksWidget quote fetcher
├── data/                       # Static bundled data (bangs.json, emoji.json)
└── docs/                       # Guides (ARCHITECTURE.md, THEMING.md, LAUNCHER.md, BANGS.md, NOTIFICATIONS.md, PERFORMANCE.md)
```

---

## 3. Lifecycle & Memory Strategy

- **All bar popups are lazy-loaded**: Every one of the 9 bar popups in `Bar.qml` — `WifiPopup`, `VolumePopup`, `BluetoothPopup`, `BatteryPopup`, `TrayMenuPopup`, `CalendarPopup`, `ClockFormatPopup`, `MprisPopup`, and Control Center (`SettingsPopup`) — mounts on demand via `LazyLoader { activeAsync: barWindow.activePopup === "..." || barWindow._closingPopup === "..." }` and unloads after its close animation completes (`popupUnloadTimer`), followed by `gc()`. The bar hover tooltip is likewise lazy-loaded.
- **Warm-cached launcher**: `Launcher` mounts on its first IPC open via `LazyLoader` and stays warm for **5 minutes** after closing (`launcherUnloadTimer`, deferred while `item.busy` — active `dsearch` RAG streams, store saves, or paste timers — is true) before unloading with `gc()`.
- **Lazy-loaded modal overlays**: `SettingsCenter`, `KeybindsOverlay`, `CaptureStudio`, `WindowSwitcher`, `SnapOverlay`, and `NotificationCenter` mount via `LazyLoader` on demand and call `gc()` on unload.
- **Occlusion & lock-gated desktop widgets**: `widgets/Desktop.qml` renders each widget only on its assigned monitor and pauses all widget timers, `Process` pollers, network fetches, and continuous animations whenever `ShellState.screenLocked` is true or the monitor is occluded by a fullscreen/maximized window (`ShellState.isMonitorOccluded`).
- **Scanner & discovery hygiene**: `WifiPanel` enables `WifiState.setScanning(true)` only while `active` is `true`, `BluetoothPanel` stops adapter discovery on close/destruction, and `BatteryPanel` fetches 24h history on open (`Battery.refreshHistory()`) instead of polling `battery_history.py` in the background.

---

## 4. Complete IPC Reference

Invoke any handler via `quickshell ipc call <target> <method> [args...]`:

| Target | Methods | Source |
| --- | --- | --- |
| `bar` | `toggle`, `toggleAutoHide`, `setAutoHide(bool)`, `toggleTransparent`, `addModule(id, zone)`, `removeModule(id)`, `insertAt(zone, id, idx)`, `reorderInZone(zone, fromIdx, toIdx)`, `removeAt(zone, idx)`, `moveModule(id, dir)`, `jumpModule(id, zone)`, `resetLayout`, `getLayout` | `shell.qml` |
| `popup` | `toggle(name)`, `close` (`battery`, `wifi`, `bluetooth`, `volume`, `settings`, `calendar`, `clockformat`, `mpris`) | `shell.qml` |
| `launcher` | `toggle(mode)`, `open(mode)`, `close`, `dmenu(prompt, in, out)`, `reindex`, `reloadConfig` | `shell.qml` |
| `wallpaper` | `toggle`, `open`, `close`, `random` | `shell.qml` |
| `widgets` | `picker`, `openPicker`, `toggle`, `toggleButton`, `toggleSnap`, `preset(name)`, `savePreset(name)`, `reset` | `shell.qml` |
| `nightlight` | `toggle`, `set(bool)`, `temp(k)` | `shell.qml` |
| `theme` | `reload`, `toggle`, `setMode(dark\|light)`, `setPreset(name)`, `setStrength(key, val)`, `apply(path)`, `applyOn(path, output)`, `reapply` | `Theme.qml` |
| `display` | `cycle` | `services/Display.qml` |
| `battery` | `status`, `testLow`, `testCritical`, `cancel` | `services/BatteryMonitor.qml` |
| `lockscreen` | `lock`, `isLocked`, `testPam`, `lastProbe` | `overlays/LockScreen.qml` |
| `notifications` | `toggleDnd`, `setDnd(bool)`, `isDnd`, `clear`, `clearHistory`, `toggleCenter`, `openCenter`, `closeCenter`, `unread` | `services/NotificationDaemon.qml` |
| `capture` | `toggle(mode)`, `open(mode)`, `region`, `window`, `fullscreen`, `scroll`, `record`, `color`, `colorpicker`, `stop`, `finishScroll`, `cancel`, `pin(path)`, `edit(path)`, `clipboardEdit` | `overlays/CaptureStudio.qml` |
| `osd` | `volumeUp`, `volumeDown`, `volumeToggle`, `micToggle`, `brightnessUp`, `brightnessDown`, `display(icon, label, pct)`, `caps(bool)`, `num(bool)`, `checkCaps`, `checkNum`, `layout(name)` | `overlays/OsdOverlay.qml` |
| `powermenu` | `toggle`, `open`, `close` | `overlays/PowerMenu.qml` |
| `switcher` | `toggle`, `open`, `close`, `next`, `prev` | `overlays/WindowSwitcher.qml` |
| `snap` | `update(payload)`, `assist(payload)`, `hide` | `overlays/SnapOverlay.qml` |
| `mode` | `set(name)`, `toggle(name)`, `off`, `status` | `services/FocusModes.qml` |
| `keybinds` | `toggle`, `open`, `close` | `overlays/KeybindsOverlay.qml` |
| `settings` | `toggle`, `open`, `openSection(name)`, `close` | `overlays/SettingsCenter.qml` |

---

## 5. Extending the Shell (Recipes)

### Adding a New Bar Status Module + Popup + Control Center Submenu

1. **Create a singleton** (if managing new hardware/daemon state) in `services/MyFeature.qml` (`pragma Singleton`) and register it in `qmldir`.
2. **Create the shared UI panel** in `popups/panels/MyFeaturePanel.qml`:
   - Root element: `ColumnLayout` with `property bool showBack: false`, `property bool active: false`, `signal backClicked()`.
   - Start with `PanelHeader { showBack: root.showBack; ... }` + `Divider {}`.
3. **Create the thin bar popup** in `popups/MyFeaturePopup.qml`:
   - Compose `PopupBase` → `PopupSurface` → `MyFeaturePanel { active: root.open }`.
   - Mount it inside `bar/Bar.qml` with `LazyLoader { activeAsync: barWindow.activePopup === "myfeature" || barWindow._closingPopup === "myfeature" }`.
4. **Embed the same panel in `popups/SettingsPopup.qml`**:
   - Add a `QuickTile` calling `root.openView("myfeature")` and instantiate `MyFeaturePanel { visible: root.activeView === "myfeature"; showBack: true; active: root.open && root.activeView === "myfeature"; onBackClicked: root.openView("main") }`.
5. **Add the bar icon pill** in `modules/MyFeatureModule.qml`:
   - Subclass `BarIconModule` (~10 lines) and register it in `BarLayoutConfig.js` and `bar/Bar.qml`.

### Linting & Verifying Changes

```sh
# Static QML check
/usr/lib/qt6/bin/qmllint ~/.config/quickshell/popups/panels/*.qml ~/.config/quickshell/popups/*Popup.qml

# Live IPC smoke tests
quickshell ipc call popup toggle battery
quickshell ipc call popup toggle settings
quickshell ipc call popup close
```
