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

test('a guest corrects sustained sub-second drift but ignores timing noise', () => {
    const { win, engine } = setup({ user_id: 'A' });
    const seeks = [];
    Object.assign(win, { currentTrack: { videoId: 'song' }, isPlaying: true, currentTime: 10,
        guestCanControlHost: true, lastLocalActionTimestamp: Date.now() - 2100,
        seekLocalOnly: pos => seeks.push(pos) });
    const follow = position => engine.syncWithHostPeer(win, { user_id: 'A',
        now_playing: { videoId: 'song', is_playing: true, position } });
    follow(10.08);
    assert.deepEqual(seeks, []);
    follow(10.75);
    assert.deepEqual(seeks, [10.75]);
    win.lastSeekTimestamp = Date.now();
    follow(10.85);
    assert.equal(seeks.length, 1);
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
});
