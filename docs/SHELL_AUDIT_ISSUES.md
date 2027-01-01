# Desktop Shell Audit & Remediation Tracker

> **Historical audit record** (snapshot of the initial shell remediation pass; see `docs/PERFORMANCE.md` and `docs/ARCHITECTURE.md` for current runtime behavior).

Comprehensive tracker of all issues identified across `~/.config/quickshell/`, `~/.config/hypr/`, `~/.config/theme/`, and `~/.config/systemd/user/`, plus the three user-requested fixes.

Status labels: `[OPEN]` | `[SOLVED]` | `[PARTIAL]`

---

## 0. User-Requested Specific Fixes

- [x] `[SOLVED]` **UR-01** — **General Settings Control Panel button duplication (`popups/SettingsPopup.qml`)**: Removed the duplicate `logout` (`log-out`) button on the left of the reboot button along with its unused confirmation string and action handler.
- [x] `[SOLVED]` **UR-02** — **Wi-Fi QR code close animation jank (`popups/panels/WifiPanel.qml`, `popups/WifiPopup.qml`)**: Kept QR content intact through collapse, switched close easing to `Easing.InOutCubic` (240 ms), removed integer quantization on `qrSlot` height/margin with `Layout.maximumHeight` lock and 64 ms `qrSettleTimer` so `PopupSurface` never double-snaps, and clamped `Flickable.contentY` smoothly during collapse.
- [x] `[SOLVED]` **UR-03** — **Concurrent Hotspot with active Wi-Fi or wired Ethernet (`services/WifiState.qml`, `popups/panels/WifiPanel.qml`, `scripts/hotspot_ctl.sh`)**: Added executable `scripts/hotspot_ctl.sh` (`capabilities`/`start`/`stop`) supporting simultaneous Wi-Fi STA + virtual AP `ap0` locked to the STA channel (`#channels <= 1`) as well as Wired + Wi-Fi hotspot via NetworkManager D-Bus `ipv4.method shared`, with a `"Keep current Wi-Fi connected (virtual AP)"` toggle and concurrent status badge in `WifiPanel.qml`. Verified live capabilities on `wlp0s20f3`.

---

## 1. Hyprland Integration, Idle/Lock Lifecycle & Theme Cleanup

- [x] `[SOLVED]` **H-01** — **`hypridle` vs `dshell-screensaver.service` D-Bus race (`hypr/conf/autostart.lua`, `quickshell/scripts/screensaver_bridge.py`)**: `screensaver_bridge.py` now always initializes `SleepAudioGuard` even when `org.freedesktop.ScreenSaver` is owned by `hypridle`, uses logind `idle` inhibitor FD instead of stopping `hypridle`, monitors logind `Unlock`/`Lock` signals, checks sender ownership on `UnInhibit`, bounds pre-sleep audio guard timeouts (`<= 2.5s`), and uses `$XDG_RUNTIME_DIR/dshell_caffeine_on`. Verified both services stay `active`.
- [x] `[SOLVED]` **H-02** — **Caffeine kills `hypridle`, disabling pre-sleep locking (`hypr/scripts/caffeine.sh`, `hypr/hypridle.conf`)**: Replaced `hypridle` stop/kill with `systemd-inhibit --what=idle` + `$XDG_RUNTIME_DIR/dshell_caffeine_on` / `.pid` and removed dead waybar branch. Verified `hypridle` stays active and respects systemd idle inhibit.
- [x] `[SOLVED]` **H-03** — **Lock/sleep ordering & fallback hardening (`hypr/hypridle.conf`, `hypr/conf/keymaps.lua`, `hypr/hyprlock.conf`)**: Added `inhibit_sleep = 3` in `hypridle.conf`, wrapped lock commands with `timeout 3 quickshell ipc call lockscreen lock || pidof hyprlock || hyprlock`, and aligned `hyprlock.conf` / theme template `rounding = 8`.
- [x] `[SOLVED]` **H-04** — **Missing Hyprland `layer_rule`s for 24 Quickshell layer surfaces (`hypr/conf/windowrules.lua`)**: Added `hl.layer_rule` `quickshell-no-anim` (`no_anim = true`) and `quickshell-blur` (`blur = true`, `ignore_alpha = 0.2`) for all Quickshell surfaces.
- [x] `[SOLVED]` **H-05** — **Incomplete systemd/D-Bus environment exports & `AQ_NO_ATOMIC` (`hypr/conf/autostart.lua`, `environment.d/hyprland.conf`)**: Exported full Wayland/Qt/GTK/VAAPI env vars to systemd/D-Bus, moved `GTK_USE_PORTAL=1` to `autostart.lua`, moved `AQ_NO_ATOMIC=1` to `~/.config/environment.d/hyprland.conf`, and cleaned stale runtime flags on login.
- [x] `[SOLVED]` **H-06** — **Missing DE window rules & direct-scanout opacity fix (`hypr/conf/windowrules.lua`, `hypr/conf/decorations.lua`)**: Added `idle_inhibit = "fullscreen"`, `opacity = "1.0 override 1.0 override"` for fullscreen/video/browsers/PDF viewers + `fullscreen_opacity = 1.0`, floating rules for system/portal dialogs, and removed dead `wallpicker` rule.
- [x] `[SOLVED]` **H-07** — **Keybinds & touchpad gesture fixes (`hypr/conf/keymaps.lua`, `hypr/conf/devices.lua`)**: Fixed inverted resize binds with `{ repeating = true }`, fixed `XF86TouchpadOn`/`Off`, added descriptions to all Lua callbacks, added true fullscreen, multi-monitor focus/move, relative workspace scroll fallback, emergency Quickshell restart (`SUPER+SHIFT+F5`), and 3-finger touchpad swipe gestures.
- [x] `[SOLVED]` **H-08** — **`sysnotifier.sh` conflicts & Lua injection (`hypr/scripts/sysnotifier.sh`)**: Added `lua_quote()` sanitization, moved state files to `$XDG_RUNTIME_DIR`, added `touchpad-on`/`touchpad-off`, updated `airplane-toggle` to use `rfkill`, and delegated `display-toggle` to `quickshell ipc call display cycle`.
- [x] `[SOLVED]` **H-09** — **Floating layout & snap cleanup (`hypr/conf/floating_snap.lua`, `hypr/conf/floating_layout.lua`)**: Removed unused `corner` var, deduplicated startup `restore_state()`, throttled idle snap polling from 33 ms to 200 ms, and added descriptive release hook labels.
- [x] `[SOLVED]` **H-10** — **Remove dead/legacy Hyprland scripts & uninstalled-app theme templates**: Deleted `hypr/colors.lua`, `exit-hyprland.sh`, `power_manage.sh`, `watch_wallpaper.fish`, `wallpicker.c`, `conf/plugins.lua`, renamed `phone_connect.lua` -> `phone_connect.sh`, and removed dead `waybar`/`swaync`/`fuzzel`/`vicinae`/`rofi`/`kitty`/`mako`/`quickshell-colors.qml` templates/targets from `~/.config/theme/`.

---

## 2. Core Architecture, Persistence, Services & Helper Scripts

- [x] `[SOLVED]` **C-01** — **Atomic persistence & split storage (`Config.qml`, `services/RuntimeState.qml`, `DesktopLayoutConfig.js`, `BarLayoutConfig.js`)**: Make writes atomic (temp file + `mv`/`os.replace`) with directory creation, split user widget content (`desktopWidgetData`) into a dedicated `widget-data.json`, stop persisting disabled default widgets and legacy `show*`/`barLeftOrder`/`barRightOrder` keys, move transient `notificationSnoozedUntil` to `RuntimeState`, fix dead `resetState` bug (`DesktopLayoutConfig.js:450-461`), and fix repeatable `"sep"` move bug (`BarLayoutConfig.js:250-296`).
- [x] `[SOLVED]` **C-02** — **Multi-monitor widget state isolation (`Config.qml`, `DesktopLayoutConfig.js`)**: Stop `updateWidgetForScreen` from leaking single-monitor changes back to global `desktopWidgets`, support per-monitor widget stacks, and store `screen` in `addDesktopFolder`.
- [x] `[SOLVED]` **C-03** — **NotificationDaemon & Notify fixes (`services/NotificationDaemon.qml`, `services/Notify.qml`)**: Fix mixed-case `cycleAppSnooze` lookup, narrow `isOsd` so regular app stack-tags don't bypass DND/mute, suppress notification sounds while `ShellState.screenLocked`, respect `resident` and `transient` hints, set `persistenceSupported: true`, replace self-spawning `notify-send` with in-process `upsertLocal()`, and cap/tail `dsearch/events.jsonl` reads.
- [x] `[SOLVED]` **C-04** — **Audio routing, input streams & card profiles (`services/Audio.qml`, `services/BluetoothPower.qml`, `services/ShellState.qml`)**: Consolidate duplicate PipeWire `PwObjectTracker`, add per-app sink routing (`moveStreamToSink`), expose recording/capture app streams (`inputStreams`), and add ALSA/PipeWire card profile listing & switching.
- [x] `[SOLVED]` **C-05** — **Privacy indicators, XKB layout, Caps/Num Lock & window occlusion (`services/ShellState.qml`)**: Add camera (`Video/Source`) and Wayland screen-sharing privacy indicators alongside mic, add XKB keyboard layout tracking & switching, sync Caps/Num Lock natively, and track per-monitor fullscreen/maximized occlusion (`isMonitorOccluded`) + `activeWindowFullscreen`.
- [x] `[SOLVED]` **C-06** — **Battery polling, peripheral batteries & hardware compatibility (`services/Battery.qml`, `scripts/battery_history.py`, `scripts/battery_limit.sh`)**: Stop spawning `battery_history.py` every 2 minutes when closed (fetch on-demand + cache), add peripheral UPower batteries (mouse/keyboard/headset/controller), broaden sysfs battery glob beyond `BAT*`, verify sysfs readback in `battery_limit.sh`, and validate power profiles.
- [x] `[SOLVED]` **C-07** — **Caffeine, HyprSettings, Keybinds, Display, Bluetooth, Calendar & Theme service fixes**:
  - `Caffeine.qml`: Use `$XDG_RUNTIME_DIR/dshell_caffeine_on`, fix async `flag.reload()` race.
  - `HyprSettings.qml`: Validate Lua key paths, replace 21-process `readProc` storm with `hyprctl --batch`, align initial defaults with `decorations.lua`, remove dead `buildKeywordFallback`, atomic write.
  - `Keybinds.qml`: Escape `\n`/`\r`/`\t` in `escapeLua()`, atomic write.
  - `Display.qml`: Add 15s auto-revert confirmation state (`applyWithRevert`, `confirmPendingLayout`, `revertPendingLayout`), add `cycle` IPC for `sysnotifier.sh`, atomic write.
  - `BluetoothPower.qml` + `scripts/bluez_agent.py`: Queue concurrent pairing requests, handle `ImportError`, re-register on `bluetoothd` `NameOwnerChanged`.
  - `CalendarService.qml`: Add XHR timeout.
  - `Theme.qml`: Add `on_secondary` semantic color and handle monitor hotplug in `awwwCacheFinder`.
- [x] `[SOLVED]` **C-08** — **New shared services (`services/Media.qml`, `services/ShellHealth.qml`)**: Centralize MPRIS active-player management into `Media.qml` and add `ShellHealth.qml` startup dependency probe + daemon watchdog.
- [x] `[SOLVED]` **C-09** — **Helper script hardening (`scripts/dsearch_settings.py`, `scroll_capture.py`, `annotate_image.py`, `pick_folder.py`, `doc_preview.py`)**: Add timeouts, `ImportError`/`FileNotFoundError` guards, unique atomic temp files, font fallback (`fc-match`), `0o700` thumb dir + cache eviction cap, and buffered-stdin fix in `scroll_capture.py`.

---

## 3. Wi-Fi & Network Security / Reliability

- [x] `[SOLVED]` **W-01** — **Stop exposing Wi-Fi/Enterprise/Hotspot passwords in `/proc/<pid>/cmdline` (`services/WifiState.qml`)**: Passed all Wi-Fi, Enterprise, and Hotspot credentials strictly via `Process.environment` into NetworkManager system D-Bus (`Settings.AddConnection`), activating by UUID only and clearing `environment` on exit.
- [x] `[SOLVED]` **W-02** — **NetworkManager lifecycle & profile hygiene (`services/WifiState.qml`, `popups/panels/WifiPanel.qml`)**: Added automatic NM profile cleanup on failed `connection up`, 3 s auto-restart timer on `nmMonitor.onExited`, captive-portal connectivity check + `"Sign in to network"` banner, and Enterprise EAP method selector (`PEAP`/`TTLS`/`PWD`) + anonymous identity.
- [x] `[SOLVED]` **W-03** — **`wifi_qr.py` & `WifiPanel`/`WifiPopup` polish (`scripts/wifi_qr.py`, `popups/WifiPopup.qml`, `popups/panels/WifiPanel.qml`)**: Returned explicit JSON errors instead of `T:nopass` on secret failure/Enterprise, emitted `H:true;` for hidden SSIDs, added `timeout=5` on all subprocesses, fixed Escape trap in `WifiPopup`, fixed `Theme.on_warning`/`Theme.on_error` contrast, fixed inverted eye glyph polarity, resolved nested scroll contention, and clamped `WifiPopup` height to screen viewport.

---

## 4. Bar, Modules, Control Center & Popups

- [x] `[SOLVED]` **U-01** — **Control Center (`popups/SettingsPopup.qml`)**: Updated sleep/lock to lock with `timeout 2` + `hyprlock` fallback and `graceful_sleep.sh --force`, fixed Escape trap for `WifiPanel` hidden/hotspot forms, added keyboard nav to `mediaCard`/chevrons/USB buttons, fixed `Theme.on_error` contrast, and clamped popup height to screen height.
- [x] `[SOLVED]` **U-02** — **Bar & PopupBase placement / indicators (`bar/Bar.qml`, `popups/PopupBase.qml`, `modules/*`)**: Fixed `PopupBase` missing-anchor fallback to `Theme.popupGapLeft`, clamped heights/widths of `BatteryPopup`/`VolumePopup`/`BluetoothPopup`/`CalendarPopup`/`Workspaces` preview, fixed stale `Bar.qml` comment & multi-popup close tracking, added camera/screen-share privacy + clickable XKB layout pills in `ActivityPillModule.qml`, and added smooth fade + keyboard nav to `LayoutModule` menu.
- [x] `[SOLVED]` **U-03** — **Notification Center & Toast UI (`popups/NotificationToasts.qml`, `popups/NotificationCenter.qml`, `popups/NotificationCard.qml`)**: Gated toasts on `!ShellState.screenLocked`, added grouped-mode keyboard auto-scroll in `NotificationCenter`, included bar window in `HyprlandFocusGrab` + bell-click race guard, clamped center viewport size, unified `NotificationCard` to `Theme.surface` + `Theme.popupBorderColor`, and added media image thumbnail rendering alongside app icons.
- [x] `[SOLVED]` **U-04** — **System Tray (`modules/SystemTrayModule.qml`, `popups/TrayMenuPopup.qml`)**: Added full keyboard nav (`Up`/`Down`/`Left`/`Right`/`Return`/`Backspace`), popped submenu stack on Escape before closing, clamped popup dimensions, and rendered `tooltipDescription` in tray tooltips.
- [x] `[SOLVED]` **U-05** — **Audio, Display, Battery & Bluetooth Panels (`popups/panels/AudioPanel.qml`, `DisplayPanel.qml`, `BatteryPanel.qml`, `BluetoothPanel.qml`, `popups/QsSlider.qml`)**: Added `maxValue` support + 100% marker in `QsSlider`, Over-Amplification toggle, per-app sink routing, input/recording streams, and card profile switcher in `AudioPanel`; wired 15s revert confirmation banner, overlap prevention, and theme-reactive dot-grid in `DisplayPanel`; triggered on-demand `Battery.refreshHistory(false)` and added peripheral batteries in `BatteryPanel`; fixed `Theme.on_error` contrast in `BluetoothPanel`; routed `GeneralSettingsPanel` through `HyprSettings.setConfig`.

---

## 5. Overlays & SettingsCenter

- [x] `[SOLVED]` **O-01** — **LockScreen security, PAM & multi-monitor polish (`overlays/LockScreen.qml`)**: Surfaced non-error PAM prompts (`fprintd`/2FA/`pam_faillock`), mapped per-monitor wallpapers from `awww query`, added clickable XKB layout badge & Num Lock indicator, preserved leading `Space` on curtain wake, wired `lockScreenGraceSeconds` & `lockScreenAllowPowerActions`, added power popover keyboard nav, guarded MPRIS controls, fixed avatar `radius: width / 2`, and fixed light-mode/contrast tokens.
- [x] `[SOLVED]` **O-02** — **PolkitDialog & BluetoothPairingDialog (`overlays/PolkitDialog.qml`, `overlays/BluetoothPairingDialog.qml`)**: Gated `PolkitDialog` on `!ShellState.screenLocked`, added multi-identity selector, Caps Lock refresh on keypress, safe `busy` resets, smooth enter animations, and keyboard focus rings on both dialogs.
- [x] `[SOLVED]` **O-03** — **WindowSwitcher, SnapOverlay & KeybindsOverlay (`overlays/WindowSwitcher.qml`, `overlays/SnapOverlay.qml`, `overlays/KeybindsOverlay.qml`)**: Mitigated fast `Alt+Tab` release race + added `Up`/`Down`/`Home`/`End` + fixed contrast in `WindowSwitcher`; eliminated invisible exclusive-keyboard focus trap (`aw > 120 && ah > 120`), triggered first dwell animation on `Component.onCompleted`, clamped `topSnapBar` width, and rendered app icons in `SnapOverlay`; added top-level Escape shortcut, chip/grid keyboard nav, responsive 1–2 columns, and fade animation in `KeybindsOverlay`.
- [x] `[SOLVED]` **O-04** — **OsdOverlay, CaptureStudio & PowerMenu (`overlays/OsdOverlay.qml`, `overlays/CaptureStudio.qml`, `overlays/Capture*.qml`, `overlays/PowerMenu.qml`)**: Added bottom-bar offset, smooth enter/exit animation, and reactive `ShellState.activeWindowFullscreen` in `OsdOverlay`; added bottom-bar offsets, `gio trash` (with confirm fallback) instead of 1-click `rm -f`, viewport clamping, Redo & tool hotkeys, and `Theme.on_secondary` contrast across Capture Studio; added `Tab`/`Space` nav, label elision, and contrast fixes in `PowerMenu`.
- [x] `[SOLVED]` **O-05** — **SettingsCenter & Settings Panels (`overlays/SettingsCenter.qml`, `popups/panels/*SettingsPanel.qml`, `LauncherSearchPanel.qml`)**: Replaced simultaneous 9+ panel search instantiation with lightweight clickable Search Result Cards + empty state, added sidebar keyboard nav, removed duplicated `LAUNCHER ACTIONS` block from Overview, added System Tray / Lock Screen / Desktop Layout Presets cards to `BarDesktopSettingsPanel`, and fixed `Theme.on_warning`/`Theme.on_error` contrast.

---

## 6. Launcher & Wallpaper Picker

- [x] `[SOLVED]` **L-01** — **Launcher lifecycle & latency (`shell.qml`, `launcher/Launcher.qml`)**: Raised `launcherUnloadTimer` from 6 s (originally 5 minutes, later tuned to 45 s warm cache; see `docs/PERFORMANCE.md`), removed nonexistent `item.runningJobs` check, tracked `dsearch.ragStreaming`/`storeSaveProc`/`pasteTimer`/`emojiSnippet.saving` in `busy`, stopped blocking open on `hyprctl -j activewindow`, removed dead `settings` mode remnants, and applied `Theme.popupRadius`.
- [x] `[SOLVED]` **L-02** — **Launcher discoverability, ranking & features (`launcher/Launcher.qml`, `launcher/LauncherHelpers.js`, `launcher/BangCalcProvider.qml`)**: Added compact mode tab/hint strip with `snippets` in `modeOrder` (`Alt+1..7`), restored `Ctrl+P` prev-item nav (moved pin to `Alt+P`/`Ctrl+Shift+P`), added async open-window switching in `All` mode, expanded frecency & score-aware ranking, and added hex/bin/oct conversion + natural percent + copy status toasts.
- [x] `[SOLVED]` **L-03** — **Clipboard, Emoji, Snippets & Widget Picker UX (`launcher/ClipboardProvider.qml`, `EmojiSnippetProvider.qml`, `WidgetsView.qml`, `WidgetDataView.qml`)**: Added clipboard pinning & incognito pause toggle (`cliphist.service`), refocused prior window + terminal-aware `Ctrl+Shift+V` paste, made Paste primary on URLs, deduplicated recent emojis, added `{clipboard}` expansion & inline snippet create/delete, added keyboard nav to `WidgetsView`/`WidgetDataView`, and added two-step confirmation on right-click `"Clear Stored Data"`.
- [x] `[SOLVED]` **L-04** — **Surface errors & optimize Wallpaper Picker (`launcher/DsearchProvider.qml`, `launcher/WallpaperPickerView.qml`, `scripts/list_wallpapers.py`)**: Added inline `dsearch` offline/error banner with Start Daemon/Retry actions and subprocess error toasts, removed `cache: false` in `WallpaperPickerView.qml`, added `flock` precache lockfile + LRU cache eviction + non-blocking `list` + `swww` fallback in `list_wallpapers.py`.

---

## 7. Desktop Widgets

- [x] `[SOLVED]` **D-01** — **Multi-monitor widget duplication, z-order & interaction fixes (`widgets/Desktop.qml`, `widgets/WidgetFrame.qml`, `widgets/DesktopContextMenu.qml`)**: Stopped secondary monitors from inheriting global `desktopWidgets`, filtered stacks & folders per screen, passed `screenName` on folder pin, pinned `customizePill` at `z: 100000` with `topZ` renormalization, stopped emitting `geometryCommitted` on plain clicks (`!moved`), prevented background `openwindow` focus steal, and routed context menu settings to `SettingsCenter`.
- [x] `[SOLVED]` **D-02** — **Lock & window-occlusion pausing across all widgets (`widgets/Desktop.qml`, `widgets/*Widget.qml`)**: Passed `widgetPaused` (`ShellState.screenLocked || !desktopWidgetsEnabled || ShellState.isMonitorOccluded(screenName)`) into all widgets and gated all 57/57 repeating timers, pollers, network fetches, and Canvas animations (verified 0 ungated repeating timers & 0 `qmllint --bare` errors across 90 QML files).
- [x] `[SOLVED]` **D-03** — **Individual widget bugs (`PassGenWidget`, `GitWidget`, `GithubWidget`, `SunWidget`, `PacmanWidget`, `TmuxWidget`, `QuickLaunchWidget`, `FolderWidget`)**: Excluded `PassGenWidget` copies from `cliphist`, fixed setup hints in `GitWidget`/`GithubWidget`, fixed `SunWidget` astronomy math (longitude + timezone + equation of time), and added `WidgetUtils.js` for terminal-safe launch args, `xdg-open`/`$BROWSER`, and cross-distro package detection.

---

## 8. Typography, Accessibility & Documentation Sync

- [x] `[SOLVED]` **M-01** — **Typography (`Config.fontScale`) & Accessibility (`Accessible.*`)**: Added `Theme.sf()` + `widgetApi.sf()`, migrated all 390 remaining hardcoded `font.pixelSize` literals across `modules/`, `launcher/`, `overlays/`, `popups/`, and `widgets/` (0 remaining), and added `Accessible.role` / `Accessible.name` across shared popup controls and bar modules (`BarIconModule`, `ClockModule`, `MprisModule`, `NotificationBellModule`, `Workspaces`, `FooterButton`, `PanelHeader`, capture overlays, and Wi-Fi cards).
- [x] `[SOLVED]` **M-02** — **Documentation & Makefile sync (`README.md`, `Makefile`, `docs/*`)**: Fixed stale pre-loaded popup claim and completed IPC/directory map in `docs/ARCHITECTURE.md`, fixed broken `data/data/bangs.json` path in `docs/BANGS.md`, replaced hardcoded absolute symlink `docs/THEMING.md` with self-contained doc, synced `README.md`/`docs/LAUNCHER.md`/`docs/PERFORMANCE.md`/`docs/NOTIFICATIONS.md`, and added safe `DTHEME_DIR` validation in `Makefile`.


### Remediation verification notes

- C-01 through C-07 and C-09 were verified against the current implementation; their listed persistence, monitor isolation, notification, audio/privacy, battery, service, and helper-script protections are present. The remaining repeatable separator lookup ambiguity in C-01 is now guarded by requiring an exact zone/index.
- C-08 now includes a low-frequency user-service watchdog. It only acts when a `dsearch.service` or `dsearch-daemon.service` unit is installed; otherwise it does nothing.
- M-01 is now complete across all shell modules, popups, overlays, launcher, and builtin widgets (`0` standalone hardcoded `font.pixelSize` literals remaining).

