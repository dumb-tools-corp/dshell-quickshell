# Notifications & Native OSD

Quickshell owns the session's `org.freedesktop.Notifications` service via `services/NotificationDaemon.qml` and displays transient hardware feedback through a dedicated click-through OSD pill (`overlays/OsdOverlay.qml`).

**Contents:** [Notifications vs. Native OSD](#separation-of-real-notifications-vs-transient-osd) · [Hardware & Keybind Integrations](#hardware--keybind-integrations) · [IPC Reference](#ipc-reference) · [Testing](#testing)

> **Important:** `NotificationDaemon` is started automatically by `shell.qml`. Do not run SwayNC, mako, dunst, or another notification daemon alongside it—D-Bus notification ownership is exclusive.

---

## Separation of Real Notifications vs. Transient OSD

- **Native OSD Pill (`overlays/OsdOverlay.qml`)**:
  Handles transient hardware & system state feedback (Volume, Mic Mute,
  Brightness, Power Profile, Night Light, Caffeine, Airplane Mode, Touchpad,
  Display Projection, Caps Lock, Num Lock, and `Notify.status(...)` confirmations).
  - Non-interactive (`WlrKeyboardFocus.None`, empty input `mask`), crisp unrounded (`Theme.osdRadius: 0`), and centered near the bottom edge.
  - Exposes `ShellState.osdVisible` so `NotificationToasts` automatically shifts real app
    notification cards upward while the OSD pill is visible (zero overlap).
  - Can be toggled in **Control Center → Bar & Shell → Desktop & Overlays → Native OSD Pill** (`Config.nativeOsdEnabled`).
- **Desktop Notifications (`services/NotificationDaemon.qml` + `popups/NotificationToasts.qml` + `popups/NotificationCenter.qml` + `popups/NotificationCard.qml`)**:
  Handles real application notifications with per-app collapsible grouping,
  persistent history (`persistenceSupported: true`, stored in `RuntimeState`), inline replies, actions, per-app mute/snooze, and Do Not Disturb.
  - Preserves a crisp unrounded (`Theme.notifRadius: 0`) surface with a uniform border (no left-only accent stripe).
  - **Browser `"Settings"` action filtering**: Redundant `"Settings"` action buttons attached by Chromium/Helium/Firefox web notifications are filtered out automatically in `services/NotificationDaemonEntryHelpers.js`, while real web actions (reply, mark read, dismiss, open) are preserved.
  - Normal notifications stay for 5 seconds; low-urgency for 3 seconds; critical remain until dismissed.
  - **`transient` hint**: Notifications marked `transient` show as toasts without being appended to persistent history.
  - **`resident` hint**: Notifications marked `resident` stay visible after invoking an action until explicitly dismissed.
  - **Lockscreen privacy gating**: While `ShellState.screenLocked` is true, both floating toasts (`NotificationToasts.qml`) and notification sounds (`NotificationDaemon.qml`) are suppressed.
  - **Narrow OSD interception**: Only genuine hardware/OSD synchronous hints are routed into `OsdOverlay` when `Config.nativeOsdEnabled` is true, so ordinary application stack-tags cannot bypass DND or per-app mute/snooze.
  - **In-process local notifications**: Internal shell services call `Notify.qml` (`NotificationDaemon.upsertLocal()`) directly instead of self-spawning `notify-send`.
  - Do Not Disturb hides ordinary app notifications while allowing critical alerts and OSD feedback.

## Hardware & Keybind Integrations

- **Volume / Mic / Brightness**: Bound in `~/.config/hypr/conf/keymaps.lua` directly to
  `quickshell ipc call osd volumeUp|volumeDown|volumeToggle|micToggle|brightnessUp|brightnessDown`
  (with `wpctl` / `brightnessctl` fallbacks if Quickshell isn't running).
- **Caps Lock & Num Lock**: Zero-polling via Hyprland non-consuming release binds
  (`{ release = true, non_consuming = true, locked = true, ignore_mods = true }`) invoking
  `quickshell ipc call osd checkCaps` and `checkNum`, which also keep `ShellState.capsLockOn`
  and `ShellState.numLockOn` synced live on `LockScreen.qml`.
- **Caffeine & System Toggles**: `~/.config/hypr/scripts/caffeine.sh` and
  `~/.config/hypr/scripts/sysnotifier.sh` call `quickshell ipc call osd display <icon> <label> -1`
  directly (falling back to `notify-send` only if Quickshell is stopped).
- **Volume Bar Module**: Scroll adjusts volume, right-click mutes via `Audio.toggleNodeMute`,
  and middle-click cycles output sinks — all surfaced automatically through `OsdOverlay`.

## IPC Reference

```sh
quickshell ipc call notifications toggleDnd
quickshell ipc call notifications setDnd true
quickshell ipc call notifications isDnd
quickshell ipc call notifications toggleCenter
quickshell ipc call notifications openCenter
quickshell ipc call notifications closeCenter
quickshell ipc call notifications unread
quickshell ipc call notifications clear
quickshell ipc call notifications clearHistory
```

## Testing

```sh
# Test Native OSD directly
qs ipc call osd display "󰓅" "Power: Performance" -1
qs ipc call osd checkCaps

# Test real desktop notifications
notify-send "Build Complete" "All checks passed"
```
