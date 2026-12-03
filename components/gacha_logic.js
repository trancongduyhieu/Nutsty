.pragma library
// The song gacha in the center notch (NotchGacha.qml): when to invite, which songs go on the
// reel, and how a roll lands. The mechanics follow Mochy-Music's hero gacha (a reel of ten covers,
// a random 3.5-9 s roll with whole turns first, a long slow-down onto the winner), written anew
// here. Tested by scripts/test_gacha.cjs.

var CANDIDATES = 10;
var MIN_POOL = 4;
var MIN_ROLL_MS = 3500;
var MAX_ROLL_MS = 9000;
var LITE_ROLL_MS = 1500;
// quick off the mark, then a long slow-down so the last covers crawl past the pointer
var ROLL_BEZIER = [0.15, 0.45, 0.2, 1, 1, 1];

// the invite: after this long without music, at most once per cooldown
var INVITE_AFTER_MS = 45 * 1000;
var INVITE_COOLDOWN_MS = 30 * 60 * 1000;
var INVITE_MS = 9000;
// the lever called up by resting the pointer on the notch: it stays while the pointer does
var HOVER_INVITE_MS = 2500;

// The reel's songs: every source flattened, songs without a cover dropped (the reel never shows
// a blank), each song once. coverOf(track) -> url or "", keyOf(track) -> identity.
function buildPool(sources, coverOf, keyOf) {
    var seen = {}, out = [];
    for (var s = 0; s < (sources || []).length; s++) {
        var list = sources[s] || [];
        for (var i = 0; i < list.length; i++) {
            var t = list[i];
            if (!t || !coverOf(t)) continue;
            var k = keyOf(t);
            if (!k || seen[k]) continue;
            seen[k] = true;
            out.push(t);
        }
    }
    return out;
}

// Fisher-Yates with the given rand() in [0, 1)
function shuffled(list, rand) {
    var a = list.slice();
    for (var i = a.length - 1; i > 0; i--) {
        var j = Math.floor(rand() * (i + 1));
        var tmp = a[i]; a[i] = a[j]; a[j] = tmp;
    }
    return a;
}

function pickCandidates(pool, rand) {
    return shuffled(pool || [], rand).slice(0, CANDIDATES);
}

// where cover `index` sits relative to the pointer, in slots: 0 under it, +1 the next one along
function reelDistance(index, reel, count) {
    if (count <= 0) return 0;
    var d = (reel - index) % count;
    if (d < -count / 2) d += count;
    if (d >= count / 2) d -= count;
    return d;
}

// swaps the covers out of sight for fresh ones, so every roll has something new on it
function refreshHidden(candidates, pool, reel, keyOf, rand) {
    if (!candidates || candidates.length === 0) return pickCandidates(pool, rand);
    var taken = {};
    for (var i = 0; i < candidates.length; i++) taken[keyOf(candidates[i])] = true;
    var spare = shuffled((pool || []).filter(function (t) { return !taken[keyOf(t)]; }), rand);
    var n = candidates.length;
    return candidates.map(function (t, idx) {
        return Math.abs(reelDistance(idx, reel, n)) > 2.5 && spare.length > 0 ? spare.shift() : t;
    });
}

function mod(a, n) { return ((a % n) + n) % n; }

// One roll from reel position `start`: { winner, durationMs, landing } where the reel animates
// from start to landing (whole covers) and candidates[winner] ends under the pointer.
function planRoll(start, count, rand, lite) {
    var winner = Math.min(count - 1, Math.floor(rand() * count));
    var duration = lite ? LITE_ROLL_MS
        : MIN_ROLL_MS + Math.floor(rand() * (MAX_ROLL_MS - MIN_ROLL_MS + 1));
    // whole turns first (more of them on a longer roll), then on to the winner
    var spins = count * (lite ? 1 : 2 + Math.floor(duration / 2500));
    var s = Math.round(start);
    var landing = s + spins + mod(winner - (s + spins), count);
    return { winner: winner, durationMs: duration, landing: landing };
}

// the cover under the pointer at reel position `reel`
function indexAt(reel, count) { return count > 0 ? mod(Math.round(reel), count) : -1; }

// Should the notch invite a roll now? quietSince: when the music last stopped (or the app opened
// without any); lastInviteAt: the previous invite, 0 for none.
function shouldInvite(now, quietSince, lastInviteAt, poolSize) {
    if (poolSize < MIN_POOL) return false;
    if (now - quietSince < INVITE_AFTER_MS) return false;
    return lastInviteAt <= 0 || now - lastInviteAt >= INVITE_COOLDOWN_MS;
}
