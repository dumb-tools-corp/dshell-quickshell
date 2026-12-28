.pragma library

// Typed Desktop Entity Model & relative popover clamping helpers.
// Enforces strict separation between folders, regular files, and .desktop apps
// so file entities never receive folder styling dialogs or unsupported actions.

function classifyDesktopEntry(isFile, rootPath, parsedDesktop) {
    const fileFlag = !!isFile;
    const p = String(rootPath || "").trim();
    const isDesktop = fileFlag && /\.desktop$/i.test(p);
    const kind = isDesktop ? "desktop_app" : (fileFlag ? "file" : "folder");
    return {
        kind: kind,
        isFolder: kind === "folder",
        isFile: fileFlag,
        isDesktopApp: kind === "desktop_app",
        canEditFolderStyle: kind === "folder",
        canPeekFolder: kind === "folder",
        hasNativeFileMenu: kind !== "folder",
        canLaunchDesktopApp: kind === "desktop_app" && !!(parsedDesktop && parsedDesktop.valid),
        contextMenuType: kind === "folder" ? "folder" : "file"
    };
}

// Computes clamped (x, y) coordinates relative to an anchor item (e.g. a FolderWidget)
// so inline menus/popovers never clip past screen edges or enter reserved bar/dock bands.
function clampMenuRelativeToAnchor(anchorX, anchorY, anchorW, menuW, menuH, boundsW, boundsH, safe, gap) {
    const g = (gap !== undefined && gap !== null) ? Number(gap) : 10;
    const sTop = Math.max(0, Number(safe && safe.top) || 0);
    const sBot = Math.max(0, Number(safe && safe.bottom) || 0);
    const sLeft = Math.max(0, Number(safe && safe.left) || 0);
    const sRight = Math.max(0, Number(safe && safe.right) || 0);
    const ax = Number(anchorX) || 0;
    const ay = Number(anchorY) || 0;
    const aw = Math.max(0, Number(anchorW) || 0);
    const mw = Math.max(0, Number(menuW) || 0);
    const mh = Math.max(0, Number(menuH) || 0);
    const bw = Math.max(1, Number(boundsW) || 1);
    const bh = Math.max(1, Number(boundsH) || 1);

    const opensLeft = (ax + aw + mw + g + sRight) > bw;
    const desiredX = opensLeft ? (-mw - g) : (aw + g);
    const minRelX = sLeft - ax;
    const maxRelX = bw - sRight - mw - ax;
    const minRelY = sTop - ay;
    const maxRelY = bh - sBot - mh - ay;

    return {
        opensLeft: opensLeft,
        x: Math.round(Math.max(minRelX, Math.min(maxRelX, desiredX))),
        y: Math.round(Math.max(minRelY, Math.min(maxRelY, 0)))
    };
}
