// node scripts/test_friend_peek.cjs
const fs = require("fs");
const path = require("path");
const assert = require("assert");
const src = fs.readFileSync(path.join(__dirname, "../components/friend_peek.js"), "utf8").replace(".pragma library", "");
const P = new Function(src + "; return { empty, update, COOLDOWN_MS };")();
const A = new Function(fs.readFileSync(path.join(__dirname, "../components/notch_activity.js"), "utf8").replace(".pragma library", "")
    + "; return { empty, request, suspend };")();

const song = (vid, title, playing = true) => ({ videoId: vid, title, artist: "A", cover: "c", is_playing: playing });
const f = (id, np, note, at) => ({ user_id: id, user_name: id.toUpperCase(), is_online: true, now_playing: np, note_text: note || "", created_at: at || 0, track: note ? { title: "N", artist: "B" } : null });

// the first feed only learns, it never shows
let r = P.update(P.empty(), [f("a", song("v1", "One")), f("b", null, "hi", 5)], 0);
assert.strictEqual(r.peek, null);
// same feed again: nothing new
r = P.update(r.state, [f("a", song("v1", "One")), f("b", null, "hi", 5)], 1000);
assert.strictEqual(r.peek, null);
// a new song
r = P.update(r.state, [f("a", song("v2", "Two")), f("b", null, "hi", 5)], 2000);
assert.strictEqual(r.peek.kind, "song");
assert.strictEqual(r.peek.title, "Two");
assert.strictEqual(r.peek.who, "A");
// within ten minutes the same friend stays quiet
r = P.update(r.state, [f("a", song("v3", "Three")), f("b", null, "hi", 5)], 60000);
assert.strictEqual(r.peek, null);
// a note beats a song in the same feed, one peek per feed; c is new to the feed: learned only
r = P.update(r.state, [f("a", song("v3", "Three")), f("b", null, "new note", 9), f("c", song("x", "X"))], 70000);
assert.strictEqual(r.peek.kind, "note");
assert.strictEqual(r.peek.note, "new note");
assert.strictEqual(r.peek.title, "N");
r = P.update(r.state, [f("a", song("v3", "Three")), f("b", null, "newer", 10), f("c", song("y", "Y"))], 80000);
assert.strictEqual(r.peek.kind, "song", "b is cooling down, so c's new song shows");
assert.strictEqual(r.peek.who, "C");
r = P.update(r.state, [f("a", song("v3", "Three")), f("b", null, "newer", 10), f("c", song("y", "Y"))], 90000);
assert.strictEqual(r.peek, null);
// paused songs and offline friends do not count
r = P.update(r.state, [f("a", song("v3", "Three")), f("b", null, "newer", 10), f("c", song("z", "Z", false))], 100000);
assert.strictEqual(r.peek, null);
// after the cooldown a has news again
r = P.update(r.state, [f("a", song("v9", "Nine")), f("b", null, "newer", 10), f("c", song("z", "Z", false))], 2000 + P.COOLDOWN_MS + 1);
assert.strictEqual(r.peek.title, "Nine");

// the arbiter: a friend peek is transient and ranks with the track peek
let s = A.request(A.empty(), "toast", "t", { message: "m" }, 0, false);
s = A.request(s, "friend", "a", { durationMs: 5200 }, 10, false);
assert.strictEqual(s.current.type, "toast", "a toast outranks it");
s = A.request(A.empty(), "friend", "a", { durationMs: 5200 }, 0, false);
assert.strictEqual(s.current.durationMs, 5200);
s = A.suspend(s);
assert.strictEqual(s.current, null);
assert.strictEqual(s.queue.length, 0, "dropped, not queued, when the user opens the notch");
console.log("friend_peek: ok");
