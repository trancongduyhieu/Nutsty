// node scripts/test_shortcuts.cjs
const fs = require("fs");
const path = require("path");
const assert = require("assert");
const src = fs.readFileSync(path.join(__dirname, "../components/shortcuts.js"), "utf8").replace(".pragma library", "");
const S = new Function(src + "; return { GROUPS, capLabel, stepVolume, stepSeek, isTextItem, claimsKeys };")();

// every entry has both languages and at least one key combo; ids are unique
const ids = new Set();
for (const g of S.GROUPS) {
  assert.ok(g.vi && g.en, g.id);
  for (const it of g.items) {
    assert.ok(it.vi && it.en && it.keys.length > 0, it.id);
    assert.ok(!ids.has(it.id), "duplicate " + it.id);
    ids.add(it.id);
  }
}

assert.strictEqual(S.capLabel("Space", true), "Phím cách");
assert.strictEqual(S.capLabel("Space", false), "Space");
assert.strictEqual(S.capLabel("Ctrl", true), "Ctrl");

assert.strictEqual(S.stepVolume(50, 1), 55);
assert.strictEqual(S.stepVolume(98, 1), 100);
assert.strictEqual(S.stepVolume(3, -1), 0);
assert.strictEqual(S.stepVolume(52, -1), 45);   // 52 snaps to 50 first

assert.strictEqual(S.stepSeek(10, 200, 1), 15);
assert.strictEqual(S.stepSeek(3, 200, -1), 0);
assert.strictEqual(S.stepSeek(198, 200, 1), 199);
assert.strictEqual(S.stepSeek(100, 0, 1), 105);  // unknown length still goes forward

assert.ok(S.isTextItem({ cursorPosition: 0 }));
assert.ok(!S.isTextItem({ width: 1 }));
assert.ok(!S.isTextItem(null));

const ruler = { claimsKeys: true, parent: null };
assert.ok(S.claimsKeys({ parent: { parent: ruler } }));
assert.ok(!S.claimsKeys({ parent: { parent: null } }));

console.log("shortcuts ok");
