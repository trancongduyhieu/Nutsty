// The "listen again" card and the Google history ping in components/playback_engine.js:
// a SoundCloud song played from the notch search once came back as a home card wearing its name
// and cover over the wrong YouTube video (the backend's title-lookup guess), so dragging that card
// to the notch played another song under its name. Run: node scripts/test_listen_again.cjs
const fs = require('fs'), vm = require('vm'), assert = require('assert');
const PE = vm.createContext({ console, Math, String, Array, Object, JSON, Number, Boolean, Date,
    I18n: { tr: (vi) => vi }, Quickshell: { execDetached: () => {}, env: () => "" } });
vm.runInContext(fs.readFileSync(__dirname + '/../components/playback_engine.js', 'utf8'), PE);

const sc = { title: "TÚY ÂM", artist: "Xesi", image: "https://i1.sndcdn.com/a-t500x500.jpg", source: "soundcloud",
             path: "https://api.soundcloud.com/tracks/soundcloud%3Atracks%3A339452759" };
const yt = { id: "yt_8BVsIRMG7GI", title: "Có Em", artist: "Madihu", image: "https://i.ytimg.com/x.jpg", path: "ytdl://8BVsIRMG7GI" };
const local = { title: "Có Em", artist: "Madihu", path: "/home/u/Music/co-em.flac" };
const hit = { success: true, videoId: "8BVsIRMG7GI", title: "TÚY ÂM", artist: "Xesi" };

// a guess for another song makes no card
assert.strictEqual(PE.listenAgainItem(sc, hit), null);
assert.strictEqual(PE.listenAgainItem(local, hit), null);
assert.strictEqual(PE.listenAgainItem(yt, { success: true }), null);
// the video itself does, with its own name and cover
const card = PE.listenAgainItem(yt, hit);
assert.strictEqual(card.videoId, "8BVsIRMG7GI");
assert.strictEqual(card.path, "ytdl://8BVsIRMG7GI");
assert.strictEqual(card.title, "Có Em");
assert.strictEqual(card.image, yt.image);

// SoundCloud songs are not sent to the YouTube history; YouTube and local songs are
const proc = { running: false, command: null };
const win = { syncHistoryToGoogle: true };
PE.trackPlayback(win, sc, proc);
assert.strictEqual(proc.command, null);
PE.trackPlayback(win, yt, proc);
assert.strictEqual(proc.command[4], yt.path);
PE.trackPlayback(win, local, proc);
assert.strictEqual(proc.command[4], local.path);

console.log('listen again: OK');
