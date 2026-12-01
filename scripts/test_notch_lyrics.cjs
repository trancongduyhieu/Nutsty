// node scripts/test_notch_lyrics.cjs
const fs = require("fs");
const path = require("path");
const assert = require("assert");
const src = fs.readFileSync(path.join(__dirname, "../components/notch_lyrics.js"), "utf8").replace(".pragma library", "");
const L = new Function(src + "; return { isTimed, lineIndexAt, wordsOf, textOf, sweepAt };")();

const lines = [
  { time: 2, text: "Một hai ba", hasWords: true, words: [
    { text: "Một ", start: 2, end: 2.5 }, { text: "hai ", start: 2.5, end: 3 }, { text: "ba", start: 3, end: 4 }] },
  { time: 4.2, text: "Câu thứ hai" },
  { time: 6, text: "", isInterlude: true },
  { time: 12, text: "Sau quãng nghỉ", endTime: 14 },
  { time: 30, text: "Cuối" },
];

assert.ok(L.isTimed(lines));
assert.ok(!L.isTimed([{ time: 0, text: "a" }, { time: 0, text: "b" }]));

assert.strictEqual(L.lineIndexAt(lines, 1, 40), -1);    // before the first line: dots
assert.strictEqual(L.lineIndexAt(lines, 2.1, 40), 0);
assert.strictEqual(L.lineIndexAt(lines, 4.1, 40), 0);   // held until the next line starts
assert.strictEqual(L.lineIndexAt(lines, 5, 40), 1);
assert.strictEqual(L.lineIndexAt(lines, 7, 40), -1);    // interlude
assert.strictEqual(L.lineIndexAt(lines, 13, 40), 3);
assert.strictEqual(L.lineIndexAt(lines, 14.5, 40), 3);  // just ended: still shown
assert.strictEqual(L.lineIndexAt(lines, 20, 40), -1);   // long gap after it: dots
assert.strictEqual(L.lineIndexAt(null, 3, 0), -1);

const w0 = L.wordsOf(lines[0], 4.2);
assert.deepStrictEqual(w0.map(w => w.w), ["Một", "hai", "ba"]);
assert.strictEqual(w0[2].s, 3);
assert.strictEqual(L.textOf(w0), "Một hai ba");

const w1 = L.wordsOf(lines[1], 12);
assert.deepStrictEqual(w1.map(w => w.w), ["Câu", "thứ", "hai"]);
assert.strictEqual(w1[0].s, 4.2);
assert.ok(w1[2].e < 12, "a line-synced line is sung before the next starts");
for (let i = 1; i < w1.length; i++) assert.ok(Math.abs(w1[i].s - w1[i - 1].e) < 1e-9);
assert.deepStrictEqual(L.wordsOf(lines[2], 12), []);

const xs = [[0, 10], [14, 24], [28, 40]];
assert.strictEqual(L.sweepAt(w0, xs, 1, 40), 0);
assert.strictEqual(L.sweepAt(w0, xs, 2.25, 40), 5);
assert.strictEqual(L.sweepAt(w0, xs, 2.5, 40), 14);
assert.strictEqual(L.sweepAt(w0, xs, 9, 40), 40);

console.log("notch lyrics ok");
