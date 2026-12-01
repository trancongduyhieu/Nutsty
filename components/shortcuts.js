.pragma library

// Every keyboard shortcut Nutsty has, in one list: shell.qml binds them, and the shortcuts panel
// (KeyboardShortcutsPanel, the "?" key) and Settings > Shortcuts both draw from it.
// keys: what the keycaps show; an entry with two combos lists both ("Ctrl+/" and "?").
// The shell turns the keys off while a text field has the keyboard, or while the focused item
// (or a parent) sets claimsKeys: true because it reads those keys itself (TickRuler, RecapStory).

var SEEK_STEP = 5;      // seconds
var VOLUME_STEP = 5;    // percent

var GROUPS = [
    { id: "playback", vi: "Phát nhạc", en: "Playback", items: [
        { id: "play",     keys: [["Space"]],            vi: "Phát hoặc tạm dừng",       en: "Play or pause" },
        { id: "next",     keys: [["Ctrl", "→"]],        vi: "Bài tiếp theo",            en: "Next song" },
        { id: "prev",     keys: [["Ctrl", "←"]],        vi: "Bài trước",                en: "Previous song" },
        { id: "fwd",      keys: [["→"]],                vi: "Tua tới 5 giây",           en: "Forward 5 seconds" },
        { id: "back",     keys: [["←"]],                vi: "Tua lui 5 giây",           en: "Back 5 seconds" },
        { id: "volUp",    keys: [["↑"]],                vi: "Tăng âm lượng",            en: "Volume up" },
        { id: "volDown",  keys: [["↓"]],                vi: "Giảm âm lượng",            en: "Volume down" },
        { id: "mute",     keys: [["M"]],                vi: "Tắt hoặc bật tiếng",       en: "Mute or unmute" }
    ]},
    { id: "song", vi: "Bài hát", en: "Song", items: [
        { id: "like",     keys: [["L"]],                vi: "Thích hoặc bỏ thích bài đang phát", en: "Like or unlike the current song" },
        { id: "shuffle",  keys: [["S"]],                vi: "Bật hoặc tắt xáo trộn",    en: "Shuffle on or off" },
        { id: "repeat",   keys: [["R"]],                vi: "Đổi chế độ lặp (tắt, lặp hết, lặp một bài)", en: "Repeat mode (off, all, one song)" }
    ]},
    { id: "views", vi: "Mở nhanh", en: "Go to", items: [
        { id: "nowPlaying", keys: [["N"]],              vi: "Mở hoặc đóng Đang phát",   en: "Open or close Now Playing" },
        { id: "lyrics",   keys: [["Y"]],                vi: "Lời bài hát",              en: "Lyrics" },
        { id: "queue",    keys: [["Q"]],                vi: "Tiếp theo (hàng đợi)",     en: "Up next (queue)" },
        { id: "search",   keys: [["Ctrl", "K"]],        vi: "Tìm kiếm trong tai thỏ",   en: "Search in the notch" },
        { id: "settings", keys: [["Ctrl", ","]],        vi: "Cài đặt",                  en: "Settings" },
        { id: "help",     keys: [["?"], ["Ctrl", "/"]], vi: "Bảng phím tắt này",        en: "This shortcuts panel" }
    ]},
    { id: "window", vi: "Cửa sổ", en: "Window", items: [
        { id: "close",    keys: [["Esc"]],              vi: "Đóng bảng hoặc màn đang mở", en: "Close the open panel or view" },
        { id: "maximize", keys: [["F11"]],              vi: "Phóng to hoặc thu nhỏ cửa sổ", en: "Maximize or restore the window" }
    ]}
];

// keycap text for the current language (Space is the only cap with words on it)
function capLabel(cap, vi) {
    if (cap === "Space") return vi ? "Phím cách" : "Space";
    return cap;
}

// the new volume after one press, kept in 0..100
function stepVolume(volume, dir) {
    var v = Math.round((Number(volume) || 0) / VOLUME_STEP) * VOLUME_STEP + dir * VOLUME_STEP;
    return Math.max(0, Math.min(100, v));
}

// the new position after one seek press, kept inside the song (a song without a known length
// can still go forward)
function stepSeek(pos, duration, dir) {
    var t = (Number(pos) || 0) + dir * SEEK_STEP;
    if (duration > 0) t = Math.min(t, Math.max(0, duration - 1));
    return Math.max(0, t);
}

// an item that types text (TextInput / TextEdit / TextField) has the keyboard
function isTextItem(item) {
    return !!item && (("cursorPosition" in item) || ("selectedText" in item));
}

// the focused item, or one of its parents, reads the keys itself (rulers, the recap story)
function claimsKeys(item) {
    for (var it = item, n = 0; it && n < 40; it = it.parent, n++) {
        if (it.claimsKeys === true) return true;
    }
    return false;
}
