# Quickshell Architecture & Developer Guide

This guide explains how `~/.config/quickshell` is organized, how state flows from system services into the UI, how shared panels eliminate duplication between the top bar and Control Center, and how to extend the shell cleanly.

**Contents:** [High-Level Architecture](#1-high-level-architecture) · [Directory Map](#2-directory-map) · [Lifecycle & Memory](#3-lifecycle--memory-strategy) · [IPC Reference](#4-complete-ipc-reference) · [Extending the Shell](#5-extending-the-shell-recipes)

---

## 1. High-Level Architecture

The shell follows a **unidirectional, component-composed architecture** familiar from modern web apps:

```text
System Services (UPower, PipeWire, NetworkManager, BlueZ, Hyprland, awww, dsearch)
                                   │
                                   ▼
           Core & Domain Singletons (qmldir: root + services/*.qml)
  Config · Theme · Battery · Audio · WifiState · BluetoothPower · Caffeine · Brightness
  NightLight · Display · HyprSettings · Keybinds · CalendarService · Media · Drives
  ShellHealth · PrivacyMonitor · Accessibility · CursorTheme · SettingsCache · AppMenu
  MonitorTopology · RuntimeState · FocusModes · Notify · ShellState · WidgetRegistry
                                   │
          ┌────────────────────────┼────────────────────────┐
          ▼                        ▼                        ▼
   Bar Modules              Shared Domain Panels       Overlays & Surfaces
  (modules/*.qml)          (popups/panels/*.qml)     LockScreen · Launcher
  BarIconModule base        BatteryPanel · WifiPanel  NotificationDaemon
  Battery/Network/BT/       BluetoothPanel · AudioPanel  Desktop · CaptureStudio
  Volume/Caffeine/Clock     DisplayPanel · Appearance*   WindowSwitcher · SnapOverlay
  Workspaces/Layout/Tray    PowerPanel · SystemStatus*   PolkitDialog · BluetoothPairingDialog
                            GeneralSettingsPanel         OsdOverlay · WidgetPermissionDialog
                            LauncherSettingsPanel
                                   │
                        ┌──────────┴──────────┐
                        ▼                     ▼
                Direct Bar Popups       Control Center
             (popups/*Popup.qml)     (popups/SettingsPopup.qml)
```

### Core Design Rules

1. **Single source of truth for hardware & system state**: No UI component spawns its own `powerprofilesctl`, `nmcli`, `PwObjectTracker`, or `$XDG_RUNTIME_DIR/dshell_caffeine_on` watcher. All state lives in singletons registered in `qmldir` (`Config`, `Theme`, and `services/*.qml`).
2. **One Panel, Two Hosts (Drill-In Hubs)**: Every system submenu (`Battery`, `Wi-Fi`, `Bluetooth`, `Audio`, `Appearance`, `Bar & Shell`, `Launcher`) is authored **once** in `popups/panels/`. Direct bar popups (`BatteryPopup`, `WifiPopup`, `BluetoothPopup`, `VolumePopup`, `AppearancePopup`, `PowerPopup`, `ActivityMenuPopup`) are thin window wrappers (`PopupBase` + `PopupSurface`), and `SettingsPopup` (Control Center, pinned to the top-right `cornerHotspot` so bar layout edits never shift it) embeds the exact same panel components inline with `showBack: true` and drill-in sub-pages via `NavRow`.
3. **Shared UI primitives**: Shell controls use the shared `ui/Base*.qml` primitives (`BaseIconButton`, `BaseDivider`, `BaseSwitch`, `BaseSectionLabel`, `BaseListItem`, `BaseCard`, etc.); feature-specific popup and panel pieces compose these with shared layout components such as `PopupSurface`, `PanelHeader`, `NavRow`, and `SectionCard`.
4. **Theme-token only**: Components bind exclusively to `Theme.*` (sharp geometry, opaque OSD and notification surfaces) — never hardcode palette hex colors. **Top bar modules (`modules/*.qml`) ALWAYS use JetBrainsMono Nerd Font Propo (`Theme.barIcon(...)` / `Theme.barIconFont`) — never Lucide**; popups, Settings, launcher, notifications, overlays, lock screen, and SDDM use **Lucide v1.96.0** (`Theme.icon(...)` / `BaseIcon`).
5. **Atomic split persistence**: Core shell settings (`settings.json`) are written atomically via temp-file + `rename` (`dctl atomic-write`), desktop widget packages/permissions/KV live in SQLite (`~/.local/share/quickshell/widgets.db` via `dctl widget`), and transient runtime state lives in `RuntimeState`.

---

## 2. Directory Map

```text
~/.config/quickshell/
├── shell.qml                   # ShellRoot: spawns per-screen Bars & Desktops, global daemons, and overlays
├── ShellIpcHandlers.qml        # Core shell IPC targets (bar, popup, powermenu, launcher, wallpaper, widgets, nightlight, capture)
├── qmldir                      # Registers all core and services/ singletons
├── Config.qml                  # Core persisted settings (settings.json) & separated widget-data.json persistence
├── BarLayoutConfig.js          # Bar zone module catalog, defaults & reorder helpers
├── DesktopLayoutConfig.js      # Per-monitor desktop widget layout maps, presets & geometry helpers
├── Theme.qml                   # Live theme palette (palette.json + state/mode) and Base UI design tokens
├── ui/                         # Shared Base UI controls, surfaces, navigation, and icon primitives
├── IconMap.js                  # Lucide icon map and separate top-bar Nerd Font mapping
├── Makefile                    # Builds/installs native dctl, runs `make check`, syncs SDDM theme, delegates optional dtheme
├── settings.json               # Persisted user preferences, bar layout & widget geometry (git-ignored, atomic)
├── palette.json                # Generated live theme palette (written by dtheme, git-ignored)
│
├── services/                   # Domain state singletons & background daemons
│   ├── Battery.qml             # UPower laptop & peripheral batteries, on-demand 24h history, 80% charge limit, drift detection, powerprofilesctl
│   ├── BatteryMonitor.qml      # Low/critical battery alerts, auto-sleep, 100% top-up auto-restore
│   ├── Audio.qml               # PipeWire default sink/source, devices, output/input streams, per-app sink routing & card profiles
│   ├── WifiState.qml           # NetworkManager Wi-Fi device, sorted networks, Enterprise EAP, captive-portal check, concurrent Wi-Fi + Hotspot, VPN/Tailscale
│   ├── BluetoothPower.qml      # BlueZ adapter, sorted devices, rfkill-safe power toggle, discovery & pairing queue (`dctl bluez-agent`)
│   ├── Caffeine.qml            # $XDG_RUNTIME_DIR/dshell_caffeine_on FileView watcher + caffeine.sh (systemd-inhibit) toggle
│   ├── Brightness.qml          # Backlight brightnessctl state
│   ├── NightLight.qml          # hyprsunset colour temperature control
│   ├── Display.qml             # Hyprland monitor topology, layout presets, 15s auto-revert confirmation, VRR verification, display.cycle IPC, DDC brightness
│   ├── HyprSettings.qml        # Live Hyprland config engine (hyprctl --batch), safe overrides & session undo stack
│   ├── Keybinds.qml            # Categorized Hyprland-Lua keymap parser, conflict detection & custom binds
│   ├── CalendarService.qml     # Proactive upcoming event reminders & Clock tooltip preview
│   ├── Media.qml               # Centralized MPRIS active-player discovery, selection, playback state & local cover-art caching
│   ├── Drives.qml              # Shared removable-media service (direct `lsblk -J`, consumer-gated polling)
│   ├── PrivacyMonitor.qml      # Consumer-gated mic/camera/screen hardware access monitor (PipeWire + /dev/video*)
│   ├── SettingsCache.qml       # Persistent async-safe JSON cache for heavy Settings panes (`AtomicFileWriter`)
│   ├── LuaEscape.js            # Shared Lua string escaping used by DisplayHelper, KeybindsParser, HyprSettingsHelper & Accessibility
│   ├── ShellHealth.qml         # Startup dependency probe, zero-fork `/proc/self/status` memory tracker, update counts, user systemd monitor & SDDM drift check
│   ├── WidgetRegistry.qml      # SQLite-backed registry for 7 built-in + external widget packages, permissions & KV state
│   ├── RuntimeState.qml        # Persisted runtime state (timers, FocusModes, notifications, snooze state, SWR widget caches)
│   ├── FocusModes.qml          # Focus mode orchestration, optional Focus widget preset & day/night scheduler
│   ├── NotificationDaemon.qml  # org.freedesktop.Notifications server (persistenceSupported, resident/transient hints), flat history, snooze
│   ├── Notify.qml              # In-process status/notification helper (routes to OsdOverlay or NotificationDaemon.upsertLocal())
│   └── ShellState.qml          # Shared reactive bus (OSD visibility, Caps/Num Lock, XKB layout, screenLocked, privacy indicators, monitor occlusion)
│
├── bar/                        # Minimal top-only panel shell
│   ├── Bar.qml                 # Wayland top panel, auto-hide, per-monitor wallpaper contrast
│   ├── BarModuleHost.qml       # Left/center/right dynamic bar module zone loader
│   └── BarPopupsHost.qml       # Lazy-loaded popup slots (Control Center & PowerMenu pinned to top-right cornerHotspot)
│
├── modules/                    # Bar modules (ALWAYS JetBrainsMono Nerd Font via Theme.barIcon / Theme.barIconFont — never Lucide)
│   ├── BarIconModule.qml       # Shared pill base for status icons
│   ├── BatteryModule.qml       # Thin Battery icon pill -> BatteryPopup
│   ├── NetworkModule.qml       # Thin Wi-Fi icon pill -> WifiPopup
│   ├── BluetoothModule.qml     # Thin Bluetooth icon pill -> BluetoothPopup (right-click toggles)
│   ├── VolumeModule.qml        # Thin Volume icon pill -> VolumePopup (scroll, right-click mute, middle-click sink cycle)
│   ├── CaffeineModule.qml      # Thin Caffeine icon pill (click toggles)
│   ├── Workspaces.qml          # Hyprland Roman numeral workspace strip, live previews & scratchpad badge
│   ├── LayoutModule.qml        # Hyprland layout switcher pill & picker popover
│   ├── MprisModule.qml         # Media playback bar module (backed by Media.qml)
│   ├── ActivityPillModule.qml  # Single tray-style Activity state icon -> ActivityMenuPopup (+ ActivityStateHelper.js)
│   ├── ClockModule.qml         # Clock pill -> CalendarPopup (right-click cycles format)
│   ├── NotificationBellModule.qml
│   ├── SystemTrayModule.qml    # Collapsible StatusNotifier tray with per-app hiding
│   ├── AppearanceModule.qml    # Optional Appearance pill -> AppearancePopup / theme toggle
│   └── SettingsModule.qml      # Optional Control Center pill -> SettingsPopup (right-click: Bar & Shell)
│
├── popups/                     # Bar popups, Control Center, notifications UI & shared popup primitives
│   ├── PopupBase.qml           # Layer-shell popup window, top-bar anchor positioning, animations, Escape & focus grab
│   ├── PopupSurface.qml        # Animated outer surface card (slide/scale/opacity)
│   ├── PanelHeader.qml         # Back button + icon + title/subtitle + trailing slot
│   ├── NavRow.qml              # Shared drill-in navigation row with badge & chevron (Appearance, Bar & Shell, Launcher)
│   ├── EmptyState.qml          # Centered icon + title + subtitle for disabled/empty states
│   ├── SectionCard.qml         # Rounded card container for grouped settings
│   ├── FooterButton.qml        # Full-width action button
│   ├── QuickTile.qml           # 2-column Control Center quick-setting tile
│   ├── QsSlider.qml            # Slider with clickable mute/toggle glyph & over-amplification maxValue support
│   ├── SettingRow.qml          # Unified setting row (toggle, editable numeric stepper, segmented choice pills)
│   ├── SettingsPopup.qml       # Unified Control Center (+ SettingsMainHeader, SettingsQuickGrid, SettingsSubViews)
│   ├── BatteryPopup.qml        # Thin wrapper around panels/BatteryPanel
│   ├── WifiPopup.qml           # Thin wrapper around panels/WifiPanel
│   ├── BluetoothPopup.qml      # Thin wrapper around panels/BluetoothPanel
│   ├── VolumePopup.qml         # Thin wrapper around panels/AudioPanel
│   ├── AppearancePopup.qml     # Thin wrapper around panels/AppearancePanel (supports Esc/Backspace sub-page back)
│   ├── PowerPopup.qml          # Standalone bar power menu wrapping panels/PowerPanel (Super+Esc)
│   ├── CalendarPopup.qml       # Calendar + dsearch agenda popup
│   ├── TrayMenuPopup.qml       # Keyboard-navigable D-Bus menu for system tray items
│   ├── ActivityMenuPopup.qml   # Tray-style expandable action menu for active capture/privacy/focus/timer/health states
│   ├── NotificationCard.qml    # Shared notification toast/history card (unrounded 0px, no left-only accent stripe)
│   ├── NotificationToasts.qml  # Floating toast layer (gated on !ShellState.screenLocked)
│   ├── NotificationCenter.qml  # Slide-over flat notification history drawer with keyboard navigation
│   └── panels/                 # Single-source reusable domain panels & drill-in sub-pages
│       ├── BatteryPanel.qml    # 24h chart (on-demand), hardware & peripheral stats, calibration drift indicator, 80% saver, top-up once, power profiles
│       ├── WifiPanel.qml       # Connected card, inline QR share (with local decoy QR while recording/screen-sharing), concurrent Hotspot, Enterprise EAP, hidden networks & list (+ WifiWiredCard, WifiVpnSection, WifiHotspotCard)
│       ├── BluetoothPanel.qml  # Device list, battery %, connect/disconnect, scan
│       ├── AudioPanel.qml      # Output/input sliders, over-amplification, sink routing, recording streams & card profiles
│       ├── DisplayPanel.qml    # Multi-monitor drag canvas, presets, 15s revert banner, VRR verification, scale/mode/rotation, UI font scale & DDC brightness
│       ├── AppearancePanel.qml # Light/Dark/Auto hub + drill-in sub-pages: AppearancePresetsPage (14 presets + Match wallpaper) & AppearanceStyleWindowPage (Design Style, Window & Compositor, Wallpaper & Schedule)
│       ├── PowerPanel.qml      # Session power actions (Lock, Sleep, Log Out, Restart, Shut Down) with inline confirmation & single-key shortcuts
│       ├── SystemStatusPanel.qml # User system monitor (live CPU/sparkline, RAM, Disk /, per-core bars, top processes) & ShellHealth issue alerts
│       ├── GeneralSettingsPanel.qml # Bar & Shell hub + drill-in sub-pages: GeneralBarPage (Bar Height/Behaviour), GeneralDockPage (Dock visibility, auto-hide), GeneralDesktopLockPage (Bar Elements, Desktop, Overlays, Lock Screen)
│       ├── LauncherSettingsPanel.qml # Launcher & dsearch settings hub + sub-pages (+ DsearchConfig.js, ListEditor, TextRow)
│       └── BarLayoutEditor.qml # Interactive 3-zone bar module layout editor
│
├── overlays/                   # Fullscreen & modal overlays
│   ├── LockScreen.qml          # Two-stage ext-session-lock-v1 + PAM lockscreen with custom avatar picker, media controls, XKB layout & Caps/Num Lock
│   ├── OsdOverlay.qml          # Native click-through OSD pill (volume, mic, brightness, power, Night Light, Caps/Num Lock, layout)
│   ├── CaptureStudio.qml       # Screenshot (region/window/fullscreen/scroll, Tab mode switch), MP4 recording & Color Picker (+ Capture* helper windows)
│   ├── WindowSwitcher.qml      # Super+Tab live-thumbnail switcher with type-to-filter, close & Roman WS badges
│   ├── SnapOverlay.qml         # Windows 11-style floating window snap preview, top snap bar & Snap Assist
│   ├── KeybindsOverlay.qml     # Searchable Hyprland keybind cheatsheet
│   ├── PolkitDialog.qml        # Native Polkit + in-shell password authentication prompt (multi-identity, lock-gated)
│   ├── BluetoothPairingDialog.qml # Native BlueZ PIN/passkey/confirmation pairing dialog
│   └── WidgetPermissionDialog.qml # Capability approval & audit review modal for external widget packages
│
├── launcher/                   # Launcher.qml + BangCalcProvider, ClipboardProvider, DsearchProvider, EmojiSnippetProvider, WallpaperPickerView, WidgetsView, WidgetEditorView, WidgetDataView, PreviewPane, ResultDelegate
├── widgets/                    # Desktop.qml (per-monitor, lock/occlusion gated), DesktopWidgetLayer.qml & DesktopFolderLayer.qml (incremental ListModels), ExternalWidgetHost.qml, WidgetFrame.qml, DesktopContextMenu.qml, DesktopMarquee.qml, FolderWidget.qml, WidgetCatalog.js, builtin/<id>/ (15 pure-QML packages)
├── sddm/quickshell-lock/       # SDDM login theme synced with overlays/LockScreen.qml (`sudo make install-sddm`)
├── assets/                     # Bundled local SVG assets (`search-engines/*.svg`, `qr-rickroll.svg`)
├── scripts/                    # Python helpers (`_common.py`, `cache-asset.py`, `clipboard-ttl.py`, `cursor-theme.py`, `storage-info.py`, `apps-info.py`, `printers-info.py`, etc.)
├── data/                       # Static bundled data (bangs.json, emoji.json, lucide-codepoints.json)
├── docs/                       # Guides (ARCHITECTURE.md, WIDGETS_PLATFORM.md, THEMING.md, LAUNCHER.md, BANGS.md, NOTIFICATIONS.md, PERFORMANCE.md)
└── (companion) ~/Projects/dctl # Unified V-native helper binary (`make install` via DCTL_DIR): atomic-write, hotspot, wifi-qr, wallpaper thumbnails/contrast, battery-history, doc-preview (PDF/Office/code/HTML), portal pickers, bluez-agent, screensaver-bridge, and SQLite widget registry
```

---

## 3. Lifecycle & Memory Strategy

- **All 15 bar popups are lazy-loaded**: Every bar popup in `bar/BarPopupsHost.qml` — `MediaPopup`, `WifiPopup`, `VolumePopup`, `BluetoothPopup`, `BatteryPopup`, `AppearancePopup`, `PowerPopup`, `TrayMenuPopup`, `ActivityMenuPopup`, `CalendarPopup`, `DrivesPopup`, `UpdatesPopup`, `PrivacyPopup`, `AppMenuPopup`, and Control Center (`SettingsPopup`) — mounts on demand via `PopupSlot` (`LazyLoader { activeAsync: barWindow.activePopup === name || barWindow.isPopupClosing(name) }`) and unloads after its close animation completes. `SettingsPopup` and `PowerPopup` anchor directly to the top-right `cornerHotspot` so editing bar modules never shifts the popup horizontally. The bar hover tooltip is likewise lazy-loaded.
- **Warm-cached launcher**: `Launcher` mounts on its first IPC open via `LazyLoader` and stays warm for **45 seconds** after closing (`launcherUnloadTimer`, deferred while `item.busy` — active `dsearch` streams, store saves, or paste timers — is true) before unloading with `gc()`.
- **Lazy-loaded modal overlays & lightweight receivers**: `LockScreen`, `KeybindsOverlay`, `CaptureStudio`, `WindowSwitcher`, `WindowOverview`, and `SettingsApp` mount via `LazyLoader` on demand and unload after a 45-second idle timer with `gc()`. `OsdOverlay`, `SnapOverlay`, `PolkitDialog`, `BluetoothPairingDialog`, and `MinimizeOverlay` keep a lightweight `Scope` controller alive for IPC/D-Bus/Hyprland events while mounting their `PanelWindow` UI inside an inner `LazyLoader` only when visible; `NotificationCenter` likewise mounts its drawer inside an inner `LazyLoader`.
- **Local asset & preview caching**: Static UI icons (`assets/search-engines/*.svg`, `assets/qr-rickroll.svg`) ship locally in the repo. Remote MPRIS album art and clipboard link previews/favicons/OG images are cached to `~/.cache/quickshell/{media-art,link-previews}/` by `scripts/cache-asset.py` and served via local `file://` URLs.
- **Incremental & occlusion-gated desktop widgets**: `widgets/DesktopWidgetLayer.qml` and `widgets/DesktopFolderLayer.qml` back their repeaters with incremental `ListModel`s (`append`/`remove` by ID), so removing or adding one desktop widget never reloads sibling widgets. All widget timers, `Process` pollers, network fetches, and continuous animations pause whenever `ShellState.screenLocked` is true or the monitor is occluded by a fullscreen/maximized window (`ShellState.isMonitorOccluded`).
- **Scanner & discovery hygiene**: `WifiPanel` enables `WifiState.setScanning(true)` only while `active` is `true`, `BluetoothPanel` stops adapter discovery on close/destruction, and `BatteryPanel` fetches 24h history on open (`Battery.refreshHistory()`) via `dctl battery-history` instead of polling in the background.

---

## 4. Complete IPC Reference

Invoke any handler via `quickshell ipc call <target> <method> [args...]`:

| Target | Methods | Source |
| --- | --- | --- |
| `bar` | `toggle`, `toggleAutoHide`, `setAutoHide(bool)`, `toggleTransparent`, `addModule(id, zone)`, `removeModule(id)`, `insertAt(zone, id, idx)`, `reorderInZone(zone, fromIdx, toIdx)`, `removeAt(zone, idx)`, `moveModule(id, dir)`, `jumpModule(id, zone)`, `resetLayout`, `getLayout` | `ShellIpcHandlers.qml` |
| `popup` | `toggle(name)`, `close` (`battery`, `wifi`, `bluetooth`, `volume`, `appearance`, `power`, `settings`, `calendar`, `activity`) | `ShellIpcHandlers.qml` |
| `launcher` | `toggle(mode)`, `open(mode)`, `close`, `dmenu(prompt, in, out)`, `reindex`, `reloadConfig` | `ShellIpcHandlers.qml` |
| `wallpaper` | `toggle`, `open`, `close`, `random` | `ShellIpcHandlers.qml` |
| `widgets` | `picker`, `openPicker`, `toggle`, `toggleButton`, `toggleSnap`, `preset(name)`, `savePreset(name)`, `reset`, `reloadRegistry`, `scan`, `review(id)` | `ShellIpcHandlers.qml` |
| `nightlight` | `toggle`, `set(bool)`, `temp(k)` | `ShellIpcHandlers.qml` |
| `theme` | `reload`, `toggle`, `setMode(dark\|light)`, `setPreset(name)`, `setStrength(key, val)`, `apply(path)`, `applyOn(path, output)`, `reapply` | `Theme.qml` |
| `display` | `cycle` | `services/Display.qml` |
| `battery` | `status`, `testLow`, `testCritical`, `cancel` | `services/BatteryMonitor.qml` |
| `lockscreen` | `lock`, `isLocked`, `testPam`, `lastProbe` | `overlays/LockScreen.qml` |
| `notifications` | `toggleDnd`, `setDnd(bool)`, `isDnd`, `clear`, `clearHistory`, `toggleCenter`, `openCenter`, `closeCenter`, `unread` | `services/NotificationDaemon.qml` |
| `capture` | `toggle(mode)`, `open(mode)`, `region`, `window`, `fullscreen`, `scroll`, `record`, `color`, `colorpicker`, `stop`, `finishScroll`, `cancel`, `pin(path)`, `edit(path)`, `clipboardEdit` | `ShellIpcHandlers.qml` |
| `osd` | `volumeUp`, `volumeDown`, `volumeToggle`, `micToggle`, `brightnessUp`, `brightnessDown`, `display(icon, label, pct)`, `caps(bool)`, `num(bool)`, `checkCaps`, `checkNum`, `layout(name)` | `overlays/OsdOverlay.qml` |
| `powermenu` | `toggle`, `open`, `close` (routes to bar `PowerPopup`) | `ShellIpcHandlers.qml` |
| `switcher` | `toggle`, `open`, `close`, `next`, `prev` | `overlays/WindowSwitcher.qml` |
| `snap` | `update(payload)`, `assist(payload)`, `hide` | `overlays/SnapOverlay.qml` |
| `mode` | `set(name)`, `toggle(name)`, `off`, `status` | `services/FocusModes.qml` |
| `keybinds` | `toggle`, `open`, `close` | `overlays/KeybindsOverlay.qml` |

---

## 5. Extending the Shell (Recipes)

### Adding a New Bar Status Module + Popup + Control Center Submenu

1. **Create a singleton** (if managing new hardware/daemon state) in `services/MyFeature.qml` (`pragma Singleton`) and register it in `qmldir`.
2. **Create the shared UI panel** in `popups/panels/MyFeaturePanel.qml`:
   - Root element: `ColumnLayout` with `property bool showBack: false`, `property bool active: false`, `signal backClicked()`.
   - Start with `PanelHeader { showBack: root.showBack; ... }` + `BaseDivider {}`.
3. **Create the thin bar popup** in `popups/MyFeaturePopup.qml`:
   - Compose `PopupBase` → `PopupSurface` → `MyFeaturePanel { active: root.open }`.
   - Mount it inside `bar/BarPopupsHost.qml` using a `PopupSlot` (`LazyLoader`) entry.
4. **Embed the same panel in `popups/SettingsSubViews.qml` & `popups/SettingsPopup.qml`**:
   - Add a `QuickTile` calling `root.openView("myfeature")` and instantiate `MyFeaturePanel { visible: root.activeView === "myfeature"; showBack: true; active: root.open && root.activeView === "myfeature"; onBackClicked: root.openView("main") }`.
5. **Add the bar icon pill** in `modules/MyFeatureModule.qml`:
   - Subclass `BarIconModule` (~10 lines) and register it in `BarLayoutConfig.js` and `bar/BarModuleHost.qml`.

### Linting & Verifying Changes

```sh
# Full build, static QML lint, JSON validation, worker checks, SQLite widget audit & SDDM drift check
make check

# Live IPC smoke tests
quickshell ipc call popup toggle battery
quickshell ipc call popup toggle settings
quickshell ipc call popup close
```
