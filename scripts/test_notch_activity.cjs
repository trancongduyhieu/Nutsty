// Unit tests for components/notch_activity.js:  node scripts/test_notch_activity.cjs
const fs = require('fs'), vm = require('vm'), assert = require('assert');
const src = fs.readFileSync(__dirname + '/../components/notch_activity.js', 'utf8').replace(/^\.pragma.*$/m, '');
const N = vm.createContext({ Object });
vm.runInContext(src, N);

let s = N.empty();
// first request shows at once
s = N.request(s, 'peek', 'trackA', { title: 'A' }, 0, false);
assert.strictEqual(s.current.type, 'peek');
const peekToken = s.current.token;

// a toast outranks a peek; the peek is dropped, not queued
s = N.request(s, 'toast', 'saved', { kind: 'success', message: 'Saved' }, 100, false);
assert.strictEqual(s.current.type, 'toast');
assert.strictEqual(s.queue.length, 0);

// the gacha's winner starts playing under the gacha, which already shows it: its peek is dropped,
// not shown a second time after the gacha
{
    let g = N.request(N.empty(), 'gacha', 'roll', { durationMs: 9000 }, 0, false);
    g = N.request(g, 'peek', 'winner', { title: 'W' }, 100, false);
    assert.strictEqual(g.current.type, 'gacha');
    assert.strictEqual(g.queue.length, 0);
    g = N.finish(g, g.current.token, 9000, false);
    assert.strictEqual(g.current, null);
}

// the old peek's timer firing late does nothing
assert.strictEqual(N.finish(s, peekToken, 200, false), s);

// a track change during a toast waits, and only the newest track's peek is kept
s = N.request(s, 'peek', 'trackB', {}, 300, false);
s = N.request(s, 'peek', 'trackC', {}, 400, false);
assert.strictEqual(s.current.type, 'toast');
assert.strictEqual(s.queue.length, 1);
assert.strictEqual(s.queue[0].key, 'trackC');

// when the toast ends the waiting peek shows
s = N.finish(s, s.current.token, 3500, false);
assert.strictEqual(s.current.key, 'trackC');

// an error toast pre-empts a normal toast, which comes back afterwards
s = N.empty();
s = N.request(s, 'toast', 'a', { kind: 'info' }, 0, false);
s = N.request(s, 'toast', 'b', { kind: 'error' }, 10, false);
assert.strictEqual(s.current.key, 'b');
assert.strictEqual(s.queue[0].key, 'a');
s = N.finish(s, s.current.token, 20, false);
assert.strictEqual(s.current.key, 'a');

// the same toast again restarts it instead of stacking
const t1 = s.current.token;
s = N.request(s, 'toast', 'a', { kind: 'info' }, 30, false);
assert.notStrictEqual(s.current.token, t1);
assert.strictEqual(s.queue.length, 0);

// while the user holds the notch open, everything waits; stale items are dropped on release
s = N.suspend(s);
assert.strictEqual(s.current, null);
assert.strictEqual(s.queue[0].key, 'a');
s = N.request(s, 'peek', 'trackD', {}, 40, true);
assert.strictEqual(s.current, null);
let released = N.advance(s, 1000, false);
assert.strictEqual(released.current.key, 'a');           // toast first (higher priority)
released = N.advance(s, 40 + N.STALE_MS + 1, false);
assert.strictEqual(released.current, null);              // both too old by then
assert.strictEqual(released.queue.length, 0);

// download progress: average of active tasks, -1 when none
assert.strictEqual(N.downloadProgress({}), -1);
assert.strictEqual(N.downloadProgress({ a: { state: 3, progress: 100 } }), -1);
assert.strictEqual(N.downloadProgress({ a: { state: 2, progress: 50 }, b: { state: 1, progress: 0 }, c: { state: 3, progress: 100 } }), 0.25);
// a newer toast of the same rank replaces the one showing for good (Liked -> Unliked)
let lk = N.request(N.empty(), 'toast', 'success|Liked', { kind: 'success' }, 0, false);
lk = N.request(lk, 'toast', 'success|Unliked', { kind: 'success' }, 50, false);
assert.strictEqual(lk.current.key, 'success|Unliked');
assert.strictEqual(lk.queue.length, 0);
console.log('notch_activity: ok');

// action cards: outrank toasts, keep their own lifetime, come back after an error toast
let a = N.empty();
a = N.request(a, 'toast', 'x', { kind: 'info' }, 0, false);
a = N.request(a, 'action', 'invite', { durationMs: 25000 }, 10, false);
assert.strictEqual(a.current.key, 'invite');
assert.strictEqual(a.current.durationMs, 25000);
a = N.request(a, 'toast', 'boom', { kind: 'error' }, 20, false);
assert.strictEqual(a.current.key, 'invite');                 // an error toast waits behind a card
a = N.request(a, 'action', 'suggest', { durationMs: 8000 }, 30, false);
assert.strictEqual(a.current.key, 'suggest');                // newer card takes over
assert.deepStrictEqual(Array.from(N.keysOf(a, 'action')).sort(), ['invite', 'suggest']);
a = N.finish(a, a.current.token, 10000, false);
assert.strictEqual(a.current.key, 'invite');                 // the invite is still fresh 10 s later
a = N.drop(a, 'action', 'invite', 10010, false);
assert.strictEqual(N.keysOf(a, 'action').length, 0);
assert.strictEqual(a.current, null);                         // the toasts went stale meanwhile
console.log('notch_activity (actions): ok');

// idle gag: only on a free notch, never queued, dropped when pushed aside or suspended
let d = N.empty();
d = N.request(d, 'idle', 'gag', { durationMs: 6000 }, 0, false);
assert.strictEqual(d.current.type, 'idle');
assert.strictEqual(d.current.durationMs, 6000);
d = N.request(d, 'peek', 'trackX', {}, 10, false);
assert.strictEqual(d.current.type, 'peek');
assert.strictEqual(d.queue.length, 0);                       // the gag is not resumed later
d = N.request(d, 'idle', 'gag', {}, 20, false);
assert.strictEqual(d.current.type, 'peek');                  // busy notch: the gag is skipped
assert.strictEqual(d.queue.length, 0);
assert.strictEqual(N.request(N.empty(), 'idle', 'gag', {}, 0, true).current, null);   // held open
let e2 = N.request(N.empty(), 'idle', 'gag', {}, 0, false);
assert.strictEqual(N.suspend(e2).queue.length, 0);
console.log('notch_activity (idle): ok');
