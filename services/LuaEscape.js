.pragma library

// Escapes a JS string for safe embedding inside either single-quoted ('...')
// or double-quoted ("...") Lua string literals.
function escapeLua(s) {
    return String(s === undefined || s === null ? "" : s)
        .replace(/\\/g, "\\\\")
        .replace(/'/g, "\\'")
        .replace(/"/g, "\\\"")
        .replace(/\r/g, "\\r")
        .replace(/\n/g, "\\n")
        .replace(/\t/g, "\\t");
}
