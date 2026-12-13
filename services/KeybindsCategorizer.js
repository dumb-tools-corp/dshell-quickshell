.pragma library

// Pure key-name prettification, exec-command description, and live Hyprland keybind categorization.

var PRETTY_KEY_MAP = {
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

var HARDWARE_KEY_DESC = {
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

function prettyKeyName(rawKey) {
    var k = String(rawKey || "").trim();
    if (!k) return "";
    if (PRETTY_KEY_MAP[k] !== undefined) return PRETTY_KEY_MAP[k];
    if (k.indexOf("XF86") === 0) return k.slice(4);
    if (k.length === 1) return k.toUpperCase();
    return k;
}

function titleCaseWord(w) {
    var s = String(w || "").trim();
    if (!s) return "";
    return s.charAt(0).toUpperCase() + s.slice(1);
}

function deriveAppNameFromExec(argStr) {
    var s = String(argStr || "").trim();
    if (!s) return "";
    s = s.replace(/^(?:env\s+)?(?:[A-Za-z_][A-Za-z0-9_]*=\S+\s+)+/, "");
    s = s.replace(/^(?:uwsm\s+app\s+--\s+|setsid\s+(?:-f\s+)?|nohup\s+|gtk-launch\s+|xdg-open\s+)/, "");
    var shMatch = s.match(/^(?:\/usr\/bin\/|\/bin\/)?(?:ba)?sh\s+-[a-z]*c\s+["'](.+?)["']$/);
    if (shMatch) s = shMatch[1].trim();

    var tokens = s.split(/\s+/).filter(function (t) { return t.length > 0; });
    if (tokens.length === 0) return "";
    var bin = tokens[0].replace(/^["']|["']$/g, "");
    var slash = bin.lastIndexOf("/");
    if (slash >= 0) bin = bin.slice(slash + 1);
    bin = bin.replace(/\.(?:sh|py|desktop|AppImage)$/i, "");
    if (!bin) return "";

    var words = bin.split(/[-_]+/).filter(function (w) { return w.length > 0; }).map(titleCaseWord);
    return words.join(" ");
}

function describeExecArg(argStr) {
    var raw = String(argStr || "").trim();
    var low = raw.toLowerCase();

    if (/^\d+$/.test(raw)) {
        return { desc: "Run Bound Command", category: "Applications" };
    }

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

    var ipcMatch = raw.match(/\b(?:quickshell|qs)\s+ipc\s+call\s+([A-Za-z0-9_-]+)\s+([A-Za-z0-9_-]+)(?:\s+(.+))?/i);
    if (ipcMatch) {
        var target = ipcMatch[1];
        var method = ipcMatch[2];
        var extra = (ipcMatch[3] || "").trim();
        if (target.toLowerCase() === "switcher") {
            return { desc: "Window Switcher (" + titleCaseWord(method) + ")", category: "Window Management" };
        }
        if (target.toLowerCase() === "osd" && method.toLowerCase() === "layout") {
            return { desc: "Layout Indicator" + (extra ? (": " + titleCaseWord(extra)) : ""), category: "Layout" };
        }
        var prettyTarget = titleCaseWord(target);
        var prettyMethod = method.replace(/([a-z])([A-Z])/g, "$1 $2");
        var desc = prettyTarget + ": " + titleCaseWord(prettyMethod) + (extra ? (" (" + extra + ")") : "");
        return { desc: desc, category: "Shell & Overlays" };
    }

    if (/\b(hyprlock|swaylock|wlogout|rofi|wofi|fuzzel|walker|dunstctl|swaync-client|grim|slurp|hyprshot|hyprpicker|cliphist|hyprctl\s+reload)\b/.test(low)) {
        var name = deriveAppNameFromExec(raw);
        return { desc: name || raw, category: "Shell & Overlays" };
    }

    var appName = deriveAppNameFromExec(raw);
    return {
        desc: appName ? ("Launch " + appName) : raw,
        category: "Applications"
    };
}

function describeKeyByHardwareName(rawKey) {
    return HARDWARE_KEY_DESC[String(rawKey || "")] || "";
}

function categorizeLiveBind(b) {
    var dispatcher = String(b.dispatcher || "").trim();
    var dispLow = dispatcher.toLowerCase();
    var arg = String(b.arg || "").trim();
    var key = String(b.key || "").trim();
    var descIn = String(b.description || "").trim();
    var isMouse = !!b.mouse || key.indexOf("mouse") === 0;

    var hwDesc = describeKeyByHardwareName(key);
    if (hwDesc) {
        return { desc: descIn || hwDesc, category: "Media & Hardware" };
    }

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

    if ((dispatcher === "HL.Dispatcher(focus)" || dispatcher === "HL.Dispatcher(move)") && /^[0-9]$/.test(key)) {
        var wsLabel = key === "0" ? "10" : key;
        var wsDesc = dispatcher === "HL.Dispatcher(focus)"
            ? ("Switch to Workspace " + wsLabel)
            : ("Move Window to Workspace " + wsLabel);
        return { desc: descIn || wsDesc, category: "Workspaces" };
    }

    if (dispLow === "layoutmsg" || dispLow === "togglesplit" || dispLow === "swapsplit"
            || dispLow === "pseudo" || dispLow === "splitratio" || dispatcher === "HL.Dispatcher(layout)") {
        var lDesc = descIn || (arg && !/^\d+$/.test(arg) ? ("Layout: " + arg) : "Toggle / Cycle Layout");
        return { desc: lDesc, category: "Layout" };
    }

    var dirMap = { "l": "Left", "r": "Right", "u": "Up", "d": "Down", "left": "Left", "right": "Right", "up": "Up", "down": "Down" };
    if (dispLow === "killactive" || dispLow === "forcekillactive" || dispLow === "closewindow" || dispatcher === "HL.Dispatcher(close)") {
        return { desc: descIn || "Close Active Window", category: "Window Management" };
    }
    if (dispLow === "movefocus" || dispatcher === "HL.Dispatcher(focus)") {
        var df = dirMap[arg.toLowerCase()] || dirMap[key.toLowerCase()] || "";
        return { desc: descIn || ("Focus Window" + (df ? (" " + df) : "")), category: "Window Management" };
    }
    if (dispLow === "swapwindow" || dispatcher === "HL.Dispatcher(swap)") {
        var ds = dirMap[arg.toLowerCase()] || dirMap[key.toLowerCase()] || "";
        return { desc: descIn || ("Swap Window" + (ds ? (" " + ds) : "")), category: "Window Management" };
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

    if (dispLow === "exec" || dispLow === "execr" || dispatcher === "HL.Dispatcher(exec_cmd)") {
        var info = describeExecArg(arg);
        return { desc: descIn || info.desc, category: info.category };
    }

    if (dispLow.indexOf("function:") === 0) {
        var cat = (b.release && b.non_consuming) ? "Shell & Overlays"
                : (key === "mouse_up" || key === "mouse_down") ? "Workspaces"
                : "Window Management";
        var label = descIn || ((b.release ? "Release Hook" : "Compositor Action") + " (" + prettyKeyName(key) + ")");
        return { desc: label, category: cat };
    }

    var fallbackDesc = descIn || (dispatcher + (arg && !/^\d+$/.test(arg) ? (" " + arg) : ""));
    return { desc: fallbackDesc || prettyKeyName(key), category: "Applications" };
}
