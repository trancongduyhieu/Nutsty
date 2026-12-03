// Unit tests for components/gacha_logic.js (the notch's song gacha):
//   node scripts/test_gacha.cjs
const fs = require('fs'), vm = require('vm'), assert = require('assert');
const src = fs.readFileSync(__dirname + '/../components/gacha_logic.js', 'utf8').replace(/^\.pragma.*$/m, '');
const G = vm.createContext({});
vm.runInContext(src, G);

// a seeded rand so rolls are repeatable
function seeded(seed) { let s = seed >>> 0; return () => ((s = (s * 1664525 + 1013904223) >>> 0) / 4294967296); }
const song = (id, cover = true) => ({ videoId: id, image: cover ? 'https://x/' + id + '.jpg' : '' });
const coverOf = t => t.image || '';
const keyOf = t => t.videoId;

// pool: flattened, no blank covers, each song once
const pool = G.buildPool([[song('a'), song('b'), song('c', false)], [song('b'), song('d'), null], undefined], coverOf, keyOf);
assert.deepStrictEqual(Array.from(pool, keyOf), ['a', 'b', 'd']);

const big = Array.from({ length: 25 }, (_, i) => song('s' + i));
const cands = G.pickCandidates(big, seeded(1));
assert.strictEqual(cands.length, 10);
assert.strictEqual(new Set(cands.map(keyOf)).size, 10);
assert.strictEqual(G.pickCandidates(big.slice(0, 4), seeded(1)).length, 4);

// reel distance wraps around the reel
assert.strictEqual(G.reelDistance(3, 3, 10), 0);
assert.strictEqual(G.reelDistance(4, 3, 10), -1);
assert.strictEqual(G.reelDistance(9, 0, 10), 1);
assert.strictEqual(G.reelDistance(0, 9.5, 10), -0.5);

// refresh swaps only the covers more than 2.5 slots from the pointer, never for one already on the reel
const fresh = G.refreshHidden(cands, big, 0, keyOf, seeded(7));
assert.strictEqual(fresh.length, 10);
for (const i of [0, 1, 2, 8, 9]) assert.strictEqual(keyOf(fresh[i]), keyOf(cands[i]));
for (const i of [3, 4, 5, 6, 7]) assert.notStrictEqual(keyOf(fresh[i]), keyOf(cands[i]));
assert.strictEqual(new Set(fresh.map(keyOf)).size, 10);
// nothing spare: the reel keeps its songs
assert.deepStrictEqual(Array.from(G.refreshHidden(cands, cands, 0, keyOf, seeded(3)), keyOf), Array.from(cands, keyOf));

// a roll lands its winner under the pointer, after whole turns, within 3.5-9 s
for (let seed = 1; seed < 200; seed++) {
    const r = seeded(seed), start = seed % 23;
    const p = G.planRoll(start, 10, r, false);
    assert.ok(p.durationMs >= 3500 && p.durationMs <= 9000, 'duration ' + p.durationMs);
    assert.strictEqual(G.indexAt(p.landing, 10), p.winner);
    assert.ok(p.landing - start >= 10 * (2 + Math.floor(p.durationMs / 2500)), 'spins');
    assert.ok(p.landing - start < 10 * (3 + Math.floor(p.durationMs / 2500)), 'no extra turn');
}
const lite = G.planRoll(0, 6, seeded(5), true);
assert.strictEqual(lite.durationMs, 1500);
assert.strictEqual(G.indexAt(lite.landing, 6), lite.winner);

// invites: only after 45 s of quiet, at most once per half hour, and with enough songs
const now = 10_000_000;
assert.strictEqual(G.shouldInvite(now, now - 44_000, 0, 10), false);
assert.strictEqual(G.shouldInvite(now, now - 46_000, 0, 10), true);
assert.strictEqual(G.shouldInvite(now, now - 46_000, now - 29 * 60_000, 10), false);
assert.strictEqual(G.shouldInvite(now, now - 46_000, now - 31 * 60_000, 10), true);
assert.strictEqual(G.shouldInvite(now, now - 46_000, 0, 3), false);

console.log('gacha: OK');
