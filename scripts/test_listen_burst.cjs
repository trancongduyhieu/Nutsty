const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const source = fs.readFileSync(path.join(__dirname, '../components/social_engine.js'), 'utf8');
const detached = [], seeks = [];
const ctx = vm.createContext({
  Date, Math, JSON, String, Number, Boolean, Array, Object, isNaN,
  Quickshell: { execDetached: (args) => detached.push(args) },
  I18n: { tr: (_vi, en) => en },
  coListenersPopover: { visible: false, openAt() {} },
  hostFollowupSyncTimer: { restart() {} }, listenAlongSeekSafetyTimer: { restart() {} },
  suggestTrackToast: { showSuggestion() {} }, floatingChatContainer: { spawnBubble() {} },
});
vm.runInContext(source, ctx, { filename: 'social_engine.js' });

function instance({ host = false, unlocked = true, track = 'song-a' } = {}) {
  detached.length = 0; seeks.length = 0;
  return {
    listeningAlongFriend: host ? null : { user_id: 'host-id', email: 'host@test' },
    activeCoListeners: host ? [{ user_id: 'guest-id', email: 'guest@test' }] : [],
    activeCoListenersDetails: [], allowCoListenerControl: unlocked,
    currentTrack: { videoId: track, path: 'ytdl://' + track }, currentTime: 0,
    isPlaying: true, isLoadingAudio: false, appDir: '/tmp', lastLocalActionTimestamp: 0,
    lastTrackSwitchTimestamp: 0, lastSeekTimestamp: 0, pendingListenAlongSeekPosition: 0,
    syncNowPlaying() {}, seekLocalOnly(p) { seeks.push(p); this.currentTime = p; },
    showToast() {}, notify() {}, ensureCoListenerRegistered() {}, formatPlaybackTime(p) { return String(p); },
    sendSocialEventFast() {},
  };
}
function ev(type, who, position, track = 'song-a') {
  return { event: type, from_id: who, data: { videoId: track, position } };
}
function check(ok, msg) { console.log((ok ? 'ok   ' : 'FAIL ') + msg); if (!ok) process.exitCode = 1; }

// Detached Python daemon invocations can arrive out of order; only final batch transport state
// should be sent, while the final position in a run of seeks wins.
const guest = instance();
ctx.handleSocialEvents(guest, [ev('pause', 'host-id', 10), ev('play', 'host-id', 20), ev('pause', 'host-id', 30)]);
check(detached.length === 1 && detached[0].includes('pause'), 'pause/play burst sends only final pause to daemon');
check(seeks.length === 1 && seeks[0] === 30, 'pause burst applies the final host position');

const seekGuest = instance();
ctx.handleSocialEvents(seekGuest, [ev('seek', 'host-id', 12), ev('seek', 'host-id', 84)]);
check(seeks.length === 1 && seeks[0] === 84, 'conflicting seeks in one poll apply only the last host seek');

const switched = instance({ track: 'song-b' });
ctx.handleSocialEvents(switched, [ev('pause', 'host-id', 90, 'song-a')]);
check(switched.isPlaying === true && detached.length === 0 && seeks.length === 0, 'old-track pause cannot stop or seek the new track');

const locked = instance({ host: true, unlocked: false });
ctx.handleSocialEvents(locked, [ev('seek', 'guest-id', 55)]);
check(seeks.length === 0, 'locked listener cannot override host position');

const localSeek = instance({ host: true, unlocked: true });
localSeek.lastManualSeekTimestamp = Date.now();
const corrective = [];
localSeek.sendSocialEventFast = (...args) => corrective.push(args);
ctx.handleSocialEvents(localSeek, [ev('seek', 'guest-id', 55)]);
check(seeks.length === 0 && corrective.some((a) => a[0] === 'seek'), 'recent host seek wins and immediately corrects the guest');

const remoteSeek = instance({ host: true });
remoteSeek.lastSeekTimestamp = Date.now();
ctx.handleSocialEvents(remoteSeek, [ev('seek', 'guest-id', 41)]);
check(seeks[0] === 41, 'a prior remote seek does not lock out the guest');

const evenBurst = instance();
ctx.handleSocialEvents(evenBurst, ['pause', 'play', 'pause', 'play'].map(type => ev(type, 'host-id', 10)));
check(evenBurst.isPlaying && detached.length === 0, 'an even burst leaves playing mpv uninterrupted');

const tracks = instance();
const loaded = [];
tracks.playOnlineTrack = trk => { loaded.push(trk.videoId); tracks.currentTrack = trk; };
ctx.handleSocialEvents(tracks, ['3', '1', '2', '3'].map(videoId => ({
  event: 'track_change', from_id: 'host-id', data: { track: { videoId } }
})));
check(loaded.join() === '3', 'rapid changes start only the final track resolver');

const handover = instance();
handover.playOnlineTrack = trk => { handover.currentTrack = trk; handover.isPlaying = true; };
ctx.handleSocialEvents(handover, [ev('pause', 'host-id', 23), {
  event: 'track_change', from_id: 'host-id', data: { track: { videoId: 'song-b' } }
}]);
check(handover.currentTrack.videoId === 'song-b' && !detached.length && !seeks.length,
  'pause before a track change cannot race the new file load');

const reordered = instance();
function stamped(position, at) {
  const item = ev('seek', 'host-id', position);
  item.data.at = at;
  return item;
}
ctx.handleSocialEvents(reordered, [stamped(91, 300), stamped(45, 200)]);
ctx.handleSocialEvents(reordered, [stamped(85, 250), stamped(91, 300)]);
check(seeks.join() === '91', 'older and duplicate seeks cannot override the latest target across polls');
ctx.handleSocialEvents(reordered, [stamped(4, 400)]);
check(seeks.join() === '91,4', 'a newer backwards seek remains valid');

const participant = instance();
participant.roomSeekTimer = { running: true, stop() { this.running = false; } };
ctx.handleSocialEvents(participant, [stamped(83, 100)]);
check(!participant.roomSeekTimer.running && seeks.join() === '83',
      'an explicit host seek cancels a queued guest target');
ctx.handleSocialEvents(participant, [ev('seek', 'host-id', 17)]);
check(seeks.join() === '83,17', 'legacy unstamped seeks still work');

const starting = instance();
Object.assign(starting, {isLoadingAudio: true, lastHostSwitchTimestamp: 1234, lastLocalActionTimestamp: 1234});
ctx.handleSocialEvents(starting, [ev('play', 'host-id', 0)]);
check(starting.lastLocalActionTimestamp === 1234, 'redundant play during host switch keeps the watch eligible');
