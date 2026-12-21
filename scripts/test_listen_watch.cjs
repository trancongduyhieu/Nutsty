// Drive the real tick callback with controlled relay time and delivery order.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const source = fs.readFileSync(require.resolve('../components/social_engine.js'), 'utf8');
const now = 1750000000000;

function setup(host) {
    let pending;
    class Request {
        static DONE = 4;
        open() {}
        setRequestHeader() {}
        send() { pending = this; }
    }
    const engine = vm.createContext({ XMLHttpRequest: Request, Quickshell: { env: () => '' },
        I18n: { tr: (_, en) => en }, coListenersPopover: { visible: false } });
    vm.runInContext(source, engine);
    const win = {
        listeningAlongFriend: host, activeCoListeners: [], activeCoListenersDetails: [],
        getCurrentUserEmail: () => 'me', notify() {}, showToast() {}, sendSocialEventFast() {},
        ensureCoListenerRegistered: ev => engine.ensureCoListenerRegistered(win, ev, false),
        syncNowPlaying() {}
    };
    engine.socialTick(win);
    function reply(data, status = 200) {
        Object.assign(pending, { readyState: 4, status,
            responseText: JSON.stringify({ success: true, server_time: now, ...data }) });
        pending.onreadystatechange();
    }
    return { win, reply, engine };
}

test('a queued join expires by relay time, a recent heartbeat survives', () => {
    const { win, reply } = setup(null);
    const join = (id, age) => ({ event: 'join', from_id: id, from_email: id,
        timestamp: (now - age) / 1000, data: { heartbeat: true } });
    reply({ events: [join('gone', 86400000), join('here', 15000)] });
    assert.deepEqual([...win.activeCoListeners], ['here']);
    assert.equal(win.activeCoListenersDetails.length, 1);
});

test('late response from A cannot replace B after switching hosts', () => {
    const { win, reply } = setup({ user_id: 'A' });
    win.listeningAlongFriend = { user_id: 'B' };
    reply({ watch: { user_id: 'A', now_playing: { allow_control: true } } });
    assert.equal(win.listeningAlongFriend.user_id, 'B');
    assert.equal(win.guestCanControlHost, undefined);
});

for (const age of [26000, 36000]) {
    test('host offline for ' + age + 'ms respects listener grace period', () => {
        const { win, reply } = setup({ user_id: 'A' });
        reply({ watch: { user_id: 'A', is_online: false, last_active_at: (now - age) / 1000, now_playing: null } });
        assert.equal(Boolean(win.listeningAlongFriend), age < 35000);
    });
}

test('ID-only leave removes the matching tag and avatar, keeping other guests', () => {
    const { win, reply } = setup(null);
    win.activeCoListeners = ['alex#1', 'alex#2'];
    win.activeCoListenersDetails = [{ user_id: 'A', email: 'alex#1' }, { user_id: 'B', email: 'alex#2' }];
    reply({ events: [{ event: 'leave', from_id: 'A' }] });
    assert.deepEqual([...win.activeCoListeners], ['alex#2']);
    assert.equal(win.activeCoListenersDetails.length, 1);
});

test('same name does not let a previous host change permissions or end the session', () => {
    const { win, reply } = setup({ user_id: 'B', user_name: 'Alex' });
    win.guestCanControlHost = true;
    reply({ events: [
        { event: 'permission_update', from_id: 'A', from_name: 'Alex', data: { allow_control: false } },
        { event: 'leave', from_id: 'A', from_name: 'Alex' }
    ] });
    assert.equal(win.guestCanControlHost, true);
    assert.equal(win.listeningAlongFriend.user_id, 'B');
});

test('current host can change permission and end the session', () => {
    const { win, reply } = setup({ user_id: 'B' });
    reply({ events: [
        { event: 'permission_update', from_id: 'B', data: { allow_control: false } },
        { event: 'kick', from_id: 'B' }
    ] });
    assert.equal(win.guestCanControlHost, false);
    assert.equal(win.listeningAlongFriend, null);
});

test('failed polls cannot keep a silent guest or avatar alive', () => {
    const { win, engine, reply } = setup(null);
    reply({ events: [{ event: 'join', from_id: 'A', from_email: 'alex#1' }] });
    assert.equal(win.activeCoListenersDetails.length, 1);
    engine._listenerSeenAt['alex#1'] = Date.now() - engine.LISTENER_TIMEOUT_MS - 1;
    engine.socialTick(win);
    reply({}, 503);
    assert.equal(win.activeCoListeners.length, 0);
    assert.equal(win.activeCoListenersDetails.length, 0);
});

test('a guest keeps the original playback speed and seeks only for meaningful drift', () => {
    const { win, engine } = setup({ user_id: 'A' });
    const seeks = [], rates = [];
    Object.assign(win, { currentTrack: { videoId: 'song' }, isPlaying: true, currentTime: 10,
        guestCanControlHost: true, lastLocalActionTimestamp: Date.now() - 2100,
        seekLocalOnly: pos => seeks.push(pos), setListenSyncRate: rate => rates.push(rate) });
    const follow = position => engine.syncWithHostPeer(win, { user_id: 'A',
        now_playing: { videoId: 'song', is_playing: true, position } });
    follow(10.08);
    assert.deepEqual(seeks, []);
    follow(10.28);
    assert.deepEqual(seeks, []);
    assert.deepEqual(rates, [], 'correction never adjusts playback speed');
    win.currentTime = 10.75;
    follow(13.1);
    assert.deepEqual(seeks, [13.1]);
    assert.deepEqual(rates, []);
    win.currentTime = 10.85;
    win.lastSeekTimestamp = Date.now();
    follow(10.85);
    assert.equal(seeks.length, 1);
});

test('periodic drift needs two distinct host reports and corrects each report at most once', () => {
    const { win, engine } = setup({ user_id: 'A' });
    const seeks = [];
    const clock = Date.now();
    Object.assign(win, {currentTrack:{videoId:'song'}, isPlaying:true, currentTime:10,
        seekLocalOnly:pos => seeks.push(pos)});
    const follow = (position, timestamp) => engine.syncWithHostPeer(win, {user_id:'A',
        now_playing:{videoId:'song', is_playing:true, position, timestamp}});
    follow(12, clock / 1000);
    follow(12, clock / 1000);
    assert.deepEqual(seeks, []);
    follow(12, (clock + 1000) / 1000);
    assert.deepEqual(seeks, [12]);
    follow(20, (clock + 1000) / 1000);
    assert.deepEqual(seeks, [12]);
});

test('quiet join catch-up ignores a small playing drift but a manual command still aligns it', () => {
    const { win, engine } = setup({ user_id: 'A' });
    const seeks = [];
    Object.assign(win, { currentTrack: { videoId: 'song' }, isPlaying: true, currentTime: 10,
        seekLocalOnly: p => seeks.push(p) });
    const play = {event: 'play', from_id: 'A', data: {videoId: 'song', position: 10.3, sync: true}};
    engine.handleSocialEvents(win, [play]);
    assert.deepEqual(seeks, []);
    play.data.sync = false;
    engine.handleSocialEvents(win, [play]);
    assert.deepEqual(seeks, [10.3]);
});

test('relay timestamps compensate polling delay even with a skewed host clock', () => {
    const { win, reply } = setup({ user_id: 'A' });
    const seeks = [];
    Object.assign(win, { currentTrack: { videoId: 'song' }, isPlaying: true, currentTime: 1,
        seekLocalOnly: pos => seeks.push(pos), formatPlaybackTime: String });
    reply({ events: [{ event: 'seek', from_id: 'A', timestamp: (now - 1100) / 1000,
        data: { position: 30, videoId: 'song', playing: true, at: Date.now() + 5900 } }] });
    assert.ok(Math.abs(seeks[0] - 31.1) < 0.05, 'expected 31.1s, got ' + seeks);
});

test('first frame of a host track change accounts for time queued at the relay', () => {
    const { win, reply } = setup({ user_id: 'A' });
    win.currentTrack = { videoId: 'old' };
    win.playOnlineTrack = track => { win.currentTrack = track; };
    reply({ events: [{ event: 'track_change', from_id: 'A', timestamp: (now - 1250) / 1000,
        data: { track: { videoId: 'next' } } }] });
    assert.equal(win.currentTrack.videoId, 'next');
    assert.ok(Math.abs(win.pendingListenAlongSeekPosition - 1.25) < 0.05);
    assert.ok(win.pendingListenAlongSeekAt > 0, "advance the queued position during stream startup");
});

test('matching host snapshot anchors a remote switch immediately without undoing a manual seek', () => {
    const { win, reply, engine } = setup({ user_id: 'A' });
    Object.assign(win, { currentTrack: {videoId: 'old'}, guestCanControlHost: true,
        playOnlineTrack(track) { this.currentTrack = track; this.isLoadingAudio = true; this.isPlaying = true; } });
    const watch = { user_id: 'A', now_playing: { videoId: 'next', is_playing: true,
        is_loading: false, position: 0.85, timestamp: Date.now()/1000 } };
    reply({ events: [{ event: 'track_change', from_id: 'A', timestamp: (now - 1300)/1000,
        data: { track: { videoId: 'next' } } }], watch });
    assert.ok(Math.abs(win.pendingListenAlongSeekPosition - 0.85) < 0.1);
    assert.ok(win.pendingListenAlongSeekAt > 0);
    win.lastLocalActionTimestamp = Date.now() + 1;
    win.pendingListenAlongSeekPosition = 65;
    engine.syncWithHostPeer(win, watch);
    assert.equal(win.pendingListenAlongSeekPosition, 65);
});

test('relay midpoint keeps a slow tick from biasing playback age across different clocks', () => {
    const engine = vm.createContext({});
    vm.runInContext(source, engine);
    engine.recordRelayTime(now - 5000, now - 100, now + 100);
    engine.recordRelayTime(now - 4900, now - 500, now + 500);
    assert.equal(engine.relayTime(now + 600), now - 4400);
    assert.equal(engine.relayTime(now + 70000), 0);
});

test('host snapshots and follow-up play events use the same relay timeline', () => {
    const engine = vm.createContext({ Date: { now: () => now } });
    vm.runInContext(source, engine);
    engine.recordRelayTime(now + 4900, now - 200, now);
    const stamp = now + 4700;
    assert.equal(engine.hostStampAgeSec('host', now - 90000, 600, stamp), 0.3);
    const ev = { data: { playing: true, at: now - 90000, relay_ms: stamp }, relayAgeSec: 0.1 };
    assert.equal(engine._eventTransitSec({}, ev), 0.3);
    ev.data.playing = false;
    assert.equal(engine._eventTransitSec({}, ev), 0);
});

test('delayed snapshots cannot rewind a guest seek but the guard expires', () => {
    const { win, engine } = setup({ user_id: 'A' });
    const seeks = [];
    Object.assign(win, { currentTrack: { videoId: 'song' }, guestCanControlHost: true,
        isPlaying: true, currentTime: 91, lastManualSeekPosition: 91, lastManualSeekTimestamp: Date.now() - 2400,
        seekLocalOnly: p => seeks.push(p) });
    const watch = { user_id: 'A', now_playing: { videoId: 'song', position: 45, is_playing: true } };
    engine.syncWithHostPeer(win, watch);
    assert.deepEqual(seeks, []);
    win.lastManualSeekTimestamp -= 3000;
    engine.syncWithHostPeer(win, watch);
    assert.deepEqual(seeks, [45]);
});

test('a fresh host timestamp may still describe playback before the guest command arrived', () => {
    const { win, engine } = setup({ user_id: 'A' });
    const seeks = [], clock = Date.now();
    engine.recordRelayTime(clock - 4000, clock - 4100, clock - 3900);
    Object.assign(win, { currentTrack: { videoId: 'song' }, guestCanControlHost: true,
        isPlaying: true, currentTime: 91, lastManualSeekTimestamp: clock - 2400,
        lastManualSeekPosition: 91, seekLocalOnly: p => seeks.push(p) });
    const np = {videoId: 'song', position: 17, is_playing: true, relay_ms: clock - 400};
    engine.syncWithHostPeer(win, { user_id: 'A', now_playing: np });
    assert.deepEqual(seeks, []);
    np.position = 93;
    engine.syncWithHostPeer(win, { user_id: 'A', now_playing: np });
    assert.deepEqual(seeks, [93]);
});

test('first ready watch can correct a stalled opening seek without relaxing ordinary seek cooldown', () => {
    const { win, engine } = setup({ user_id: 'A' });
    const seeks = [], nowMs = Date.now();
    Object.assign(win, { currentTrack: { videoId: 'song' }, isPlaying: true, currentTime: 4,
        lastTrackSwitchTimestamp: nowMs - 2200, lastHostSwitchTimestamp: nowMs - 2200,
        postLoadGraceTimestamp: nowMs - 510, lastSeekTimestamp: nowMs - 510,
        seekLocalOnly: pos => seeks.push(pos) });
    const watch = { user_id: 'A', now_playing: {videoId: 'song', is_playing: true, position: 4.6} };
    engine.syncWithHostPeer(win, watch);
    assert.deepEqual(seeks, [4.6]);
    win.lastSeekTimestamp += 100;
    engine.syncWithHostPeer(win, watch);
    assert.deepEqual(seeks, [4.6]);
});

test('a stalled guest poll refreshes once on recovery, fast polls wait for the timer', () => {
    for (const delay of [300, 2300]) {
        const { win, reply, engine } = setup({ user_id: 'A' });
        let calls = 0;
        win.socialTick = () => calls++;
        engine.Date = { now: () => engine._tick.startedAt + delay };
        reply({ watch: { user_id: 'A' } });
        assert.equal(calls, delay > 1500 ? 1 : 0);
    }
});

test('socket hints arriving during a tick coalesce into one follow-up', () => {
    const { win, engine, reply } = setup({user_id:'A'});
    let refreshes = 0;
    win.socialTick = () => refreshes++;
    engine.socketWake(win);
    engine.socketWake(win);
    assert.equal(refreshes, 0);
    reply({events: []});
    assert.equal(refreshes, 1);
    engine.socketWake(win);
    assert.equal(refreshes, 2);
});

test('next-song hints change presence only in a room and accept only video IDs', () => {
    const {win, engine} = setup(null);
    Object.assign(win, {currentTrack: {videoId: 'current'}, getTrackCoverUrl: () => '',
        predictableNextVideoId: () => 'abcdefghijk'});
    const presence = () => engine._presenceNowPlaying(win);
    assert.equal(presence().next_video_id, '');
    win.activeCoListeners = ['guest'];
    const queued = presence();
    assert.equal(queued.next_video_id, 'abcdefghijk');
    win.predictableNextVideoId = () => 'file:///private';
    assert.equal(presence().next_video_id, '');
    assert.notEqual(engine._presenceKey(queued), engine._presenceKey(presence()));
});

test('small backwards drift never slows a guest or shifts pitch', () => {
    const {win, engine} = setup({user_id:'A'});
    const rates = [];
    Object.assign(win, {currentTrack: {videoId:'song'}, isPlaying:true, currentTime: 10.3,
        setListenSyncRate: rate => rates.push(rate), seekLocalOnly: () => assert.fail('unexpected seek')});
    const np = {videoId:'song', is_playing:true, position: 10};
    engine.syncWithHostPeer(win, {user_id:'A', now_playing:np});
    assert.deepEqual(rates, []);
    win.isPlaying = false;
    np.is_playing = false;
    np.position = 10.3;
    engine.syncWithHostPeer(win, {user_id:'A', now_playing:np});
    assert.deepEqual(rates, []);
});

test('socket cues only open the predicted track from the current host and never replay it', () => {
    const {win, engine} = setup({user_id: 'host'});
    engine.relayTime = () => now;
    const vid = 'abcdefghijk';
    win.listenPrefix = {videoId: vid};
    win.listenAlongPrebufferVid = vid;
    let plays = 0;
    win.playOnlineTrack = track => { win.currentTrack = track; win.isLoadingAudio = true; plays++; };
    const send = fields => engine.receiveTrackReady(win, JSON.stringify({
        opening: true, from_id: 'host', videoId: vid, relay_ms: now - 2000, ...fields
    }));
    send({from_id: 'other'});
    send({relay_ms: now - 6000});
    send({videoId: 'zzzzzzzzzzz'});
    assert.equal(plays, 0);
    send({});
    send({});
    assert.equal(plays, 1);
    assert.equal(win.pendingListenAlongSeekPosition, 2);
    send({opening: false, position: 0.1, relay_ms: now - 1300});
    assert.ok(Math.abs(win.pendingListenAlongSeekPosition - 1.4) < 0.001);
    win.lastSeekTimestamp = Date.now() + 1;
    send({opening: false, position: 0.1});
    assert.ok(Math.abs(win.pendingListenAlongSeekPosition - 1.4) < 0.001);
});
