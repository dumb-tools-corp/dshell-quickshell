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

function decodeHtmlEntities(raw) {
    const s = String(raw || "");
    return s.replace(/&(#x[0-9a-f]+|#\d+|amp|lt|gt|quot|#39|apos|nbsp|ndash|mdash|hellip|rsquo|lsquo|ldquo|rdquo);/gi, function (m, g) {
        const k = String(g).toLowerCase();
        if (k === "amp") return "&";
        if (k === "lt") return "<";
        if (k === "gt") return ">";
        if (k === "quot") return '"';
        if (k === "#39" || k === "apos") return "'";
        if (k === "nbsp") return " ";
        if (k === "ndash") return "–";
        if (k === "mdash") return "—";
        if (k === "hellip") return "…";
        if (k === "rsquo") return "’";
        if (k === "lsquo") return "‘";
        if (k === "ldquo") return "“";
        if (k === "rdquo") return "”";
        if (k.charAt(0) === "#") {
            const cp = k.charAt(1) === "x" ? parseInt(k.slice(2), 16) : parseInt(k.slice(1), 10);
            if (isFinite(cp) && cp > 0 && cp <= 0x10ffff) {
                try { return String.fromCodePoint(cp); } catch (e) { return m; }
            }
        }
        return m;
    });
}

function linkOrigin(url) {
    const m = /^(https?):\/\/([^\/?#]+)/i.exec(String(url || "").trim());
    if (!m) return "";
    const scheme = m[1].toLowerCase();
    let host = m[2];
    const at = host.lastIndexOf("@");
    if (at >= 0) host = host.slice(at + 1);
    return scheme + "://" + host;
}

function linkDomain(url) {
    const m = /^(?:https?):\/\/([^\/?#]+)/i.exec(String(url || "").trim());
    if (!m) return "";
    let host = m[1];
    const at = host.lastIndexOf("@");
    if (at >= 0) host = host.slice(at + 1);
    host = host.toLowerCase();
    if (host.indexOf("[") !== 0) {
        host = host.replace(/:(80|443)$/, "");
        if (host.indexOf("www.") === 0) host = host.slice(4);
    }
    return host;
}

// Reject localhost, private/link-local IPs, IPv6 literals, single-label intranet hostnames,
// and reserved local TLDs before auto-fetching link previews or sending domains to favicon services.
function isPublicWebHost(rawHost) {
    let h = String(rawHost || "").trim().toLowerCase();
    if (!h) return false;
    if (h.charAt(0) === "[" || h.indexOf(":") >= 0) {
        // Strip port on IPv4/hostname; reject IPv6 literals outright
        if (h.charAt(0) === "[") return false;
        const parts = h.split(":");
        if (parts.length > 2) return false;
        h = parts[0];
    }
    h = h.replace(/\.+$/, "");
    if (!h || h.indexOf(".") < 0) return false;
    if (h === "localhost" || /\.(local|localhost|internal|lan|home|arpa|localdomain|intranet|corp)$/.test(h)) {
        return false;
    }
    // Reject decimal/hex/octal/IPv4 literals (private, loopback, CGNAT, or raw IP)
    if (/^(\d{1,3}\.){3}\d{1,3}$/.test(h) || /^0x[0-9a-f]+$/.test(h) || /^\d+$/.test(h)) {
        return false;
    }
    return /^[a-z0-9.-]+$/.test(h);
}

function encodeFileUriPath(filePath) {
    return String(filePath || "").split("/").map(seg => encodeURIComponent(seg)).join("/");
}

function resolveLinkUrl(baseUrl, href) {
    const h = String(href || "").trim();
    if (h.length === 0) return "";
    if (/^(?:https?:|data:|blob:)/i.test(h)) return h;
    const origin = linkOrigin(baseUrl);
    if (origin.length === 0) return h;
    if (h.indexOf("//") === 0) return origin.split(":")[0] + ":" + h;
    if (h.charAt(0) === "/") return origin + h;
    return origin + "/" + h.replace(/^\.\//, "").replace(/^\//, "");
}

function _cleanLinkText(raw, maxLen) {
    let t = decodeHtmlEntities(String(raw || ""));
    t = t.replace(/<[^>]*>/g, " ");
    t = t.replace(/\s+/g, " ").trim();
    const lim = Number(maxLen) || 180;
    if (t.length > lim) t = t.slice(0, lim - 1).trim() + "…";
    return t;
}

function _parseHtmlAttrs(tag) {
    const out = {};
    const re = /([a-zA-Z_:][-a-zA-Z0-9_:.]*)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))/g;
    let m;
    while ((m = re.exec(String(tag || ""))) !== null) {
        const key = m[1].toLowerCase();
        const val = m[2] !== undefined ? m[2] : (m[3] !== undefined ? m[3] : m[4]);
        if (out[key] === undefined) out[key] = decodeHtmlEntities(val || "");
    }
    return out;
}

// Extract title / description / image / favicon from a page's HTML <head>.
function parseLinkMeta(html) {
    const src = String(html || "");
    const meta = { title: "", description: "", image: "", favicon: "", siteName: "" };
    const titleM = /<title\b[^>]*>([\s\S]*?)<\/title>/i.exec(src);
    if (titleM) meta.title = _cleanLinkText(titleM[1], 160);

    const metaTags = src.match(/<meta\b[^>]*>/gi) || [];
    for (let i = 0; i < metaTags.length; i++) {
        const a = _parseHtmlAttrs(metaTags[i]);
        const key = String(a.property || a.name || a.itemprop || "").toLowerCase();
        const val = String(a.content || "").trim();
        if (!val) continue;
        if (!meta.title && (key === "og:title" || key === "twitter:title")) meta.title = _cleanLinkText(val, 160);
        if (!meta.description && (key === "og:description" || key === "description" || key === "twitter:description")) {
            meta.description = _cleanLinkText(val, 240);
        }
        if (!meta.image && (key === "og:image" || key === "og:image:url" || key === "twitter:image" || key === "twitter:image:src")) {
            meta.image = val;
        }
        if (!meta.siteName && key === "og:site_name") meta.siteName = _cleanLinkText(val, 80);
    }

    const linkTags = src.match(/<link\b[^>]*>/gi) || [];
    for (let i = 0; i < linkTags.length; i++) {
        const a = _parseHtmlAttrs(linkTags[i]);
        const rel = String(a.rel || "").toLowerCase();
        const href = String(a.href || "").trim();
        if (!href || rel.indexOf("icon") < 0) continue;
        if (!meta.favicon || rel === "icon" || rel === "shortcut icon") {
            meta.favicon = href;
            if (rel === "icon" || rel === "shortcut icon") break;
        }
    }
    return meta;
}

function isImageName(name) {
    return /\.(png|jpe?g|gif|webp|bmp|svg|avif|tiff?)$/i.test(String(name || ""));
}

function isTranscodedImageName(name) {
    return /\.(webp|avif|tiff?)$/i.test(String(name || ""));
}

function isHtmlName(p) {
    return /\.(html?|xhtml)$/i.test(String(p || ""));
}

function isRichDocName(p) {
    return /\.(pdf|ps|eps|docx|odt|pptx|odp|xlsx|ods|odg|odf|epub|rtf|scrvn|xopp|excalidraw|rnote|svgz|html?|xhtml)$/i.test(String(p || ""));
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

const FILE_FORMAT_TABLE = {
    pdf:      { icon: "x-office-document",      fb: "",                      glyph: "file-text" },
    md:       { icon: "text-x-markdown",        fb: "text-x-generic",        glyph: "file-text" },
    markdown: { icon: "text-x-markdown",        fb: "text-x-generic",        glyph: "file-text" },
    rst:      { icon: "text-x-generic",         fb: "",                      glyph: "file-text" },
    org:      { icon: "text-x-generic",         fb: "",                      glyph: "file-text" },
    tex:      { icon: "text-x-tex",             fb: "text-x-generic",        glyph: "file-text" },
    typ:      { icon: "text-x-generic",         fb: "",                      glyph: "file-text" },
    txt:      { icon: "text-x-generic",         fb: "",                      glyph: "file-text" },
    log:      { icon: "text-x-log",             fb: "text-x-generic",        glyph: "file-text" },
    doc:      { icon: "x-office-document",      fb: "",                      glyph: "file-text" },
    docx:     { icon: "x-office-document",      fb: "",                      glyph: "file-text" },
    odt:      { icon: "x-office-document",      fb: "",                      glyph: "file-text" },
    rtf:      { icon: "x-office-document",      fb: "",                      glyph: "file-text" },
    epub:     { icon: "application-epub+zip",   fb: "x-office-document",     glyph: "book-open" },
    xls:      { icon: "x-office-spreadsheet",   fb: "",                      glyph: "file-spreadsheet" },
    xlsx:     { icon: "x-office-spreadsheet",   fb: "",                      glyph: "file-spreadsheet" },
    ods:      { icon: "x-office-spreadsheet",   fb: "",                      glyph: "file-spreadsheet" },
    csv:      { icon: "text-csv",               fb: "x-office-spreadsheet",  glyph: "file-spreadsheet" },
    tsv:      { icon: "text-csv",               fb: "x-office-spreadsheet",  glyph: "file-spreadsheet" },
    ppt:      { icon: "x-office-presentation",  fb: "",                      glyph: "presentation" },
    pptx:     { icon: "x-office-presentation",  fb: "",                      glyph: "presentation" },
    odp:      { icon: "x-office-presentation",  fb: "",                      glyph: "presentation" },
    odg:      { icon: "x-office-drawing",       fb: "x-office-document",     glyph: "pen-tool" },
    odf:      { icon: "x-office-document",      fb: "",                      glyph: "file-text" },
    scrvn:    { icon: "accessories-text-editor", fb: "x-office-document",    glyph: "pen-tool" },
    xopp:     { icon: "accessories-text-editor", fb: "x-office-document",    glyph: "pen-tool" },
    rnote:    { icon: "accessories-text-editor", fb: "x-office-document",    glyph: "pen-tool" },
    svgz:     { icon: "image-x-generic",        fb: "x-office-drawing",      glyph: "pen-tool" },
    mp4:      { icon: "video-x-generic",        fb: "",                      glyph: "file-video" },
    mkv:      { icon: "video-x-generic",        fb: "",                      glyph: "file-video" },
    webm:     { icon: "video-x-generic",        fb: "",                      glyph: "file-video" },
    mov:      { icon: "video-x-generic",        fb: "",                      glyph: "file-video" },
    avi:      { icon: "video-x-generic",        fb: "",                      glyph: "file-video" },
    mp3:      { icon: "audio-x-generic",        fb: "",                      glyph: "file-audio" },
    flac:     { icon: "audio-x-generic",        fb: "",                      glyph: "file-audio" },
    wav:      { icon: "audio-x-generic",        fb: "",                      glyph: "file-audio" },
    ogg:      { icon: "audio-x-generic",        fb: "",                      glyph: "file-audio" },
    m4a:      { icon: "audio-x-generic",        fb: "",                      glyph: "file-audio" },
    opus:     { icon: "audio-x-generic",        fb: "",                      glyph: "file-audio" },
    zip:      { icon: "package-x-generic",      fb: "",                      glyph: "file-archive" },
    tar:      { icon: "package-x-generic",      fb: "",                      glyph: "file-archive" },
    gz:       { icon: "package-x-generic",      fb: "",                      glyph: "file-archive" },
    xz:       { icon: "package-x-generic",      fb: "",                      glyph: "file-archive" },
    zst:      { icon: "package-x-generic",      fb: "",                      glyph: "file-archive" },
    tgz:      { icon: "package-x-generic",      fb: "",                      glyph: "file-archive" },
    bz2:      { icon: "package-x-generic",      fb: "",                      glyph: "file-archive" },
    "7z":     { icon: "package-x-generic",      fb: "",                      glyph: "file-archive" },
    rar:      { icon: "package-x-generic",      fb: "",                      glyph: "file-archive" },
    iso:      { icon: "application-x-cd-image", fb: "package-x-generic",     glyph: "disc-album" },
    py:       { icon: "text-x-python",          fb: "text-x-script",         glyph: "file-code" },
    ipynb:    { icon: "text-x-python",          fb: "text-x-script",         glyph: "file-code" },
    rs:       { icon: "text-x-rust",            fb: "text-x-source",         glyph: "file-code" },
    c:        { icon: "text-x-csrc",            fb: "",                      glyph: "file-code" },
    h:        { icon: "text-x-chdr",            fb: "",                      glyph: "file-code" },
    cpp:      { icon: "text-x-c++src",          fb: "",                      glyph: "file-code" },
    hpp:      { icon: "text-x-c++hdr",          fb: "",                      glyph: "file-code" },
    js:       { icon: "text-x-javascript",      fb: "text-x-script",         glyph: "file-code" },
    jsx:      { icon: "text-x-javascript",      fb: "text-x-script",         glyph: "file-code" },
    ts:       { icon: "text-x-typescript",      fb: "text-x-script",         glyph: "file-code" },
    tsx:      { icon: "text-x-typescript",      fb: "text-x-script",         glyph: "file-code" },
    qml:      { icon: "text-x-qml",             fb: "text-x-script",         glyph: "file-code" },
    sh:       { icon: "text-x-script",          fb: "",                      glyph: "file-terminal" },
    fish:     { icon: "text-x-script",          fb: "",                      glyph: "file-terminal" },
    zsh:      { icon: "text-x-script",          fb: "",                      glyph: "file-terminal" },
    bash:     { icon: "text-x-script",          fb: "",                      glyph: "file-terminal" },
    html:     { icon: "text-html",              fb: "",                      glyph: "globe" },
    htm:      { icon: "text-html",              fb: "",                      glyph: "globe" },
    css:      { icon: "text-css",               fb: "",                      glyph: "file-code" },
    scss:     { icon: "text-css",               fb: "",                      glyph: "file-code" },
    json:     { icon: "application-json",       fb: "text-x-generic",        glyph: "file-json" },
    toml:     { icon: "text-x-generic",         fb: "",                      glyph: "file-json" },
    yaml:     { icon: "application-x-yaml",     fb: "text-x-generic",        glyph: "file-json" },
    yml:      { icon: "application-x-yaml",     fb: "text-x-generic",        glyph: "file-json" },
    xml:      { icon: "application-xml",        fb: "text-x-generic",        glyph: "file-code" },
    cur:      { icon: "application-x-theme",    fb: "",                      glyph: "palette" },
    ani:      { icon: "application-x-theme",    fb: "",                      glyph: "palette" }
};

function fileFormatInfo(name, isDir, fullPath) {
    if (isDir) {
        return { icon: "folder", iconFb: "inode-directory", glyph: "folder", fmtBadge: "Folder" };
    }
    const dot = name.lastIndexOf(".");
    const ext = dot > 0 ? name.slice(dot + 1).toLowerCase() : "";
    if (isImageName(name)) {
        return { icon: fullPath, iconFb: "image-x-generic", glyph: "file-image", fmtBadge: ext.toUpperCase() };
    }
    const entry = FILE_FORMAT_TABLE[ext];
    if (entry) {
        return {
            icon: entry.icon,
            iconFb: entry.fb,
            glyph: entry.glyph,
            fmtBadge: ext ? ext.toUpperCase() : ""
        };
    }
    return {
        icon: "text-x-generic",
        iconFb: "",
        glyph: "file",
        fmtBadge: ext ? ext.toUpperCase() : ""
    };
}

function isFilePathAllowed(filePath, excl, allow) {
    const p = String(filePath || "");
    if (!p) return true;
    const slash = p.lastIndexOf("/");
    const name = (slash >= 0 ? p.slice(slash + 1) : p).toLowerCase();
    const dot = name.lastIndexOf(".");
    const ext = (dot > 0 && dot < name.length - 1) ? name.slice(dot + 1) : "";

    if (Array.isArray(excl) && excl.length > 0 && ext.length > 0) {
        for (let i = 0; i < excl.length; i++) {
            if (String(excl[i] || "").toLowerCase().replace(/^\.+/, "") === ext) return false;
        }
    }
    if (Array.isArray(allow) && allow.length > 0) {
        if (!ext) return false;
        for (let j = 0; j < allow.length; j++) {
            if (String(allow[j] || "").toLowerCase().replace(/^\.+/, "") === ext) return true;
        }
        return false;
    }
    return true;
}

const SEARCH_TYPE_TOKENS = {
    notes:       ["scrvn", "xopp", "excalidraw", "rnote", "svgz"],
    note:        ["scrvn", "xopp", "excalidraw", "rnote", "svgz"],
    handwriting: ["scrvn", "xopp", "excalidraw", "rnote", "svgz"],
    doc:         ["pdf", "md", "markdown", "txt", "docx", "pptx", "xlsx", "odt", "ods", "odp", "odg", "odf", "rtf", "org", "rst", "tex", "epub", "csv", "scrvn", "xopp", "excalidraw", "rnote", "svgz"],
    docs:        ["pdf", "md", "markdown", "txt", "docx", "pptx", "xlsx", "odt", "ods", "odp", "odg", "odf", "rtf", "org", "rst", "tex", "epub", "csv", "scrvn", "xopp", "excalidraw", "rnote", "svgz"],
    document:    ["pdf", "md", "markdown", "txt", "docx", "pptx", "xlsx", "odt", "ods", "odp", "odg", "odf", "rtf", "org", "rst", "tex", "epub", "csv", "scrvn", "xopp", "excalidraw", "rnote", "svgz"],
    office:      ["docx", "pptx", "xlsx", "odt", "ods", "odp", "odg", "odf"],
    ebook:       ["epub"],
    book:        ["epub"],
    books:       ["epub"],
    slides:      ["pptx", "odp"],
    slide:       ["pptx", "odp"],
    presentation:["pptx", "odp"],
    image:       ["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg", "avif", "tiff", "tif"],
    img:         ["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg", "avif", "tiff", "tif"],
    images:      ["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg", "avif", "tiff", "tif"],
    code:        ["rs", "py", "js", "mjs", "cjs", "ts", "tsx", "jsx", "c", "h", "cc", "cpp", "hpp", "go", "java", "kt", "rb", "php", "sh", "bash", "zsh", "fish", "toml", "yaml", "yml", "json", "html", "css", "scss", "sql", "nix", "lua", "zig", "swift"]
};

function matchesTypeToken(path, tok) {
    if (tok === "file") return true;
    const dot = String(path || "").lastIndexOf(".");
    const ext = dot >= 0 ? String(path).slice(dot + 1).toLowerCase() : "";
    const group = SEARCH_TYPE_TOKENS[tok];
    return group ? group.indexOf(ext) >= 0 : ext === tok;
}

function parseSearchTypeFilters(terms) {
    const typeFilters = [];
    const textTerms = [];
    for (let i = 0; i < terms.length; i++) {
        const raw = String(terms[i] || "");
        const m = /^(?:type|filetype|ext):(.+)$/i.exec(raw);
        if (m) {
            const parts = m[1].split(",");
            for (let j = 0; j < parts.length; j++) {
                const clean = parts[j].trim().replace(/^\.+/, "").toLowerCase();
                if (clean.length > 0 && typeFilters.indexOf(clean) < 0) typeFilters.push(clean);
            }
        } else if (!/^(?:source|in|after):/i.test(raw)) {
            textTerms.push(raw);
        }
    }
    return { typeFilters: typeFilters, textTerms: textTerms };
}

function fillCmd(tpl, vars) {
    return tpl.map(a => String(a).replace(/\{(file|page|line|find)\}/g, (_m, k) => String(vars[k])));
}

function buildJumpSpawnCmd(pathStr, jump, pdfViewerCmd, editorCmd, editorInTerminal, wrapTerminalFn) {
    const low = String(pathStr || "").toLowerCase();
    if (jump && jump.page && low.endsWith(".pdf")) {
        const vars = { file: pathStr, page: jump.page, line: jump.line || 1, find: jump.needle };
        if (Array.isArray(pdfViewerCmd) && pdfViewerCmd.length > 0) return fillCmd(pdfViewerCmd, vars);
        const encodedUri = "file://" + encodeFileUriPath(pathStr) + "#page=" + encodeURIComponent(String(jump.page));
        return [
            "sh", "-c",
            'f="$1"; pg="$2"; n="$3"; uri="$4"; ' +
            'd=$(xdg-mime query default application/pdf 2>/dev/null); ' +
            'case "$d" in ' +
            '*zathura*) exec zathura -P "$pg" -f "$n" -- "$f" ;; ' +
            '*okular*) exec okular --page "$pg" --find "$n" -- "$f" ;; ' +
            '*Evince*|*evince*) exec evince --page-index="$pg" --find="$n" -- "$f" ;; ' +
            '*xournalpp*) exec xournalpp --page="$pg" -- "$f" ;; ' +
            '*mupdf*) exec mupdf "$f" "$pg" ;; ' +
            '*helium*|*firefox*|*chrom*|*brave*|*vivaldi*|*zen*|*librewolf*|*edge*) ' +
            '  command -v gtk-launch >/dev/null 2>&1 && exec gtk-launch "$d" "$uri" ;; ' +
            'esac; ' +
            'if command -v gio >/dev/null 2>&1; then exec gio open -- "$f"; else exec xdg-open "$f"; fi',
            "_", pathStr, String(jump.page), jump.needle, encodedUri
        ];
    }
    if (jump && jump.page && low.endsWith(".xopp")) {
        return [
            "sh", "-c",
            'd=$(xdg-mime query default application/x-xopp 2>/dev/null); ' +
            'case "$d" in *xournalpp*) exec xournalpp --page="$2" -- "$1" ;; esac; ' +
            'if command -v gio >/dev/null 2>&1; then exec gio open -- "$1"; else exec xdg-open "$1"; fi',
            "_", pathStr, String(jump.page)
        ];
    }
    if (jump && jump.line) {
        const cmd = fillCmd(editorCmd, { file: pathStr, page: 1, line: jump.line, find: jump.needle });
        return editorInTerminal ? wrapTerminalFn(cmd) : cmd;
    }
    return null;
}
