.pragma library
// Library timeline: search, sort and grouping for the Favorites / Downloaded views.
// Pure functions (no QML objects) so they can be exercised from scripts/test_library_timeline.js.
// Labels come back as { vi, en } pairs; the view runs them through I18n.tr.

// Strip Vietnamese diacritics so "pho dem" finds "Phố Đêm"
function fold(s) {
    var str = String(s || "").toLowerCase();
    if (typeof str.normalize === "function") str = str.normalize("NFD");
    return str.replace(/[̀-ͯ]/g, "").replace(/đ/g, "d");
}

function matches(track, query) {
    var q = fold(query).trim();
    if (!q) return true;
    var hay = fold([track.name || track.title || "", track.artist || "", track.album || ""].join(" "));
    var words = q.split(/\s+/);
    for (var i = 0; i < words.length; i++) {
        if (hay.indexOf(words[i]) === -1) return false;
    }
    return true;
}

// Seconds since epoch; tolerates milliseconds and numeric strings
function addedAt(t) {
    if (!t) return 0;
    var v = t.timestamp || t.addedAt || t.dateAdded || t.mtime || t.time || 0;
    v = Number(v) || 0;
    if (v > 1e12) v = Math.floor(v / 1000);
    return v;
}

function durationSecs(t) {
    if (!t) return 0;
    var ms = Number(t.durationMs || t.duration_ms || 0);
    if (ms > 0) return Math.round(ms / 1000);
    var sec = Number(t.duration_sec || 0);
    if (sec > 0) return Math.round(sec);
    var d = t.duration;
    if (d === undefined || d === null || d === "") return 0;
    if (typeof d === "number") return d > 100000 ? Math.round(d / 1000) : Math.round(d);
    var s = String(d).trim();
    if (/^\d+(\.\d+)?$/.test(s)) return Math.round(Number(s));   // "237" is seconds
    var parts = s.split(":");
    if (parts.length < 2) return 0;
    var total = 0;
    for (var i = 0; i < parts.length; i++) {
        var n = parseInt(parts[i], 10);
        if (isNaN(n)) return 0;
        total = total * 60 + n;
    }
    return total;
}

function formatDuration(t) {
    var s = durationSecs(t);
    if (s <= 0) return "--:--";
    var h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = s % 60;
    var rr = (r < 10 ? "0" : "") + r;
    if (h > 0) return h + ":" + (m < 10 ? "0" : "") + m + ":" + rr;
    return m + ":" + rr;
}

// "3 giờ 12 phút" / "3 hr 12 min"
function totalLength(tracks) {
    var s = 0;
    for (var i = 0; i < tracks.length; i++) s += durationSecs(tracks[i]);
    var h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60);
    if (s <= 0) return null;
    if (h > 0) return { vi: h + " giờ " + m + " phút", en: h + " hr " + m + " min" };
    return { vi: Math.max(1, m) + " phút", en: Math.max(1, m) + " min" };
}

// How long the collection lasts, said as a moment of the day rather than a number
function lengthMoment(tracks) {
    var s = 0;
    for (var i = 0; i < tracks.length; i++) s += durationSecs(tracks[i]);
    var m = s / 60;
    if (m <= 0) return null;
    if (m < 12) return { vi: "vừa một cốc trà sữa", en: "about one milk tea" };
    if (m < 35) return { vi: "đủ cho một chuyến xe buýt", en: "enough for a bus ride" };
    if (m < 70) return { vi: "vừa một buổi chạy bộ", en: "about one evening run" };
    if (m < 180) return { vi: "đủ cho cả buổi chiều", en: "enough for a whole afternoon" };
    if (m < 480) return { vi: "nghe hết một ngày làm việc", en: "a full working day" };
    return { vi: "nghe mấy ngày chưa hết", en: "days before it repeats" };
}

function titleOf(t) { return String(t.name || t.title || ""); }

// Canonical letter order so Đ stays in one group right after D instead of splitting D into two groups
var LETTER_ORDER = "#ABCDĐEFGHIJKLMNOPQRSTUVWXYZ";
function letterRank(ch) {
    var i = LETTER_ORDER.indexOf(ch);
    return i === -1 ? LETTER_ORDER.length : i;
}

// First letter for the A-Z groups: Đ keeps its own group, other accents fold to the base letter
function initial(s) {
    var str = String(s || "").trim();
    if (!str) return "#";
    var c = str.charAt(0).toUpperCase();
    if (c === "Đ") return "Đ";
    var base = fold(c).toUpperCase();
    return /[A-Z]/.test(base) ? base : "#";
}

function defaultDesc(sortBy) {
    return sortBy === "recent" || sortBy === "duration";
}

function sortTracks(list, sortBy, desc) {
    var out = list.slice();
    var cmp;
    if (sortBy === "title") {
        // Order by canonical letter group first (# < A..D < Đ < E..Z) so groups never split
        cmp = function (a, b) {
            var ra = letterRank(initial(titleOf(a))), rb = letterRank(initial(titleOf(b)));
            return ra !== rb ? ra - rb : titleOf(a).localeCompare(titleOf(b));
        };
    } else if (sortBy === "artist") {
        cmp = function (a, b) {
            var r = String(a.artist || "").localeCompare(String(b.artist || ""));
            return r !== 0 ? r : titleOf(a).localeCompare(titleOf(b));
        };
    } else if (sortBy === "duration") {
        cmp = function (a, b) { return durationSecs(a) - durationSecs(b); };
    } else {
        cmp = function (a, b) { return addedAt(a) - addedAt(b); };
    }
    out.sort(function (a, b) { var r = cmp(a, b); return desc ? -r : r; });
    return out;
}

var MONTHS_EN = ["January", "February", "March", "April", "May", "June", "July",
                 "August", "September", "October", "November", "December"];

function startOfDay(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime() / 1000; }

// Date bucket for one timestamp: Today, Yesterday, This week, then one bucket per month
function dateBucket(ts, now) {
    if (!ts) return { key: "older", vi: "Trước đây", en: "Earlier", short: { vi: "Trước", en: "Earlier" } };
    var today = startOfDay(now);
    if (ts >= today) return { key: "today", vi: "Hôm nay", en: "Today", short: { vi: "Hôm nay", en: "Today" } };
    if (ts >= today - 86400) return { key: "yesterday", vi: "Hôm qua", en: "Yesterday", short: { vi: "Hôm qua", en: "Yesterday" } };
    if (ts >= today - 6 * 86400) return { key: "week", vi: "7 ngày qua", en: "Past 7 days", short: { vi: "7 ngày qua", en: "Past 7 days" } };
    var d = new Date(ts * 1000);
    var y = d.getFullYear(), m = d.getMonth();
    var sameYear = y === now.getFullYear();
    return {
        key: "m" + y + "-" + m,
        vi: "Tháng " + (m + 1) + (sameYear ? "" : " · " + y),
        en: MONTHS_EN[m] + (sameYear ? "" : " " + y),
        short: { vi: sameYear ? "Tháng " + (m + 1) : ("Th" + (m + 1) + " " + y), en: MONTHS_EN[m].slice(0, 3) + (sameYear ? "" : " " + y) }
    };
}

// Returns { starts: { index: group }, groups: [group] } where a group is
// { key, vi, en, short, index (first row), count }. Duration sort has no groups.
function buildGroups(sorted, sortBy, nowMs) {
    var res = { starts: ({}), groups: [] };
    if (sortBy === "duration") return res;
    var now = new Date(nowMs || Date.now());
    var cur = null;
    for (var i = 0; i < sorted.length; i++) {
        var t = sorted[i], g;
        if (sortBy === "title") {
            var L = initial(titleOf(t));
            g = { key: "l" + L, vi: L, en: L, short: { vi: L, en: L } };
        } else if (sortBy === "artist") {
            var a = String(t.artist || "").trim();
            var name = a || "?";
            g = { key: "a" + fold(a), vi: a || "Nghệ sĩ chưa rõ", en: a || "Unknown artist",
                  short: { vi: initial(name), en: initial(name) } };
        } else {
            g = dateBucket(addedAt(t), now);
        }
        if (!cur || cur.key !== g.key) {
            cur = { key: g.key, vi: g.vi, en: g.en, short: g.short, index: i, count: 0 };
            res.groups.push(cur);
            res.starts[i] = cur;
        }
        cur.count++;
    }
    return (sortBy === "recent") ? mergeRecent(res) : res;
}

// Today / Yesterday / Past 7 days split only pays off with a few songs each:
// when they hold fewer than 6 together they become one "Gần đây" group.
function mergeRecent(res) {
    var recentKeys = { today: true, yesterday: true, week: true };
    var recent = res.groups.filter(function (g) { return recentKeys[g.key]; });
    if (recent.length < 2) return res;
    var total = recent.reduce(function (n, g) { return n + g.count; }, 0);
    if (total >= 6) return res;
    var merged = { key: "recent", vi: "Gần đây", en: "Recent", short: { vi: "Gần đây", en: "Recent" },
                   index: recent[0].index, count: total };
    var out = { starts: ({}), groups: [] };
    for (var i = 0; i < res.groups.length; i++) {
        var g = res.groups[i];
        if (recentKeys[g.key]) { if (g === recent[0]) out.groups.push(merged); continue; }
        out.groups.push(g);
    }
    out.groups.forEach(function (g) { out.starts[g.index] = g; });
    return out;
}

// Entries for the jump rail. Artist sort collapses many artists into their first letters.
function railEntries(groups, sortBy) {
    if (sortBy !== "artist") return groups.map(function (g) { return { key: g.key, label: g.short, index: g.index }; });
    var out = [], seen = ({});
    for (var i = 0; i < groups.length; i++) {
        var s = groups[i].short.vi;
        if (seen[s]) continue;
        seen[s] = true;
        out.push({ key: "r" + s, label: groups[i].short, index: groups[i].index });
    }
    return out;
}
