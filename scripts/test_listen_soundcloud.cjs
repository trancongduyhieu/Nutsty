// node --test scripts/test_listen_soundcloud.cjs
// Listen Along with a song played from SoundCloud (notch search or a SoundCloud import): it has no
// YouTube id, so the stream URL has to name it. Before this, a guest kept the old song when the host
// moved between two SoundCloud songs, ignored their positions, and got the stream sent to
// playOnlineTrack under a made-up id.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const source = fs.readFileSync(require.resolve('../components/social_engine.js'), 'utf8');

const SC1 = 'https://soundcloud.com/the-concept-band/knocked-up-mastered';
const SC2 = 'https://soundcloud.com/the-concept-band/the-concept-d-d-dance';

function setup() {
    class Request { static DONE = 4; open() {} setRequestHeader() {} send() {} }
    const engine = vm.createContext({ XMLHttpRequest: Request, Quickshell: { env: () => '', execDetached() {} },
        I18n: { tr: (_, en) => en }, coListenersPopover: { visible: false } });
    vm.runInContext(source, engine);
    const played = [];
    const win = {
        currentTrack: null, isPlaying: true, currentTime: 10, activeCoListeners: [], activeCoListenersDetails: [],
        listeningAlongFriend: { user_id: 'H', user_email: 'h#1', tag: 'h#1' }, allowCoListenerControl: false,
        getCurrentUserEmail: () => 'me', notify() {}, showToast() {}, sendSocialEventFast() {}, syncNowPlaying() {},
        isSameTrack: (a, b) => Boolean(a && b && a.path === b.path),
        playTrack: trk => { played.push(['playTrack', trk]); win.currentTrack = trk; },
        playOnlineTrack: trk => { played.push(['playOnlineTrack', trk]); win.currentTrack = trk; },
        togglePlay() {}, seekLocalOnly() {},
    };
    return { engine, win, played };
}

test('sync events of a SoundCloud song carry its URL, not a videoId', () => {
    const { engine, win } = setup();
    win.currentTrack = { title: 'Knocked Up', path: SC1 };
    const d = engine.listenSyncData(win, 42);
    assert.equal(d.videoId, '');
    assert.equal(d.streamKey, SC1);
    win.currentTrack = { title: 'yt', videoId: 'abcdefghijk', path: 'ytdl://abcdefghijk' };
    assert.equal(engine.listenSyncData(win, 1).streamKey, undefined);
});

test('an event for the other SoundCloud song is not applied, one for this song is', () => {
    const { engine, win } = setup();
    win.currentTrack = { path: SC1 };
    assert.equal(engine._eventIsForOtherTrack(win, { data: { videoId: '', streamKey: SC2 } }), true);
    assert.equal(engine._eventIsForOtherTrack(win, { data: { videoId: '', streamKey: SC1 } }), false);
    win.isLoadingAudio = false;
    assert.ok(engine._eventPositionForMe(win, { data: { videoId: '', streamKey: SC1, position: 30 } }) >= 30);
    // an old client's event without any id is still taken, without a position
    assert.equal(engine._eventPositionForMe(win, { data: { videoId: '', position: 30 } }), -1);
});

test('joining a host on a SoundCloud song plays the stream, with no made-up id', () => {
    const { engine, win, played } = setup();
    win.listeningAlongFriend = null;
    engine.startListeningAlong(win, { user_id: 'H', user_email: 'h#1', user_name: 'Host',
        now_playing: { id: '', videoId: '', path: SC1, title: 'Knocked Up', artist: 'TRC', is_playing: true, position: 5 } });
    assert.equal(played.length, 1);
    assert.equal(played[0][0], 'playTrack');
    assert.equal(played[0][1].path, SC1);
    assert.equal(played[0][1].id, undefined);
    assert.equal(played[0][1].videoId, undefined);
});

test('host moving from one SoundCloud song to another switches the guest', () => {
    const { engine, win, played } = setup();
    win.currentTrack = { title: 'Knocked Up', path: SC1 };
    engine.handleSocialEvents(win, [{ event: 'track_change', from_id: 'H', from_email: 'h#1', from_tag: 'h#1',
        data: { track: { title: 'D-D-Dance', path: SC2 } } }]);
    assert.equal(played.length, 1);
    assert.equal(played[0][0], 'playTrack');
    assert.equal(played[0][1].path, SC2);
});
