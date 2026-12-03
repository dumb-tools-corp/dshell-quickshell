pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Queries live Hyprland keybindings via `hyprctl binds -j`, categorizes them generically,
// detects shortcut conflicts, and manages safe user overrides in ~/.config/hypr/conf/dshell-keybinds.lua.
Singleton {
    id: root

    readonly property string customPath: Quickshell.env("HOME") + "/.config/hypr/conf/dshell-keybinds.lua"
    readonly property string atomicWriteScript: Quickshell.env("HOME") + "/.config/quickshell/scripts/atomic_write.py"
    property string _writePayload: ""
    property string _queuedPayload: ""
    property bool _hasQueuedWrite: false

    readonly property var categories: [
        "All",
        "Window Management",
        "Workspaces",
        "Layout",
        "Media & Hardware",
        "Shell & Overlays",
        "Applications",
        "Custom"
    ]

    property var binds: []           // [{ keys, combo, desc, raw, category, custom, conflict, locked, release, mouse, submap, dispatcher, arg }]
    property var customBinds: []     // [{ combo, cmd, desc }]
    property int conflictCount: 0
    property bool loaded: false

    property var _rawLiveBinds: []
    property bool _liveReady: false

    function refresh() {
        customFile.reload();
        if (!bindsProc.running) bindsProc.running = true;
    }

    function escapeLua(s) {
        return String(s || "")
            .replace(/\\/g, "\\\\")
            .replace(/"/g, '\\"')
            .replace(/\r/g, "\\r")
            .replace(/\n/g, "\\n")
            .replace(/\t/g, "\\t");
    }

    function unescapeLua(s) {
        return String(s || "").replace(/\\(.)/g, function (_, ch) {
            if (ch === "n") return "\n";
            if (ch === "r") return "\r";
            if (ch === "t") return "\t";
            return ch;
        });
    }

    function decodeModmask(mask) {
        const m = Number(mask) || 0;
        const mods = [];
        if (m & 64) mods.push("SUPER");
        if (m & 4)  mods.push("CTRL");
        if (m & 8)  mods.push("ALT");
        if (m & 1)  mods.push("SHIFT");
        if (m & 32) mods.push("MOD3");
        if (m & 128) mods.push("MOD5");
        return mods;
    }

    function canonicalModName(tok) {
        const u = String(tok || "").trim().toUpperCase();
        if (u === "SUPER" || u === "MOD4" || u === "META" || u === "WIN" || u === "LOGO") return "SUPER";
        if (u === "CTRL" || u === "CONTROL") return "CTRL";
        if (u === "ALT" || u === "MOD1") return "ALT";
        if (u === "SHIFT") return "SHIFT";
        if (u === "MOD3") return "MOD3";
        if (u === "MOD5") return "MOD5";
        return "";
    }

    function prettyKeyName(rawKey) {
        const k = String(rawKey || "").trim();
        if (!k) return "";
        const map = {
            "mouse:272": "LMB",
            "mouse:273": "RMB",
            "mouse:274": "MMB",
            "mouse_up": "ScrollUp",
            "mouse_down": "ScrollDown",
            "RETURN": "Return",
            "Return": "Return",
            "Escape": "Esc",
            "space": "Space",
            "Tab": "Tab",
            "BackSpace": "Backspace",
            "Delete": "Del",
            "Insert": "Ins",
            "Prior": "PgUp",
            "Next": "PgDn",
            "left": "Left",
            "right": "Right",
            "up": "Up",
            "down": "Down",
            "slash": "/",
            "backslash": "\\",
            "comma": ",",
            "period": ".",
            "semicolon": ";",
            "apostrophe": "'",
            "minus": "-",
            "equal": "=",
            "bracketleft": "[",
            "bracketright": "]",
            "grave": "`",
            "Caps_Lock": "CapsLock",
            "Num_Lock": "NumLock",
            "Super_L": "Super_L",
            "Super_R": "Super_R",
            "XF86AudioRaiseVolume": "Vol+",
            "XF86AudioLowerVolume": "Vol-",
            "XF86AudioMute": "Mute",
            "XF86AudioMicMute": "MicMute",
            "XF86MonBrightnessUp": "Bright+",
            "XF86MonBrightnessDown": "Bright-",
            "XF86AudioPlay": "Play",
            "XF86AudioPause": "Pause",
            "XF86AudioNext": "Next",
            "XF86AudioPrev": "Prev",
            "XF86AudioStop": "Stop",
            "XF86Display": "Display",
            "XF86ScreenSaver": "Lock",
            "XF86RFKill": "Airplane",
            "XF86TouchpadToggle": "Touchpad",
            "XF86TouchpadOn": "TouchpadOn",
            "XF86TouchpadOff": "TouchpadOff",
            "XF86Calculator": "Calc"
        };
        if (map[k] !== undefined) return map[k];
        if (k.indexOf("XF86") === 0) return k.slice(4);
        if (k.length === 1) return k.toUpperCase();
        return k;
    }

    function canonicalComboKey(mods, rawKey) {
        const order = ["SUPER", "CTRL", "ALT", "SHIFT", "MOD3", "MOD5"];
        const seen = ({});
        for (let i = 0; i < mods.length; i++) {
            const cm = canonicalModName(mods[i]);
            if (cm) seen[cm] = true;
        }
        const sorted = [];
        for (let i = 0; i < order.length; i++) {
            if (seen[order[i]]) sorted.push(order[i]);
        }
        const normKey = String(rawKey || "").trim().toUpperCase();
        if (normKey) sorted.push(normKey);
        return sorted.join("+");
    }

    function canonicalFromComboString(comboStr) {
        const parts = String(comboStr || "").split("+").map(s => s.trim()).filter(s => s.length > 0);
        const mods = [];
        let mainKey = "";
        for (let i = 0; i < parts.length; i++) {
            const cm = canonicalModName(parts[i]);
            if (cm) mods.push(cm);
            else mainKey = parts[i];
        }
        return canonicalComboKey(mods, mainKey);
    }

    function titleCaseWord(w) {
        const s = String(w || "").trim();
        if (!s) return "";
        return s.charAt(0).toUpperCase() + s.slice(1);
    }

    function deriveAppNameFromExec(argStr) {
        let s = String(argStr || "").trim();
        if (!s) return "";
        // Strip common launch wrappers and env prefixes
        s = s.replace(/^(?:env\s+)?(?:[A-Za-z_][A-Za-z0-9_]*=\S+\s+)+/, "");
        s = s.replace(/^(?:uwsm\s+app\s+--\s+|setsid\s+(?:-f\s+)?|nohup\s+|gtk-launch\s+|xdg-open\s+)/, "");
        // Unwrap simple `sh -c "..."` or `bash -c "..."`
        const shMatch = s.match(/^(?:\/usr\/bin\/|\/bin\/)?(?:ba)?sh\s+-[a-z]*c\s+["'](.+?)["']$/);
        if (shMatch) s = shMatch[1].trim();

        const tokens = s.split(/\s+/).filter(t => t.length > 0);
        if (tokens.length === 0) return "";
        let bin = tokens[0].replace(/^["']|["']$/g, "");
        const slash = bin.lastIndexOf("/");
        if (slash >= 0) bin = bin.slice(slash + 1);
        bin = bin.replace(/\.(?:sh|py|desktop|AppImage)$/i, "");
        if (!bin) return "";

        // Format hyphen/underscore-separated executable names into readable Title Case
        const words = bin.split(/[-_]+/).filter(w => w.length > 0).map(titleCaseWord);
        return words.join(" ");
    }

    function describeExecArg(argStr) {
        const raw = String(argStr || "").trim();
        const low = raw.toLowerCase();

        // Pure numeric IDs from Hyprland-Lua HL.Dispatcher(exec_cmd)
        if (/^\d+$/.test(raw)) {
            return { desc: "Run Bound Command", category: "Applications" };
        }

        // Media & Hardware commands
        if (/\b(wpctl|pactl|pamixer|amixer)\b/.test(low) || /\bosd\s+(volume|mic)/.test(low)) {
            if (low.indexOf("mic") >= 0 || low.indexOf("source") >= 0) return { desc: "Toggle Microphone", category: "Media & Hardware" };
            if (low.indexOf("mute") >= 0 || low.indexOf("toggle") >= 0) return { desc: "Mute / Unmute Volume", category: "Media & Hardware" };
            if (low.indexOf("up") >= 0 || low.indexOf("+") >= 0 || low.indexOf("raise") >= 0) return { desc: "Volume Up", category: "Media & Hardware" };
            if (low.indexOf("down") >= 0 || low.indexOf("-") >= 0 || low.indexOf("lower") >= 0) return { desc: "Volume Down", category: "Media & Hardware" };
            return { desc: "Audio Control", category: "Media & Hardware" };
        }
        if (/\b(brightnessctl|light|xbacklight)\b/.test(low) || /\bosd\s+brightness/.test(low)) {
            if (low.indexOf("up") >= 0 || low.indexOf("+") >= 0) return { desc: "Brightness Up", category: "Media & Hardware" };
            if (low.indexOf("down") >= 0 || low.indexOf("-") >= 0) return { desc: "Brightness Down", category: "Media & Hardware" };
            return { desc: "Brightness Control", category: "Media & Hardware" };
        }
        if (/\bplayerctl\b/.test(low)) {
            if (low.indexOf("next") >= 0) return { desc: "Next Media Track", category: "Media & Hardware" };
            if (low.indexOf("prev") >= 0) return { desc: "Previous Media Track", category: "Media & Hardware" };
            if (low.indexOf("play") >= 0 || low.indexOf("pause") >= 0) return { desc: "Play / Pause Media", category: "Media & Hardware" };
            return { desc: "Media Control", category: "Media & Hardware" };
        }
        if (/\bosd\s+(caps|num|checkcaps|checknum)/.test(low)) {
            return { desc: low.indexOf("caps") >= 0 ? "Caps Lock Indicator" : "Num Lock Indicator", category: "Media & Hardware" };
        }

        // Shell IPC commands (quickshell / qs ipc call <target> <method> [args])
        const ipcMatch = raw.match(/\b(?:quickshell|qs)\s+ipc\s+call\s+([A-Za-z0-9_-]+)\s+([A-Za-z0-9_-]+)(?:\s+(.+))?/i);
        if (ipcMatch) {
            const target = ipcMatch[1];
            const method = ipcMatch[2];
            const extra = (ipcMatch[3] || "").trim();
            if (target.toLowerCase() === "switcher") {
                return { desc: "Window Switcher (" + titleCaseWord(method) + ")", category: "Window Management" };
            }
            if (target.toLowerCase() === "osd" && method.toLowerCase() === "layout") {
                return { desc: "Layout Indicator" + (extra ? (": " + titleCaseWord(extra)) : ""), category: "Layout" };
            }
            const prettyTarget = titleCaseWord(target);
            const prettyMethod = method.replace(/([a-z])([A-Z])/g, "$1 $2");
            const desc = prettyTarget + ": " + titleCaseWord(prettyMethod) + (extra ? (" (" + extra + ")") : "");
            return { desc: desc, category: "Shell & Overlays" };
        }

        // Common desktop shell / screenshot / lock / launcher utilities
        if (/\b(hyprlock|swaylock|wlogout|rofi|wofi|fuzzel|walker|dunstctl|swaync-client|grim|slurp|hyprshot|hyprpicker|cliphist|hyprctl\s+reload)\b/.test(low)) {
            const name = deriveAppNameFromExec(raw);
            return { desc: name || raw, category: "Shell & Overlays" };
        }

        // Generic application launch
        const appName = deriveAppNameFromExec(raw);
        return {
            desc: appName ? ("Launch " + appName) : raw,
            category: "Applications"
        };
    }

    function describeKeyByHardwareName(rawKey) {
        const k = String(rawKey || "");
        const map = {
            "XF86AudioMute": "Mute / Unmute Volume",
            "XF86AudioRaiseVolume": "Volume Up",
            "XF86AudioLowerVolume": "Volume Down",
            "XF86AudioMicMute": "Mute / Unmute Microphone",
            "XF86MonBrightnessUp": "Brightness Up",
            "XF86MonBrightnessDown": "Brightness Down",
            "XF86AudioPlay": "Play / Pause Media",
            "XF86AudioPause": "Pause Media",
            "XF86AudioNext": "Next Media Track",
            "XF86AudioPrev": "Previous Media Track",
            "XF86AudioStop": "Stop Media",
            "XF86Display": "Display Mode Toggle",
            "XF86ScreenSaver": "Lock Screen",
            "XF86RFKill": "Toggle Airplane Mode",
            "XF86TouchpadToggle": "Toggle Touchpad",
            "XF86TouchpadOn": "Enable Touchpad",
            "XF86TouchpadOff": "Disable Touchpad",
            "Print": "Screenshot / Capture",
            "Caps_Lock": "Caps Lock Indicator",
            "Num_Lock": "Num Lock Indicator"
        };
        return map[k] || "";
    }

    function categorizeLiveBind(b) {
        const dispatcher = String(b.dispatcher || "").trim();
        const dispLow = dispatcher.toLowerCase();
        const arg = String(b.arg || "").trim();
        const key = String(b.key || "").trim();
        const descIn = String(b.description || "").trim();
        const isMouse = !!b.mouse || key.indexOf("mouse") === 0;

        // Hardware / media keys always belong to Media & Hardware unless overridden by description/custom
        const hwDesc = describeKeyByHardwareName(key);
        if (hwDesc) {
            return { desc: descIn || hwDesc, category: "Media & Hardware" };
        }

        // Standard Hyprland workspace dispatchers
        if (dispLow === "workspace" || dispLow === "focusworkspaceoncurrentmonitor") {
            return { desc: descIn || ("Switch to Workspace " + (arg || key)), category: "Workspaces" };
        }
        if (dispLow === "movetoworkspace" || dispLow === "movetoworkspacesilent") {
            return { desc: descIn || ("Move Window to Workspace " + (arg || key)), category: "Workspaces" };
        }
        if (dispLow === "togglespecialworkspace") {
            return { desc: descIn || ("Toggle Special Workspace" + (arg ? (" " + arg) : "")), category: "Workspaces" };
        }
        if (dispLow === "swapactiveworkspaces" || dispLow === "moveworkspacetomonitor" || dispLow === "renameworkspace") {
            return { desc: descIn || (titleCaseWord(dispatcher) + (arg ? (" " + arg) : "")), category: "Workspaces" };
        }

        // Hyprland-Lua workspace focus/move on digit keys
        if ((dispatcher === "HL.Dispatcher(focus)" || dispatcher === "HL.Dispatcher(move)") && /^[0-9]$/.test(key)) {
            const wsLabel = key === "0" ? "10" : key;
            const d = dispatcher === "HL.Dispatcher(focus)"
                ? ("Switch to Workspace " + wsLabel)
                : ("Move Window to Workspace " + wsLabel);
            return { desc: descIn || d, category: "Workspaces" };
        }

        // Layout dispatchers
        if (dispLow === "layoutmsg" || dispLow === "togglesplit" || dispLow === "swapsplit"
                || dispLow === "pseudo" || dispLow === "splitratio" || dispatcher === "HL.Dispatcher(layout)") {
            const lDesc = descIn || (arg && !/^\d+$/.test(arg) ? ("Layout: " + arg) : "Toggle / Cycle Layout");
            return { desc: lDesc, category: "Layout" };
        }

        // Window Management dispatchers
        const dirMap = { "l": "Left", "r": "Right", "u": "Up", "d": "Down", "left": "Left", "right": "Right", "up": "Up", "down": "Down" };
        if (dispLow === "killactive" || dispLow === "forcekillactive" || dispLow === "closewindow" || dispatcher === "HL.Dispatcher(close)") {
            return { desc: descIn || "Close Active Window", category: "Window Management" };
        }
        if (dispLow === "movefocus" || dispatcher === "HL.Dispatcher(focus)") {
            const d = dirMap[arg.toLowerCase()] || dirMap[key.toLowerCase()] || "";
            return { desc: descIn || ("Focus Window" + (d ? (" " + d) : "")), category: "Window Management" };
        }
        if (dispLow === "swapwindow" || dispatcher === "HL.Dispatcher(swap)") {
            const d = dirMap[arg.toLowerCase()] || dirMap[key.toLowerCase()] || "";
            return { desc: descIn || ("Swap Window" + (d ? (" " + d) : "")), category: "Window Management" };
        }
        if (dispLow === "movewindow" || dispatcher === "HL.Dispatcher(drag)" || (isMouse && dispLow.indexOf("move") >= 0)) {
            return { desc: descIn || (isMouse ? "Drag Window (Mouse)" : "Move Window"), category: "Window Management" };
        }
        if (dispLow === "resizewindow" || dispLow === "resizeactive" || dispLow === "resizewindowpixel" || dispatcher === "HL.Dispatcher(resize)") {
            return { desc: descIn || (isMouse ? "Resize Window (Mouse)" : "Resize Window"), category: "Window Management" };
        }
        if (dispLow === "togglefloating" || dispLow === "setfloating" || dispLow === "settiled") {
            return { desc: descIn || "Toggle Floating Window", category: "Window Management" };
        }
        if (dispLow === "fullscreen" || dispLow === "fullscreenstate") {
            return { desc: descIn || "Toggle Fullscreen", category: "Window Management" };
        }
        if (dispLow === "pin") return { desc: descIn || "Pin Floating Window", category: "Window Management" };
        if (dispLow === "centerwindow") return { desc: descIn || "Center Floating Window", category: "Window Management" };
        if (dispLow === "cyclenext" || dispLow === "swapnext" || dispLow === "bringactivetotop" || dispLow === "focusurgentorlast") {
            return { desc: descIn || "Cycle / Focus Window", category: "Window Management" };
        }
        if (dispLow.indexOf("group") >= 0) {
            return { desc: descIn || ("Window Group: " + dispatcher), category: "Window Management" };
        }
        if (dispLow === "submap") {
            return { desc: descIn || ("Switch Submap: " + (arg || "reset")), category: "Shell & Overlays" };
        }
        if (dispLow === "exit" || dispLow === "dpms" || dispLow === "forcerendererreload") {
            return { desc: descIn || ("Session: " + dispatcher), category: "Shell & Overlays" };
        }

        // Exec dispatchers
        if (dispLow === "exec" || dispLow === "execr" || dispatcher === "HL.Dispatcher(exec_cmd)") {
            const info = describeExecArg(arg);
            return { desc: descIn || info.desc, category: info.category };
        }

        // Lua function callbacks (`function: 0x...`)
        if (dispLow.indexOf("function:") === 0) {
            const cat = (b.release && b.non_consuming) ? "Shell & Overlays"
                      : (key === "mouse_up" || key === "mouse_down") ? "Workspaces"
                      : "Window Management";
            const label = descIn || ((b.release ? "Release Hook" : "Compositor Action") + " (" + prettyKeyName(key) + ")");
            return { desc: label, category: cat };
        }

        // Fallback
        const fallbackDesc = descIn || (dispatcher + (arg && !/^\d+$/.test(arg) ? (" " + arg) : ""));
        return { desc: fallbackDesc || prettyKeyName(key), category: "Applications" };
    }

    function parseCustomLua(rawText) {
        const lines = String(rawText || "").split(/\r?\n/);
        const customs = [];
        let lastComment = "";
        for (let i = 0; i < lines.length; i++) {
            const s = lines[i].trim();
            if (!s) {
                lastComment = "";
                continue;
            }
            if (s.indexOf("--") === 0) {
                const txt = s.replace(/^-+/, "").trim();
                if (txt && txt.indexOf("Auto-managed") !== 0 && txt.indexOf("Safe custom") !== 0) {
                    lastComment = txt;
                }
                continue;
            }
            const m = s.match(/^hl\.bind\(\s*"((?:[^"\\]|\\.)*)"\s*,\s*hl\.dsp\.exec_cmd\(\s*"((?:[^"\\]|\\.)*)"\s*\)\s*\)$/);
            if (m) {
                const combo = unescapeLua(m[1]).trim();
                const cmd = unescapeLua(m[2]).trim();
                customs.push({
                    combo: combo,
                    cmd: cmd,
                    desc: lastComment || cmd
                });
            }
            lastComment = "";
        }
        root.customBinds = customs;
        if (root._liveReady) rebuildBinds();
    }

    function rebuildBinds() {
        const live = Array.isArray(root._rawLiveBinds) ? root._rawLiveBinds : [];
        const customs = Array.isArray(root.customBinds) ? root.customBinds : [];

        // Map normalized combo -> custom entry
        const customByCanon = ({});
        for (let i = 0; i < customs.length; i++) {
            const c = customs[i];
            if (!c || !c.combo) continue;
            const ck = canonicalFromComboString(c.combo);
            if (ck) customByCanon[ck] = c;
        }

        // 1. Convert every live Hyprland bind into normalized structure
        const items = [];
        const matchedCustomKeys = ({});
        for (let i = 0; i < live.length; i++) {
            const b = live[i];
            if (!b) continue;
            const rawKey = String(b.key || "").trim();
            if (!rawKey && !b.keycode) continue;
            const keyStr = rawKey || ("code:" + b.keycode);
            const mods = decodeModmask(b.modmask);
            const prettyKey = prettyKeyName(keyStr);
            const keys = mods.concat(prettyKey ? [prettyKey] : []);
            const combo = keys.join(" + ");
            const submap = String(b.submap || "").trim();
            const isRelease = !!b.release;
            const isLocked = !!b.locked;
            const isMouse = !!b.mouse || keyStr.indexOf("mouse") === 0;
            const canonCombo = canonicalComboKey(mods, keyStr);
            const conflictKey = submap.toUpperCase() + "|" + canonCombo + "|" + (isRelease ? "R" : "P");

            const cust = (!submap && !isRelease) ? customByCanon[canonCombo] : null;
            let desc = "";
            let category = "";
            let raw = String(b.dispatcher || "") + (b.arg ? (" " + String(b.arg)) : "");
            let isCustom = false;

            if (cust) {
                isCustom = true;
                matchedCustomKeys[canonCombo] = true;
                desc = cust.desc || cust.cmd;
                raw = cust.cmd;
                category = "Custom";
            } else {
                const catInfo = categorizeLiveBind(b);
                desc = catInfo.desc;
                category = catInfo.category;
            }

            if (submap) {
                desc = "[" + submap + "] " + desc;
            }

            items.push({
                combo: combo,
                keys: keys,
                desc: desc,
                raw: raw,
                category: category,
                custom: isCustom,
                locked: isLocked,
                release: isRelease,
                mouse: isMouse,
                submap: submap,
                dispatcher: String(b.dispatcher || ""),
                arg: String(b.arg || ""),
                rawKey: keyStr,
                modmask: Number(b.modmask) || 0,
                conflictKey: conflictKey,
                conflict: false
            });
        }

        // Include any custom binds written to dshell-keybinds.lua that aren't in live binds yet
        for (let i = 0; i < customs.length; i++) {
            const c = customs[i];
            if (!c || !c.combo) continue;
            const ck = canonicalFromComboString(c.combo);
            if (!ck || matchedCustomKeys[ck]) continue;
            const keys = c.combo.split("+").map(s => s.trim()).filter(s => s.length > 0);
            items.push({
                combo: keys.join(" + "),
                keys: keys,
                desc: c.desc || c.cmd,
                raw: c.cmd,
                category: "Custom",
                custom: true,
                locked: false,
                release: false,
                mouse: false,
                submap: "",
                dispatcher: "exec",
                arg: c.cmd,
                rawKey: keys.length > 0 ? keys[keys.length - 1] : "",
                modmask: 0,
                conflictKey: "|" + ck + "|P",
                conflict: false
            });
        }

        // 2. Conflict detection on live binds sharing (submap, modmask+key, release)
        const counts = ({});
        for (let i = 0; i < items.length; i++) {
            const ck = items[i].conflictKey;
            counts[ck] = (counts[ck] || 0) + 1;
        }
        let conflicts = 0;
        for (let i = 0; i < items.length; i++) {
            const isC = (counts[items[i].conflictKey] || 0) > 1;
            items[i].conflict = isC;
            if (isC) conflicts++;
        }

        // 3. Collapse complete non-conflicting 1..0 workspace digit groups for clean readability
        const wsGroups = ({});
        for (let i = 0; i < items.length; i++) {
            const it = items[i];
            if (it.category === "Workspaces" && !it.conflict && !it.custom && !it.submap && /^[0-9]$/.test(it.rawKey)) {
                const gk = it.modmask + "|" + it.dispatcher;
                if (!wsGroups[gk]) wsGroups[gk] = [];
                wsGroups[gk].push(i);
            }
        }
        const collapsedIndices = ({});
        const collapsedEntries = [];
        const gKeys = Object.keys(wsGroups);
        for (let g = 0; g < gKeys.length; g++) {
            const idxs = wsGroups[gKeys[g]];
            if (idxs.length === 10) {
                const sample = items[idxs[0]];
                const mods = decodeModmask(sample.modmask);
                const keys = mods.concat(["1..0"]);
                const isMove = sample.dispatcher.toLowerCase().indexOf("move") >= 0;
                for (let k = 0; k < idxs.length; k++) collapsedIndices[idxs[k]] = true;
                collapsedEntries.push({
                    insertAt: idxs[0],
                    entry: {
                        combo: keys.join(" + "),
                        keys: keys,
                        desc: isMove ? "Move Window to Workspace 1–10" : "Switch to Workspace 1–10",
                        raw: (isMove ? "movetoworkspace" : "workspace") + " 1..10",
                        category: "Workspaces",
                        custom: false,
                        conflict: false,
                        locked: sample.locked,
                        release: sample.release,
                        mouse: false,
                        submap: "",
                        dispatcher: sample.dispatcher,
                        arg: "1..10"
                    }
                });
            }
        }

        const finalBinds = [];
        const insertMap = ({});
        for (let c = 0; c < collapsedEntries.length; c++) {
            insertMap[collapsedEntries[c].insertAt] = collapsedEntries[c].entry;
        }
        for (let i = 0; i < items.length; i++) {
            if (insertMap[i]) finalBinds.push(insertMap[i]);
            if (collapsedIndices[i]) continue;
            finalBinds.push(items[i]);
        }

        root.binds = finalBinds;
        root.conflictCount = conflicts;
        root.loaded = true;
    }

    function writeCustomBinds(list) {
        const lines = [
            "-- Auto-managed by Quickshell System Settings (dshell).",
            "-- Safe custom keybinds layer: conf/keymaps.lua is never modified."
        ];
        for (let i = 0; i < list.length; i++) {
            const b = list[i];
            if (!b || !b.combo || !b.cmd) continue;
            if (b.desc) lines.push("-- " + String(b.desc).replace(/[\r\n]+/g, " "));
            lines.push('hl.bind("' + escapeLua(b.combo) + '", hl.dsp.exec_cmd("' + escapeLua(b.cmd) + '"))');
        }
        const payload = lines.join("\n") + "\n";
        if (customWriteProc.running) {
            root._queuedPayload = payload;
            root._hasQueuedWrite = true;
            return;
        }
        root._writePayload = payload;
        customWriteProc.stdinEnabled = true;
        customWriteProc.running = true;
    }

    function addCustomBind(combo, cmd, desc) {
        const c = String(combo || "").trim();
        const a = String(cmd || "").trim();
        if (!c || !a) return false;
        const next = root.customBinds.slice();
        next.push({ combo: c, cmd: a, desc: String(desc || "").trim() || a });
        root.customBinds = next;
        writeCustomBinds(next);
        Notify.status("Added keybind: " + c);
        return true;
    }

    function removeCustomBind(idx) {
        if (idx < 0 || idx >= root.customBinds.length) return;
        const next = root.customBinds.slice();
        const removed = next.splice(idx, 1)[0];
        root.customBinds = next;
        writeCustomBinds(next);
        Notify.status("Removed keybind: " + (removed ? removed.combo : ""));
    }

    Process {
        id: customWriteProc
        command: ["python3", root.atomicWriteScript, root.customPath]
        stdinEnabled: true
        onStarted: {
            customWriteProc.write(root._writePayload);
            customWriteProc.stdinEnabled = false;
        }
        onExited: function (exitCode) {
            if (exitCode === 0) {
                Quickshell.execDetached(["hyprctl", "reload"]);
                refreshDelay.restart();
            } else {
                console.warn("Keybinds: atomic_write failed with exit", exitCode);
            }
            if (root._hasQueuedWrite) {
                root._hasQueuedWrite = false;
                root._writePayload = root._queuedPayload;
                root._queuedPayload = "";
                customWriteProc.stdinEnabled = true;
                customWriteProc.running = true;
            }
        }
    }

    Timer {
        id: refreshDelay
        interval: 350
        repeat: false
        onTriggered: root.refresh()
    }

    FileView {
        id: customFile
        path: root.customPath
        watchChanges: false
        printErrors: false
        onLoaded: root.parseCustomLua(text())
        onLoadFailed: {
            root.customBinds = [];
            if (root._liveReady) root.rebuildBinds();
        }
    }

    Process {
        id: bindsProc
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(String(text || "[]"));
                    root._rawLiveBinds = Array.isArray(arr) ? arr : [];
                    root._liveReady = true;
                    root.rebuildBinds();
                } catch (e) {
                    console.warn("Keybinds: failed to parse hyprctl binds -j:", e);
                }
            }
        }
    }
}
