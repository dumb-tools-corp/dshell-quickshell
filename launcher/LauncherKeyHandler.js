.pragma library

// Keyboard navigation & shortcut dispatcher for Launcher.qml.
// Receives Qt object explicitly to avoid implicit global lookup in .pragma library.

function handleKey(ev, ctx, Q) {
    const ctrl = (ev.modifiers & Q.ControlModifier) !== 0;
    const alt = (ev.modifiers & Q.AltModifier) !== 0;
    const shift = (ev.modifiers & Q.ShiftModifier) !== 0;
    ev.accepted = true;

    if (ctx.confirmKey.length > 0) {
        if (ev.key === Q.Key_Return || ev.key === Q.Key_Enter || ev.key === Q.Key_Y) ctx.confirmPendingAction();
        else if (ev.key === Q.Key_Escape || ev.key === Q.Key_N) ctx.clearConfirmKey();
        return;
    }

    // Collapsed launcher: any navigation key expands it instead of moving the selection
    const navExpandKeys = [Q.Key_Down, Q.Key_Up, Q.Key_Left, Q.Key_Right];
    if (ctx.collapsed && !ctrl && !alt && navExpandKeys.indexOf(ev.key) >= 0) {
        ctx.expandCollapsed();
        return;
    }

    // Mode shortcuts & global switching stay active even inside Widgets / Widget Data views
    if (ev.key === Q.Key_Tab) { ctx.cycleMode(1); return; }
    if (ev.key === Q.Key_Backtab) { ctx.cycleMode(-1); return; }
    if (alt && ctx.mode !== "dmenu" && ev.key >= Q.Key_1 && ev.key <= Q.Key_7 && (ev.key - Q.Key_1) < ctx.modeOrder.length) {
        ctx.setMode(ctx.modeOrder[ev.key - Q.Key_1]);
        return;
    }

    // Delegate keyboard navigation inside Widgets view
    if (ctx.widgetsMode && ctx.widgetsViewItem) {
        if (ctx.widgetsViewItem.handleKey(ev)) return;
        if (ev.key === Q.Key_Escape) { ctx.dismiss(); return; }
        if (ev.key === Q.Key_Backspace && ctx.searchText.length === 0) { ctx.setMode("all"); return; }
        ev.accepted = false;
        return;
    }

    // Delegate keyboard navigation inside Widget Data view (and its context menu)
    if (ctx.widgetDataMode) {
        if (ctx.widgetDataCtxOpen) {
            const cn = ctx.widgetDataCtxActions.length;
            if (ev.key === Q.Key_Escape) { ctx.closeWidgetDataCtx(); return; }
            if ((ev.key === Q.Key_Down || (ctrl && ev.key === Q.Key_N)) && cn > 0) {
                ctx.setWidgetDataCtxIndex((ctx.widgetDataCtxIndex + 1) % cn);
                return;
            }
            if ((ev.key === Q.Key_Up || (ctrl && ev.key === Q.Key_P)) && cn > 0) {
                ctx.setWidgetDataCtxIndex((ctx.widgetDataCtxIndex - 1 + cn) % cn);
                return;
            }
            if ((ev.key === Q.Key_Return || ev.key === Q.Key_Enter) && cn > 0) {
                const act = ctx.widgetDataCtxActions[Math.max(0, Math.min(ctx.widgetDataCtxIndex, cn - 1))];
                ctx.closeWidgetDataCtx();
                if (act && typeof act.run === "function") act.run();
                return;
            }
            return;
        }
        if (ctx.widgetDataViewItem && ctx.widgetDataViewItem.handleKey(ev)) return;
        if (ev.key === Q.Key_Escape) { ctx.dismiss(); return; }
        if (ev.key === Q.Key_Backspace && ctx.searchText.length === 0) { ctx.setMode("all"); return; }
        ev.accepted = false;
        return;
    }

    // Dedicated keyboard-first bindings for integrated Wallpaper mode
    if (ctx.wallpaperGrid && !ctx.actionsOpen) {
        if (ctrl && ev.key === Q.Key_T) { ctx.toggleTheme(); return; }
        if (ctrl && ev.key === Q.Key_F) { ctx.setWallpaperSearchActive(true); return; }
        if (!ctx.wallpaperSearchActive) {
            if (ev.key === Q.Key_Slash) { ctx.setWallpaperSearchActive(true); return; }
            if (ev.key === Q.Key_Q) { ctx.dismiss(); return; }
            if (ev.key === Q.Key_H) { ctx.move(-1); return; }
            if (ev.key === Q.Key_L) { ctx.move(1); return; }
            if (ev.key === Q.Key_J) { ctx.move(ctx.wallGridCols); return; }
            if (ev.key === Q.Key_K) { ctx.move(-ctx.wallGridCols); return; }
            if (ev.key === Q.Key_R && !ctrl && !alt) { ctx.applyRandomWallpaper(false); return; }
            if (ev.key === Q.Key_Space && ctx.current) {
                const act = (shift && ctx.current.applyAndCloseAction) ? ctx.current.applyAndCloseAction : ctx.current.actions[0];
                ctx.runAction(ctx.current, act);
                return;
            }
            // Typing any other printable character immediately enters filter mode
            if (!ctrl && !alt && ev.text && ev.text.length === 1 && ev.text.charCodeAt(0) >= 33) {
                ctx.setWallpaperSearchActive(true);
                ctx.appendSearchText(ev.text);
                return;
            }
        } else {
            if (ev.key === Q.Key_Escape) { ctx.dismiss(); return; }
            if (ev.key === Q.Key_Down && ctx.searchText.length === 0) {
                ctx.setWallpaperSearchActive(false);
                ctx.move(ctx.wallGridCols);
                return;
            }
        }
        if (ev.key === Q.Key_Return || ev.key === Q.Key_Enter) {
            if (ctx.current) {
                ctx.setWallpaperSearchActive(false);
                const act = (shift && ctx.current.applyAndCloseAction) ? ctx.current.applyAndCloseAction : ctx.current.actions[0];
                ctx.runAction(ctx.current, act);
            }
            return;
        }
        if (ev.key === Q.Key_Down) { ctx.move(ctx.wallGridCols); return; }
        if (ev.key === Q.Key_Up) { ctx.move(-ctx.wallGridCols); return; }
        if (ev.key === Q.Key_Left && (!ctx.wallpaperSearchActive || ctx.searchText.length === 0)) { ctx.move(-1); return; }
        if (ev.key === Q.Key_Right && (!ctx.wallpaperSearchActive || ctx.searchText.length === 0)) { ctx.move(1); return; }
        if (ev.key === Q.Key_Home && !ctx.wallpaperSearchActive) { ctx.setSelected(0); return; }
        if (ev.key === Q.Key_End && !ctx.wallpaperSearchActive && ctx.resultsLength > 0) { ctx.setSelected(ctx.resultsLength - 1); return; }
        if (ev.key === Q.Key_PageDown) { ctx.move(ctx.wallGridCols * 2); return; }
        if (ev.key === Q.Key_PageUp) { ctx.move(-ctx.wallGridCols * 2); return; }
    }

    // Vim-style list navigation uses Alt+h/j/k/l so plain letters (incl. j/k) always reach the search box.
    // (Wallpaper grid keeps its dedicated NAV / FILTER modes above.)
    if (!ctx.wallpaperGrid && !ctx.actionsOpen && ctx.mode !== "dmenu" && alt && !ctrl) {
        if (ev.key === Q.Key_J) { ctx.move(ctx.grid ? ctx.gridCols : 1); return; }
        if (ev.key === Q.Key_K) { ctx.move(ctx.grid ? -ctx.gridCols : -1); return; }
        if (ev.key === Q.Key_H && ctx.grid) { ctx.move(-1); return; }
        if (ev.key === Q.Key_L && ctx.grid) { ctx.move(1); return; }
    }

    switch (ev.key) {
    case Q.Key_Delete:
        if (!ctx.actionsOpen && ctx.mode === "clipboard" && ctx.current && ctx.current.rawLine) {
            ctx.deleteClipboardEntry(ctx.current.rawLine);
            return;
        }
        break;
    case Q.Key_D:
        if (ctrl && ctx.mode === "clipboard" && ctx.clipLinesLength > 0) {
            ctx.setActionsOpen(false);
            ctx.runAction(ctx.current || { key: "clip:all" }, {
                label: "Clear All History (Ctrl+D)",
                confirm: true,
                keepOpen: true,
                run: () => ctx.clearClipboardHistory()
            });
            return;
        }
        break;
    case Q.Key_Escape:
        if (ctx.actionsOpen) {
            if (ctx.actionsSheetItem && ctx.actionsSheetItem.submenuOpen) {
                ctx.actionsSheetItem.closeSubmenu();
                return;
            }
            ctx.setActionsOpen(false);
            return;
        }
        ctx.dismiss();
        return;
    case Q.Key_Return:
    case Q.Key_Enter:
        if (ctx.current) {
            if (ctx.actionsOpen) {
                if (ctx.actionsSheetItem && ctx.actionsSheetItem.submenuOpen) {
                    const subA = ctx.actionsSheetItem.currentSubmenuAction();
                    ctx.setActionsOpen(false);
                    if (subA) ctx.runAction(ctx.current, subA);
                    return;
                }
                if (ctx.actionsSheetItem && ctx.actionsSheetItem.openSubmenuForCurrent()) {
                    return;
                }
                const a = ctx.current.actions[ctx.actionIndex];
                ctx.setActionsOpen(false);
                ctx.runAction(ctx.current, a);
            } else {
                const idx = ctrl ? 1 : (alt ? 2 : 0);
                ctx.runAction(ctx.current, ctx.current.actions[idx] || ctx.current.actions[0]);
            }
        }
        return;
    case Q.Key_Down:
        ctx.move(ctx.grid ? ctx.gridCols : 1);
        return;
    case Q.Key_Up:
        ctx.move(ctx.grid ? -ctx.gridCols : -1);
        return;
    case Q.Key_PageDown: ctx.move(8); return;
    case Q.Key_PageUp: ctx.move(-8); return;
    case Q.Key_Left:
        if (ctx.actionsOpen) {
            if (ctx.actionsSheetItem && ctx.actionsSheetItem.submenuOpen) {
                ctx.actionsSheetItem.closeSubmenu();
            }
            return;
        }
        if (ctx.grid) { ctx.move(-1); return; }
        break;
    case Q.Key_Right:
        if (ctx.actionsOpen) {
            if (ctx.actionsSheetItem && !ctx.actionsSheetItem.submenuOpen) {
                ctx.actionsSheetItem.openSubmenuForCurrent();
            }
            return;
        }
        if (ctx.grid) { ctx.move(1); return; }
        break;
    case Q.Key_E:
        if (ctrl && ctx.current) {
            const targetPath = ctx.current.filePath || (ctx.current.preview && ctx.current.preview.path) || "";
            if (targetPath && targetPath.charAt(0) === "/") {
                ctx.setActionsOpen(false);
                ctx.openInNeovim(targetPath, ctx.current.fileLine || 0);
                ctx.dismiss();
                return;
            }
        }
        break;
    case Q.Key_C:
        if (ctrl && ctx.selectedSearchText.length === 0 && ctx.current) {
            const pathToCopy = ctx.current.copyPath || ctx.current.filePath || (ctx.current.preview && ctx.current.preview.path) || ctx.current.title || "";
            if (pathToCopy) {
                ctx.execDetached(["wl-copy", "--", String(pathToCopy)]);
                ctx.notify("Copied path: " + String(pathToCopy).slice(0, 60));
                return;
            }
        }
        break;
    case Q.Key_Y:
        if (ctrl && ctx.current) {
            const snippetToCopy = ctx.current.copySnippet || ctx.current.subtitle || ctx.current.title || "";
            if (snippetToCopy) {
                ctx.execDetached(["wl-copy", "--", String(snippetToCopy)]);
                ctx.notify("Copied snippet");
                return;
            }
        }
        break;
    case Q.Key_O:
        if (ctrl && ctx.current && ctx.current.preview) {
            const imgPath = ctx.current.preview.path || ctx.current.filePath || "";
            if (imgPath && !ctx.current.preview.isDir && ctx.isImageName(imgPath)) {
                ctx.setActionsOpen(false);
                ctx.ocrImageFile(imgPath);
                ctx.dismiss();
                return;
            }
        }
        break;
    case Q.Key_B:
    case Q.Key_K:
        if (ctrl) { ctx.toggleActionsOpen(); return; }
        break;
    case Q.Key_N:
        if (ctrl) { ctx.move(1); return; }
        break;
    case Q.Key_P:
        // Ctrl+P ALWAYS navigates up (matching Ctrl+N down); Alt+P or Ctrl+Shift+P toggles pin.
        if (ctrl && !shift && !alt) {
            ctx.move(-1);
            return;
        }
        if ((alt || (ctrl && shift)) && !ctx.actionsOpen && ctx.current) {
            if (ctx.mode === "all" && ctx.current.key && (ctx.current.key.indexOf("app:") === 0 || ctx.current.key.indexOf("cmd:") === 0)) {
                ctx.togglePinned(ctx.current.key);
                return;
            }
            if (ctx.mode === "clipboard") {
                if (ctx.current.isPinnedClip) {
                    ctx.toggleClipboardPin({ isPinnedClip: true, pinnedClipId: ctx.current.pinnedClipId, imagePath: ctx.current.pinnedClipImagePath || "" });
                } else if (ctx.current.clipEntryMeta) {
                    ctx.toggleClipboardPin({ isPinnedClip: false, entry: ctx.current.clipEntryMeta });
                }
                return;
            }
        }
        break;
    case Q.Key_Backspace:
        if (ctx.searchText.length === 0 && ctx.mode !== "all" && ctx.mode !== "dmenu") { ctx.setMode("all"); return; }
        break;
    }
    ev.accepted = false;
}
