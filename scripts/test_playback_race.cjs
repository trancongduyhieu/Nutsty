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
    w.roomQueueForTrackChange = trk => SE.roomQueueForTrackChange(w, trk);
    w.isLegacyRoomHost = () => SE.isLegacyRoomHost(w);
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
console.log("repeat-one waits for EOF then reloads the same song even when mpv has gone idle...");
{
    const w = makeWin(255);
    w.repeatMode = "one";
    const sent = [];
    w.activeCoListeners = ["guest"];
    w.sendSocialEventFast = (t, to, d) => sent.push({ t, to, d });
    execLog.length = 0;
    NOW += 1000;
    PE.handlePlayerStatus(w, status(PATH_A, 259.4, true, 260), null, null);
    assert.strictEqual(w.currentTime, 259.4, "play the final second; do not seek before EOF");
    NOW += 2000;
    PE.handlePlayerStatus(w, idle, null, null);
    assert.strictEqual(w.rapidNavDebounceTimer.pendingTrack, A, "idle mpv needs a fresh play");
    assert.strictEqual(w.currentTime, 0);
    assert.strictEqual(w.isLoadingAudio, true);
    const firstDispatch = w.rapidNavDebounceTimer.pendingTrack;
    PE.handlePlayerStatus(w, idle, null, null);
    assert.equal(w.rapidNavDebounceTimer.pendingTrack, firstDispatch);
    NOW += 170;
    w.rapidNavDebounceTimer.running = false;
    PE.playOnlineTrack(w, A, false, null, null, null);
    assert.ok(execLog.some(c => c.includes("player_daemon.py play ytdl://AAAAAAAAAAA")));
    const tc = sent.find(e => e.t === "track_change");
    assert.ok(tc && tc.d.auto, "host announces same-song auto replay");
    const guest = makeWin(258);
    guest.listeningAlongFriend = { user_id: "host-id" };
    SE.handleSocialEvents(guest, [{ event: "track_change", from_id: "host-id", data: tc.d }]);
    assert.equal(guest.currentTime, 0, "a guest reopens the same song on repeat");
    assert.equal(guest.isLoadingAudio, true);
}

console.log("repeat-all of a one-song collection also plays through EOF...");
{
    const w = makeWin(255);
    w.currentTracks = [A];
    w.repeatMode = "all";
    NOW += 1000;
    PE.handlePlayerStatus(w, status(PATH_A, 259.5, true, 260), null, null);
    assert.equal(w.currentTime, 259.5);
    NOW += 1000;
    PE.handlePlayerStatus(w, idle, null, null);
    assert.equal(w.rapidNavDebounceTimer.pendingTrack, A);
    assert.equal(w.currentTime, 0);
}

console.log("a host replay can reopen a direct stream even if the guest is still playing its previous loop...");
{
    const stream = {path: "https://soundcloud.com/a/track", title: "SC"};
    const guest = makeWin(10);
    guest.listeningAlongFriend = {user_id: "host-id"};
    guest.currentTrack = stream;
    guest.currentTime = 100;
    execLog.length = 0;
    SE.handleSocialEvents(guest, [{event:"track_change", from_id:"host-id", data:{track:stream, auto:true, restart:true}}]);
    assert.equal(guest.currentTime, 0);
    assert.ok(execLog.some(c => c.includes("player_daemon.py play https://soundcloud.com/a/track")));
}

console.log("sleep at song end wins over repeat-one and repeat-off stays stopped...");
{
    const w = makeWin(255);
    w.repeatMode = "one";
    w.isSleepTimerActive = true;
    w.sleepTimerMode = "end_of_track";
    NOW += 2000;
    PE.handlePlayerStatus(w, status(PATH_A, 259.6, true, 260), null, null);
    assert.equal(w.isPlaying, false);
    assert.equal(w.rapidNavDebounceTimer.running, false);
    NOW += 1000;
    PE.handlePlayerStatus(w, idle, null, null);
    assert.equal(w.rapidNavDebounceTimer.running, false, "idle after sleep must not replay");

    const q = makeWin(255);
    q.currentTracks = [A];
    NOW += 2000;
    PE.handlePlayerStatus(q, idle, null, null); // still before the end tolerance
    q.currentTime = 259.6;
    PE.handlePlayerStatus(q, idle, null, null);
    assert.equal(q.queueEndedKey, A.videoId);
    assert.equal(q.rapidNavDebounceTimer.running, false);
}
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

console.log("guest selection survives legacy host snapshots and old events until acknowledgement...");
{
    const w = makeWin(10);
    w.listeningAlongFriend = {user_id:"host-id"};
    w.guestCanControlHost = true;
    w.startListeningAlong = peer => SE.startListeningAlong(w, peer);
    const peer = (track, stamp) => ({user_id:"host-id", last_active_at:stamp, now_playing:{
        videoId:track.videoId, title:track.title, position:0, duration:track.duration,
        is_playing:true, timestamp:stamp}});
    w.playOnlineTrack(B, false);
    NOW += 10000;
    SE.syncWithHostPeer(w, peer(A, NOW / 1000 - 10));
    SE.handleSocialEvents(w,[{event:"track_change",from_id:"host-id",data:{track:A}}]);
    assert.equal(w.currentTrack.videoId,B.videoId);
    const ack = peer(B, NOW / 1000);
    SE.syncWithHostPeer(w, ack);
    assert.equal(w.pendingGuestTrack,null);
    SE.handleSocialEvents(w,[{event:"track_change",from_id:"host-id",timestamp:ack.last_active_at-1,data:{track:A}}]);
    assert.equal(w.currentTrack.videoId,B.videoId);
    // A prior response arriving after the acknowledgement is still stale.
    NOW += 3000;
    SE.syncWithHostPeer(w, peer(A, ack.now_playing.timestamp - 1));
    assert.equal(w.currentTrack.videoId,B.videoId);
    // A later genuine host song change is applied without reopening Now Playing.
    w.isNowPlayingOpen = false;
    SE.syncWithHostPeer(w, peer(C, NOW / 1000));
    assert.equal(w.currentTrack.videoId,C.videoId);
    assert.equal(w.isNowPlayingOpen,false);
}

console.log("an idle guest stops the UI clock, waits at host EOF, and reopens when the host restarts the song...");
{
    const w = makeWin(255);
    w.listeningAlongFriend = {user_id: "host-id", now_playing: {videoId:A.videoId, position:259.5, duration:260, is_playing:true, is_loading:false}};
    w.guestCanControlHost = true;
    NOW += 1000;
    PE.handlePlayerStatus(w, status(PATH_A,259.5,true,260),null,null);
    NOW += 1000;
    PE.handlePlayerStatus(w, idle, null, null);
    assert.equal(w.isPlaying, false, "mpv is idle, so the playback clock must stop");
    assert.equal(w.lastSyncTimestamp, 0);
    execLog.length = 0;
    NOW += 2000;
    SE.syncWithHostPeer(w, {user_id:"host-id", now_playing:{videoId:A.videoId, position:260, duration:260, is_playing:true, is_loading:false}});
    assert.equal(w.isPlaying, false);
    assert.equal(execLog.length, 0, "do not resume or seek into a closed file at EOF");
    NOW += 2000;
    SE.syncWithHostPeer(w, {user_id:"host-id", now_playing:{videoId:A.videoId, position:1.5, duration:260, is_playing:true, is_loading:false}});
    assert.equal(w.isLoadingAudio, true);
    assert.equal(w.pendingListenAlongSeekPosition, 1.5);
    assert.ok(execLog.some(c => c.includes("player_daemon.py play ytdl://AAAAAAAAAAA")));
    assert.ok(!execLog.some(c => c.includes(" seek ")), "seek only after mpv opens the replay");
}

console.log("a standalone guest selection with a legacy host can build and continue a radio queue after confirmed EOF...");
{
    const w = makeWin(10);
    const legacy = pos => ({user_id:"host-id", now_playing:{videoId:B.videoId, position:pos, duration:200, is_playing:true}});
    w.listeningAlongFriend = legacy(10);
    w.guestCanControlHost = true;
    w.currentTracks = [B];
    const radio = {running:false,targetVid:""};
    PE.playOnlineTrack(w, B, true, radio, null, null);
    assert.equal(radio.running, true, "legacy hosts cannot send a shared queue");
    PE.handleRadioResponse(w, JSON.stringify([C]), B.videoId);
    assert.deepStrictEqual(Array.from(w.currentTracks,t=>t.videoId),[B.videoId,C.videoId]);
    NOW += 1000;
    PE.handlePlayerStatus(w,status(PATH_B,1,true,200),null,null);
    NOW += 200000;
    PE.handlePlayerStatus(w,status(PATH_B,199.6,true,200),null,null);
    NOW += 1000;
    PE.handlePlayerStatus(w,idle,null,null);
    assert.equal(w.isPlaying,false);
    SE.syncWithHostPeer(w,legacy(200));
    assert.equal(w.currentTrack.videoId,B.videoId,"a single end snapshot may precede the host switch");
    NOW += 4000;
    const stopped = legacy(200);
    stopped.now_playing.is_playing = false;
    SE.syncWithHostPeer(w,stopped);
    assert.equal(w.currentTrack.videoId,C.videoId,"guest-selected radio can continue only after legacy host remains at EOF");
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

console.log("a guest's chosen collection becomes the playable host queue and reaches the other guests...");
{
    const D = { title: "Song D", videoId: "DDDDDDDDDDD" };
    const E = { title: "Song E", videoId: "EEEEEEEEEEE" };
    const guest = makeWin(10);
    guest.listeningAlongFriend = { user_id: "host-id" };
    guest.guestCanControlHost = true;
    guest.currentTracks = [D, E];
    const guestEvents = [];
    guest.sendSocialEventFast = (t, to, d) => guestEvents.push({ t, to, d });
    guest.playOnlineTrack(D, false);
    const selected = guestEvents.find(e => e.t === "track_change");
    assert.deepStrictEqual(Array.from(selected.d.queue, t => t.videoId), [D.videoId, E.videoId]);

    const host = makeWin(10);
    host.activeCoListeners = ["guest-id", "other-id"];
    host.allowCoListenerControl = true;
    host.playingPlaylistId = "old-host-playlist";
    const hostEvents = [];
    host.sendSocialEventFast = (t, to, d) => hostEvents.push({ t, to, d });
    SE.handleSocialEvents(host, [{ event: "track_change", from_id: "guest-id", data: selected.d }]);
    assert.deepStrictEqual(Array.from(host.currentTracks, t => t.videoId), [D.videoId, E.videoId]);
    assert.equal(host.playingPlaylistId, "");
    const echo = hostEvents.find(e => e.t === "track_change" && e.to === "other-id");
    assert.ok(echo, "host forwards a guest selection to all listeners");
    const other = makeWin(10);
    other.listeningAlongFriend = { user_id: "host-id" };
    SE.handleSocialEvents(other, [{ event: "track_change", from_id: "host-id", data: echo.d }]);
    assert.deepStrictEqual(Array.from(other.currentTracks, t => t.videoId), [D.videoId, E.videoId]);
    PE.playNext(host, true);
    assert.equal(host.currentTrack.videoId, E.videoId, "host advances through the selected collection");
}

console.log("single guest selection outside the host playlist clears its old source so host radio can continue...");
{
    const D = { title: "Song D", videoId: "DDDDDDDDDDD" };
    const host = makeWin(10);
    host.activeCoListeners = ["guest-id"];
    host.allowCoListenerControl = true;
    host.playingPlaylistId = "old-host-playlist";
    const radio = { running: false, targetVid: "" };
    host.playOnlineTrack = (t, r) => PE.playOnlineTrack(host, t, r, radio, null, null);
    SE.handleSocialEvents(host, [{ event: "track_change", from_id: "guest-id", data: { track: D } }]);
    assert.equal(host.playingPlaylistId, "");
    assert.equal(radio.targetVid, D.videoId);
    assert.equal(radio.running, true);
}

console.log("room queue updates ignore outsiders and stale packets, and do not leak machine-local paths...");
{
    const local = {path: "/private/music/song.flac", title: "Local"};
    const bDownload = {...B, path: "/private/music/download.m4a", image: "/private/cover.png"};
    const soundcloud = {path: "https://soundcloud.com/artist/song", title: "SC"};
    const h = makeWin(10);
    h.currentTracks = [A, local, bDownload, soundcloud];
    h.activeCoListeners = ["guest"];
    const packets = [];
    h.sendSocialEventFast = (t, to, d) => packets.push({t,to,d});
    SE.sendRoomQueue(h);
    const fresh = packets[0].d;
    assert.deepStrictEqual(Array.from(fresh.queue, t => t.path), [
        "ytdl://AAAAAAAAAAA", "ytdl://BBBBBBBBBBB", soundcloud.path
    ]);
    assert.equal(fresh.queue[1].image, "");
    const g = makeWin(10);
    g.listeningAlongFriend = {user_id: "host-id"};
    g.guestCanControlHost = true;
    SE.handleSocialEvents(g, [{event: "room_queue", from_id: "outsider", data: fresh}]);
    assert.equal(g.currentTracks.length, 3);
    SE.handleSocialEvents(g, [{event: "room_queue", from_id: "host-id", data: fresh}]);
    assert.equal(g.currentTracks[2].path, soundcloud.path);
    const old = {trackId: A.videoId, queue: [A,C], queue_at: fresh.queue_at - 1};
    SE.handleSocialEvents(g, [{event: "room_queue", from_id: "host-id", data: old}]);
    assert.equal(g.currentTracks[2].path, soundcloud.path, "old snapshot must not overwrite new");
    assert.equal(SE.roomQueueForTrackChange(g, B).length, 0, "a skip does not overwrite the host's newer queue");
    const upcoming = {trackId: C.videoId, queue: [C,B], queue_at: fresh.queue_at + 1};
    SE.handleSocialEvents(g, [{event: "room_queue", from_id: "host-id", data: upcoming}]);
    assert.equal(g.currentTrack.videoId, A.videoId, "queue snapshot alone cannot switch tracks");
    SE.handleSocialEvents(g, [{event: "track_change", from_id: "host-id", data: {track:C}}]);
    assert.deepStrictEqual(Array.from(g.currentTracks, t => t.videoId), [C.videoId,B.videoId]);
    // Guests must not generate competing recommendations, including late radio results.
    const radio = {running: true, targetVid: C.videoId};
    PE.playOnlineTrack(g, C, false, radio, null, null);
    assert.equal(radio.running, false);
    PE.handleRadioResponse(g, JSON.stringify([A]), C.videoId);
    assert.deepStrictEqual(Array.from(g.currentTracks, t => t.videoId), [C.videoId,B.videoId]);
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
