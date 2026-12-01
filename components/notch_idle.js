.pragma library

// The idle easter egg in the center notch (NotchIdleGag.qml): when to play it and which gag.
// Plays while nothing is playing, the window is on screen and the pointer has not moved for
// FIRST_MS; once more after AGAIN_MS of the same stillness, never more than MAX_PER_STRETCH
// times until the user comes back. "nutsty" is the rare one.

var FIRST_MS = 3 * 60 * 1000;
var AGAIN_MS = 15 * 60 * 1000;
var MAX_PER_STRETCH = 2;
var NUTSTY_CHANCE = 0.12;

// text gags: a call that pops in and slides left, the line, and an ending flourish
// fx: "none" | "qmarks" (three question marks stacking, each bigger) | "qmark" | "dots"
var TEXT_GAGS = ["hey", "e", "alo", "o"];

// ms of stillness before play number `played` + 1, or -1 when this stretch is used up
function nextDelay(played) {
    if (played <= 0) return FIRST_MS;
    if (played < MAX_PER_STRETCH) return AGAIN_MS - FIRST_MS;
    return -1;
}

// rand in [0, 1); never the same gag twice in a row
function pick(rand, lastId) {
    if (rand < NUTSTY_CHANCE && lastId !== "nutsty") return "nutsty";
    var pool = [];
    for (var i = 0; i < TEXT_GAGS.length; i++) if (TEXT_GAGS[i] !== lastId) pool.push(TEXT_GAGS[i]);
    var r = (rand - NUTSTY_CHANCE) / (1 - NUTSTY_CHANCE);
    var idx = Math.min(pool.length - 1, Math.max(0, Math.floor(r * pool.length)));
    return pool[idx];
}

// how long the notch stays open for a gag (its own timeline plus a short hold at the end)
function durationOf(id) {
    if (id === "nutsty") return 6400;
    if (id === "hey") return 5600;
    return 4800;
}
