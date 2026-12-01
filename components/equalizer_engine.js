.pragma library
// 10-band graphic equalizer constants, 24 Liner presets, and pure helpers.

var EQ_BANDS = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];
var EQ_MIN_DB = -12;
var EQ_MAX_DB = 12;
var EQ_BAND_Q = 1.4;
var EQ_MAX_CUSTOM_PRESETS = 12;
var EQ_PRESET_NAME_MAX = 24;
var FLAT_EQ = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0];

var EQ_PRESET_CATEGORIES = ["enhance", "genre", "accent"];

var EQ_PRESETS = [
    {
        id: "hifi", category: "enhance",
        gains: [2, 1.5, 0.5, 0, -0.5, 0, 0.5, 1.5, 2, 2.5],
        vi: "Hi-Fi", en: "Hi-Fi",
        viHint: "Trầm đầy đặn, dải cao thoáng, giữ nguyên giọng hát",
        enHint: "Fuller lows and more air, mids untouched"
    },
    {
        id: "clarity", category: "enhance",
        gains: [0, 0, -0.5, -1.5, -1, 0, 1.5, 2, 1.5, 1],
        vi: "Rõ nét", en: "Clarity",
        viHint: "Giảm đục trung trầm, tách bạch nhạc cụ",
        enHint: "Removes low-mid mud, instruments separate better"
    },
    {
        id: "warmth", category: "enhance",
        gains: [1.5, 2, 1.5, 0.5, 0, 0, -0.5, -1, -1, -1.5],
        vi: "Ấm áp", en: "Warmth",
        viHint: "Âm ấm kiểu analog, làm dịu bản thu gắt",
        enHint: "Analog-like warmth, tames harsh bright masters"
    },
    {
        id: "spacious", category: "enhance",
        gains: [1, 1, 0, -1, -1.5, -1, 0, 1, 2, 2.5],
        vi: "Không gian", en: "Spacious",
        viHint: "Âm trường rộng mở và thoáng hơn",
        enHint: "A wider, more open stage"
    },
    {
        id: "headphones", category: "enhance",
        gains: [2.5, 2, 1, 0, -0.5, 0, 1, 1.5, 0.5, -0.5],
        vi: "Tai nghe", en: "Headphones",
        viHint: "Bù dải sub-bass và trung cao cho tai nghe",
        enHint: "Fills the typical headphone dips in sub bass and upper mids"
    },
    {
        id: "laptop", category: "enhance",
        gains: [-4, -1, 2, 2.5, 1, 0, 1, 1.5, 1, 0],
        vi: "Loa nhỏ", en: "Laptop",
        viHint: "Cho loa nhỏ: cắt sub-bass dư, tăng độ dày",
        enHint: "For small speakers: no wasted sub bass, more body"
    },
    {
        id: "night", category: "enhance",
        gains: [-2, -1.5, -0.5, 0, 0.5, 1, 1, 0, -1, -2],
        vi: "Ban đêm", en: "Night",
        viHint: "Nghe êm ban đêm: giảm ù và chói, lời vẫn rõ",
        enHint: "Quiet listening: less boom and sizzle, clear voices"
    },
    {
        id: "punch", category: "enhance",
        gains: [1, 2, 1.5, 0, -1.5, -0.5, 1, 1.5, 0.5, 0],
        vi: "Chắc gọn", en: "Punch",
        viHint: "Trống gọn và có lực hơn",
        enHint: "Tighter mix with a punchy kick and attack"
    },
    {
        id: "smooth", category: "enhance",
        gains: [0.5, 0.5, 0.5, 0, 0, 0, -1, -2, -1, 0],
        vi: "Mượt mà", en: "Smooth",
        viHint: "Làm dịu dải cao gắt khi nghe lâu",
        enHint: "Softens harsh highs for long listening"
    },

    {
        id: "pop", category: "genre",
        gains: [-1, 0, 1.5, 2.5, 2, 0.5, -0.5, 0, 1, 1.5],
        vi: "Pop", en: "Pop",
        viHint: "Giọng hát nổi phía trước, dải cao bóng bẩy",
        enHint: "Forward mids and a polished top"
    },
    {
        id: "rock", category: "genre",
        gains: [3, 2.5, 1, -0.5, -1, -0.5, 1, 2, 2.5, 2.5],
        vi: "Rock", en: "Rock",
        viHint: "Trống chắc nịch và guitar có lực",
        enHint: "Punchy drums and bite on the guitars"
    },
    {
        id: "hiphop", category: "genre",
        gains: [4, 3.5, 1.5, 0.5, -0.5, -0.5, 0.5, 0, 1, 1.5],
        vi: "Hip-Hop", en: "Hip-Hop",
        viHint: "Bass 808 nặng đô, vocal giữ bên trên",
        enHint: "Heavy 808s with vocals kept on top"
    },
    {
        id: "electronic", category: "genre",
        gains: [3.5, 3, 1, 0, -1.5, 0, 1, 1, 2.5, 3],
        vi: "Electronic", en: "Electronic",
        viHint: "Kick sâu và synth sắc nét",
        enHint: "Deep kick and crisp synths"
    },
    {
        id: "jazz", category: "genre",
        gains: [2, 1.5, 0.5, 1, -1, -1, 0, 1, 1.5, 2],
        vi: "Jazz", en: "Jazz",
        viHint: "Contrabass ấm và chũm chọe bay bổng",
        enHint: "Warm double bass and airy cymbals"
    },
    {
        id: "classical", category: "genre",
        gains: [2, 1.5, 1, 0.5, 0, 0, 0, 1, 1.5, 2],
        vi: "Cổ điển", en: "Classical",
        viHint: "Âm vang thính phòng tự nhiên",
        enHint: "Natural hall sound, gentle extension at both ends"
    },
    {
        id: "acoustic", category: "genre",
        gains: [1.5, 1, 1, 1.5, 0.5, 0.5, 1, 1.5, 1, 0.5],
        vi: "Acoustic", en: "Acoustic",
        viHint: "Độ dày thùng gỗ và chi tiết dây đàn",
        enHint: "Wooden body and string detail"
    },
    {
        id: "rnb", category: "genre",
        gains: [3, 3, 1.5, 0, -1, 0, 1, 1, 1.5, 2],
        vi: "R&B", en: "R&B",
        viHint: "Vocal mượt trên nền bass tròn trịa",
        enHint: "Silky vocals over a round, warm low end"
    },
    {
        id: "lofi", category: "genre",
        gains: [1, 1.5, 2, 1, 0, -0.5, -1.5, -2.5, -4, -6],
        vi: "Lo-Fi", en: "Lo-Fi",
        viHint: "Cắt nhẹ dải cao như băng cassette cũ",
        enHint: "Dusty, rolled-off top like old tape"
    },

    {
        id: "bass", category: "accent",
        gains: [6, 5, 4, 2, 0, 0, 0, 0, 0, 0],
        vi: "Bass", en: "Bass",
        viHint: "Tăng cường dải âm trầm",
        enHint: "More low end"
    },
    {
        id: "deep_bass", category: "accent",
        gains: [9, 8, 5, 1, -1, 0, 0, 0, 0, 0],
        vi: "Deep Bass", en: "Deep Bass",
        viHint: "Đẩy tối đa dải sub-bass sâu",
        enHint: "Maximum sub bass"
    },
    {
        id: "less_bass", category: "accent",
        gains: [-6, -5, -3, -1, 0, 0, 0, 0, 0, 0],
        vi: "Less Bass", en: "Less Bass",
        viHint: "Giảm ù rền trên bài hoặc loa dư bass",
        enHint: "Cuts boom on bassy tracks or speakers"
    },
    {
        id: "vocal", category: "accent",
        gains: [-2, -2, -1, 0, 2, 4, 4, 2, 0, -1],
        vi: "Vocal", en: "Vocal",
        viHint: "Đẩy giọng hát rõ hơn",
        enHint: "Pushes voices forward"
    },
    {
        id: "treble", category: "accent",
        gains: [0, 0, 0, 0, 0, 0, 2, 4, 5, 6],
        vi: "Treble", en: "Treble",
        viHint: "Tăng độ sáng và chi tiết dải cao",
        enHint: "More highs and detail"
    },
    {
        id: "loudness", category: "accent",
        gains: [5, 4, 2, 0, -1, 0, 0, 2, 4, 5],
        vi: "Loudness", en: "Loudness",
        viHint: "Nâng trầm và cao khi nghe âm lượng nhỏ",
        enHint: "Boosted lows and highs for low volume"
    }
];

function isArrayLike(v) {
    return !!v && typeof v === "object" && typeof v.length === "number" && v.length >= 0;
}

function clampEqGain(db) {
    var n = Number(db);
    if (!isFinite(n)) return 0;
    return Math.min(EQ_MAX_DB, Math.max(EQ_MIN_DB, Math.round(n * 2) / 2));
}

function normalizeEqGains(value) {
    if (!isArrayLike(value) || value.length !== EQ_BANDS.length) return FLAT_EQ.slice();
    var out = [];
    for (var i = 0; i < EQ_BANDS.length; ++i) {
        var g = value[i];
        out.push(typeof g === "number" && isFinite(g) ? clampEqGain(g) : 0);
    }
    return out;
}

function normalizeEqCustomPresets(value) {
    if (!isArrayLike(value)) return [];
    var out = [];
    for (var i = 0; i < value.length && out.length < EQ_MAX_CUSTOM_PRESETS; ++i) {
        var p = value[i];
        if (!p || typeof p.id !== "string" || typeof p.name !== "string") continue;
        var trimmed = p.name.trim();
        if (!trimmed) continue;
        out.push({
            id: p.id,
            name: trimmed.slice(0, EQ_PRESET_NAME_MAX),
            gains: normalizeEqGains(p.gains)
        });
    }
    return out;
}

function isEqFlat(gains) {
    var list = normalizeEqGains(gains);
    for (var i = 0; i < list.length; ++i) {
        if (Math.abs(list[i]) >= 0.01) return false;
    }
    return true;
}

function isEqActive(enabled, gains) {
    return !!enabled && !isEqFlat(gains);
}

function sameEqGains(a, b) {
    if (!isArrayLike(a) || !isArrayLike(b) || a.length !== EQ_BANDS.length || b.length !== EQ_BANDS.length) return false;
    for (var i = 0; i < EQ_BANDS.length; ++i) {
        if (Math.abs((a[i] || 0) - (b[i] || 0)) >= 0.01) return false;
    }
    return true;
}

function findEqPreset(gains) {
    for (var i = 0; i < EQ_PRESETS.length; ++i) {
        if (sameEqGains(EQ_PRESETS[i].gains, gains)) return EQ_PRESETS[i];
    }
    return null;
}

function findEqCustomPreset(presets, gains) {
    if (!isArrayLike(presets)) return null;
    for (var i = 0; i < presets.length; ++i) {
        if (sameEqGains(presets[i].gains, gains)) return presets[i];
    }
    return null;
}

function presetsForCategory(cat) {
    var out = [];
    for (var i = 0; i < EQ_PRESETS.length; ++i) {
        if (EQ_PRESETS[i].category === cat) out.push(EQ_PRESETS[i]);
    }
    return out;
}

function formatEqDb(db) {
    var n = Number(db) || 0;
    var prefix = n > 0.01 ? "+" : "";
    var str = Math.abs(n - Math.round(n)) < 0.01 ? String(Math.round(n)) : n.toFixed(1);
    return prefix + str;
}

function formatEqFrequency(hz) {
    return hz >= 1000 ? (hz / 1000) + "k" : String(hz);
}
