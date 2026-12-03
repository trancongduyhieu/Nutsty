// "Sắp phát" (up next, issue #13) in components/playback_engine.js: songs dropped on the notch or
// added from a menu play right after the current one, in order, before the rest and before shuffle.
// Run: node scripts/test_up_next.cjs
const fs = require('fs'), vm = require('vm'), assert = require('assert');
const sandbox = {
    console, Math, String, Array, Object, JSON, Number, Boolean, parseInt, parseFloat, isNaN, Date,
    I18n: { tr: (vi) => vi },
    Quickshell: { execDetached: () => {}, env: () => "" },
};
const PE = vm.createContext(Object.assign({}, sandbox));
vm.runInContext(fs.readFileSync(__dirname + '/../components/playback_engine.js', 'utf8'), PE);

const T = n => ({ title: "Song " + n, videoId: ("V" + n).padEnd(11, "x") });
const [A, B, C, D, E, F] = [1, 2, 3, 4, 5, 6].map(T);
const key = t => PE.trackKeyOf(t);
const names = list => list.map(t => t.title.replace("Song ", "")).join("");

function makeWin(queue, current) {
    const w = {
        currentTracks: queue.slice(), currentTrack: current, upNext: [], isShuffle: false, repeatMode: "off",
        shuffleNextPick: null, shufflePlayed: {}, listeningAlongFriend: null, activeCoListeners: [],
        isSleepTimerActive: false, played: [],
        isSameTrack: (a, b) => !!a && !!b && key(a) === key(b),
        playOnlineTrack(t) { w.currentTrack = t; w.played.push(t); },
        playTrack(t) { w.currentTrack = t; w.played.push(t); },
        rapidNavDebounceTimer: null, showToast() {},
    };
    return w;
}

// Up next sits right after the current song, in the order it was added
let w = makeWin([A, B, C, D], A);
let r = PE.enqueueUpNext(w, [D]);
assert.strictEqual(JSON.stringify(r.added), JSON.stringify([key(D)]));
assert.strictEqual(names(w.currentTracks), "1423");   // D was in the queue: it moves up, not doubled
PE.enqueueUpNext(w, [E]);
assert.strictEqual(names(w.currentTracks), "14523");
assert.strictEqual(w.upNext.map(e => e.track.title).join(","), "Song 4,Song 5");

// The current song and songs already waiting are not added again
r = PE.enqueueUpNext(w, [A, E]);
assert.strictEqual(r.added.length, 0);
assert.strictEqual(r.isCurrent, true);
assert.strictEqual(r.dupes, 1);

// "Phát tiếp theo" goes to the front of up next
PE.enqueueUpNext(w, [F], true);
assert.strictEqual(names(w.currentTracks), "164523");

// playNext plays up next first, even with shuffle on
w.isShuffle = true;
PE.playNext(w, false);
assert.strictEqual(w.currentTrack, F);
PE.pruneUpNext(w);
assert.strictEqual(w.upNext.length, 2);
PE.playNext(w, false);
assert.strictEqual(w.currentTrack, D);
PE.pruneUpNext(w);
assert.strictEqual(w.upNext.length, 1);
assert.strictEqual(PE.peekNextTrack(w), E);
w.isShuffle = false;

// Undo puts a pulled-up song back where it was; a new one leaves the queue
w = makeWin([A, B, C, D], A);
r = PE.enqueueUpNext(w, [D, E]);
assert.strictEqual(names(w.currentTracks), "14523");
PE.removeUpNext(w, r.added, true);
assert.strictEqual(names(w.currentTracks), "1234");
assert.strictEqual(w.upNext.length, 0);

// Removing from up next takes the song out of the queue
r = PE.enqueueUpNext(w, [C]);
PE.removeUpNext(w, [key(C)], false);
assert.strictEqual(names(w.currentTracks), "124");

// Reordering up next keeps the block right after the current song
w = makeWin([A, B], A);
PE.enqueueUpNext(w, [C, D, E]);
PE.moveUpNext(w, 2, 0);
assert.strictEqual(names(w.currentTracks), "15342");

// A new playlist replacing the queue keeps up next: once its first song plays, the block sits after it
w.currentTracks = [B, C, F];
assert.strictEqual(PE.pruneUpNext(w), false);          // the old song is not in it: wait for the new one
w.currentTrack = B;
assert.strictEqual(PE.pruneUpNext(w), "kept");
assert.strictEqual(names(w.currentTracks), "25346");
assert.strictEqual(PE.pruneUpNext(w), false);          // settled
PE.playNext(w, false);
assert.strictEqual(w.currentTrack, E);

// Removing a song from the queue on purpose takes it out of up next too
w = makeWin([A, B], A);
PE.enqueueUpNext(w, [C, D]);
PE.removeTrackFromQueue(w, C);
assert.strictEqual(w.upNext.length, 1);
assert.strictEqual(PE.pruneUpNext(w), false);
assert.strictEqual(names(w.currentTracks), "142");

// Nothing playing: the first song plays now, the rest wait
w = makeWin([], null);
r = PE.enqueueUpNext(w, [A, B, C]);
assert.strictEqual(r.playedNow, true);
assert.strictEqual(w.currentTrack, A);
assert.strictEqual(JSON.stringify(r.added), JSON.stringify([key(B), key(C)]));
assert.strictEqual(names(w.currentTracks), "123");

// Moving an up-next song elsewhere in the queue makes it an ordinary song
w = makeWin([A, B, C], A);
PE.enqueueUpNext(w, [D]);
PE.moveQueueTrack(w, 1, 3);
assert.strictEqual(w.upNext.length, 0);

// Picking a song by hand (playOnlineTrack: current first, then the queue becomes just that song,
// then radio fills in behind whatever follows it): up next stays right after the new song
w = makeWin([A, B, C], A);
PE.enqueueUpNext(w, [D, E]);
w.currentTrack = F;
assert.strictEqual(PE.pruneUpNext(w), false);           // F is not in the queue yet
w.currentTracks = [F];
assert.strictEqual(PE.pruneUpNext(w), "kept");
assert.strictEqual(names(w.currentTracks), "645");
w.currentTracks = w.currentTracks.concat([T(7), T(8)]); // radio
assert.strictEqual(PE.pruneUpNext(w), false);
PE.playNext(w, false);
assert.strictEqual(w.currentTrack, D);

// Going back one song is not a new queue: the block follows, quietly
w = makeWin([A, B, C], B);
PE.enqueueUpNext(w, [D]);
w.currentTrack = A;
assert.strictEqual(PE.pruneUpNext(w), true);
assert.strictEqual(names(w.currentTracks), "1423");

// "Trộn" shuffles only the songs waiting, keeps them right after the current song, and undoes
w = makeWin([A, B], A);
PE.enqueueUpNext(w, [C, D, E, F]);
let seq = [0.1, 0.9, 0.4, 0.7, 0.2], si = 0;
const before = PE.shuffleUpNext(w, () => seq[si++ % seq.length]);
assert.strictEqual(before.join(), [C, D, E, F].map(key).join());
assert.notStrictEqual(w.upNext.map(e => e.key).join(), before.join());
assert.strictEqual(names(w.currentTracks)[0], "1");
assert.strictEqual(names(w.currentTracks).slice(1, 5).split("").sort().join(""), "3456");
assert.strictEqual(names(w.currentTracks)[5], "2");
PE.orderUpNext(w, before);
assert.strictEqual(names(w.currentTracks), "134562");
// an unlucky random that keeps the order still moves something; one song cannot be shuffled
PE.shuffleUpNext(w, () => 0.999999);
assert.notStrictEqual(w.upNext.map(e => e.key).join(), before.join());
w = makeWin([A], A);
PE.enqueueUpNext(w, [B]);
assert.strictEqual(PE.shuffleUpNext(w), null);

console.log("up_next: OK");
