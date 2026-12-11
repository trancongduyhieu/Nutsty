"use strict";
const fs = require("fs");
const vm = require("vm");
const assert = require("assert");

const lib = JSON.parse(fs.readFileSync("library.json", "utf8"));

function loadLibraryTimeline() {
    const src = fs.readFileSync("components/library_timeline.js", "utf8")
        .replace(/^\.pragma library\s*/m, "");
    const ctx = { Date, Math, Array, Object, String, Number, Boolean, RegExp, parseInt, isNaN };
    vm.runInNewContext(src + "\nthis._ex = { sortTracks, buildGroups, railEntries, matches, initial };", ctx);
    return ctx._ex;
}

function loadPlaybackEngine() {
    const src = fs.readFileSync("components/playback_engine.js", "utf8")
        .replace(/^\.pragma library\s*/m, "")
        .replace(/^\.import .*$/gm, "");
    const ctx = {
        console, Date, Math, JSON, Array, Object, String, Number, Boolean, isFinite,
        Quickshell: { execDetached: () => {} },
        I18n: { tr: (v) => v },
        AppConfig: {},
    };
    vm.runInNewContext(src + "\nthis._ex = { syncQueueOrder: (typeof syncQueueOrder === 'function' ? syncQueueOrder : undefined), chooseNextIndex, enqueueUpNext, pruneUpNext, trackKeyOf };", ctx);
    return ctx._ex;
}

const T = loadLibraryTimeline();
const P = loadPlaybackEngine();

let failed = 0;
function test(name, fn) {
    try {
        fn();
        console.log("PASS:", name);
    } catch (e) {
        failed++;
        console.log("FAIL:", name, "\n  ->", e.message);
    }
}

// 1. D / Đ / D duplicate letter group bug on real library.json
test("Title sort groups D and Đ without splitting D into two groups", () => {
    const sorted = T.sortTracks(lib, "title", false);
    const groups = T.buildGroups(sorted, "title", Date.now()).groups;
    const labels = groups.map(g => g.vi);
    const dupes = labels.filter((v, i, a) => a.indexOf(v) !== i);
    assert.deepStrictEqual(Array.from(dupes), [], "Duplicate letter groups found: " + JSON.stringify(dupes) + " in " + labels.join(" "));
    const iD = labels.indexOf("D");
    const iDd = labels.indexOf("Đ");
    assert.ok(iD !== -1 && iDd === iD + 1, "Expected Đ right after D, got " + labels.join(" "));
});

// 2. Changing sort while playing Stay with me (recent -> title A-Z) updates queue so Next is Tháng Tư
test("syncQueueOrder updates active queue when sort changes from recent to title A-Z", () => {
    assert.strictEqual(typeof P.syncQueueOrder, "function", "PlaybackEngine.syncQueueOrder is missing");
    const recent = T.sortTracks(lib, "recent", true);
    const byTitle = T.sortTracks(lib, "title", false);
    const stay = recent.find(t => (t.name || "").toLowerCase().includes("stay with me"));
    assert.ok(stay, "Stay with me not found in library.json");

    const win = {
        currentTrack: stay,
        currentTracks: recent.slice(),
        playingPlaylistId: "downloads",
        upNext: [],
        isShuffle: false,
        repeatMode: "off",
        shuffleNextPick: null,
        isSameTrack: (a, b) => a && b && a.path === b.path,
    };

    // Before sync: Next would be Run Free (recent order)
    const curBefore = win.currentTracks.findIndex(t => win.isSameTrack(t, win.currentTrack));
    const nextBefore = win.currentTracks[P.chooseNextIndex(win, curBefore, true)];
    assert.ok((nextBefore.name || "").includes("Run Free"), "Expected Run Free before sort sync");

    // User switches sort to title A-Z -> queue syncs
    P.syncQueueOrder(win, byTitle);
    const curAfter = win.currentTracks.findIndex(t => win.isSameTrack(t, win.currentTrack));
    const nextAfter = win.currentTracks[P.chooseNextIndex(win, curAfter, true)];
    assert.ok(
        (nextAfter.name || "").includes("Tháng Tư Là Lời Nói Dối Của Em"),
        "Expected Tháng Tư Là Lời Nói Dối Của Em after title sort sync, got: " + nextAfter.name
    );
});

// 3. Re-sorting preserves user's manual Up Next block right after current track
test("syncQueueOrder preserves Up Next block while reordering remaining tracks", () => {
    assert.strictEqual(typeof P.syncQueueOrder, "function", "PlaybackEngine.syncQueueOrder is missing");
    const recent = T.sortTracks(lib, "recent", true);
    const byTitle = T.sortTracks(lib, "title", false);
    const stay = recent.find(t => (t.name || "").toLowerCase().includes("stay with me"));
    const manual = recent.find(t => (t.name || "").includes("Lạc Trôi")) || recent[10];

    const win = {
        currentTrack: stay,
        currentTracks: recent.slice(),
        playingPlaylistId: "downloads",
        upNext: [],
        isShuffle: false,
        repeatMode: "off",
        shuffleNextPick: null,
        isSameTrack: (a, b) => a && b && a.path === b.path,
    };
    P.enqueueUpNext(win, [manual], true);
    P.syncQueueOrder(win, byTitle);

    const curIdx = win.currentTracks.findIndex(t => win.isSameTrack(t, win.currentTrack));
    assert.strictEqual(win.currentTracks[curIdx + 1].path, manual.path, "Up Next track must stay immediately after current");
    assert.ok(
        (win.currentTracks[curIdx + 2].name || "").includes("Tháng Tư Là Lời Nói Dối Của Em"),
        "Track after Up Next should follow new A-Z order, got: " + win.currentTracks[curIdx + 2].name
    );
});

// 4. Reordering tracks inside a custom playlist syncs active queue
test("syncQueueOrder updates custom playlist order when tracks are moved up/down", () => {
    assert.strictEqual(typeof P.syncQueueOrder, "function", "PlaybackEngine.syncQueueOrder is missing");
    const a = { path: "ytdl://a", videoId: "a", title: "A" };
    const b = { path: "ytdl://b", videoId: "b", title: "B" };
    const c = { path: "ytdl://c", videoId: "c", title: "C" };
    const win = {
        currentTrack: a,
        currentTracks: [a, b, c],
        playingPlaylistId: "pl_1",
        upNext: [],
        isShuffle: false,
        repeatMode: "off",
        shuffleNextPick: null,
        isSameTrack: (x, y) => x && y && x.path === y.path,
    };
    P.syncQueueOrder(win, [a, c, b]);
    const nextIdx = P.chooseNextIndex(win, 0, true);
    assert.strictEqual(win.currentTracks[nextIdx].videoId, "c", "Next should be C after reorder");
});

// 5. MainTrackGrid exposes fullSortedTracks separate from search-filtered sortedTracks
test("MainTrackGrid keeps fullSortedTracks (unfiltered by search) for playback queue", () => {
    const gridSrc = fs.readFileSync("components/MainTrackGrid.qml", "utf8");
    assert.ok(gridSrc.includes("readonly property var fullSortedTracks"), "MainTrackGrid.qml missing fullSortedTracks property");
    assert.ok(gridSrc.includes("signal queueOrderChanged("), "MainTrackGrid.qml missing queueOrderChanged signal");
});

if (failed > 0) {
    console.log(`\n${failed} test(s) FAILED (bug reproduced).`);
    process.exit(1);
}
console.log("\nALL LIBRARY QUEUE ORDER TESTS PASSED.");
