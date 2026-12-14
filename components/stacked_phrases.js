.pragma library

// Some feeds keep parentheses only in line.text. Map the printed words to
// timed syllables by character offset, ignoring spaces and bracket tokens.
function duet(text, words) {
    if (!/[（(]/.test(text)) return null;
    const clean = s => s.replace(/[()（）\s]/g, "").toLowerCase();
    const times = [];
    let joined = "";
    for (const word of words) {
        const part = clean(word.w);
        joined += part;
        for (let i = 0; i < part.length; ++i) times.push(word.s);
    }
    if (!joined) return null;
    const printed = clean(text);
    const chunks = text.match(/[(（][^()（）]+[)）]|[^()（）\s]+|[()（）]/g) || [];
    // A feed may omit the replies from its timestamps. Keep the lead on
    // its own clock and interpolate each reply in the gap between leads.
    const leadOnly = joined !== printed && joined === clean(text.replace(/[(（][^()（）]+[)）]/g, ""));
    const rows = [];
    let offset = 0;
    for (const chunk of chunks) {
        if (/^[()（）]$/.test(chunk)) return null;
        const backing = /^[（(]/.test(chunk);
        const value = backing ? chunk.slice(1,-1).trim() : chunk;
        if (!value) continue;
        const pos = joined === printed ? offset : Math.floor(offset * joined.length / printed.length);
        const start = leadOnly ? (backing ? null : times[offset]) : times[Math.min(pos, times.length-1)];
        if (!backing && rows.length && /^[.,!?…。，！？]+$/.test(value))
            rows[rows.length-1].text += value;
        else rows.push({text:value, start, backing});
        if (!leadOnly || !backing) offset += clean(value).length;
    }
    if (leadOnly) {
        for (let i = 0; i < rows.length; ++i) {
            if (!rows[i].backing) continue;
            const before = i ? rows[i-1].start : times[0];
            const after = rows.slice(i+1).find(r => !r.backing);
            rows[i].start = (before + (after ? after.start : words[words.length-1].e)) / 2;
        }
    }
    return rows.some(r => r.backing) ? rows : null;
}

// Keep the call and its answer together. A backing phrase doesn't consume a
// lead slot. Limit crowded sections to six rows including replies.
function groups(units) {
    if (units.length <= 6 && units.some(u => u.backing)) return [units];
    const pages = [];
    let left = units.filter(u => !u.backing).length;
    let first = 0;
    while (first < units.length) {
        const size = left === 0 ? 0 : left === 2 ? 1 : left === 6 ? 5
            : Math.ceil(left / Math.ceil(left / 5));
        let used = 0, last = first;
        while (last < units.length && last-first < 6) {
            if (!units[last].backing) {
                if (used === size) break;
                ++used;
            }
            ++last;
        }
        pages.push(units.slice(first,last));
        first = last;
        left -= used;
    }
    return pages;
}
