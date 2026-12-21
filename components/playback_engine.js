// Nutsty Playback & Browse Engine (Playback Execution, Queue Lifecycle, Radio & MPV Status Handlers)
// Deep frontend module consolidating all audio playback state machines, IPC triggers, and queue mutators.

function extractTrackDuration(trk) {
    if (!trk) return 0.0;
    if (typeof trk.durationMs === "number" && trk.durationMs > 0) {
        return trk.durationMs / 1000.0;
    }
    if (typeof trk.duration_seconds === "number" && trk.duration_seconds > 0) {
        return trk.duration_seconds;
    }
    if (typeof trk.duration === "number" && trk.duration > 0) {
        return trk.duration;
    }
    if (typeof trk.duration === "string" && trk.duration.indexOf(":") !== -1) {
        var parts = trk.duration.trim().split(":");
        if (parts.length === 2) {
            var m = parseInt(parts[0], 10) || 0;
            var sec = parseInt(parts[1], 10) || 0;
            return m * 60 + sec;
        } else if (parts.length === 3) {
            var h = parseInt(parts[0], 10) || 0;
            var m2 = parseInt(parts[1], 10) || 0;
            var s2 = parseInt(parts[2], 10) || 0;
            return h * 3600 + m2 * 60 + s2;
        }
    }
    if (typeof trk.length === "number" && trk.length > 0) {
        return trk.length;
    }
    if (typeof trk.length === "string" && trk.length.indexOf(":") !== -1) {
        var partsL = trk.length.trim().split(":");
        if (partsL.length === 2) {
            var mL = parseInt(partsL[0], 10) || 0;
            var secL = parseInt(partsL[1], 10) || 0;
            return mL * 60 + secL;
        }
    }
    return 0.0;
}

function isTrackOnline(trk) {
    if (!trk) return false;
    // 1. Explicit remote streaming URLs
    if (trk.path && (trk.path.startsWith("ytdl://") || trk.path.startsWith("http://") || trk.path.startsWith("https://"))) return true;
    // 2. Explicit local filesystem path is ALWAYS local, NEVER online!
    if (trk.path && (trk.path.startsWith("/") || trk.path.startsWith("file://") || trk.path.indexOf(":\\") !== -1 || trk.path.indexOf(":/") !== -1)) return false;
    // 3. Explicit online source
    if (trk.source === "youtube" || trk.source === "online") return true;
    // 4. Remote video ID without a local file path
    if (trk.videoId || (trk.id && typeof trk.id === "string" && trk.id.length > 5)) return true;
    return !trk.path;
}

function extractTrackVideoId(trk) {
    if (!trk) return "";
    var v = trk.videoId || trk.id || (trk.path && trk.path.startsWith("ytdl://") ? trk.path.replace("ytdl://", "") : "");
    if (!v) return "";
    var s = String(v);
    if (s.startsWith("yt_")) s = s.replace(/^yt_/, "");
    if (s.indexOf("watch?v=") !== -1) s = s.split("watch?v=")[1].split("&")[0];
    return s.trim();
}

function isSameTrack(a, b) {
    if (!a || !b) return false;
    if (a.path && b.path && a.path === b.path) return true;
    var vidA = extractTrackVideoId(a);
    var vidB = extractTrackVideoId(b);
    if (vidA && vidB && vidA === vidB) return true;
    var nameA = String(a.title || a.name || "").trim().toLowerCase();
    var nameB = String(b.title || b.name || "").trim().toLowerCase();
    if (nameA && nameB && nameA === nameB) {
        var artA = String(a.artist || "").trim().toLowerCase();
        var artB = String(b.artist || "").trim().toLowerCase();
        if (!artA || !artB || artA === artB || artA.indexOf(artB) !== -1 || artB.indexOf(artA) !== -1) return true;
    }
    return false;
}

function findLocalDownloadedTrack(win, trk) {
    if (!trk) return null;
    var rVid = trk.videoId || trk.id || (trk.path && trk.path.startsWith("ytdl://") ? trk.path.replace("ytdl://", "") : "");
    if (rVid && String(rVid).startsWith("yt_")) rVid = String(rVid).replace(/^yt_/, "");

    if (trk.path && win.isLocalPathExisting(trk.path)) {
        return trk;
    }

    var dlRef = (typeof downloadManager !== "undefined" && downloadManager) ? downloadManager : ((typeof DownloadManager !== "undefined") ? DownloadManager : null);
    if (rVid && dlRef && dlRef.downloadTasks) {
        var dTask = dlRef.downloadTasks[rVid];
        if (dTask && (dTask.state === 3 || dTask.status === "completed") && dTask.path && win.isLocalPathExisting(dTask.path)) {
            return {
                path: dTask.path,
                videoId: rVid,
                title: dTask.title || trk.title || trk.name || "",
                name: dTask.title || trk.title || trk.name || "",
                artist: dTask.artist || trk.artist || "",
                image: trk.image || trk.cover || dTask.thumbnail || ""
            };
        }
    }

    var tName = String(trk.title || trk.name || "").toLowerCase().trim();
    var tArtist = String(trk.artist || "").toLowerCase().trim();
    if (win.allTracks && win.allTracks.length > 0) {
        for (var i = 0; i < win.allTracks.length; i++) {
            var lt = win.allTracks[i];
            if (!lt || !lt.path || !win.isLocalPathExisting(lt.path)) continue;
            var ltVid = lt.videoId || "";
            if (rVid && (ltVid === rVid || (lt.image && String(lt.image).indexOf(rVid) !== -1))) {
                return lt;
            }
            var ltName = String(lt.title || lt.name || "").toLowerCase().trim();
            var ltArtist = String(lt.artist || "").toLowerCase().trim();
            if (tName && ltName === tName && (!tArtist || !ltArtist || ltArtist.indexOf(tArtist) !== -1 || tArtist.indexOf(ltArtist) !== -1)) {
                return lt;
            }
        }
    }
    return null;
}

// -----------------------------------------------------------------------------
// Crossfade & AutoMix (backend: player_daemon.py crossfade_play / automix_plan)
// The blend starts a little before its fade point so the daemon has time to
// open the outgoing tail; the UI switches to the next track at that moment.
// -----------------------------------------------------------------------------
var CROSSFADE_LEAD_SEC = 3.0;
var CROSSFADE_MIN_TRACK_SEC = 30.0;

function trackKeyOf(trk) {
    if (!trk) return "";
    return extractTrackVideoId(trk) || trk.path || trk.title || trk.name || "";
}

function dispatchPlay(win, path, title, artist, image, epoch, durationSec) {
    // Track length helps the backend match the song on Tidal (lossless); 0 when unknown
    var dur = String(Math.round(Number(durationSec) || 0));
    var base = ["python3", win.appDir + "/backend/player_daemon.py"];
    var plan = win.crossfadeArmedPlan;
    var armed = win.crossfadeArmed && plan && (Date.now() - (win.crossfadeArmedAt || 0) < 4000);
    win.crossfadeArmed = false;
    win.crossfadeArmedPlan = null;
    if (armed) {
        Quickshell.execDetached(base.concat(["crossfade_play", path, title, artist, image, String(epoch),
            String(plan.fade_at), String(plan.duration), String(plan.in_start || 0), dur]));
    } else {
        win.crossfadeHandoverUntil = 0;
        var args = ["play", path, title, artist, image, String(epoch), dur];
        var prepared = win.listenPrefix;
        if (isListenAlongGuest(win) && prepared && path === "ytdl://" + prepared.videoId &&
                Date.now() - prepared.at < 900000) {
            args.push(prepared.url, String(pendingListenPosition(win) || 0));
            win.listenPrefix = null;
            if (win.playPrepared && win.playPrepared(args)) return;
        }
        Quickshell.execDetached(base.concat(args));
    }
}

// A Listen Along guest: it follows the host and never picks the next song on its own
function isListenAlongGuest(win) {
    return Boolean(win.listeningAlongFriend) && (!win.activeCoListeners || win.activeCoListeners.length === 0);
}

// track_change for co-listeners; `auto` when the song ended and the queue moved on, so guests do
// not read it as the host pressing Next (playNext stores the key of the song it advanced to)
function trackChangePayload(win, trk) {
    var autoKey = win.autoAdvanceTrackKey || "";
    win.autoAdvanceTrackKey = "";
    var payload = { track: trk };
    if (autoKey && autoKey === trackKeyOf(trk)) payload.auto = true;
    if (win.autoReplayTrackKey && win.autoReplayTrackKey === trackKeyOf(trk)) payload.restart = true;
    win.autoReplayTrackKey = "";
    if ((win.listeningAlongFriend || (win.activeCoListeners && win.activeCoListeners.length)) &&
            typeof win.roomQueueForTrackChange === "function") {
        var roomQueue = win.roomQueueForTrackChange(trk);
        if (roomQueue.length) {
            payload.queue = roomQueue;
            payload.queue_at = Date.now();
        }
    }
    return payload;
}

// Until mpv opens the new song it still reports the previous file (paused by the switch, while
// yt-dlp resolves the new stream). Those reports describe the old song: taking them as the new
// one shows its position under the new title, sends it to co-listeners, un-pauses the old song
// (post-load grace) and can even auto-advance past the new song. Remember the old path and ignore
// status for it until mpv reports another file (crossfade has its own handover, see dispatchPlay).
function armStaleStatusGuard(win, prevTrk, nextTrk) {
    if (win.crossfadeArmed) return;
    if (prevTrk && win.isSameTrack(prevTrk, nextTrk)) return;
    var oldPath = win.lastMpvPath || "";
    // Going back to the song mpv still holds: its reports are the right ones
    if (!oldPath || (win.lastMpvPathKey && win.lastMpvPathKey === trackKeyOf(nextTrk))) {
        win.staleStatusPath = "";
        return;
    }
    win.staleStatusPath = oldPath;
}

// Repeat modes (win.repeatMode): "off" stops when the queue runs out, "all" starts the queue
// (or a new shuffle round) again, "one" replays the current song when it ends naturally.
// A skip pressed by the user always moves on, wrapping around like "all".
//
// Shuffle draws without replacement: win.shufflePlayed holds the keys already heard this
// round, so 1 -> 5 -> 6 -> 1 cannot happen until every song in the queue has played.

function markShufflePlayed(win, key) {
    if (!key) return;
    var played = win.shufflePlayed || {};
    if (played[key]) return;
    var copy = Object.assign({}, played);
    copy[key] = true;
    win.shufflePlayed = copy;
}

// Bookkeeping when shuffle moves from curKey to nextTrk (skip, natural end or AutoMix)
function noteShuffleAdvance(win, curKey, nextTrk) {
    if (!win.isShuffle) return;
    markShufflePlayed(win, curKey);
    var nextKey = trackKeyOf(nextTrk);
    // Every song of the round has played: start a new round from here
    if (nextKey && (win.shufflePlayed || {})[nextKey]) {
        win.shufflePlayed = {};
        markShufflePlayed(win, curKey);
    }
    win.shuffleHistory = (win.shuffleHistory || []).concat([curKey]).slice(-200);
}

// Index of the song after curIdx, or -1 when playback should stop (end of queue, repeat off).
// Does not change state, so peekNextTrack and playNext can share it.
function chooseNextIndex(win, curIdx, userSkip) {
    var list = win.currentTracks;
    var n = list.length;
    if (curIdx === -1) return 0;
    var wrap = userSkip || win.repeatMode === "all";
    if (win.isShuffle && n > 1) {
        var curKey = trackKeyOf(list[curIdx]);
        var played = win.shufflePlayed || {};
        var fresh = [], others = [];
        for (var i = 0; i < n; i++) {
            if (i === curIdx) continue;
            var k = trackKeyOf(list[i]);
            if (k && k === curKey) continue;
            others.push(i);
            if (!k || !played[k]) fresh.push(i);
        }
        var pool = fresh.length > 0 ? fresh : (wrap ? others : []);
        if (pool.length === 0) return -1;
        return pool[Math.floor(Math.random() * pool.length)];
    }
    if (curIdx + 1 < n) return curIdx + 1;
    return wrap ? 0 : -1;
}

// Next track the queue will play when the current one ends; shuffle picks are remembered so
// the AutoMix analysis and the real switch agree on the same song.
function peekNextTrack(win) {
    if (!win.currentTrack || !win.currentTracks || win.currentTracks.length === 0) return null;
    var curIdx = win.currentTracks.findIndex(t => win.isSameTrack(t, win.currentTrack));
    if (curIdx === -1) return win.currentTracks[0];
    var headIdx = upNextHeadIndex(win);
    if (headIdx >= 0) return win.currentTracks[headIdx];
    if (win.isShuffle && win.currentTracks.length > 1) {
        var curKey = trackKeyOf(win.currentTrack);
        var pick = win.shuffleNextPick;
        if (pick && pick.fromKey === curKey && pick.index < win.currentTracks.length && pick.index !== curIdx) {
            return win.currentTracks[pick.index];
        }
        markShufflePlayed(win, curKey);
        var idx = chooseNextIndex(win, curIdx, false);
        if (idx < 0) return null;
        win.shuffleNextPick = { fromKey: curKey, index: idx };
        return win.currentTracks[idx];
    }
    var nextIdx = chooseNextIndex(win, curIdx, false);
    return nextIdx < 0 ? null : win.currentTracks[nextIdx];
}

function playablePathOf(win, trk) {
    if (!trk) return "";
    var localMatch = win.findLocalDownloadedTrack ? win.findLocalDownloadedTrack(trk) : null;
    if (localMatch && localMatch.path) return localMatch.path;
    var vid = extractTrackVideoId(trk);
    if (vid) return "ytdl://" + vid;
    return trk.path || "";
}

// From 80% of a track, resolve and decode the next track's artwork in the background so the
// switch (AutoMix or a plain advance) shows the right cover at once
function maybePrefetchNextCover(win) {
    var dur = win.totalDuration;
    if (!(dur > 0) || win.currentTime < dur * 0.8) return;
    var key = trackKeyOf(win.currentTrack);
    if (!key) return;
    var nextTrk = peekNextTrack(win);
    if (!nextTrk) return;
    var pairKey = key + ">" + trackKeyOf(nextTrk);   // queue edits after 80% get a new prefetch
    if (win.coverPrefetchKey === pairKey) return;
    win.coverPrefetchKey = pairKey;
    if (typeof win.prefetchTrackCover === "function") win.prefetchTrackCover(nextTrk);
}

// From 50% of a track, measure the next track's bass in the background so its backdrop pulses
// from the first beat (decoding a whole song takes a few seconds)
function maybePrefetchNextBass(win) {
    if (!win.bassWanted || win.liteMode || !win.isPlaying) return;
    var dur = win.totalDuration;
    if (!(dur > 0) || win.currentTime < dur * 0.5) return;
    var key = trackKeyOf(win.currentTrack);
    if (!key) return;
    var nextTrk = peekNextTrack(win);
    if (!nextTrk) return;
    var pairKey = key + ">" + trackKeyOf(nextTrk);   // queue edits after 50% measure the new next track
    if (win.bassPrefetchKey === pairKey) return;
    win.bassPrefetchKey = pairKey;
    if (typeof win.requestBassPulse === "function") win.requestBassPulse(nextTrk, false);
}

// Seconds before the blend starts that the Now Playing view shows the upcoming track
var MIX_PREVIEW_SEC = 14.0;

function clearMixUpcoming(win) {
    if (win.mixUpcoming) win.mixUpcoming = null;
}

// Publish the upcoming mix for the Now Playing view. Reassigned only when something
// visible changes, so bindings don't re-evaluate on every status tick.
// True when trk is the song an armed AutoMix blend is switching to
function isMixSwitchTo(win, trk) {
    return Boolean(win.crossfadeArmed && win.mixActive && trk && trackKeyOf(trk) === win.mixActive.toKey);
}

function publishMixUpcoming(win, nextTrk, leadSec, blendSec) {
    var fadeAtMs = Date.now() + leadSec * 1000;
    var cur = win.mixUpcoming;
    var fromKey = trackKeyOf(win.currentTrack), toKey = trackKeyOf(nextTrk);
    if (cur && cur.fromKey === fromKey && cur.toKey === toKey && Math.abs(cur.fadeAtMs - fadeAtMs) < 400
            && Math.abs(cur.durMs - blendSec * 1000) < 50) return;
    win.mixUpcoming = { from: win.currentTrack, to: nextTrk, fromKey: fromKey, toKey: toKey,
                        fadeAtMs: fadeAtMs, durMs: blendSec * 1000 };
    // Measure the incoming track ahead of the blend when its length is not known yet
    if (extractTrackDuration(nextTrk) <= 0 && win.mixNextDurationKey !== toKey) {
        win.mixNextDurationKey = toKey;
        win.mixNextDuration = 0;
        win.requestMixNextDuration(toKey, playablePathOf(win, nextTrk), nextTrk.title || nextTrk.name || "", nextTrk.artist || "");
    }
}

function maybeStartCrossfade(win, seekGrace) {
    if (!win.crossfadeEnabled || win.repeatMode === "one" || win.listeningAlongFriend || win.bitPerfectActive) { clearMixUpcoming(win); return false; }
    if (win.isLoadingAudio || !win.isPlaying || seekGrace) return false;
    if (win.isSleepTimerActive && win.sleepTimerMode === "end_of_track") { clearMixUpcoming(win); return false; }
    var dur = win.totalDuration;
    if (!(dur >= CROSSFADE_MIN_TRACK_SEC)) { clearMixUpcoming(win); return false; }
    var key = trackKeyOf(win.currentTrack);
    if (!key || win.crossfadeTriggeredKey === key) return false;
    var nextTrk = peekNextTrack(win);
    if (!nextTrk || win.isSameTrack(nextTrk, win.currentTrack)) { clearMixUpcoming(win); return false; }

    var base = Math.max(2, Math.min(12, win.crossfadeSeconds || 6));
    var remaining = dur - win.currentTime;
    var plan = { fade_at: dur - base, duration: base, in_start: 0 };
    if (win.autoMixEnabled) {
        if (win.autoMixRequestedKey !== key && remaining <= 70 && remaining > base + CROSSFADE_LEAD_SEC + 2) {
            win.autoMixRequestedKey = key;
            win.requestAutoMixPlan(key, trackKeyOf(nextTrk), playablePathOf(win, nextTrk), nextTrk.title || nextTrk.name || "", nextTrk.artist || "", base);
        }
        var ap = win.autoMixPlan;
        if (ap && ap.ok && ap.key === key) {
            plan = { fade_at: ap.fade_at, duration: ap.duration, in_start: ap.nextKey === trackKeyOf(nextTrk) ? (ap.in_start || 0) : 0 };
        }
    }
    var leadSec = plan.fade_at - win.currentTime;
    if (leadSec <= MIX_PREVIEW_SEC && remaining > 2.0) publishMixUpcoming(win, nextTrk, leadSec, plan.duration);
    else clearMixUpcoming(win);
    if (win.currentTime < plan.fade_at - CROSSFADE_LEAD_SEC || remaining <= 2.0) return false;

    win.crossfadeTriggeredKey = key;
    win.crossfadeArmedPlan = plan;
    win.crossfadeArmedAt = Date.now();
    win.crossfadeArmed = true;
    // Until mpv reports the incoming file, status still describes the outgoing one
    win.crossfadeHandoverPath = win.lastMpvPath || "";
    win.crossfadeHandoverUntil = win.crossfadeHandoverPath ? Date.now() + 15000 : 0;
    win.shuffleNextPick = null;
    noteShuffleAdvance(win, key, nextTrk);
    // The blend itself starts when the outgoing track reaches fade_at (the daemon waits for it)
    win.mixActive = { from: win.currentTrack, to: nextTrk, fromKey: key, toKey: trackKeyOf(nextTrk),
                      blendAtMs: Date.now() + Math.max(0.3, leadSec) * 1000, durMs: plan.duration * 1000,
                      inStart: plan.in_start || 0 };
    win.mixUpcoming = null;
    triggerRapidTrackSwitch(win, nextTrk);
    // The AutoMix analysis already measured the incoming track: show its length right away
    // instead of 0:00 until mpv opens the file
    var apd = win.autoMixPlan;
    if (!(win.totalDuration > 0) && apd && apd.ok && apd.key === key && apd.nextKey === trackKeyOf(nextTrk)
            && apd.in_duration > 0) {
        win.totalDuration = apd.in_duration;
    }
    if (!(win.totalDuration > 0) && win.mixNextDurationKey === trackKeyOf(nextTrk) && win.mixNextDuration > 0) {
        win.totalDuration = win.mixNextDuration;
    }
    return true;
}

// Listen Along payload for play/pause/seek: which song it is about and where it is, so a late
// event for the previous song is not applied to the next one, and a pause leaves both at one spot
function listenSyncData(win, position) {
    return { videoId: extractTrackVideoId(win.currentTrack) || "", position: Number(position) || 0,
             playing: Boolean(win.isPlaying), at: Date.now() };
}

function playOnlineTrack(win, trk, startRadio, radioProc, prewarmTimer, pollTimer) {
    if (!trk) return;
    if (win.listeningAlongFriend && !win.isSyncingFromFriend && !win.guestCanControlHost) {
        win.suggestTrackToHost(trk);
        return;
    }
    if (!win.isSyncingFromFriend) {
        win.pendingListenAlongSeekPosition = 0.0;
        win.lastTrackSwitchTimestamp = Date.now();
        win.lastLocalActionTimestamp = Date.now();
    }
    var rVid = trk.videoId || trk.id || (trk.path && trk.path.startsWith("ytdl://") ? trk.path.replace("ytdl://", "") : "");
    if (rVid && typeof rVid === "string" && rVid.startsWith("yt_")) {
        rVid = rVid.replace(/^yt_/, "");
    }
    if (!rVid) {
        if (trk.path && !trk.path.startsWith("ytdl://")) {
            win.playTrack(trk);
            return;
        }
        if (trk.title) {
            var searchQuery = trk.title + (trk.artist ? (" " + trk.artist) : "");
            var xhr = new XMLHttpRequest();
            var searchUrl = "http://127.0.0.1:17890/api/filter_search?q=" + encodeURIComponent(searchQuery) + "&filter=songs";
            xhr.open("GET", searchUrl, true);
            xhr.onreadystatechange = function() {
                if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                    try {
                        var res = JSON.parse(xhr.responseText);
                        if (Array.isArray(res) && res.length > 0 && (res[0].videoId || res[0].id)) {
                            win.playOnlineTrack(res[0], startRadio);
                        }
                    } catch(e) {
                        console.warn("Nutsty: fallback search parse error", e);
                    }
                }
            };
            xhr.send();
            return;
        }
        console.warn("Nutsty: playOnlineTrack called without valid videoId or local path", JSON.stringify(trk));
        return;
    }
    if (!trk.videoId && rVid) {
        trk.videoId = rVid;
    }
    if (!trk.path && rVid) {
        trk.path = "ytdl://" + rVid;
    }
    if (!trk.image && trk.cover) {
        trk.image = trk.cover;
    }
    try { win.isPendingTrackSwitch = false; } catch(e) {}
    if (startRadio === undefined) startRadio = false;

    if (win.rapidNavDebounceTimer) {
        win.rapidNavDebounceTimer.stop();
    }
    win.playEpoch = Math.max(Date.now(), (win.playEpoch || 0) + 1);
    var currentEpoch = win.playEpoch;

    var localMatch = win.findLocalDownloadedTrack(trk);
    var hasLocalFile = Boolean(localMatch && localMatch.path);

    win.trackChangeTimestamp = Date.now();
    win.idleAudioTrackKey = "";
    win.postLoadGraceTimestamp = Date.now();
    // AutoMix switch: the incoming song is not audible until the blend point. Stay "loading" so the
    // blend clock drives the time, and keep the length already measured for it
    var mixSwitch = isMixSwitchTo(win, trk);
    var keptDur = mixSwitch ? win.totalDuration : 0;
    var initDur = extractTrackDuration(trk);
    armStaleStatusGuard(win, win.currentTrack, trk);
    // Time and length first: currentTrack listeners (lyrics lookup) read them synchronously
    win.currentTime = 0.0;
    win.lastSyncTime = 0.0;
    win.lastSyncTimestamp = Date.now();
    win.totalDuration = initDur > 0 ? initDur : (keptDur > 0 ? keptDur : 0.0);
    win.isLoadingAudio = mixSwitch || !hasLocalFile;
    win.currentTrack = trk;
    win.isPlaying = true;

    if (win.syncHistoryToGoogle) {
        win.trackPlayback(trk);
    }

    if (startRadio || !win.currentTracks || win.currentTracks.length === 0) {
        win.currentTracks = [trk];
    } else {
        var foundIdx = -1;
        for (var qi = 0; qi < win.currentTracks.length; qi++) {
            if (win.isSameTrack(win.currentTracks[qi], trk)) {
                foundIdx = qi;
                break;
            }
        }
        if (foundIdx === -1) {
            win.currentTracks = [trk];
        }
    }

    var streamPath = hasLocalFile ? localMatch.path : ("ytdl://" + rVid);
    var tTitle = trk.title || trk.name || (localMatch ? (localMatch.title || localMatch.name || "") : "");
    var tArtist = trk.artist || (localMatch ? (localMatch.artist || "") : "");
    var tImage = trk.image || trk.cover || (localMatch ? (localMatch.image || "") : "");
    dispatchPlay(win, streamPath, tTitle, tArtist, tImage, currentEpoch, extractTrackDuration(trk));
    win.syncNowPlaying(true);
    var tcPayload = trackChangePayload(win, trk);
    if (!win.isSyncingFromFriend) {
        if (win.activeCoListeners && win.activeCoListeners.length > 0) {
            for (var cli = 0; cli < win.activeCoListeners.length; cli++) {
                win.sendSocialEventFast("track_change", win.activeCoListeners[cli], tcPayload);
            }
        }
        if (win.listeningAlongFriend && win.guestCanControlHost) {
            var hostTarget = win.listeningAlongFriend.tag || win.listeningAlongFriend.user_id || win.listeningAlongFriend.user_email || "";
            if (hostTarget) {
                win.pendingGuestTrack = {key: trackKeyOf(trk), at: Date.now()};
                win.legacyRoomSelectionKey = trackKeyOf(trk);
                win.legacyRoomEndSince = 0;
                win.sendSocialEventFast("track_change", hostTarget, tcPayload);
            }
        }
    }

    if (win.currentTracks && win.currentTracks.length > 1 && prewarmTimer) {
        var curIdx = -1;
        for (var ci = 0; ci < win.currentTracks.length; ci++) {
            if (win.isSameTrack(win.currentTracks[ci], trk)) {
                curIdx = ci;
                break;
            }
        }
        var nextIdx = (curIdx !== -1 && curIdx + 1 < win.currentTracks.length) ? (curIdx + 1) : 0;
        var nextTrk = win.currentTracks[nextIdx];
        var nextVid = (nextTrk && (nextTrk.videoId || (nextTrk.path && nextTrk.path.startsWith("ytdl://"))))
            ? (nextTrk.videoId || nextTrk.path.replace("ytdl://", ""))
            : "";
        if (nextVid) {
            prewarmTimer.targetVid = nextVid;
            prewarmTimer.restart();
        }
    }

    if (radioProc) {
        radioProc.running = false;
        radioProc.targetVid = "";
        if ((!isListenAlongGuest(win) || legacyGuestRadio(win)) && (startRadio || (!win.playingPlaylistId && (!win.currentTracks || win.currentTracks.length <= 1))) && rVid) {
            radioProc.targetVid = rVid;
            radioProc.command = ["python3", "-u", win.appDir + "/backend/ytmusic_helper.py", "radio", rVid];
            radioProc.running = true;
        }
    }
    if (pollTimer) pollTimer.restart();
}

// a stream URL that is not YouTube (SoundCloud from the notch search): mpv plays it as is,
// through its yt-dlp hook, so it takes the file path below instead of playOnlineTrack
function isDirectStream(trk) {
    if (!trk || !trk.path || extractTrackVideoId(trk)) return false;
    return trk.path.startsWith("http://") || trk.path.startsWith("https://");
}

function playTrack(win, trk, pollTimer) {
    if (!trk) return;
    if (isTrackOnline(trk) && !isDirectStream(trk)) {
        return playOnlineTrack(win, trk, false, null, null, pollTimer);
    }
    if (win.listeningAlongFriend && !win.isSyncingFromFriend && !win.guestCanControlHost) {
        win.suggestTrackToHost(trk);
        return;
    }
    if (!win.isSyncingFromFriend) {
        win.pendingListenAlongSeekPosition = 0.0;
        win.lastTrackSwitchTimestamp = Date.now();
        win.lastLocalActionTimestamp = Date.now();
    }
    var isPendingTrack = false;
    try { isPendingTrack = Boolean(win.isPendingTrackSwitch); win.isPendingTrackSwitch = false; } catch(e) {}
    if (!isPendingTrack && win.currentTrack && win.isSameTrack(win.currentTrack, trk) && win.isPlaying) {
        return;
    }
    if (win.rapidNavDebounceTimer) {
        win.rapidNavDebounceTimer.stop();
    }
    win.playEpoch = Math.max(Date.now(), (win.playEpoch || 0) + 1);
    var currentEpoch = win.playEpoch;

    win.trackChangeTimestamp = Date.now();
    win.idleAudioTrackKey = "";
    win.postLoadGraceTimestamp = Date.now();
    var mixSwitch = isMixSwitchTo(win, trk);
    var keptDur = mixSwitch ? win.totalDuration : 0;
    var localDur = extractTrackDuration(trk);
    armStaleStatusGuard(win, win.currentTrack, trk);
    win.currentTime = 0.0;
    win.lastSyncTime = 0.0;
    win.lastSyncTimestamp = Date.now();
    win.totalDuration = localDur > 0 ? localDur : (keptDur > 0 ? keptDur : 0.0);
    win.isLoadingAudio = mixSwitch;
    win.currentTrack = trk;
    win.isPlaying = true;

    if (win.syncHistoryToGoogle) {
        win.trackPlayback(trk);
    }

    var tTitle = trk.title || trk.name || "";
    var tArtist = trk.artist || "";
    var tImage = trk.image || "";
    dispatchPlay(win, trk.path, tTitle, tArtist, tImage, currentEpoch, extractTrackDuration(trk));
    win.syncNowPlaying(true);
    var tcPayload2 = trackChangePayload(win, trk);
    if (!win.isSyncingFromFriend) {
        if (win.activeCoListeners && win.activeCoListeners.length > 0) {
            for (var cli2 = 0; cli2 < win.activeCoListeners.length; cli2++) {
                win.sendSocialEventFast("track_change", win.activeCoListeners[cli2], tcPayload2);
            }
        }
        if (win.listeningAlongFriend && win.guestCanControlHost) {
            var hostTarget2 = win.listeningAlongFriend.tag || win.listeningAlongFriend.user_id || win.listeningAlongFriend.user_email || "";
            if (hostTarget2) {
                win.pendingGuestTrack = {key: trackKeyOf(trk), at: Date.now()};
                win.legacyRoomSelectionKey = trackKeyOf(trk);
                win.legacyRoomEndSince = 0;
                win.sendSocialEventFast("track_change", hostTarget2, tcPayload2);
            }
        }
    }
    if (pollTimer) pollTimer.restart();
}

function togglePlay(win, pollTimer) {
    if (!win.currentTrack) return;
    if (win.listeningAlongFriend && !win.isSyncingFromFriend && !win.guestCanControlHost) {
        win.showToast(I18n.tr("Host đã khóa quyền điều khiển chung", "Host disabled shared control"));
        return;
    }
    var targetPath = win.currentTrack.path || "";
    var isOnline = (targetPath && targetPath.startsWith("ytdl://")) || win.currentTrack.videoId;

    if (win.isLoadingAudio) {
        win.isLoadingAudio = false;
        win.isPlaying = false;
        win.lastSyncTimestamp = 0;
        Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "pause"]);
        if (pollTimer) pollTimer.restart();
        win.syncNowPlaying(true);
        return;
    }

    win.lastLocalActionTimestamp = Date.now();

    if (!win.isPlaying) {
        win.postLoadGraceTimestamp = Date.now();
        if (isOnline && (win.currentTime === 0.0 || win.totalDuration === 0.0)) {
            win.isLoadingAudio = true;
            win.trackChangeTimestamp = Date.now();
        }
        win.isPlaying = true;
        win.lastSyncTime = win.currentTime;
        win.lastSyncTimestamp = Date.now();
        Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "resume"]);
        if (targetPath && (win.currentTime === 0.0 || win.totalDuration === 0.0)) {
            Quickshell.execDetached(["python3", win.appDir + "/backend/player_daemon.py", "resume", targetPath]);
        }
    } else {
        win.isPlaying = false;
        win.isLoadingAudio = false;
        win.lastSyncTimestamp = 0;
        Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "pause"]);
    }
    win.syncNowPlaying(true);

    if (!win.isSyncingFromFriend) {
        var evType = win.isPlaying ? "play" : "pause";
        var evData = listenSyncData(win, win.currentTime);
        if (win.listeningAlongFriend && win.guestCanControlHost) {
            var hostPlayTarget = win.listeningAlongFriend.tag || win.listeningAlongFriend.user_id || win.listeningAlongFriend.user_email || "";
            if (hostPlayTarget) {
                win.sendSocialEventFast(evType, hostPlayTarget, evData);
            }
        }
        if (win.activeCoListeners && win.activeCoListeners.length > 0) {
            for (var li = 0; li < win.activeCoListeners.length; li++) {
                win.sendSocialEventFast(evType, win.activeCoListeners[li], evData);
            }
        }
    }

    if (pollTimer) pollTimer.restart();
}

function triggerRapidTrackSwitch(win, targetTrack) {
    if (!targetTrack) return;
    if (win.crossfadeArmed) {
        // Crossfade: the outgoing track keeps playing until the blend point
    } else if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && __NutstyBridge.pauseImmediate) {
        __NutstyBridge.pauseImmediate();
    } else {
        Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "pause"]);
    }
    if (isListenAlongGuest(win) && win.guestCanControlHost && !win.isSyncingFromFriend) {
        win.pendingGuestTrack = {key: trackKeyOf(targetTrack), at: Date.now()};
    }
    armStaleStatusGuard(win, win.currentTrack, targetTrack);
    win.currentTime = 0.0;
    win.lastSyncTime = 0.0;
    win.lastSyncTimestamp = Date.now();
    var initDur = extractTrackDuration(targetTrack);
    win.totalDuration = initDur > 0 ? initDur : 0.0;
    win.isLoadingAudio = true;
    win.currentTrack = targetTrack;
    win.isPlaying = true;
    win.trackChangeTimestamp = Date.now();
    win.lastTrackSwitchTimestamp = Date.now();
    win.lastLocalActionTimestamp = Date.now();
    try { win.reconciledTrackId = ""; } catch(e) {}
    try { win.isPendingTrackSwitch = true; } catch(e) {}

    if (win.rapidNavDebounceTimer) {
        win.rapidNavDebounceTimer.pendingTrack = targetTrack;
        win.rapidNavDebounceTimer.restart();
    } else {
        if (isTrackOnline(targetTrack)) {
            win.playOnlineTrack(targetTrack, false);
        } else {
            win.playTrack(targetTrack);
        }
    }
}

function playNext(win, autoAdvance) {
    if (win.listeningAlongFriend && !win.isSyncingFromFriend && !win.guestCanControlHost) {
        win.showToast(I18n.tr("Host đã khóa quyền chuyển bài hát", "Host disabled track skipping"));
        return;
    }
    if (win.isSleepTimerActive && win.sleepTimerMode === "end_of_track") {
        win.isSleepTimerActive = false;
        win.sleepTimerFadeTriggered = false;
        win.sleepTimerMode = "";
        win.sleepTimerRemainingSeconds = 0;
        win.isPlaying = false;
        Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "pause"]);
        return;
    }
    // The host's track_change (or its presence) brings the guest's next song
    if (autoAdvance && isListenAlongGuest(win) && !win.isSyncingFromFriend) return;
    if (!win.currentTrack || !win.currentTracks || win.currentTracks.length === 0) return;
    var userSkip = !autoAdvance;
    var curIdx = win.currentTracks.findIndex(t => win.isSameTrack(t, win.currentTrack));
    var curKey = trackKeyOf(win.currentTrack);
    var nextIdx = -1;
    var headIdx = upNextHeadIndex(win);
    if (headIdx >= 0) {
        // songs put in line by hand come first, shuffle or not
        if (win.isShuffle) { markShufflePlayed(win, curKey); win.shuffleNextPick = null; }
        nextIdx = headIdx;
    } else if (win.isShuffle && win.currentTracks.length > 1 && curIdx !== -1) {
        markShufflePlayed(win, curKey);
        var pick = win.shuffleNextPick;
        if (pick && pick.fromKey === curKey && pick.index < win.currentTracks.length && pick.index !== curIdx) {
            nextIdx = pick.index;
        } else {
            nextIdx = chooseNextIndex(win, curIdx, userSkip);
        }
        win.shuffleNextPick = null;
        if (nextIdx >= 0) noteShuffleAdvance(win, curKey, win.currentTracks[nextIdx]);
    } else {
        nextIdx = chooseNextIndex(win, curIdx, userSkip);
    }
    if (nextIdx < 0) {
        // End of the queue with repeat off: stop on the last song instead of starting over
        win.queueEndedKey = curKey;
        win.isPlaying = false;
        Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "pause"]);
        return;
    }
    var nextTrk = win.currentTracks[nextIdx];
    if (nextTrk) {
        win.autoAdvanceTrackKey = autoAdvance ? trackKeyOf(nextTrk) : "";
        win.autoReplayTrackKey = autoAdvance && win.isSameTrack(win.currentTrack, nextTrk) ? trackKeyOf(nextTrk) : "";
        triggerRapidTrackSwitch(win, nextTrk);
    }
}

function playPrev(win) {
    if (win.listeningAlongFriend && !win.isSyncingFromFriend && !win.guestCanControlHost) {
        win.showToast(I18n.tr("Host đã khóa quyền chuyển bài hát", "Host disabled track skipping"));
        return;
    }
    if (!win.currentTrack || !win.currentTracks || win.currentTracks.length === 0) return;
    if (win.currentTime > 3.0) {
        win.seekAudio(0.0);
        return;
    }
    var curIdx = win.currentTracks.findIndex(t => win.isSameTrack(t, win.currentTrack));
    // Shuffle: go back to the song that actually played before, not the queue neighbour
    if (win.isShuffle) {
        var hist = (win.shuffleHistory || []).slice();
        while (hist.length > 0) {
            var key = hist.pop();
            var hIdx = win.currentTracks.findIndex(t => trackKeyOf(t) === key);
            if (hIdx !== -1 && hIdx !== curIdx) {
                win.shuffleHistory = hist;
                win.shuffleNextPick = null;
                triggerRapidTrackSwitch(win, win.currentTracks[hIdx]);
                return;
            }
        }
        win.shuffleHistory = [];
    }
    var prevIdx = (curIdx === -1 || curIdx === 0) ? (win.currentTracks.length - 1) : (curIdx - 1);
    var prevTrk = win.currentTracks[prevIdx];
    if (prevTrk) {
        triggerRapidTrackSwitch(win, prevTrk);
    }
}

function seekLocalOnly(win, sec) {
    win.lastSeekTimestamp = Date.now();
    win.currentTime = sec;
    win.lastSyncTime = sec;
    win.lastSyncTimestamp = Date.now();
    if (win.seekDebounceTimer) {
        win.seekDebounceTimer.targetSec = sec;
        win.seekDebounceTimer.restart();
    } else {
        Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "seek", String(sec)]);
    }
}

function seekAudio(win, sec, flushRoomSeek) {
    if (win.listeningAlongFriend && !win.isSyncingFromFriend && !win.guestCanControlHost) {
        win.showToast(I18n.tr("Host đã khóa quyền tua bài hát", "Host disabled seeking"));
        return;
    }
    win.lastLocalActionTimestamp = Date.now();
    if (!win.isSyncingFromFriend) {
        win.lastManualSeekTimestamp = win.lastLocalActionTimestamp;
        win.lastManualSeekPosition = sec;
    }
    win.lastSeekTimestamp = win.lastLocalActionTimestamp;
    win.currentTime = sec;
    win.lastSyncTime = sec;
    win.lastSyncTimestamp = Date.now();
    // Preview immediately, but commit only the final target to mpv and the relay.
    if (!flushRoomSeek && win.isCoListeningActive && !win.isSyncingFromFriend && win.roomSeekTimer) {
        win.roomSeekTimer.targetSec = sec;
        win.roomSeekTimer.restart();
        return;
    }
    if (win.seekDebounceTimer) {
        win.seekDebounceTimer.targetSec = sec;
        win.seekDebounceTimer.restart();
    } else {
        Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "seek", String(sec)]);
    }
    win.syncNowPlaying(true);
    if (!win.isSyncingFromFriend) {
        if (win.listeningAlongFriend && win.guestCanControlHost) {
            var hostSeekTarget = win.listeningAlongFriend.tag || win.listeningAlongFriend.user_id || win.listeningAlongFriend.user_email || "";
            if (hostSeekTarget) {
                win.sendSocialEventFast("seek", hostSeekTarget, listenSyncData(win, sec));
            }
        }
        if (win.activeCoListeners && win.activeCoListeners.length > 0) {
            for (var si = 0; si < win.activeCoListeners.length; si++) {
                win.sendSocialEventFast("seek", win.activeCoListeners[si], listenSyncData(win, sec));
            }
        }
    }
}

function setVolume(win, vol) {
    win.volume = vol;
    Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "volume", String(vol)]);
}

function startSleepTimer(win, seconds, mode) {
    win.sleepTimerMode = mode;
    if (mode === "end_of_track") {
        win.sleepTimerRemainingSeconds = Math.max(0, Math.round(win.totalDuration - win.currentTime));
    } else {
        win.sleepTimerRemainingSeconds = seconds;
    }
    win.sleepTimerFadeTriggered = false;
    win.isSleepTimerActive = true;
}

function cancelSleepTimer(win) {
    win.isSleepTimerActive = false;
    win.sleepTimerFadeTriggered = false;
    win.sleepTimerRemainingSeconds = 0;
    win.sleepTimerMode = "";
    Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "cancel_fade"]);
}

function rateSong(win, vid, rating) {
    if (!vid) return;
    Quickshell.execDetached([
        "python3",
        win.appDir + "/backend/ytmusic_helper.py",
        "rate_song", vid, rating
    ]);
}

function handleDislikedTrack(win, trk) {
    if (!trk) return;
    var vidOf = function (t) {
        if (!t) return "";
        var v = t.videoId || (t.path && t.path.startsWith("ytdl://") ? t.path.replace("ytdl://", "") : "");
        return v ? String(v).replace("ytdl://", "").replace("yt_", "").trim() : "";
    };
    var vid = vidOf(trk);
    if (vid) {
        win.rateSong(vid, "DISLIKE");
    }
    var isCurrent = win.isSameTrack(trk, win.currentTrack) || (!!vid && vid === vidOf(win.currentTrack));
    var remaining = (win.currentTracks || []).filter(function (t) {
        return vid ? vidOf(t) !== vid : !win.isSameTrack(t, trk);
    });

    // Skip to the track after the disliked one while it is still in the queue, so playNext
    // can find its position (removing it first made playNext fall back to the queue start)
    if (isCurrent && remaining.length > 0) {
        win.playNext();
    }

    forgetUpNext(win, function (t) { return vid ? vidOf(t) === vid : win.isSameTrack(t, trk); });
    win.currentTracks = remaining;
    win.browsingTracks = (win.browsingTracks || []).filter(function (t) {
        return vid ? vidOf(t) !== vid : !win.isSameTrack(t, trk);
    });

    if (isCurrent && remaining.length === 0) {
        win.isPlaying = false;
        win.currentTrack = null;
        Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "pause"]);
    }
}

function insertTrackPlayNext(win, trk) {
    if (!trk) return;
    if (win.isSameTrack(trk, win.currentTrack)) {
        return;
    }
    if (!win.currentTracks || win.currentTracks.length === 0) {
        if (win.currentTrack) {
            win.currentTracks = [win.currentTrack, trk];
        } else {
            win.currentTracks = [trk];
            if ((trk.path && trk.path.startsWith("ytdl://")) || trk.videoId) win.playOnlineTrack(trk, false);
            else win.playTrack(trk);
        }
        return;
    }

    var curIdx = win.currentTracks.findIndex(t => win.isSameTrack(t, win.currentTrack));
    var insertAt = (curIdx >= 0) ? (curIdx + 1) : 1;
    var updated = win.currentTracks.slice();
    var dupIdx = updated.findIndex(t => win.isSameTrack(t, trk));
    if (dupIdx >= 0) {
        updated.splice(dupIdx, 1);
        if (dupIdx < insertAt) insertAt--;
    }
    updated.splice(insertAt, 0, trk);
    win.currentTracks = updated;
}

function appendTrackToQueue(win, trk) {
    if (!trk) return;
    if (!win.currentTracks || win.currentTracks.length === 0) {
        if (win.currentTrack) {
            win.currentTracks = [win.currentTrack, trk];
        } else {
            win.currentTracks = [trk];
            if ((trk.path && trk.path.startsWith("ytdl://")) || trk.videoId) win.playOnlineTrack(trk, false);
            else win.playTrack(trk);
        }
        return;
    }
    var updated = win.currentTracks.slice();
    var dupIdx = updated.findIndex(t => win.isSameTrack(t, trk));
    if (dupIdx >= 0) {
        updated.splice(dupIdx, 1);
    }
    updated.push(trk);
    win.currentTracks = updated;
}

function removeTrackFromQueue(win, trk) {
    if (!trk || !win.currentTracks) return;
    var idx = win.currentTracks.findIndex(t => win.isSameTrack(t, trk));
    forgetUpNext(win, t => win.isSameTrack(t, trk));
    if (idx >= 0) {
        var updated = win.currentTracks.slice();
        updated.splice(idx, 1);
        win.currentTracks = updated;
    }
}

// Drag-to-reorder in the queue: move the song at `from` to `to`. The shuffle pre-pick is an index
// into the old order, so it is dropped and picked again.
function moveQueueTrack(win, from, to) {
    var list = win.currentTracks;
    if (!list || from === to || from < 0 || to < 0 || from >= list.length || to >= list.length) return;
    var updated = list.slice();
    var item = updated.splice(from, 1)[0];
    updated.splice(to, 0, item);
    win.shuffleNextPick = null;
    // a song moved out of the up-next block is an ordinary queue song again
    if (item && upNextIndexOf(win, item) >= 0) win.upNext = win.upNext.filter(e => e.key !== trackKeyOf(item));
    win.currentTracks = updated;
}

// ---- Up next ("Sắp phát") -------------------------------------------------------------------
// Songs the user put in line by hand (dropped on the notch, or "Thêm vào hàng đợi"). They play right
// after the current song in the order they were added, before the rest of the queue and before a
// shuffle pick, and sit in `currentTracks` as one block after the current song.
// `win.upNext` holds {key, track, origIndex}: origIndex is where the song was in the queue before it
// was pulled up (-1 when it was not in the queue), so an undo can put it back.

function upNextIndexOf(win, trk) {
    var k = trackKeyOf(trk);
    var list = win.upNext || [];
    for (var i = 0; i < list.length; i++) if (list[i].key === k) return i;
    return -1;
}

// `list` without the up-next songs, then the up-next block right after the current song
function layoutUpNext(win, base) {
    var keys = {};
    (win.upNext || []).forEach(e => keys[e.key] = true);
    var rest = base.filter(t => !keys[trackKeyOf(t)] || win.isSameTrack(t, win.currentTrack));
    var curIdx = rest.findIndex(t => win.isSameTrack(t, win.currentTrack));
    var block = (win.upNext || []).map(e => e.track);
    rest.splice(curIdx + 1, 0, ...block);
    return rest;
}

// What a drop of `tracks` would do, without doing it: {fresh, dupes, isCurrent}
function previewUpNext(win, tracks) {
    var fresh = [], dupes = 0, isCurrent = false, seen = {};
    (tracks || []).forEach(t => {
        var k = trackKeyOf(t);
        if (!t || !k || seen[k]) return;
        seen[k] = true;
        if (win.currentTrack && win.isSameTrack(t, win.currentTrack)) { isCurrent = true; return; }
        if (upNextIndexOf(win, t) >= 0) { dupes++; return; }
        fresh.push(t);
    });
    return { fresh: fresh, dupes: dupes, isCurrent: isCurrent };
}

// Adds `tracks` to the end of up next. Nothing playing: the first one plays now and the rest line
// up behind it. `atFront` puts them ahead of the songs already waiting ("Phát tiếp theo"), moving a
// song that was already waiting. Returns {added: [keys], playedNow: bool, dupes, isCurrent}.
function enqueueUpNext(win, tracks, atFront) {
    if (atFront) {
        var moving = {};
        (tracks || []).forEach(t => moving[trackKeyOf(t)] = true);
        win.upNext = (win.upNext || []).filter(e => !moving[e.key]);
    }
    var pv = previewUpNext(win, tracks);
    var res = { added: [], playedNow: false, dupes: pv.dupes, isCurrent: pv.isCurrent };
    if (pv.fresh.length === 0) return res;
    var fresh = pv.fresh;
    if (!win.currentTrack) {
        // the queue is just these: the first plays, the rest are up next behind it (set directly,
        // since a song that has to be looked up first only becomes current later)
        var first = fresh.shift();
        win.upNext = fresh.map(t => ({ key: trackKeyOf(t), track: t, origIndex: -1 }));
        win.currentTracks = [first].concat(fresh);
        res.playedNow = true;
        res.added = fresh.map(t => trackKeyOf(t));
        if (isTrackOnline(first)) win.playOnlineTrack(first, false);
        else win.playTrack(first);
        return res;
    }
    var base = (win.currentTracks || []).slice();
    if (base.length === 0 && win.currentTrack) base = [win.currentTrack];
    var entries = [];
    fresh.forEach(t => {
        var k = trackKeyOf(t);
        var at = base.findIndex(q => trackKeyOf(q) === k);
        entries.push({ key: k, track: at >= 0 ? base[at] : t, origIndex: res.playedNow ? -1 : at });
        res.added.push(k);
    });
    win.upNext = atFront ? entries.concat(win.upNext || []) : (win.upNext || []).concat(entries);
    win.shuffleNextPick = null;
    win.currentTracks = layoutUpNext(win, base);
    return res;
}

// Takes songs back out of up next. `restore` puts a song that was already in the queue back where
// it was (an undo); otherwise it leaves the queue too (the user removed it).
function removeUpNext(win, keys, restore) {
    var drop = {};
    (keys || []).forEach(k => drop[k] = true);
    var gone = (win.upNext || []).filter(e => drop[e.key]);
    if (gone.length === 0) return;
    win.upNext = win.upNext.filter(e => !drop[e.key]);
    var base = (win.currentTracks || []).filter(t => !drop[trackKeyOf(t)] || win.isSameTrack(t, win.currentTrack));
    if (restore) {
        gone.filter(e => e.origIndex >= 0).sort((a, b) => a.origIndex - b.origIndex)
            .forEach(e => base.splice(Math.min(e.origIndex, base.length), 0, e.track));
    }
    win.shuffleNextPick = null;
    win.currentTracks = layoutUpNext(win, base);
}

// Reorders up next (the island's list)
function moveUpNext(win, from, to) {
    var list = (win.upNext || []).slice();
    if (from === to || from < 0 || to < 0 || from >= list.length || to >= list.length) return;
    list.splice(to, 0, list.splice(from, 1)[0]);
    win.upNext = list;
    win.shuffleNextPick = null;
    win.currentTracks = layoutUpNext(win, win.currentTracks || []);
}

// "Trộn": a new random order for the songs waiting (Fisher-Yates; never the same order back when
// there is more than one). Returns the keys in their old order, for undo, or null when nothing moved.
function shuffleUpNext(win, rand) {
    var list = (win.upNext || []).slice();
    if (list.length < 2) return null;
    var before = list.map(e => e.key);
    var r = rand || Math.random;
    for (var tries = 0; tries < 8; tries++) {
        for (var i = list.length - 1; i > 0; i--) {
            var j = Math.floor(r() * (i + 1));
            var tmp = list[i]; list[i] = list[j]; list[j] = tmp;
        }
        if (list.some((e, k) => e.key !== before[k])) break;
    }
    if (list.every((e, k) => e.key === before[k])) list.push(list.shift());
    win.upNext = list;
    win.shuffleNextPick = null;
    win.currentTracks = layoutUpNext(win, win.currentTracks || []);
    return before;
}

// Put up next back in an order given by keys (undo of a shuffle); songs no longer waiting are skipped,
// songs added since keep their place at the end
function orderUpNext(win, keys) {
    var list = (win.upNext || []).slice();
    var at = {};
    (keys || []).forEach((k, i) => at[k] = i);
    var known = list.filter(e => at[e.key] !== undefined).sort((a, b) => at[a.key] - at[b.key]);
    var extra = list.filter(e => at[e.key] === undefined);
    win.upNext = known.concat(extra);
    win.shuffleNextPick = null;
    win.currentTracks = layoutUpNext(win, win.currentTracks || []);
}

// Songs taken out of the queue on purpose (removed, disliked, deleted) leave up next too
function forgetUpNext(win, pred) {
    var list = win.upNext || [];
    if (list.length === 0) return;
    var kept = list.filter(e => !pred(e.track));
    if (kept.length !== list.length) win.upNext = kept;
}

// The current song changed or the queue was replaced. The song now playing leaves up next. Up next
// outlives a new playlist or album (as Spotify's queue does): if the block went missing or is not
// right after the current song any more, it is put back there. Returns true when it changed the queue.
function pruneUpNext(win) {
    var list = win.upNext || [];
    if (list.length === 0) return false;
    var curKey = trackKeyOf(win.currentTrack);
    if (curKey && list.some(e => e.key === curKey)) {
        list = list.filter(e => e.key !== curKey);
        win.upNext = list;
        if (list.length === 0) return false;
    }
    var q = win.currentTracks || [];
    var curIdx = q.findIndex(t => win.isSameTrack(t, win.currentTrack));
    // a queue that does not hold the current song is one about to start playing: leave it for now
    if (curIdx < 0 && win.currentTrack) return false;
    var inPlace = list.every((e, i) => q[curIdx + 1 + i] && trackKeyOf(q[curIdx + 1 + i]) === e.key);
    if (inPlace) return false;
    // the queue was replaced (a song or playlist started by hand), not just walked through
    var inQueue = {};
    q.forEach(t => inQueue[trackKeyOf(t)] = true);
    var kept = list.some(e => !inQueue[e.key]);
    // the block's songs as they are in the new queue (it may carry fresher data), else as dropped
    var byKey = {};
    q.forEach(t => byKey[trackKeyOf(t)] = t);
    win.upNext = list.map(e => byKey[e.key] ? { key: e.key, track: byKey[e.key], origIndex: -1 } : e);
    win.shuffleNextPick = null;
    win.currentTracks = layoutUpNext(win, q);
    return kept ? "kept" : true;
}

// Re-sync the playing queue to a new collection order (e.g. user changed library sort or reordered a playlist)
// while preserving any songs the user explicitly dropped into Up Next.
function syncQueueOrder(win, orderedTracks) {
    if (!orderedTracks || orderedTracks.length === 0) return false;
    win.currentTracks = orderedTracks.slice();
    win.shuffleNextPick = null;
    pruneUpNext(win);
    return true;
}

// The first up-next song still in the queue, as an index into `currentTracks`
function upNextHeadIndex(win) {
    var list = win.upNext || [];
    for (var i = 0; i < list.length; i++) {
        var idx = win.currentTracks.findIndex(t => trackKeyOf(t) === list[i].key);
        if (idx >= 0 && !win.isSameTrack(win.currentTracks[idx], win.currentTrack)) return idx;
    }
    return -1;
}

function deleteLocalTrack(win, trk) {
    if (!trk) return;
    var p = trk.path || "";
    var fn = trk.filename || "";
    var title = trk.title || trk.name || "";
    var vid = trk.videoId || (trk.path && trk.path.startsWith("ytdl://") ? trk.path.replace("ytdl://", "") : "");

    // 1. Immediately mark deleted in downloadManager cache
    if (typeof downloadManager !== "undefined" && downloadManager) {
        if (p) downloadManager.markPathDeleted(p);
        if (title) downloadManager.markTitleDeleted(title);
        if (vid) downloadManager.markIdDeleted(vid);
        downloadManager.revision++;
    }

    var wasPlaying = win.isPlaying;
    var isCurrent = win.isSameTrack(win.currentTrack, trk);

    forgetUpNext(win, t => win.isSameTrack(t, trk));
    win.currentTracks = win.currentTracks.filter(t => !win.isSameTrack(t, trk));
    win.allTracks = win.allTracks.filter(t => !win.isSameTrack(t, trk));
    win.browsingTracks = win.browsingTracks.filter(t => !win.isSameTrack(t, trk));

    if (isCurrent) {
        if (wasPlaying && win.currentTracks && win.currentTracks.length > 0) {
            win.playNext();
        } else {
            win.isPlaying = false;
            win.currentTrack = null;
            win.currentTime = 0.0;
            Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "stop"]);
        }
    }

    if (!p.startsWith("ytdl://") && (p || fn || title)) {
        Quickshell.execDetached([
            win.appDir + "/bin/nutsty-library", "delete",
            p, fn, title
        ]);
        if (p && p.startsWith("/")) {
            Quickshell.execDetached(["rm", "-f", p, p.replace(/\.[^.]+$/, ".lrc")]);
        }
    }
}

function batchDeleteTracks(win, paths) {
    if (!paths || paths.length === 0) return;
    var pathSet = {};
    for (var i = 0; i < paths.length; i++) {
        if (paths[i]) pathSet[paths[i]] = true;
    }

    var beforeAll = win.allTracks ? win.allTracks.length : 0;
    var currentDeleted = win.currentTrack && pathSet[win.currentTrack.path];

    forgetUpNext(win, t => !!pathSet[t.path]);
    win.currentTracks = win.currentTracks.filter(t => !pathSet[t.path]);
    win.allTracks = win.allTracks.filter(t => !pathSet[t.path]);
    win.browsingTracks = win.browsingTracks.filter(t => !pathSet[t.path]);
    var removedCount = Math.max(0, beforeAll - win.allTracks.length);

    if (currentDeleted) {
        if (win.isPlaying && win.currentTracks.length > 0) {
            win.playNext();
        } else {
            win.isPlaying = false;
            win.currentTrack = null;
            win.currentTime = 0.0;
            Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "stop"]);
        }
    }

    Quickshell.execDetached([
        win.appDir + "/bin/nutsty-library", "batch_delete",
        JSON.stringify(paths)
    ]);

    if (removedCount > 0 && typeof win.showToast === "function") {
        win.showToast(
            I18n.tr("Đã xóa " + removedCount + " bài khỏi máy", "Deleted " + removedCount + (removedCount === 1 ? " downloaded song" : " downloaded songs"))
        );
    }
}

function shufflePlayBrowsing(win) {
    var sourceTracks = [];
    var sourceId = "";
    var sourceTitle = "";
    if (win.currentView === "library") {
        if (win.lastLibrarySubTab === "tracks") {
            sourceTracks = win.allTracks || [];
            sourceId = "downloads";
            sourceTitle = I18n.tr("Đã tải", "Downloaded");
        } else {
            sourceTracks = (win.likedTracksList && win.likedTracksList.length > 0) ? win.likedTracksList : (win.allTracks || []);
            sourceId = (win.likedTracksList && win.likedTracksList.length > 0) ? "liked" : "downloads";
            sourceTitle = sourceId === "liked" ? I18n.tr("Bài hát yêu thích", "Favorite Songs") : I18n.tr("Đã tải", "Downloaded");
        }
    } else if (win.browsingTracks && win.browsingTracks.length > 0) {
        sourceTracks = win.browsingTracks;
    } else {
        sourceTracks = win.allTracks || [];
    }
    if (!sourceTracks || sourceTracks.length === 0) return;
    var shuffled = sourceTracks.slice();
    for (var i = shuffled.length - 1; i > 0; i--) {
        var j = Math.floor(Math.random() * (i + 1));
        var temp = shuffled[i];
        shuffled[i] = shuffled[j];
        shuffled[j] = temp;
    }
    win.currentTracks = shuffled;
    win.shuffleNextPick = null;
    win.isShuffle = true;
    if (win.currentView === "playlist") {
        win.playingPlaylistId = win.activePlaylistId;
        win.playingSourceTitle = win.mainSectionTitle;
    } else if (sourceId) {
        win.playingPlaylistId = sourceId;
        win.playingSourceTitle = sourceTitle;
    } else {
        win.playingPlaylistId = "";
        win.playingSourceTitle = "";
    }
    var firstTrk = shuffled[0];
    if (firstTrk && ((firstTrk.path && firstTrk.path.startsWith("ytdl://")) || firstTrk.videoId)) {
        win.playOnlineTrack(firstTrk, false);
    } else {
        win.playTrack(firstTrk);
    }
}

function trackPlayback(win, trk, playbackTrackingProc) {
    if (!win.syncHistoryToGoogle || !trk) return;
    // a SoundCloud stream is not on YouTube: a title lookup would log some other song to the history
    if (isDirectStream(trk)) return;
    var vid = trk.videoId || trk.path || "";
    var title = trk.title || trk.name || "";
    var artist = trk.artist || "";
    if (playbackTrackingProc) {
        playbackTrackingProc.running = false;
        playbackTrackingProc.command = [
            "python3", "-u", win.appDir + "/backend/ytmusic_helper.py",
            "track_playback", vid, title, artist
        ];
        playbackTrackingProc.running = true;
    }
}

// The "listen again" card for a song YouTube logged to the history. The backend may have found the
// video by title (a local file); its guess can be another song, so the card is only made when the
// playing song is that very video. Null otherwise.
function listenAgainItem(trk, res) {
    if (!trk || !res || !res.videoId) return null;
    if (extractTrackVideoId(trk) !== res.videoId) return null;
    var title = trk.title || trk.name || res.title || "";
    return {
        title: title, name: title,
        artist: trk.artist || res.artist || "",
        videoId: res.videoId,
        path: "ytdl://" + res.videoId,
        image: trk.image || trk.cover || "",
        type: "track"
    };
}

// The stream stopped mid-song: mpv went idle with no file while the song was playing well before
// its end (an expired lossless link, a dropped connection). The end of a song belongs to auto-advance.
function isMidSongDrop(win, s) {
    if (!win.isPlaying || win.isLoadingAudio || win.mixActive) return false;
    if (s.is_playing || s.is_paused || s.is_loading || s.path || s.filename) return false;
    if (Date.now() - (win.trackChangeTimestamp || 0) < 6000) return false;
    if (Date.now() - (win.lastSeekTimestamp || 0) < 2500) return false;
    var dur = win.totalDuration || 0;
    return win.currentTime > 1.0 && dur > 0 && win.currentTime < dur - 4.0;
}

// Ask the backend to carry on with YouTube from the same second, once per play. The backend only
// acts when the song came from Tidal, so a YouTube drop keeps its old handling.
function recoverMidSongDrop(win, s) {
    // once per play: the same song played again later has a new trackChangeTimestamp
    var key = trackKeyOf(win.currentTrack) + "@" + (win.trackChangeTimestamp || 0);
    if (!isMidSongDrop(win, s) || win.streamRecoverKey === key) return false;
    win.streamRecoverKey = key;
    win.streamRecoverAt = Date.now();
    Quickshell.execDetached(["python3", win.appDir + "/backend/player_daemon.py", "stream_failed", String(win.currentTime)]);
    return true;
}

// A song that never opened (YouTube "Video unavailable", a dead link): mpv gave up and sits idle.
// Move on as Next would, once per play, and stop after a few in a row so a queue of dead songs
// doesn't spin. A Listen Along guest waits for the host instead.
var MAX_UNPLAYABLE_SKIPS = 3;
function skipUnplayable(win) {
    if (isListenAlongGuest(win)) return false;
    var key = trackKeyOf(win.currentTrack) + "@" + (win.trackChangeTimestamp || 0);
    if (win.loadFailKey === key) return false;
    win.loadFailKey = key;
    var streak = win.loadFailStreak || 0;
    if (streak >= MAX_UNPLAYABLE_SKIPS) {
        win.loadFailStreak = 0;
        return false;
    }
    win.loadFailStreak = streak + 1;
    win.showToast(I18n.tr("Không phát được bài này, chuyển sang bài tiếp theo", "This song can't be played, skipping to the next one"));
    playNext(win, false);
    return true;
}

// mpv holds nothing and the backend stopped calling it loading: the load failed. The backend says
// "loading" for up to 8 s after the request and drops it once mpv sits idle 6 s, so 10 s is past both.
function loadFailed(win, s, elapsed) {
    return elapsed > 10000 && !s.is_loading && !s.is_playing && !s.is_paused && !s.path && !s.filename;
}

// A pending position is a sample taken before resolution, not the position at first audio.
function pendingListenPosition(win) {
    var position = win.pendingListenAlongSeekPosition;
    if (win.listeningAlongFriend && win.pendingListenAlongSeekAt > 0)
        position += Math.max(0, Date.now() - win.pendingListenAlongSeekAt) / 1000;
    return position;
}

function takePendingListenPosition(win) {
    var position = pendingListenPosition(win);
    win.pendingListenAlongSeekAt = 0;
    win.pendingListenAlongSeekPosition = 0;
    return position;
}

// During uninterrupted startup, buffered / played approximates the net number
// of seconds gained per second. Never project a long seek or a starving stream.
function openingSeekLead(target, played, buffered) {
    if (!(target > 0 && target < 10 && played >= 0.4 && played <= 1.2 && buffered >= 2 * played)) return 0;
    var deficit = target - (played + buffered);
    return Math.min(0.4, Math.max(0, deficit * played / buffered));
}

function handlePlayerStatus(win, data, listenAlongSeekSafetyTimer, sessionFileView) {
    try {
        var s = JSON.parse(data);
        if (win.crossfadeHandoverUntil > 0) {
            if (Date.now() < win.crossfadeHandoverUntil && s.path && s.path === win.crossfadeHandoverPath) {
                return;
            }
            win.crossfadeHandoverUntil = 0;
            win.crossfadeHandoverPath = "";
        }
        if (win.staleStatusPath) {
            if (s.path === win.staleStatusPath) {
                // Still the previous song: only the "new song never opened" timeout applies
                if (win.isLoadingAudio && Date.now() - win.trackChangeTimestamp > 25000) {
                    win.isLoadingAudio = false;
                    if (!skipUnplayable(win)) {
                        win.isPlaying = false;
                        win.lastSyncTimestamp = 0;
                        win.idleAudioTrackKey = trackKeyOf(win.currentTrack);
                    }
                }
                return;
            }
            if (s.path) win.staleStatusPath = "";
        }
        if (s.path) {
            win.idleAudioTrackKey = "";
            win.lastMpvPath = s.path;
            win.lastMpvPathKey = trackKeyOf(win.currentTrack);
        }
        if (s.audio_specs && typeof s.audio_specs === "object") {
            win.audioSpecs = s.audio_specs;
        }
        // Only once: later mpv volume changes come from the app itself (fades, sleep timer)
        if (!win.volumeSyncedFromMpv && typeof s.volume === "number" && isFinite(s.volume)) {
            win.volumeSyncedFromMpv = true;
            if (!win.bitPerfectActive) win.volume = Math.max(0, Math.min(100, s.volume));
        }
        var elapsed = Date.now() - win.trackChangeTimestamp;
        var trackDur = extractTrackDuration(win.currentTrack);
        if (s.duration !== undefined && s.duration > 0) {
            win.totalDuration = s.duration;
        } else if (win.totalDuration <= 0 && trackDur > 0) {
            win.totalDuration = trackDur;
        }

        if (win.isLoadingAudio) {
            if (elapsed > 25000 || loadFailed(win, s, elapsed)) {
                win.isLoadingAudio = false;
                if (!skipUnplayable(win)) {
                    win.isPlaying = false;
                    win.lastSyncTimestamp = 0;
                    win.idleAudioTrackKey = trackKeyOf(win.currentTrack);
                }
                return;
            }
            var hasStarted = Boolean((s.is_playing && (s.time_pos > 0.05 || !s.is_loading)) || (s.time_pos && s.time_pos > 0.3));
            if (!hasStarted) {
                // A late pause can land just after mpv opens the next track. The stale path
                // guard above excludes the previous file. An intentional pause clears isPlaying.
                if (isListenAlongGuest(win) && win.isPlaying && s.is_paused && s.path && !s.is_loading &&
                        !win.mixActive && elapsed > 600 && Date.now() - (win.postLoadGraceTimestamp || 0) > 600) {
                    win.postLoadGraceTimestamp = Date.now();
                    Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "resume"]);
                }
                // During a blend the clock runs on its own from the known blend point (smoothProgressTimer)
                if (!win.mixActive) win.currentTime = 0.0;
                return;
            }
            // An early seek outside the demuxer buffer stalls playback and leaves
            // the guest behind again. Wait briefly for nearby audio, never a long seek.
            if (isListenAlongGuest(win) && typeof s.buffered === "number" && s.time_pos < 1 && elapsed < 7000) {
                var target = pendingListenPosition(win);
                var awaitingHost = win.listeningAlongFriend.now_playing &&
                    win.listeningAlongFriend.now_playing.is_loading && !target;
                var outsideBuffer = target > s.time_pos + s.buffered;
                if (awaitingHost || (win.pendingListenAlongSeekAt > 0 && target < 10 && outsideBuffer &&
                        (s.time_pos < 0.6 || target - s.time_pos - s.buffered > 1.4))) return;
            }
            win.isLoadingAudio = false;
            win.loadFailStreak = 0;
            win.postLoadGraceTimestamp = Date.now();
            win.isPlaying = true;
            win.currentTime = s.time_pos || 0.0;
            win.lastSyncTime = s.time_pos || 0.0;
            win.lastSyncTimestamp = Date.now();
            if (s.duration !== undefined && s.duration > 0) {
                win.totalDuration = s.duration;
            } else if (win.totalDuration <= 0 && trackDur > 0) {
                win.totalDuration = trackDur;
            }
            if (win.pendingListenAlongSeekPosition > 0) {
                var movingHost = isListenAlongGuest(win) && win.pendingListenAlongSeekAt > 0;
                var p = takePendingListenPosition(win);
                if (movingHost) p += openingSeekLead(p, s.time_pos, s.buffered);
                win.seekLocalOnly(p);
                if (listenAlongSeekSafetyTimer) {
                    listenAlongSeekSafetyTimer.targetPos = p;
                    listenAlongSeekSafetyTimer.restart();
                }
            }
            // The initial track_change precedes stream resolution. Re-anchor at actual mpv start.
            if (win.activeCoListeners && win.activeCoListeners.length) {
                if (win.sendTrackReady) win.sendTrackReady();
                win.syncNowPlaying(true);
            }
        } else {
            var seekGrace = Date.now() - (win.lastSeekTimestamp || 0) < 2500;
            if (s.is_loading && !s.is_playing && (!s.time_pos || s.time_pos <= 0.3) && !seekGrace) {
                win.isLoadingAudio = true;
                win.trackChangeTimestamp = Date.now();
                return;
            }
            var localActionElapsed = Date.now() - (win.lastLocalActionTimestamp || 0);
            if (localActionElapsed >= 800) {
                if (s.is_playing) {
                    win.isLoadingAudio = false;
                    win.isPlaying = true;
                } else if (s.is_paused) {
                    if (win.isPlaying && Date.now() - win.postLoadGraceTimestamp < 2500) {
                        Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "resume"]);
                        win.isPlaying = true;
                    } else {
                        win.isPlaying = false;
                        win.lastSyncTimestamp = 0;
                    }
                } else {
                    // Keep playback intent during buffering, seeking or stream recovery.
                    if (recoverMidSongDrop(win, s)) {
                        // mpv went idle mid-song: the backend reloads from YouTube at this second
                    } else if (!s.is_loading && !s.filename && !s.path && !seekGrace &&
                            Date.now() - (win.streamRecoverAt || 0) >= 6000) {
                        var switchElapsed = Date.now() - (win.trackChangeTimestamp || 0);
                        if ((switchElapsed > 6000 || (win.totalDuration > 0 && win.currentTime >= win.totalDuration - 1)) && !win.isLoadingAudio) {
                            win.isPlaying = false;
                            win.lastSyncTimestamp = 0;
                            win.idleAudioTrackKey = trackKeyOf(win.currentTrack);
                        }
                    }
                }
            }
            if (s.time_pos !== undefined) {
                if (s.time_pos > 0) {
                    var isStaleSeekPos = seekGrace && Math.abs(win.currentTime - s.time_pos) > 1.5 && (Date.now() - (win.lastSeekTimestamp || 0) < 600);
                    if (!isStaleSeekPos) {
                        if (Math.abs(win.currentTime - s.time_pos) > 0.45) {
                            win.currentTime = s.time_pos;
                        }
                        win.lastSyncTime = s.time_pos;
                    }
                }
                if (win.isPlaying) {
                    win.lastSyncTimestamp = Date.now();
                }
            }
            if (s.duration !== undefined && s.duration > 0) {
                win.totalDuration = s.duration;
            } else if (win.totalDuration <= 0 && trackDur > 0) {
                win.totalDuration = trackDur;
            }
            if (win.pendingListenAlongSeekPosition > 0 && (s.is_playing || s.is_paused)) {
                var p2 = takePendingListenPosition(win);
                win.seekLocalOnly(p2);
                if (listenAlongSeekSafetyTimer) {
                    listenAlongSeekSafetyTimer.targetPos = p2;
                    listenAlongSeekSafetyTimer.restart();
                }
            }
        }

        // Active Reconciliation Check: Verify MPV is actually playing the expected track
        var navActive = Boolean(win.rapidNavDebounceTimer && win.rapidNavDebounceTimer.running);
        var trackChangeElapsed = Date.now() - (win.trackChangeTimestamp || 0);
        var seekGraceCheck = Date.now() - (win.lastSeekTimestamp || 0) < 3000;
        var mixBusy = Boolean(win.mixActive || win.crossfadeArmed || (win.crossfadeHandoverUntil > 0 && Date.now() < win.crossfadeHandoverUntil));
        if (s.is_playing && !win.isLoadingAudio && win.currentTrack && !navActive && !seekGraceCheck && !mixBusy && trackChangeElapsed > 6000) {
            var curVid = extractTrackVideoId(win.currentTrack);
            var mpvVid = "";
            if (s.filename && s.filename.endsWith(".opus")) {
                mpvVid = s.filename.replace(".opus", "");
            } else if (s.path && s.path.indexOf("/audio_cache/") !== -1) {
                var pParts = s.path.split("/");
                var pLast = pParts[pParts.length - 1];
                if (pLast.endsWith(".opus")) mpvVid = pLast.replace(".opus", "");
            }

            var isDirectStream = Boolean((s.path && (s.path.startsWith("http://") || s.path.startsWith("https://") || s.path.indexOf("googlevideo.com") !== -1)) || (s.filename && s.filename.startsWith("videoplayback")));
            var isTrackMatched = false;
            if (win.currentTrack.path) {
                if (s.path && (s.path === win.currentTrack.path || s.path.endsWith(win.currentTrack.path) || win.currentTrack.path.endsWith(s.path))) {
                    isTrackMatched = true;
                } else if (s.filename && (win.currentTrack.path.endsWith(s.filename) || (win.currentTrack.filename && win.currentTrack.filename === s.filename))) {
                    isTrackMatched = true;
                }
            }
            if (!isTrackMatched) {
                if (curVid && s.target_vid) {
                    isTrackMatched = (curVid === s.target_vid);
                } else if (curVid && mpvVid) {
                    isTrackMatched = (curVid === mpvVid);
                } else if (curVid && isDirectStream) {
                    var sTitle = String(s.media_title || "").toLowerCase();
                    var expectedTitle = String(win.currentTrack.title || win.currentTrack.name || "").toLowerCase();
                    if (expectedTitle && sTitle && sTitle.indexOf(expectedTitle) !== -1) {
                        isTrackMatched = true;
                    } else if (s.filename && s.filename.indexOf(curVid) !== -1) {
                        isTrackMatched = true;
                    } else if (s.path && s.path.indexOf(curVid) !== -1) {
                        isTrackMatched = true;
                    } else if (!s.target_vid || s.target_vid === curVid) {
                        isTrackMatched = true;
                    }
                } else if (curVid && !s.target_vid && !mpvVid) {
                    // A downloaded local copy (human-readable filename) carries no video id: without positive
                    // evidence of a different track, trust it instead of restarting the song from 0.
                    isTrackMatched = true;
                } else if (!curVid && !win.currentTrack.path) {
                    isTrackMatched = true;
                }
            }

            if (!isTrackMatched && (s.filename || s.path)) {
                var trackIdentifier = curVid || (win.currentTrack.path || win.currentTrack.title || win.currentTrack.name || "");
                var currentReconciled = "";
                try { currentReconciled = win.reconciledTrackId || ""; } catch(e) {}
                if (trackIdentifier && currentReconciled !== trackIdentifier) {
                    try { win.reconciledTrackId = trackIdentifier; } catch(e) {}
                    console.warn("Nutsty PlaybackEngine: Track mismatch detected! Expected:", (win.currentTrack.title || win.currentTrack.name), "(" + trackIdentifier + ")", "but MPV playing:", (s.filename || s.path || s.media_title), "- Re-aligning playback...");
                    if (isTrackOnline(win.currentTrack)) {
                        win.playOnlineTrack(win.currentTrack, false);
                    } else {
                        win.playTrack(win.currentTrack);
                    }
                }
            }
        }

        // Cold-start recovery
        if (!win.currentTrack && (s.is_playing || s.is_paused || (s.time_pos && s.time_pos > 0))) {
            if (s.filename && win.allTracks && win.allTracks.length > 0) {
                var matched = win.allTracks.find(t => t.path && t.path.endsWith(s.filename));
                if (matched) win.currentTrack = matched;
            }
            if (!win.currentTrack && sessionFileView && sessionFileView.loaded && sessionFileView.text()) {
                try {
                    var sTrack = JSON.parse(sessionFileView.text());
                    if (sTrack && (sTrack.title || sTrack.name)) {
                        if (!sTrack.image && sTrack.artUrl) sTrack.image = sTrack.artUrl;
                        if (!sTrack.cover && sTrack.artUrl) sTrack.cover = sTrack.artUrl;
                        win.currentTrack = sTrack;
                    }
                } catch(e) {}
            }
        }

        // High-precision fade trigger cho sleep timer
        if (win.isSleepTimerActive && win.sleepTimerMode === "end_of_track" && win.totalDuration > 5) {
            var remToEnd = win.totalDuration - win.currentTime;
            if (remToEnd <= 5.0 && remToEnd > 0.6 && !win.sleepTimerFadeTriggered) {
                win.sleepTimerFadeTriggered = true;
                Quickshell.execDetached(["python3", win.appDir + "/backend/player_daemon.py", "fade_out_and_pause", String(Math.max(1.0, remToEnd))]);
            }
        }

        // Auto-advance / Repeat khi het bai
        var seekGraceAdv = Date.now() - (win.lastSeekTimestamp || 0) < 2500;
        maybePrefetchNextCover(win);
        maybePrefetchNextBass(win);
        if (maybeStartCrossfade(win, seekGraceAdv)) return;
        var isNearEnd = !seekGraceAdv && win.totalDuration > 3 && win.currentTime >= (win.totalDuration - 1.0);
        var isEofStopped = !seekGraceAdv && !s.is_playing && !s.is_paused && !s.is_loading &&
            !s.path && !s.filename && win.totalDuration > 0 && win.currentTime > 0 &&
            win.currentTime >= Math.max(win.totalDuration - 4.0, win.totalDuration * 0.5);
        var repeatsCurrent = win.repeatMode === "one" || (win.repeatMode === "all" &&
            (!win.currentTracks || win.currentTracks.length === 0 ||
             (win.currentTracks.length === 1 && win.isSameTrack(win.currentTrack, win.currentTracks[0]))));
        // Stopped on the last song or by the sleep timer: stay put until the song changes or is replayed/seeked back
        var stoppedAtQueueEnd = win.queueEndedKey && win.queueEndedKey === trackKeyOf(win.currentTrack)
            && win.currentTime >= win.totalDuration - 4.0;
        if (!stoppedAtQueueEnd && win.queueEndedKey) win.queueEndedKey = "";
        if (!stoppedAtQueueEnd && !win.isLoadingAudio && (win.isPlaying || isEofStopped) && (isNearEnd || isEofStopped)) {
            if (win.isSleepTimerActive && win.sleepTimerMode === "end_of_track") {
                win.isSleepTimerActive = false;
                win.sleepTimerFadeTriggered = false;
                win.sleepTimerMode = "";
                win.sleepTimerRemainingSeconds = 0;
                win.queueEndedKey = trackKeyOf(win.currentTrack);
                win.isPlaying = false;
                Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "pause"]);
            } else if (isListenAlongGuest(win)) {
                // the host picks what comes next; a seek or skip from here would move the host too
            } else if (repeatsCurrent) {
                // mpv closes the file at EOF. A seek then has no target, and a pre-EOF
                // seek can race with the close (especially with the slow hidden-window poll).
                // Finish the song, then use the normal load path to replay it.
                if (isEofStopped) {
                    win.autoAdvanceTrackKey = trackKeyOf(win.currentTrack);
                    win.autoReplayTrackKey = win.autoAdvanceTrackKey;
                    triggerRapidTrackSwitch(win, win.currentTrack);
                }
            } else {
                win.playNext(true);
            }
        }
    } catch(e) {
        console.warn("Nutsty PlaybackEngine: handlePlayerStatus error", e);
    }
}

function legacyGuestRadio(win) {
    return isListenAlongGuest(win) && win.guestCanControlHost &&
        win.legacyRoomSelectionKey === trackKeyOf(win.currentTrack) &&
        typeof win.isLegacyRoomHost === "function" && win.isLegacyRoomHost();
}

function handleRadioResponse(win, data, expectedVid) {
    if (isListenAlongGuest(win) && !legacyGuestRadio(win)) return;
    try {
        // Ignore stale radio results if the user already switched to another track or fixed collection
        if (expectedVid !== undefined) {
            var curVid = extractTrackVideoId(win.currentTrack);
            if (!expectedVid || (curVid && expectedVid !== curVid)) return;
        }
        var arr = JSON.parse(data);
        if (Array.isArray(arr) && arr.length > 0) {
            var userQueued = [];
            var curIdx = win.currentTracks.findIndex(t => win.isSameTrack(t, win.currentTrack));
            if (curIdx >= 0 && curIdx < win.currentTracks.length - 1) {
                userQueued = win.currentTracks.slice(curIdx + 1);
            }
            var filteredRadio = arr.filter(rt => !win.isSameTrack(rt, win.currentTrack) && !userQueued.some(uq => win.isSameTrack(uq, rt)));
            var taggedRadio = filteredRadio.map(function(item) {
                var copy = Object.assign({}, item);
                copy.isRadioSuggestion = true;
                return copy;
            });

            if (win.playingPlaylistId) {
                var plTracks = win.currentTracks.filter(function(t) { return !t.isRadioSuggestion; });
                win.currentTracks = plTracks.concat(taggedRadio);
            } else {
                var base = win.currentTrack ? [win.currentTrack] : [];
                win.currentTracks = base.concat(userQueued).concat(taggedRadio);
            }
        }
    } catch(e) {
        console.warn("Nutsty PlaybackEngine: handleRadioResponse error", e);
    }
}

function startRadioFromTrack(win, trk) {
    if (!trk) return;
    if (win.listeningAlongFriend && !win.isSyncingFromFriend && !win.guestCanControlHost) {
        win.suggestTrackToHost(trk);
        return;
    }
    var rVid = trk.videoId || (trk.path && trk.path.startsWith("ytdl://") ? trk.path.replace("ytdl://", "") : "");
    if (!rVid) {
        console.warn("Nutsty: startRadioFromTrack called without valid videoId", JSON.stringify(trk));
        return;
    }
    win.currentTracks = [trk];
    win.playingPlaylistId = "";
    win.playingSourceTitle = "";
    win.playOnlineTrack(trk, true);
}

function playFriendTrack(win, trk) {
    if (!trk) return;
    if (win.listeningAlongFriend && !win.isSyncingFromFriend && !win.guestCanControlHost) {
        win.suggestTrackToHost(trk);
        return;
    }
    var rVid = trk.id || trk.videoId || (trk.path && trk.path.startsWith("ytdl://") ? trk.path.replace("ytdl://", "") : "");
    if (rVid) {
        win.currentTracks = [trk];
        win.playingPlaylistId = "";
        win.playingSourceTitle = I18n.tr("Nghe cùng bạn bè", "Listening with friend");
        win.playOnlineTrack(trk, true);
    } else {
        var q = (trk.title || "") + " " + (trk.artist || "");
        if (q.trim()) {
            win.executeSearch(q.trim());
        }
    }
}

function playArtistShuffle(win, artistItem, candidateTracks) {
    if (!artistItem) return;
    try {
        if (win.listeningAlongFriend && !win.isSyncingFromFriend && !win.guestCanControlHost) {
            win.showToast(I18n.tr("Host đã khóa quyền chuyển bài hát", "Host disabled track skipping"));
            return;
        }
        var aName = artistItem.name || artistItem.title || artistItem.artist || "";
        var bId = artistItem.browseId || artistItem.channelId || "";
        win.mainSectionTitle = aName;

        function _isDisliked(vid) {
            if (!vid) return false;
            try {
                if (typeof ytNowPlayingView !== "undefined" && ytNowPlayingView && typeof ytNowPlayingView.isTrackDisliked === "function") {
                    return ytNowPlayingView.isTrackDisliked(vid);
                }
            } catch (e) {}
            return false;
        }

        var pool = [];
        if (candidateTracks && Array.isArray(candidateTracks) && candidateTracks.length > 0) {
            pool = candidateTracks.slice();
        } else if (artistItem.top_tracks && Array.isArray(artistItem.top_tracks) && artistItem.top_tracks.length > 0) {
            pool = artistItem.top_tracks.slice();
        } else if (artistItem.popular && Array.isArray(artistItem.popular) && artistItem.popular.length > 0) {
            pool = artistItem.popular.slice();
        }

        pool = pool.filter(function(t) {
            if (!t) return false;
            var vid = t.videoId || (t.path && t.path.startsWith("ytdl://") ? t.path.replace("ytdl://", "") : "");
            return !_isDisliked(vid);
        });

        var hasStartedPlayback = false;
        if (pool.length > 0) {
            var randIdx = Math.floor(Math.random() * pool.length);
            var chosen = pool[randIdx];
            var rest = pool.filter(function(_, idx) { return idx !== randIdx; });
            for (var i = rest.length - 1; i > 0; i--) {
                var j = Math.floor(Math.random() * (i + 1));
                var tmp = rest[i];
                rest[i] = rest[j];
                rest[j] = tmp;
            }
            win.currentTracks = [chosen].concat(rest);
            win.playingPlaylistId = "";
            win.playingSourceTitle = aName;
            win.playOnlineTrack(chosen, false);
            hasStartedPlayback = true;
        }

        // Keep view context steady: if user is in search, don't force NowPlayingView open
        var xhr = new XMLHttpRequest();
        var url = "http://127.0.0.1:17890/api/artist_shuffle?name=" + encodeURIComponent(aName) + "&browseId=" + encodeURIComponent(bId);
        xhr.open("GET", url, true);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var res = JSON.parse(xhr.responseText);
                    var fullTracks = (res && res.tracks) ? res.tracks : (Array.isArray(res) ? res : []);
                    if (fullTracks && fullTracks.length > 0) {
                        if (hasStartedPlayback && win.currentTrack) {
                            var cur = win.currentTrack;
                            var curVid = cur.videoId || (cur.path && cur.path.startsWith("ytdl://") ? cur.path.replace("ytdl://", "") : "");
                            var filtered = fullTracks.filter(function(t) {
                                if (!t) return false;
                                var tVid = t.videoId || (t.path && t.path.startsWith("ytdl://") ? t.path.replace("ytdl://", "") : "");
                                if (curVid && tVid && curVid === tVid) return false;
                                return !_isDisliked(tVid);
                            });
                            win.currentTracks = [cur].concat(filtered);
                        } else {
                            // If candidate pool was initially empty, start playback from fullTracks now
                            var rIdx = Math.floor(Math.random() * fullTracks.length);
                            var ch = fullTracks[rIdx];
                            var rRest = fullTracks.filter(function(_, idx) { return idx !== rIdx; });
                            for (var ri = rRest.length - 1; ri > 0; ri--) {
                                var rj = Math.floor(Math.random() * (ri + 1));
                                var rtmp = rRest[ri];
                                rRest[ri] = rRest[rj];
                                rRest[rj] = rtmp;
                            }
                            win.currentTracks = [ch].concat(rRest);
                            win.playingPlaylistId = "";
                            win.playingSourceTitle = aName;
                            win.playOnlineTrack(ch, false);
                        }
                    }
                } catch (e) {
                    console.warn("Nutsty: parse error in artist_shuffle", e);
                }
            }
        };
        xhr.send();
    } catch (err) {
        console.warn("Nutsty: playArtistShuffle error", err);
    }
}

function addTracksToQueue(win, tracks) {
    if (!tracks || tracks.length === 0) return;
    var cur = win.currentTracks ? win.currentTracks.slice() : [];
    for (var i = 0; i < tracks.length; i++) {
        cur.push(tracks[i]);
    }
    win.currentTracks = cur;
}

function downloadEntireAlbum(win, tracks) {
    if (!tracks || tracks.length === 0) return;
    for (var i = 0; i < tracks.length; i++) {
        var t = tracks[i];
        if (typeof downloadManager !== "undefined" && downloadManager) {
            downloadManager.enqueueDownload(t);
        }
    }
    var albumTitle = (win.albumMetadata && win.albumMetadata.title) ? win.albumMetadata.title : (tracks[0] ? (tracks[0].album || tracks[0].title) : "");
    var albumCover = (win.albumMetadata && (win.albumMetadata.cover || win.albumMetadata.image)) ? (win.albumMetadata.cover || win.albumMetadata.image) : (tracks[0] ? (tracks[0].image || tracks[0].cover || "") : "");
    var albumDesc = (win.albumMetadata && win.albumMetadata.artist) ? ("Album by " + win.albumMetadata.artist) : (tracks[0] && tracks[0].artist ? ("By " + tracks[0].artist) : "");
    if (albumTitle && typeof win.createCustomPlaylist === "function") {
        win.createCustomPlaylist(albumTitle, albumDesc, albumCover, tracks);
    }
}

var artistReqSeq = 0;

function loadArtistDetails(win, artistNameOrId) {
    if (!artistNameOrId) return;
    var artTarget = String(artistNameOrId).trim();
    if (!artTarget) return;

    if (win.currentView !== "artist") {
        win.artistHistoryStack = [{ view: win.currentView, artist: null }];
    } else if (win.currentArtistData && win.currentArtistData.metadata) {
        win.artistHistoryStack.push({ view: "artist", artist: win.currentArtistData });
    }

    win.previousView = (win.currentView !== "artist") ? win.currentView : win.previousView;
    win.currentView = "artist";
    win.isLoadingArtist = true;
    win.currentArtistData = null;

    // Warm daemon worker first (~0.7 s): a cold `ytmusic_helper.py artist` pays the Python start,
    // imports and a new YTMusic client on every page. The one-shot process stays as the fallback.
    artistDetailsProc.running = false;
    artistDetailsProc.targetArtist = artTarget;
    var reqSeq = ++artistReqSeq;
    var xhr = new XMLHttpRequest();
    var param = (artTarget.indexOf("UC") === 0) ? "id=" : "name=";
    xhr.open("GET", "http://127.0.0.1:17890/api/artist?" + param + encodeURIComponent(artTarget), true);
    xhr.onreadystatechange = function() {
        if (xhr.readyState !== XMLHttpRequest.DONE) return;
        // A newer artist page was opened while this one was in flight: drop the late answer
        if (artistReqSeq !== reqSeq || win.currentView !== "artist") return;
        var res = null;
        if (xhr.status === 200) {
            try { res = JSON.parse(xhr.responseText); } catch (e) { res = null; }
        }
        if (res && res.metadata && (res.metadata.channelId || res.metadata.browseId)) {
            win.currentArtistData = res;
            win.isLoadingArtist = false;
            return;
        }
        artistDetailsProc.command = ["python3", "-u", win.appDir + "/backend/ytmusic_helper.py", "artist", artTarget];
        artistDetailsProc.running = true;
    };
    xhr.send();
}

function goBackFromArtist(win) {
    if (win.artistHistoryStack && win.artistHistoryStack.length > 0) {
        var prev = win.artistHistoryStack.pop();
        if (prev && prev.view === "artist" && prev.artist) {
            win.currentArtistData = prev.artist;
            win.currentView = "artist";
            return;
        } else if (prev && prev.view) {
            win.currentView = prev.view;
            return;
        }
    }
    win.currentView = win.previousView || "home";
}

function loadAlbumDetails(win, alb) {
    if (!alb) return;
    if (typeof alb === "string") alb = { browseId: alb };
    var albId = alb.browseId || alb.playlistId || alb.id || "";
    win.activePlaylistId = albId;
    if (win.currentView !== "search" && win.currentView !== "playlist") {
        win.previousView = win.currentView;
    }
    win.currentView = "playlist";
    win.mainSectionTitle = alb.title || alb.name || "Album";
    mainGrid.sectionTitle = win.mainSectionTitle;

    if (alb.isLocal || (alb.tracks && alb.tracks.length > 0 && String(albId).startsWith("local_alb_"))) {
        win.currentAlbumMetadata = alb;
        mainGrid.albumMetadata = alb;
        win.browsingTracks = alb.tracks || [];
        win.isSearchingYT = false;
        return;
    }

    win.currentAlbumMetadata = null;
    mainGrid.albumMetadata = null;
    win.browsingTracks = [];
    win.isSearchingYT = true;

    albumDetailsProc.running = false;
    albumDetailsProc.targetTitle = alb.title || alb.name || "Album";
    albumDetailsProc.command = ["python3", "-u", win.appDir + "/backend/ytmusic_helper.py", "album", albId];
    albumDetailsProc.running = true;
}

function loadPlaylistTracks(win, pl) {
    if (!pl) return;
    var pid = pl.playlistId || pl.id || pl.browseId || "";
    if (!pid) return;

    if (pl.type === "artist" || String(pid).startsWith("UC") || String(pid).startsWith("FEmusic_library_privately_owned_artist_detail")) {
        win.loadArtistDetails(pid || pl.name || pl.title);
        return;
    }

    if (String(pid).startsWith("MPREb_") || pl.type === "album" || (pl.isLocal && String(pid).startsWith("local_alb_"))) {
        win.loadAlbumDetails(pl);
        return;
    }

    win.currentAlbumMetadata = null;
    mainGrid.albumMetadata = null;
    win.activePlaylistId = pid;
    if (win.currentView !== "search" && win.currentView !== "playlist") {
        win.previousView = win.currentView;
    }
    win.currentView = "playlist";
    win.mainSectionTitle = pl.title || pl.name || "Playlist";
    mainGrid.sectionTitle = pl.title || pl.name || "Playlist";

    if (win.isCustomPlaylist(pl)) {
        var foundTracks = pl.tracks || [];
        if (win.customPlaylists) {
            for (var i = 0; i < win.customPlaylists.length; i++) {
                if (win.customPlaylists[i].id === pid) {
                    foundTracks = win.customPlaylists[i].tracks || [];
                    break;
                }
            }
        }
        win.browsingTracks = foundTracks;
        win.isSearchingYT = false;
        return;
    }

    win.browsingTracks = [];
    win.isSearchingYT = true;
    playlistTracksProc.running = false;
    playlistTracksProc.targetTitle = pl.title || "Playlist";
    playlistTracksProc.command = ["python3", "-u", win.appDir + "/backend/ytmusic_helper.py", "playlist", pid];
    playlistTracksProc.running = true;
}

