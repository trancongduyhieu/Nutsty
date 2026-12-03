.pragma library
// Maximized-window frame (liner style): a thin band around the app with notches hanging from the
// top edge. Pure path builders, no access to `win`, so Node tests load this file as is
// (scripts/test_window_frame_logic.cjs). Paths are SVG strings for PathSvg.

var B = 6;    // band thickness
var H = 30;   // notch height below the band
var R = 8;    // concave flare where a notch meets the band
var BR = 15;  // convex bottom corners of a notch
var RC = 12;  // inner corners of the hole where no notch sits (maximized; windowed passes 24 - B)

function even(w) { return Math.ceil(Math.max(0, w) / 2) * 2; }

// Full width of a notch: the center one flares on both sides, the side ones on their inner side only
function notchOuterWidth(kind, contentW) {
    if (!(contentW > 0)) return 0;
    return even(contentW) + (kind === "center" ? 2 * R : R);
}

// Left x of the center notch: centered, pushed clear of the side notches, -1 when it cannot fit
function centerNotchX(W, leftW, centerW, rightW) {
    var wc = notchOuterWidth("center", centerW);
    if (wc <= 0) return -1;
    var lo = B + notchOuterWidth("start", leftW);
    var hi = W - B - notchOuterWidth("end", rightW) - wc;
    if (hi < lo) return -1;
    return Math.max(lo, Math.min(hi, Math.round(W / 2 - wc / 2)));
}

// The hole's outline, clockwise from the top-left: flares sweep 1, notch bottoms sweep 0.
// rc: the hole's own corner radius, concentric with the window's (defaults to RC).
// centerExtra: how much deeper the center notch reaches while it is open (mood chips)
// cbr: the center notch's bottom corner radius (defaults to BR; it grows while the notch is open)
// leftExtra: how much deeper the left notch hangs (room for the logo)
function innerPath(W, Hh, leftW, centerW, rightW, rc, centerExtra, cbr, leftExtra) {
    var hc = H + (centerExtra > 0 ? centerExtra : 0);
    var hl = H + (leftExtra > 0 ? leftExtra : 0);
    var CB = cbr > 0 ? cbr : BR;
    var C = rc > 0 ? rc : RC;
    var L = B, T = B, Rr = W - B, Bt = Hh - B;
    var wl = notchOuterWidth("start", leftW);
    var wr = notchOuterWidth("end", rightW);
    var x1 = centerNotchX(W, leftW, centerW, rightW);
    var wc = notchOuterWidth("center", centerW);
    var a = function (r, sweep, x, y) { return " A " + r + " " + r + " 0 0 " + sweep + " " + x + " " + y; };
    var d = wl > 0 ? "M " + (L + wl) + " " + T : "M " + (L + C) + " " + T;
    if (x1 >= 0) {
        d += " L " + x1 + " " + T + a(R, 1, x1 + R, T + R)
           + " V " + (T + hc - CB) + a(CB, 0, x1 + R + CB, T + hc)
           + " H " + (x1 + wc - R - CB) + a(CB, 0, x1 + wc - R, T + hc - CB)
           + " V " + (T + R) + a(R, 1, x1 + wc, T);
    }
    if (wr > 0) {
        var x2 = Rr - wr;
        d += " L " + x2 + " " + T + a(R, 1, x2 + R, T + R)
           + " V " + (T + H - BR) + a(BR, 0, x2 + R + BR, T + H)
           + " H " + (Rr - R) + a(R, 1, Rr, T + H + R);
    } else {
        d += " L " + (Rr - C) + " " + T + a(C, 1, Rr, T + C);
    }
    d += " V " + (Bt - C) + a(C, 1, Rr - C, Bt)
       + " H " + (L + C) + a(C, 1, L, Bt - C);
    if (wl > 0) {
        d += " V " + (T + hl + R) + a(R, 1, L + R, T + hl)
           + " H " + (L + wl - R - BR) + a(BR, 0, L + wl - R, T + hl - BR)
           + " V " + (T + R) + a(R, 1, L + wl, T);
    } else {
        d += " V " + (T + C) + a(C, 1, L + C, T);
    }
    return d + " Z";
}

// Outer rectangle plus the hole: filled with OddEvenFill this leaves only the band and notches
function framePath(W, Hh, leftW, centerW, rightW, rc, centerExtra, cbr, leftExtra) {
    return "M 0 0 H " + W + " V " + Hh + " H 0 Z " + innerPath(W, Hh, leftW, centerW, rightW, rc, centerExtra, cbr, leftExtra);
}

// The center notch on its own, with the band strip above it, outlined clockwise: drawn over the
// frame with a deeper tint while the notch is open, so it reads as one solid island ("" if dropped)
function centerNotchPath(W, leftW, centerW, rightW, centerExtra, cbr) {
    var x1 = centerNotchX(W, leftW, centerW, rightW);
    if (x1 < 0) return "";
    var wc = notchOuterWidth("center", centerW), T = B, CB = cbr > 0 ? cbr : BR;
    var hc = H + (centerExtra > 0 ? centerExtra : 0);
    var a = function (r, sweep, x, y) { return " A " + r + " " + r + " 0 0 " + sweep + " " + x + " " + y; };
    return "M " + x1 + " 0 H " + (x1 + wc) + " V " + T + a(R, 0, x1 + wc - R, T + R)
        + " V " + (T + hc - CB) + a(CB, 1, x1 + wc - R - CB, T + hc)
        + " H " + (x1 + R + CB) + a(CB, 1, x1 + R, T + hc - CB)
        + " V " + (T + R) + a(R, 0, x1, T) + " Z";
}

// The center notch's outline lit from the middle of its lower edge outward, both ways at once:
// `progress` 0..1 of the way from there to each flare's tip (the bass coming back after a pause).
// Two open subpaths, "" if the notch is dropped or nothing is lit yet.
function centerRimSweep(W, leftW, centerW, rightW, centerExtra, cbr, progress, from) {
    var x1 = centerNotchX(W, leftW, centerW, rightW);
    var p = Math.min(1, Math.max(0, progress));
    var p0 = Math.min(p, Math.max(0, from || 0));
    if (x1 < 0 || p <= p0) return "";
    var wc = notchOuterWidth("center", centerW), T = B, CB = cbr > 0 ? cbr : BR;
    var yb = T + H + (centerExtra > 0 ? centerExtra : 0);
    var xm = x1 + wc / 2;
    var xs = x1 + wc - R - CB;               // where the straight bottom ends (right half)
    var q = Math.PI / 2;
    // the right half as runs of [length, point at fraction f]; the left half is its mirror
    var runs = [
        [Math.max(0, xs - xm), function (f) { return [xm + (xs - xm) * f, yb]; }, 0],
        [q * CB, function (f) { var t = q * (1 - f); return [xs + CB * Math.cos(t), yb - CB + CB * Math.sin(t)]; }, CB],
        [Math.max(0, yb - CB - T - R), function (f) { return [x1 + wc - R, yb - CB - (yb - CB - T - R) * f]; }, 0],
        [q * R, function (f) { var t = Math.PI + q * f; return [x1 + wc + R * Math.cos(t), T + R + R * Math.sin(t)]; }, -R]
    ];
    var total = 0;
    for (var i = 0; i < runs.length; i++) total += runs[i][0];
    // only the stretch [from, progress] of each half: a light that travels instead of a line that grows
    var a = p0 * total, b = p * total, acc = 0, right = "", mirror = "";
    for (var k = 0; k < runs.length; k++) {
        var len = runs[k][0], s0 = Math.max(a, acc), s1 = Math.min(b, acc + len);
        if (len > 0 && s1 > s0 || len === 0 && right === "" && a <= acc && b >= acc) {
            if (right === "") {
                var st = runs[k][1](len > 0 ? (s0 - acc) / len : 0);
                right = "M " + st[0] + " " + st[1];
                mirror = "M " + (2 * xm - st[0]) + " " + st[1];
            }
            var pt = runs[k][1](len > 0 && s1 < acc + len - 1e-9 ? (s1 - acc) / len : 1), r = runs[k][2];
            var mx = 2 * xm - pt[0];
            if (r === 0) {
                right += " L " + pt[0] + " " + pt[1];
                mirror += " L " + mx + " " + pt[1];
            } else {
                // the bottom corner turns one way, the flare the other; the left half turns opposite
                var sw = r > 0 ? 0 : 1;
                right += " A " + Math.abs(r) + " " + Math.abs(r) + " 0 0 " + sw + " " + pt[0] + " " + pt[1];
                mirror += " A " + Math.abs(r) + " " + Math.abs(r) + " 0 0 " + (1 - sw) + " " + mx + " " + pt[1];
            }
        }
        acc += len;
    }
    return right === "" ? "" : right + " " + mirror;
}

// One frame of a damped spring toward `target` (mass 1), parameterised like SwiftUI's
// .spring(response:dampingFraction:) that boring.notch uses: open (0.42, 0.8) settles with a
// ~1.5% overshoot, close (0.45, 1.0) with none. Semi-implicit Euler in <= 4 ms substeps keeps it
// stable on long frames; velocity carries over, so reversing mid-flight stays smooth. Returns [x, v].
function springStep(x, v, target, response, damping, dt) {
    var k = Math.pow(2 * Math.PI / response, 2), c = 4 * Math.PI * damping / response;
    var t = Math.min(Math.max(dt, 0), 0.1), n = Math.max(1, Math.ceil(t / 0.004)), h = t / n;
    for (var i = 0; i < n; ++i) {
        v += (-k * (x - target) - c * v) * h;
        x += v * h;
    }
    return [x, v];
}
