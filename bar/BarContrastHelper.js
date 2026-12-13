.pragma library

// Pure WCAG contrast & dynamic bar opacity math for Bar.qml.

function snapToOpacityStop(alpha) {
    var stops = [0.0, 0.35, 0.70, 1.0];
    var a = Math.max(0.0, Math.min(1.0, Number(alpha) || 0.0));
    var best = stops[0];
    var bestDist = Math.abs(a - best);
    for (var i = 1; i < stops.length; i++) {
        var d = Math.abs(a - stops[i]);
        if (d < bestDist) {
            bestDist = d;
            best = stops[i];
        }
    }
    return best;
}

function srgbToLinear(c) {
    var v = Math.max(0.0, Math.min(1.0, Number(c) || 0.0));
    return v <= 0.04045 ? (v / 12.92) : Math.pow((v + 0.055) / 1.055, 2.4);
}

function colorRelLuma(col) {
    if (!col) return 0.5;
    return 0.2126 * srgbToLinear(col.r) + 0.7152 * srgbToLinear(col.g) + 0.0722 * srgbToLinear(col.b);
}

function contrastRatio(l1, l2) {
    var hi = Math.max(l1, l2);
    var lo = Math.min(l1, l2);
    return (hi + 0.05) / (lo + 0.05);
}

function minContrastForInk(regs, keys, inkLuma, inkIsLight, baseA, surfLuma) {
    var minCR = 21.0;
    for (var i = 0; i < keys.length; i++) {
        var r = regs[keys[i]];
        if (!r) continue;
        var rawScore = Math.max(0.0, Math.min(1.0, Number(r.score !== undefined ? r.score : (r.luma !== undefined ? r.luma : 0.1))));
        var spread = Math.max(0.0, Math.min(1.0, Number(r.spread || 0.0)));
        var isSplit = !!r.split;
        var worstSrgb = inkIsLight
            ? Math.min(1.0, rawScore + spread * 0.45 + (isSplit ? 0.25 : 0.0))
            : Math.max(0.0, rawScore - spread * 0.45 - (isSplit ? 0.25 : 0.0));
        var wpLin = srgbToLinear(worstSrgb);
        var blended = wpLin * (1.0 - baseA) + surfLuma * baseA;
        var cr = contrastRatio(inkLuma, blended);
        if (cr < minCR) minCR = cr;
    }
    return minCR;
}

function solveMinAlpha(regs, keys, inkLuma, inkIsLight, baseA, maxA, surfLuma, targetCR) {
    var neededAlpha = baseA;
    for (var i = 0; i < keys.length; i++) {
        var r = regs[keys[i]];
        if (!r) continue;
        var rawScore = Math.max(0.0, Math.min(1.0, Number(r.score !== undefined ? r.score : (r.luma !== undefined ? r.luma : 0.1))));
        var spread = Math.max(0.0, Math.min(1.0, Number(r.spread || 0.0)));
        var isSplit = !!r.split;
        var isBusy = !!r.busy;
        var worstSrgb = inkIsLight
            ? Math.min(1.0, rawScore + spread * 0.45 + (isSplit ? 0.25 : 0.0))
            : Math.max(0.0, rawScore - spread * 0.45 - (isSplit ? 0.25 : 0.0));
        var wpLin = srgbToLinear(worstSrgb);
        var baseBlend = wpLin * (1.0 - baseA) + surfLuma * baseA;
        var regAlpha = baseA;
        if (contrastRatio(inkLuma, baseBlend) < targetCR) {
            var maxBlend = wpLin * (1.0 - maxA) + surfLuma * maxA;
            if (contrastRatio(inkLuma, maxBlend) < targetCR) {
                regAlpha = maxA;
            } else {
                var lo = baseA;
                var hi = maxA;
                for (var step = 0; step < 18; step++) {
                    var mid = 0.5 * (lo + hi);
                    var bl = wpLin * (1.0 - mid) + surfLuma * mid;
                    if (contrastRatio(inkLuma, bl) >= targetCR) hi = mid;
                    else lo = mid;
                }
                regAlpha = hi;
            }
        }
        if (isSplit) regAlpha = Math.max(regAlpha, Math.min(maxA, 0.34));
        else if (isBusy) regAlpha = Math.max(regAlpha, Math.min(maxA, 0.22));
        if (regAlpha > neededAlpha) neededAlpha = regAlpha;
    }
    return Math.min(maxA, Math.round(neededAlpha * 50) / 50);
}

function computeOpacityState(opts) {
    if (!opts.samplingActive) {
        return {
            lightInk: false,
            alpha: 0.0,
            smartState: { active: false, leftLight: false, leftScore: 0, centerLight: false, centerScore: 0, rightLight: false, rightScore: 0 }
        };
    }
    var regs = opts.regs || ({});
    var keys = Object.keys(regs);
    if (keys.length === 0) {
        var a0 = opts.dynamicActive ? snapToOpacityStop(0.0) : opts.baseAlpha;
        return {
            lightInk: false,
            alpha: a0,
            smartState: { active: true, dynamicOpacity: a0, lightInk: false, leftLight: false, leftScore: 0, centerLight: false, centerScore: 0, rightLight: false, rightScore: 0 }
        };
    }

    var fgLuma = colorRelLuma(opts.fgColor);
    var surfLuma = colorRelLuma(opts.surfColor);
    var baseA = opts.dynamicActive ? 0.0 : opts.baseAlpha;
    var lightInk = false;
    var alpha = baseA;

    if (!opts.isDark) {
        var lightInkLuma = colorRelLuma(opts.lightInkColor);
        var minCrDark = minContrastForInk(regs, keys, fgLuma, false, baseA, surfLuma);
        var minCrLight = minContrastForInk(regs, keys, lightInkLuma, true, baseA, surfLuma);
        if (minCrDark >= 4.5) {
            lightInk = false;
            alpha = opts.dynamicActive ? snapToOpacityStop(baseA) : baseA;
        } else if (minCrLight >= 4.5) {
            lightInk = true;
            alpha = opts.dynamicActive ? snapToOpacityStop(baseA) : baseA;
        } else if (!opts.dynamicActive) {
            lightInk = (minCrLight > minCrDark);
            alpha = baseA;
        } else {
            lightInk = false;
            alpha = snapToOpacityStop(solveMinAlpha(regs, keys, fgLuma, false, baseA, 1.0, surfLuma, 5.0));
        }
    } else {
        lightInk = false;
        alpha = opts.dynamicActive
            ? snapToOpacityStop(solveMinAlpha(regs, keys, fgLuma, fgLuma >= 0.35, baseA, 1.0, surfLuma, 5.0))
            : baseA;
    }

    var l = regs.ws || regs.mpris || { isLight: !opts.isDark, score: 0 };
    var c = regs.clock || { isLight: !opts.isDark, score: 0 };
    var rt = regs.bat || regs.vol || regs.net || { isLight: !opts.isDark, score: 0 };
    return {
        lightInk: lightInk,
        alpha: alpha,
        smartState: {
            active: true,
            dynamicOpacity: alpha,
            lightInk: lightInk,
            leftLight: !!l.isLight, leftScore: Math.round((l.score || 0) * 100),
            centerLight: !!c.isLight, centerScore: Math.round((c.score || 0) * 100),
            rightLight: !!rt.isLight, rightScore: Math.round((rt.score || 0) * 100)
        }
    };
}
