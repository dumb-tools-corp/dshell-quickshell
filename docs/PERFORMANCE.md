# Quickshell Memory & Performance Tuning

This guide explains how dshell keeps idle memory low (~90 MB on the software backend) using Quickshell's `LazyLoader`, warm caches, lock/occlusion gating, and allocator tuning.

**Contents:** [Deferred & Gated Components](#what-is-deferred-and-gated) · [Trade-offs](#behaviour-and-trade-offs) · [Measuring Memory](#measure-the-result)

> **Why lazy loading matters:** A hidden `PanelWindow` (`visible: false`) still keeps its full QML object tree alive in memory. Mounting popups and overlays with `LazyLoader` avoids constructing those trees until they are actually opened.

---

## What is deferred and gated

- **Launcher 45-second warm cache**: The main launcher is created on its first IPC open and remains warm in memory for **45 seconds** after closing (`launcherUnloadTimer`, deferred while `item.busy` — active `dsearch` streams, store saves, or paste timers — is true) so rapid repeat opens are instant without keeping it resident forever, followed by `gc()`.
- **All 15 bar popups lazy-loaded**: Every bar popup — `MediaPopup`, `WifiPopup`, `VolumePopup`, `BluetoothPopup`, `BatteryPopup`, `TrayMenuPopup`, `ActivityMenuPopup`, `CalendarPopup`, Control Center (`SettingsPopup`), `AppearancePopup`, `PowerPopup`, `DrivesPopup`, `UpdatesPopup`, `PrivacyPopup`, and `AppMenuPopup` — mounts via `PopupSlot` (`LazyLoader { activeAsync: ... }`) in `bar/BarPopupsHost.qml` on demand and unloads once its close animation completes.
- **Modal overlays & lightweight receivers**:
  - `LockScreen`, `KeybindsOverlay`, `CaptureStudio`, `WindowSwitcher`, `WindowOverview`, and `SettingsApp` mount via `LazyLoader` on demand and unload after a 45-second idle timer with `gc()` (where `Config.keepSurfacesWarm` applies to Launcher, Settings, Switcher, and Overview). `DictationOverlay`, `OnScreenKeyboard`, `AccentPickerOverlay`, and `WidgetPermissionDialog` also mount only when active.
  - `OsdOverlay`, `SnapOverlay`, `PolkitDialog`, `BluetoothPairingDialog`, and `MinimizeOverlay` keep a lightweight `Scope` controller alive to host `IpcHandler`s, the D-Bus `PolkitAgent`, or `Hyprland.onRawEvent` listeners, while their actual `PanelWindow` UIs mount inside an inner `LazyLoader` only when visible. `NotificationCenter` likewise mounts its drawer inside a `LazyLoader` when opened. `BatteryMonitor` and `ShellClipboardGuard` are windowless background `Scope` controllers; `CornerHotspotsOverlay` instantiates 0 windows when all corners are `"none"`.
- **Incremental & lock/occlusion-gated desktop widgets**: `widgets/DesktopWidgetLayer.qml` and `widgets/DesktopFolderLayer.qml` synchronize active desktop widgets and folders via incremental `ListModel`s (`append`/`remove` by ID), so adding or removing a single widget never destroys or reloads sibling widgets. Each widget only mounts on its assigned monitor, and desktop timers, `Process` pollers, network fetches, and continuous `Canvas`/property animations pause whenever `ShellState.screenLocked || widgetPaused` (including Hyprland fullscreen/maximized monitor occlusion via `ShellState.isMonitorOccluded` and widgets buried in stacks). Background service timers in `NotificationDaemon` and `CalendarService` also gate idle work on lock state and non-empty queues/accounts while preserving scheduled digest and reminder delivery.
- **On-demand battery history & privacy polling**: `Battery.qml` fetches battery history on demand via `dctl battery-history` when `BatteryPanel` opens (`Battery.refreshHistory()`) and caches it; `PrivacyMonitor.qml` only runs its 3-second `privacy-monitor.py` poll while a privacy UI consumer is mounted/open; `ShellClipboardGuard.qml` uses a `cliphist/db` file watch and one-shot expiry timer instead of 60-second polling.
- **Texture, thumbnail & local asset caching**: `WallpaperPickerView` keeps Qt image caching enabled with lockfile-guarded thumbnail precaching for smooth scrolling, while large full-resolution transient surfaces (`LockScreen`, `PreviewPane`, `CaptureStudio`) avoid retaining unused textures after closing. Static UI assets (`assets/search-engines/*.svg`, `assets/qr-rickroll.svg`) are bundled locally, and remote MPRIS cover art and clipboard link previews/favicons are persisted in `~/.cache/quickshell/{media-art,link-previews}/` via `scripts/cache-asset.py` (LRU-evicted) so repeat views load from `file://` with zero network traffic.
- **Runtime memory & GPU tuning** (`systemd/user/quickshell.service` & `hypr/conf/autostart.lua`): uses `QT_QUICK_BACKEND=software` and jemalloc tuning (`MALLOC_CONF=narenas:2,dirty_decay_ms:500,muzzy_decay_ms:500,tcache_max:4096`) so freed pages return promptly to the OS. On this laptop the Vulkan backend held ~290 MB of DRM buffers (~200 MB extra shmem) for the always-on bar/desktop layers; the software backend drops Quickshell's cgroup from ~360 MB to ~90 MB. Trade-off: desktop widget animations repaint on the CPU, and the lockscreen falls back to a crisp wallpaper + vignette because the software backend cannot run `MultiEffect` blur.
- **Shared event-driven singletons**: `Display`, `WifiState`, `BluetoothPower`, `Audio`, `Caffeine`, `Keybinds`, `CalendarService`, `Media`, `Drives`, and `ShellHealth` centralize hardware and D-Bus state so bar modules and desktop widgets share one subscription instead of spawning redundant pollers.

## Behaviour and trade-offs

- First opening the launcher or a bar popup incurs a small construction cost. Repeat launcher opens within the 45-second warm window reuse the live instance immediately.
- Launcher state is read from disk on creation; its initial file-index refresh runs when first opened (or via `quickshell ipc call launcher reindex`) instead of at shell startup, avoiding unnecessary `dsearch` work before the launcher is used.
- `HyprSettings.qml` batches state reads via `hyprctl --batch` rather than spawning per-option subprocesses.
- Bar modules remain resident because they provide always-visible status indicators. Their service bindings are event-driven rather than per-module polling loops.
- The software backend keeps desktop widgets but redraws their animations on the CPU. When widgets are hidden, Quickshell's software surface is effectively idle; with widgets visible, expect a few percent of one core during active updates.
- Lockscreen blur is only available on the Vulkan backend; the software path shows the wallpaper and vignette without blur.

## Measure the result

Record Quickshell's RSS after the desktop settles, then compare after opening and closing the launcher, popups, and settings. The `dshell-ram-diag` one-shot service also writes a full 30-second post-login timeline to `~/.local/state/dshell/ram-diag/latest/report.txt`.

```sh
pid=$(pgrep -n quickshell)
ps -p "$pid" -o pid,comm,rss,%cpu
```

For a more detailed view:

```sh
watch -n 2 'ps -C quickshell -o pid,rss,%cpu,etime --sort=-rss'
```

RSS is resident memory in KiB. Compare measurements under the same monitor layout and with the same tray applications running. The changes reduce the number of live QML objects and idle wakeups, though actual RSS depends on which windows, popups, and widgets are active.
