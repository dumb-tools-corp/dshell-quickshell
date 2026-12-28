# Next-Generation Quickshell Desktop Layer Architecture

This document defines the architecture for a redesigned Quickshell desktop layer, engineered directly from the real bugs, regressions, and UX pain points uncovered while building and evolving the current shell. Every subsystem and invariant below exists to eliminate an entire **class** of recurring failure by construction rather than by one-off patches.

---

## 1. Root-Cause Audit of Observed Issues

Every complaint and bug encountered falls into one of **8 recurring architectural failure modes**:

| # | Observed Bug / Request | Underlying Architectural Cause | Structural Prevention |
|---|---|---|---|
| 1 | **Stacked widget jumps back to old position** when dragged and cycled | Split ownership of coordinates: `WidgetFrame` drag state, per-widget positions, and stack hydration competed during cycle | **Single-owner geometry**: a stack owns one canonical `(x, y, w, h)` frame; member widgets have zero independent canvas coordinates while stacked |
| 2 | **Bottom-spaced desktop items stack on top of each other**; items go **behind docks, widgets, or other files** | Multiple ad-hoc positioning paths (drop handler, `~/Desktop` sync, marquee align, drag release) clamping independently without a shared occupancy map | **Unified Spatial Engine**: one pure-JS scene solver owning monitor safe rects + obstacle rects (docks, bars, widgets, stacks, files) for every placement & reflow |
| 3 | **PDF file opens a Folder Edit menu** (Icon/Color tabs); `.desktop` files not parsed natively | Untyped polymorphic items: folders, regular files, and `.desktop` entries shared one `FolderWidget` / `FolderEditDialog` UI | **Typed Desktop Entity Graph**: discriminated item kinds (`folder`, `file`, `desktop_app`, `widget`, `stack`) with strict per-kind renderers and native action providers |
| 4 | **Missing thumbnails** on desktop files; **broken icon names** (`arrow_right`, `keep`, `open_in_browser`) rendering as literal text in Brutalist mode | Ad-hoc icon string literals with no registry validation across themes; no shared thumbnail service | **Typed Icon Registry + Lint Gate** (validated against both Material and Nerd/Brutalist maps) + **Async Thumbnail Pipeline** with persistent XDG cache |
| 5 | **Popups & context menus jumping to screen center** or clipping off-screen; **OSD too high** above Merged Dock; **silent `ReferenceError: Config/Theme is not defined`** in `ShellState.qml` | Declarative bindings fighting imperative `reposition()`; proxy `PanelWindow` scope isolation; ad-hoc offset math (`15 + (thickness + 8)`); no runtime log gate | **Single `ShellGeometry` Singleton** deriving safe zones & window-start edges from compositor reserves + **100% declarative anchoring** + **headless QML log gate** |
| 6 | **Merged Dock & Settings duplication mess**; contradictory opacity toggles; misplaced *Borderless Solo Windows*; exposed incomplete themes (Material/Dune) | Feature modes forked separate config keys & UI pages instead of composing shared schemas; settings layout coupled to component files | **Single-Source Settings Schema & Mode Composition**: layout modes (`Bar+Dock`, `Bar Only`, `Merged Dock`) compose one canonical module/dock config; feature-gated catalog |
| 7 | **Unpinned active dock apps swap positions on focus**; **stuck window previews** on Wayland; premature hover previews; hover-grow jank | Raw Hyprland MRU (`focusHistoryID`) fed straight into dock layout; reliance on Wayland `MouseArea.containsMouse` across layer boundaries | **Dock View-Model Projection** separating stable first-seen slot order from window MRU + **Scene-Space Pointer & Dwell Controller** (`HoverHandler` + deterministic hit-test) |
| 8 | **Floating titlebars failing** (broken Lua `hyprctl dispatch`, stale live toggles, reload caching) & **double CSD titlebars** (Steam, Electron, GTK4/libadwaita) | Unchecked cross-language glue (QML → Lua → C++) and narrow per-app browser regex instead of protocol-level CSD detection | **Protocol-First Decoration Contract**: Wayland `xdg-decoration` + XWayland `_MOTIF_WM_HINTS` in plugin, explicit `refresh()` RPC, and syntax/integration tests |
| 9 | **Noisy toasts** on desktop pin/delete/remove; inconsistent Undo lifespan (`4.5s`); **listable popups collapsing** vertically; missing **Settings back/forward + swipe** & **Launcher Pin to Desktop** | Scattered UX constants, ad-hoc `Notify.status()` calls, and non-standardized popup/page shells | **UX Policy Tokens**, **Silent Direct-Manipulation Bus**, **Standardized Listable Popup Primitive** (enforced `minHeight`), and **Shell Navigation Stack** |

---

## 2. Target Architecture Overview

The desktop layer is split into **6 strict unidirectional layers**. Lower layers never import higher layers; pure logic lives in framework-free JS modules testable under Node/Python without launching a Wayland session; QML components are thin, declarative projections of state.

```mermaid
flowchart TD
    L0["Layer 0: Compositor & OS Bridge\n(Hyprland IPC/Events, dshell-titlebars CSD/SSD, dctl fs/thumbnails)"]
    L1["Layer 1: Canonical State & Schema Store\n(ConfigSchema, ShellMode, UxTokens, FeatureFlags)"]
    L2["Layer 2: Unified Shell Geometry & Anchoring\n(ShellGeometry: per-monitor safeRect, windowStartEdge, anchorSolver)"]
    L3["Layer 3: Typed Desktop Surface & Spatial Engine\n(EntityRegistry, StackOwner, CollisionSolver, DesktopDirReconciler, ThumbnailCache)"]
    L4["Layer 4: Surface View-Models & Interaction Controllers\n(DockProjection, HoverDwellController, PopupHost, NotificationRouter, SettingsNav)"]
    L5["Layer 5: Declarative QML Presentation & Primitives\n(DesktopLayer, Dock/MergedTaskbar, PopupSheet, ContextMenu, OsdPill, Launcher)"]
    G["Invariant & Verification Gates\n(qmllint, IconMap Audit, Headless Log Scanner, Pure-JS Unit Tests, Lua/C++ Checks)"]

    L0 --> L1
    L0 --> L2
    L1 --> L2
    L1 --> L3
    L2 --> L3
    L2 --> L4
    L3 --> L4
    L4 --> L5
    G -.->|"Blocks regressions across all layers"| L5
```

---

## 3. Core Subsystems & Non-Negotiable Invariants

### 3.1 Unified Shell Geometry & Anchoring (`ShellGeometry`)

Replaces scattered margin calculations across `Dock.qml`, `Bar.qml`, `PopupBase.qml`, `OsdOverlay.qml`, `NotificationToasts.qml`, `DesktopFolderLayer.qml`, and context menus.

**Single Source of Truth per Monitor (`screenName`):**
- `reservedEdge: { top, right, bottom, left }` — exact pixels reserved by active bar/dock surfaces (`exclusiveZone` + floating offset when applicable).
- `windowGap: { top, right, bottom, left, border }` — synced live from Hyprland `general:gaps_out` and `general:border_size`.
- `windowStartEdge` — `reservedEdge[edge] + windowGap[edge]`.
  - **Invariant:** OSD pills, bottom-anchored toasts, and popups in Merged Dock mode anchor directly to `windowStartEdge` (e.g., `48px dock + 11px gap = 59px`), never stacked ad-hoc offsets (`15 + (thickness + 8)`).
- `desktopSafeRect` — `{ x, y, width, height }` inset from every active bar/dock edge by `reservedEdge + safePadding`.
  - **Invariant:** Every desktop widget, stack, file, folder, and context menu clamps inside `desktopSafeRect`. No item can ever sit behind or under a bar or dock.
- `notificationPlacement` — deterministic rule derived from layout mode & dock edge:
  - Bottom Merged Dock → `bottom-right` at `windowStartEdge.bottom`.
  - Left/Right dock or Classic Top Bar → `top-right` below bar / beside right dock.

**Purely Declarative Anchor Solver (`PopupAnchor.js`):**
- Every popup and context menu takes an explicit `anchorRect` (`{ x, y, w, h, screen }`) and `preferredEdge` (`top | bottom | left | right`).
- A pure function computes `{ left, top, bottom, right, effectiveEdge }` clamped to `desktopSafeRect`.
- **Invariant:** QML `PanelWindow` margins bind **exclusively** to computed properties (`_computedLeft`, `_computedTop`, `_computedBottom`). Never mix declarative margin bindings with imperative `reposition()` assignments, and never rely on `parent.isBottomBar` across Quickshell proxy `PanelWindow` boundaries.

---

### 3.2 Typed Desktop Entity Graph & Native Action System

Replaces the overloaded `FolderWidget` + `FolderEditDialog` design with a discriminated union of desktop entities.

```text
DesktopEntity =
  | { kind: "folder",      id, path, label, icon, color, rect, source: "pinned" | "desktop_dir" }
  | { kind: "file",        id, path, mime, thumbKey, rect, source: "pinned" | "desktop_dir" }
  | { kind: "desktop_app", id, desktopPath, parsedEntry, rect, source: "pinned" | "desktop_dir" }
  | { kind: "widget",      id, widgetType, config, rect }
  | { kind: "stack",       id, rect, activeIndex, members: [WidgetSpec...] }
```

**Strict Architectural Invariants:**
1. **Type-Specific Context Menus & Capabilities (Zero Cross-Contamination):**
   - `folder` → Folder menu (Open, Peek, Rename, Custom Icon/Color, Show in Folder, Open Terminal, Unpin).
   - `file` → Native File menu driven by MIME/extension (Open, Open With, OCR/Preview for images, Extract for archives, Copy Path, Show in Folder, Pin to Dock, Unpin). **Never** exposes folder Icon/Color pickers.
   - `desktop_app` → Parsed `.desktop` entry rendered as-is (`Icon`, `Name`, `Comment`, `Exec` with `%f/%u` stripped) with native menu (`Launch <Name>`, all `[Desktop Action ...]` entries, `Edit .desktop File`, `Pin to Dock`, `Unpin`).
   - `widget` / `stack` → Widget menu (Configure, Resize, Stack/Unstack, Cycle, Remove).
2. **Single-Owner Stack Geometry:**
   - When widgets join a `stack`, their standalone coordinates are archived/cleared; **only** `stack.rect` is persisted and mutated during drag/resize.
   - Cycling `stack.activeIndex` **never** writes or re-hydrates position — it only switches which member renders inside `stack.rect`.
   - Active drag holds a transaction lock (`draggingEntityId`) so external config/hydration signals never overwrite an in-flight drag.
3. **One Canonical Pin/Unpin Service (`DesktopPinService`):**
   - Called identically by Launcher (apps & files), File Drop Handler, Dock, and `~/Desktop` Reconciler.
   - For apps, resolves the canonical `.desktop` file across XDG application dirs so Launcher-pinned apps automatically become first-class `desktop_app` entities.
   - `~/Desktop` Reconciler continuously mirrors `~/Desktop` entries onto the canvas: adds new files via the Collision Solver, preserves user-dragged coordinates, and prunes deleted files.
4. **Dedicated Async Thumbnail Pipeline (`ThumbnailService`):**
   - Single deduplicated queue backed by persistent XDG-style cache (`dctl thumbnail --scale 128`).
   - Strict fallback chain: `cachedThumbnail → parsedDesktopIcon → mimeIcon → verifiedGlyph`.

---

### 3.3 Unified Spatial Collision & Layout Engine (`SpatialEngine.js`)

A single pure-JS module (zero QML imports, 100% unit-tested) that owns **all** 2D geometry on the desktop canvas.

**Core Operations:**
1. `collectObstacles(scene, excludeIds, safeRect)` — builds the exact occupied bounding boxes of all active widgets, stacks, folders, files, and `.desktop` entries plus implicit walls around `safeRect`.
2. `resolveNonOverlappingRect(desiredRect, obstacles, safeRect, gridStep)`:
   - Spiral / scanline search inside `safeRect` that guarantees **zero overlap** with docks, bars, widgets, stacks, or sibling desktop entries.
   - Used by: drag-drop commit, Launcher Pin to Desktop, `~/Desktop` sync, widget creation, and screen-resize clamping.
3. `computeClampedSpacing(selectedRects, axis, gap, obstacles, safeRect)`:
   - Computes horizontal/vertical spacing or grid packing **within `safeRect`**.
   - If the requested chain exceeds the remaining distance to the bottom/right safe edge, shifts the anchor origin backward (or wraps to the next column/row) so items **never** compress or stack on top of each other at screen edges.
4. **Transactional Undo Stack (`UndoManager`):**
   - Snapshots full `DesktopScene` geometry before any marquee/batch mutation.
   - Lifespan governed by a central UX token (`UxTokens.undoToastMs = 4500`).

---

### 3.4 Dock View-Model Projection & Pointer Controller

Decouples compositor events from dock UI rendering and fixes Wayland pointer hazards structurally.

**1. `DockProjection` (Pure JS View-Model):**
- **Input:** `Config.dockPinnedApps`, `Config.dockPinnedFiles`, `ShellState.dockClients` (sorted by `focusHistoryID` MRU), `SystemTray.items`.
- **Stable Slot Invariant:**
  - Pinned apps stay in `Config.dockPinnedApps` order.
  - Unpinned running apps are ordered by a monotonic **first-seen sequence table** (`unpinnedOrder[canonicalKey]`), pruned only when all windows of that app close. Focusing between unpinned apps **never** changes their dock slot.
  - Inside each app's `windows[]` array, windows remain sorted by `focusHistoryID` so clicks and window previews always prioritize the most recently used window.
- **Unified Keyboard Peek Indexing:**
  - Slots `1..9` map to keys `1`–`9`; slots `10..35` map to `A`–`Z` cleanly across pinned and unpinned items (skipping dividers).
- **Consistent Indicator Contract:**
  - Active underline indicator is always bottom-aligned regardless of dock edge (`left | right | bottom`).
  - Opened-item background square is controlled by one explicit boolean (`Config.dockShowActiveBox`).
  - No grow-on-hover magnification; tile sizes are constant so hit targets never shift under the pointer.

**2. `HoverDwellController` (Wayland-Safe Pointer Hit-Testing):**
- Wayland `MouseArea.containsMouse` can remain stuck `true` when the pointer leaves a layer surface onto another window or popup.
- **Invariant:** Hover state for dock tooltips and window previews is driven by a surface-wide `HoverHandler` tracking `(pointerX, pointerY)` and deterministic bounds hit-testing against item rects, paired with an explicit dwell timer (`UxTokens.previewHoverDelayMs = 650`) and a user toggle (`Config.dockShowPreviews`). Leaving the dock surface immediately cancels the timer and clears the preview.

---

### 3.5 Single-Source Settings Schema & Shell Mode Composition

Eliminates settings duplication, hidden drift between bar modes, and dead toggles.

1. **Canonical Shell Chrome Mode (`Config.chromeMode`):**
   - One 3-way enum: `"bar_and_dock" | "bar_only" | "merged_dock"` (mapped cleanly to existing flags during migration).
   - **Composition Rule:** `"merged_dock"` **does not** define its own module visibility or dock appearance keys. It composes:
     - **Modules** directly from `Config.bar` (hiding a module in Bar hides it in Merged Dock automatically).
     - **Taskbar & Icon preferences** directly from `Config.dock*` (icon size, transparency, previews, active box).
     - **Structural Constraints enforced in schema:** Merged Dock is locked to `position = "bottom"` and `style = "panel"` (cannot float); invalid controls are hidden/disabled directly by schema metadata, not scattered `if` statements.
2. **Declarative `SettingsCatalog`:**
   - Every setting has exactly **one** canonical home (`cat`, `section`, `prop`, `visibleWhen`, `featureFlag`).
   - Layout-affecting compositor rules (e.g., *Borderless Solo Windows*, *Floating Window Titlebars*, *Workspace Count*, *Edge Snapping*) live together under `Layout & Snap` — never split across Appearance and Layout.
   - Experimental or retired options (e.g., `material` / `dune` UI styles, dynamic opacity, redundant opacity sliders) are gated behind `featureFlag` (default off, `"brutalist"` default) or removed cleanly.
3. **Browser-Grade Settings Navigation (`SettingsNavStack`):**
   - Back/forward history stack wired uniformly to header buttons, `Alt+Left`/`Alt+Right`, mouse `Back`/`Forward` buttons, and horizontal two-finger trackpad swipe gestures with visual edge feedback.

---

### 3.6 Standardized UI Primitives & Notification Policy

1. **Popup & Listable Sheet Contract (`PopupSheet`):**
   - All popups with listable content (Wi-Fi, Bluetooth, Drives, Updates, Volume, Notifications, Activity) inherit a shared `ListablePopupBody` enforcing a sensible `minContentHeight` and consistent empty-state height so popups never collapse into tiny slivers while scanning or empty.
2. **Notification & Feedback Policy (`FeedbackPolicy`):**
   - **Direct manipulation** (pinning/unpinning/deleting/removing desktop items or folders) gives **immediate visual feedback on the canvas** — never emits noisy notification toasts.
   - **Transient undoable batch ops** (desktop layout spacing/grid) show an inline undo bar for `UxTokens.undoToastMs` (`4500ms`).
   - **System / app notifications** route through `NotificationRouter` using `ShellGeometry.notificationPlacement`.
3. **Icon Registry Contract (`IconRegistry`):**
   - Every icon name used in `M3Icon` or menu descriptors must exist in **both** `IconMap.resolve()` (Material) and `IconMap.resolveNerd()` (Brutalist). No raw unvalidated icon strings in QML.

---

### 3.7 Compositor Titlebar & CSD Protocol Contract

Eliminates fragile glue between Quickshell, Hyprland Lua, and `dshell-titlebars`:

1. **Universal Protocol-Level CSD Detection (C++ Plugin):**
   - **Wayland (`xdg-shell`):** inspect `zxdg_toplevel_decoration_v1`:
     - `SERVER_SIDE` (or unset negotiated to `SERVER_SIDE`) → draw titlebar.
     - `CLIENT_SIDE` or no decoration protocol (GTK3/GTK4/libadwaita, frameless Electron) → hide titlebar.
     - Re-poll dynamically in `draw()` (O(1) map lookup) so toggling "Use system titlebar" in browsers works live.
   - **XWayland (`isX11()`):** inspect `_MOTIF_WM_HINTS` once in `updateRules()` (never per-frame in `draw()`):
     - `(flags & MWM_HINTS_DECORATIONS) && decorations == 0` → hide titlebar (Steam, X11 Electron/Discord/Spotify).
     - Otherwise → draw titlebar for traditional X11 apps.
   - Keep a minimal explicit fallback list only for apps that misreport hints at map time.
2. **Explicit Plugin Refresh & Validated Actions:**
   - Expose `hl.plugin.hyprbars.refresh()` in C++ and invoke it after every runtime `hl.config(...)` mutation from `HyprSettings.qml` so live toggles and palette changes immediately recalculate window extents.
   - Standardize all titlebar button commands on `hyprctl eval 'hl.dispatch(...)'` (never `hyprctl dispatch` with Lua strings).
   - Clear `package.loaded["conf.titlebars"] = nil` in `hyprland.lua` so `hyprctl reload` always re-applies plugin config cleanly.

---

## 4. Automated Invariant Gates (Preventing Regressions Before Reload)

A new desktop layer is only as reliable as the automated checks guarding it. Every change runs these fast (<2s) gates:

| Gate | What It Catches | Concrete Bug It Would Have Blocked |
|---|---|---|
| **1. `IconMap` Static Audit (`tests/check_icons.py`)** | Greps all `M3Icon` / `icon:` literals across QML & JS and verifies every name exists in **both** Material and Nerd/Brutalist maps | `arrow_right`, `keep`, `open_in_browser`, `draft` showing literal text in Brutalist mode |
| **2. QML Import & Runtime Log Smoke Gate** | Runs `qmllint` on all changed files + checks live/headless Quickshell log for **zero** `ReferenceError`, `Type ... unavailable`, and `Property value set multiple times` | Missing `import ".."` in `ShellState.qml` (silently zeroing `dockReservedBand`); duplicate `Component.onCompleted` in `Dock.qml` |
| **3. Software-Backend Compatibility Gate (`tests/check_software_backend.py`)** | Blocks GPU-only shader effects incompatible with software rendering | Blank/corrupted overlays on software fallback |
| **4. Pure-JS Engine Unit Suite (`tests/test_qml_js_helpers.py`)** | Tests `SpatialEngine` (collision, clamped spacing, stack drag/cycle), `PopupAnchor` (clamping for all edges & Merged Dock), `DockProjection` (stable unpinned order on focus changes, `1–9`/`A–Z` slots), `.desktop` parser, `~/Desktop` reconciler, `SettingsCatalog` uniqueness | Stacked widget jump-back, bottom-edge stacking, unpinned dock swapping, centered popups, duplicate settings |
| **5. Compositor Config & Titlebar Checks** | `luac -p` syntax check on all `~/.config/hypr/conf/*.lua`, regex check banning `hyprctl dispatch 'hl.` patterns, and `dshell-titlebars` CMake build test | Broken Close/Tile titlebar buttons; Lua syntax errors silently swallowed by `pcall(require, ...)` |

---

## 5. Incremental Migration Plan (From Current Shell to Target Layer)

Rather than a risky big-bang rewrite, the existing `/home/oarabile/.config/quickshell` codebase can migrate in **5 safe, shippable phases**:

1. **Phase 1 — Lock In Invariant Gates First:**
   - Add `tests/check_icons.py`, a `hyprctl dispatch 'hl.` grep guard, and a QML reload log-error check to `Makefile` / `tests/` so new regressions are blocked immediately.
2. **Phase 2 — Extract `ShellGeometry` & Pure `PopupAnchor.js`:**
   - Consolidate all margin/inset/safe-rect/notification-corner/OSD calculations out of `ShellState.qml`, `Dock.qml`, `PopupBase.qml`, `OsdOverlay.qml`, and `NotificationToasts.qml` into one `services/ShellGeometry.qml` + `services/PopupAnchor.js`.
   - Standardize all listable popups onto a shared `ListablePopupBody` primitive.
3. **Phase 3 — Unify Desktop Entities & `SpatialEngine.js`:**
   - Consolidate `DesktopStackHelpers.js`, `DesktopLayoutConfig.js`, and `ConfigDesktopHelper.js` into a typed `desktop/DesktopEntityModel.js` + `desktop/SpatialEngine.js` + `desktop/DesktopPinService.qml`.
   - Split `FolderWidget.qml` cleanly into thin type-specific delegates (`FolderTile`, `FileTile`, `DesktopAppTile`) backed by a shared `ThumbnailService`.
4. **Phase 4 — Extract `DockProjection.js` & `HoverDwellController.qml`:**
   - Move `dockItems`, `runningGroups`, unpinned stability tracking, and `1–9`/`A–Z` peek assignment out of the 2,000-line `Dock.qml` into a pure unit-tested `dock/DockProjection.js`.
   - Extract hover hit-testing + sustained preview dwell into a reusable `dock/HoverDwellController.qml`.
5. **Phase 5 — Consolidate `ConfigSchema` & `SettingsCatalog`:**
   - Replace boolean flag combinations (`showDock` + `mergedDockEnabled`) with a single `chromeMode` schema property (with transparent migration for existing `settings.json`), and centralize all timing constants into `UxTokens.qml`.
