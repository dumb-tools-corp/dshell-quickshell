.pragma library

// Pure JS helpers extracted from Launcher.qml:
//   - Fuzzy/substring scoring & StyledText highlighting
//   - Math expression parser/evaluator & unit conversion table
//   - Formatting helpers (numbers, byte sizes, image/doc detection)
//   - Smart Clipboard color swatch (#HEX / rgb()) & URL detection

const UNIT_TABLE = {
    length: { m: 1, meter: 1, meters: 1, km: 1000, cm: 0.01, mm: 0.001, mi: 1609.344, mile: 1609.344, miles: 1609.344,
              ft: 0.3048, foot: 0.3048, feet: 0.3048, "in": 0.0254, inch: 0.0254, inches: 0.0254, yd: 0.9144 },
    mass:   { kg: 1, g: 0.001, mg: 0.000001, lb: 0.45359237, lbs: 0.45359237, oz: 0.028349523125, t: 1000 },
    volume: { l: 1, ml: 0.001, gal: 3.785411784, qt: 0.946352946, pt: 0.473176473, cup: 0.2365882365, floz: 0.0295735295625 },
    data:   { b: 1, kb: 1000, mb: 1e6, gb: 1e9, tb: 1e12, kib: 1024, mib: 1048576, gib: 1073741824, tib: 1099511627776 },
    time:   { s: 1, sec: 1, min: 60, h: 3600, hr: 3600, d: 86400, day: 86400, days: 86400, wk: 604800, week: 604800 },
    speed:  { "m/s": 1, "km/h": 0.2777777778, kph: 0.2777777778, mph: 0.44704, kn: 0.5144444444 }
};

function scoreText(text, terms, fuzzy) {
    const lower = String(text).toLowerCase();
    let total = 0;
    const hits = [];
    for (let t = 0; t < terms.length; t++) {
        const q = terms[t];
        const i = lower.indexOf(q);
        if (i >= 0) {
            let s = 300 - Math.min(i, 60);
            if (lower === q) s = 1000;
            else if (i === 0) s = 700;
            else {
                const c = lower.charAt(i - 1);
                if (c === " " || c === "-" || c === "_" || c === "." || c === "/" || c === "(") s = 500;
            }
            total += s;
            for (let k = 0; k < q.length; k++) hits.push(i + k);
        } else if (fuzzy && q.length >= 2) {
            let pos = -1, gaps = 0, last = -2;
            const idx = [];
            for (let k = 0; k < q.length; k++) {
                const j = lower.indexOf(q.charAt(k), pos + 1);
                if (j < 0) return null;
                if (j !== last + 1) gaps++;
                idx.push(j);
                last = j;
                pos = j;
            }
            total += Math.max(20, 160 - gaps * 20);
            for (let k = 0; k < idx.length; k++) hits.push(idx[k]);
        } else {
            return null;
        }
    }
    return { s: terms.length > 0 ? total / terms.length : 0, hits: hits };
}

function esc(s) {
    return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
}

function highlight(text, hits, color) {
    const str = String(text);
    if (!hits || hits.length === 0) return esc(str);
    const set = {};
    for (let i = 0; i < hits.length; i++) set[hits[i]] = true;
    let out = "";
    let on = false;
    for (let i = 0; i < str.length; i++) {
        const h = set[i] === true;
        if (h && !on) { out += "<font color=\"" + color + "\"><b>"; on = true; }
        if (!h && on) { out += "</b></font>"; on = false; }
        out += esc(str.charAt(i));
    }
    if (on) out += "</b></font>";
    return out;
}

function fmtNum(v) {
    if (!isFinite(v)) return "∞";
    if (Math.abs(v) < 1e15 && Math.round(v) === v) return String(v);
    return String(parseFloat(v.toPrecision(12)));
}

function humanSize(b) {
    const u = ["B", "KB", "MB", "GB", "TB"];
    let i = 0;
    let v = b;
    while (v >= 1024 && i < u.length - 1) { v /= 1024; i++; }
    return (i === 0 ? String(v) : v.toFixed(1)) + " " + u[i];
}

function calcEval(src) {
    let s = String(src || "").toLowerCase().replace(/×/g, "*").replace(/÷/g, "/").replace(/\*\*/g, "^");
    // Natural percent phrasing: "20% of 150", "12.5% of (100+20)"
    s = s.replace(/(\d+(?:\.\d+)?|\([^()]+\))\s*%\s+of\s+/g, "(($1)/100)*");
    const toks = [];
    let i = 0;
    const isDigit = (c) => c >= "0" && c <= "9";
    const isHex = (c) => isDigit(c) || (c >= "a" && c <= "f");
    const isAlpha = (c) => c >= "a" && c <= "z";
    while (i < s.length) {
        const c = s.charAt(i);
        if (c === " ") { i++; continue; }
        if (c === "0" && i + 2 < s.length && (s.charAt(i + 1) === "x" || s.charAt(i + 1) === "b" || s.charAt(i + 1) === "o")) {
            const pfx = s.charAt(i + 1);
            let j = i + 2;
            if (pfx === "x") {
                while (j < s.length && (isHex(s.charAt(j)) || s.charAt(j) === "_")) j++;
            } else if (pfx === "b") {
                while (j < s.length && (s.charAt(j) === "0" || s.charAt(j) === "1" || s.charAt(j) === "_")) j++;
            } else {
                while (j < s.length && ((s.charAt(j) >= "0" && s.charAt(j) <= "7") || s.charAt(j) === "_")) j++;
            }
            const digits = s.slice(i + 2, j).replace(/_/g, "");
            if (digits.length === 0) return NaN;
            const radix = pfx === "x" ? 16 : (pfx === "b" ? 2 : 8);
            const v = parseInt(digits, radix);
            if (isNaN(v)) return NaN;
            toks.push({ t: "n", v: v });
            i = j;
            continue;
        }
        if (isDigit(c) || c === ".") {
            let j = i;
            while (j < s.length && (isDigit(s.charAt(j)) || s.charAt(j) === ".")) j++;
            if (s.charAt(j) === "e") {
                let k = j + 1;
                if (s.charAt(k) === "+" || s.charAt(k) === "-") k++;
                if (isDigit(s.charAt(k))) {
                    while (k < s.length && isDigit(s.charAt(k))) k++;
                    j = k;
                }
            }
            const v = parseFloat(s.slice(i, j));
            if (isNaN(v)) return NaN;
            toks.push({ t: "n", v: v });
            i = j;
            continue;
        }
        if (isAlpha(c)) {
            let j = i;
            while (j < s.length && (isAlpha(s.charAt(j)) || isDigit(s.charAt(j)) || s.charAt(j) === "_")) j++;
            toks.push({ t: "id", v: s.slice(i, j) });
            i = j;
            continue;
        }
        if ("+-*/^%(),".indexOf(c) >= 0) { toks.push({ t: "o", v: c }); i++; continue; }
        return NaN;
    }

    let p = 0;
    const isOp = (v) => p < toks.length && toks[p].t === "o" && toks[p].v === v;
    const startsOperand = (k) => {
        const t = toks[k];
        return !!t && (t.t === "n" || t.t === "id" || (t.t === "o" && (t.v === "(" || t.v === "-")));
    };
    function callFn(name, a) {
        const x = a[0];
        switch (name) {
        case "sqrt": return Math.sqrt(x);
        case "cbrt": return Math.cbrt(x);
        case "sin": return Math.sin(x);
        case "cos": return Math.cos(x);
        case "tan": return Math.tan(x);
        case "asin": return Math.asin(x);
        case "acos": return Math.acos(x);
        case "atan": return Math.atan(x);
        case "ln": return Math.log(x);
        case "log": return Math.log10(x);
        case "log2": return Math.log2(x);
        case "exp": return Math.exp(x);
        case "abs": return Math.abs(x);
        case "round": return Math.round(x);
        case "floor": return Math.floor(x);
        case "ceil": return Math.ceil(x);
        case "min": return Math.min.apply(null, a);
        case "max": return Math.max.apply(null, a);
        }
        throw new Error("fn");
    }
    function primary() {
        const t = toks[p++];
        if (!t) throw new Error("eof");
        if (t.t === "n") return t.v;
        if (t.t === "o" && t.v === "(") {
            const v = expr().v;
            if (!isOp(")")) throw new Error(")");
            p++;
            return v;
        }
        if (t.t === "id") {
            if (isOp("(")) {
                p++;
                const args = [];
                if (!isOp(")")) {
                    args.push(expr().v);
                    while (isOp(",")) { p++; args.push(expr().v); }
                }
                if (!isOp(")")) throw new Error(")");
                p++;
                return callFn(t.v, args);
            }
            if (t.v === "pi") return Math.PI;
            if (t.v === "e") return Math.E;
            if (t.v === "tau") return Math.PI * 2;
        }
        throw new Error("tok");
    }
    function postfix() {
        let v = primary();
        let pct = false;
        while (isOp("%") && !startsOperand(p + 1)) { p++; v = v / 100; pct = true; }
        return { v: v, pct: pct };
    }
    function power() {
        const b = postfix();
        if (isOp("^")) { p++; return { v: Math.pow(b.v, unary().v), pct: false }; }
        return b;
    }
    function unary() {
        if (isOp("-")) { p++; const r = unary(); return { v: -r.v, pct: r.pct }; }
        if (isOp("+")) { p++; return unary(); }
        return power();
    }
    function term() {
        let cur = unary();
        for (;;) {
            if (isOp("*") || isOp("/")) {
                const o = toks[p++].v;
                const r = unary();
                cur = { v: o === "*" ? cur.v * r.v : cur.v / r.v, pct: false };
            } else if (isOp("%") && startsOperand(p + 1)) {
                p++;
                const r = unary();
                cur = { v: cur.v % r.v, pct: false };
            } else break;
        }
        return cur;
    }
    function expr() {
        let cur = term();
        while (isOp("+") || isOp("-")) {
            const o = toks[p++].v;
            const r = term();
            if (r.pct) {
                cur = { v: o === "+" ? cur.v * (1 + r.v) : cur.v * (1 - r.v), pct: false };
            } else {
                cur = { v: o === "+" ? cur.v + r.v : cur.v - r.v, pct: false };
            }
        }
        return cur;
    }
    try {
        const res = expr();
        return p === toks.length ? res.v : NaN;
    } catch (e) {
        return NaN;
    }
}

function _parseBaseName(raw) {
    const s = String(raw || "").trim().toLowerCase();
    if (s === "hex" || s === "hexadecimal" || s === "16" || s === "base16") return 16;
    if (s === "bin" || s === "binary" || s === "2" || s === "base2") return 2;
    if (s === "oct" || s === "octal" || s === "8" || s === "base8") return 8;
    if (s === "dec" || s === "decimal" || s === "10" || s === "base10") return 10;
    return 0;
}

function _formatBaseVal(num, radix) {
    const neg = num < 0;
    const absVal = Math.abs(num);
    if (radix === 16) return (neg ? "-" : "") + "0x" + absVal.toString(16).toUpperCase();
    if (radix === 2) return (neg ? "-" : "") + "0b" + absVal.toString(2);
    if (radix === 8) return (neg ? "-" : "") + "0o" + absVal.toString(8);
    return String(num);
}

function convertBase(q) {
    const raw = String(q || "").trim();
    if (!raw) return null;

    // 1. Standalone prefixed literal: 0xff, 0b1010, 0o755
    const lit = /^(-?)0([xbo])([0-9a-f_]+)$/i.exec(raw);
    if (lit) {
        const sign = lit[1] === "-" ? -1 : 1;
        const kind = lit[2].toLowerCase();
        const digits = lit[3].replace(/_/g, "");
        if (!digits) return null;
        if (kind === "b" && !/^[01]+$/.test(digits)) return null;
        if (kind === "o" && !/^[0-7]+$/.test(digits)) return null;
        if (kind === "x" && !/^[0-9a-f]+$/i.test(digits)) return null;
        const radix = kind === "x" ? 16 : (kind === "b" ? 2 : 8);
        const val = sign * parseInt(digits, radix);
        if (!isFinite(val) || Math.abs(val) > Number.MAX_SAFE_INTEGER) return null;
        const dec = _formatBaseVal(val, 10);
        const hex = _formatBaseVal(val, 16);
        const bin = _formatBaseVal(val, 2);
        const oct = _formatBaseVal(val, 8);
        const srcFmt = _formatBaseVal(val, radix);
        return {
            title: srcFmt + " = " + dec,
            subtitle: "Hex: " + hex + " · Bin: " + bin + " · Oct: " + oct,
            resultText: dec,
            dec: dec,
            hex: hex,
            bin: bin,
            oct: oct
        };
    }

    // 2. Explicit conversion: "255 to hex", "0xff to bin", "755 oct to dec", "ff hex -> dec"
    const m = /^(-?(?:0[xbo])?[0-9a-f_]+)(?:\s+(hex|hexadecimal|bin|binary|oct|octal|dec|decimal))?\s+(?:to|in|as|->)\s+(hex|hexadecimal|bin|binary|oct|octal|dec|decimal|base16|base10|base8|base2)$/i.exec(raw);
    if (!m) return null;
    const token = m[1];
    const fromHint = _parseBaseName(m[2]);
    const toRadix = _parseBaseName(m[3]);
    if (!toRadix) return null;

    let neg = false;
    let body = token;
    if (body.charAt(0) === "-") { neg = true; body = body.slice(1); }
    let fromRadix = fromHint;
    if (/^0x/i.test(body)) { fromRadix = 16; body = body.slice(2); }
    else if (/^0b/i.test(body)) { fromRadix = 2; body = body.slice(2); }
    else if (/^0o/i.test(body)) { fromRadix = 8; body = body.slice(2); }
    else if (!fromRadix) { fromRadix = 10; }
    body = body.replace(/_/g, "");
    if (!body) return null;
    if (fromRadix === 2 && !/^[01]+$/.test(body)) return null;
    if (fromRadix === 8 && !/^[0-7]+$/.test(body)) return null;
    if (fromRadix === 10 && !/^[0-9]+$/.test(body)) return null;
    if (fromRadix === 16 && !/^[0-9a-f]+$/i.test(body)) return null;

    const val = (neg ? -1 : 1) * parseInt(body, fromRadix);
    if (!isFinite(val) || Math.abs(val) > Number.MAX_SAFE_INTEGER) return null;
    const dec = _formatBaseVal(val, 10);
    const hex = _formatBaseVal(val, 16);
    const bin = _formatBaseVal(val, 2);
    const oct = _formatBaseVal(val, 8);
    const outStr = _formatBaseVal(val, toRadix);
    const srcStr = _formatBaseVal(val, fromRadix);
    return {
        title: srcStr + " = " + outStr,
        subtitle: "Dec: " + dec + " · Hex: " + hex + " · Bin: " + bin + " · Oct: " + oct,
        resultText: outStr,
        dec: dec,
        hex: hex,
        bin: bin,
        oct: oct
    };
}

function convertUnit(q) {
    const m = /^(-?\d+(?:\.\d+)?)\s*([a-z°\/]+)\s+(?:to|in|as|->)\s+([a-z°\/]+)$/i.exec(String(q || "").trim());
    if (!m) return null;
    const val = parseFloat(m[1]);
    const a = m[2].toLowerCase().replace("°", "");
    const b = m[3].toLowerCase().replace("°", "");
    let out = null;
    const temps = { c: 1, f: 1, k: 1 };
    if (temps[a] && temps[b]) {
        let c = a === "c" ? val : (a === "f" ? (val - 32) * 5 / 9 : val - 273.15);
        out = b === "c" ? c : (b === "f" ? c * 9 / 5 + 32 : c + 273.15);
    } else {
        for (const cat in UNIT_TABLE) {
            const t = UNIT_TABLE[cat];
            if (t[a] !== undefined && t[b] !== undefined) { out = val * t[a] / t[b]; break; }
        }
    }
    if (out === null) return null;
    const txt = fmtNum(parseFloat(out.toPrecision(10)));
    return {
        title: fmtNum(val) + " " + m[2] + " = " + txt + " " + m[3],
        resultText: txt
    };
}

// Detects #RGB, #RRGGBB, #RRGGBBAA, rgb(r, g, b), rgba(r, g, b, a) -> "#RRGGBB" or ""
function detectColorHex(raw) {
    const s = String(raw || "").trim();
    if (s.length === 0 || s.length > 48) return "";
    const hexM = /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.exec(s);
    if (hexM) {
        const h = hexM[1];
        if (h.length === 3) {
            return ("#" + h[0] + h[0] + h[1] + h[1] + h[2] + h[2]).toUpperCase();
        }
        return ("#" + h.slice(0, 6)).toUpperCase();
    }
    const rgbM = /^rgba?\(\s*(\d{1,3})\s*[,\s]\s*(\d{1,3})\s*[,\s]\s*(\d{1,3})(?:\s*[,\/]\s*[\d.%]+)?\s*\)$/i.exec(s);
    if (rgbM) {
        const r = parseInt(rgbM[1], 10), g = parseInt(rgbM[2], 10), b = parseInt(rgbM[3], 10);
        if (r <= 255 && g <= 255 && b <= 255) {
            const p = n => n.toString(16).padStart(2, "0").toUpperCase();
            return "#" + p(r) + p(g) + p(b);
        }
    }
    return "";
}

// Detects clean single-line http(s):// URLs in clipboard text
function detectUrl(raw) {
    const s = String(raw || "").trim();
    if (s.length < 8 || s.length > 2048 || /\s/.test(s)) return "";
    if (/^https?:\/\/[^\s<>"']+$/i.test(s)) return s;
    return "";
}

function isImageName(name) {
    return /\.(png|jpe?g|gif|webp|bmp|svg|avif)$/i.test(String(name || ""));
}

function isRichDocName(p) {
    return /\.(pdf|ps|eps|docx|odt|pptx|odp|xlsx|ods|epub|rtf)$/i.test(String(p || ""));
}

const TERMINAL_CLASSES = ["ghostty", "kitty", "alacritty", "foot", "wezterm", "konsole", "tmux"];

function isTerminalClass(winClass) {
    const low = String(winClass || "").trim().toLowerCase();
    if (!low) return false;
    for (let i = 0; i < TERMINAL_CLASSES.length; i++) {
        const t = TERMINAL_CLASSES[i];
        if (low === t || low.indexOf("." + t) >= 0 || low.indexOf(t) === 0 || low.indexOf("-" + t) >= 0) {
            return true;
        }
    }
    return false;
}

var _brokenIcons = {};

function isBrokenIcon(url) {
    return !!_brokenIcons[String(url || "")];
}

function markBrokenIcon(url) {
    if (url) _brokenIcons[String(url)] = true;
}
