# Quickshell memory & performance tuning

This shell uses Quickshell's `LazyLoader` for expensive windows and popup trees, plus lock/occlusion gating across desktop widgets. A hidden `PanelWindow` is still a live QML object tree; setting `visible: false` hides its surface but does not destroy its objects. Lazy loading avoids constructing these trees until they are needed.

## What is deferred and gated

- **Launcher 5-minute warm cache**: The main launcher is created on its first IPC open and remains warm in memory for **5 minutes** after closing (`launcherUnloadTimer`, deferred while `item.busy` — active `dsearch` RAG streams, store saves, or paste timers — is true) so rapid repeat opens are instant without keeping it resident forever, followed by `gc()`.
- **All 9 bar popups lazy-loaded**: Every bar popup — `BatteryPopup`, Control Center (`SettingsPopup`), `WifiPopup`, `BluetoothPopup`, `VolumePopup`, `CalendarPopup`, `MprisPopup`, `ClockFormatPopup`, and `TrayMenuPopup` — mounts via `LazyLoader { activeAsync: ... }` on demand and unloads after its close animation completes with `gc()`.
- **Modal overlays**: The full All Settings modal (`SettingsCenter`), Keybinds cheatsheet (`KeybindsOverlay`), `CaptureStudio`, `WindowSwitcher`, `SnapOverlay`, and `NotificationCenter` drawer all mount via `LazyLoader` on demand and invoke `gc()` on unload. `SettingsCenter` renders lightweight matched section cards during search instead of instantiating every panel.
- **Desktop widget lock & occlusion gating**: `widgets/Desktop.qml` only instantiates `Loader` delegates for currently enabled widgets on their assigned monitor (no multi-monitor duplication). All widget timers, `Process` pollers, network fetches, and continuous `Canvas`/property animations are gated on `ShellState.screenLocked || widgetPaused`, where `widgetPaused` includes Hyprland per-monitor fullscreen/maximized occlusion (`ShellState.isMonitorOccluded`) as well as widgets buried in stacks.
- **On-demand battery history**: `Battery.qml` no longer spawns `battery_history.py` every 2 minutes in the background while closed; history is fetched on demand when `BatteryPanel` opens (`Battery.refreshHistory()`) and cached.
- **Texture & thumbnail handling**: `WallpaperPickerView` keeps Qt image caching enabled with lockfile-guarded thumbnail precaching for smooth scrolling, while large full-resolution transient surfaces (`LockScreen`, `PreviewPane`, `CaptureStudio`) avoid retaining unused textures after closing.
- **Runtime memory & GPU tuning** (`systemd/user/quickshell.service` & `hypr/conf/autostart.lua`): uses `QT_QUICK_BACKEND=software` and jemalloc tuning (`MALLOC_CONF=narenas:2,dirty_decay_ms:500,muzzy_decay_ms:500,tcache_max:4096`) so freed pages return promptly to the OS. On this laptop the Vulkan backend held ~290 MB of DRM buffers (~200 MB extra shmem) for the always-on bar/desktop layers; the software backend drops Quickshell's cgroup from ~360 MB to ~90 MB. Trade-off: desktop widget animations repaint on the CPU, and the lockscreen falls back to a crisp wallpaper + vignette because the software backend cannot run `MultiEffect` blur.
- **Shared event-driven singletons**: `Display`, `WifiState`, `BluetoothPower`, `Audio`, `Caffeine`, `Keybinds`, `CalendarService`, `Media`, and `ShellHealth` centralize hardware and D-Bus state so bar modules and desktop widgets share one subscription instead of spawning redundant pollers.

## Behaviour and trade-offs

- First opening the launcher or a bar popup incurs a small construction cost. Repeat launcher opens within the 5-minute warm window reuse the live instance immediately.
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
