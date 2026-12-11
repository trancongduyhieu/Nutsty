.pragma library
// Original demo lyrics written for the Nutsty trailer (not from any song). Two singers answer each
// other, a backing line sits in brackets, then both sing together.
// Each line can supply explicit per-word durations so quick pickups flow naturally into held notes
// (>= 0.85s), triggering Nutsty's real AppleMusicWordFlow rolling wave lift + phosphor bloom.
// [agent, isBackground, text, startSeconds, lengthSeconds, optionalWordWeights]
var SCRIPT = {
    vi: [
        ["v1", false, "Mình đi qua phố đêm nay", 0.6, 2.5, [0.22, 0.20, 0.22, 0.36, 0.35, 1.15]],
        ["v1", true, "(đêm nay, đêm nay)", 3.15, 1.35, [0.28, 0.38, 0.28, 0.41]],
        ["v2", false, "Tay em còn ấm trong tay", 4.55, 2.55, [0.24, 0.22, 0.24, 0.42, 0.28, 1.15]],
        ["v2", true, "(còn ấm trong tay)", 7.15, 1.25, [0.24, 0.32, 0.24, 0.45]],
        ["v1", false, "Nói đi, đừng ngại ngùng", 8.45, 2.35, [0.30, 0.24, 0.24, 0.37, 1.20]],
        ["v2", false, "Anh nghe, anh nghe mà", 10.85, 2.25, [0.22, 0.36, 0.22, 0.30, 1.15]],
        ["v1000", false, "Hát cùng nhau tới khi trời sáng", 13.15, 3.15, [0.32, 0.22, 0.28, 0.24, 0.24, 0.40, 1.45]],
        ["v1000", true, "(trời sáng rồi)", 16.35, 1.55, [0.35, 0.45, 0.75]],
        ["v1", false, "Mình đi qua phố đêm nay", 18.0, 2.5, [0.22, 0.20, 0.22, 0.36, 0.35, 1.15]],
        ["v2", false, "Tay em còn ấm trong tay", 20.6, 2.55, [0.24, 0.22, 0.24, 0.42, 0.28, 1.15]],
    ],
    en: [
        ["v1", false, "Walking through the city lights", 0.6, 2.5, [0.32, 0.24, 0.18, 0.56, 1.20]],
        ["v1", true, "(city lights, city lights)", 3.15, 1.35, [0.30, 0.38, 0.28, 0.39]],
        ["v2", false, "Hold my hand, it feels so right", 4.55, 2.55, [0.24, 0.20, 0.26, 0.18, 0.30, 0.22, 1.15]],
        ["v2", true, "(feels so right)", 7.15, 1.25, [0.34, 0.28, 0.63]],
        ["v1", false, "Say it, don't be shy", 8.45, 2.35, [0.28, 0.22, 0.30, 0.30, 1.25]],
        ["v2", false, "I'm here, I'm listening", 10.85, 2.25, [0.24, 0.42, 0.24, 1.35]],
        ["v1000", false, "We sing until the morning sky", 13.15, 3.15, [0.22, 0.36, 0.30, 0.20, 0.62, 1.45]],
        ["v1000", true, "(morning sky)", 16.35, 1.55, [0.55, 1.00]],
        ["v1", false, "Walking through the city lights", 18.0, 2.5, [0.32, 0.24, 0.18, 0.56, 1.20]],
        ["v2", false, "Hold my hand, it feels so right", 20.6, 2.55, [0.24, 0.20, 0.26, 0.18, 0.30, 0.22, 1.15]],
    ]
};

function build(lang, duet) {
    var rows = SCRIPT[lang] || SCRIPT.vi;
    var out = [];
    for (var i = 0; i < rows.length; i++) {
        var r = rows[i];
        var parts = r[2].split(" ");
        var durs = (r[5] && r[5].length === parts.length) ? r[5] : null;
        var per = r[4] / parts.length;
        var words = [];
        var cursor = r[3];
        for (var k = 0; k < parts.length; k++) {
            var dur = durs ? durs[k] : per;
            words.push({ text: parts[k], start: cursor, end: cursor + dur, duration: dur, hasSpace: true, isHeld: dur >= 0.85 });
            cursor += dur;
        }
        var line = { time: r[3], endTime: cursor, text: r[2], hasWords: true, isSynthetic: false, words: words };
        if (duet) {
            line.agent = r[0];
            if (r[1]) line.isBackground = true;
        }
        out.push(line);
    }
    return out;
}
