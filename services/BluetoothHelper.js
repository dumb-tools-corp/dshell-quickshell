.pragma library

// Pure helper functions for Bluetooth audio profile deduplication and curation.
// PipeWire/WirePlumber exposes multiple low-level BlueZ variants per headset
// (e.g. a2dp-sink + a2dp-sink-sbc, headset-head-unit + headset-head-unit-cvsd/msbc).
// This module collapses duplicates into at most 3 clear, user-facing choices:
//   1. Best Hi-Fi codec (LDAC / aptX HD / aptX LL / aptX / AAC / SBC-XQ)
//   2. Standard A2DP (SBC) when distinct from #1
//   3. Headset + Mic (HFP, preferring wideband mSBC)

function codecTagForProfile(name) {
    var n = String(name || "").toLowerCase();
    if (!n || n === "off") return "";
    if (n.indexOf("ldac") >= 0) return "LDAC";
    if (n.indexOf("aptx_hd") >= 0 || n.indexOf("aptx-hd") >= 0) return "aptX HD";
    if (n.indexOf("aptx_ll") >= 0 || n.indexOf("aptx-ll") >= 0) return "aptX LL";
    if (n.indexOf("aptx") >= 0) return "aptX";
    if (n.indexOf("aac") >= 0) return "AAC";
    if (n.indexOf("sbc_xq") >= 0 || n.indexOf("sbc-xq") >= 0) return "SBC-XQ";
    if (n.indexOf("a2dp-sink") === 0 || n.indexOf("a2dp_sink") === 0) return "SBC";
    if (n.indexOf("headset-head-unit") === 0 || n.indexOf("handsfree") >= 0 || n.indexOf("hfp") >= 0 || n.indexOf("hsp") >= 0) {
        return "HFP";
    }
    return "";
}

function _classifyProfile(name, desc) {
    var n = String(name || "").toLowerCase();
    var d = String(desc || "").trim();

    if (n.indexOf("a2dp-sink") === 0 || n.indexOf("a2dp_sink") === 0) {
        if (n.indexOf("ldac") >= 0) {
            return { key: "a2dp:ldac", group: "hifi", priority: 100, variantRank: 10, label: "Hi-Fi (LDAC)" };
        }
        if (n.indexOf("aptx_hd") >= 0 || n.indexOf("aptx-hd") >= 0) {
            return { key: "a2dp:aptx_hd", group: "hifi", priority: 90, variantRank: 10, label: "Hi-Fi (aptX HD)" };
        }
        if (n.indexOf("aptx_ll") >= 0 || n.indexOf("aptx-ll") >= 0) {
            return { key: "a2dp:aptx_ll", group: "hifi", priority: 85, variantRank: 10, label: "Hi-Fi (aptX LL)" };
        }
        if (n.indexOf("aptx") >= 0) {
            return { key: "a2dp:aptx", group: "hifi", priority: 80, variantRank: 10, label: "Hi-Fi (aptX)" };
        }
        if (n.indexOf("aac") >= 0) {
            return { key: "a2dp:aac", group: "hifi", priority: 70, variantRank: 10, label: "Hi-Fi (AAC)" };
        }
        if (n.indexOf("sbc_xq") >= 0 || n.indexOf("sbc-xq") >= 0) {
            return { key: "a2dp:sbc_xq", group: "hifi", priority: 60, variantRank: 10, label: "Hi-Fi (SBC-XQ)" };
        }
        // Plain SBC: prefer explicit a2dp-sink-sbc over generic alias a2dp-sink
        var sbcRank = n.indexOf("sbc") >= 0 ? 20 : 10;
        return { key: "a2dp:sbc", group: "standard", priority: 40, variantRank: sbcRank, label: "Standard (SBC)" };
    }

    if (n.indexOf("headset-head-unit") === 0 || n.indexOf("handsfree") >= 0 || n.indexOf("hfp") >= 0 || n.indexOf("hsp") >= 0) {
        // Prefer wideband mSBC over generic alias over narrowband CVSD
        var hfpRank = 15;
        if (n.indexOf("msbc") >= 0) hfpRank = 30;
        else if (n === "headset-head-unit") hfpRank = 20;
        else if (n.indexOf("cvsd") >= 0) hfpRank = 10;
        return { key: "hfp", group: "mic", priority: 20, variantRank: hfpRank, label: "Headset + Mic" };
    }

    return {
        key: "other:" + n,
        group: "other",
        priority: 10,
        variantRank: 10,
        label: d.length > 0 ? d : String(name || "")
    };
}

function friendlyProfileLabel(name, desc) {
    return _classifyProfile(name, desc).label;
}

function curateAudioProfiles(profList, activeProfile, maxCount) {
    var limit = Math.max(1, Number(maxCount) || 3);
    var activeName = String(activeProfile || "");
    if (!Array.isArray(profList) || profList.length === 0) return [];

    // Step 1: Collapse duplicate variants into semantic buckets.
    // Within a bucket, always prefer the currently active variant; otherwise the highest variantRank.
    var buckets = {};
    var bucketOrder = [];
    for (var i = 0; i < profList.length; i++) {
        var p = profList[i];
        if (!p || !p.name || p.name === "off" || p.available === false) continue;
        var pname = String(p.name);
        var info = _classifyProfile(pname, p.description);
        var isActive = (pname === activeName);
        var candidate = {
            value: pname,
            name: pname,
            label: info.label,
            codec: codecTagForProfile(pname),
            active: isActive,
            _key: info.key,
            _group: info.group,
            _priority: info.priority,
            _variantRank: info.variantRank
        };
        var existing = buckets[info.key];
        if (!existing) {
            buckets[info.key] = candidate;
            bucketOrder.push(info.key);
        } else if (candidate.active && !existing.active) {
            buckets[info.key] = candidate;
        } else if (!existing.active && candidate._variantRank > existing._variantRank) {
            buckets[info.key] = candidate;
        }
    }

    var all = [];
    for (var j = 0; j < bucketOrder.length; j++) {
        all.push(buckets[bucketOrder[j]]);
    }

    // If SBC is the only A2DP profile (no higher-quality Hi-Fi codec), label it clearly as Hi-Fi (SBC).
    var hasHifi = false;
    for (var h = 0; h < all.length; h++) {
        if (all[h]._group === "hifi") {
            hasHifi = true;
            break;
        }
    }
    if (!hasHifi) {
        for (var s = 0; s < all.length; s++) {
            if (all[s]._key === "a2dp:sbc") {
                all[s].label = "Hi-Fi (SBC)";
            }
        }
    }

    // Sort by semantic priority descending (best Hi-Fi -> Standard SBC -> Headset + Mic -> other)
    all.sort(function(a, b) {
        if (b._priority !== a._priority) return b._priority - a._priority;
        return a.label.localeCompare(b.label);
    });

    // Step 2: Select up to `limit` (default 3) profiles:
    //   - Always keep the currently active profile if present
    //   - Keep the best Hi-Fi codec, Headset + Mic (if available), and fill remaining with Standard SBC / next best
    var selected = [];
    var pickedKeys = {};
    function pick(item) {
        if (!item || pickedKeys[item._key] || selected.length >= limit) return;
        pickedKeys[item._key] = true;
        selected.push(item);
    }

    // 1. Best Hi-Fi
    for (var a = 0; a < all.length; a++) {
        if (all[a]._group === "hifi") {
            pick(all[a]);
            break;
        }
    }
    // 2. Currently active profile (if not already picked)
    for (var act = 0; act < all.length; act++) {
        if (all[act].active) {
            pick(all[act]);
            break;
        }
    }
    // 3. Headset + Mic
    for (var m = 0; m < all.length; m++) {
        if (all[m]._group === "mic") {
            pick(all[m]);
            break;
        }
    }
    // 4. Standard SBC
    for (var std = 0; std < all.length; std++) {
        if (all[std]._group === "standard") {
            pick(all[std]);
            break;
        }
    }
    // 5. Any remaining highest-priority profiles up to limit
    for (var r = 0; r < all.length && selected.length < limit; r++) {
        pick(all[r]);
    }

    // Restore clean display order: Hi-Fi -> Standard -> Headset + Mic -> other
    selected.sort(function(a, b) {
        if (b._priority !== a._priority) return b._priority - a._priority;
        return a.label.localeCompare(b.label);
    });

    var out = [];
    for (var k = 0; k < selected.length; k++) {
        out.push({
            value: selected[k].value,
            name: selected[k].name,
            label: selected[k].label,
            codec: selected[k].codec,
            active: selected[k].active
        });
    }
    return out;
}

function deviceIconName(devIcon, devName) {
    var icon = String(devIcon || "").trim().toLowerCase();
    var name = String(devName || "").trim().toLowerCase();

    // 1. Earbuds (BlueZ has no dedicated earbuds icon and reports them as headset/headphones)
    if (/\b(earbuds?|buds|airpods?|earpods?|freebuds|pods|tws|in-ear)\b/.test(name) ||
        /\bwf-\d/.test(name) || /\bnothing ear\b/.test(name)) {
        return "earbuds";
    }

    // 2. Speakers
    if (icon.indexOf("speaker") >= 0 ||
        /\b(speaker|soundbar|soundlink|boombox|homepod|sonos|megaboom|wonderboom|jbl|marshall)\b/.test(name)) {
        return "speaker";
    }

    // 3. Headphones & Headsets
    if (icon === "audio-headphones" ||
        /\b(headphones?|over-ear|on-ear|wh-\d|airpods max|beats|quietcomfort|momentum)\b/.test(name)) {
        return "headphones";
    }
    if (icon === "audio-headset" || /\b(headset)\b/.test(name)) {
        return "headset";
    }
    if (icon === "audio-card") {
        return "headphones";
    }

    // 4. Tablets (check before phones so "Galaxy Tab" doesn't match phone)
    if (icon === "tablet" || /\b(ipad|tablet|galaxy tab)\b/.test(name)) {
        return "tablet";
    }

    // 5. Phones
    if (icon === "phone" ||
        /\b(iphone|phone|pixel|oneplus|xiaomi|redmi|poco|galaxy s\d|galaxy a\d|galaxy z|huawei|oppo|vivo|realme|motorola|android)\b/.test(name)) {
        return "smartphone";
    }

    // 6. Watches & wearables
    if (icon.indexOf("watch") >= 0 ||
        /\b(watch|fitbit|garmin|amazfit|mi band|smartband|whoop)\b/.test(name)) {
        return "watch";
    }

    // 7. Input devices
    if (icon === "input-mouse" || /\b(mouse|mx master|mx anywhere|trackpad|trackball)\b/.test(name)) {
        return "mouse";
    }
    if (icon === "input-keyboard" || /\b(keyboard|keychron|hhkb|nuphy|mx keys)\b/.test(name)) {
        return "keyboard";
    }
    if (icon === "input-gaming" ||
        /\b(controller|gamepad|xbox|dualsense|dualshock|joy-con|8bitdo)\b/.test(name)) {
        return "gamepad-2";
    }

    // 8. TVs, Computers, Cars, Cameras, Printers
    if (icon.indexOf("tv") >= 0 || icon.indexOf("display") >= 0 ||
        /\b(tv|bravia|webos|chromecast|fire tv)\b/.test(name)) {
        return "tv";
    }
    if (icon === "computer" || /\b(macbook|thinkpad|laptop|desktop|imac|pc)\b/.test(name)) {
        return "laptop";
    }
    if (/\b(car|handsfree|honda|toyota|bmw|tesla|mazda|hyundai|kia|audi|mercedes|volkswagen)\b/.test(name)) {
        return "car";
    }
    if (icon.indexOf("camera") >= 0) {
        return "camera";
    }
    if (icon.indexOf("printer") >= 0) {
        return "printer";
    }

    return "bluetooth";
}
