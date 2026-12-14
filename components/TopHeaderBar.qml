import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "."
import "window_frame_logic.js" as Frame
import "notch_status_logic.js" as Status
import "notch_activity.js" as Act
import "notch_search.js" as NS
import "notch_lyrics.js" as NL

Rectangle {
    id: headerRoot
    // Notch mode: the header folds into notches hanging from a thin frame (liner style). The mood
    // sits in the middle of the center notch, which grows down to show the chips (Dynamic Island).
    height: notchMode ? 44 : 64
    color: "transparent"
    z: 100

    property bool notchMode: false
    property string appIconChoice: "default"
    property string appIconCustomSource: ""
    // full window height: the frame is drawn from this item, which sits at the window's top-left
    property real frameHeight: 0
    readonly property real navBox: notchMode ? 26 : 32
    readonly property bool moodShown: currentView === "home" && !isNowPlayingOpen
    readonly property bool moodOpenInNotch: notchMode && moodShown && isMoodIslandExpanded
    // Island morph, as boring.notch opens its MacBook notch: a spring with a small bounce to open
    // (SwiftUI response 0.42, damping 0.8) and a critically damped one to close (0.45, 1.0). It is
    // stepped per frame so a click mid-flight reverses from the current speed instead of jumping.
    property real moodMorph: 0
    property real moodMorphVel: 0
    readonly property real moodMorphTarget: moodOpenInNotch ? 1 : 0
    FrameAnimation {
        running: Math.abs(headerRoot.moodMorph - headerRoot.moodMorphTarget) > 0.0005 || Math.abs(headerRoot.moodMorphVel) > 0.002
        onTriggered: {
            var open = headerRoot.moodMorphTarget > 0.5;
            var s = Frame.springStep(headerRoot.moodMorph, headerRoot.moodMorphVel, headerRoot.moodMorphTarget,
                                     open ? 0.42 : 0.45, open ? 0.8 : 1.0, frameTime);
            var done = Math.abs(s[0] - headerRoot.moodMorphTarget) <= 0.0005 && Math.abs(s[1]) <= 0.002;
            headerRoot.moodMorphVel = done ? 0 : s[1];
            headerRoot.moodMorph = done ? headerRoot.moodMorphTarget : s[0];
        }
    }
    // the chip row's full height inside the open notch (island pill height)
    readonly property real moodRowH: 38

    // Notch activities (notch_activity.js): toasts and the new-track peek grow the center notch
    // down under its row, one at a time by priority; they wait while the mood island is open.
    property var actState: Act.empty()
    readonly property var activity: notchMode ? actState.current : null
    // the last activity stays drawn while the notch shrinks back
    property var shownActivity: null
    onActivityChanged: {
        if (activity) shownActivity = activity;
        actTimer.stop();
        if (activity && !holdNow) { actTimer.interval = activity.durationMs; actTimer.start(); }
        headerRoot.fpSync();
    }
    property bool actHold: false
    // the gacha invite also waits while the pointer is anywhere on the center notch (its icons too)
    readonly property bool holdNow: actHold || (gachaInviting && centerHover.hovered)
    onHoldNowChanged: {
        var actHold = holdNow;
        // the gacha invite waits while the pointer is on it; the reel ends itself
        if (actHold && (!idleGagShowing || gachaInviting)) actTimer.stop();
        // the idle gag keeps its own timeline: leaving it does not cut it short
        else if (activity && (activity.type !== "idle" || gachaInviting) && activity.type !== "gacha") { actTimer.interval = 1600; actTimer.start(); }
    }
    readonly property bool actBlocked: moodOpenInNotch || searchOpen || dropBusy
    onActBlockedChanged: setAct(actBlocked ? Act.suspend(actState) : Act.advance(actState, Date.now(), false))
    Timer {
        id: actTimer
        onTriggered: if (headerRoot.activity) headerRoot.setAct(Act.finish(headerRoot.actState, headerRoot.activity.token, Date.now(), headerRoot.actBlocked))
    }
    function pushToast(message, kind) {
        if (!message) return;
        setAct(Act.request(actState, "toast", (kind || "info") + "|" + message, { message: message, kind: kind || "info" }, Date.now(), actBlocked));
    }
    function pushTrackPeek(key, title, artist, cover) {
        if (!title) return;
        setAct(Act.request(actState, "peek", key || title, { title: title, artist: artist || "", cover: cover || "" }, Date.now(), actBlocked));
    }
    // the idle easter egg (notch_idle.js): plays only on a free notch, never waits
    function pushIdleGag(gag, durationMs) {
        setAct(Act.request(actState, "idle", "idle", { gag: gag, durationMs: durationMs }, Date.now(), actBlocked));
    }
    readonly property bool idleGagShowing: activity !== null && activity.type === "idle"
    // The song gacha (gacha_logic.js): an invite on the idle gag's stage, then the reel itself
    signal gachaInviteAccepted()
    signal gachaWon(var track)
    readonly property bool gachaInviting: idleGagShowing && activity.payload.gag === "gacha"
    readonly property bool gachaRolling: activity !== null && activity.type === "gacha"
    // true when the invite is up (it only plays on a free notch)
    // quick: called up by hand (hover), so the line and lever are there at once
    function pushGachaInvite(line, durationMs, covers, quick) {
        setAct(Act.request(actState, "idle", "idle", { gag: "gacha", line: line, covers: covers || [], durationMs: durationMs, quick: !!quick }, Date.now(), actBlocked));
        return gachaInviting;
    }
    // Gacha "always ready" (Settings): resting the pointer on a free center notch brings the lever
    property bool gachaOnHover: false
    signal gachaHoverSummoned()
    // once per visit: after a roll the pointer has to leave the notch before the lever comes back
    property bool gachaHoverArmed: true
    Connections {
        target: centerHover
        function onHoveredChanged() { if (!centerHover.hovered) headerRoot.gachaHoverArmed = true; }
    }
    Timer {
        // a short rest, so passing over the notch on the way to its icons does not call it up
        interval: 550
        running: headerRoot.gachaOnHover && headerRoot.gachaHoverArmed && headerRoot.notchMode && centerHover.hovered
                 && headerRoot.activity === null && !headerRoot.actBlocked
        onTriggered: { headerRoot.gachaHoverArmed = false; headerRoot.gachaHoverSummoned(); }
    }
    function startGacha(candidates) {
        setAct(Act.request(actState, "gacha", "gacha", { candidates: candidates, durationMs: 30000 }, Date.now(), false));
    }
    // lifted once the notch has fully opened, and kept lifted while landings dent it
    property bool gagUnclipped: false
    onActMorphChanged: if (actMorph > 0.98 && activityRow.overflowing) gagUnclipped = true
    Connections {
        target: activityRow
        function onOverflowingChanged() { if (!activityRow.overflowing) headerRoot.gagUnclipped = false; }
    }
    // a gag asked for by hand (Settings preview): a toast or peek in the way steps aside, a card does not
    function forceIdleGag(gag, durationMs) {
        if (activity && activity.type !== "action") dismissActivity();
        pushIdleGag(gag, durationMs);
    }
    function dismissActivity() {
        if (activity) setAct(Act.finish(actState, activity.token, Date.now(), actBlocked));
    }
    // A friend's new song or note (friend_peek.js): news only, shown like the track peek
    signal friendPeekAction(var peek, string actionId)
    function pushFriendPeek(peek) {
        if (!peek || !peek.key) return;
        var p = Object.assign({}, peek, { durationMs: 5200 });
        setAct(Act.request(actState, "friend", "friend|" + peek.key, p, Date.now(), actBlocked));
    }
    // Cards with buttons (friend suggestion, listen invite, resume). The owner hears the answer
    // through notchAction, and notchActionEnded when a card left unanswered (timed out, too old).
    signal notchAction(string key, string actionId)
    signal notchActionEnded(string key)
    function pushAction(key, payload) {
        setAct(Act.request(actState, "action", key, payload, Date.now(), actBlocked));
    }
    // the owner withdrew the card itself (answered elsewhere): no ended signal back
    function dropAction(key) {
        if (Act.keysOf(actState, "action").indexOf(key) < 0) return;
        actAnswered[key] = true;
        setAct(Act.drop(actState, "action", key, Date.now(), actBlocked));
    }
    function answerAction(actionId) {
        var a = activity;
        if (!a || a.type !== "action") return;
        actAnswered[a.key] = true;
        setAct(Act.finish(actState, a.token, Date.now(), actBlocked));
        notchAction(a.key, actionId);
    }
    property var actAnswered: ({})
    function setAct(next) {
        var before = Act.keysOf(actState, "action");
        actState = next;
        var after = Act.keysOf(next, "action");
        for (var i = 0; i < before.length; i++) {
            var k = before[i];
            if (after.indexOf(k) >= 0) continue;
            if (actAnswered[k]) delete actAnswered[k];
            else notchActionEnded(k);
        }
    }
    property real actMorph: 0
    property real actMorphVel: 0
    readonly property real actMorphTarget: activity ? 1 : 0
    FrameAnimation {
        running: Math.abs(headerRoot.actMorph - headerRoot.actMorphTarget) > 0.0005 || Math.abs(headerRoot.actMorphVel) > 0.002
        onTriggered: {
            var open = headerRoot.actMorphTarget > 0.5;
            var s = Frame.springStep(headerRoot.actMorph, headerRoot.actMorphVel, headerRoot.actMorphTarget,
                                     open ? 0.42 : 0.45, open ? 0.8 : 1.0, frameTime);
            var done = Math.abs(s[0] - headerRoot.actMorphTarget) <= 0.0005 && Math.abs(s[1]) <= 0.002;
            headerRoot.actMorphVel = done ? 0 : s[1];
            headerRoot.actMorph = done ? headerRoot.actMorphTarget : s[0];
            if (done && !open) headerRoot.shownActivity = null;
        }
    }
    // Lyric strip: with timed lyrics the center notch hangs one line deeper and sings along
    // (NotchLyricStrip). It steps aside for anything else the notch shows (an activity, the mood
    // island, search, a drop and its receipt) and for Now Playing, which has its own lyrics.
    property var activeLyrics: []
    property real lyricsTime: 0
    property real songLength: 0
    property bool lyricStripEnabled: false
    // the playing song's title, shown where there is no line; lyricsLoading while a song's lyrics
    // are on their way; lyricsLive false while the window can't be seen
    property string lyricsTitle: ""
    property bool lyricsLoading: false
    property bool lyricsLive: true
    readonly property bool lyricsTimed: NL.isTimed(activeLyrics)
    // a song change empties the lyrics while the next ones load: a strip that was up stays up with
    // the new title instead of folding away and back, and folds only if the new song has none
    property bool lyrCarry: false
    onLyricsTimedChanged: if (lyricsTimed) lyrCarry = true
    onLyricsLoadingChanged: if (!lyricsLoading && !lyricsTimed) lyrCarry = false
    readonly property bool lyrShown: notchMode && lyricStripEnabled && (lyricsTimed || (lyricsLoading && lyrCarry))
                                     && !isNowPlayingOpen && !activity && !moodOpenInNotch && !searchOpen
                                     && !dropBusy  // a card dragged in, its receipt or the up-next list
    readonly property real lyrStripH: 26
    // the slot is the notch's own row width (the icons): the notch only grows down, and a line
    // longer than the row scrolls
    property real lyrMorph: 0
    property real lyrMorphVel: 0
    FrameAnimation {
        readonly property real target: headerRoot.lyrShown ? 1 : 0
        running: Math.abs(headerRoot.lyrMorph - target) > 0.0005 || Math.abs(headerRoot.lyrMorphVel) > 0.002
        onTriggered: {
            var open = target > 0.5;
            var s = Frame.springStep(headerRoot.lyrMorph, headerRoot.lyrMorphVel, target,
                                     open ? 0.42 : 0.45, open ? 0.8 : 1.0, frameTime);
            var done = Math.abs(s[0] - target) <= 0.0005 && Math.abs(s[1]) <= 0.002;
            headerRoot.lyrMorphVel = done ? 0 : s[1];
            headerRoot.lyrMorph = done ? target : s[0];
        }
    }
    // Friends perched on the notch while listening along (NotchFriendsPerch): a message from one of
    // them drips out of the notch, which opens its glass for it (chatMorph) without growing
    property var perchPeers: []
    property bool liteMode: false
    // the center notch breathing with the bass (Settings, on by default)
    property bool notchBassEnabled: true
    property var bassSlots: null        // the "hit" channel of the playing song
    property var trebleSlots: null      // its "treble" channel: the hat ticks
    property real bassPlayhead: 0
    property real bassPlayheadStampMs: 0
    property bool bassPlaying: false    // playing, loaded, window on screen
    function testNotchDrop() { notchBass.testDrop(); }
    NotchBassPulse {
        id: notchBass
        slots: headerRoot.bassSlots
        playhead: headerRoot.bassPlayhead
        playheadStampMs: headerRoot.bassPlayheadStampMs
        // rests while the notch is open or Lite mode is on (no per-frame effects there); the lyric
        // strip is a resting state, not an opened notch, so it keeps breathing under the line
        active: headerRoot.notchBassEnabled && headerRoot.bassPlaying && headerRoot.notchMode && notchFrame.centerVisible
                && !headerRoot.liteMode && headerRoot.openMorph < 0.01
    }
    // ...and the hats glint along its lower edge (drawn over the frame, under the buttons)
    NotchTrebleGlint {
        z: -1
        active: notchBass.active
        slots: headerRoot.trebleSlots
        playhead: headerRoot.bassPlayhead
        playheadStampMs: headerRoot.bassPlayheadStampMs
        accentColor: headerRoot.accentColor
        // quiet while the notch bursts out: that moment is the bass's alone
        dim: Math.min(1, Math.max(0, notchBass.swell))
        readonly property real cb: notchFrame.centerBottomRadius > 0 ? notchFrame.centerBottomRadius : Frame.BR
        edgeLeft: notchFrame.centerNotchX + Frame.R + cb
        edgeRight: notchFrame.centerNotchX + Frame.notchOuterWidth("center", notchFrame.centerContentWidth) - Frame.R - cb
        edgeY: Frame.B + Frame.H + notchFrame.centerExtraHeight
    }
    readonly property bool perchShown: notchMode && notchFrame.centerVisible
    // friends' faces are up in the notch: the player bar's Listen Along pill drops its own copy
    readonly property bool facesShown: perchShown && friendsPerch.stayingCount > 0
    // a click on the faces: the listeners card opens under the notch (x, y: under the faces)
    signal coListenersClicked(real x, real y)
    // true when the notch takes the message (the caller then skips its own bubble); mine: you sent it
    function notchChat(name, avatar, text, mine) {
        if (!perchShown || !text) return false;
        friendsPerch.showMessage(name, avatar, text, mine);
        return true;
    }
    property real chatMorph: 0
    property real chatMorphVel: 0
    FrameAnimation {
        readonly property real target: friendsPerch.busy ? 1 : 0
        running: Math.abs(headerRoot.chatMorph - target) > 0.0005 || Math.abs(headerRoot.chatMorphVel) > 0.002
        onTriggered: {
            var open = target > 0.5;
            var s = Frame.springStep(headerRoot.chatMorph, headerRoot.chatMorphVel, target,
                                     open ? 0.42 : 0.45, open ? 0.8 : 1.0, frameTime);
            var done = Math.abs(s[0] - target) <= 0.0005 && Math.abs(s[1]) <= 0.002;
            headerRoot.chatMorphVel = done ? 0 : s[1];
            headerRoot.chatMorph = done ? target : s[0];
        }
    }
    // the activity row's size drives the notch while it is up (activityRow measures its content)
    readonly property real actRowH: activityRow.implicitHeight
    // how open the center notch is, whoever opened it: glass, smoke and corner radius follow this
    readonly property real islandMorph: Math.max(openMorph, lyrMorph)
    // the notch opened for something (everything but the lyric strip)
    readonly property real openMorph: Math.max(moodMorph, actMorph, resMorph, menuMorph, chatMorph, dropOpen, upMorph)

    // --- Sleep timer (#15) and Hi-Res badge (#16) in the notch row --------------------------
    property bool sleepActive: false
    property int sleepRemaining: 0
    property int sleepTotal: 0          // 0 for "end of track": the song's length counts then
    property string sleepMode: ""
    signal sleepTimerClicked()
    property var audioSpecs: null
    property bool isPlaying: false
    // test hook (IPC testHiRes): shows the Hi-Res readout on every song to look at it
    property bool hiResPreview: false
    readonly property real sleepSpan: sleepMode === "end_of_track" ? songLength : sleepTotal
    // the timer's last minute: the notch dims and narrows a little, dozing off
    property real sleepDrowsy: sleepActive && notchMode ? Status.drowsy(sleepRemaining, sleepSpan) : 0
    Behavior on sleepDrowsy { enabled: !headerRoot.liteMode; NumberAnimation { duration: 1000 } }

    // --- Drop to queue (issue #13) ----------------------------------------------------------
    // A card dragged up here (NotchDrop) parts the notch: the nearer it comes the wider it opens, and
    // over the mouth the notch takes on the song's colours (its cover, blurred and darkened: "taste")
    // and says what a drop will do. Swallowed, the notch gulps (pinches in, sags, springs back a
    // little past) and the cover drops from the mouth into the "Sắp phát" chip in the icon row, whose
    // count rolls up. Below the row a receipt holds an undo for a few seconds. The chip opens the
    // up-next list (NotchUpNext). Lite mode: no taste, no gulp, no flight; the count just changes.
    property var upNextEntries: []      // win.upNext: {key, track, origIndex}
    property var coverOf: null          // track -> cover url (the shell's getTrackCoverUrl)
    signal upNextUndo()
    signal upNextRemove(string key)
    signal upNextClear()
    signal upNextMove(int from, int to)
    signal upNextPlay(string key)
    signal upNextShuffle()
    signal upNextUnshuffle()
    property bool upUnshuffle: false
    Timer { id: unshuffleTimer; interval: 6000; onTriggered: headerRoot.upUnshuffle = false }
    readonly property bool dropAvailable: notchMode && notchFrame.centerVisible && !isNowPlayingOpen
    property real dropOpen: 0
    property real dropOpenVel: 0
    property real dropGulp: 0
    property real dropGulpVel: 0
    property real dropPinch: 0
    property real dropPinchVel: 0
    property real dropTaste: 0
    property string dropTasteSrc: ""
    // the receipt and the list share one spring; the hint uses dropOpen
    property bool receiptOn: false
    property string receiptText: ""
    property bool receiptLoading: false
    property bool upListOpen: false
    property real upMorph: 0
    property real upMorphVel: 0
    readonly property string upMode: NotchDrop.dragging && dropAvailable ? "hint"
        : upListOpen ? "list" : receiptOn ? "receipt" : ""
    property string upShownMode: ""
    onUpModeChanged: if (upMode !== "") upShownMode = upMode
    readonly property real upPaneH: upPane.implicitHeight
    // the cover landing in the chip: 0 -> 1
    property real dropLand: 1
    property int landFromCount: 0
    property string landCover: ""
    // a playlist or album: once its cover lands, its songs fan out from under it, 0 -> 1
    property real dealOut: 1
    property bool landMany: false
    readonly property bool dropBusy: NotchDrop.dragging || NotchDrop.swallowing || upMode !== ""

    // a drop came in: the shell enqueued it; `oldCount` is how many were waiting before
    property bool receiptCanUndo: true
    property bool receiptClears: false   // the button clears up next instead of undoing a drop
    property string receiptCover: ""
    property string receiptTitle: ""
    property int receiptSerial: 0
    function upNextReceived(cover, oldCount, text, canUndo, title) {
        receiptLoading = false;
        receiptClears = false;
        receiptCanUndo = canUndo !== false;
        receiptText = text;
        receiptCover = cover || "";
        receiptTitle = title || "";
        receiptOn = true;
        receiptSerial++;
        landCover = cover || "";
        landFromCount = oldCount;
        landMany = upNextEntries.length - oldCount >= 2;
        if (liteMode) { dropLand = 1; dealOut = 1; return; }
        dropLand = 0;
        dealOut = landMany ? 0 : 1;
        upLandAnim.restart();
    }
    // a song or playlist picked by hand: up next stayed; say so, with a way to clear it
    function upNextKept(n) {
        if (receiptLoading) return;
        receiptClears = true;
        receiptCanUndo = true;
        receiptText = n === 1 ? I18n.tr("Vẫn còn 1 bài trong Sắp phát", "1 song still in Up next")
                              : I18n.tr("Vẫn còn " + (n > 99 ? "99+" : n) + " bài trong Sắp phát", (n > 99 ? "99+" : n) + " songs still in Up next");
        var head = upNextEntries.length > 0 ? upNextEntries[0].track : null;
        receiptCover = head && coverOf ? (coverOf(head) || "") : "";
        receiptTitle = "";
        receiptOn = true;
        receiptSerial++;
    }
    // a playlist or album: the songs are still being fetched
    function upNextLoading(text) {
        receiptText = text;
        receiptTitle = "";
        receiptCover = "";
        receiptLoading = true;
        receiptOn = true;
        receiptSerial++;
    }
    // nothing went in after all (a fetch failed, an empty playlist): the notch spits it out
    function upNextRejected() {
        receiptOn = false;
        receiptLoading = false;
        if (!liteMode) dropPinchVel = 6;
    }
    // a menu put a song in line: a small gulp, as if it had been dropped
    function upNextNudge() {
        if (liteMode || !dropAvailable) return;
        dropPinchVel = -3;
        dropGulpVel = 4;
    }
    function closeUpNext() { receiptOn = false; upListOpen = false; }
    function toggleUpNextList() {
        receiptOn = false;
        upListOpen = !upListOpen;
        if (upListOpen) { isMoodIslandExpanded = false; sourceMenuOpen = false; }
    }

    // the list closes a moment after the pointer leaves it
    Timer {
        id: upListLeaveTimer
        interval: 1400
        running: headerRoot.upListOpen && !upPane.pointerInside && !upChipHover.hovered
        onTriggered: headerRoot.upListOpen = false
    }
    onUpNextEntriesChanged: if (upNextEntries.length === 0 && upListOpen && !upPane.pointerInside) upListOpen = false
    SequentialAnimation {
        id: upLandAnim
        PauseAnimation { duration: 120 }
        NumberAnimation { target: headerRoot; property: "dropLand"; from: 0; to: 1; duration: 460; easing.type: Easing.OutCubic }
        ScriptAction { script: if (!headerRoot.landMany) headerRoot.dealOut = 1 }
        NumberAnimation { target: headerRoot; property: "dealOut"; to: 1; duration: headerRoot.landMany ? 620 : 0; easing.type: Easing.Linear }
    }

    FrameAnimation {
        running: NotchDrop.dragging || NotchDrop.flying || Math.abs(headerRoot.dropOpen) > 0.0005 || Math.abs(headerRoot.dropOpenVel) > 0.002
                 || Math.abs(headerRoot.dropGulp) > 0.0005 || Math.abs(headerRoot.dropGulpVel) > 0.002
                 || Math.abs(headerRoot.dropPinch) > 0.0005 || Math.abs(headerRoot.dropPinchVel) > 0.002
                 || headerRoot.dropTaste > 0.002
        onTriggered: {
            var dt = Math.min(0.05, Math.max(0, frameTime));
            var hr = headerRoot;
            var on = hr.dropAvailable;
            var target = !on ? 0 : NotchDrop.swallowing ? 1
                : NotchDrop.dragging ? (NotchDrop.hot ? (NotchDrop.verdict.ok ? 1 : 0.55) : NotchDrop.near * 0.45) : 0;
            var s = Frame.springStep(hr.dropOpen, hr.dropOpenVel, target, target > hr.dropOpen ? 0.36 : 0.3, target > hr.dropOpen ? 0.72 : 0.9, dt);
            var g = Frame.springStep(hr.dropGulp, hr.dropGulpVel, 0, 0.36, 0.5, dt);
            var p = Frame.springStep(hr.dropPinch, hr.dropPinchVel, 0, 0.34, 0.42, dt);
            var still = function(v, vel) { return Math.abs(v) <= 0.0005 && Math.abs(vel) <= 0.002; };
            var sDone = Math.abs(s[0] - target) <= 0.0005 && Math.abs(s[1]) <= 0.002;
            hr.dropOpen = sDone ? target : s[0]; hr.dropOpenVel = sDone ? 0 : s[1];
            hr.dropGulp = still(g[0], g[1]) ? 0 : g[0]; hr.dropGulpVel = still(g[0], g[1]) ? 0 : g[1];
            hr.dropPinch = still(p[0], p[1]) ? 0 : p[0]; hr.dropPinchVel = still(p[0], p[1]) ? 0 : p[1];
            var tasting = !hr.liteMode && on && ((NotchDrop.dragging && NotchDrop.hot && NotchDrop.verdict.ok) || NotchDrop.swallowing);
            hr.dropTaste += ((tasting ? 1 : 0) - hr.dropTaste) * (1 - Math.exp(-dt / (tasting ? 0.12 : 0.28)));
            if (!tasting && hr.dropTaste < 0.002) hr.dropTaste = 0;
        }
    }
    FrameAnimation {
        readonly property real target: headerRoot.upMode === "receipt" || headerRoot.upMode === "list" ? 1 : 0
        running: Math.abs(headerRoot.upMorph - target) > 0.0005 || Math.abs(headerRoot.upMorphVel) > 0.002
        onTriggered: {
            var open = target > 0.5;
            var s = Frame.springStep(headerRoot.upMorph, headerRoot.upMorphVel, target,
                                     open ? 0.42 : 0.45, open ? 0.8 : 1.0, frameTime);
            var done = Math.abs(s[0] - target) <= 0.0005 && Math.abs(s[1]) <= 0.002;
            headerRoot.upMorphVel = done ? 0 : s[1];
            headerRoot.upMorph = done ? target : s[0];
            if (done && !open && headerRoot.dropOpen < 0.01) headerRoot.upShownMode = "";
        }
    }

    // the mouth, for NotchDrop and the ghost (window coordinates; the header never moves in the window)
    property point dropOrigin: Qt.point(0, 0)
    Connections {
        target: NotchDrop
        function onDraggingChanged() {
            if (!NotchDrop.dragging) return;
            headerRoot.dropOrigin = headerRoot.mapToItem(null, 0, 0);
            var p = NotchDrop.payload;
            headerRoot.dropTasteSrc = p && p.image ? p.image : "";
            // whatever the notch had open steps aside for the drop
            headerRoot.isMoodIslandExpanded = false;
            headerRoot.sourceMenuOpen = false;
            headerRoot.upListOpen = false;
            headerRoot.receiptOn = false;
            if (headerRoot.searchOpen) headerRoot.closeNotchSearch();
        }
        function onSwallowed() {
            if (headerRoot.liteMode) return;
            headerRoot.dropPinchVel = -5;     // the gulp: in and down, then back a little past
            headerRoot.dropGulpVel = 7;
        }
        function onRefused() { if (!headerRoot.liteMode) headerRoot.dropPinchVel = 6; }
    }
    Binding { target: NotchDrop; property: "notchAvailable"; value: headerRoot.dropAvailable }
    Binding { target: NotchDrop; property: "mouthX"; value: headerRoot.dropOrigin.x + notchFrame.centerMid }
    Binding { target: NotchDrop; property: "mouthTop"; value: headerRoot.dropOrigin.y + Frame.B }
    Binding { target: NotchDrop; property: "mouthBottom"; value: headerRoot.dropOrigin.y + Frame.B + Frame.H + notchFrame.centerExtraHeight }
    Binding { target: NotchDrop; property: "mouthHalfW"; value: notchFrame.centerContentWidth / 2 }
    // Now Playing in notch mode: the center notch swaps the nav icons for the view's mode switcher
    // (artwork / lyrics / up next / sleep), as liner keeps its lyric controls in its notch. Same
    // spring as the mood island so the notch width morphs between the two rows.
    property real npMorph: 0
    property real npMorphVel: 0
    readonly property real npMorphTarget: notchMode && isNowPlayingOpen ? 1 : 0
    FrameAnimation {
        running: Math.abs(headerRoot.npMorph - headerRoot.npMorphTarget) > 0.0005 || Math.abs(headerRoot.npMorphVel) > 0.002
        onTriggered: {
            var open = headerRoot.npMorphTarget > 0.5;
            var s = Frame.springStep(headerRoot.npMorph, headerRoot.npMorphVel, headerRoot.npMorphTarget,
                                     open ? 0.42 : 0.45, open ? 0.8 : 1.0, frameTime);
            var done = Math.abs(s[0] - headerRoot.npMorphTarget) <= 0.0005 && Math.abs(s[1]) <= 0.002;
            headerRoot.npMorphVel = done ? 0 : s[1];
            headerRoot.npMorph = done ? headerRoot.npMorphTarget : s[0];
        }
    }
    // Search in the notch: the nav icons morph into a search row (srchMorph), then the notch
    // grows down to the results (resMorph) once there is something typed. Same springs as above.
    property bool searchOpen: false
    property var localTracks: []
    property string profileName: ""
    property string apiBase: "http://127.0.0.1:17890"
    signal searchPlayRequested(var track)
    signal searchArtistRequested(string nameOrId)
    signal searchSeeAllRequested(string query, bool local)
    function openNotchSearch() {
        if (!notchMode) { searchClicked(); return; }
        isMoodIslandExpanded = false;
        searchOpen = true;
        Qt.callLater(function() { notchSearchBar.focusInput(); });
    }
    function closeNotchSearch() {
        sourceMenuOpen = false;
        searchOpen = false;
        notchSearchBar.blurInput();
        notchNoteBar.blurInput();
        noteMode = false;       // the draft (noteText, noteTrack) stays for next time
        notePicking = false;
    }
    // The 24-hour note, written in the notch instead of a dialog. It rides the search's springs:
    // the row swaps to NotchNoteBar, and picking a song borrows the search row and its results.
    // host is the PostNoteModal that owns posting (its noteSubmitted reaches the shell as before).
    property bool noteMode: false
    property bool notePicking: false
    property var noteTrack: null
    property string noteText: ""
    property var noteHost: null      // the PostNoteModal that posts
    function openNoteComposer(host, currentTrack) {
        if (!notchMode) return false;
        noteHost = host;
        if (host && host.userName) userName = host.userName;
        if (!userAvatar && host && host.userAvatar) userAvatar = host.userAvatar;
        if (!noteText && !noteTrack) noteTrack = currentTrack || null;
        isMoodIslandExpanded = false;
        noteMode = true;
        notePicking = false;
        searchOpen = true;
        Qt.callLater(function() { notchNoteBar.focusInput(); });
        return true;
    }
    function pickNoteSong() {
        notePicking = true;
        Qt.callLater(function() { notchSearchBar.focusInput(); });
    }
    function backToNote() {
        sourceMenuOpen = false;
        notePicking = false;
        notchSearch.clear();
        Qt.callLater(function() { notchNoteBar.focusInput(); });
    }
    function postNote() {
        if (!notchNoteBar.canPost) return;
        var text = notchNoteBar.clean, trk = noteTrack;
        if (noteHost) noteHost.noteSubmitted(text, trk);
        noteText = ""; noteTrack = null;
        notchNoteBar.setText("");
        closeNotchSearch();
        pushToast(I18n.tr("Đã đăng, bạn bè thấy trong 24 giờ", "Posted, friends see it for 24 hours"), "success");
    }
    onNotchModeChanged: if (!notchMode) closeNotchSearch()
    property bool sourceMenuOpen: false
    readonly property Item notchSearchCtl: notchSearch
    readonly property real searchRowW: Math.max(260, Math.min(520, width - 380))
    readonly property real resultsW: Math.max(340, Math.min(760, width - 300))
    readonly property real resultsH: notchSearch.implicitHeight
    property real srchMorph: 0
    property real srchMorphVel: 0
    FrameAnimation {
        readonly property real target: headerRoot.searchOpen ? 1 : 0
        running: Math.abs(headerRoot.srchMorph - target) > 0.0005 || Math.abs(headerRoot.srchMorphVel) > 0.002
        onTriggered: {
            var open = target > 0.5;
            var s = Frame.springStep(headerRoot.srchMorph, headerRoot.srchMorphVel, target,
                                     open ? 0.42 : 0.45, open ? 0.8 : 1.0, frameTime);
            var done = Math.abs(s[0] - target) <= 0.0005 && Math.abs(s[1]) <= 0.002;
            headerRoot.srchMorphVel = done ? 0 : s[1];
            headerRoot.srchMorph = done ? target : s[0];
        }
    }
    property real resMorph: 0
    property real resMorphVel: 0
    FrameAnimation {
        // the source list takes the notch's chin while it is open; the results come back after a pick
        readonly property real target: headerRoot.searchOpen && notchSearch.hasQuery && !headerRoot.sourceMenuOpen ? 1 : 0
        running: Math.abs(headerRoot.resMorph - target) > 0.0005 || Math.abs(headerRoot.resMorphVel) > 0.002
        onTriggered: {
            var open = target > 0.5;
            var s = Frame.springStep(headerRoot.resMorph, headerRoot.resMorphVel, target,
                                     open ? 0.42 : 0.45, open ? 0.8 : 1.0, frameTime);
            var done = Math.abs(s[0] - target) <= 0.0005 && Math.abs(s[1]) <= 0.002;
            headerRoot.resMorphVel = done ? 0 : s[1];
            headerRoot.resMorph = done ? target : s[0];
        }
    }
    // The source list grows the notch down under the search row, the same way the results do
    readonly property real menuH: sourceMenu.implicitHeight
    property real menuMorph: 0
    property real menuMorphVel: 0
    FrameAnimation {
        readonly property real target: headerRoot.searchOpen && headerRoot.sourceMenuOpen ? 1 : 0
        running: Math.abs(headerRoot.menuMorph - target) > 0.0005 || Math.abs(headerRoot.menuMorphVel) > 0.002
        onTriggered: {
            var open = target > 0.5;
            var s = Frame.springStep(headerRoot.menuMorph, headerRoot.menuMorphVel, target,
                                     open ? 0.42 : 0.45, open ? 0.8 : 1.0, frameTime);
            var done = Math.abs(s[0] - target) <= 0.0005 && Math.abs(s[1]) <= 0.002;
            headerRoot.menuMorphVel = done ? 0 : s[1];
            headerRoot.menuMorph = done ? target : s[0];
        }
    }
    // the switcher row's width, eased when it grows or shrinks in place (lyrics controls come and go)
    // Springs like the notch itself: grows with a small bounce (0.42, 0.8), shrinks a touch slower
    // and without one (0.44, 1.0). The host clips to it, so the new controls are uncovered as the
    // notch widens instead of popping in at full width.
    readonly property real npRowTarget: npNotchHost.childrenRect.width
    property real npRowW: 0
    property real npRowVel: 0
    FrameAnimation {
        running: Math.abs(headerRoot.npRowW - headerRoot.npRowTarget) > 0.25 || Math.abs(headerRoot.npRowVel) > 0.5
        onTriggered: {
            // while the nav icons and the switcher swap, npMorph already carries the width
            if (headerRoot.npMorph < 0.99) { headerRoot.npRowW = headerRoot.npRowTarget; headerRoot.npRowVel = 0; return; }
            var grow = headerRoot.npRowTarget > headerRoot.npRowW;
            var s = Frame.springStep(headerRoot.npRowW, headerRoot.npRowVel, headerRoot.npRowTarget,
                                     grow ? 0.42 : 0.44, grow ? 0.8 : 1.0, frameTime);
            var done = Math.abs(s[0] - headerRoot.npRowTarget) <= 0.25 && Math.abs(s[1]) <= 0.5;
            headerRoot.npRowVel = done ? 0 : s[1];
            headerRoot.npRowW = done ? headerRoot.npRowTarget : s[0];
        }
    }
    // the mood label's slot in the nav row (0 when hidden), on the same springs as npRowW
    readonly property real moodSlotTarget: notchMode && moodShown ? moodNotchTxt.implicitWidth + 24 + 8 + navGap : 0
    readonly property real navGap: notchMode ? 6 : 0
    property real moodSlotW: 0
    Component.onCompleted: moodSlotW = moodSlotTarget   // start settled, no spring on launch
    property real moodSlotVel: 0
    FrameAnimation {
        running: Math.abs(headerRoot.moodSlotW - headerRoot.moodSlotTarget) > 0.25 || Math.abs(headerRoot.moodSlotVel) > 0.5
        onTriggered: {
            var grow = headerRoot.moodSlotTarget > headerRoot.moodSlotW;
            var s = Frame.springStep(headerRoot.moodSlotW, headerRoot.moodSlotVel, headerRoot.moodSlotTarget,
                                     grow ? 0.42 : 0.44, grow ? 0.8 : 1.0, frameTime);
            var done = Math.abs(s[0] - headerRoot.moodSlotTarget) <= 0.25 && Math.abs(s[1]) <= 0.5;
            headerRoot.moodSlotVel = done ? 0 : s[1];
            headerRoot.moodSlotW = done ? headerRoot.moodSlotTarget : Math.max(0, s[0]);
        }
    }
    // where the Now Playing view parents its mode switcher while in notch mode
    readonly property Item nowPlayingNotchHost: notchMode ? npNotchHost : null
    signal collapseRequested()

    property string currentTab: "all"
    property string currentView: "home"
    property string searchMode: currentView === "library" ? "offline" : "online"
    property var suggestions: []
    property bool isSearching: false
    property bool canGoBack: currentView !== "home"
    property bool isSidebarVisible: false
    property bool isMaximized: false
    property color accentColor: (typeof win !== "undefined" && win.accentColor) ? win.accentColor : Theme.accent
    property Item backgroundSourceItem: null
    property string searchText: ""

    function fillSearchText(val) {
        searchText = val;
    }

    function setSearchText(val) {
        searchText = val;
        suggestions = [];
    }

    signal tabSelected(string tab)
    signal searchRequested(string query, string mode)
    signal searchSubmitted(string query, string mode)
    signal searchClicked()
    signal backRequested()
    signal forwardRequested()
    signal downloadPopoverRequested()
    signal toggleSidebarRequested()
    signal minimizeWindowRequested()
    signal maximizeWindowRequested()
    signal closeWindowRequested()
    signal homeClicked()
    signal libraryClicked()
    signal settingsClicked()
    signal profileClicked()
    signal mixtapeRequested()
    signal mixtapeFirstRunDismissed()
    property int mixtapeNewCount: 0
    property color mixtapeLeadColor: "#deb06c"
    // the newest unopened tape's own render (from the downloaded room pack); "" = the bundled blank
    property int mixtapeLeadArt: -1
    property string mixtapeLeadSender: ""
    property string mixtapeArtSource: ""
    property bool mixtapeFirstRun: false
    property bool notchMixtapePeekEnabled: true
    readonly property Item profileButton: profileBtn
    // the welcome card has just landed in the avatar
    function pulseProfile() { landAnim.restart(); }
    // average progress of running downloads (0..1), -1 when none: drives the download bubble
    readonly property real downloadProgress: {
        if (typeof downloadManager === "undefined" || !downloadManager) return -1;
        var _rev = downloadManager.revision;
        return Act.downloadProgress(downloadManager.downloadTasks);
    }
    property string userAvatar: ""
    property string userName: ""
    // Now Playing covers the feed, so the mood island has nothing to filter there
    property bool isNowPlayingOpen: false
    // centered: xPos is the middle of the center notch (the panel hangs from it), else the bell
    signal notificationsClicked(real xPos, real yPos, bool centered)
    function openNotifications() {
        var pt = notificationBtn.mapToItem(headerRoot, notificationBtn.width / 2, notificationBtn.height);
        if (headerRoot.notchMode)
            headerRoot.notificationsClicked(notchFrame.centerMid, pt.y, true);
        else
            headerRoot.notificationsClicked(pt.x, pt.y, false);
    }
    readonly property bool navMotion: notchMode && !liteMode && visible && navCluster.enabled
    property real navDip: 0
    NumberAnimation { id: dip; target: headerRoot; property: "navDip"; from: 2; to: 0; duration: 340; easing.type: Easing.OutCubic }

    // Draw at double resolution so the slim strokes stay smooth at fractional scaling.
    component NavGlyph: Item {
        id: glyph
        required property string kind
        required property MouseArea button
        readonly property bool hovered: button.containsMouse
        // A press can recur while hover stays true, including during the return stroke.
        property real phase: 1
        NumberAnimation {
            id: gesture
            target: glyph
            property: "phase"
            from: 0; to: 1
            duration: glyph.kind === "search" ? 220 : 400
        }
        Connections {
            target: glyph.button
            function onPressedChanged() {
                if (glyph.button.pressed && glyph.visible && headerRoot.navMotion)
                    gesture.restart()
            }
        }
        onPhaseChanged: art.requestPaint()
        property bool selected: false
        property bool checked: false
        property real amount: -1
        property real slide: hovered && headerRoot.navMotion ? 1 : 0
        Behavior on slide { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
        anchors.centerIn: parent
        width: 19
        height: 19
        opacity: hovered || selected || checked ? 1 : 0.82
        Behavior on opacity { NumberAnimation { duration: 110 } }
        Canvas {
            id: art
            width: 38; height: 38
            anchors.centerIn: parent
            scale: 0.5
            property color ink: headerRoot.accentColor
            onInkChanged: requestPaint()
            onPaint: {
                const c = getContext("2d")
                c.reset()
                c.scale(width / 24, height / 24)
                c.lineWidth = 2
                c.lineCap = "round"
                c.lineJoin = "round"
                c.strokeStyle = ink
                function line(x,y,u,v) {
                    c.beginPath(); c.moveTo(x,y); c.lineTo(u,v); c.stroke()
                }
                function arc(x,y,r,a,b) {
                    c.beginPath(); c.arc(x,y,r,a,b); c.stroke()
                }
                const s = glyph.slide
                const pi = Math.PI
                const t = glyph.phase
                const beat = Math.sin(pi * t)
                switch (glyph.kind) {
                case "search":
                    arc(10,10,7+s-beat,0,2*pi)
                    if (beat > 0.01) arc(10,10,4,pi*(1+t),pi*(1+t+0.5*beat))
                    line(15,15,21,21)
                    break
                case "record":
                    c.translate(-s + beat,0)
                    c.roundedRect(2,3,13,18,2,2)
                    c.stroke()
                    arc(8.5,12,2.6,0,2*pi)
                    const center = 14 + 3*s - 3*beat
                    const angle = Math.acos((15-center) / 7)
                    arc(center,12,7,-angle,angle)
                    if (beat > 0.01) arc(8.5,12,4.7,2*pi*t,2*pi*t+beat*1.6)
                    break
                case "settings":
                    for (let i=0; i<3; ++i) {
                        const wave = Math.sin(pi * Math.max(0, Math.min(1, (t-i*0.12)/0.76)))
                        const pos = s + (0.5-s)*2*wave
                        const x = i === 1 ? 16-8*pos : 8+8*pos
                        const y = 5+i*7
                        line(2,y,x-2.5,y); line(x+2.5,y,22,y)
                        arc(x,y,2.5,0,2*pi)
                    }
                    break
                case "bell":
                    c.translate(12,3)
                    c.rotate(0.34 * Math.sin(4*pi*t) * (1-t))
                    c.translate(-12,-3)
                    c.beginPath()
                    c.moveTo(4,17); c.quadraticCurveTo(6,14,6,10)
                    c.bezierCurveTo(6,1,18,1,18,10)
                    c.quadraticCurveTo(18,14,20,17); c.closePath(); c.stroke()
                    line(12,2,12,3)
                    arc(12,18.5,2.5,0.25*pi,0.75*pi)
                    break
                case "download":
                    if (glyph.checked) {
                        line(4,12,10,18-3*beat); line(10,18-3*beat,21,6)
                    } else {
                        // The tray is also the only progress bar. Flex it on impact.
                        const drop = Math.sin(2*pi*t) * (1-t)
                        const tip = 15 + s + 5*drop
                        line(12,3+s+7*drop,12,tip)
                        line(6,tip-6,12,tip); line(12,tip,18,tip-6)
                        const tray = 20 + 2*Math.max(0,drop)
                        if (glyph.amount >= 0) c.globalAlpha = 0.3
                        line(3,tray,21,tray)
                        c.globalAlpha = 1
                        if (glyph.amount > 0) line(3,tray,3+18*glyph.amount,tray)
                    }
                }
            }
        }
        onSlideChanged: art.requestPaint()
        onCheckedChanged: art.requestPaint()
        onAmountChanged: art.requestPaint()
    }

    property int unreadNotificationsCount: 0

    // Mood Bar Integration in Top Header
    property var moods: []
    property string selectedMood: "All"
    property bool isMoodIslandExpanded: false
    signal moodSelected(string title, string params)
    // true when the open mood island's span reaches over this header item (with a small gap);
    // positions only change with the window width, which re-runs this through the island's width
    function moodCovers(item) {
        if (notchMode || !isMoodIslandExpanded || !dynamicMoodIsland.visible || !item) return false;
        var left = (headerRoot.width - dynamicMoodIsland.expandedTargetWidth) / 2 - 10;
        var right = item.mapToItem(headerRoot, item.width, 0).x;
        return right > left;
    }

    function formatMoodTitle(title) {
        return I18n.formatMoodChipTitle(title);
    }

    readonly property var activeMoodList: (headerRoot.moods && headerRoot.moods.length > 0) ? headerRoot.moods : [
        { "title": "All", "params": "" },
        { "title": "Relax", "params": "ggM8SgQIBxADSgQIBRABSgQICRABSgQIChABSgQIDRABSgQIDhABSgQIAxABSgQICBABSgQIBhABSgQIBBAB" },
        { "title": "Sleep", "params": "ggM8SgQIBxABSgQIBRADSgQICRABSgQIChABSgQIDRABSgQIDhABSgQIAxABSgQICBABSgQIBhABSgQIBBAB" },
        { "title": "Energize", "params": "ggM8SgQIBxABSgQIBRABSgQICRADSgQIChABSgQIDRABSgQIDhABSgQIAxABSgQICBABSgQIBhABSgQIBBAB" },
        { "title": "Sad", "params": "ggM8SgQIBxABSgQIBRABSgQICRABSgQIChADSgQIDRABSgQIDhABSgQIAxABSgQICBABSgQIBhABSgQIBBAB" },
        { "title": "Romance", "params": "ggM8SgQIBxABSgQIBRABSgQICRABSgQIChABSgQIDRADSgQIDhABSgQIAxABSgQICBABSgQIBhABSgQIBBAB" },
        { "title": "Party", "params": "ggM8SgQIBxABSgQIBRABSgQICRABSgQIChABSgQIDRABSgQIDhADSgQIAxABSgQICBABSgQIBhABSgQIBBAB" },
        { "title": "Commute", "params": "ggM8SgQIBxABSgQIBRABSgQICRABSgQIChABSgQIDRABSgQIDhABSgQIAxADSgQICBABSgQIBhABSgQIBBAB" },
        { "title": "Feel good", "params": "ggM8SgQIBxABSgQIBRABSgQICRABSgQIChABSgQIDRABSgQIDhABSgQIAxABSgQICBADSgQIBhABSgQIBBAB" },
        { "title": "Focus", "params": "ggM8SgQIBxABSgQIBRABSgQICRABSgQIChABSgQIDRABSgQIDhABSgQIAxABSgQICBABSgQIBhADSgQIBBAB" },
        { "title": "Workout", "params": "ggM8SgQIBxABSgQIBRABSgQICRABSgQIChABSgQIDRABSgQIDhABSgQIAxABSgQICBABSgQIBhABSgQIBBAD" }
    ]

    onCurrentViewChanged: {
        isMoodIslandExpanded = false;
        searchMode = (currentView === "library" ? "offline" : "online");
        suggestions = [];
        if (currentView !== "search" && (!searchText || searchText.trim() === "")) {
            isSearching = false;
        }
    }

    // Open mood notch glass: the window's own backdrop (wallpaper / cover, the source the player bar's
    // liquid glass samples) cropped behind the notch, blurred and cut to the notch shape, so the open
    // island is frosted glass instead of flat black and the page text under it is gone. Under the
    // frame (z -2), whose band fill and tint darken it for the chips. Built only while it is open.
    Item {
        id: notchGlass
        z: -2
        readonly property bool active: headerRoot.notchMode && headerRoot.backgroundSourceItem !== null
                                       && headerRoot.islandMorph > 0.001 && notchFrame.centerVisible
        visible: active
        opacity: Math.min(1, Math.max(0, headerRoot.islandMorph * 1.5))
        width: headerRoot.width
        height: notchFrame.band + Frame.H + Math.max(headerRoot.moodRowH, headerRoot.actRowH, headerRoot.resultsH, headerRoot.menuH, headerRoot.lyrStripH, headerRoot.upPaneH, 38) + 6 + 12

        readonly property point cropPos: {
            var _dep = headerRoot.x + headerRoot.y + headerRoot.width + headerRoot.height;
            return headerRoot.backgroundSourceItem ? headerRoot.mapToItem(headerRoot.backgroundSourceItem, 0, 0) : Qt.point(0, 0);
        }

        Loader {
            anchors.fill: parent
            active: notchGlass.active
            sourceComponent: Item {
                ShaderEffectSource {
                    id: notchCrop
                    sourceItem: headerRoot.backgroundSourceItem
                    sourceRect: Qt.rect(notchGlass.cropPos.x, notchGlass.cropPos.y, notchGlass.width, notchGlass.height)
                    width: notchGlass.width; height: notchGlass.height
                    visible: false
                    live: true
                    smooth: true
                }
                Item {
                    id: notchGlassMask
                    width: notchGlass.width; height: notchGlass.height
                    visible: false
                    layer.enabled: true
                    Shape {
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            fillColor: "white"
                            strokeWidth: -1
                            PathSvg { path: Frame.centerNotchPath(Math.round(notchFrame.width), notchFrame.leftContentWidth, notchFrame.centerContentWidth,
                                                                  notchFrame.rightContentWidth, notchFrame.centerExtraHeight, notchFrame.centerBottomRadius) }
                        }
                    }
                }
                MultiEffect {
                    width: notchGlass.width; height: notchGlass.height
                    source: notchCrop
                    blurEnabled: true
                    blur: 1.0
                    blurMax: Theme.blurAtmosphere
                    saturation: 1.55
                    brightness: -0.08
                    maskEnabled: true
                    maskSource: notchGlassMask
                    // soft mask: glass coverage follows the shape's antialiased edge exactly like the
                    // smoke's does. The default hard mask counted every edge pixel as full glass, a
                    // 1px ring brighter than the smoked inside: a light blue line along the bottom
                    // while the notch moved between pixels.
                    // MultiEffect maps mask alpha through smoothstep(2*min - 1, 2*min, a) when spread is 1:
                    // min 0.5 gives smoothstep(0, 1, a), i.e. the edge's own coverage (min 0 would show
                    // the whole crop rectangle)
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                    autoPaddingEnabled: false
                }
                // the smoke is part of the glass and fades in with it: a tint that ramped up on its own
                // let the freshly revealed bottom of the notch show the bright blur for a few frames
                Shape {
                    width: notchGlass.width; height: notchGlass.height
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: Qt.rgba(0, 0, 0, 0.5)
                        strokeWidth: -1
                        PathSvg { path: Frame.centerNotchPath(Math.round(notchFrame.width), notchFrame.leftContentWidth, notchFrame.centerContentWidth,
                                                              notchFrame.rightContentWidth, notchFrame.centerExtraHeight, notchFrame.centerBottomRadius) }
                    }
                }
            }
        }
    }

    // Frame + notches, under this header's buttons but over the page (the header stacks above it)
    WindowFrameNotches {
        id: notchFrame
        z: -1
        x: 0; y: 0
        width: headerRoot.width
        height: headerRoot.frameHeight
        visible: headerRoot.notchMode && height > 0
        leftExtraHeight: headerRoot.notchMode ? 6 : 0
        // the Nutsty mark (home) always, then the collapse chevron while Now Playing is open
        leftContentWidth: headerRoot.notchMode
            ? logoNotchBtn.width + (collapseNotchBtn.shown ? 1 + headerRoot.navBox : 0) + 6 : 0
        // one morph progress drives width, depth and tint together, so the island grows as one shape
        // the closed row: nav icons, or the Now Playing mode switcher, morphing between the two
        readonly property real navRowW: navCluster.implicitWidth + 8
            + (Math.max(headerRoot.npRowW, 1) - navCluster.implicitWidth) * Math.min(1, Math.max(0, headerRoot.npMorph))
        // ... or the search row
        readonly property real closedW: navRowW + (headerRoot.searchRowW + 8 - navRowW) * headerRoot.srchMorph
        readonly property real openW: Math.max(navCluster.implicitWidth, dynamicMoodIsland.expandedTargetWidth) + 8
        // an activity only ever widens the notch (a short toast keeps the row's width)
        readonly property real actW: Math.max(closedW, activityRow.implicitWidth + 8)
        // the bass coming back bursts the notch out sideways (NotchBassPulse.swell), 12 px each side
        centerContentWidth: 24 * notchBass.swell + 22 * headerRoot.dropPinch
            - navCluster.implicitWidth * 0.05 * headerRoot.sleepDrowsy * Math.max(0, 1 - headerRoot.islandMorph)
            + closedW + Math.max((openW - closedW) * headerRoot.moodMorph, (actW - closedW) * headerRoot.actMorph,
                                 (Math.max(closedW, headerRoot.resultsW + 8) - closedW) * headerRoot.resMorph,
                                 (Math.max(closedW, upPane.hintW + 8) - closedW + 40) * Math.max(0, headerRoot.dropOpen),
                                 (Math.max(closedW, upPane.implicitWidth + 8) - closedW) * headerRoot.upMorph)
        // whole pixels: a bottom edge between pixel rows smears into a soft bright line while it moves
        centerExtraHeight: Math.round(Math.max((headerRoot.moodRowH + 6) * Math.max(0, headerRoot.moodMorph),
                                               (headerRoot.actRowH + 4) * Math.max(0, headerRoot.actMorph),
                                               (headerRoot.resultsH + 2) * Math.max(0, headerRoot.resMorph),
                                               (headerRoot.menuH + 2) * Math.max(0, headerRoot.menuMorph),
                                               (headerRoot.lyrStripH + 4) * Math.max(0, headerRoot.lyrMorph),
                                               38 * Math.max(0, headerRoot.dropOpen),
                                               (headerRoot.upPaneH + 2) * Math.max(0, headerRoot.upMorph)))
            + notchBass.depth + headerRoot.navDip + Math.round(8 * Math.max(0, headerRoot.dropGulp))
        // with the glass the smoke lives in the glass layer (glass + 0.5 smoke + fill 0.35 ~ 0.68 dark);
        // without a backdrop source it falls back to a near solid black island
        centerTint: notchGlass.active ? 0 : 0.92 * Math.min(1, Math.max(0, headerRoot.islandMorph))
        // bottom corners round out as it opens (boring.notch: 14 -> 24)
        centerBottomRadius: Frame.BR + 7 * Math.min(1, Math.max(0, headerRoot.islandMorph))
        rimGlow: notchBass.rimGlow
        rimProgress: notchBass.rimProgress
        glowColor: headerRoot.accentColor
        rightContentWidth: headerRoot.navBox * 2 + 2 + 8
        // windowed: concentric with the 24px window corner; maximized: liner's 12px
        cornerRadius: headerRoot.isMaximized ? 12 : 24 - band
    }

    // The Mixtape slot. The center notch is the tape deck's slot: rest the pointer on its lower edge
    // and a real cassette (the Blender render from the Mixtape room) slides down out of it, label
    // facing you, its lower half showing; click it to open the shelf, or pull it the rest of the way
    // out. Nothing shows at rest (a sliver read as a stray black line under the notch). The
    // tape comes out by itself once: on a launch before the shelf has ever been opened, and when a
    // friend's tape arrives (that very tape, when the room's pictures are downloaded; the bundled
    // Nutsty blank before); if the notch is busy then, it waits until the notch is free. A waiting
    // tape stays further out, its sender written beside it, until the shelf is opened. It goes back
    // in whenever the notch opens.
    Item {
        id: mixtapeLip
        readonly property bool hasGift: headerRoot.mixtapeNewCount > 0
        readonly property bool busy: headerRoot.islandMorph > 0.02 || headerRoot.isMoodIslandExpanded || headerRoot.searchOpen
                                     || headerRoot.upListOpen || headerRoot.isNowPlayingOpen
        readonly property bool wanted: headerRoot.notchMixtapePeekEnabled && headerRoot.notchMode && notchFrame.centerVisible && !busy
        // the pointer is over the slot or the tape; leaving only counts after a short hold, so a hand
        // resting on the tape's moving edge never flips it in and out
        readonly property bool hotRaw: slotHover.hovered || tapeHover.hovered || pullDrag.active
        readonly property bool hot: hotRaw || leaveHold.running
        onHotRawChanged: if (!hotRaw) leaveHold.restart(); else leaveHold.stop()
        Timer { id: leaveHold; interval: 180 }
        property bool ejecting: false
        property real pullY: 0

        // the renders are 1112 x 712 with the shell at x 61..1043, y 49..630 and the room's desk shadow
        // under it; only the shell is used here (sourceClipRect), with a soft shadow of its own
        readonly property rect shellRect: Qt.rect(61, 49, 983, 582)
        readonly property real artW: 96
        readonly property real artH: Math.round(582 * artW / 983)
        // how much of the shell shows below the notch: the head, the label foot and both reels on
        // hover, the foot and its colour band while a tape waits, nothing otherwise
        readonly property real outFull: 40
        readonly property real outPeek: 16
        readonly property real outRest: 0
        // the slant: steeper as it comes out, a little more while being pulled
        readonly property real tilt: -6 - 3 * Math.min(1, out / outFull) - Math.min(4, pull * 0.12)
        readonly property real target: !wanted ? 0
            : (hot || ejecting) ? outFull
            : hasGift ? outPeek : outRest
        // a spring, not a fixed tween: it keeps its speed when a quick hover turns it round
        // (a restarted OutBack first steps backwards, so in-out hovers stalled)
        property real springOut: target
        Behavior on springOut {
            enabled: !headerRoot.liteMode
            SpringAnimation { spring: 3.2; damping: 0.42; epsilon: 0.05 }
        }
        // the pull follows the hand frame by frame with some resistance (no animation: anything
        // retargeted every frame never gets going), and springs back once let go
        readonly property real pull: Math.max(0, pullY)
        readonly property real out: springOut + Math.min(16, pull * 0.5)
        function releasePull() {
            if (pullY >= 22) headerRoot.mixtapeRequested();
            if (headerRoot.liteMode) pullY = 0; else pullBack.restart();
        }
        SpringAnimation {
            id: pullBack
            target: mixtapeLip; property: "pullY"; to: 0
            spring: 4; damping: 0.35; epsilon: 0.1
        }

        x: Math.round(notchFrame.centerMid - artW / 2)
        // starts just under the notch's lower hairline, so the tape reads as coming out of the slot
        y: Frame.B + Frame.H + notchFrame.centerExtraHeight + 1
        width: artW
        height: artH
        z: 18
        visible: headerRoot.notchMixtapePeekEnabled && headerRoot.notchMode && notchFrame.centerVisible

        // the trigger: a band along the notch's lower edge, and whatever of the tape is out
        Item {
            id: slotZone
            x: 0; y: -8
            width: parent.width
            // a fixed band: as tall as the tape at full reach once the hand is in, the slot edge before;
            // following the moving tape made the band slide out from under a still pointer
            height: 8 + (mixtapeLip.hot ? mixtapeLip.outFull + 12 : Math.max(10, mixtapeLip.springOut))
            enabled: mixtapeLip.wanted
            HoverHandler { id: slotHover }
        }

        // the window onto the tape below the slot: cut off at the notch edge only, with room at the
        // sides and below for the shadow
        Item {
            id: tapeWindow
            readonly property real pad: 18
            x: -pad
            width: parent.width + 2 * pad
            height: mixtapeLip.artH + pad
            clip: true
            opacity: headerRoot.liteMode ? (mixtapeLip.out > 0.5 ? 1 : 0) : 1
            Image {
                id: tapeArt
                property bool artFailed: false
                readonly property bool fromPack: headerRoot.mixtapeArtSource !== "" && !artFailed
                x: tapeWindow.pad
                // the shell's foot leads out of the slot: `out` px of it hang below the notch,
                // turned on the slot so it comes out at a slant, like a tape half pulled from a deck
                y: Math.round(mixtapeLip.out - mixtapeLip.artH)
                rotation: mixtapeLip.tilt
                transformOrigin: Item.Bottom
                antialiasing: true
                width: mixtapeLip.artW
                height: mixtapeLip.artH
                source: fromPack ? headerRoot.mixtapeArtSource : Qt.resolvedUrl("../assets/mixtape/notch-blank-tape.webp")
                // a friend's render comes whole (1112 wide here): keep only the shell
                sourceSize.width: fromPack ? 1112 * 0.25 : 240
                sourceClipRect: fromPack ? Qt.rect(mixtapeLip.shellRect.x * 0.25, mixtapeLip.shellRect.y * 0.25,
                                                   mixtapeLip.shellRect.width * 0.25, mixtapeLip.shellRect.height * 0.25)
                                         : Qt.rect(0, 0, 0, 0)
                onStatusChanged: if (status === Image.Error && fromPack) artFailed = true
                asynchronous: true
                smooth: true
                mipmap: true
                visible: mixtapeLip.out > 0.5 && status === Image.Ready
                layer.enabled: !headerRoot.liteMode && visible
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: "#000000"
                    shadowOpacity: 0.6
                    shadowBlur: 0.55
                    shadowVerticalOffset: 4
                    shadowHorizontalOffset: 1
                }
                HoverHandler { id: tapeHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: headerRoot.mixtapeRequested() }
                DragHandler {
                    id: pullDrag
                    target: null
                    xAxis.enabled: false
                    onActiveTranslationChanged: if (active) mixtapeLip.pullY = Math.max(0, activeTranslation.y)
                    onActiveChanged: {
                        if (active) pullBack.stop();
                        else mixtapeLip.releasePull();
                    }
                }
                Accessible.role: Accessible.Button
                Accessible.name: I18n.tr("Mở kệ băng Mixtape", "Open the Mixtape shelf")
            }
            // the black shell keeps its edge on a dark wallpaper: the usual cover hairline
            Rectangle {
                x: tapeArt.x; y: tapeArt.y
                width: tapeArt.width; height: tapeArt.height
                rotation: tapeArt.rotation
                transformOrigin: Item.Bottom
                antialiasing: true
                visible: tapeArt.visible
                radius: 3
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, mixtapeLip.hot ? 0.18 : 0.09)
            }
        }

        // a handwritten note floating beside the tape while it is out: who sent it when a friend's
        // tape waits, otherwise what the slot is. Bad Script is bundled (the room's copy comes later)
        FontLoader { id: lipHand; source: Qt.resolvedUrl("../assets/fonts/BadScript-Regular.ttf") }
        Text {
            id: lipNote
            readonly property real t: Math.max(0, Math.min(1, (mixtapeLip.out - mixtapeLip.outPeek - 6) / (mixtapeLip.outFull - mixtapeLip.outPeek - 6)))
            x: mixtapeLip.artW + 8 + (1 - t) * -10
            y: 4 + t * 6
            rotation: -4
            transformOrigin: Item.Left
            // a waiting gift keeps its sender written beside it; otherwise the note comes with the hover
            readonly property bool giftShown: mixtapeLip.hasGift && mixtapeLip.wanted && mixtapeLip.out >= mixtapeLip.outPeek - 1
            opacity: giftShown ? 1 : headerRoot.liteMode ? (mixtapeLip.out >= mixtapeLip.outFull - 1 ? 1 : 0) : t
            visible: opacity > 0.01
            text: {
                var n = headerRoot.mixtapeNewCount;
                if (n > 1) return I18n.tr(n + " cuộn băng mới cho bạn", n + " new tapes for you");
                if (n === 1 && headerRoot.mixtapeLeadSender !== "")
                    return I18n.tr(headerRoot.mixtapeLeadSender + " gửi bạn một cuộn", "a tape from " + headerRoot.mixtapeLeadSender);
                if (n === 1) return I18n.tr("Có cuộn băng mới cho bạn", "A new tape for you");
                if (headerRoot.mixtapeFirstRun) return I18n.tr("Thu băng tặng bạn bè", "Make a tape for a friend");
                return I18n.tr("Kệ băng của bạn", "Your tape shelf");
            }
            font.family: lipHand.status === FontLoader.Ready ? lipHand.name : "Bad Script"
            font.pixelSize: 17
            color: Qt.lighter(headerRoot.accentColor, 1.15)
            // legible over any page: a soft dark halo, never a white one
            layer.enabled: !headerRoot.liteMode && visible
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#000000"
                shadowOpacity: 0.85
                shadowBlur: 0.6
                shadowVerticalOffset: 1
            }
        }

        // the one-time eject: a launch before the shelf has ever been opened, or a new tape arriving
        property int seenCount: 0
        Timer {
            id: ejectHold
            interval: 2600
            onTriggered: mixtapeLip.ejecting = false
        }
        Timer {
            id: ejectDelay
            interval: 1400
            onTriggered: { mixtapeLip.ejecting = true; ejectHold.restart(); }
        }
        // asked while the notch is busy (open, searching, morphing): keep it until the notch is free
        property bool ejectPending: false
        function eject() {
            if (!headerRoot.notchMixtapePeekEnabled) { ejectPending = false; ejecting = false; return; }
            if (wanted) { ejectPending = false; ejectDelay.restart(); }
            else ejectPending = true;
        }
        onWantedChanged: if (wanted && ejectPending) eject()
        Connections {
            target: headerRoot
            function onNotchMixtapePeekEnabledChanged() {
                if (!headerRoot.notchMixtapePeekEnabled) {
                    ejectDelay.stop();
                    ejectHold.stop();
                    mixtapeLip.ejectPending = false;
                    mixtapeLip.ejecting = false;
                    mixtapeLip.pullY = 0;
                }
            }
            function onMixtapeFirstRunChanged() { if (headerRoot.mixtapeFirstRun) mixtapeLip.eject(); }
            function onMixtapeNewCountChanged() {
                if (headerRoot.mixtapeNewCount > mixtapeLip.seenCount) mixtapeLip.eject();
                mixtapeLip.seenCount = headerRoot.mixtapeNewCount;
            }
        }
        Component.onCompleted: {
            seenCount = headerRoot.mixtapeNewCount;
            if (headerRoot.mixtapeFirstRun || headerRoot.mixtapeNewCount > 0) eject();
        }
    }

    // The top band and the gaps between notches still move the window and restore it on double click
    MouseArea {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: headerRoot.notchMode ? notchFrame.band + notchFrame.contentHeight + 4 : parent.height
        z: -1
        onPressed: {
            if (headerRoot.isMoodIslandExpanded) headerRoot.isMoodIslandExpanded = false;
            if (typeof win !== "undefined" && win && typeof win.startSystemMove === "function") win.startSystemMove();
        }
        onDoubleClicked: headerRoot.maximizeWindowRequested()
    }

    // The left notch shows the selected app icon on the Home button.
    Rectangle {
        id: logoNotchBtn
        visible: headerRoot.notchMode
        x: notchFrame.leftContentX + 1
        // liner-sized mark: the left notch hangs 6px deeper than the others to hold it
        y: notchFrame.band
        width: 36; height: 35
        radius: 8
        color: logoH.hovered ? Qt.rgba(headerRoot.accentColor.r, headerRoot.accentColor.g, headerRoot.accentColor.b, 0.22) : "transparent"
        Behavior on color { ColorAnimation { duration: 140 } }
        HoverHandler { id: logoH }
        ToolTip.visible: logoH.hovered
        ToolTip.text: I18n.tr("Trang chủ", "Home")
        ToolTip.delay: 400
        Item {
            anchors.centerIn: parent
            width: 32; height: 32
            opacity: logoH.hovered || (headerRoot.currentView === "home" && !headerRoot.isNowPlayingOpen) ? 1.0 : 0.8
            scale: logoMouse.pressed ? 0.9 : (logoH.hovered ? 1.06 : 1.0)
            Behavior on opacity { NumberAnimation { duration: 140 } }
            Behavior on scale { NumberAnimation { duration: 120 } }

            AppIcon {
                anchors.centerIn: parent
                visible: chosenHomeIcon.status !== Image.Ready
                source: "../assets/icons/nutsty-outline-symbolic.svg"
                iconSize: 32
                color: "#ffffff"
            }

            Image {
                id: chosenHomeIcon
                anchors.fill: parent
                visible: status === Image.Ready
                source: headerRoot.appIconCustomSource || (headerRoot.appIconChoice === "default"
                        ? "" : "../assets/app-icons/" + headerRoot.appIconChoice.split("@")[0] + ".png")
                sourceSize: Qt.size(64, 64)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }
        }
        MouseArea { id: logoMouse; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: headerRoot.homeClicked() }
    }

    // Left notch, after the mark (Now Playing only): collapse back to the page underneath
    Rectangle {
        id: collapseNotchBtn
        readonly property bool shown: headerRoot.notchMode && headerRoot.isNowPlayingOpen
        visible: shown
        x: logoNotchBtn.x + logoNotchBtn.width + 1
        y: Math.round(logoNotchBtn.y + (logoNotchBtn.height - height) / 2)
        width: headerRoot.navBox; height: headerRoot.navBox
        radius: 8
        color: collapseNotchH.hovered ? Qt.rgba(headerRoot.accentColor.r, headerRoot.accentColor.g, headerRoot.accentColor.b, 0.22) : "transparent"
        Behavior on color { ColorAnimation { duration: 140 } }
        HoverHandler { id: collapseNotchH }
        ToolTip.visible: collapseNotchH.hovered
        ToolTip.text: I18n.tr("Thu nhỏ", "Collapse")
        ToolTip.delay: 400
        AppIcon {
            anchors.centerIn: parent
            source: "../assets/icons/material/ms-expand_more.svg"
            iconSize: 18
            color: "#ffffff"
            opacity: collapseNotchH.hovered ? 1.0 : 0.75
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: headerRoot.collapseRequested() }
    }

    // --- Friend peek: the friend's face flies ------------------------------------------------
    // The face leaves from behind your avatar (where friends sit when they listen along), arcs down
    // onto the cover's corner (a note: into the slot) and lands with a small squash; when the peek
    // ends it flies back. A friend replacing a friend: the old face goes home at once and the new
    // one sets off a beat later, so two faces never share the cover. Lite mode: no flight or
    // squash, the face fades in place and is gone before the notch closes.
    property string fpPhase: "idle"     // "idle" | "in" | "out"
    property var fpCur: null
    property var fpPrev: null
    property int fpToken: 0
    property real fpNow: 0
    property real fpFlyAt: 0
    property real fpOutAt: 0
    property real fpSwapAt: -1e9
    property real fpLandAt: 1e12
    property bool fpWasLanded: false
    property real fpSquash: 0
    property real fpSquashVel: 0
    property point fpPerch: Qt.point(0, 0)
    property point fpLand: Qt.point(0, 0)
    property real fpLandSize: 22
    function fpSync() {
        var a = activity;
        if (a && a.type === "friend") {
            if (a.token === fpToken && fpPhase === "in") return;
            if (fpPhase === "in" && fpNow - fpFlyAt > 200) {
                fpPrev = fpCur; fpSwapAt = fpNow;
            } else {
                fpPrev = null; fpSwapAt = -1e9; fpPhase = "in";
            }
            fpCur = a.payload; fpToken = a.token; fpFlyAt = fpNow;
            fpLandAt = 1e12; fpWasLanded = false; fpSquash = 0; fpSquashVel = 0;
            fpTrack();
        } else if (fpPhase === "in") {
            fpPhase = "out"; fpOutAt = fpNow; fpPrev = null;
        }
    }
    function fpTrack() {
        fpPerch = profileAvatarBump.mapToItem(headerRoot, profileAvatarBump.width / 2 - 7, profileAvatarBump.height / 2);
        var t = activityRow.friendFaceTarget;
        if (t) { fpLand = t.mapToItem(headerRoot, t.width / 2, t.height / 2); fpLandSize = t.width; }
    }
    function fpClamp(x) { return Math.max(0, Math.min(1, x)); }
    function fpOutCubic(x) { x = fpClamp(x); return 1 - Math.pow(1 - x, 3); }
    function fpInOutCubic(x) { x = fpClamp(x); return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2; }
    // leaves 120 ms in and flies 380 ms; outCubic so the visible touchdown and the end coincide
    readonly property real fpFlight: fpPhase === "in" ? fpOutCubic((fpNow - fpFlyAt - 120) / 380) : (fpPhase === "out" ? 1 : 0)
    readonly property real fpSinceOut: fpNow - fpOutAt
    readonly property real fpHome: fpPhase === "out" ? fpInOutCubic(fpSinceOut / 260) : 0
    readonly property real fpSwapT: fpClamp((fpNow - fpSwapAt) / 300)
    readonly property bool fpArmed: fpPhase === "in" && fpNow - fpLandAt > 120 && fpNow - fpSwapAt > 420
    FrameAnimation {
        running: headerRoot.fpPhase !== "idle" || Math.abs(headerRoot.fpSquash) > 0.001
        onTriggered: {
            var dt = Math.min(frameTime, 0.1);
            headerRoot.fpNow += dt * 1000;
            headerRoot.fpTrack();
            if (headerRoot.fpPhase === "in" && headerRoot.fpFlight >= 0.97 && !headerRoot.fpWasLanded) {
                headerRoot.fpWasLanded = true;
                headerRoot.fpLandAt = headerRoot.fpNow;
                if (!headerRoot.liteMode) { headerRoot.fpSquash = 1; headerRoot.fpSquashVel = 0; }
            }
            var q = Frame.springStep(headerRoot.fpSquash, headerRoot.fpSquashVel, 0, 0.32, 0.55, dt);
            headerRoot.fpSquash = Math.abs(q[0]) < 0.001 && Math.abs(q[1]) < 0.01 ? 0 : q[0];
            headerRoot.fpSquashVel = headerRoot.fpSquash === 0 ? 0 : q[1];
            if (headerRoot.fpPhase === "out" && headerRoot.fpSinceOut > 260) {
                headerRoot.fpPhase = "idle"; headerRoot.fpCur = null; headerRoot.fpToken = 0;
            }
        }
    }
    function fpArc(t, a, b) {
        var c = Qt.point(Math.min(a.x, b.x) - 34, (a.y + b.y) / 2 - 6);
        var u = 1 - t;
        return Qt.point(u * u * a.x + 2 * u * t * c.x + t * t * b.x, u * u * a.y + 2 * u * t * c.y + t * t * b.y);
    }
    // the face of a friend being replaced goes home in 220 ms, clearing the cover first
    NotchFriendFace {
        host: headerRoot
        shown: headerRoot.notchMode && notchFrame.centerVisible
        peek: headerRoot.fpPrev
        travel: headerRoot.fpPrev !== null && headerRoot.fpSwapT < 1 ? 1 - headerRoot.fpOutCubic(headerRoot.fpSwapT / 0.73) : 0
    }
    NotchFriendFace {
        host: headerRoot
        shown: headerRoot.notchMode && notchFrame.centerVisible
        peek: headerRoot.fpCur
        travel: headerRoot.fpPhase === "out" ? 1 - headerRoot.fpHome : headerRoot.fpFlight
        fade: headerRoot.fpPhase !== "out" ? 1
            : headerRoot.liteMode ? 1 - headerRoot.fpOutCubic(headerRoot.fpSinceOut / 110) : 1 - headerRoot.fpHome * 0.6
        landed: headerRoot.fpPhase === "in" && headerRoot.fpNow >= headerRoot.fpLandAt
    }

    // the center notch's whole body, for gacha-on-hover. On top so the icons' own hover does not
    // hide it from the pointer; a HoverHandler neither blocks their hover nor takes clicks
    Item {
        z: 100
        visible: headerRoot.notchMode && notchFrame.centerVisible
        x: Math.round(notchFrame.centerMid - width / 2)
        y: 0
        width: Math.max(0, notchFrame.centerContentWidth + 8)
        height: notchFrame.band + notchFrame.contentHeight + Math.max(0, notchFrame.centerExtraHeight)
        HoverHandler { id: centerHover }
    }

    // Center notch activity (toast / track peek): a window onto the notch as it grows, like the
    // mood chips, so nothing sits outside the notch mid-animation
    Item {
        id: activityClip
        visible: headerRoot.notchMode && notchFrame.centerVisible && headerRoot.actMorph > 0.01 && height > 0.5
        width: Math.max(0, notchFrame.centerContentWidth)
        height: Math.max(0, Math.min(headerRoot.actRowH, notchFrame.centerExtraHeight - 2))
        x: Math.round(notchFrame.centerMid - width / 2)
        y: notchFrame.band + notchFrame.contentHeight + 1
        z: 12
        // the idle gag's letters jump out of the notch while it is fully open
        clip: !headerRoot.gagUnclipped
        // content shows late on the way in and leaves early on the way out (boring.notch)
        opacity: headerRoot.activity
            ? Math.min(1, Math.max(0, (headerRoot.actMorph - 0.25) / 0.6))
            : Math.min(1, Math.max(0, (headerRoot.actMorph - 0.6) / 0.4))

        NotchActivityRow {
            id: activityRow
            activity: headerRoot.shownActivity
            accentColor: headerRoot.accentColor
            liteMode: headerRoot.liteMode
            maxWidth: Math.max(220, headerRoot.width - 320)
            // the idle gag spans the whole notch so its call can slide to the notch's left edge
            width: activity && (activity.type === "idle" || activity.type === "gacha") ? Math.max(implicitWidth, parent.width) : implicitWidth
            // the next toast or track eases to its width with the notch, so the badge / cover
            // glides instead of jumping when the new words are shorter or longer
            Behavior on width {
                enabled: activityRow.activity !== null && activityRow.activity.type !== "idle" && activityRow.activity.type !== "gacha"
                NumberAnimation { duration: 360; easing.type: Easing.OutCubic }
            }
            height: implicitHeight
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            onHoldChanged: hold => headerRoot.actHold = hold
            onActivated: headerRoot.dismissActivity()
            onActionTriggered: actionId => headerRoot.answerAction(actionId)
            friendArmed: headerRoot.fpArmed
            onFriendAction: actionId => {
                var a = headerRoot.activity;
                if (!a || a.type !== "friend") return;
                headerRoot.dismissActivity();
                headerRoot.friendPeekAction(a.payload, actionId);
            }
            // new content while the notch is up (a new track, the next toast): a small push on
            // the notch's own spring, so it swells a few percent and settles back with its width
            onContentSwapped: headerRoot.actMorphVel += 1.6
            // a letter landing dents the notch, which springs back
            onIdleImpact: force => headerRoot.actMorphVel -= Math.min(1.2, force / 450)
            coverOf: headerRoot.coverOf
            onGachaRequested: headerRoot.gachaInviteAccepted()
            onGachaWon: track => headerRoot.gachaWon(track)
            onGachaFinished: if (headerRoot.gachaRolling) headerRoot.dismissActivity()
        }
    }

    // Center notch lyric strip, a window onto the notch as it grows (like the activity above)
    Item {
        id: lyricClip
        visible: headerRoot.notchMode && notchFrame.centerVisible && headerRoot.lyrMorph > 0.01 && height > 0.5
        // without the bass burst, so the slot (and a long line's scroll) holds still on every kick
        width: Math.max(0, notchFrame.centerContentWidth - 24 * notchBass.swell - 16)
        height: Math.max(0, Math.min(headerRoot.lyrStripH, notchFrame.centerExtraHeight - notchBass.depth - 2))
        x: Math.round(notchFrame.centerMid - width / 2)
        y: notchFrame.band + notchFrame.contentHeight + 1
        z: 11
        clip: true
        opacity: headerRoot.lyrShown
            ? Math.min(1, Math.max(0, (headerRoot.lyrMorph - 0.25) / 0.6))
            : Math.min(1, Math.max(0, (headerRoot.lyrMorph - 0.6) / 0.4))
        NotchLyricStrip {
            width: parent.width
            height: headerRoot.lyrStripH
            lines: headerRoot.lyricsTimed ? headerRoot.activeLyrics : []
            time: headerRoot.lyricsTime
            songEnd: headerRoot.songLength
            title: headerRoot.lyricsTitle
            live: headerRoot.lyricsLive
        }
    }

    // Friends perched beside the center notch, and their messages dripping out of it
    NotchFriendsPerch {
        id: friendsPerch
        z: 13
        width: headerRoot.width
        height: headerRoot.height
        visible: headerRoot.perchShown
        peers: headerRoot.perchShown ? headerRoot.perchPeers : []
        accentColor: headerRoot.accentColor
        liteMode: headerRoot.liteMode
        band: notchFrame.band
        flare: Frame.R
        leftWall: notchFrame.centerNotchX + Frame.R
        rightWall: notchFrame.centerNotchX + Frame.notchOuterWidth("center", notchFrame.centerContentWidth) - Frame.R
        notchBottom: notchFrame.band + Frame.H + notchFrame.centerExtraHeight
        cornerR: notchFrame.centerBottomRadius
        backdrop: notchGlass.active ? headerRoot.backgroundSourceItem : null
        backdropOrigin: notchGlass.cropPos
    }

    // --- Search in the notch -------------------------------------------------------------
    // the page dims under the open search; a click on it closes the search
    Rectangle {
        z: -3
        width: headerRoot.width
        height: headerRoot.frameHeight
        color: "#000000"
        opacity: 0.38 * Math.min(1, Math.max(0, headerRoot.srchMorph))
        visible: headerRoot.notchMode && opacity > 0.005
        MouseArea {
            anchors.fill: parent
            enabled: headerRoot.searchOpen
            onPressed: headerRoot.closeNotchSearch()
        }
    }
    // the search row, where the nav icons were
    Item {
        visible: headerRoot.notchMode && notchFrame.centerVisible && headerRoot.srchMorph > 0.01
        enabled: headerRoot.searchOpen
        width: Math.max(0, notchFrame.centerContentWidth - 4)
        height: notchFrame.contentHeight
        x: Math.round(notchFrame.centerMid - width / 2)
        y: notchFrame.band
        z: 13
        clip: true
        opacity: Math.min(1, Math.max(0, (headerRoot.srchMorph - 0.35) / 0.5))
        NotchSearchBar {
            id: notchSearchBar
            anchors.fill: parent
            ctl: notchSearch
            accentColor: headerRoot.accentColor
            menuOpen: headerRoot.sourceMenuOpen
            visible: !headerRoot.noteMode || headerRoot.notePicking
            showBack: headerRoot.noteMode
            onBackRequested: headerRoot.backToNote()
            // while picking a note's song, Esc goes back to the note instead of closing it
            onCloseRequested: headerRoot.noteMode ? headerRoot.backToNote() : headerRoot.closeNotchSearch()
            onSourceMenuRequested: headerRoot.sourceMenuOpen = !headerRoot.sourceMenuOpen
        }
        NotchNoteBar {
            id: notchNoteBar
            anchors.fill: parent
            visible: headerRoot.noteMode && !headerRoot.notePicking
            accentColor: headerRoot.accentColor
            avatar: headerRoot.userAvatar
            userName: headerRoot.userName
            track: headerRoot.noteTrack
            onTextChanged: headerRoot.noteText = text
            onPostRequested: headerRoot.postNote()
            onPickSongRequested: headerRoot.pickNoteSong()
            onClearSongRequested: headerRoot.noteTrack = null
            onCloseRequested: headerRoot.closeNotchSearch()
        }
    }
    // results: a window onto the notch as it grows down, like the activity row
    Item {
        id: searchClip
        visible: headerRoot.notchMode && notchFrame.centerVisible && headerRoot.resMorph > 0.01 && height > 0.5
        enabled: headerRoot.searchOpen
        width: Math.max(0, notchFrame.centerContentWidth)
        height: Math.max(0, Math.min(headerRoot.resultsH, notchFrame.centerExtraHeight - 1))
        x: Math.round(notchFrame.centerMid - width / 2)
        y: notchFrame.band + notchFrame.contentHeight + 1
        z: 12
        clip: true
        // the results step aside at once when the source list takes the chin
        opacity: headerRoot.searchOpen && !headerRoot.sourceMenuOpen
            ? Math.min(1, Math.max(0, (headerRoot.resMorph - 0.25) / 0.6))
            : Math.min(1, Math.max(0, (headerRoot.resMorph - 0.6) / 0.4))
        NotchSearchResults {
            id: notchSearch
            width: headerRoot.resultsW
            height: implicitHeight
            anchors.horizontalCenter: parent.horizontalCenter
            maxWidth: headerRoot.resultsW
            accentColor: headerRoot.accentColor
            apiBase: headerRoot.apiBase
            profile: headerRoot.profileName
            localTracks: headerRoot.localTracks
            songsOnly: headerRoot.noteMode
            onSongPicked: (track, cover) => {
                if (headerRoot.noteMode) { headerRoot.noteTrack = track; headerRoot.backToNote(); return; }
                headerRoot.pickSearchSong(track, cover);
            }
            onArtistPicked: nameOrId => { headerRoot.closeNotchSearch(); headerRoot.searchArtistRequested(nameOrId); }
            onSeeAllRequested: (q, local) => { headerRoot.closeNotchSearch(); headerRoot.searchSeeAllRequested(q, local); }
        }
    }
    // the source list, inside the notch's chin (clipped to it as it grows, like the results)
    Item {
        visible: headerRoot.notchMode && notchFrame.centerVisible && headerRoot.menuMorph > 0.01 && height > 0.5
        enabled: headerRoot.searchOpen && headerRoot.sourceMenuOpen
        width: Math.max(0, notchFrame.centerContentWidth)
        height: Math.max(0, Math.min(headerRoot.menuH, notchFrame.centerExtraHeight - 1))
        x: Math.round(notchFrame.centerMid - width / 2)
        y: notchFrame.band + notchFrame.contentHeight + 1
        z: 13
        clip: true
        opacity: headerRoot.sourceMenuOpen
            ? Math.min(1, Math.max(0, (headerRoot.menuMorph - 0.2) / 0.5))
            : Math.min(1, Math.max(0, (headerRoot.menuMorph - 0.55) / 0.35))
        NotchSourceMenu {
            id: sourceMenu
            width: headerRoot.searchRowW
            height: implicitHeight
            anchors.horizontalCenter: parent.horizontalCenter
            ctl: notchSearch
            accentColor: headerRoot.accentColor
            onPicked: id => { notchSearch.source = id; headerRoot.sourceMenuOpen = false; notchSearchBar.focusInput(); }
        }
    }

    // A picked song: its cover lifts out of the results to the middle of the window, then drops
    // into the notch as the search closes (the track peek takes it from there)
    function pickSearchSong(track, cover) {
        headerRoot.searchPlayRequested(track);
        if (cover && track && (track.image || track.cover)) {
            var p = cover.mapToItem(headerRoot, 0, 0);
            pickGhost.source = track.image || track.cover;
            pickGhost.fromX = p.x; pickGhost.fromY = p.y; pickGhost.fromS = cover.width;
            pickAnim.restart();
        } else {
            closeNotchSearch();
        }
    }
    RoundedImage {
        id: pickGhost
        z: 40
        visible: pickAnim.running
        property real fromX: 0
        property real fromY: 0
        property real fromS: 100
        readonly property real bigS: Math.min(220, headerRoot.frameHeight * 0.36)
        width: fromS; height: width
        radius: Math.max(6, width * 0.1)
        sourceSize: Qt.size(440, 440)
        borderWidth: 1
        borderColor: Qt.rgba(1, 1, 1, 0.12)
        SequentialAnimation {
            id: pickAnim
            ScriptAction { script: { pickGhost.x = pickGhost.fromX; pickGhost.y = pickGhost.fromY; pickGhost.width = pickGhost.fromS; pickGhost.opacity = 1; } }
            ParallelAnimation {
                NumberAnimation { target: pickGhost; property: "x"; to: headerRoot.width / 2 - pickGhost.bigS / 2; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
                NumberAnimation { target: pickGhost; property: "y"; to: headerRoot.frameHeight * 0.42 - pickGhost.bigS / 2; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
                NumberAnimation { target: pickGhost; property: "width"; to: pickGhost.bigS; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
            }
            ScriptAction { script: headerRoot.closeNotchSearch() }
            PauseAnimation { duration: 260 }
            ParallelAnimation {
                NumberAnimation { target: pickGhost; property: "x"; to: notchFrame.centerMid - 12; duration: 380; easing.type: Easing.InCubic }
                NumberAnimation { target: pickGhost; property: "y"; to: notchFrame.band + notchFrame.contentHeight / 2 - 12; duration: 380; easing.type: Easing.InCubic }
                NumberAnimation { target: pickGhost; property: "width"; to: 24; duration: 380; easing.type: Easing.InCubic }
                NumberAnimation { target: pickGhost; property: "opacity"; to: 0; duration: 380; easing.type: Easing.InQuad }
            }
        }
    }

    // Downloads in progress: a round island buds off the center notch's right side
    NotchDownloadBubble {
        id: downloadBubble
        z: 3
        readonly property real notchRight: notchFrame.centerNotchX + Frame.notchOuterWidth("center", notchFrame.centerContentWidth) - Frame.R
        readonly property real roomRight: Math.round(headerRoot.width) - notchFrame.band - Frame.notchOuterWidth("end", notchFrame.rightContentWidth)
        readonly property bool fits: notchFrame.centerVisible && notchRight + gap + size + 10 < roomRight
        progress: headerRoot.notchMode && fits ? headerRoot.downloadProgress : -1
        activeCount: (typeof downloadManager !== "undefined" && downloadManager) ? downloadManager.activeTasksCount : 0
        anchorX: notchRight
        centerY: notchFrame.band + Frame.H / 2 - 1
        accentColor: headerRoot.accentColor
        onClicked: headerRoot.downloadPopoverRequested()
    }

    // The sleep timer: its own island, budded off the center notch's left side (#15)
    NotchSleepBubble {
        id: sleepBubble
        z: 3
        readonly property real notchLeft: notchFrame.centerNotchX + Frame.R
        readonly property real roomLeft: notchFrame.band + notchFrame.leftContentWidth + 2 * Frame.R
        readonly property bool fits: notchFrame.centerVisible && notchLeft - gap - width - 10 > roomLeft
        shown: headerRoot.notchMode && headerRoot.sleepActive && fits
        anchorX: notchLeft
        centerY: notchFrame.band + Frame.H / 2 - 1
        remaining: headerRoot.sleepRemaining
        total: headerRoot.sleepSpan
        endOfTrack: headerRoot.sleepMode === "end_of_track"
        accentColor: headerRoot.accentColor
        liteMode: headerRoot.liteMode
        onClicked: headerRoot.sleepTimerClicked()
    }

    // Gacha: the reel's covers washed across the whole notch body, icon row included
    // (in notchGlass's frame and outline, over it and under the frame's band)
    NotchGachaWash {
        z: -1.5
        x: 0; y: 0
        width: headerRoot.width
        height: notchGlass.height
        bodyX: notchFrame.centerContentX - 4
        bodyWidth: notchFrame.centerContentWidth + 8
        bodyHeight: Frame.B + Frame.H + notchFrame.centerExtraHeight
        maskPath: visible ? Frame.centerNotchPath(Math.round(notchFrame.width), notchFrame.leftContentWidth, notchFrame.centerContentWidth,
                                                  notchFrame.rightContentWidth, notchFrame.centerExtraHeight, notchFrame.centerBottomRadius) : ""
        gacha: activityRow.gachaItem
        active: headerRoot.notchMode && notchFrame.centerVisible && activityRow.activity !== null && activityRow.activity.type === "gacha"
        liteMode: headerRoot.liteMode
    }

    // Drop to queue: the held song's colours inside the mouth (under the icon row)
    Item {
        id: dropTaste
        visible: headerRoot.dropTaste > 0.01 && headerRoot.dropTasteSrc !== ""
        opacity: headerRoot.dropTaste
        z: -0.5
        x: notchFrame.centerContentX - 4
        y: 0
        width: notchFrame.centerContentWidth + 8
        height: Frame.B + Frame.H + notchFrame.centerExtraHeight
        Image {
            id: dropTasteImg
            anchors.fill: parent
            source: dropTaste.visible ? headerRoot.dropTasteSrc : ""
            sourceSize: Qt.size(240, 135)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
        }
        // the notch's own outline in this box's frame (as NotchGachaWash): a rounded box let the
        // flared top and the box's corners show the cover past the notch
        Item {
            id: dropTasteMask
            anchors.fill: parent
            visible: false
            layer.enabled: true    // on from the start: a MultiEffect built before its source has a layer never picks it up
            Shape {
                x: -dropTaste.x
                width: headerRoot.width; height: dropTaste.height
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: "white"
                    strokeWidth: -1
                    PathSvg { path: dropTaste.visible ? Frame.centerNotchPath(Math.round(notchFrame.width), notchFrame.leftContentWidth, notchFrame.centerContentWidth,
                                                                               notchFrame.rightContentWidth, notchFrame.centerExtraHeight, notchFrame.centerBottomRadius) : "" }
                }
            }
        }
        MultiEffect {
            anchors.fill: parent
            source: dropTasteImg
            visible: dropTasteImg.status === Image.Ready
            // no padding: the blur stays inside the box, and the mask cuts it to the notch
            autoPaddingEnabled: false
            blurEnabled: true; blur: 1.0; blurMax: 40
            saturation: 0.35
            brightness: -0.28
            maskEnabled: true
            maskSource: dropTasteMask
            // the edge's own coverage, as notchGlass does it (min 0 shows the whole box)
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
    }

    // Drop to queue: the hint while dragging, then the receipt, or the up-next list
    Item {
        id: upClip
        readonly property real morph: headerRoot.upShownMode === "hint" ? headerRoot.dropOpen : headerRoot.upMorph
        visible: headerRoot.notchMode && notchFrame.centerVisible && headerRoot.upShownMode !== "" && morph > 0.01 && height > 0.5
        width: Math.max(0, notchFrame.centerContentWidth)
        height: Math.max(0, Math.min(upPane.implicitHeight, notchFrame.centerExtraHeight - 2))
        x: Math.round(notchFrame.centerMid - width / 2)
        y: notchFrame.band + notchFrame.contentHeight + 1
        z: 12
        clip: true
        opacity: headerRoot.upShownMode === "hint"
            ? (NotchDrop.dragging || NotchDrop.swallowing ? Math.min(1, Math.max(0, (headerRoot.dropOpen - 0.4) / 0.5)) : 0)
            : Math.min(1, Math.max(0, (headerRoot.upMorph - 0.3) / 0.6))
        Behavior on opacity { enabled: headerRoot.upShownMode === "hint" && !NotchDrop.dragging; NumberAnimation { duration: 90 } }

        NotchUpNext {
            id: upPane
            width: Math.max(implicitWidth, parent.width)
            anchors.horizontalCenter: parent.horizontalCenter
            mode: headerRoot.upShownMode
            accentColor: headerRoot.accentColor
            entries: headerRoot.upNextEntries
            coverOf: headerRoot.coverOf
            hot: NotchDrop.hot || NotchDrop.swallowing
            verdictOk: NotchDrop.verdict.ok
            verdictText: NotchDrop.verdict.reason || ""
            receiptText: headerRoot.receiptText
            receiptLoading: headerRoot.receiptLoading
            canUndo: headerRoot.receiptCanUndo
            actionClears: headerRoot.receiptClears
            receiptCover: headerRoot.receiptCover
            receiptTitle: headerRoot.receiptTitle
            receiptSerial: headerRoot.receiptSerial
            liteMode: headerRoot.liteMode
            onReceiptExpired: headerRoot.receiptOn = false
            onUndoRequested: {
                headerRoot.receiptOn = false;
                if (headerRoot.receiptClears) headerRoot.upNextClear(); else headerRoot.upNextUndo();
            }
            onRemoveRequested: key => headerRoot.upNextRemove(key)
            onClearRequested: { headerRoot.upNextClear(); headerRoot.upListOpen = false; }
            canUnshuffle: headerRoot.upUnshuffle
            onShuffleRequested: { headerRoot.upNextShuffle(); headerRoot.upUnshuffle = true; unshuffleTimer.restart(); }
            onUnshuffleRequested: { headerRoot.upNextUnshuffle(); headerRoot.upUnshuffle = false; unshuffleTimer.stop(); }
            onMoveRequested: (from, to) => headerRoot.upNextMove(from, to)
            onPlayRequested: key => headerRoot.upNextPlay(key)
            onCloseRequested: headerRoot.upListOpen = false
        }
    }

    // Drop to queue: the swallowed cover drops from the middle of the mouth into the chip
    RoundedImage {
        id: upLander
        visible: (headerRoot.dropLand < 1 || headerRoot.dealOut < 1) && upChip.visible
        z: 13
        // a playlist lands over the middle of the stack its songs will fan out to; a song, on its slot
        readonly property point slot: {
            var _dep = upChip.x + upChip.width + navCluster.x + headerRow.x + notchFrame.centerMid;
            return upChip.mapToItem(headerRoot, (headerRoot.landMany ? upChip.dealX : upChip.slotX(Math.min(3, headerRoot.upNextEntries.length) - 1)) + 8, upChip.height / 2);
        }
        // then sinks into the chip as the songs slide out from under it
        readonly property real sink: Math.max(0, Math.min(1, headerRoot.dealOut / 0.55))
        opacity: headerRoot.dropLand < 1 ? 1 : 1 - sink
        scale: headerRoot.dropLand < 1 ? 1 : 1 - 0.3 * sink
        readonly property real fromX: notchFrame.centerMid
        readonly property real fromY: notchFrame.band + notchFrame.contentHeight + 14
        readonly property real sz: 30 - 14 * headerRoot.dropLand
        x: fromX + (slot.x - fromX) * headerRoot.dropLand - sz / 2
        y: fromY + (slot.y - fromY) * headerRoot.dropLand - sz / 2 - 14 * Math.sin(Math.PI * headerRoot.dropLand)
        width: sz; height: sz
        radius: 5 + 3 * (1 - headerRoot.dropLand)
        source: headerRoot.landCover
        sourceSize: Qt.size(64, 64)
        fallbackIcon: "../assets/icons/material/ms-queue_music.svg"
    }

    // Center notch slot for the Now Playing mode switcher (YTMusicNowPlayingView parents it here)
    Item {
        id: npNotchHost
        visible: headerRoot.notchMode && notchFrame.centerVisible && headerRoot.npMorph > 0.01
        enabled: headerRoot.isNowPlayingOpen
        width: Math.max(0, headerRoot.npRowW)
        clip: true
        height: notchFrame.contentHeight
        x: Math.round(notchFrame.centerMid - width / 2)
        y: notchFrame.band
        z: 2
        // fades in late and out early so it never overlaps the nav icons at full strength
        opacity: Math.min(1, Math.max(0, (headerRoot.npMorph - 0.35) / 0.5))
        transform: Scale {
            origin.x: npNotchHost.width / 2; origin.y: npNotchHost.height / 2
            xScale: 0.92 + 0.08 * npNotchHost.opacity; yScale: xScale
        }
    }

    RowLayout {
        id: headerRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: headerRoot.notchMode ? notchFrame.band : 0
        height: headerRoot.notchMode ? notchFrame.contentHeight : 64
        // notch mode: the nav cluster starts inside the center notch, the window buttons end inside the right one
        anchors.leftMargin: headerRoot.notchMode ? Math.round(notchFrame.centerMid - navCluster.implicitWidth / 2) : 20
        anchors.rightMargin: headerRoot.notchMode ? notchFrame.band + 2 : 20
        spacing: headerRoot.notchMode ? 2 : 14

        // Top Navigation Cluster: Home, Search, Library, Downloads, Settings (Pure Borderless Icons matching wallpaper accent)
        RowLayout {
            id: navCluster
            // notch mode: no row spacing, each icon carries its own gap (navGap) so the mood
            // slot can shrink all the way to 0 without a 6 px jump at the end
            spacing: headerRoot.notchMode ? 0 : 14
            // gives the center notch over to the Now Playing mode switcher
            readonly property real shown: Math.min(1, Math.max(0, 1 - Math.max(headerRoot.npMorph, headerRoot.srchMorph) / 0.5))
            opacity: shown * (1 - 0.35 * headerRoot.sleepDrowsy)
            enabled: headerRoot.npMorph < 0.5 && headerRoot.srchMorph < 0.5
            transform: Scale {
                origin.x: navCluster.width / 2; origin.y: navCluster.height / 2
                xScale: (0.92 + 0.08 * navCluster.shown) * (1 - 0.05 * headerRoot.sleepDrowsy); yScale: xScale
            }

            // Profile: the user's own avatar opens the listener card page
            Item {
                id: profileBtn
                // tucks under the open mood island instead of showing through its glass
                readonly property bool underMood: headerRoot.moodCovers(profileBtn)
                opacity: underMood ? 0 : 1
                scale: underMood ? 0.8 : 1
                enabled: !underMood
                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                // friends listening along stack behind your avatar, and the notch widens for them
                Layout.preferredWidth: headerRoot.navBox + (friendFaces.implicitWidth > 0.5 ? friendFaces.implicitWidth + 2 : 0)
                Layout.preferredHeight: headerRoot.navBox
                readonly property bool isActive: headerRoot.currentView === "profile"
                ToolTip.visible: profileMouse.containsMouse && friendsPerch.stayingCount > 0
                ToolTip.text: I18n.tr("%1 đang nghe cùng bạn", "%1 listening along with you").arg(friendsPerch.names)
                ToolTip.delay: 300

                // a thin ring around you and them while someone listens along
                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: "transparent"
                    border.width: 1.5
                    border.color: Qt.rgba(headerRoot.accentColor.r, headerRoot.accentColor.g, headerRoot.accentColor.b, 0.7)
                    opacity: friendsPerch.stayingCount > 0 ? 1 : (headerRoot.navMotion ? notchBass.depth * 0.18 : 0)
                    Behavior on opacity { NumberAnimation { duration: 260 } }
                }
                Row {
                    id: friendFaces
                    x: 2
                    anchors.verticalCenter: parent.verticalCenter
                    Repeater {
                        model: friendsPerch.faces
                        delegate: Item {
                            id: face
                            required property int index
                            required property string key
                            required property string name
                            required property string avatar
                            required property bool leaving
                            required property int ping
                            // each face shows 13 px of itself, the next one (or you) covers the rest
                            width: 13 * appear
                            height: 22
                            visible: index < 3 || leaving
                            property real appear: 0
                            Component.onCompleted: inAnim.start()
                            NumberAnimation { id: inAnim; target: face; property: "appear"; to: 1; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 2.0 }
                            onLeavingChanged: if (leaving) { inAnim.stop(); outAnim.start(); } else { outAnim.stop(); inAnim.start(); }
                            SequentialAnimation {
                                id: outAnim
                                NumberAnimation { target: face; property: "appear"; to: 0; duration: 260; easing.type: Easing.InCubic }
                                ScriptAction { script: friendsPerch.drop(face.key) }
                            }
                            // lights up when they write
                            property real glow: 0
                            onPingChanged: if (ping > 0) glowAnim.restart()
                            SequentialAnimation {
                                id: glowAnim
                                NumberAnimation { target: face; property: "glow"; to: 1; duration: 140; easing.type: Easing.OutCubic }
                                PauseAnimation { duration: 2200 }
                                NumberAnimation { target: face; property: "glow"; to: 0; duration: 700; easing.type: Easing.InOutQuad }
                            }
                            RoundedImage {
                                width: 22; height: 22
                                radius: 11
                                scale: face.appear * (1 + 0.12 * face.glow)
                                source: face.avatar
                                initialsText: face.name.charAt(0).toUpperCase()
                                placeholderColor: Qt.darker(headerRoot.accentColor, 2.4)
                                sourceSize: Qt.size(48, 48)
                                borderWidth: 1.5
                                borderColor: face.glow > 0.01
                                    ? Qt.rgba(headerRoot.accentColor.r, headerRoot.accentColor.g, headerRoot.accentColor.b, 0.4 + 0.6 * face.glow)
                                    : Qt.rgba(0, 0, 0, 0.85)
                            }
                        }
                    }
                }

                Item {
                    id: profileAvatarBump
                    anchors.right: parent.right
                    width: headerRoot.navBox
                    height: parent.height
                RoundedImage {
                    anchors.centerIn: parent
                    width: 22; height: 22
                    radius: 11
                    source: headerRoot.userAvatar
                    initialsText: headerRoot.userName
                    fallbackIconColor: headerRoot.accentColor
                    fallbackIconSize: 12
                    borderWidth: 1
                    borderColor: Qt.rgba(headerRoot.accentColor.r, headerRoot.accentColor.g, headerRoot.accentColor.b,
                                         profileBtn.isActive ? 0.95 : (profileMouse.containsMouse ? 0.70 : 0.40))
                    opacity: profileBtn.isActive || profileMouse.containsMouse ? 1.0 : 0.80
                    scale: profileMouse.containsMouse ? 1.12 : (profileBtn.isActive ? 1.05 : 1.0)
                    Behavior on scale { NumberAnimation { duration: 120 } }
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }
                }

                // Ring and bump when the welcome card lands in the avatar
                Rectangle {
                    id: landRing
                    anchors.centerIn: profileAvatarBump
                    width: 22; height: 22; radius: width / 2
                    color: "transparent"
                    border.width: 1.5
                    border.color: headerRoot.accentColor
                    opacity: 0
                    visible: opacity > 0.001
                }
                ParallelAnimation {
                    id: landAnim
                    NumberAnimation { target: landRing; property: "width"; from: 22; to: 46; duration: 620; easing.type: Easing.OutCubic }
                    NumberAnimation { target: landRing; property: "height"; from: 22; to: 46; duration: 620; easing.type: Easing.OutCubic }
                    NumberAnimation { target: landRing; property: "opacity"; from: 0.9; to: 0; duration: 620; easing.type: Easing.OutQuad }
                    SequentialAnimation {
                        NumberAnimation { target: profileAvatarBump; property: "scale"; to: 1.28; duration: 140; easing.type: Easing.OutQuad }
                        NumberAnimation { target: profileAvatarBump; property: "scale"; to: 1.0; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
                    }
                }

                MouseArea {
                    id: profileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (headerRoot.facesShown) {
                            var pt = profileBtn.mapToItem(null, profileBtn.width / 2, profileBtn.height);
                            headerRoot.coListenersClicked(pt.x, pt.y);
                        } else headerRoot.profileClicked();
                    }
                }
            }

            // 1. Home Button (windowed header only; the notch layout uses the Nutsty mark in the left notch)
            Item {
                id: homeBtn
                Layout.leftMargin: headerRoot.navGap
                visible: !headerRoot.notchMode
                // tucks under the open mood island instead of showing through its glass
                readonly property bool underMood: headerRoot.moodCovers(homeBtn)
                opacity: underMood ? 0 : 1
                scale: underMood ? 0.8 : 1
                enabled: !underMood
                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Layout.preferredWidth: headerRoot.navBox
                Layout.preferredHeight: headerRoot.navBox

                AppIcon {
                    anchors.centerIn: parent
                    source: "../assets/icons/go-home-symbolic.svg"
                    iconSize: 17
                    color: headerRoot.accentColor
                    opacity: headerRoot.currentView === "home" ? 1.0 : (homeMouse.containsMouse ? 1.0 : 0.70)
                    scale: homeMouse.containsMouse ? 1.12 : (headerRoot.currentView === "home" ? 1.05 : 1.0)
                    Behavior on scale { NumberAnimation { duration: 120 } }
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }

                MouseArea {
                    id: homeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: headerRoot.homeClicked()
                }
            }

            // 2. Dedicated Search Button (SimpMusic / Spotify style borderless icon)
            Item {
                id: searchNavBtn
                Layout.leftMargin: headerRoot.navGap
                // tucks under the open mood island instead of showing through its glass
                readonly property bool underMood: headerRoot.moodCovers(searchNavBtn)
                opacity: underMood ? 0 : 1
                scale: underMood ? 0.8 : 1
                enabled: !underMood
                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Layout.preferredWidth: headerRoot.navBox
                Layout.preferredHeight: headerRoot.navBox

                NavGlyph {
                    visible: headerRoot.notchMode
                    kind: "search"
                    button: searchNavM
                    selected: headerRoot.currentView === "search"
                }
                AppIcon {
                    visible: !headerRoot.notchMode
                    anchors.centerIn: parent
                    source: "../assets/icons/system-search-symbolic.svg"
                    iconSize: 17
                    color: headerRoot.accentColor
                    opacity: headerRoot.currentView === "search" ? 1.0 : (searchNavM.containsMouse ? 1.0 : 0.70)
                    scale: searchNavM.containsMouse ? 1.12 : (headerRoot.currentView === "search" ? 1.05 : 1.0)
                    Behavior on scale { NumberAnimation { duration: 120 } }
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }

                MouseArea {
                    id: searchNavM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: headerRoot.openNotchSearch()
                }
            }

            // 3. Downloads / Local Library Button
            Item {
                id: libBtn
                Layout.leftMargin: headerRoot.navGap
                // tucks under the open mood island instead of showing through its glass
                readonly property bool underMood: headerRoot.moodCovers(libBtn)
                opacity: underMood ? 0 : 1
                scale: underMood ? 0.8 : 1
                enabled: !underMood
                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Layout.preferredWidth: headerRoot.navBox
                Layout.preferredHeight: headerRoot.navBox

                readonly property bool isLibActive: headerRoot.currentView === "library" || headerRoot.currentView === "custom_playlist_detail" || (headerRoot.currentView === "playlist" && typeof win !== "undefined" && win.previousView === "library")

                NavGlyph {
                    visible: headerRoot.notchMode
                    kind: "record"
                    button: libMouse
                    selected: libBtn.isLibActive
                }
                AppIcon {
                    visible: !headerRoot.notchMode
                    anchors.centerIn: parent
                    source: "../assets/icons/folder-music-symbolic.svg"
                    iconSize: 17
                    color: headerRoot.accentColor
                    opacity: libBtn.isLibActive ? 1.0 : (libMouse.containsMouse ? 1.0 : 0.70)
                    scale: libMouse.containsMouse ? 1.12 : (libBtn.isLibActive ? 1.05 : 1.0)
                    Behavior on scale { NumberAnimation { duration: 120 } }
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }

                MouseArea {
                    id: libMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: headerRoot.libraryClicked()
                }
            }

            // Notch mode, home feed: the selected mood in the middle of the icon row; it opens the
            // chip row by growing the center notch down (the island's own pill is unused here)
            // Its slot (pill + margins + row spacing) springs open and shut, so the notch widens and
            // narrows smoothly when a view without moods shows instead of snapping (moodSlotW).
            Item {
                id: moodNotchLabel
                readonly property real pillW: moodNotchTxt.implicitWidth + 24
                readonly property real fullSlot: pillW + 8 + headerRoot.navGap
                readonly property real reveal: fullSlot > 0 ? Math.min(1, Math.max(0, headerRoot.moodSlotW / fullSlot)) : 0
                visible: headerRoot.moodSlotW > 0.5
                clip: true
                opacity: reveal
                // the slot holds its own gap, so the whole thing narrows to 0
                Layout.preferredWidth: headerRoot.moodSlotW
                Layout.preferredHeight: headerRoot.navBox

                Rectangle {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: headerRoot.navGap / 2
                    width: moodNotchLabel.pillW
                    height: parent.height - 4
                    radius: height / 2
                    color: Qt.rgba(headerRoot.accentColor.r, headerRoot.accentColor.g, headerRoot.accentColor.b,
                                   moodNotchMouse.containsMouse ? 1.0 : 0.95)
                    Behavior on color { ColorAnimation { duration: 200 } }
                }
                // stays solid while open (fading fill and text together made the label blink out
                // mid-morph); a slight press-in shows the island is open instead
                Text {
                    id: moodNotchTxt
                    onTextChanged: if (headerRoot.navMotion && visible) moodSlide.restart()
                    NumberAnimation on anchors.verticalCenterOffset {
                        id: moodSlide
                        running: false
                        from: 5; to: 0; duration: 240; easing.type: Easing.OutBack
                    }
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: headerRoot.navGap / 2
                    text: headerRoot.formatMoodTitle(headerRoot.selectedMood)
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.bold: true
                    color: dynamicMoodIsland.chipTextColor
                }
                scale: headerRoot.isMoodIslandExpanded ? 0.92 : 1.0
                Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                MouseArea {
                    id: moodNotchMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        headerRoot.isMoodIslandExpanded = !headerRoot.isMoodIslandExpanded;
                        if (headerRoot.isMoodIslandExpanded) autoCollapseTimer.restart();
                    }
                }
            }

            // 4. Downloads Queue Popover Button
            Item {
                id: downloadQueueBtn
                Layout.leftMargin: headerRoot.navGap
                // tucks under the open mood island instead of showing through its glass
                readonly property bool underMood: headerRoot.moodCovers(downloadQueueBtn)
                opacity: underMood ? 0 : 1
                scale: underMood ? 0.8 : 1
                enabled: !underMood
                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Layout.preferredWidth: headerRoot.navBox
                Layout.preferredHeight: headerRoot.navBox
                readonly property bool hasActive: typeof downloadManager !== "undefined" && downloadManager && downloadManager.activeTasksCount > 0
                visible: true

                CircularSpinner {
                    anchors.centerIn: parent
                    visible: !headerRoot.notchMode && downloadQueueBtn.hasActive
                    running: visible && downloadQueueBtn.hasActive
                    color: headerRoot.accentColor
                    size: 16
                    strokeWidth: 2
                }

                NavGlyph {
                    visible: headerRoot.notchMode
                    kind: "download"
                    button: dlMouse
                    id: arrow
                    amount: headerRoot.downloadProgress
                    selected: downloadQueueBtn.hasActive
                    checked: done.running && !downloadQueueBtn.hasActive
                    property real fall: 0
                    anchors.verticalCenterOffset: fall
                    Timer { id: done; interval: 850 }
                    Connections {
                        target: typeof downloadManager !== "undefined" ? downloadManager : null
                        function onTaskCompleted() {
                            if (!headerRoot.navMotion || downloadQueueBtn.hasActive) return
                            land.restart()
                        }
                    }
                    SequentialAnimation {
                        id: land
                        NumberAnimation { target: arrow; property: "fall"; to: 4; duration: 110; easing.type: Easing.InQuad }
                        ScriptAction { script: { done.restart(); dip.restart() } }
                        NumberAnimation { target: arrow; property: "fall"; to: 0; duration: 200; easing.type: Easing.OutCubic }
                    }
                }
                AppIcon {
                    anchors.centerIn: parent
                    visible: !headerRoot.notchMode && !downloadQueueBtn.hasActive
                    source: "../assets/icons/download-symbolic.svg"
                    iconSize: 17
                    color: headerRoot.accentColor
                    opacity: dlMouse.containsMouse ? 1.0 : 0.70
                    scale: dlMouse.containsMouse ? 1.12 : 1.0
                    Behavior on scale { NumberAnimation { duration: 120 } }
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }

                MouseArea {
                    id: dlMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        headerRoot.downloadPopoverRequested();
                    }
                }
            }

            // 4b. Up next ("Sắp phát", #13): the waiting songs' covers fanned, and how many. Only there
            // while something waits; a dropped cover lands in it and the count rolls up.
            Item {
                id: upChip
                readonly property int n: headerRoot.upNextEntries.length
                readonly property bool landing: headerRoot.dropLand < 1
                // while a cover lands, the chip still shows the stack from before it
                readonly property int shownN: landing ? Math.min(headerRoot.landFromCount, n) : n
                readonly property int stackN: Math.min(3, shownN)
                readonly property int fullStack: Math.min(3, n)
                readonly property bool dealing: headerRoot.landMany && !landing && headerRoot.dealOut < 1
                // where a dropped playlist sits while its songs fan out: the middle of the new stack
                readonly property real dealX: (slotX(0) + slotX(fullStack - 1)) / 2
                function slotX(i) { return 4 + i * 9; }
                readonly property real stackW: 16 + (Math.max(1, landing ? fullStack : stackN) - 1) * 9
                visible: headerRoot.notchMode && (n > 0 || width > 0.5)
                Layout.leftMargin: n > 0 ? headerRoot.navGap : 0
                Layout.preferredWidth: n > 0 ? 4 + stackW + 6 + upCount.width + 8 : 0
                Layout.preferredHeight: headerRoot.navBox
                Behavior on Layout.preferredWidth { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                clip: true
                readonly property bool underMood: headerRoot.moodCovers(upChip)
                opacity: underMood ? 0 : 1
                enabled: !underMood
                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Accessible.role: Accessible.Button
                Accessible.name: I18n.tr("Sắp phát: ", "Up next: ") + n

                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: 3; anchors.bottomMargin: 3
                    radius: height / 2
                    color: Qt.rgba(headerRoot.accentColor.r, headerRoot.accentColor.g, headerRoot.accentColor.b,
                                   headerRoot.upListOpen ? 0.30 : upChipHover.hovered ? 0.22 : 0.12)
                    Behavior on color { ColorAnimation { duration: 140 } }
                }
                HoverHandler { id: upChipHover }

                Repeater {
                    // the newest songs: the last three that wait
                    model: upChip.stackN
                    RoundedImage {
                        id: stackCover
                        readonly property var entry: headerRoot.upNextEntries[Math.max(0, upChip.shownN - upChip.stackN) + index]
                        readonly property bool full: upChip.landing && upChip.shownN >= 3 && !headerRoot.landMany
                        // dealt from under the playlist's cover, left card first, each 120 ms behind
                        readonly property real deal: {
                            if (!upChip.dealing) return 1;
                            var p = Math.max(0, Math.min(1, (headerRoot.dealOut - 0.12 * index) / 0.7));
                            return 1 - Math.pow(1 - p, 3);
                        }
                        x: upChip.dealing ? upChip.dealX + (upChip.slotX(index) - upChip.dealX) * deal
                           : upChip.slotX(index) - (full ? 9 * headerRoot.dropLand : 0)
                        scale: upChip.dealing ? 0.72 + 0.28 * deal : 1
                        // a playlist landing: the old stack makes way beneath it
                        opacity: upChip.dealing ? Math.min(1, deal * 2.5)
                                 : upChip.landing && headerRoot.landMany ? 1 - headerRoot.dropLand
                                 : full && index === 0 ? 1 - headerRoot.dropLand : 1
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16; height: 16
                        radius: 4
                        z: index
                        source: entry && headerRoot.coverOf ? (headerRoot.coverOf(entry.track) || "") : ""
                        sourceSize: Qt.size(32, 32)
                        initialsText: entry ? (entry.track.title || "") : ""
                        useInitialsFallback: headerRoot.landCover === ""
                        borderColor: Qt.rgba(0, 0, 0, 0.55)
                        borderWidth: 1
                        // while the song's own cover is still on its way, the cover that was just
                        // dropped (already loaded: it flew in) stands in, never the bare initials
                        RoundedImage {
                            anchors.fill: parent
                            z: 2   // above RoundedImage's own initials (z 1)
                            visible: stackCover.status !== Image.Ready && headerRoot.landCover !== ""
                            radius: 4
                            source: headerRoot.landCover
                            sourceSize: Qt.size(32, 32)
                            useInitialsFallback: false
                            placeholderColor: "transparent"
                            borderColor: Qt.rgba(0, 0, 0, 0.55)
                            borderWidth: 1
                        }
                    }
                }
                // the count rolls: the old number goes up and out, the new one comes up from below
                Item {
                    id: upCount
                    readonly property real roll: upChip.landing ? Math.max(0, Math.min(1, (headerRoot.dropLand - 0.45) / 0.55)) : 1
                    readonly property string oldText: upChip.landing ? upChip.countText(headerRoot.landFromCount) : upChip.countText(upChip.n)
                    readonly property string newText: upChip.countText(upChip.n)
                    x: 4 + upChip.stackW + 6
                    width: Math.max(cntOld.implicitWidth, cntNew.implicitWidth)
                    height: parent.height
                    clip: true
                    Text {
                        id: cntOld
                        text: upCount.oldText
                        y: (upCount.height - height) / 2 - (upChip.landing ? 14 * upCount.roll : 0)
                        opacity: upChip.landing ? 1 - upCount.roll : 1
                        color: "#ffffff"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                    Text {
                        id: cntNew
                        visible: upChip.landing
                        text: upCount.newText
                        y: (upCount.height - height) / 2 + 14 * (1 - upCount.roll)
                        opacity: upCount.roll
                        color: Qt.lighter(headerRoot.accentColor, 1.35)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                }
                function countText(c) { return c > 99 ? "99+" : String(c); }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: headerRoot.toggleUpNextList()
                }
                ToolTip.visible: upChipHover.hovered && !headerRoot.upListOpen
                ToolTip.text: I18n.tr("Sắp phát", "Up next")
                ToolTip.delay: 500
            }

            // 4d. Hi-Res (#16): a sparkle while the song plays lossless from Tidal
            Item {
                id: hiResSlot
                readonly property bool on: headerRoot.notchMode && hiResBadge.tier !== ""
                visible: Layout.preferredWidth > 0.5
                Layout.leftMargin: on ? headerRoot.navGap : 0
                Layout.preferredWidth: on ? hiResBadge.implicitWidth : 0
                Layout.preferredHeight: headerRoot.navBox
                Behavior on Layout.preferredWidth { enabled: !headerRoot.liteMode; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                clip: true
                readonly property bool underMood: headerRoot.moodCovers(hiResSlot)
                opacity: underMood ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                NotchHiResBadge {
                    id: hiResBadge
                    anchors.verticalCenter: parent.verticalCenter
                    specs: headerRoot.hiResPreview
                        ? ({ source: "tidal", lossless: true, codec: "FLAC", bit_depth: 24, sample_rate: 96000 })
                        : headerRoot.audioSpecs
                    accentColor: headerRoot.accentColor
                    liteMode: headerRoot.liteMode
                    playing: headerRoot.isPlaying
                    opacity: hiResSlot.on ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                }
            }

            // 5. Settings & Account Button
            Item {
                id: setBtn
                Layout.leftMargin: headerRoot.navGap
                // tucks under the open mood island instead of showing through its glass
                readonly property bool underMood: headerRoot.moodCovers(setBtn)
                opacity: underMood ? 0 : 1
                scale: underMood ? 0.8 : 1
                enabled: !underMood
                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Layout.preferredWidth: headerRoot.navBox
                Layout.preferredHeight: headerRoot.navBox

                NavGlyph {
                    visible: headerRoot.notchMode
                    kind: "settings"
                    button: setMouse
                }
                AppIcon {
                    visible: !headerRoot.notchMode
                    anchors.centerIn: parent
                    source: "../assets/icons/preferences-system-symbolic.svg"
                    iconSize: 17
                    color: headerRoot.accentColor
                    opacity: setMouse.containsMouse ? 1.0 : 0.70
                    scale: setMouse.containsMouse ? 1.12 : 1.0
                    Behavior on scale { NumberAnimation { duration: 120 } }
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }

                MouseArea {
                    id: setMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: headerRoot.settingsClicked()
                }
            }

            // 6. Notification Bell Button (Flat layout, accent indicator badge)
            Item {
                id: notificationBtn
                Layout.leftMargin: headerRoot.navGap
                // tucks under the open mood island instead of showing through its glass
                readonly property bool underMood: headerRoot.moodCovers(notificationBtn)
                opacity: underMood ? 0 : 1
                scale: underMood ? 0.8 : 1
                enabled: !underMood
                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Layout.preferredWidth: headerRoot.navBox
                Layout.preferredHeight: headerRoot.navBox

                NavGlyph {
                    visible: headerRoot.notchMode
                    kind: "bell"
                    button: notifMouse
                    id: bellMotion
                    selected: headerRoot.unreadNotificationsCount > 0
                    transformOrigin: Item.Top
                    property int previous: 0
                    Component.onCompleted: previous = headerRoot.unreadNotificationsCount
                    Connections {
                        target: headerRoot
                        function onUnreadNotificationsCountChanged() {
                            if (headerRoot.navMotion && headerRoot.unreadNotificationsCount > bellMotion.previous) {
                                ring.restart()
                                dip.restart()
                            }
                            bellMotion.previous = headerRoot.unreadNotificationsCount
                        }
                    }
                    SequentialAnimation on rotation {
                        id: ring
                        running: false
                        NumberAnimation { to: -15; duration: 85; easing.type: Easing.OutSine }
                        NumberAnimation { to: 11; duration: 120; easing.type: Easing.InOutSine }
                        NumberAnimation { to: -5; duration: 100; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0; duration: 125; easing.type: Easing.OutSine }
                    }
                }
                AppIcon {
                    visible: !headerRoot.notchMode
                    id: bellIcon
                    anchors.centerIn: parent
                    source: "../assets/icons/notifications-symbolic.svg"
                    iconSize: 17
                    color: headerRoot.accentColor
                    opacity: headerRoot.unreadNotificationsCount > 0 ? 1.0 : (notifMouse.containsMouse ? 1.0 : 0.70)
                    scale: notifMouse.containsMouse ? 1.12 : 1.0
                    Behavior on scale { NumberAnimation { duration: 120 } }
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }

                // Flat Accent Badge (No heavy nested box)
                Rectangle {
                    id: notifBadge
                    visible: headerRoot.unreadNotificationsCount > 0
                    anchors.top: headerRoot.notchMode ? bellMotion.top : bellIcon.top
                    anchors.topMargin: -2
                    anchors.right: headerRoot.notchMode ? bellMotion.right : bellIcon.right
                    anchors.rightMargin: -4
                    width: Math.max(14, badgeText.implicitWidth + 6)
                    height: 14
                    radius: 7
                    color: headerRoot.accentColor

                    Text {
                        id: badgeText
                        anchors.centerIn: parent
                        text: headerRoot.unreadNotificationsCount > 9 ? "9+" : headerRoot.unreadNotificationsCount
                        font.family: Theme.fontFamily
                        font.pixelSize: 8
                        font.bold: true
                        color: (headerRoot.accentColor.r * 0.299 + headerRoot.accentColor.g * 0.587 + headerRoot.accentColor.b * 0.114) > 0.6 ? "#000000" : "#ffffff"
                    }
                }

                MouseArea {
                    id: notifMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: headerRoot.openNotifications()
                }
            }
        }

        // Center Area: Empty drag space between Left Cluster and Right Controls
        Item {
            id: centerHeaderArea
            Layout.fillWidth: true
            Layout.fillHeight: true

            MouseArea {
                anchors.fill: parent
                onPressed: {
                    if (headerRoot.isMoodIslandExpanded) {
                        headerRoot.isMoodIslandExpanded = false;
                    }
                    if (typeof win !== "undefined" && win && typeof win.startSystemMove === "function") {
                        win.startSystemMove();
                    }
                }
                onDoubleClicked: {
                    headerRoot.maximizeWindowRequested();
                }
            }
        }

        // Window Maximize / Restore Button [ ◻ ]
        Rectangle {
            id: maxBtn
            Layout.preferredWidth: headerRoot.navBox
            Layout.preferredHeight: headerRoot.navBox
            radius: headerRoot.notchMode ? 8 : 16
            color: !maxMouse.containsMouse ? "transparent"
                : (headerRoot.notchMode ? Qt.rgba(headerRoot.accentColor.r, headerRoot.accentColor.g, headerRoot.accentColor.b, 0.22) : Qt.rgba(1, 1, 1, 0.12))
            Behavior on color { ColorAnimation { duration: 150 } }

            AppIcon {
                anchors.centerIn: parent
                source: headerRoot.isMaximized ? "../assets/icons/window-restore-symbolic.svg" : "../assets/icons/window-maximize-symbolic.svg"
                iconSize: 14
                color: "#ffffff"
            }

            MouseArea {
                id: maxMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: headerRoot.maximizeWindowRequested()
            }
        }

        // Window Close Button [ ✕ ] (Closes / Minimizes to Desktop Widget)
        Rectangle {
            id: closeBtn
            Layout.preferredWidth: headerRoot.navBox
            Layout.preferredHeight: headerRoot.navBox
            radius: headerRoot.notchMode ? 8 : 16
            color: !closeMouse.containsMouse ? "transparent"
                : (headerRoot.notchMode ? Qt.rgba(244 / 255, 63 / 255, 94 / 255, 0.55) : "#E81123")
            Behavior on color { ColorAnimation { duration: 150 } }

            AppIcon {
                anchors.centerIn: parent
                source: "../assets/icons/window-close-symbolic.svg"
                iconSize: 14
                color: "#ffffff"
            }

            MouseArea {
                id: closeMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: headerRoot.closeWindowRequested()
            }
        }
    }

    // -------------------------------------------------------------------------
    // Center Floating: Dynamic Mood Island (Direct child of headerRoot -> Dead Center!)
    // -------------------------------------------------------------------------
    Rectangle {
        id: dynamicMoodIsland
        anchors.horizontalCenter: headerRoot.horizontalCenter
        anchors.verticalCenter: headerRoot.verticalCenter
        // notch mode: the chip row opens inside the grown center notch, under the icon row
        anchors.verticalCenterOffset: headerRoot.notchMode ? (notchFrame.band + notchFrame.contentHeight + 3 + height / 2 - headerRoot.height / 2) : 0
        anchors.horizontalCenterOffset: headerRoot.notchMode ? notchFrame.centerMid - headerRoot.width / 2 : 0
        // Same frosted pill as the Now Playing mode switcher: light translucent fill + hairline,
        // the active mood is a solid segment in the cover / wallpaper accent
        height: headerRoot.notchMode ? Math.max(0, Math.min(headerRoot.moodRowH, notchFrame.centerExtraHeight - 3)) : headerRoot.moodRowH
        radius: 19
        z: 12
        clip: true
        // notch mode: only while the mood row itself is open or closing. The notch also grows for
        // activities (a friend peek, a toast), and the island sitting on top of those took their
        // clicks and opened the mood row.
        visible: opacity > 0.01 && height > 0.5 && (!headerRoot.notchMode || headerRoot.moodMorph > 0.01)
        // notch mode: only the open chip row shows here (the closed mood is the label in the icon row).
        // The island is a window onto the notch as it grows: as wide and deep as the notch is at that
        // moment, clipping the chip row like the notch shape clips boring.notch's content, so no chip
        // ever sits outside the notch mid-animation.
        // closing, the row is gone in the first part of the shrink (boring.notch removes content
        // with a plain fade, ahead of the shape)
        readonly property real revealT: headerRoot.moodOpenInNotch
            ? Math.min(1, Math.max(0, (headerRoot.moodMorph - 0.25) / 0.6))
            : Math.min(1, Math.max(0, (headerRoot.moodMorph - 0.6) / 0.4))
        opacity: !headerRoot.moodShown ? 0.0 : 1.0
        Behavior on opacity { enabled: !headerRoot.notchMode; NumberAnimation { duration: 180 } }

        readonly property bool isExpanded: headerRoot.isMoodIslandExpanded
        // Selected chip takes the cover / wallpaper accent; text flips dark on light accents
        readonly property color chipTextColor: topMoodFlickable.accentLuminance > 0.6 ? "#121214" : "#ffffff"
        readonly property real compactWidth: compactTxt.implicitWidth + 36
        readonly property real maxExpandedWidth: headerRoot.width - (headerRoot.notchMode ? 180 : 580)
        readonly property real expandedTargetWidth: Math.min(maxExpandedWidth, moodRow.width + 24)
        // Chips shrink their side padding (24 -> 16) so the whole row fits the island instead of the
        // last chip being cut flat by the clip; it only scrolls if even the tight padding cannot fit
        property real moodTextSum: 0
        readonly property real chipPad: {
            var n = moodRepeater.count;
            if (n <= 0) return 24;
            var free = maxExpandedWidth - 24 - moodRow.spacing * (n - 1) - moodTextSum;
            return Math.max(16, Math.min(24, Math.floor(free / n)));
        }
        function recalcMoodText() {
            var sum = 0;
            for (var i = 0; i < moodRepeater.count; ++i) {
                var it = moodRepeater.itemAt(i);
                if (it) sum += it.textW;
            }
            moodTextSum = sum;
        }
        width: headerRoot.notchMode ? Math.max(0, Math.min(expandedTargetWidth, notchFrame.centerContentWidth - 8))
                                    : (isExpanded ? expandedTargetWidth : compactWidth)
        // Once the island has finished opening, bring the selected mood into view (it may sit past
        // the right end, e.g. "Tâm trạng"). Until then hover never scrolls: chips sliding under the
        // still cursor (it rests where the compact pill was clicked) would drag the row back to 0.
        property bool settled: false
        onIsExpandedChanged: {
            settled = false;
            if (isExpanded) settleTimer.restart(); else settleTimer.stop();
        }
        Timer {
            id: settleTimer
            interval: headerRoot.notchMode ? 520 : 340 // notch morph is 500 ms, pill width 320 ms
            onTriggered: {
                dynamicMoodIsland.settled = true;
                topMoodFlickable.revealSelected();
            }
        }

        // notch mode: the width already follows the notch's spring frame by frame
        Behavior on width {
            enabled: !headerRoot.notchMode
            NumberAnimation {
                duration: 320
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.08, 0.72, 0.15, 1.0]
            }
        }

        // notch mode: the notch's own glass is the background
        color: headerRoot.notchMode ? "transparent" : Qt.rgba(1, 1, 1, 0.10)
        border.width: headerRoot.notchMode ? 0 : 1
        border.color: Qt.rgba(1, 1, 1, 0.14)

        scale: (!isExpanded && compactMouse.containsMouse) ? 1.05 : 1.0
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutQuad } }

        // Compact: the selected mood as a white segment inside the frosted pill
        Rectangle {
            anchors.fill: parent
            anchors.margins: 4
            radius: height / 2
            color: Qt.rgba(headerRoot.accentColor.r, headerRoot.accentColor.g, headerRoot.accentColor.b, 0.95)
            Behavior on color { ColorAnimation { duration: 400 } }
            opacity: dynamicMoodIsland.isExpanded || headerRoot.notchMode ? 0.0 : 1.0
            Behavior on opacity { NumberAnimation { duration: 160 } }
        }

        // Layer 1: Compact View (Single Active Mood Pill in Center)
        Text {
            id: compactTxt
            anchors.centerIn: parent
            text: headerRoot.formatMoodTitle(headerRoot.selectedMood)
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.bold: true
            color: dynamicMoodIsland.chipTextColor
            visible: opacity > 0.01
            opacity: dynamicMoodIsland.isExpanded || headerRoot.notchMode ? 0.0 : 1.0
            Behavior on opacity { NumberAnimation { duration: 160 } }
        }

        MouseArea {
            id: compactMouse
            anchors.fill: parent
            z: dynamicMoodIsland.isExpanded ? -1 : 10
            // notch mode opens the row from the label in the icon row, never from here
            enabled: !dynamicMoodIsland.isExpanded && !headerRoot.notchMode
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                headerRoot.isMoodIslandExpanded = true;
                autoCollapseTimer.restart();
            }
        }

        Item {
            id: moodScrollMask
            anchors.fill: topMoodFlickable
            visible: false
            layer.enabled: true
            // The capsule mask also carries the scroll edge fades, so they follow the round caps
            // (square overlay rectangles lit the corners outside the pill)
            readonly property real fadeFrac: width > 0 ? 24 / width : 0
            readonly property bool fadeLeft: topMoodFlickable.contentWidth > topMoodFlickable.width && topMoodFlickable.contentX > 4
            readonly property bool fadeRight: topMoodFlickable.contentWidth > topMoodFlickable.width
                && topMoodFlickable.contentX < topMoodFlickable.contentWidth - topMoodFlickable.width - 4
            Rectangle {
                anchors.fill: parent
                anchors.topMargin: 4
                anchors.bottomMargin: 4
                radius: height / 2
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: moodScrollMask.fadeLeft ? "transparent" : "#ffffff" }
                    GradientStop { position: moodScrollMask.fadeFrac; color: "#ffffff" }
                    GradientStop { position: 1.0 - moodScrollMask.fadeFrac; color: "#ffffff" }
                    GradientStop { position: 1.0; color: moodScrollMask.fadeRight ? "transparent" : "#ffffff" }
                }
            }
        }

        // Layer 2: Expanded View (Full Moods Palette with Liquid Tint Glass)
        Flickable {
            id: topMoodFlickable
            // notch mode: full row size, centered, so the growing island reveals it without moving it
            width: headerRoot.notchMode ? dynamicMoodIsland.expandedTargetWidth - 8 : parent.width - 8
            height: headerRoot.moodRowH
            x: Math.round((parent.width - width) / 2)
            y: 0
            contentWidth: moodRow.width
            contentHeight: height
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.HorizontalFlick
            pixelAligned: true
            clip: true
            // A square clip lets chips scrolled to either end poke past the pill's round caps;
            // mask to a capsule concentric with the pill (R 19 - inset 4 = 15, same as a chip)
            // kept on while the mood is on screen: creating the layer on the first frame of the
            // reveal flashed the unmasked row for a frame
            layer.enabled: headerRoot.moodShown
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: moodScrollMask
                maskSpreadAtMin: 1.0 // read the mask's alpha smoothly so the edge fades stay soft
                autoPaddingEnabled: false
            }
            interactive: contentWidth > width && dynamicMoodIsland.isExpanded
            enabled: dynamicMoodIsland.isExpanded
            visible: opacity > 0.01
            // notch mode: fades and drops in from under the icon row as the notch opens
            // (boring.notch inserts content with opacity + move from the top edge)
            opacity: headerRoot.notchMode ? dynamicMoodIsland.revealT : (dynamicMoodIsland.isExpanded ? 1.0 : 0.0)
            Behavior on opacity { enabled: !headerRoot.notchMode; NumberAnimation { duration: 200 } }
            transform: Translate { y: headerRoot.notchMode ? -10 * (1 - dynamicMoodIsland.revealT) : 0 }

            readonly property real accentLuminance: (0.299 * headerRoot.accentColor.r + 0.587 * headerRoot.accentColor.g + 0.114 * headerRoot.accentColor.b)

            WheelHandler {
                target: topMoodFlickable
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    var delta = (event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x);
                    var maxScroll = Math.max(0, topMoodFlickable.contentWidth - topMoodFlickable.width);
                    topMoodFlickable.contentX = Math.max(0, Math.min(maxScroll, topMoodFlickable.contentX - delta * 1.2));
                }
            }

            Rectangle {
                id: activeMoodIndicator
                height: 30
                radius: 15
                y: (topMoodFlickable.height - height) / 2
                z: 2
                color: Qt.rgba(headerRoot.accentColor.r, headerRoot.accentColor.g, headerRoot.accentColor.b, 0.95)
            Behavior on color { ColorAnimation { duration: 400 } }
                visible: width > 0

                // Geometry of the selected chip (animated when the selection moves)
                property real selX: 0
                property real selW: 0
                Behavior on selX { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on selW { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                // A selected chip scrolled half out of view keeps a whole capsule inside the bar: the
                // pill shrinks to the visible part instead of being cut flat by the scroll clip
                readonly property real edgeInset: 2
                readonly property real chipLeft: moodRow.x + selX
                readonly property real viewLeft: topMoodFlickable.contentX + edgeInset
                readonly property real viewRight: topMoodFlickable.contentX + topMoodFlickable.width - edgeInset
                x: Math.max(chipLeft, viewLeft)
                width: Math.max(0, Math.min(chipLeft + selW, viewRight) - x)
            }

            Row {
                id: moodRow
                spacing: 2
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, (topMoodFlickable.width - width) / 2)
                z: 5
                onWidthChanged: Qt.callLater(topMoodFlickable.updateActiveIndicator)

                Repeater {
                    id: moodRepeater
                    model: headerRoot.activeMoodList
                    onCountChanged: Qt.callLater(dynamicMoodIsland.recalcMoodText)

                    delegate: Item {
                        id: pillItem
                        height: 30
                        width: pillTxt.implicitWidth + dynamicMoodIsland.chipPad
                        readonly property real textW: pillTxt.implicitWidth
                        onTextWChanged: Qt.callLater(dynamicMoodIsland.recalcMoodText)
                        readonly property bool isSelected: headerRoot.selectedMood === modelData.title
                        readonly property bool isHovered: pillMouse.containsMouse

                        onXChanged: {
                            if (isSelected) activeMoodIndicator.selX = pillItem.x;
                        }
                        onWidthChanged: {
                            if (isSelected) activeMoodIndicator.selW = pillItem.width;
                        }
                        onIsSelectedChanged: {
                            if (isSelected) {
                                activeMoodIndicator.selX = pillItem.x;
                                activeMoodIndicator.selW = pillItem.width;
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 15
                            // No per-chip fill: chips sit directly on the frosted pill, hover is an accent tint
                            color: Qt.rgba(headerRoot.accentColor.r, headerRoot.accentColor.g, headerRoot.accentColor.b, 0.22)
                            opacity: (pillItem.isHovered && !pillItem.isSelected) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }

                        Text {
                            id: pillTxt
                            anchors.centerIn: parent
                            text: headerRoot.formatMoodTitle(modelData.title)
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: pillItem.isSelected ? Font.Bold : Font.DemiBold
                            color: pillItem.isSelected ? dynamicMoodIsland.chipTextColor
                                   : (pillItem.isHovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.78))
                            Behavior on color { ColorAnimation { duration: 120 } }
                        }

                        MouseArea {
                            id: pillMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                headerRoot.selectedMood = modelData.title;
                                headerRoot.moodSelected(modelData.title, modelData.params || "");
                                headerRoot.isMoodIslandExpanded = false;
                            }
                            onPositionChanged: mouse => {
                                autoCollapseTimer.restart();
                                topMoodFlickable.hoverReveal(pillMouse, mouse, pillItem);
                            }
                        }
                    }
                }
            }

            NumberAnimation {
                id: moodRevealAnim
                target: topMoodFlickable
                property: "contentX"
                duration: 280
                easing.type: Easing.OutCubic
            }

            function revealChip(item) {
                if (contentWidth <= width) return;
                var edge = 6;
                var left = moodRow.x + item.x, right = left + item.width;
                var target = contentX;
                if (right > contentX + width - edge) target = right - width + edge;
                else if (left < contentX + edge) target = left - edge;
                target = Math.max(0, Math.min(contentWidth - width, target));
                if (Math.abs(target - contentX) < 0.5) return;
                moodRevealAnim.to = target;
                moodRevealAnim.restart();
            }

            // A chip half hidden at either end slides fully into view when the pointer really moves
            // onto it; hover events from chips moving under a still cursor (scene point unchanged) are ignored
            property point lastHoverPoint: Qt.point(-1, -1)
            function hoverReveal(area, mouse, item) {
                var p = area.mapToItem(null, mouse.x, mouse.y);
                var moved = lastHoverPoint.x >= 0 && (Math.abs(p.x - lastHoverPoint.x) + Math.abs(p.y - lastHoverPoint.y)) > 0.5;
                lastHoverPoint = p;
                if (moved && dynamicMoodIsland.settled) revealChip(item);
            }

            function revealSelected() {
                for (var i = 0; i < moodRepeater.count; ++i) {
                    var itm = moodRepeater.itemAt(i);
                    if (itm && itm.isSelected) { revealChip(itm); return; }
                }
            }

            function updateActiveIndicator() {
                for (var i = 0; i < moodRepeater.count; ++i) {
                    var itm = moodRepeater.itemAt(i);
                    if (itm && itm.isSelected) {
                        activeMoodIndicator.selX = itm.x;
                        activeMoodIndicator.selW = itm.width;
                        return;
                    }
                }
            }

            Component.onCompleted: Qt.callLater(updateActiveIndicator)
        }

        // Smart Auto-Collapse Timer: 4500ms idle timer
        Timer {
            id: autoCollapseTimer
            interval: 4500
            repeat: false
            running: false
            onTriggered: {
                if (headerRoot.isMoodIslandExpanded) {
                    headerRoot.isMoodIslandExpanded = false;
                }
            }
        }

        Connections {
            target: headerRoot
            function onIsMoodIslandExpandedChanged() {
                if (headerRoot.isMoodIslandExpanded) {
                    autoCollapseTimer.restart();
                    topMoodFlickable.updateActiveIndicator();
                } else {
                    autoCollapseTimer.stop();
                }
            }
        }
    }

    Connections {
        target: headerRoot
        function onSelectedMoodChanged() {
            topMoodFlickable.updateActiveIndicator();
        }
        function onMoodsChanged() {
            Qt.callLater(topMoodFlickable.updateActiveIndicator);
        }
    }

    Connections {
        target: I18n
        function onLocaleChanged() {
            Qt.callLater(topMoodFlickable.updateActiveIndicator);
        }
    }
}
