// Fast-switch and Listen Along races: runs components/playback_engine.js and social_engine.js with a
// fake clock and the status mpv really reports while the next song is still resolving.
// Run: node scripts/test_playback_race.cjs
const fs = require('fs'), vm = require('vm'), assert = require('assert');
const ROOT = __dirname + '/..';
let NOW = 1000000;
const execLog = [], xhrLog = [];
const FakeDate = class extends Date { static now() { return NOW; } };
const sandbox = {
    console, Math, String, Array, Object, JSON, Number, Boolean, parseInt, parseFloat, isNaN,
    Date: FakeDate,
    I18n: { tr: (vi) => vi },
    Quickshell: { execDetached: (c) => execLog.push(c.slice(1).join(' ')), env: () => "" },
    XMLHttpRequest: function () { this.open = (m, u) => { this.url = u; }; this.setRequestHeader = () => {};
                                  this.send = (b) => xhrLog.push({ url: this.url, body: b }); },
};
const PE = vm.createContext(Object.assign({}, sandbox));
vm.runInContext(fs.readFileSync(ROOT + '/components/playback_engine.js', 'utf8'), PE);
const SE = vm.createContext(Object.assign({}, sandbox));
vm.runInContext(fs.readFileSync(ROOT + '/components/social_engine.js', 'utf8'), SE);

const A = { title: "Song A", artist: "X", videoId: "AAAAAAAAAAA", duration: 260 };
const B = { title: "Song B", artist: "Y", videoId: "BBBBBBBBBBB", duration: 200 };
const C = { title: "Song C", artist: "Z", videoId: "CCCCCCCCCCC", duration: 180 };
const PATH_A = "https://rr1.googlevideo.com/videoplayback?id=A";
const PATH_B = "https://rr1.googlevideo.com/videoplayback?id=B";
const status = (path, pos, playing, dur) => JSON.stringify({ is_playing: !!playing, is_paused: !playing, time_pos: pos,
    duration: dur, filename: "videoplayback", path: path, is_loading: false });

function makeWin(startPos, onTrackSet) {
    const w = {
        appDir: "/app", currentTracks: [A, B, C], currentTime: 0, totalDuration: 260, isPlaying: true,
        isLoadingAudio: false, isShuffle: false, repeatMode: "off", lastSeekTimestamp: 0,
        trackChangeTimestamp: NOW - 60000, postLoadGraceTimestamp: NOW - 60000, lastLocalActionTimestamp: NOW - 60000,
        crossfadeEnabled: false, activeCoListeners: [], listeningAlongFriend: null, lastMpvPath: "", lastMpvPathKey: "",
        staleStatusPath: "", isSyncingFromFriend: false, pendingListenAlongSeekPosition: 0, lastNowPlayingSyncTime: 0,
        rapidNavDebounceTimer: { running: false, restart() { this.running = true; }, stop() { this.running = false; } },
        seekDebounceTimer: null, findLocalDownloadedTrack: () => null, syncHistoryToGoogle: false,
        getCurrentUserEmail: () => "host@x", getCurrentUserName: () => "Host", getCurrentUserAvatar: () => "",
        getTrackCoverUrl: () => "", songAccentColor: "", sendSocialEventFast() {}, showToast() {}, syncNowPlaying() {},
    };
    w.isSameTrack = PE.isSameTrack;
    let cur = A;
    Object.defineProperty(w, 'currentTrack', { get: () => cur, set: (v) => { cur = v; if (onTrackSet) onTrackSet(w, v); } });
    w.playNext = (auto) => PE.playNext(w, auto);
    w.playOnlineTrack = (t, r) => PE.playOnlineTrack(w, t, r, null, null, null);
    w.playTrack = (t) => PE.playTrack(w, t, null);
    w.seekAudio = (s) => PE.seekAudio(w, s);
    w.seekLocalOnly = (s) => PE.seekLocalOnly(w, s);
    // mpv is playing A
    PE.handlePlayerStatus(w, status(PATH_A, startPos, true, 260), null, null);
    assert.strictEqual(w.currentTime, startPos);
    return w;
}
function skipTo(w, trk) {
    PE.triggerRapidTrackSwitch(w, trk);
    NOW += 170; w.rapidNavDebounceTimer.running = false;
    PE.playOnlineTrack(w, trk, false, null, null, null);
}

console.log("lyrics lookup sees the new song's length...");
{
    let seen = null;
    const w = makeWin(120, (win, v) => { if (v === B) seen = win.totalDuration; });
    PE.triggerRapidTrackSwitch(w, B);
    assert.strictEqual(seen, 200);
}

console.log("previous song's status is ignored until mpv opens the new one...");
{
    const w = makeWin(120);
    skipTo(w, B);
    NOW += 80; PE.handlePlayerStatus(w, status(PATH_A, 120, false, 260), null, null);
    assert.strictEqual(w.isLoadingAudio, true);
    assert.strictEqual(w.currentTime, 0);
    assert.strictEqual(w.totalDuration, 200);
    execLog.length = 0;
    NOW += 900; PE.handlePlayerStatus(w, status(PATH_A, 120, false, 260), null, null);
    assert.ok(!execLog.some(c => c.endsWith("resume")), "old song must not be un-paused: " + execLog);
    // host publishes position 0 for B while it loads
    xhrLog.length = 0;
    SE.syncNowPlaying(w, true);
    const np = JSON.parse(xhrLog[0].body).now_playing;
    assert.strictEqual(np.videoId, B.videoId);
    assert.strictEqual(np.position, 0);
    // B opens
    NOW += 600; PE.handlePlayerStatus(w, status(PATH_B, 0.4, true, 200), null, null);
    assert.strictEqual(w.isLoadingAudio, false);
    assert.strictEqual(w.staleStatusPath, "");
    assert.strictEqual(w.totalDuration, 200);
}

console.log("one press of Next near the end moves exactly one song...");
{
    const w = makeWin(255);
    skipTo(w, B);
    NOW += 80; PE.handlePlayerStatus(w, status(PATH_A, 255, false, 260), null, null);
    NOW += 900; PE.handlePlayerStatus(w, status(PATH_A, 255, false, 260), null, null);
    NOW += 3500; PE.handlePlayerStatus(w, status(PATH_A, 259.3, true, 260), null, null);
    assert.strictEqual(w.currentTrack, B);
}

console.log("going back to the song mpv still holds is not blocked...");
{
    const w = makeWin(60);
    skipTo(w, B);
    NOW += 300; PE.handlePlayerStatus(w, status(PATH_A, 60, false, 260), null, null);
    NOW += 200; skipTo(w, A);                      // Prev before B ever opened
    assert.strictEqual(w.staleStatusPath, "");
    NOW += 400; PE.handlePlayerStatus(w, status(PATH_A, 0.5, true, 260), null, null);
    assert.strictEqual(w.isLoadingAudio, false);
}

console.log("a song that never opens times out and moves on to the next...");
{
    const w = makeWin(30);
    skipTo(w, B);
    NOW += 26000; PE.handlePlayerStatus(w, status(PATH_A, 30, false, 260), null, null);
    assert.strictEqual(w.currentTrack, C);
    assert.strictEqual(w.loadFailStreak, 1);
}

// mpv after a failed load ("Video unavailable"): idle, nothing loaded, the backend no longer loading
const idle = JSON.stringify({ is_playing: false, is_paused: false, time_pos: 0, duration: 0, filename: "", path: "",
    is_loading: false });
console.log("a song mpv failed to open is skipped once mpv sits idle...");
{
    const w = makeWin(30);
    skipTo(w, B);
    NOW += 4000; PE.handlePlayerStatus(w, idle, null, null);
    assert.strictEqual(w.currentTrack, B);          // still within the backend's loading window
    NOW += 7000; PE.handlePlayerStatus(w, idle, null, null);
    assert.strictEqual(w.currentTrack, C);
    // it opens: the streak starts over
    NOW += 170; w.rapidNavDebounceTimer.running = false;
    PE.playOnlineTrack(w, C, false, null, null, null);
    NOW += 900; PE.handlePlayerStatus(w, status(PATH_B, 0.6, true, 180), null, null);
    assert.strictEqual(w.isLoadingAudio, false);
    assert.strictEqual(w.loadFailStreak, 0);
}

console.log("a run of songs that never open stops after a few instead of spinning...");
{
    const w = makeWin(30);
    w.repeatMode = "all";
    let skips = 0;
    for (let i = 0; i < 5; i++) {
        const before = w.currentTrack;
        skipTo(w, w.currentTrack === A ? B : (w.currentTrack === B ? C : A));
        NOW += 11000; PE.handlePlayerStatus(w, idle, null, null);
        if (w.currentTrack !== before && w.isPlaying) skips++;
        if (!w.isPlaying) break;
    }
    assert.strictEqual(w.isPlaying, false);
    assert.ok(skips <= 4, "stopped after " + skips);
}

console.log("a Listen Along guest waits for the host instead of skipping...");
{
    const w = makeWin(30);
    skipTo(w, B);
    w.listeningAlongFriend = { email: "host@x" };
    NOW += 11000; PE.handlePlayerStatus(w, idle, null, null);
    assert.strictEqual(w.currentTrack, B);
    assert.strictEqual(w.isPlaying, false);
}

console.log("Listen Along events name their song...");
{
    const sent = [];
    const w = makeWin(10); w.activeCoListeners = ["guest@x"];
    w.sendSocialEventFast = (t, to, d) => sent.push({ t, d });
    PE.seekAudio(w, 95);
    PE.togglePlay(w, null);
    const d0 = JSON.parse(JSON.stringify(sent[0].d));
    assert.deepStrictEqual({ videoId: d0.videoId, position: d0.position }, { videoId: A.videoId, position: 95 });
    assert.ok(d0.at > 0, "the event carries when it was sent");
    assert.strictEqual(sent[1].t, "pause");
    assert.strictEqual(sent[1].d.videoId, A.videoId);
    const guest = { currentTrack: B, isLoadingAudio: false };
    assert.strictEqual(SE._eventIsForOtherTrack(guest, { data: sent[0].d }), true);
    assert.strictEqual(SE._eventIsForOtherTrack(guest, { data: { position: 5 } }), false); // older builds
}

console.log("a Listen Along guest does not move on by itself when its copy of the song ends...");
{
    const sent = [];
    const w = makeWin(10);
    w.listeningAlongFriend = { user_email: "host@x", user_id: "host-id" };
    w.guestCanControlHost = true;
    w.sendSocialEventFast = (t, to, d) => sent.push({ t, to, d });
    NOW += 1000; PE.handlePlayerStatus(w, status(PATH_A, 259.5, true, 260), null, null);
    assert.strictEqual(w.currentTrack, A, "guest must wait for the host's next song");
    assert.ok(!sent.some(e => e.t === "track_change"), "guest must not send its own next song to the host");
    // a skip the guest presses itself still goes to the host
    PE.playNext(w, false);
    NOW += 170; w.rapidNavDebounceTimer.running = false;
    PE.playOnlineTrack(w, w.currentTrack, false, null, null, null);
    assert.strictEqual(w.currentTrack, B);
    const tc = sent.find(e => e.t === "track_change");
    assert.ok(tc && tc.to === "host-id", "manual skip reaches the host");
    assert.ok(!tc.d.auto, "a pressed skip is not marked automatic");
}

console.log("the host's song ending is not shown to guests as a track change...");
{
    const sent = [];
    const w = makeWin(10); w.activeCoListeners = ["guest@x"];
    w.sendSocialEventFast = (t, to, d) => sent.push({ t, d });
    NOW += 1000; PE.handlePlayerStatus(w, status(PATH_A, 259.5, true, 260), null, null);
    NOW += 170; w.rapidNavDebounceTimer.running = false;
    PE.playOnlineTrack(w, w.currentTrack, false, null, null, null);
    const tc = sent.find(e => e.t === "track_change");
    assert.ok(tc && tc.d.track === B && tc.d.auto === true, "auto-advance is marked: " + JSON.stringify(tc && tc.d));
    const toasts = [];
    const g = makeWin(255);
    g.listeningAlongFriend = { user_email: "host@x", user_id: "host-id" };
    g.lastTrackSwitchTimestamp = 0;
    g.showToast = (m) => toasts.push(m);
    g.isSyncingFromFriend = false;
    SE.handleSocialEvents(g, [{ event: "track_change", from_id: "host-id", from_name: "Host", data: JSON.parse(JSON.stringify(tc.d)) }]);
    assert.strictEqual(g.currentTrack.videoId, B.videoId);
    assert.ok(toasts.length === 1 && toasts[0].indexOf("đã chuyển bài") === -1, "toast: " + toasts);
}

console.log("host clock offset is removed from the position estimate...");
{
    const skewMs = 7000;               // host clock 7 s ahead of the guest
    let age = 0;
    for (let i = 0; i < 6; i++) {      // host stamps every 4 s, guest sees each 0.3-1.5 s later
        const hostStampMs = NOW + skewMs;
        NOW += [300, 1200, 800, 1500, 400, 900][i];
        age = SE.hostStampAgeSec("host1", hostStampMs / 1000, 600);
        NOW += 4000 - [300, 1200, 800, 1500, 400, 900][i];
    }
    // last sample was seen 0.9 s after the stamp; the estimate is that minus the shortest delay (0.3 s)
    assert.ok(Math.abs(age - 0.6) < 0.01, "age " + age);
}

// --- Tidal lossless: track duration reaches the daemon, mid-song stream drop recovers ---
{
    execLog.length = 0;
    PE.dispatchPlay({ appDir: "/app", crossfadeArmed: false, crossfadeArmedPlan: null, crossfadeHandoverUntil: 0 },
                    "ytdl://abc", "T", "A", "img", 5, 266);
    assert.strictEqual(execLog[execLog.length - 1], "/app/backend/player_daemon.py play ytdl://abc T A img 5 266");

    const idle = JSON.stringify({ is_playing: false, is_paused: false, is_loading: false, path: "", filename: "" });
    const w = makeWin(80);
    w.streamRecoverKey = "";
    assert.strictEqual(PE.isMidSongDrop(w, JSON.parse(idle)), true);
    assert.strictEqual(PE.isMidSongDrop(w, { is_playing: true, path: PATH_A }), false);
    assert.strictEqual(PE.isMidSongDrop(Object.assign({}, w, { currentTime: 258 }), JSON.parse(idle)), false); // auto-advance owns the end
    assert.strictEqual(PE.isMidSongDrop(Object.assign({}, w, { trackChangeTimestamp: NOW }), JSON.parse(idle)), false);
    assert.strictEqual(PE.isMidSongDrop(Object.assign({}, w, { isPlaying: false }), JSON.parse(idle)), false);

    execLog.length = 0;
    PE.handlePlayerStatus(w, idle, null, null);
    assert.deepStrictEqual(execLog.filter(c => c.includes("stream_failed")), ["/app/backend/player_daemon.py stream_failed 80"]);
    PE.handlePlayerStatus(w, idle, null, null);
    assert.strictEqual(execLog.filter(c => c.includes("stream_failed")).length, 1, "once per song");
    // the same song played again (repeat one, replay) is a new play: a drop there recovers too
    w.trackChangeTimestamp = NOW - 30000;
    PE.handlePlayerStatus(w, idle, null, null);
    assert.strictEqual(execLog.filter(c => c.includes("stream_failed")).length, 2, "once per play, not per song forever");
}

console.log("a host reports actual mpv start, and an intentional early pause stays paused...");
{
    const w = makeWin(5);
    w.activeCoListeners = ['guest'];
    skipTo(w, B);
    const starts = [];
    w.syncNowPlaying = () => starts.push(w.currentTime);
    NOW += 1100;
    PE.handlePlayerStatus(w, status(PATH_B, 0.25, true, 200), null, null);
    assert.deepStrictEqual(starts, [0.25]);
    w.isPlaying = false;
    NOW += 1000;
    PE.handlePlayerStatus(w, status(PATH_B, 0.25, false, 200), null, null);
    assert.strictEqual(w.isPlaying, false);
}
console.log("guest resumes a newly opened file stuck paused at zero, never the previous file...");
{
    const w = makeWin(9);
    skipTo(w, B);
    w.listeningAlongFriend = { user_id: "host" };
    w.isPlaying = true;
    execLog.length = 0;
    NOW += 1000;
    PE.handlePlayerStatus(w, status(PATH_A, 0, false, 260), null, null);
    assert.strictEqual(execLog.length, 0);
    PE.handlePlayerStatus(w, status(PATH_B, 0, false, 200), null, null);
    assert.ok(execLog.some(c => c.endsWith("resume")));
}
console.log("loading time advances only a live host position, never a paused seek...");
for (const moving of [true, false]) {
    const w = makeWin(9);
    skipTo(w, B);
    w.listeningAlongFriend = { user_id: "host" };
    w.pendingListenAlongSeekPosition = 12;
    w.pendingListenAlongSeekAt = moving ? NOW : 0;
    NOW += 1350;
    PE.handlePlayerStatus(w, status(PATH_B, 0.2, true, 200), null, null);
    assert.strictEqual(w.currentTime, moving ? 13.35 : 12);
    assert.strictEqual(w.pendingListenAlongSeekAt, 0);
}

{
    const w = makeWin(10), sent = [];
    w.activeCoListeners = ["guest@x"];
    w.isCoListeningActive = true;
    w.roomSeekTimer = { restart() { this.running = true; } };
    w.sendSocialEventFast = (t, to, d) => sent.push(d.position);
    for (const sec of [31, 100, 45, 122, 16, 84, 37, 91]) {
        NOW += 210;
        PE.seekAudio(w, sec);
    }
    assert.deepStrictEqual(sent, []);
    assert.strictEqual(w.currentTime, 91);
    PE.seekAudio(w, w.roomSeekTimer.targetSec, true);
    assert.deepStrictEqual(sent, [91]);
}

for (const [buffer, pos] of [[6, 0.45], [0.3, 1.1]]) {
    const w = makeWin(9);
    skipTo(w, B);
    w.listeningAlongFriend = { user_id: "host" };
    w.pendingListenAlongSeekPosition = 3;
    w.pendingListenAlongSeekAt = NOW;
    const frame = (time_pos, buffered) => JSON.stringify({
        ...JSON.parse(status(PATH_B, time_pos, true, 200)), buffered
    });
    NOW += 1200;
    PE.handlePlayerStatus(w, frame(0.1, 1), null, null);
    assert.equal(w.isLoadingAudio, true, "do not seek outside the initial buffer");
    NOW += 400;
    PE.handlePlayerStatus(w, frame(pos, buffer), null, null);
    assert.equal(w.currentTime, 4.6, "recalculate at buffer readiness or bounded fallback");
}

assert.strictEqual(PE.openingSeekLead(5, 0.8, 5), 0);
assert.strictEqual(PE.openingSeekLead(5, 0.8, 3.2), 0.25);
assert.strictEqual(PE.openingSeekLead(5, 0.8, 0.2), 0);
assert.strictEqual(PE.openingSeekLead(60, 0.8, 4), 0);
assert.strictEqual(PE.openingSeekLead(5, 0.8, null), 0);
console.log("ALL PLAYBACK RACE TESTS PASSED");
