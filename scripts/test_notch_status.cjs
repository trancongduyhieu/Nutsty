// Unit tests for components/notch_status_logic.js (sleep timer chip, Hi-Res badge):
//   node scripts/test_notch_status.cjs
const fs = require('fs'), vm = require('vm'), assert = require('assert');
const src = fs.readFileSync(__dirname + '/../components/notch_status_logic.js', 'utf8').replace(/^\.pragma.*$/m, '');
const L = vm.createContext({});
vm.runInContext(src, L);

assert.strictEqual(L.countdown(0), '0:00');
assert.strictEqual(L.countdown(9), '0:09');
assert.strictEqual(L.countdown(1421), '23:41');
assert.strictEqual(L.countdown(3600), '1:00:00');
assert.strictEqual(L.countdown(5405), '1:30:05');
assert.strictEqual(L.countdown(-4), '0:00');

assert.strictEqual(L.sleepLeft(900, 1800), 0.5);
assert.strictEqual(L.sleepLeft(30, 0), 1);          // unknown length: a full ring
assert.strictEqual(L.sleepLeft(2000, 1800), 1);

// dozes off over the last minute only
assert.strictEqual(L.drowsy(600, 1800), 0);
assert.strictEqual(L.drowsy(60, 1800), 0);
assert.strictEqual(L.drowsy(30, 1800), 0.5);
assert.strictEqual(L.drowsy(0, 1800), 1);
// a 40 s timer: only its last 20 s
assert.strictEqual(L.drowsy(30, 40), 0);
assert.strictEqual(L.drowsy(10, 40), 0.5);
assert.strictEqual(L.drowsy(10, 0), 0);

const tidal = (o) => Object.assign({ source: 'tidal', lossless: true, codec: 'FLAC' }, o);
assert.strictEqual(L.hiResTier(tidal({ bit_depth: 24, sample_rate: 96000 })), 'hires');
assert.strictEqual(L.hiResTier(tidal({ bit_depth: 24, sample_rate: 44100 })), 'hires');
assert.strictEqual(L.hiResTier(tidal({ bit_depth: 16, sample_rate: 44100 })), 'lossless');
assert.strictEqual(L.hiResTier(tidal({})), 'lossless');
assert.strictEqual(L.hiResTier(tidal({ lossless: false })), '');
assert.strictEqual(L.hiResTier(tidal({ lossless_suspended: true })), '');
assert.strictEqual(L.hiResTier({ source: 'local', lossless: true, bit_depth: 24 }), '');
assert.strictEqual(L.hiResTier(null), '');


console.log('notch_status: OK');
