.pragma library

// The notch lyric strip (NotchLyricStrip.qml): which line it holds and when each word is sung.
// Lines are the app's activeLyrics entries ({ time, endTime, text, words, hasWords, isSynthetic,
// isInterlude }); times are seconds.

// a strip only makes sense for timed lyrics: plain text comes in with every time at 0
function isTimed(lines) {
    if (!lines || lines.length === 0) return false;
    for (var i = 1; i < lines.length; i++) {
        if (Number(lines[i].time) > 0) return true;
    }
    return false;
}

function hasText(line) {
    return !!line && !line.isInterlude && !!(line.text || "").trim();
}

// when the voice leaves the line: its own end, else its last word, else the next line
function lineEnd(line, nextTime) {
    var s = Number(line.time) || 0;
    if (line.endTime !== undefined && Number(line.endTime) > s) return Number(line.endTime);
    var w = line.words;
    if (w && w.length > 0 && w[w.length - 1].end !== undefined && Number(w[w.length - 1].end) > s)
        return Number(w[w.length - 1].end);
    return nextTime;
}

function nextStart(lines, i, songEnd) {
    for (var j = i + 1; j < lines.length; j++) {
        if (hasText(lines[j])) return Number(lines[j].time) || 0;
    }
    return songEnd > 0 ? songEnd : (Number(lines[i].time) || 0) + 8;
}

// The line held at time t: from its start until the next line starts. -1 (the dots) before the
// first line, on an interlude, and in a gap longer than 3 s once the line has ended.
function lineIndexAt(lines, t, songEnd) {
    if (!lines) return -1;
    for (var i = lines.length - 1; i >= 0; i--) {
        var l = lines[i];
        if (t < (Number(l.time) || 0)) continue;
        if (!hasText(l)) return -1;
        var next = nextStart(lines, i, songEnd);
        var end = Math.min(lineEnd(l, next), next);
        if (t > end + 0.8 && next - end > 3) return -1;
        return i;
    }
    return -1;
}

// Words as { w, s, e, space }. Word-synced lines keep their own times; a line-synced one spreads
// its words over its length by letter count, so the light still travels across it.
function wordsOf(line, nextTime) {
    if (!hasText(line)) return [];
    var out = [], i;
    if (line.hasWords && !line.isSynthetic && line.words && line.words.length > 0) {
        for (i = 0; i < line.words.length; i++) {
            var w = line.words[i];
            var txt = String(w.text || "");
            if (!txt.trim()) continue;
            var s = Number(w.start) || 0;
            var e = w.end !== undefined ? Number(w.end) : s + 0.2;
            out.push({ w: txt.trim(), s: s, e: Math.max(e, s + 0.05), space: w.hasSpace !== false });
        }
        if (out.length > 0) return out;
    }
    var parts = String(line.text).trim().split(/\s+/);
    var start = Number(line.time) || 0;
    var span = Math.max(0.4, lineEnd(line, nextTime) - start);
    var total = 0;
    for (i = 0; i < parts.length; i++) total += parts[i].length + 1;
    // a line-synced line is held until the next one: sing it over most of that, not all of it
    if (!(line.endTime > start)) span = Math.min(span * 0.85, total * 0.09);
    var t = start;
    for (i = 0; i < parts.length; i++) {
        var d = span * (parts[i].length + 1) / total;
        out.push({ w: parts[i], s: t, e: t + d, space: true });
        t += d;
    }
    return out;
}

function textOf(words) {
    var s = "";
    for (var i = 0; i < words.length; i++) {
        s += words[i].w;
        if (i + 1 < words.length && words[i].space) s += " ";
    }
    return s;
}

// x where the light stands at t, from each word's left and right edge (xs: [[x0, x1], ...])
function sweepAt(words, xs, t, fullWidth) {
    if (!words || words.length === 0) return 0;
    for (var i = 0; i < words.length; i++) {
        var w = words[i], x = xs[i];
        if (!x) return fullWidth;
        if (t < w.s) return x[0];
        if (t < w.e) return x[0] + (x[1] - x[0]) * (t - w.s) / (w.e - w.s);
    }
    return fullWidth;
}
