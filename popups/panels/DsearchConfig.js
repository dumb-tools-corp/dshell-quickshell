.pragma library

// Helpers for mirroring `dsearch config show` (TOML) into flat "section.key" values.

// Parses scalar `key = value` pairs; multi-line arrays are skipped.
function parseToml(text) {
    const out = ({});
    let section = "";
    const lines = String(text || "").split("\n");
    for (let i = 0; i < lines.length; i++) {
        const line = lines[i].trim();
        if (line.length === 0 || line.charAt(0) === "#") continue;
        const header = line.match(/^\[([^\]]+)\]$/);
        if (header) { section = header[1].trim(); continue; }
        const kv = line.match(/^([A-Za-z0-9_]+)\s*=\s*(.+)$/);
        if (!kv) continue;
        if (kv[2].charAt(0) === "[") {
            // Collect a (possibly multi-line) array of scalars.
            let body = kv[2];
            while (body.indexOf("]") < 0 && i + 1 < lines.length) body += " " + lines[++i].trim();
            const inner = body.slice(body.indexOf("[") + 1, body.lastIndexOf("]"));
            const items = [];
            const re = /"((?:[^"\\]|\\.)*)"|([^,\s]+)/g;
            let m;
            while ((m = re.exec(inner)) !== null) items.push(m[1] !== undefined ? m[1] : parseValue(m[2]));
            out[section.length > 0 ? section + "." + kv[1] : kv[1]] = items;
            continue;
        }
        out[section.length > 0 ? section + "." + kv[1] : kv[1]] = parseValue(kv[2].trim());
    }
    return out;
}

function parseValue(raw) {
    if (raw === "true") return true;
    if (raw === "false") return false;
    if (raw.charAt(0) === '"') return raw.replace(/^"|"$/g, "");
    const n = Number(raw);
    return isNaN(n) ? raw : n;
}

function clamp(value, min, max) {
    return Math.max(min, Math.min(max, value));
}

// Rounds to the step's precision to avoid float drift (e.g. 0.1 + 0.2).
function snap(value, step) {
    const decimals = (String(step).split(".")[1] || "").length;
    return Number(Number(value).toFixed(decimals));
}
