.pragma library

// What the center notch is showing below its row: one activity at a time, by priority.
// Modeled on V-Notch's CompactPillArbiter (Apache-2.0): a higher or equal priority takes
// over, a lower one waits; each activity carries a token so a stale timer cannot end its
// successor. While the user holds the notch open (mood island) everything waits.
// State: { current: activity|null, queue: [activity], nextToken: int }
// Activity: { type: "toast"|"peek"|"action", priority, token, key, payload, durationMs, staleMs, at }
// "action" is a card with buttons (friend suggestion, listen invite, resume): it outranks the
// rest, lasts payload.durationMs, and is never dropped for age before that time is up.
// "friend" is a friend's new song or note (friend_peek.js): ranks with the track peek, lasts
// payload.durationMs, and is dropped rather than shown late or brought back.
// "idle" is the easter egg when the user has been away (NotchIdleGag): lowest priority, shown only
// when the notch is free, never queued, and dropped (not resumed) when anything else arrives.
// "gacha" is a song roll the user asked for (NotchGacha): it outranks everything, lasts until the
// owner finishes it (payload.durationMs is only a ceiling), and is dropped, not resumed, if pushed aside.

var PEEK_MS = 2800;
var TOAST_MS = 3200;
var STALE_MS = 6000;   // a queued activity older than this is dropped instead of shown late

function priorityOf(type, payload) {
    if (type === "gacha") return 5;
    if (type === "action") return 4;
    if (type === "toast") return payload && payload.kind === "error" ? 3 : 2;
    if (type === "peek" || type === "friend") return 1;
    return 0;   // idle
}

function empty() { return { current: null, queue: [], nextToken: 1 }; }

function make(state, type, key, payload, now) {
    return {
        type: type,
        priority: priorityOf(type, payload),
        token: state.nextToken,
        key: key || "",
        payload: payload || {},
        durationMs: (type === "action" || type === "idle" || type === "friend" || type === "gacha") ? Math.max(1000, Number(payload && payload.durationMs) || 8000) : (type === "peek" ? PEEK_MS : TOAST_MS),
        staleMs: type === "action" ? Math.max(STALE_MS, Number(payload && payload.durationMs) || 8000) : STALE_MS,
        at: now
    };
}

// Same type and key replace each other wherever they are (a newer track change, a repeated toast).
function withoutKey(list, type, key) {
    var out = [];
    for (var i = 0; i < list.length; i++)
        if (!(list[i].type === type && list[i].key === key)) out.push(list[i]);
    return out;
}

function sortQueue(q) {
    // highest priority first, then oldest first
    return q.slice().sort(function (a, b) { return b.priority - a.priority || a.at - b.at; });
}

// Returns the new state. `blocked` = the user holds the notch open.
function request(state, type, key, payload, now, blocked) {
    // the idle gag only plays on a free notch; it never waits for one
    if (type === "idle" && (blocked || state.current)) return state;
    // the gacha's winner starts playing while the gacha is still showing it with its name:
    // its peek would only show the same song a second time once the gacha closes
    if (type === "peek" && state.current && state.current.type === "gacha") return state;
    var act = make(state, type, key, payload, now);
    var next = { current: state.current, queue: withoutKey(state.queue, type, act.key), nextToken: state.nextToken + 1 };
    // a peek only matters for the newest track: drop any older peek waiting
    if (type === "peek") {
        var q = [];
        for (var i = 0; i < next.queue.length; i++) if (next.queue[i].type !== "peek") q.push(next.queue[i]);
        next.queue = q;
    }
    var cur = next.current;
    if (!blocked && (!cur || act.priority >= cur.priority || (cur.type === act.type && cur.key === act.key))) {
        // a toast or card that is pushed aside comes back after; a pushed-aside peek is just dropped,
        // and so is a toast replaced by a newer toast of its own rank (Liked, then Unliked: the
        // newer one says what is true now, so the old one must not come back after it)
        if (cur && !transient(cur) && !(cur.type === act.type && cur.key === act.key) && !supersedes(act, cur))
            next.queue = sortQueue(next.queue.concat([cur]));
        next.current = act;
    } else {
        next.queue = sortQueue(next.queue.concat([act]));
    }
    return next;
}

// a newer toast of the same rank takes the place of the one showing
function supersedes(act, cur) { return act.type === "toast" && cur.type === "toast" && act.priority === cur.priority; }

// a peek or the idle gag that loses the notch is dropped, not brought back later
function transient(a) { return a.type === "peek" || a.type === "idle" || a.type === "friend" || a.type === "gacha"; }

// The current activity ended (its timer, or a click). Ignores stale tokens.
function finish(state, token, now, blocked) {
    if (!state.current || state.current.token !== token) return state;
    return advance({ current: null, queue: state.queue, nextToken: state.nextToken }, now, blocked);
}

// Pull the next fresh activity from the queue when nothing shows and the notch is free.
function advance(state, now, blocked) {
    if (state.current || blocked) return state;
    var q = state.queue.slice();
    while (q.length > 0) {
        var head = q.shift();
        if (now - head.at <= (head.staleMs || STALE_MS)) {
            head = Object.assign({}, head, { at: now });
            return { current: head, queue: q, nextToken: state.nextToken };
        }
    }
    return { current: null, queue: q, nextToken: state.nextToken };
}

// The user opened the notch: whatever showed goes back to the queue (a peek is dropped).
function suspend(state) {
    if (!state.current) return state;
    var q = !transient(state.current) ? sortQueue(state.queue.concat([state.current])) : state.queue;
    return { current: null, queue: q, nextToken: state.nextToken };
}

// Remove an activity by type and key wherever it is (a card answered or withdrawn elsewhere).
function drop(state, type, key, now, blocked) {
    var q = withoutKey(state.queue, type, key);
    var cur = state.current;
    if (cur && cur.type === type && cur.key === key)
        return advance({ current: null, queue: q, nextToken: state.nextToken }, now, blocked);
    return { current: cur, queue: q, nextToken: state.nextToken };
}

// Keys of one type still alive (showing or waiting): the owner compares before and after a
// change to learn which cards vanished without an answer (timed out, too old).
function keysOf(state, type) {
    var out = [];
    if (state.current && state.current.type === type) out.push(state.current.key);
    for (var i = 0; i < state.queue.length; i++) if (state.queue[i].type === type) out.push(state.queue[i].key);
    return out;
}

// Average progress (0..1) of active downloads, -1 when none is running.
// tasks: { id: { state, progress (0..100) } }, active states are 1 (queued) and 2 (downloading).
function downloadProgress(tasks) {
    if (!tasks) return -1;
    var n = 0, sum = 0;
    for (var k in tasks) {
        var t = tasks[k];
        if (!t || (t.state !== 1 && t.state !== 2)) continue;
        n++;
        sum += Math.max(0, Math.min(100, Number(t.progress) || 0));
    }
    return n === 0 ? -1 : sum / n / 100;
}
