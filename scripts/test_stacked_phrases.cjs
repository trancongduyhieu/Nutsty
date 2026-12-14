const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const context = vm.createContext({});
vm.runInContext(fs.readFileSync(__dirname + '/../components/stacked_phrases.js', 'utf8')
    .replace(/^\.pragma.*$/m, ''), context);
const { duet, groups } = context;
function parse(text, source = text) {
    return duet(text, source.split(' ').map((w, i) => ({ w, s: i, e: i + 0.8 })));
}
const answer = parse('mình đi (đi đâu?) thật xa', 'mình đi đi đâu? thật xa');
assert.equal(answer.map(r => r.text).join('|'), 'mình|đi|đi đâu?|thật|xa');
assert.equal(answer[2].start, 2);
assert.equal(answer[2].backing, true);
assert.equal(groups(answer).length, 1);
assert.equal(groups(parse('(oh) đêm (yeah) nay (ooh)'))[0].length, 5);
assert.equal(parse('（chỉ em thôi）')[0].text, 'chỉ em thôi');
assert.equal(parse('một (câu chưa đóng'), null);
assert.equal(parse('em (nhé) ơi','em ơi').map(r => r.start).join(','), '0,0.5,1');
for (let n = 1; n <= 100; ++n) {
    const pages = groups(Array.from({length:n}, (_,i) => ({text:String(i)})));
    assert.equal(pages.flat().length, n);
    assert(pages.every(p => p.length <= 5 && p.length !== 2 && (n < 12 || p.length >= 4)));
}
console.log('Stacked phrases PASS');
