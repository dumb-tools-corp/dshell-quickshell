.pragma library

// Parse `awww query` output into a per-output wallpaper map plus a fallback URL.
// Example line: "DP-1: 1920x1080, scale: 1.0, image: /home/user/wall.jpg"
function parseAwwwQuery(text) {
    const lines = String(text || "").split(/\r?\n/);
    const map = {};
    let firstUrl = "";
    for (let i = 0; i < lines.length; i++) {
        const line = lines[i].trim();
        if (!line) continue;
        const imgMatch = line.match(/image:\s*(.+)$/);
        if (!imgMatch || !imgMatch[1]) continue;
        const p = imgMatch[1].trim();
        if (!p) continue;
        const url = p.startsWith("file://") ? p : ("file://" + p);
        if (!firstUrl) firstUrl = url;
        const beforeImg = line.slice(0, imgMatch.index);
        let outName = "";
        const outResMatch = beforeImg.match(/(?:^|:\s*)([A-Za-z0-9_.-]+):\s*\d+x\d+/);
        if (outResMatch && outResMatch[1]) {
            outName = outResMatch[1].trim();
        } else {
            const outKwMatch = beforeImg.match(/(?:^|\b)output:\s*([A-Za-z0-9_.-]+)/i);
            if (outKwMatch && outKwMatch[1]) outName = outKwMatch[1].trim();
        }
        if (outName) map[outName] = url;
    }
    return { map: map, firstUrl: firstUrl };
}

// Resolve the wallpaper URL for a screen, preferring its per-output override.
function wallpaperForScreen(root, scr) {
    const name = (scr && scr.name) ? String(scr.name) : "";
    if (name.length > 0 && root.wallpaperByOutput && root.wallpaperByOutput[name]) {
        return root.wallpaperByOutput[name];
    }
    return root.wallpaperUrl;
}
