.pragma library

// Lightning arcs between neighbouring EQ thumbs while a band is dragged.
// Midpoint displacement (Krazydad / Tuts+ 2D lightning): offset the midpoint
// perpendicular to the segment, halve the offset, recurse.

var JITTER_PER_SPACING = 0.22; // displacement as a share of the band spacing (user picked in the demo)
var MIN_DETAIL = 2;            // stop subdividing below this offset, in px
var BRANCH_CHANCE = 0.18;
var RISE = 0.2;                // energy gained per frame while dragging
var FALL = 0.05;               // share of the gap to 0 lost per frame after release
var AFTERGLOW_FRAMES = 20;     // frames held at full energy after release

function bolt(a, b, disp, rand, out) {
    if (disp < MIN_DETAIL) { out.push(b); return; }
    var dx = b.x - a.x, dy = b.y - a.y;
    var len = Math.sqrt(dx * dx + dy * dy) || 1;
    var off = (rand() - 0.5) * disp;
    var m = { x: (a.x + b.x) / 2 - dy / len * off, y: (a.y + b.y) / 2 + dx / len * off };
    bolt(a, m, disp / 2, rand, out);
    bolt(m, b, disp / 2, rand, out);
}

function boltPath(a, b, disp, rand) {
    var out = [a];
    bolt(a, b, disp, rand || Math.random, out);
    return out;
}

// How strongly segment i (thumb i -> i+1) burns when band `drag` is held: 1 next to it, fading out.
function nearness(i, drag) {
    if (drag < 0) return 1;
    var d = Math.min(Math.abs(i - drag), Math.abs(i + 1 - drag));
    return Math.max(0.3, 1 - d * 0.3);
}

// One frame: [{ points, alpha }] arcs plus thinner branches. Segments flicker by being skipped.
function buildFrame(thumbs, drag, spacing, energy, rand) {
    rand = rand || Math.random;
    var arcs = [], branches = [];
    if (!thumbs || thumbs.length < 2 || energy <= 0.02) return { arcs: arcs, branches: branches };
    var jitter = spacing * JITTER_PER_SPACING * (0.5 + energy * 0.5);
    for (var i = 0; i < thumbs.length - 1; i++) {
        var near = nearness(i, drag);
        if (rand() > 0.8 * near + 0.2) continue;
        var pts = boltPath(thumbs[i], thumbs[i + 1], jitter * near, rand);
        arcs.push({ points: pts, alpha: energy * near });
        if (rand() < BRANCH_CHANCE * near * energy) {
            var k = pts[pts.length >> 1];
            var end = { x: k.x + (rand() - 0.5) * spacing * 0.5, y: k.y + (rand() - 0.5) * spacing * 0.65 };
            branches.push({ points: boltPath(k, end, jitter * 0.5, rand), alpha: energy * near * 0.6 });
        }
    }
    return { arcs: arcs, branches: branches };
}

// Energy step: rises while held, holds for the afterglow, then eases to 0.
function stepEnergy(energy, held, afterglow) {
    if (held || afterglow > 0) return Math.min(1, energy + RISE);
    var next = energy - energy * FALL;
    return next < 0.02 ? 0 : next;
}

// Split arcs into a strong and a weak layer (one ShapePath each holds a single colour).
function layers(items, threshold) {
    var strong = [], weak = [], sa = 0, wa = 0;
    for (var i = 0; i < items.length; i++) {
        var it = items[i];
        if (it.alpha >= threshold) { strong.push(it.points); sa = Math.max(sa, it.alpha); }
        else { weak.push(it.points); wa = Math.max(wa, it.alpha); }
    }
    return { strong: strong, strongAlpha: sa, weak: weak, weakAlpha: wa };
}
