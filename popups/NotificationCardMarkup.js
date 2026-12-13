.pragma library

// Safe Notifications 2.0 markup sanitizer for NotificationCard.
// Supports <b>, <i>, <u>, <a href="http(s)://...">, and <br>; escapes all other tags.

function escapeTextSegment(seg) {
    const s = String(seg || "");
    // Decode standard XML entities first so pre-escaped app text does not double-escape,
    // then escape all HTML metacharacters and convert newlines to <br>.
    const decoded = s
        .replace(/&lt;/gi, "<")
        .replace(/&gt;/gi, ">")
        .replace(/&quot;/gi, "\"")
        .replace(/&apos;/gi, "'")
        .replace(/&amp;/gi, "&");
    return decoded
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;")
        .replace(/\r\n|\r|\n/g, "<br>");
}

function formatSafeMarkup(raw) {
    const src = String(raw || "");
    if (src.length === 0) return "";
    const tagRe = /<[^>]*>/g;
    let out = "";
    let lastIdx = 0;
    const stack = [];
    let m;

    while ((m = tagRe.exec(src)) !== null) {
        if (m.index > lastIdx) {
            out += escapeTextSegment(src.slice(lastIdx, m.index));
        }
        const token = m[0];
        lastIdx = m.index + token.length;

        if (/^<\s*br\s*\/?\s*>$/i.test(token)) {
            out += "<br>";
            continue;
        }

        const fmtMatch = token.match(/^<\s*(\/?)\s*(b|i|u)\s*>$/i);
        if (fmtMatch) {
            const isClose = fmtMatch[1] === "/";
            const tag = fmtMatch[2].toLowerCase();
            if (!isClose) {
                stack.push(tag);
                out += "<" + tag + ">";
            } else {
                const idx = stack.lastIndexOf(tag);
                if (idx >= 0) {
                    while (stack.length > idx) {
                        out += "</" + stack.pop() + ">";
                    }
                } else {
                    out += escapeTextSegment(token);
                }
            }
            continue;
        }

        const aOpen = token.match(/^<\s*a\s+[^>]*href\s*=\s*(?:"(https?:\/\/[^"<>]+)"|'(https?:\/\/[^'<>]+)')[^>]*>$/i);
        if (aOpen) {
            const hrefRaw = String(aOpen[1] || aOpen[2] || "").trim();
            const hrefSafe = hrefRaw
                .replace(/&amp;/gi, "&")
                .replace(/&/g, "&amp;")
                .replace(/"/g, "&quot;")
                .replace(/</g, "&lt;")
                .replace(/>/g, "&gt;");
            stack.push("a");
            out += "<a href=\"" + hrefSafe + "\">";
            continue;
        }

        if (/^<\s*\/\s*a\s*>$/i.test(token)) {
            const idx = stack.lastIndexOf("a");
            if (idx >= 0) {
                while (stack.length > idx) {
                    out += "</" + stack.pop() + ">";
                }
            } else {
                out += escapeTextSegment(token);
            }
            continue;
        }

        // Escape any non-whitelisted tag literally.
        out += escapeTextSegment(token);
    }

    if (lastIdx < src.length) {
        out += escapeTextSegment(src.slice(lastIdx));
    }

    while (stack.length > 0) {
        out += "</" + stack.pop() + ">";
    }
    return out;
}
