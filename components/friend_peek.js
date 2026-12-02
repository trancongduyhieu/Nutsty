.pragma library

// Friend peeks in the notch: a friend starts a song or posts a 24h note, and the notch shows it for
// a few seconds (TopHeaderBar "friend" activity). It is only news, never a request, so it holds back:
// the first feed after start only learns what everyone is doing, each friend shows at most once per
// COOLDOWN_MS, and one feed shows one peek (a note first, then the newest song). The owner skips it
// entirely while listening along, and when the setting is off.
// State: { seeded: bool, seen: { key: { vid, note } }, shownAt: { key: ms } }

var COOLDOWN_MS = 10 * 60 * 1000;
var SHOW_MS = 5200;

function empty() { return { seeded: false, seen: {}, shownAt: {} }; }

function keyOf(f) {
    return String((f && (f.user_id || f.id || f.tag || f.email || f.user_name || f.name)) || "").toLowerCase();
}

function vidOf(np) {
    if (!np || typeof np !== "object") return "";
    return String(np.videoId || np.id || "");
}

function noteKey(f) {
    if (!f || !f.note_text) return "";
    return String(f.created_at || "") + "|" + f.note_text;
}

// What a friend's peek shows: who, their face, and the song (or note with its song).
function peekOf(f, kind) {
    var np = f.now_playing || {};
    var tr = (kind === "note" ? f.track : np) || {};
    return {
        kind: kind,
        key: keyOf(f),
        who: f.user_name || f.name || "",
        face: f.avatar || f.avatar_url || "",
        note: kind === "note" ? String(f.note_text || "") : "",
        title: tr.title || "",
        artist: tr.artist || "",
        cover: tr.cover || tr.image || tr.thumbnail || "",
        friend: f
    };
}

// Compares a new feed with what was seen. Returns { state, peek } (peek null when nothing to show).
function update(state, notes, now) {
    var seen = {}, shownAt = Object.assign({}, state.shownAt || {});
    var notePeek = null, songPeek = null;
    for (var i = 0; i < (notes || []).length; i++) {
        var f = notes[i];
        var k = keyOf(f);
        if (!k) continue;
        var np = f.now_playing;
        var vid = (np && np.is_playing !== false && f.is_online !== false) ? vidOf(np) : "";
        var nk = noteKey(f);
        seen[k] = { vid: vid, note: nk };
        if (!state.seeded) continue;
        // a friend new to the feed (just added) is learned, not announced
        var before = state.seen[k];
        if (!before) continue;
        if (shownAt[k] !== undefined && now - shownAt[k] < COOLDOWN_MS) continue;
        if (nk && nk !== before.note && !notePeek) notePeek = peekOf(f, "note");
        else if (vid && vid !== before.vid && np.title && !songPeek) songPeek = peekOf(f, "song");
    }
    var peek = notePeek || songPeek;
    if (peek) shownAt[peek.key] = now;
    return { state: { seeded: true, seen: seen, shownAt: shownAt }, peek: peek };
}
