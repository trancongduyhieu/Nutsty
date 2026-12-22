import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick.Effects
// A module import (QML_IMPORT_PATH = app root, set by run.sh / launcher_win.py), not "./components":
// Quickshell serves relative imports as qs: URLs, which Qt's QML disk cache never stores, so every
// launch recompiled all components (~2 s). As file:// URLs they come from the cache.
import components
import "components/social_engine.js" as SocialEngine
import "components/playback_engine.js" as PlaybackEngine
import "components/lossless_logic.js" as LosslessLogic
import "components/lyrics_offset_logic.js" as LyricsOffset
import "components/equalizer_engine.js" as EqEngine
import "components/speed_pitch_engine.js" as SpeedPitch
import "components/notch_idle.js" as IdleGag
import "components/gacha_logic.js" as Gacha
import "components/friend_peek.js" as FriendPeek
import "components/shortcuts.js" as ShortcutKeys
import "components/os_notify.js" as OsNotify

Scope {
    id: appScope

    // Inter (OFL, assets/fonts) is Theme.fontFamily: registered here so Windows and AppImage
    // installs without a system Inter still get it. Static weights, since Qt matches them reliably.
    FontLoader { source: "assets/fonts/Inter-Regular.ttf" }
    FontLoader { source: "assets/fonts/Inter-Medium.ttf" }
    FontLoader { source: "assets/fonts/Inter-SemiBold.ttf" }
    FontLoader { source: "assets/fonts/Inter-Bold.ttf" }
    FontLoader { source: "assets/fonts/Inter-ExtraBold.ttf" }
    FontLoader { source: "assets/fonts/Inter-Black.ttf" }

    FloatingWindow {
        id: win
        objectName: "mainWindow"
        title: Quickshell.env("NUTSTY_PROFILE") ? ("Nutsty (" + Quickshell.env("NUTSTY_PROFILE") + ")") : "Nutsty"
        implicitWidth: Quickshell.env("NUTSTY_PROFILE") ? 810 : 1280
        implicitHeight: Quickshell.env("NUTSTY_PROFILE") ? 800 : 820
        color: "transparent"
        // Windows sign-in launch (`--background`): the tree loads hidden in the tray, so the
        // first click only has to show an already built window
        readonly property bool startHidden: Quickshell.env("NUTSTY_START_HIDDEN") === "1"
        visible: !win.startHidden

        // mpv is detached from short-lived playback commands; this per-window stdin lease lets
        // player_daemon stop only this profile's player after every UI window has exited.
        Process {
            id: playerOwnerProcess
            stdout: SplitParser {
                splitMarker: "\n"
                onRead: data => {
                    try {
                        var ready = JSON.parse(data);
                        if (ready.videoId === win.listenAlongPrebufferVid) {
                            ready.at = Date.now();
                            win.listenPrefix = ready;
                        }
                    } catch (e) {}
                }
            }
            command: Qt.platform.os === "windows"
                     ? [win.appDir + "/backend/player_daemon.py", "owner"]
                     : ["python3", win.appDir + "/backend/player_daemon.py", "owner"]
            stdinEnabled: true
            running: true
        }

        property bool isWindowActive: true
        // Set by launcher_win.py when D3D11 falls back to the CPU rasterizer (VMs without a GPU driver)
        readonly property bool softwareRendering: Quickshell.env("NUTSTY_SOFTWARE_RENDER") === "1"
        // Settings > Lite mode: "auto" follows softwareRendering, "on" / "off" force it either way.
        // Effects read liteMode, never softwareRendering directly
        property string liteModePreference: "auto"
        readonly property bool liteMode: liteModePreference === "on" || (liteModePreference === "auto" && softwareRendering)
        Binding { target: Theme; property: "scrollLiteMode"; value: win.liteMode }
        Connections {
            target: Theme
            function onScrollBackdropRequested() { win.triggerBackdropUpdate(); }
        }
        readonly property bool isWindowEffectivelyActive: win.visible && (typeof win.minimized !== "undefined" ? !win.minimized : true) && win.isWindowActive

        // Settings > "When you close the window": "widget" shows the 216x216 desktop widget,
        // "background" shows nothing but the taskbar and tray icons while the music plays on
        property string closeBehavior: "widget"
        readonly property var desktopBridge: Qt.platform.os === "windows" && typeof __NutstyBridge !== "undefined"
                                             ? __NutstyBridge : null
        property string appIconChoice: desktopBridge ? desktopBridge.appIconChoice() : "default"
        property string linuxCustomAppIconSource: ""
        readonly property string appIconCustomSource: desktopBridge ? desktopBridge.appIconCustomSource(win.appIconChoice) : win.linuxCustomAppIconSource
        property bool appIconFailed: false

        function selectAppIcon(choice) {
            win.appIconFailed = false;
            if (Qt.platform.os === "windows") {
                if (typeof __NutstyBridge !== "undefined" && __NutstyBridge.selectAppIcon(choice))
                    win.appIconChoice = choice;
                else
                    win.appIconFailed = true;
            } else {
                appIconProcess.run(choice);
            }
        }

        Connections {
            target: AppFonts
            function onEdited() { fontSave.restart(); }
        }
        Timer { id: fontSave; interval: 250; onTriggered: win.saveSettings() }

        Process {
            id: fontCopy
            property string result: ""
            property string roleKey: ""
            stdout: SplitParser { onRead: data => fontCopy.result = data.trim() }
            onExited: code => AppFonts.importFile(roleKey, code === 0 ? result : "")
        }

        Process {
            id: appIconProcess
            property string result: ""
            property bool saving: false

            function run(choice) {
                if (running) return;
                result = "";
                saving = !!choice;
                command = ["python3", win.appDir + "/backend/app_icons.py"];
                if (choice) command = command.concat([choice]);
                running = true;
            }

            Component.onCompleted: if (Qt.platform.os === "linux") Qt.callLater(run, "")
            stdout: SplitParser { onRead: data => appIconProcess.result = data.trim() }
            onExited: (code, status) => {
                if (code === 0 && status === 0 && result) {
                    const state = JSON.parse(result);
                    win.linuxCustomAppIconSource = state.customSource;
                    win.appIconChoice = state.choice;
                } else if (saving) {
                    win.appIconFailed = true;
                }
            }
        }
        // The widget's own X hid it for this background stretch; reset when the window comes back
        // (a hidden sign-in launch counts as dismissed: no widget pops onto the desktop at login)
        property bool widgetDismissed: win.startHidden
        // Closed or minimized. On Windows close only minimizes (keeps the taskbar button, issue #4)
        readonly property bool inBackground: !win.visible || (typeof win.minimized !== "undefined" && win.minimized)
        readonly property bool closeKeepsTaskbarButton: Qt.platform.os === "windows" && typeof win.showMinimized === "function"

        function sendToBackground() {
            if (win.closeKeepsTaskbarButton) win.showMinimized();
            else win.visible = false;
        }

        function quitNutsty() {
            win.sendOfflineSignal();
            if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && typeof __NutstyBridge.quitApp === "function") {
                __NutstyBridge.quitApp();
            } else {
                Qt.quit();
            }
        }

        function syncDesktopMusicWidget() {
            if (typeof desktopMusicWidget === "undefined" || !desktopMusicWidget) return;
            var show = win.inBackground && win.closeBehavior === "widget" && !win.widgetDismissed;
            if (desktopMusicWidget.visible === show) return;
            desktopMusicWidget.visible = show;
            if (show && typeof desktopMusicWidget.show === "function") desktopMusicWidget.show();
            if (!show && typeof desktopMusicWidget.hide === "function") desktopMusicWidget.hide();
        }
        onCloseBehaviorChanged: win.syncDesktopMusicWidget()
        onWidgetDismissedChanged: win.syncDesktopMusicWidget()

        Connections {
            target: Qt.application
            function onStateChanged() {
                win.isWindowActive = (Qt.application.state === Qt.ApplicationActive);
            }
        }

        Connections {
            target: win
            ignoreUnknownSignals: true
            function onActiveChanged() {
                if (typeof win.active !== "undefined") {
                    win.isWindowActive = Boolean(win.active);
                }
            }
        }

        onIsWindowEffectivelyActiveChanged: {
            win.bassPulseWake();
            if (!win.isWindowEffectivelyActive) {
                unfocusedPurgeTimer.restart();
            } else {
                unfocusedPurgeTimer.stop();
                win.triggerUserActiveBoost();
                spotifySync.windowActivated();
                if (win.currentView === "home") win.refreshFriendsFeedNow();
                if (typeof ytNowPlayingView !== "undefined" && ytNowPlayingView) {
                    ytNowPlayingView.updateActiveLyric(true);
                }
            }
        }

        onClosed: {
            win.sendToBackground();
        }

        Timer {
            id: unfocusedPurgeTimer
            interval: 15000
            repeat: false
            onTriggered: {
                if (!win.isWindowEffectivelyActive) {
                    var purgeXhr = new XMLHttpRequest();
                    purgeXhr.open("GET", (win.localApiUrl || "http://127.0.0.1:17890") + "/api/system/purge_ram", true);
                    try { purgeXhr.send(); } catch(e) {}
                    if (typeof gc === "function") {
                        try { gc(); } catch(e) {}
                    }
                    if (typeof __NutstyBridge !== "undefined" && __NutstyBridge) {
                        if (typeof __NutstyBridge.trimMemory === "function") {
                            try { __NutstyBridge.trimMemory(); } catch(e) {}
                        }
                        if (typeof __NutstyBridge.purge_working_set === "function") {
                            try { __NutstyBridge.purge_working_set(); } catch(e) {}
                        }
                    }
                }
            }
        }

        onInBackgroundChanged: {
            if (!win.inBackground) {
                unfocusedPurgeTimer.stop();
                win.triggerUserActiveBoost();
                // the friends feed polled slowly while hidden: show it fresh instead of up to 20 s old
                win.fetchFriendsNotesFast();
                win.widgetDismissed = false;
                win.syncDesktopMusicWidget();
                if (!statusProcess.running) {
                    statusProcess.command = [win.appDir + "/bin/nutsty-bridge", "status"];
                    statusProcess.running = true;
                }
                Qt.callLater(function() { if (typeof ytNowPlayingView !== "undefined" && ytNowPlayingView) ytNowPlayingView.updateActiveLyric(true); });
            } else {
                unfocusedPurgeTimer.restart();
                win.syncDesktopMusicWidget();
                var purgeXhr = new XMLHttpRequest();
                purgeXhr.open("GET", (win.localApiUrl || "http://127.0.0.1:17890") + "/api/system/purge_ram", true);
                try { purgeXhr.send(); } catch(e) {}
                if (typeof gc === "function") {
                    try { gc(); } catch(e) {}
                }
                if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && typeof __NutstyBridge.trimMemory === "function") {
                    try { __NutstyBridge.trimMemory(); } catch(e) {}
                }
            }
        }

        // Linux counterpart of the Windows EmptyWorkingSet trim: run.sh starts the UI in its own systemd
        // scope (NUTSTY_OWN_CGROUP=1), so writing memory.reclaim pushes only this window's idle pages to
        // swap/zram (~290 MB -> ~35 MB resident while hidden, ~0.2-0.9 s extra on the next open).
        // Skipped while mpv sits in the same cgroup (restarted from here): its audio buffers must stay hot.
        readonly property bool ownCgroup: Qt.platform.os === "linux" && Quickshell.env("NUTSTY_OWN_CGROUP") === "1"
        Timer {
            id: cgroupReclaimTimer
            interval: 30000
            repeat: true
            // a binding, so the hidden sign-in launch (hidden from the start, no change signal) trims too
            running: win.ownCgroup && win.inBackground
            onTriggered: {
                interval = 300000;  // first trim 30 s after hiding, then every 5 min while hidden
                if (!cgroupReclaimProc.running) cgroupReclaimProc.running = true;
            }
            onRunningChanged: if (!running) interval = 30000
        }
        Process {
            id: cgroupReclaimProc
            command: ["sh", "-c",
                "d=/sys/fs/cgroup$(cut -d: -f3 /proc/self/cgroup); [ -w \"$d/memory.reclaim\" ] || exit 0; "
                + "for p in $(cat \"$d/cgroup.procs\"); do [ \"$(cat /proc/$p/comm 2>/dev/null)\" = mpv ] && exit 0; done; "
                + "echo 1G > \"$d/memory.reclaim\" 2>/dev/null; exit 0"]
        }

        property var activeLyrics: (typeof ytNowPlayingView !== "undefined" && ytNowPlayingView) ? ytNowPlayingView.activeLyrics : []
        property var audioSpecs: null

    readonly property string appDir: Quickshell.env("NUTSTY_APP_DIR") || (Quickshell.env("HOME") + "/Applications/FrostifyLocal")

    property string currentView: "home" // "home", "library", "playlist", "search"
    property string previousView: "home"
    property string lastLibrarySubTab: "playlists" // "playlists", "favorites", "tracks" (Đã tải)
    property string lastLibraryView: "library"  // "library", "custom_playlist_detail"
    property var homeMoods: []
    property string selectedMood: "All"
    property var homeSections: []
    property var homeQuickPicks: []
    property var homeFeaturedPlaylists: []
    property bool isLoadingHome: false
    property string activePlaylistId: ""
    property string playingPlaylistId: ""
    property string playingSourceTitle: ""
    property bool isLoadingAudio: false
    // What the UI shows: during an AutoMix/crossfade hand-off the outgoing track is still audible,
    // so the play button keeps its pause icon instead of a loading spinner
    readonly property bool uiLoadingAudio: isLoadingAudio && mixActive === null
    // Playlist state lives in playlistStore (ADR-0007); these are read-only views for child components
    readonly property var selectedCustomPlaylist: playlistStore.selected

    property real trackChangeTimestamp: 0
    property real postLoadGraceTimestamp: 0
    property var moodCache: ({})
    property string pendingSearchQuery: ""
    property string pendingSearchMode: "online"

    property bool isAuthLoggedIn: false
    property string authAccountName: ""
    property string authAccountThumb: ""
    property string authAccountEmail: ""
    onAuthAccountEmailChanged: {
        if (win.authAccountEmail && win.authAccountEmail.includes("@")) {
            win.fetchFriendsDataFast();
            win.fetchFriendsNotesFast();
        }
    }
    property bool syncHistoryToGoogle: true
    property bool desktopLyricsEnabled: true
    // Windows: the wallpaper palette watcher only runs while desktop lyrics show (Linux: Noctalia drives it)
    onDesktopLyricsEnabledChanged: {
        if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && __NutstyBridge.setWallpaperWatch)
            __NutstyBridge.setWallpaperWatch(win.desktopLyricsEnabled);
    }
    // Desktop lyrics on screen (not covered by other apps), so worth a 25 FPS clock
    readonly property bool desktopLyricsLive: desktopLyricsEnabled && !desktopLyrics.occluded
    property bool taskbarLyricsEnabled: Qt.platform.os === "windows"
    // Discord "Listening to Nutsty" status; off until the user turns it on (it is public)
    property bool discordPresenceEnabled: false
    property string taskbarLyricsPlacement: "above" // "above" | "taskbar"
    property string taskbarLyricsAlign: "center"      // "center" | "left" | "right"
    property string taskbarLyricsVPos: "bottom"       // "bottom" | "top"
    onTaskbarLyricsEnabledChanged: {
        if (Qt.platform.os === "windows" && typeof __NutstyBridge !== "undefined" && typeof __NutstyBridge.notifyTaskbarLyricsState === "function") {
            __NutstyBridge.notifyTaskbarLyricsState(win.taskbarLyricsEnabled);
        }
    }
    onTaskbarLyricsPlacementChanged: {
        if (Qt.platform.os === "windows" && typeof __NutstyBridge !== "undefined" && typeof __NutstyBridge.setTaskbarLyricsPlacement === "function") {
            __NutstyBridge.setTaskbarLyricsPlacement(win.taskbarLyricsPlacement);
        }
    }
    onTaskbarLyricsAlignChanged: {
        if (Qt.platform.os === "windows" && typeof __NutstyBridge !== "undefined" && typeof __NutstyBridge.setTaskbarLyricsAlign === "function") {
            __NutstyBridge.setTaskbarLyricsAlign(win.taskbarLyricsAlign);
        }
    }
    property bool lyricsRomanizationEnabled: true
    // lyrics under the center notch (Settings > Lyrics)
    property bool notchLyricsEnabled: false
    // a friend's new song or note shows briefly in the notch (friend_peek.js)
    property bool notchFriendPeeksEnabled: true
    property var friendPeekState: FriendPeek.empty()
    onFriendsNotesChanged: {
        var r = FriendPeek.update(win.friendPeekState, win.friendsNotes, Date.now());
        win.friendPeekState = r.state;
        // only news: not while listening along (the faces are already in the notch), nor when off
        if (r.peek && win.notchFriendPeeksEnabled && !win.isCoListeningActive && win.visible)
            topHeader.pushFriendPeek(r.peek);
    }
    function openFriendPeek(peek, actionId) {
        if (!peek || !peek.friend) return;
        if (actionId === "listen") { win.startListeningAlong(peek.friend); return; }
        var list = win.mergedFriendsList || [];
        for (var i = 0; i < list.length; i++) {
            if (FriendPeek.keyOf(list[i]) === peek.key) { win.refreshFriendsFeedNow(); friendStoryModalLoader.ensure().openWithIndex(i); return; }
        }
    }
    property var kineticOptions: ({ set: "auto", peaks: "natural", doodles: "normal", film: true })   // preset 8 settings
    property bool animatedCoverEnabled: true
    // Crossfade & AutoMix (player_daemon.py crossfade_play / automix_plan)
    property bool crossfadeEnabled: false
    property int crossfadeSeconds: 6
    // Disk cache (Settings > Cache): size limit in MB (1-2 GB) and the latest usage report
    property int cacheLimitMb: 1536
    property var cacheUsage: null
    property bool cacheBusy: false
    property bool cacheClearPending: false
    function runCacheCommand(args) {
        if (cacheProc.running) {
            if (args[0] === "clear") { win.cacheClearPending = true; win.cacheBusy = true; }
            return;
        }
        win.cacheBusy = args[0] === "clear"; // only a user clean-up shows the busy state; limit trims run silently
        cacheProc.command = ["python3", "-u", win.appDir + "/backend/cache_manager.py"].concat(args);
        cacheProc.running = true;
    }
    property bool autoMixEnabled: false
    // Bass pulse (backend/bass_envelope.py): the artwork backdrop swells with the bass. Off by default
    property bool bassPulseEnabled: true
    // the center notch breathing with the bass (Settings); reads the same measured "hit" channel
    property bool notchBassEnabled: true
    // the Mixtape cassette peeking out from the center notch edge (Settings)
    property bool notchMixtapePeekEnabled: true
    // the song gacha: "off", "sometimes" (the notch offers a roll after a quiet while), or "always"
    // (also resting the pointer on the center notch brings the lever)
    property string gachaMode: "sometimes"
    // the bass is measured while either effect wants it
    readonly property bool bassWanted: bassPulseEnabled || notchBassEnabled || settingsModal.speakerVisible
    property var bassSlotsByKey: ({})        // track key -> {hit, body}, 0..255 per 25 ms, the last few tracks only
    property var bassFailedKeys: ({})        // measured and failed this session: not retried
    property string bassPrefetchKey: ""
    property real currentTimeStampMs: 0      // when currentTime was last read, for the backdrop's playhead
    onCurrentTimeChanged: currentTimeStampMs = Date.now()
    // {hit, body} of the playing track, or null
    readonly property var currentBassSlots: (bassWanted && currentTrack) ? (bassSlotsByKey[PlaybackEngine.trackKeyOf(currentTrack)] || null) : null
    function bassPulseWake() { if (bassWanted && isPlaying && isWindowEffectivelyActive) requestBassPulse(currentTrack, true); }
    onLiteModeChanged: bassPulseWake()
    onBassWantedChanged: bassPulseWake()
    property var autoMixPlan: null
    property string mixNextDurationKey: ""
    property real mixNextDuration: 0
    property string autoMixRequestedKey: ""
    property string crossfadeTriggeredKey: ""
    property bool crossfadeArmed: false
    property var crossfadeArmedPlan: null
    property double crossfadeArmedAt: 0
    property string crossfadeHandoverPath: ""
    property double crossfadeHandoverUntil: 0
    property string lastMpvPath: ""
    property string lastMpvPathKey: ""      // track that lastMpvPath belongs to
    property string staleStatusPath: ""     // previous song's mpv path, ignored until mpv opens the new one
    property string streamRecoverKey: ""    // song whose mid-song stream drop was already sent to the backend
    property string loadFailKey: ""         // play that never opened and was already skipped (skipUnplayable)
    property int loadFailStreak: 0          // songs skipped in a row for not opening
    property string autoAdvanceTrackKey: "" // song the queue moved on to by itself (track_change carries `auto`)
    property string autoReplayTrackKey: ""
    property var shuffleNextPick: null
    // AutoMix transition card state (Now Playing): the upcoming blend and the one in progress
    property var mixUpcoming: null
    property var mixActive: null
    property string coverPrefetchKey: ""
    function prefetchTrackCover(trk) {
        if (typeof ytNowPlayingView !== "undefined" && ytNowPlayingView) ytNowPlayingView.prefetchCoverArt(trk);
    }
    // AutoMix backdrop hand-over: the liquid background keeps the outgoing artwork until the audio
    // blend starts, then floods to the new one along the blend (-1 = not mixing, normal crossfade)
    property real mixBackdropP: -1
    FrameAnimation {
        running: win.mixActive !== null
        onTriggered: {
            var m = win.mixActive;
            var t = Date.now();
            if (!m || t > m.blendAtMs + m.durMs + 400 || PlaybackEngine.trackKeyOf(win.currentTrack) !== m.toKey) { win.mixBackdropP = -1; win.mixActive = null; return; }
            win.mixBackdropP = Math.max(0, Math.min(1, (t - m.blendAtMs) / Math.max(500, m.durMs)));
        }
    }
    property int desktopLyricsPreset: 2 // id from components/LyricsPresets.qml
    property int desktopLyricsCustomX: -1
    property int desktopLyricsCustomY: -1
    property var desktopLyricsWallpaperPositions: ({})
    SleepTimerController {
        id: sleepTimerController
        currentTime: win.currentTime
        totalDuration: win.totalDuration
        appDir: win.appDir
        onTimerFinished: win.isPlaying = false
    }

    property alias isSleepTimerActive: sleepTimerController.isActive
    property alias sleepTimerRemainingSeconds: sleepTimerController.remainingSeconds
    property alias sleepTimerMode: sleepTimerController.mode
    property alias sleepTimerFadeTriggered: sleepTimerController.fadeTriggered
    property alias sleepTimerFade: sleepTimerController.fade
    readonly property int sleepTimerTotalSeconds: sleepTimerController.totalSeconds
    readonly property bool sleepTimerVolumeLocked: sleepTimerController.volumeLocked
    property string currentLanguage: I18n.locale
    property string streamingQuality: "high_opus"
    // Tidal lossless (the user's own Tidal account). dacOutputMode stands alone: local FLAC uses it too.
    property bool losslessEnabled: false
    property string losslessQuality: "lossless"
    property bool losslessQualityChosen: false
    property string dacOutputMode: "shared"
    property var tidalStatus: null
    property bool autoMixBeforeLossless: true
    readonly property bool isWindowsPlatform: Qt.platform.os === "windows"
    property bool coListeningWasActive: false
    property string downloadQuality: "high_opus"
    property string spotifySpdc: ""
    property string lyricsSource: "auto"
    // per-song lyrics offset (liner "Lyrics offset"), ms keyed by LyricsOffset.trackKey; + = later
    property var lyricsOffsets: ({})
    readonly property int lyricsOffsetMs: LyricsOffset.offsetFor(lyricsOffsets, LyricsOffset.trackKey(currentTrack))
    readonly property real lyricsTime: LyricsOffset.lyricTime(currentTime, lyricsOffsetMs)
    function setLyricsOffset(ms) {
        var key = LyricsOffset.trackKey(win.currentTrack);
        if (!key) return;
        win.lyricsOffsets = LyricsOffset.withOffset(win.lyricsOffsets, key, ms);
        lyricsOffsetSaveTimer.restart();
    }
    function adjustLyricsOffset(deltaMs) { win.setLyricsOffset(win.lyricsOffsetMs + deltaMs); }
    // a burst of +/- clicks is written once
    Timer { id: lyricsOffsetSaveTimer; interval: 600; repeat: false; onTriggered: win.saveSettings() }
    property string canvasPreference: "apple_first"
    property real liquidGlassBlur: 0.5
    property real liquidGlassDisplacement: 30.0
    property real liquidGlassBevelWidth: 21.0
    property real liquidGlassAberration: 0.065
    property real liquidGlassColorBleed: 0.94
    readonly property bool isAnyModalOpen: (typeof settingsModal !== "undefined" && settingsModal.visible)
                                        || (typeof spotifyImportModal !== "undefined" && spotifyImportModal.visible)
                                        || manageFriendsModalLoader.shown
                                        || friendStoryModalLoader.shown
                                        || userNoteDetailModalLoader.shown
                                        || (typeof postNoteModal !== "undefined" && postNoteModal.visible)
                                        || (typeof playlistTrackSearchModal !== "undefined" && playlistTrackSearchModal.visible)
                                        || (typeof friendRequestsPopover !== "undefined" && friendRequestsPopover.visible)
                                        || (typeof coListenersPopover !== "undefined" && coListenersPopover.visible)
                                        || mixtapeViewLoader.shown
    property int mixtapeNewCount: 0
    property color mixtapeLeadColor: "#deb06c"
    // the render index of the newest unopened tape (-1: none), and where the room's pictures live once
    // downloaded: the notch slides that very tape out, or the bundled blank one before the pack is here
    property int mixtapeLeadArt: -1
    property string mixtapeLeadSender: ""
    property string mixtapeArtBase: ""
    property string mixtapeArtExt: ".webp"
    property bool mixtapeFirstRunSeen: true
    property bool mixtapeSeekLocked: false

    function refreshMixtapeInbox() {
        var email = win.getCurrentUserEmail();
        var profile = (Quickshell.env("NUTSTY_PROFILE") || "").toLowerCase();
        var qs = "?user_email=" + encodeURIComponent(email) + (profile ? ("&profile=" + encodeURIComponent(profile)) : "");
        var xhr = new XMLHttpRequest();
        xhr.open("GET", win.localApiUrl + "/api/mixtapes/inbox" + qs, true);
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200) return;
            try {
                var res = JSON.parse(xhr.responseText);
                if (res && res.success) {
                    win.mixtapeNewCount = Number(res.new_count || 0);
                    if (res.lead_color) win.mixtapeLeadColor = res.lead_color;
                    win.mixtapeLeadArt = res.lead_art !== undefined ? Number(res.lead_art) : -1;
                    win.mixtapeLeadSender = res.lead_sender || "";
                    win.mixtapeFirstRunSeen = Boolean(res.first_run_seen);
                }
            } catch (e) {}
        };
        xhr.send();
        var ax = new XMLHttpRequest();
        ax.open("GET", win.localApiUrl + "/api/mixtape/assets/status", true);
        ax.onreadystatechange = function() {
            if (ax.readyState !== XMLHttpRequest.DONE || ax.status !== 200) return;
            try {
                var st = JSON.parse(ax.responseText);
                win.mixtapeArtBase = st && st.ready && st.base_url ? st.base_url : "";
                if (st && st.ext) win.mixtapeArtExt = st.ext;
            } catch (e) {}
        };
        ax.send();
    }
    function dismissMixtapeFirstRun() {
        win.mixtapeFirstRunSeen = true;
        var xhr = new XMLHttpRequest();
        xhr.open("POST", win.localApiUrl + "/api/mixtapes/shelf", true);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.send(JSON.stringify({
            first_run_seen: true,
            user_email: win.getCurrentUserEmail(),
            profile: (Quickshell.env("NUTSTY_PROFILE") || "").toLowerCase()
        }));
    }
    function openMixtapeShelf() {
        win.mixtapeFirstRunSeen = true;
        win.isNowPlayingOpen = false;
        if (win.mixtapePerf) { win.mixtapePerfT0 = Date.now(); console.log("MXPERF open"); }
        var v = mixtapeViewLoader.ensure();
        v.perfT0 = win.mixtapePerfT0;
        if (win.mixtapePerf) console.log("MXPERF view ready", Date.now() - win.mixtapePerfT0);
        v.openShelf();
        if (win.mixtapePerf) console.log("MXPERF openShelf returned", Date.now() - win.mixtapePerfT0);
    }
    // NUTSTY_PERF=1: log every frame longer than 24 ms for 5 s after the room is asked for
    readonly property bool mixtapePerf: Quickshell.env("NUTSTY_PERF") === "1"
    property real mixtapePerfT0: 0
    FrameAnimation {
        running: win.mixtapePerf && win.mixtapePerfT0 > 0
        property real last: 0
        onTriggered: {
            var n = Date.now();
            if (last > 0 && n - last > 24) console.log("MXPERF gap", n - last, "at", n - win.mixtapePerfT0);
            last = n;
            if (n - win.mixtapePerfT0 > 5000) { win.mixtapePerfT0 = 0; last = 0; console.log("MXPERF done"); }
        }
    }
    function openMixtapeForFriend(friendObj) {
        win.mixtapeFirstRunSeen = true;
        win.isNowPlayingOpen = false;
        mixtapeViewLoader.ensure().openRecordForFriend(friendObj);
    }
    Timer {
        id: mixtapeBootTimer
        interval: 2200
        running: true
        repeat: false
        onTriggered: win.refreshMixtapeInbox()
    }
    property bool showSidebar: true
    property var friendsNotes: []
    property var friendsList: []
    property var friendsDetails: []

    readonly property var mergedFriendsList: {
        var notes = win.friendsNotes || [];
        var details = win.friendsDetails || [];
        if (!details || details.length === 0) return notes;
        if (!notes || notes.length === 0) {
            return details.map(function(f) {
                return {
                    user_id: f.id || f.user_id || "",
                    tag: f.tag || f.email || "",
                    email: f.email || f.tag || "",
                    name: f.name || f.username || "Friend",
                    user_name: f.name || f.username || "Friend",
                    avatar: f.avatar || f.avatar_url || "",
                    avatar_url: f.avatar || f.avatar_url || "",
                    is_online: Boolean(f.is_online),
                    now_playing: f.now_playing || null,
                    note_text: (f.note && f.note.note_text) ? f.note.note_text : "",
                    track: (f.note && f.note.track) ? f.note.track : null,
                    created_at: (f.note && f.note.created_at) ? f.note.created_at : 0,
                    is_friend: true
                };
            });
        }

        var result = notes.slice();
        var seenIds = {};
        for (var i = 0; i < notes.length; i++) {
            var n = notes[i];
            var nid = (n.user_id || n.id || "").toLowerCase();
            var ntag = (n.tag || n.email || n.user_email || "").toLowerCase();
            if (nid) seenIds[nid] = true;
            if (ntag) seenIds[ntag] = true;
        }

        for (var j = 0; j < details.length; j++) {
            var f = details[j];
            var fid = (f.id || f.user_id || "").toLowerCase();
            var ftag = (f.tag || f.email || "").toLowerCase();
            if ((!fid || !seenIds[fid]) && (!ftag || !seenIds[ftag])) {
                result.push({
                    user_id: f.id || f.user_id || "",
                    tag: f.tag || f.email || "",
                    email: f.email || f.tag || "",
                    name: f.name || f.username || "Friend",
                    user_name: f.name || f.username || "Friend",
                    avatar: f.avatar || f.avatar_url || "",
                    avatar_url: f.avatar || f.avatar_url || "",
                    is_online: Boolean(f.is_online),
                    now_playing: f.now_playing || null,
                    note_text: (f.note && f.note.note_text) ? f.note.note_text : "",
                    track: (f.note && f.note.track) ? f.note.track : null,
                    created_at: (f.note && f.note.created_at) ? f.note.created_at : 0,
                    is_friend: true
                });
                if (fid) seenIds[fid] = true;
                if (ftag) seenIds[ftag] = true;
            }
        }
        return result;
    }
    property var pendingFriendRequests: []
    property int unreadFriendRequestsCount: 0
    property var myLatestNote: null
    property var listeningAlongFriend: null
    property real pendingListenAlongSeekPosition: 0.0
    property double pendingListenAlongSeekAt: 0
    property var listenPrefix: null
    property string listenAlongPrebufferVid: ""
    property double lastHostSwitchTimestamp: 0
    property real lastTrackSwitchTimestamp: 0.0
    property double playEpoch: 0  // millisecond timestamps exceed the QML int range
    property string reconciledTrackId: ""
    property real lastSeekTimestamp: 0.0
    property var roomSeekTimer: roomSeekCommit
    property var receivedSeekStamps: ({})
    Timer {
        id: roomSeekCommit
        interval: 300
        property real targetSec
        onTriggered: PlaybackEngine.seekAudio(win, targetSec, true)
    }
    property double lastManualSeekTimestamp: 0
    property real lastManualSeekPosition: 0
    property bool isPendingTrackSwitch: false
    property var seekDebounceTimer: seekDebounceTimer
    property var rapidNavDebounceTimer: rapidNavDebounceTimer
    property string toastMessage: ""
    property string toastKind: "info"
    property bool toastVisible: false
    property NotificationStore notificationStore: NotificationStore {}
    property string localApiUrl: "http://127.0.0.1:17890"
    property string notesApiUrl: Quickshell.env("NUTSTY_WORKER_URL") || "http://127.0.0.1:17890"
    // Single version source: the VERSION file at the app root. Read blocking so it is set before settings load
    // (loadSettings compares lastSeenVersion with it to decide on the "What's new" dialog)
    readonly property string bundledVersion: versionFile.text().trim().replace(/^[vV]/, "") || "0.0.0"
    property string appVersion: bundledVersion
    property string latestVersion: appVersion
    property string lastSeenVersion: appVersion
    property bool hasAppUpdate: false
    property bool isCheckingUpdate: false
    property string updateUrl: ""
    property string updateReleaseNotes: ""
    property var appUpdateInfo: null
    property bool isDownloadingUpdate: false
    property real updateDownloadProgress: 0.0
    // Latest /api/update/status (phase, bytes, speed, plan); the update dialog draws from it
    property var updateState: ({})
    property real updatePackageBytes: 0
    // Test flag (open_settings?mock=1): the update dialog runs a fake plan and download, no network
    property bool updateDemo: false
    property real demoProgress: 0
    // False until the backend has acknowledged "start", so an early poll cannot answer with the old "planned" state
    property bool updateStartAcked: false
    readonly property bool updatePolling: !updateDemo && (updateState && updateState.status === "planning" || (isDownloadingUpdate && updateStartAcked))
    property string updateStatusMessage: ""
    property real lastNowPlayingSyncTime: 0
    property bool isFetchingNotesFast: false
    property bool isSyncingFromFriend: false
    property var pendingGuestTrack: null
    property double lastHostPresenceStamp: 0
    property double lastHostPresenceRelayAt: 0
    property var periodicDrift: null
    property double lastDriftCorrectionStamp: 0
    property double lastDriftCorrectionAt: 0
    property double streamRecoverAt: 0
    property string legacyRoomSelectionKey: ""
    property double legacyRoomEndSince: 0
    property string idleAudioTrackKey: ""
    property double lastIdleGuestReloadAt: 0
    property string lastHostRoomQueueKey: ""
    property double lastHostRoomQueueAt: 0
    property var pendingHostRoomQueue: null
    property var activeCoListeners: []
    property var activeCoListenersDetails: []
    // IPC testPerch: pretend faces on the notch, kept apart so the real binding is never overwritten
    property var testPerchPeers: []
    readonly property bool isCoListeningActive: (win.listeningAlongFriend !== null && win.listeningAlongFriend !== undefined) || (win.activeCoListeners && win.activeCoListeners.length > 0)
    readonly property bool isContextMenuActive: trackContextMenu.isOpen || trackContextMenu.closingGuard

    readonly property var customPlaylists: playlistStore.customPlaylists
    readonly property var playlists: (libLoader.playlists || []).concat(playlistStore.customPlaylists || [])
    property var allTracks: []
    property var currentTracks: []
    property var browsingTracks: []
    property int selectedPlaylistIndex: 0
    property string currentTab: "all"
    property var ytMusicTracks: []
    property bool isSearchingYT: false
    property string lastYTQuery: ""
    property string mainSectionTitle: "Downloads"
    property var currentArtistData: null
    property var artistHistoryStack: []
    property bool isLoadingArtist: false
    property var followedArtists: []
    property color wallpaperAccentColor: "#f4afb3"
    property color songAccentColor: win.wallpaperAccentColor
    readonly property color effectiveAccentColor: (win.currentTrack && win.isPlaying && win.songAccentColor) ? win.songAccentColor : win.wallpaperAccentColor
    property color accentColor: effectiveAccentColor
    Behavior on accentColor {
        ColorAnimation {
            duration: 400
            easing.type: Easing.InOutQuad
        }
    }
    property string currentWallpaperPath: ""
    onCurrentWallpaperPathChanged: {
        if (currentWallpaperPath) {
            syncLyricsPositionForWallpaper(currentWallpaperPath);
        }
    }

    function getWallpaperKey(path) {
        if (!path || typeof path !== "string" || path.trim() === "") return "default";
        var clean = path.trim().replace(/\\/g, "/");
        var parts = clean.split("/");
        var filename = parts[parts.length - 1];
        return filename || "default";
    }

    function formatFileUrl(path) {
        if (!path || typeof path !== "string" || path.trim() === "") return "";
        if (path.startsWith("file:") || path.startsWith("http:") || path.startsWith("https:") || path.startsWith("qrc:")) return path;
        var clean = path.trim().replace(/\\/g, "/");
        if (!clean.startsWith("/") && !/^[A-Za-z]:\//.test(clean)) {
            clean = win.appDir + "/" + clean;
        }
        return clean.startsWith("/") ? ("file://" + clean) : ("file:///" + clean);
    }

    function syncLyricsPositionForWallpaper(wpPath) {
        var wpKey = getWallpaperKey(wpPath);
        if (win.desktopLyricsWallpaperPositions && win.desktopLyricsWallpaperPositions[wpKey]) {
            var saved = win.desktopLyricsWallpaperPositions[wpKey];
            if (saved && saved.x !== undefined && saved.y !== undefined) {
                win.desktopLyricsCustomX = Number(saved.x);
                win.desktopLyricsCustomY = Number(saved.y);
                return;
            }
        }
        win.desktopLyricsCustomX = -1;
        win.desktopLyricsCustomY = -1;
    }

    property var categorizedSearchData: null
    property string searchViewMode: "results" // "results", "suggestions"
    property var searchSuggestions: []
    property var searchRecommendedSuggestions: []
    property var trackBeforeNotePreview: null
    property bool wasPlayingBeforeNotePreview: false
    property var queueBeforeNotePreview: null

    Process {
        id: songPaletteProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                if (!data || data.trim() === "") return;
                try {
                    var parsed = JSON.parse(data);
                    if (songPaletteProc.forUrl !== win.paletteRequestUrl) return;
                    if (parsed && parsed.highlightColor && parsed.highlightColor.trim() !== "") {
                        win.songAccentColor = parsed.highlightColor;
                    }
                } catch(e) {}
            }
        }
        property string forUrl: ""
    }
    // Cover the last palette request was for: answers for an earlier song (fast skips) are dropped
    property string paletteRequestUrl: ""

    function getTrackCoverUrl(trk) {
        if (!trk) return "";
        if (trk.cover && typeof trk.cover === "string" && trk.cover.trim() !== "") return trk.cover.trim();
        if (trk.image && typeof trk.image === "string" && trk.image.trim() !== "") return trk.image.trim();
        if (trk.artUrl && typeof trk.artUrl === "string" && trk.artUrl.trim() !== "") return trk.artUrl.trim();
        if (trk.thumbnail && typeof trk.thumbnail === "string" && trk.thumbnail.trim() !== "") return trk.thumbnail.trim();
        if (win.currentResolvedCover && win.isSameTrack(trk, win.currentTrack)) return win.currentResolvedCover;
        return "";
    }

    function fetchSongPalette(imgUrl) {
        if (!imgUrl || typeof imgUrl !== "string" || imgUrl.trim() === "") {
            win.paletteRequestUrl = "";
            win.songAccentColor = win.wallpaperAccentColor;
            return;
        }
        win.paletteRequestUrl = imgUrl;
        var xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:17890/api/palette?url=" + encodeURIComponent(imgUrl));
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (win.paletteRequestUrl !== imgUrl) return;
                if (xhr.status === 200) {
                    try {
                        var parsed = JSON.parse(xhr.responseText);
                        if (parsed && parsed.highlightColor && parsed.highlightColor.trim() !== "") {
                            win.songAccentColor = parsed.highlightColor;
                            return;
                        }
                    } catch(e) {}
                }
                // Fallback to native Rust CLI process if auth_server is not reachable
                if (!songPaletteProc.running) {
                    songPaletteProc.forUrl = imgUrl;
                    songPaletteProc.command = [
                        win.appDir + "/bin/nutsty-bridge",
                        "palette",
                        imgUrl
                    ];
                    songPaletteProc.running = true;
                }
            }
        };
        xhr.send();
    }

    Timer {
        id: ytSearchDebounce
        interval: 500
        repeat: false
        onTriggered: {
            if (win.currentTab === "ytmusic") {
                win.performYTSearch(win.lastYTQuery);
            }
        }
    }

    Timer {
        id: suggestionsDebounce
        interval: 120
        repeat: false
        onTriggered: {
            if (win.pendingSearchMode === "online") {
                win.fetchSearchSuggestions(win.pendingSearchQuery);
            } else {
                win.filterLocalSuggestions(win.pendingSearchQuery);
            }
        }
    }

    property var suggestionsCache: ({})

    Process {
        id: searchSuggestionsProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                try {
                    var res = JSON.parse(data);
                    if (Array.isArray(res)) {
                        topHeader.suggestions = res;
                        if (searchView) searchView.suggestions = res;
                    } else if (res && typeof res === "object") {
                        topHeader.suggestions = res.queries || [];
                        if (searchView) {
                            searchView.suggestions = res.queries || [];
                            searchView.recommendedSuggestions = res.recommended || [];
                        }
                    }
                } catch(e) {}
            }
        }
    }

    function fetchSearchSuggestions(q) {
        console.log("[DEBUG] fetchSearchSuggestions called with q=" + q);
        if (!q || q.trim() === "") {
            win.searchSuggestions = [];
            win.searchRecommendedSuggestions = [];
            topHeader.suggestions = [];
            return;
        }
        var cleanQ = q.trim();
        if (win.suggestionsCache && win.suggestionsCache[cleanQ]) {
            var cached = win.suggestionsCache[cleanQ];
            console.log("[DEBUG] fetchSearchSuggestions cache hit: " + JSON.stringify(cached));
            win.searchSuggestions = cached.queries || [];
            win.searchRecommendedSuggestions = cached.recommended || [];
            topHeader.suggestions = cached.queries || [];
            return;
        }

        try {
            var xhr = new XMLHttpRequest();
            var url = "http://127.0.0.1:17890/api/suggestions?q=" + encodeURIComponent(cleanQ);
            console.log("[DEBUG] Sending XHR to " + url);
            xhr.open("GET", url, true);
            xhr.onreadystatechange = function() {
                console.log("[DEBUG] XHR readyState=" + xhr.readyState + " status=" + xhr.status);
                if (xhr.readyState === XMLHttpRequest.DONE) {
                    if (xhr.status === 200) {
                        try {
                            var res = JSON.parse(xhr.responseText);
                            var queries = [];
                            var recs = [];
                            if (Array.isArray(res)) {
                                queries = res;
                            } else if (res && typeof res === "object") {
                                queries = res.queries || [];
                                recs = res.recommended || [];
                            }
                            if (!win.suggestionsCache) win.suggestionsCache = {};
                            win.suggestionsCache[cleanQ] = { queries: queries, recommended: recs };
                            win.searchSuggestions = queries;
                            win.searchRecommendedSuggestions = recs;
                            topHeader.suggestions = queries;
                            console.log("[DEBUG] Got " + queries.length + " queries and " + recs.length + " recs");
                        } catch(e) {
                            console.error("Parse suggestions error: " + e);
                        }
                    } else {
                        console.log("[DEBUG] XHR status not 200, fallback to python CLI");
                        searchSuggestionsProc.running = false;
                        searchSuggestionsProc.command = ["python3", "-u", win.appDir + "/backend/ytmusic_helper.py", "suggestions", cleanQ];
                        searchSuggestionsProc.running = true;
                    }
                }
            };
            xhr.onerror = function(err) {
                console.log("[DEBUG] XHR error: " + err);
                searchSuggestionsProc.running = false;
                searchSuggestionsProc.command = ["python3", "-u", win.appDir + "/backend/ytmusic_helper.py", "suggestions", cleanQ];
                searchSuggestionsProc.running = true;
            };
            xhr.send();
        } catch(xhrErr) {
            console.log("[DEBUG] XHR exception: " + xhrErr + ", fallback to CLI");
            searchSuggestionsProc.running = false;
            searchSuggestionsProc.command = ["python3", "-u", win.appDir + "/backend/ytmusic_helper.py", "suggestions", cleanQ];
            searchSuggestionsProc.running = true;
        }
    }

    function filterLocalSuggestions(q) {
        if (!q || q.trim() === "") {
            topHeader.suggestions = [];
            return;
        }
        var lower = q.toLowerCase();
        var matches = [];
        for (var i = 0; i < win.allTracks.length; i++) {
            var t = win.allTracks[i];
            var name = t.name || t.title || "";
            if (name.toLowerCase().includes(lower) && matches.indexOf(name) === -1) {
                matches.push(name);
                if (matches.length >= 8) break;
            }
        }
        topHeader.suggestions = matches;
    }

    Process {
        id: ytSearchProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                try {
                    var obj = JSON.parse(data);
                    if (obj && typeof obj === "object") {
                        if (win.lastYTQuery && obj.query && obj.query.trim().toLowerCase() !== win.lastYTQuery.trim().toLowerCase()) {
                            return;
                        }
                        win.categorizedSearchData = obj;
                        var songs = obj.songs || [];
                        win.ytMusicTracks = songs;
                        win.browsingTracks = songs;
                        win.currentView = "search";
                        win.searchViewMode = "results";
                        searchView.viewMode = "results";
                        mainGrid.sectionTitle = I18n.tr("Kết quả cho", "Results for") + ' "' + (win.lastYTQuery || I18n.tr("Tìm kiếm", "Search")) + '"';
                    }
                } catch(e) {
                    console.log("ytSearchProc error:", e);
                } finally {
                    win.isSearchingYT = false;
                }
            }
        }
        onExited: {
            win.isSearchingYT = false;
        }
    }

    function performYTSearch(q) {
        win.isSearchingYT = true;
        win.searchViewMode = "results";
        if (win.currentView !== "search" && win.currentView !== "playlist") {
            win.previousView = win.currentView;
        }
        win.currentView = "search";
        win.lastYTQuery = q || "Trending";
        if (q && q !== "Trending" && typeof searchView !== "undefined" && searchView) {
            if (typeof searchView.addSearchHistory === "function") {
                searchView.addSearchHistory(q);
            }
            searchView.searchInputText = q;
        }
        mainGrid.sectionTitle = I18n.tr("Kết quả cho", "Results for") + ' "' + win.lastYTQuery + '"';
        ytSearchProc.running = false;
        ytSearchProc.command = ["python3", "-u", win.appDir + "/backend/ytmusic_helper.py", "categorized_search", win.lastYTQuery];
        ytSearchProc.running = true;
    }

    function filterLocalSearch(q) {
        win.currentView = "library";
        if (!q || q.trim() === "") {
            mainGrid.sectionTitle = "Downloads & Local Library";
            win.browsingTracks = win.allTracks;
            return;
        }
        mainGrid.sectionTitle = I18n.tr("Tìm trong máy", "Local Search") + ': "' + q + '"';
        var lower = q.toLowerCase();
        win.browsingTracks = win.allTracks.filter(t => (t.name && t.name.toLowerCase().includes(lower)) || (t.artist && t.artist.toLowerCase().includes(lower)));
    }

    function applyHomeFeedData(res) {
        if (!res) return false;
        var hasContent = false;
        if (res.moods && Array.isArray(res.moods) && res.moods.length > 0) {
            win.homeMoods = res.moods;
        }
        if (res.sections && Array.isArray(res.sections) && res.sections.length > 0) {
            win.homeSections = res.sections;
            hasContent = true;
        }
        if (res.quick_picks && Array.isArray(res.quick_picks) && res.quick_picks.length > 0) {
            win.homeQuickPicks = res.quick_picks;
            hasContent = true;
        }
        if (res.featured_playlists && Array.isArray(res.featured_playlists) && res.featured_playlists.length > 0) {
            win.homeFeaturedPlaylists = res.featured_playlists;
            hasContent = true;
        }
        win.moodCache["All"] = {
            sections: win.homeSections,
            quick_picks: win.homeQuickPicks,
            featured_playlists: win.homeFeaturedPlaylists
        };
        if (res.preloaded_moods) {
            for (var m in res.preloaded_moods) {
                win.moodCache[m] = res.preloaded_moods[m];
            }
        }
        if (hasContent) {
            win.isLoadingHome = false;
            homeLoadingSafetyTimer.stop();
            return true;
        }
        return false;
    }

    Process {
        id: cacheProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                try { win.cacheUsage = JSON.parse(data); } catch (e) { console.log("cacheProc parse error:", e); }
            }
        }
        onExited: {
            if (win.cacheClearPending) {
                // a limit trim was running when the user hit Clean up: stay busy and run the clean-up next
                win.cacheClearPending = false;
                Qt.callLater(() => win.runCacheCommand(["clear"]));
            } else {
                win.cacheBusy = false;
            }
        }
    }

    // Playlist backup (Settings > Playlist backup): export / import a JSON file via playlist_manager.py
    property bool playlistBackupBusy: false
    property string playlistBackupAction: ""
    function runPlaylistBackup(action, fileUrl) {
        if (playlistBackupProc.running || !fileUrl) return;
        win.playlistBackupAction = action;
        win.playlistBackupBusy = true;
        playlistBackupProc.gotResult = false;
        playlistBackupProc.command = ["python3", "-u", win.appDir + "/backend/playlist_manager.py", action, String(fileUrl)];
        playlistBackupProc.running = true;
    }
    function playlistBackupErrorText(code) {
        if (code === "invalid_json") return I18n.tr("File bị hỏng hoặc không phải JSON", "The file is damaged or not JSON");
        if (code === "unsupported") return I18n.tr("File này không phải bản sao lưu danh sách phát của Nutsty", "This file is not a Nutsty playlist backup");
        if (code === "not_found") return I18n.tr("Không tìm thấy file", "File not found");
        if (code === "too_large") return I18n.tr("File quá lớn (tối đa 50 MB)", "File is too large (50 MB max)");
        if (code === "write_failed") return I18n.tr("Không ghi được file, hãy chọn thư mục khác", "Could not write the file, try another folder");
        return I18n.tr("Có lỗi xảy ra, hãy thử lại", "Something went wrong, please try again");
    }

    Process {
        id: playlistBackupProc
        property bool gotResult: false
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                var res = null;
                try { res = JSON.parse(data); } catch (e) { return; }
                playlistBackupProc.gotResult = true;
                if (!res || !res.success) {
                    win.notify("error", win.playlistBackupErrorText(res ? res.error : ""));
                } else if (win.playlistBackupAction === "export") {
                    win.notify("library", I18n.tr("Đã xuất " + res.playlists + " danh sách phát, " + (res.likedSongs || 0) + " bài yêu thích, " + (res.downloads || 0) + " bài đã tải",
                                          "Exported " + res.playlists + " playlists, " + (res.likedSongs || 0) + " liked songs, " + (res.downloads || 0) + " downloaded songs"));
                } else {
                    var likedAdded = res.likedAdded || 0;
                    var changed = res.added + res.updated + res.favoritesAdded + likedAdded;
                    win.notify("library", changed === 0
                        ? I18n.tr("Không có gì mới, thư viện đã đầy đủ", "Nothing new, your library is already up to date")
                        : I18n.tr("Đã nhập " + res.added + " danh sách mới, bổ sung " + res.tracksAdded + " bài, " + likedAdded + " bài yêu thích",
                                  "Imported " + res.added + " new playlists, " + res.tracksAdded + " added songs, " + likedAdded + " liked songs"));
                    if (res.added + res.updated + res.favoritesAdded > 0) playlistStore.reload();
                    if (likedAdded > 0) likedSongsFileView.reload();
                }
            }
        }
        onExited: {
            win.playlistBackupBusy = false;
            if (!gotResult) win.notify("error", win.playlistBackupErrorText(""));
        }
    }

    Process {
        id: homeProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                try {
                    var res = JSON.parse(data);
                    win.applyHomeFeedData(res);
                } catch(e) {
                    console.log("homeProc parse error:", e);
                } finally {
                    win.isLoadingHome = false;
                    homeLoadingSafetyTimer.stop();
                }
            }
        }
        onExited: {
            win.isLoadingHome = false;
            homeLoadingSafetyTimer.stop();
        }
    }

    Timer {
        id: homeLoadingSafetyTimer
        interval: 15000
        repeat: false
        onTriggered: {
            if (win.isLoadingHome) {
                win.isLoadingHome = false;
            }
        }
    }

    Process {
        id: moodProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                try {
                    var res = JSON.parse(data);
                    var qp = (res.quick_picks && Array.isArray(res.quick_picks)) ? res.quick_picks : [];
                    var fp = (res.featured_playlists && Array.isArray(res.featured_playlists)) ? res.featured_playlists : (Array.isArray(res) ? res : []);
                    var sec = (res.sections && Array.isArray(res.sections)) ? res.sections : [];
                    win.moodCache[win.selectedMood] = {
                        sections: sec,
                        quick_picks: qp,
                        featured_playlists: fp
                    };
                    win.homeSections = sec;
                    win.homeQuickPicks = qp;
                    win.homeFeaturedPlaylists = fp;
                } catch(e) {
                    console.log("moodProc error:", e);
                } finally {
                    win.isLoadingHome = false;
                }
            }
        }
        onExited: {
            win.isLoadingHome = false;
        }
    }

    Process {
        id: authServerProc
        command: [win.appDir + "/bin/nutsty-daemon"]
        running: (typeof __NutstyBridge === "undefined")
        // Every profile window shares one daemon. Exit code 0 means another window owns the port;
        // stay on standby and retry, so this window takes over when that window closes.
        onExited: (exitCode, exitStatus) => {
            if (typeof __NutstyBridge === "undefined") {
                restartAuthServerTimer.interval = exitCode === 0 ? 5000 : 1500;
                restartAuthServerTimer.restart();
            }
        }
    }

    Timer {
        id: restartAuthServerTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (!authServerProc.running) {
                authServerProc.running = true;
            }
        }
    }

    Process {
        id: radioProc
        property string targetVid: ""
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => PlaybackEngine.handleRadioResponse(win, data, radioProc.targetVid)
        }
    }

    Process {
        id: playlistTracksProc
        property string targetTitle: ""
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                try {
                    var arr = JSON.parse(data);
                    if (Array.isArray(arr) && arr.length > 0) {
                        win.browsingTracks = arr;
                        win.currentView = "playlist";
                        win.mainSectionTitle = playlistTracksProc.targetTitle;
                        mainGrid.sectionTitle = playlistTracksProc.targetTitle;
                    }
                } catch(e) {
                    console.log("playlistTracksProc error:", e);
                } finally {
                    win.isSearchingYT = false;
                }
            }
        }
        onExited: {
            win.isSearchingYT = false;
        }
    }

    Process {
        id: albumDetailsProc
        property string targetTitle: ""
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                try {
                    var res = JSON.parse(data);
                    if (res && res.tracks && Array.isArray(res.tracks)) {
                        win.currentAlbumMetadata = res.metadata || null;
                        win.browsingTracks = res.tracks;
                        win.currentView = "playlist";
                        win.mainSectionTitle = (res.metadata && res.metadata.title) ? res.metadata.title : albumDetailsProc.targetTitle;
                        mainGrid.sectionTitle = win.mainSectionTitle;
                        mainGrid.albumMetadata = win.currentAlbumMetadata;
                    }
                } catch(e) {
                    console.log("albumDetailsProc error:", e);
                } finally {
                    win.isSearchingYT = false;
                }
            }
        }
        onExited: {
            win.isSearchingYT = false;
        }
    }

    Process {
        id: localAlbumsProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                try {
                    var arr = JSON.parse(data);
                    if (Array.isArray(arr)) {
                        win.localAlbums = arr;
                    }
                } catch(e) {}
            }
        }
    }

    Process {
        id: artistDetailsProc
        property string targetArtist: ""
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                try {
                    var res = JSON.parse(data);
                    if (res && res.metadata) {
                        win.currentArtistData = res;
                    }
                } catch(e) {
                    console.log("artistDetailsProc parse error:", e);
                } finally {
                    win.isLoadingArtist = false;
                }
            }
        }
        onExited: {
            win.isLoadingArtist = false;
        }
    }

    Process {
        id: authStatusProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                try {
                    var s = JSON.parse(data);
                    win.isAuthLoggedIn = !!s.logged_in;
                    win.authAccountName = s.name || "";
                    win.authAccountThumb = s.thumb || "";
                    win.authAccountEmail = s.email || "";
                    if (win.isAuthLoggedIn && win.authAccountName) {
                        win.fetchCurrentUserProfile();
                        win.fetchFriendsDataFast();
                        win.fetchFriendsNotesFast();
                    } else {
                        // signed out: no Nutsty name is coming, the card can use the fallback
                        win.markIdentitySettled();
                    }
                } catch(e) {}
            }
        }
    }

    Process {
        id: saveAuthProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                try {
                    var res = JSON.parse(data);
                    if (res.success) {
                        settingsModal.statusMessage = I18n.tr("Đã kết nối với ", "Connected as ") + (res.name || I18n.tr("Người dùng Google", "Google User")) + "!";
                        win.checkAuthStatus();
                        win.loadHomeFeed();
                        win.fetchCurrentUserProfile();
                    } else {
                        settingsModal.statusMessage = I18n.tr("Lỗi: ", "Error: ") + (res.error || I18n.tr("Không đọc được thông tin đăng nhập", "Failed to parse credentials"));
                    }
                } catch(e) {
                    settingsModal.statusMessage = I18n.tr("Lỗi: Phản hồi không hợp lệ", "Error: Invalid response");
                } finally {
                    settingsModal.isProcessing = false;
                }
            }
        }
        onExited: {
            settingsModal.isProcessing = false;
        }
    }

    Process {
        id: logoutProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                settingsModal.statusMessage = I18n.tr("Đã đăng xuất.", "Logged out successfully.");
                settingsModal.isProcessing = false;
                win.checkAuthStatus();
                win.loadHomeFeed();
            }
        }
        onExited: {
            settingsModal.isProcessing = false;
        }
    }

    Process {
        id: browserLoginProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                try {
                    var res = JSON.parse(data);
                    if (res.status === "browser_launched") {
                        settingsModal.statusMessage = res.message || I18n.tr("Đã mở trình duyệt. Vui lòng đăng nhập Google...", "Browser opened. Please sign in with Google...");
                        return;
                    }
                    if (res.status === "redirecting" || res.status === "verified") {
                        settingsModal.statusMessage = res.message || I18n.tr("Đang xác thực thông tin tài khoản...", "Verifying account credentials...");
                        return;
                    }
                    if (res.success) {
                        win.isAuthLoggedIn = true;
                        if (res.name) win.authAccountName = res.name;
                        if (res.email) win.authAccountEmail = res.email;
                        var t = res.thumb || res.avatar || "";
                        if (t && !t.includes("ui-avatars.com")) win.authAccountThumb = t;
                        settingsModal.statusMessage = I18n.tr("Đã kết nối thành công: ", "Connected successfully as ") + (res.name || I18n.tr("Người dùng Google", "Google User")) + "!";
                        settingsModal.isProcessing = false;
                        win.checkAuthStatus();
                        win.loadHomeFeed();
                        win.fetchCurrentUserProfile();
                    } else if (res.error) {
                        settingsModal.statusMessage = I18n.tr("Đăng nhập: ", "Login: ") + res.error;
                        settingsModal.isProcessing = false;
                    }
                } catch(e) {
                    settingsModal.statusMessage = I18n.tr("Lỗi: ", "Error: ") + e;
                    settingsModal.isProcessing = false;
                }
            }
        }
        onExited: {
            settingsModal.isProcessing = false;
        }
    }

    Process {
        id: spotifyBrowserLoginProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                try {
                    var res = JSON.parse(data);
                    if (res.status === "browser_launched") {
                        settingsModal.spotifyStatusMessage = res.message || I18n.tr("Đã mở trình duyệt. Vui lòng đăng nhập Spotify...", "Browser opened. Please sign in to Spotify...");
                        return;
                    }
                    if (res.status === "verified" || res.success) {
                        var spdc = res.spdc || "";
                        if (spdc) {
                            win.spotifySpdc = spdc;
                            settingsModal.spotifySpdc = spdc;
                            settingsModal.saveSpotifySpdcRequested(spdc);
                        }
                        settingsModal.spotifyStatusSuccess = true;
                        settingsModal.spotifyStatusMessage = I18n.tr("Đã liên kết tài khoản Spotify thành công!", "Connected Spotify account successfully!");
                        settingsModal.spotifyAutoSyncing = false;
                        win.notify("success", I18n.tr("Đã kết nối tài khoản Spotify thành công!", "Connected Spotify account successfully!"));
                        return;
                    }
                    if (res.error) {
                        settingsModal.spotifyStatusSuccess = false;
                        settingsModal.spotifyStatusMessage = I18n.tr("Lỗi Spotify: ", "Spotify error: ") + res.error;
                        settingsModal.spotifyAutoSyncing = false;
                    }
                } catch(e) {
                    settingsModal.spotifyStatusSuccess = false;
                    settingsModal.spotifyStatusMessage = I18n.tr("Lỗi: ", "Error: ") + e;
                    settingsModal.spotifyAutoSyncing = false;
                }
            }
        }
        onExited: {
            settingsModal.spotifyAutoSyncing = false;
        }
    }

    Process {

        id: playbackTrackingProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                try {
                    var res = JSON.parse(data);
                    if (res && res.success) {
                        win.onPlaybackTracked(res);
                    }
                } catch(e) {}
            }
        }
    }

    Timer {
        id: toastTimer
        interval: 3200
        onTriggered: win.toastVisible = false
    }

    property double lastLocalActionTimestamp: 0

    Timer {
        id: listenAlongSeekSafetyTimer
        property real targetPos: 0
        interval: 650
        repeat: false
        onTriggered: {
            if (Date.now() - win.lastManualSeekTimestamp > 900 && targetPos > 0 && !win.isLoadingAudio && Math.abs(win.currentTime - targetPos) > 3.5) {
                win.seekLocalOnly(targetPos);
            }
        }
    }

    Timer {
        id: hostFollowupSyncTimer
        property string targetListenerEmail: ""
        interval: 1400
        repeat: false
        onTriggered: {
            if (targetListenerEmail && win.currentTrack) {
                win.sendSocialEventFast(win.isPlaying ? "play" : "pause", targetListenerEmail, SocialEngine.listenSyncData(win, undefined, true));
            }
        }
    }

    function formatPlaybackTime(sec) {
        if (isNaN(sec) || sec < 0) return "0:00";
        var m = Math.floor(sec / 60);
        var s = Math.floor(sec % 60);
        return m + ":" + (s < 10 ? "0" : "") + s;
    }

    function normalizePeer(raw) { return SocialEngine.normalizePeer(raw); }
    function sendSocialEventFast(ev_type, to_email, extra_data) { SocialEngine.sendSocialEventFast(win, ev_type, to_email, extra_data); }
    function sendOfflineSignal() { SocialEngine.sendOfflineSignal(win); }
    function syncNowPlaying(force) { SocialEngine.syncNowPlaying(win, force); }

    function getCurrentUserEmail() {
        if (win.authAccountEmail && win.authAccountEmail.includes("@")) {
            return win.authAccountEmail;
        }
        var profile = (Quickshell.env("NUTSTY_PROFILE") || "").toLowerCase();
        if (profile) return profile;
        return win.currentUserTag || "nutsty_user";
    }

    function getCurrentUserName() {
        if (win.currentUserName) return win.currentUserName;
        if (win.localUserName) return win.localUserName;
        if (win.authAccountName) return win.authAccountName;
        var profile = (Quickshell.env("NUTSTY_PROFILE") || "").toLowerCase();
        if (profile === "user2") return "Hiếu Trần";
        return I18n.tr("Khách", "Guest");
    }

    readonly property string currentUserAvatar: {
        // picked on the onboarding profile page: "none" means the initial on purpose
        if (win.localUserAvatar === "none") return "";
        if (win.localUserAvatar) return win.localUserAvatar;
        if (win.authAccountThumb && !win.authAccountThumb.includes("ui-avatars.com")) {
            return win.authAccountThumb;
        }
        var profile = (Quickshell.env("NUTSTY_PROFILE") || "").toLowerCase();
        if (profile === "user2") {
            return "https://yt3.ggpht.com/yti/ANjgQV-gmgVqqr67jTVBtevq6YMeZh0jpxYB0_EOiLb7uSg=s108-c-k-c0x00ffffff-no-rj";
        }
        return "";
    }

    function getCurrentUserAvatar() {
        return win.currentUserAvatar;
    }


    property string currentUserName: ""
    // name and picture from the onboarding profile page; they stand in until (or alongside) the cloud
    // profile. The picture is a local file, so only this machine shows it.
    property string localUserName: ""
    property string localUserAvatar: ""
    property string currentUserPin: ""
    property string currentUserTag: ""
    property string currentUserCloudId: ""
    property double currentUserJoinedAt: 0          // cloud account creation (epoch ms), 0 until known

    // Listener card: stamped once in the welcome overlay, then lives on the profile page
    property double listenerCardStampedAt: 0
    // Milk-tea support sheet: asked after enough real listening, at most twice, never again once answered
    property int supportListenSeconds: 0
    property string supportState: ""            // "" | "later" | "done"
    property double supportNextAt: 0             // epoch ms; "Not today" pushes this 30 days out
    property int supportAsks: 0
    readonly property int supportAfterSeconds: 5 * 3600
    property bool settingsEverParsed: false
    property bool welcomeDecided: false
    property bool pendingWhatsNew: false
    // Before the stamp lands (welcome overlay) the card is issued today
    readonly property double listenerCardJoinedAt: win.currentUserJoinedAt > 0 ? win.currentUserJoinedAt : (win.listenerCardStampedAt > 0 ? win.listenerCardStampedAt : Date.now())
    readonly property string listenerCardNumber: {
        var hex = String(win.currentUserCloudId || "").replace(/^usr_/, "").replace(/[^0-9a-fA-F]/g, "").toUpperCase();
        if (hex.length < 8) {
            // No cloud id yet: derive a stable number from the name instead
            var seed = String(win.currentUserTag || win.currentUserName || "nutsty");
            var h = 2166136261;
            for (var i = 0; i < seed.length; i++) { h ^= seed.charCodeAt(i); h = (h * 16777619) >>> 0; }
            hex = ("00000000" + h.toString(16).toUpperCase()).slice(-8);
        }
        hex = hex.slice(-8);
        return "NTY-" + hex.slice(0, 4) + "-" + hex.slice(4);
    }

    function requestWhatsNew() {
        if (!win.welcomeDecided || (welcomeOverlayLoader.item && welcomeOverlayLoader.item.visible)) {
            win.pendingWhatsNew = true;
            return;
        }
        whatsNewModalLoader.ensure().openModal(win.updateReleaseNotes);
        win.lastSeenVersion = win.appVersion;
        win.saveSettings();
    }

    function finishWelcome() {
        win.homeRevealed = true;
        win.listenerCardStampedAt = Date.now();
        // a fresh install starts on this version: no What's New for it, the notch tour instead
        if (win.firstRun) {
            win.pendingWhatsNew = false;
            win.lastSeenVersion = win.appVersion;
        }
        win.saveSettings();
        welcomeOverlayLoader.active = false;
        if (topHeader.notchMode && win.firstRun) notchCoach.start();
        if (win.pendingWhatsNew) {
            win.pendingWhatsNew = false;
            Qt.callLater(win.requestWhatsNew);
        }
    }

    // The home stays hidden until this is decided, so a welcome card never lands on top of an app
    // the user has already seen: either the card comes first and the home appears as it flies off,
    // or (already stamped) the home fades straight in. Decided as soon as settings have been read,
    // or are known to be missing; the timer is only a safety net for a slow disk.
    property bool homeRevealed: false
    property bool settingsMissing: false
    // A first run is decided by the settings file being absent at startup. settingsEverParsed cannot tell:
    // the app writes its settings a few seconds in, the watcher reads them back, and that lands before the
    // welcome decision (which waits for the identity), so a brand-new user looked like a returning one.
    readonly property bool firstRun: win.settingsMissing
    property bool legacySettingsMissing: false
    function settingsSettled() {
        if (win.settingsMissing && (win.legacySettingsMissing || legacySettingsFileView.loaded)) Qt.callLater(win.decideWelcome);
    }
    Timer {
        id: welcomeDecisionTimer
        interval: 2500
        running: true
        onTriggered: win.decideWelcome()
    }
    // True once the Nutsty profile answered (or the user is known to be signed out). Until then
    // getCurrentUserName() is a placeholder (Google name or "Guest"), so a welcome card opened
    // earlier would show that name and then swap to the real one in front of the user.
    property bool identitySettled: false
    function markIdentitySettled() {
        if (win.identitySettled) return;
        win.identitySettled = true;
        if (welcomeIdentityTimer.running) Qt.callLater(win.decideWelcome);
    }
    // Cap on that wait, so a slow or offline relay never keeps the home hidden for long
    Timer {
        id: welcomeIdentityTimer
        interval: 4000
        onTriggered: win.decideWelcome(true)
    }
    function decideWelcome(force) {
        if (win.welcomeDecided) return;
        if (win.listenerCardStampedAt <= 0 && !win.identitySettled && force !== true) {
            if (!welcomeIdentityTimer.running) welcomeIdentityTimer.start();
            return;
        }
        welcomeDecisionTimer.stop();
        welcomeIdentityTimer.stop();
        win.welcomeDecided = true;
        // with a card to hand out, the home stays hidden under it until the card leaves
        if (win.listenerCardStampedAt > 0) {
            win.homeRevealed = true;
            if (win.pendingWhatsNew) { win.pendingWhatsNew = false; win.requestWhatsNew(); }
            return;
        }
        welcomeOverlayLoader.active = true;
        welcomeOverlayLoader.item.open(!win.firstRun);
    }

    DiscordPresence {
        id: discordPresence
        active: win.discordPresenceEnabled
        appDir: win.appDir
        track: win.currentTrack
        coverUrl: win.getTrackCoverUrl(win.currentTrack)
        playing: win.isPlaying
        position: win.currentTime
        duration: win.totalDuration
        onOpenUrlRequested: url => win.openExternalUrl(url)
    }

    ListeningTracker {
        id: listeningTracker
        track: win.currentTrack
        trackKey: PlaybackEngine.trackKeyOf(win.currentTrack)
        playing: win.isPlaying
        buffering: win.isLoadingAudio
        position: win.currentTime
        duration: win.totalDuration
        onPlayCounted: if (profileView.visible) profileView.refresh()
    }

    property bool isPollingSocialEventsFast: false
    property double lastJoinHeartbeatTimestamp: 0
    property bool allowCoListenerControl: true
    property bool guestCanControlHost: true

    property bool isUserActiveBoost: false

    Timer {
        id: activeBoostTimer
        interval: 15000
        repeat: false
        onTriggered: {
            win.isUserActiveBoost = false;
        }
    }

    function triggerUserActiveBoost() {
        win.isUserActiveBoost = true;
        activeBoostTimer.restart();
    }

    function fetchCurrentUserProfile() { SocialEngine.fetchCurrentUserProfile(win); }
    // Onboarding profile page: keep the name and picture here; once a cloud profile exists, rename it too
    function applyOnboardingProfile(name, avatar) {
        win.localUserName = name;
        win.localUserAvatar = avatar;
        win.saveSettings();
        if (win.currentUserCloudId && name !== win.currentUserName) {
            win.currentUserName = name;
            win.updateUserProfile(name, win.currentUserPin || undefined, null);
        }
    }
    function updateUserProfile(newUsername, newDiscriminator, callback) { SocialEngine.updateUserProfile(win, newUsername, newDiscriminator, callback); }
    function regenerateUserPin() { SocialEngine.regenerateUserPin(win); }
    function fetchFriendsDataFast(callback) { SocialEngine.fetchFriendsDataFast(win, callback); }
    function fetchFriendsNotesFast() { SocialEngine.fetchFriendsNotesFast(win); }
    function setAllowCoListenerControl(allowed) { SocialEngine.setAllowCoListenerControl(win, allowed); }
    function ensureCoListenerRegistered(ev, showJoinToast) { return SocialEngine.ensureCoListenerRegistered(win, ev, showJoinToast); }
    function pollSocialEventsFast() { SocialEngine.pollSocialEventsFast(win); }
    function predictableNextVideoId() {
        if (win.repeatMode === "one" || win.isShuffle || !win.currentTracks || win.currentTracks.length < 2) return "";
        var next = PlaybackEngine.peekNextTrack(win);
        return next ? PlaybackEngine.extractTrackVideoId(next) : "";
    }
    function updateListenAlongPrebuffer(videoId) {
        var vid = String(videoId || "").replace(/^yt_/, "");
        if (!win.listeningAlongFriend || !/^[A-Za-z0-9_-]{11}$/.test(vid) || vid === String(win.currentTrack && (win.currentTrack.videoId || win.currentTrack.id) || "").replace(/^yt_/, "")) vid = "";
        if (!win.listeningAlongFriend) win.listenPrefix = null;
        if (vid === win.listenAlongPrebufferVid) return;
        win.listenAlongPrebufferVid = vid;
        playerOwnerProcess.write("prefetch " + (vid || "-") + "\n");
    }

    function playPrepared(args) {
        if (!playerOwnerProcess.running) return false;
        playerOwnerProcess.write("prepared " + JSON.stringify(args) + "\n");
        return true;
    }
    function sendTrackReady() { SocialEngine.sendTrackReady(win); }

    // Relay request budget (Cloudflare Workers free plan: 100k requests a day for every user
    // together). Listen Along keeps the fast cadence; otherwise the polls slow down while the window
    // is hidden or minimized, and further while no friend is online, since only an online friend can
    // send an invite or a chat. Friend requests also arrive as events, so the friends list polls rarely.
    readonly property bool anyFriendOnline: (win.friendsNotes || []).some(function(n) { return n && n.is_online === true; })
    readonly property bool socialInBackground: !win.visible || (typeof win.minimized !== "undefined" && win.minimized === true)
    // Keep credentials in the profile helper. Only wake hints and playback cues cross stdout.
    property bool roomSocketReady: false
    Process {
        id: roomSocket
        command: (Qt.platform.os === "windows" ? [] : ["python3"]).concat(
                     [win.appDir + "/backend/social_socket.py", win.getCurrentUserEmail()])
        stdinEnabled: true
        running: win.isCoListeningActive || socialRejoinGraceTimer.running
        onRunningChanged: if (!running) win.roomSocketReady = false
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                if (!roomSocket.running) return;
                var hint = data.trim();
                if (hint === "ready" || hint === "offline") win.roomSocketReady = hint === "ready";
                if (hint.charAt(0) === "{") SocialEngine.receiveTrackReady(win, hint);
                if (hint === "wake" || hint === "ready" || hint.charAt(0) === "{") SocialEngine.socketWake(win);
            }
        }
    }
    // Keep polling briefly after leave, and get a fresh position while the next song opens.
    Timer { id: switchSyncTimer; interval: 3200 }
    Timer { id: socialRejoinGraceTimer; interval: 15000 }

    // One social poll (SocialEngine.socialTick): events every tick, presence on change or every
    // 18 s (the relay shows "online" for 25 s), the notes feed every socialNotesEveryMs.
    // Socket hints trigger immediate ticks with a 2.4 s safety poll. Extrapolate since the
    // host timestamp to stay in step between polls.
    readonly property int socialTickMs: win.isCoListeningActive ? (switchSyncTimer.running ? 600 : win.roomSocketReady ? 2400 : win.listeningAlongFriend ? 1000 : 1500)
                  : socialRejoinGraceTimer.running ? 1000
                  : (win.isUserActiveBoost && !win.socialInBackground) ? 3000
                  : (win.socialInBackground || !win.anyFriendOnline) ? 18000 : 10000
    readonly property int socialNotesEveryMs: win.socialInBackground ? 60000 : 20000
    function socialTick() { SocialEngine.socialTick(win, win.socialNotesEveryMs); }
    function refreshFriendsFeedNow() { SocialEngine.refreshFriendsFeedNow(win, win.socialNotesEveryMs); }
    onCurrentViewChanged: if (win.currentView === "home") win.refreshFriendsFeedNow()

    Timer {
        id: socialTickTimer
        interval: win.socialTickMs
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: win.socialTick()
    }

    Timer {
        id: friendsSyncTimer
        // Friend requests and accepts also arrive as events (which refresh this), so it can be slow
        interval: win.socialInBackground ? 300000 : 120000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: {
            win.fetchFriendsDataFast();
        }
    }

    Timer {
        id: updateCheckStartupTimer
        interval: 4500
        running: true
        repeat: false
        onTriggered: {
            win.checkForUpdates(false, false);
        }
    }

    Timer {
        id: updateCheckPeriodicTimer
        interval: 21600000 // 6 hours
        running: true
        repeat: true
        onTriggered: {
            win.checkForUpdates(false, false);
        }
    }

    Timer {
        id: demoPlanTimer
        interval: 1800
        onTriggered: win.updateState = ({ status: "planned", mode: "delta", plan: win.demoPlanInfo })
    }

    Timer {
        id: demoTickTimer
        interval: 120
        repeat: true
        onTriggered: {
            win.demoProgress = Math.min(1, win.demoProgress + 0.012 + Math.random() * 0.012);
            var total = win.demoPlanInfo.download_bytes;
            var done = win.demoProgress * total;
            if (win.demoProgress >= 1) {
                demoTickTimer.stop();
                win.isDownloadingUpdate = false;
                win.updateDownloadProgress = 1.0;
                win.updateState = ({ status: "ready", mode: "delta", plan: win.demoPlanInfo, progress: 1, percent: 100 });
                return;
            }
            win.updateDownloadProgress = win.demoProgress;
            win.updateState = ({ status: "downloading", mode: "delta", plan: win.demoPlanInfo,
                                 progress: win.demoProgress, percent: Math.floor(win.demoProgress * 100),
                                 bytes_done: done, bytes_total: total, speed: 5400000,
                                 eta: Math.round((total - done) / 5400000) });
        }
    }

    Timer {
        id: updateStatusPollTimer
        interval: 400
        repeat: true
        running: win.updatePolling
        onTriggered: {
            var xhr = new XMLHttpRequest();
            xhr.open("GET", (win.localApiUrl || "http://127.0.0.1:17890") + "/api/update/status", true);
            xhr.onreadystatechange = function() {
                if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                    try {
                        var st = JSON.parse(xhr.responseText);
                        win.updateState = st;
                        win.updateDownloadProgress = st.progress || 0.0;
                        win.updateStatusMessage = st.message || "";
                        if (st.status === "idle" && win.isDownloadingUpdate) {
                            win.isDownloadingUpdate = false;
                            win.updateDownloadProgress = 0.0;
                        } else if (st.status === "ready") {
                            win.isDownloadingUpdate = false;
                            win.notify("update", I18n.tr("Đã tải xong bản cập nhật!", "Update download complete!"));
                        } else if (st.status === "error") {
                            win.isDownloadingUpdate = false;
                            win.notify("error", I18n.tr("Lỗi cập nhật: " + (st.error || ""), "Update error: " + (st.error || "")));
                        }
                    } catch(e) {}
                }
            };
            try { xhr.send(); } catch(e) {}
        }
    }

    Timer {
        id: uiActionPollTimer
        interval: 2000
        repeat: true
        running: true
        onTriggered: {
            var xhr = new XMLHttpRequest();
            xhr.open("GET", (win.localApiUrl || "http://127.0.0.1:17890") + "/api/ui/pending_action", true);
            xhr.onreadystatechange = function() {
                if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                    try {
                        var res = JSON.parse(xhr.responseText);
                        if (res && res.action) {
                            if (res.action === "open_settings") {
                                win.visible = true;
                                if (res.mock_update) {
                                    win.updateDemo = true;
                                    win.appVersion = "2.3.0";
                                    win.latestVersion = "v" + win.bundledVersion;
                                    win.hasAppUpdate = true;
                                    win.updatePackageBytes = 399087882;
                                    win.updateReleaseNotes = "- **Cập nhật chỉ tải phần thay đổi**: Chỉ tải những tệp khác bản bạn đang dùng.\n- **Hộp thoại cập nhật mới**: Vòng chữ xoay quanh số phiên bản, tốc độ và thời gian còn lại.\n- **Giữ nguyên trình phát mpv**: Không đổi giữa các bản.";
                                    win.openUpdateModal();
                                    win.latestVersion = res.latest_version || "v1.0.4.1";
                                    win.appVersion = res.current_version || "1.0.4.1";
                                    win.updateUrl = res.release_url || "https://github.com/trancongduyhieu/Nutsty/releases";
                                }
                                settingsModal.currentTab = (typeof res.tab === "number") ? res.tab : 0;
                                settingsModal.visible = true;
                                if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && typeof __NutstyBridge.restoreWindow === "function") {
                                    __NutstyBridge.restoreWindow(win);
                                }
                            } else if (res.action === "open_spotify_import") {
                                win.visible = true;
                                if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && typeof __NutstyBridge.restoreWindow === "function") {
                                    __NutstyBridge.restoreWindow(win);
                                }
                                spotifyImportModal.openModal();
                            }
                        }
                    } catch(e) {}
                }
            };
            try { xhr.send(); } catch(e) {}
        }
    }

    function trackPlayback(trk) {
        PlaybackEngine.trackPlayback(win, trk, playbackTrackingProc);
    }

    function onPlaybackTracked(res) {
        // only a song that is itself that YouTube video gets a card: a title lookup's guess must not
        // wear the playing song's name and cover (PlaybackEngine.listenAgainItem)
        var newTrackItem = PlaybackEngine.listenAgainItem(win.currentTrack, res);
        if (!newTrackItem) return;

        function updateSectionList(secList) {
            if (!secList || !Array.isArray(secList) || secList.length === 0) return secList;
            var updated = secList.slice();
            for (var i = 0; i < updated.length; i++) {
                var s = updated[i];
                if (!s || !s.title || !Array.isArray(s.items)) continue;
                var t = s.title.toLowerCase();
                if (t.includes("listen again") || t.includes("nghe lại") || t.includes("gần đây") || t.includes("recent") || t.includes("history") || i === 0) {
                    var items = s.items.filter(it => (it.videoId && it.videoId !== res.videoId) || (it.title !== res.title));
                    items.unshift(newTrackItem);
                    var newSec = Object.assign({}, s, { items: items });
                    updated[i] = newSec;
                    break;
                }
            }
            return updated;
        }

        if (win.homeSections && win.homeSections.length > 0) {
            win.homeSections = updateSectionList(win.homeSections);
        }

        // Synchronize across active mood, "All" tab, and all cached mood shelves
        if (win.moodCache) {
            for (var m in win.moodCache) {
                if (win.moodCache[m] && win.moodCache[m].sections) {
                    win.moodCache[m].sections = updateSectionList(win.moodCache[m].sections);
                }
            }
        }
    }

    function triggerHomeProc() {
        homeProc.running = false;
        homeProc.command = ["python3", "-u", win.appDir + "/backend/ytmusic_helper.py", "home"];
        homeProc.running = true;
    }

    function loadHomeFeed() {
        win.isLoadingHome = true;
        homeLoadingSafetyTimer.restart();

        // Dual-load: fast asynchronous HTTP /api/home with fallback to homeProc
        var apiUrl = (win.localApiUrl || "http://127.0.0.1:17890") + "/api/home";
        var xhr = new XMLHttpRequest();
        xhr.open("GET", apiUrl, true);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    try {
                        var res = JSON.parse(xhr.responseText);
                        if (win.applyHomeFeedData(res)) {
                            return;
                        }
                    } catch(e) {
                        console.log("XHR /api/home parse error:", e);
                    }
                }
                // Fallback to homeProc if HTTP server not ready or returned empty
                win.triggerHomeProc();
            }
        };
        xhr.onerror = function() {
            win.triggerHomeProc();
        };
        try {
            xhr.send();
        } catch(e) {
            win.triggerHomeProc();
        }
    }

    function selectMood(title, params) {
        win.selectedMood = title;
        if (win.moodCache[title]) {
            var cachedData = win.moodCache[title];
            win.homeSections = cachedData.sections || [];
            win.homeQuickPicks = cachedData.quick_picks || [];
            win.homeFeaturedPlaylists = cachedData.featured_playlists || [];
            win.isLoadingHome = false;
            return;
        }
        win.homeSections = [];
        win.homeQuickPicks = [];
        win.homeFeaturedPlaylists = [];
        if (title === "All" || !params) {
            win.loadHomeFeed();
            return;
        }
        win.isLoadingHome = true;

        var apiUrl = (win.localApiUrl || "http://127.0.0.1:17890") + "/api/mood?params=" + encodeURIComponent(params) + "&title=" + encodeURIComponent(title);
        var xhr = new XMLHttpRequest();
        xhr.open("GET", apiUrl, true);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    try {
                        var res = JSON.parse(xhr.responseText);
                        if (res && res.sections && res.sections.length > 0) {
                            win.homeSections = res.sections;
                            win.homeQuickPicks = res.quick_picks || [];
                            win.homeFeaturedPlaylists = res.featured_playlists || [];
                            win.moodCache[title] = {
                                sections: win.homeSections,
                                quick_picks: win.homeQuickPicks,
                                featured_playlists: win.homeFeaturedPlaylists
                            };
                            win.isLoadingHome = false;
                            return;
                        }
                    } catch(e) {}
                }
                moodProc.running = false;
                moodProc.command = ["python3", "-u", win.appDir + "/backend/ytmusic_helper.py", "mood", params, title];
                moodProc.running = true;
            }
        };
        xhr.onerror = function() {
            moodProc.running = false;
            moodProc.command = ["python3", "-u", win.appDir + "/backend/ytmusic_helper.py", "mood", params, title];
            moodProc.running = true;
        };
        try {
            xhr.send();
        } catch(e) {
            moodProc.running = false;
            moodProc.command = ["python3", "-u", win.appDir + "/backend/ytmusic_helper.py", "mood", params, title];
            moodProc.running = true;
        }
    }

    function isSameTrack(a, b) {
        return PlaybackEngine.isSameTrack(a, b);
    }

    function isLocalPathExisting(p) {
        if (!p || typeof p !== "string" || p.startsWith("ytdl://") || p.startsWith("http://") || p.startsWith("https://")) return false;
        if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && typeof __NutstyBridge.checkFileMtime === "function") {
            return __NutstyBridge.checkFileMtime(p) !== "";
        }
        return true;
    }

    function findLocalDownloadedTrack(trk) {
        return PlaybackEngine.findLocalDownloadedTrack(win, trk);
    }

    function playOnlineTrack(trk, startRadio) {
        return PlaybackEngine.playOnlineTrack(win, trk, startRadio, radioProc, prewarmTimer, pollTimer);
    }

    function startRadioFromTrack(trk) {
        return PlaybackEngine.startRadioFromTrack(win, trk);
    }

    function playFriendTrack(trk) {
        return PlaybackEngine.playFriendTrack(win, trk);
    }

    function postDailyNote(text, track) {
        return SocialEngine.postDailyNote(win, text, track);
    }

    function deleteMyNote() {
        return SocialEngine.deleteMyNote(win);
    }

    function promptAddFriend() {
        manageFriendsModalLoader.ensure().openModal();
    }

    function sendFriendRequest(targetEmail) {
        return SocialEngine.sendFriendRequest(win, targetEmail);
    }

    function respondFriendRequest(requestId, fromEmail, action) {
        return SocialEngine.respondFriendRequest(win, requestId, fromEmail, action);
    }

    function unfriendUser(targetEmail) {
        return SocialEngine.unfriendUser(win, targetEmail);
    }

    // Listen Along plays the YouTube version on both sides; lossless returns from the next song.
    onIsCoListeningActiveChanged: {
        roomSeekCommit.stop();
        win.lastManualSeekTimestamp = 0;
        win.receivedSeekStamps = ({});
        if (win.isCoListeningActive) {
            socialRejoinGraceTimer.stop();
            if (win.listeningAlongFriend) switchSyncTimer.restart();
        }
        else if (win.coListeningWasActive) {
            win.updateListenAlongPrebuffer("");
            socialRejoinGraceTimer.restart();
            switchSyncTimer.stop();
            win.pendingListenAlongSeekAt = 0;
            win.lastHostSwitchTimestamp = 0;
        }
        var t = LosslessLogic.suspendTransition(win.coListeningWasActive, win.isCoListeningActive, win.losslessEnabled);
        win.coListeningWasActive = win.isCoListeningActive;
        if (t.command === "suspend") {
            Quickshell.execDetached(["python3", win.appDir + "/backend/player_daemon.py", "lossless_suspend", "1"]);
            if (t.notify) win.showListenAlongLosslessNotice();
        } else if (t.command === "resume") {
            Quickshell.execDetached(["python3", win.appDir + "/backend/player_daemon.py", "lossless_suspend", "0"]);
            if (t.notify) win.showToast(I18n.tr("Lossless đã bật lại từ bài tiếp theo.", "Lossless is back from the next song."), "listen");
        }
    }

    function showListenAlongLosslessNotice() {
        win.showToast(I18n.tr("Đang Nghe Cùng: tạm phát bản YouTube để hai bên nghe khớp nhau. Lossless sẽ bật lại khi dừng nghe cùng.",
                              "Listening Along: playing the YouTube version so you both stay in sync. Lossless comes back when you stop."), "listen");
    }

    function refreshTidalStatus() {
        var xhr = new XMLHttpRequest();
        xhr.open("GET", win.localApiUrl + "/api/tidal/status?profile="
                 + encodeURIComponent((Quickshell.env("NUTSTY_PROFILE") || "").toLowerCase()));
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200) return;
            try { win.applyTidalStatus(JSON.parse(xhr.responseText)); } catch (e) {}
        };
        xhr.send();
    }

    // A fresh status from the backend (startup, or a finished login in Settings).
    function applyTidalStatus(st) {
        if (!st || st.state === "error") return;
        var firstLogin = st.logged_in && !(win.tidalStatus && win.tidalStatus.logged_in);
        win.tidalStatus = st;
        if (firstLogin) {
            var q = LosslessLogic.defaultQualityAfterLogin(st, win.losslessQualityChosen, win.losslessQuality);
            if (q !== win.losslessQuality) { win.losslessQuality = q; win.saveSettings(); }
        }
    }

    // The explain modal was accepted: lossless on with the DAC mode picked there. applyDacChange
    // keeps the AutoMix value only when bit-perfect starts now, so an earlier one is not lost.
    function enableLossless(mode) {
        var prev = win.dacState();
        win.dacOutputMode = LosslessLogic.dacModesFor(win.isWindowsPlatform).indexOf(mode) >= 0 ? mode : "shared";
        win.losslessEnabled = true;
        win.applyDacChange(prev);
        // The flag is already set for this session; say why the song stays on YouTube
        if (win.isCoListeningActive) win.showListenAlongLosslessNotice();
    }

    // The DAC mode stays as chosen: local FLAC still goes to the DAC that way.
    function disableLossless() {
        win.losslessEnabled = false;
        win.saveSettings();
    }

    // Bit-perfect: mpv holds the DAC alone, so AutoMix (two players at once) and in-app volume are off.
    readonly property bool bitPerfectActive: win.dacOutputMode === "exclusive"
    property bool dacStartupChecked: false

    function dacState() {
        return { mode: win.dacOutputMode };
    }

    // Call after dacOutputMode changed, with the state from before the change.
    function applyDacChange(prev) {
        var t = LosslessLogic.dacTransition(prev, win.dacState());
        var wasLocked = prev.mode === "exclusive";
        if (t.autoMixLocked && !wasLocked) {
            win.autoMixBeforeLossless = win.autoMixEnabled;
            win.autoMixEnabled = false;
            win.autoMixPlan = null;
        }
        if (t.restoreAutoMix) win.autoMixEnabled = win.autoMixBeforeLossless;
        win.saveSettings();
        if (t.restartMpv) win.restartMpvForDac();
    }

    function restartMpvForDac() {
        if (dacRestartProc.running) { dacRestartProc.again = true; return; }
        dacRestartProc.command = ["python3", "-u", win.appDir + "/backend/player_daemon.py", "restart_mpv_keep_position"];
        dacRestartProc.running = true;
    }

    Process {
        id: dacRestartProc
        property bool again: false
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                var res = null;
                try { res = JSON.parse(data); } catch (e) { return; }
                if (res && res.exclusive_failed && win.dacOutputMode === "exclusive") {
                    var prev = win.dacState();
                    win.dacOutputMode = "shared";
                    win.applyDacChange(prev);
                    win.notify("error", I18n.tr("Nguyên bản tuyệt đối cần DAC chỉ phát mỗi Nutsty, nhưng một ứng dụng khác (có thể là thanh trạng thái hay trình duyệt) đang phát qua DAC. Nutsty chuyển về Qua hệ thống.",
                                                "Fully bit-perfect needs the DAC to play only Nutsty, but another app (maybe your status bar or a browser) is playing through it. Nutsty switched to Through the system."));
                } else if (res && res.restarted && !win.bitPerfectActive) {
                    PlaybackEngine.setVolume(win, win.volume);
                }
            }
        }
        onExited: {
            if (again) { again = false; Qt.callLater(win.restartMpvForDac); }
        }
    }

    function setLosslessQuality(q) {
        win.losslessQuality = LosslessLogic.effectiveQuality(q, win.tidalStatus);
        win.losslessQualityChosen = true;
        win.saveSettings();
    }

    function setDacOutputMode(mode) {
        if (LosslessLogic.dacModesFor(win.isWindowsPlatform).indexOf(mode) < 0) return;
        var prev = win.dacState();
        win.dacOutputMode = mode;
        win.applyDacChange(prev);
    }

    function openLosslessExplain() {
        losslessExplainModal.openModal(win.dacOutputMode);
    }

    // kind picks the toast icon: update, listen, friend, library, download, success, error, info
    function showToast(msg, kind) {
        if (!msg) return;
        // notch mode: the message grows out of the center notch instead of a floating toast
        if (topHeader.notchMode) {
            topHeader.pushToast(msg, kind || "info");
            return;
        }
        win.toastMessage = msg;
        win.toastKind = kind || "info";
        win.toastVisible = true;
        toastTimer.restart();
    }

    // Toast + a line in the bell's history, for events worth finding again later
    function notify(kind, msg) {
        if (!msg) return;
        win.showToast(msg, kind);
        win.notificationStore.add(kind, msg);
    }

    // Friend events (Listen Along chat, friend requests, listen invites, suggestions) also go to the
    // system's notifications while the window is not in front; a click on one brings Nutsty back.
    property OsNotifier osNotifier: OsNotifier {
        appDir: win.appDir
        isWindows: win.isWindowsPlatform
        onOpenRequested: win.openFromNotification()
    }

    function osNotify(kind, title, body, avatar) {
        if (!OsNotify.shouldPost(win.isWindowEffectivelyActive)) return;
        win.osNotifier.post(kind, title, body, avatar || "");
    }

    function openFromNotification() {
        frostifyIpc.openWindow();
        if (typeof win.raise === "function") win.raise();
        if (typeof win.requestActivate === "function") win.requestActivate();
        // Niri does not let a window take focus by itself; ask the compositor
        if (!win.isWindowsPlatform && Quickshell.env("NIRI_SOCKET") && !niriFocusProc.running) {
            niriFocusProc.command = ["niri", "msg", "-j", "windows"];
            niriFocusProc.running = true;
        }
    }

    Process {
        id: niriFocusProc
        property string out: ""
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => niriFocusProc.out += data
        }
        onRunningChanged: {
            if (running) { out = ""; return; }
            var id = OsNotify.niriWindowIdFor(out, win.title);
            if (id >= 0) Quickshell.execDetached(["niri", "msg", "action", "focus-window", "--id", String(id)]);
        }
    }

    function maybeAskForSupport() {
        if (win.supportState === "done" || win.supportAsks >= 2) return;
        if (win.supportListenSeconds < win.supportAfterSeconds || Date.now() < win.supportNextAt) return;
        if (!win.homeRevealed || win.isAnyModalOpen || win.isNowPlayingOpen || welcomeOverlayLoader.active
                || notchCoach.active || updateModalLoader.shown || whatsNewModalLoader.shown || supportSheetLoader.shown) return;
        win.supportAsks += 1;
        // if the app closes without an answer, the next ask still waits a while
        win.supportNextAt = Date.now() + 30 * 24 * 3600 * 1000;
        win.saveSettings();
        supportSheetLoader.ensure().openModal();
    }

    function openExternalUrl(targetUrl) {
        if (!targetUrl || typeof targetUrl !== "string") return;
        try {
            if (typeof Qt !== "undefined" && typeof Qt.openUrlExternally === "function") {
                if (Qt.openUrlExternally(targetUrl)) return;
            }
        } catch(e) {}
        try {
            if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && typeof __NutstyBridge.openUrl === "function") {
                __NutstyBridge.openUrl(targetUrl);
                return;
            }
        } catch(e) {}
        try {
            var xhr = new XMLHttpRequest();
            xhr.open("POST", (win.localApiUrl || "http://127.0.0.1:17890") + "/api/open_url", true);
            xhr.setRequestHeader("Content-Type", "application/json");
            xhr.send(JSON.stringify({ url: targetUrl }));
        } catch(e) {}
    }

    function checkForUpdates(force, isManual) {
        if (win.isCheckingUpdate) return;
        win.isCheckingUpdate = true;
        var url = (win.localApiUrl || "http://127.0.0.1:17890") + "/api/check_update" + (force ? "?force=1" : "");
        var xhr = new XMLHttpRequest();
        xhr.open("GET", url, true);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                win.isCheckingUpdate = false;
                if (xhr.status === 200) {
                    try {
                        var data = JSON.parse(xhr.responseText);
                        win.appUpdateInfo = data;
                        win.appVersion = data.current_version || "1.0.0";
                        win.latestVersion = data.latest_version || win.appVersion;
                        win.updateUrl = data.download_url || data.release_url || "https://github.com/trancongduyhieu/Nutsty/releases";
                        win.updateReleaseNotes = data.changelog || "";
                        win.hasAppUpdate = !!data.has_update;
                        win.updatePackageBytes = data.download_size || 0;

                        if (data.has_update) {
                            var title = I18n.tr("Cập nhật Nutsty khả dụng!", "Nutsty update available!");
                            var msg = I18n.tr("Đã có phiên bản " + data.latest_version + ". Nhấn vào Cài đặt để cập nhật.",
                                              "Version " + data.latest_version + " is available. Go to Settings to update.");
                            win.notify("update", title + " (" + data.latest_version + ")");

                            if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && typeof __NutstyBridge.showTrayNotification === "function") {
                                __NutstyBridge.showTrayNotification(title, msg);
                            }
                        } else if (isManual) {
                            win.showToast(I18n.tr("Bạn đang dùng phiên bản mới nhất (" + win.appVersion + ")",
                                                  "You are using the latest version (" + win.appVersion + ")"));
                        }
                    } catch(e) {
                        if (isManual) {
                            win.showToast(I18n.tr("Lỗi kiểm tra cập nhật", "Error checking for updates"), "error");
                        }
                    }
                } else if (isManual) {
                    win.showToast(I18n.tr("Không thể kết nối đến máy chủ cập nhật", "Could not reach update server"), "error");
                }
            }
        };
        xhr.onerror = function() {
            win.isCheckingUpdate = false;
            if (isManual) {
                win.showToast(I18n.tr("Không thể kết nối đến máy chủ cập nhật", "Could not reach update server"), "error");
            }
        };
        try {
            xhr.send();
        } catch(e) {
            win.isCheckingUpdate = false;
        }
    }

    // Ask the backend how much of the new version really has to be downloaded
    function demoPlan() {
        win.updateState = ({ status: "planning" });
        demoPlanTimer.restart();
    }

    function planUpdate() {
        if (win.updateDemo) { win.demoPlan(); return; }
        if (win.isDownloadingUpdate) return;
        var xhr = new XMLHttpRequest();
        xhr.open("POST", (win.localApiUrl || "http://127.0.0.1:17890") + "/api/update/plan", true);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                var st = {};
                try { st = JSON.parse(xhr.responseText); } catch(e) {}
                if (st.success) win.updateState = ({ status: "planning" });
            }
        };
        xhr.send(JSON.stringify({ download_url: win.updateUrl, target_version: win.latestVersion }));
    }

    function cancelDirectUpdate() {
        if (win.updateDemo) {
            demoTickTimer.stop();
            win.isDownloadingUpdate = false;
            win.updateState = ({ status: "planned", mode: "delta", plan: win.demoPlanInfo });
            return;
        }
        var xhr = new XMLHttpRequest();
        xhr.open("POST", (win.localApiUrl || "http://127.0.0.1:17890") + "/api/update/cancel", true);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.send("{}");
    }

    function openUpdateModal() {
        updateModalLoader.ensure().openModal();
    }

    readonly property var demoPlanInfo: ({ download_bytes: 41943040, full_bytes: 399087882, changed: 210, total: 3965 })

    function startDirectUpdate() {
        if (win.updateDemo) {
            win.demoProgress = 0;
            win.isDownloadingUpdate = true;
            win.updateState = ({ status: "downloading", mode: "delta", plan: win.demoPlanInfo, progress: 0, percent: 0,
                                 bytes_done: 0, bytes_total: win.demoPlanInfo.download_bytes, speed: 0, eta: -1 });
            demoTickTimer.restart();
            return;
        }
        if (win.isDownloadingUpdate) return;
        win.isDownloadingUpdate = true;
        win.updateStartAcked = false;
        win.updateDownloadProgress = 0.0;
        // Show "downloading" at once, from the plan we already know, instead of waiting for the first poll
        var pl = win.updateState && win.updateState.plan ? win.updateState.plan : null;
        win.updateState = ({ status: "downloading", mode: (win.updateState && win.updateState.mode) || "full", plan: pl,
                             progress: 0, percent: 0, bytes_done: 0, bytes_total: pl ? pl.download_bytes : 0 });
        win.updateStatusMessage = I18n.tr("Đang chuẩn bị tải bản cập nhật...", "Preparing update download...");

        var xhr = new XMLHttpRequest();
        xhr.open("POST", (win.localApiUrl || "http://127.0.0.1:17890") + "/api/update/start", true);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    win.updateStartAcked = true;
                    updateStatusPollTimer.restart();
                } else {
                    win.isDownloadingUpdate = false;
                    win.showToast(I18n.tr("Không thể bắt đầu cập nhật", "Failed to start update"), "error");
                }
            }
        };
        xhr.send(JSON.stringify({
            download_url: win.updateUrl,
            target_version: win.latestVersion
        }));
    }

    function applyUpdateAndRestart() {
        if (win.updateDemo) {
            win.showToast(I18n.tr("Chế độ xem thử: không khởi động lại thật", "Demo mode: no real restart"), "update");
            return;
        }
        win.showToast(I18n.tr("Đang áp dụng bản cập nhật...", "Applying update..."), "update");
        var appPath = "";
        if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && typeof __NutstyBridge.getAppDir === "function") {
            appPath = __NutstyBridge.getAppDir();
        }
        var xhr = new XMLHttpRequest();
        xhr.open("POST", (win.localApiUrl || "http://127.0.0.1:17890") + "/api/update/apply", true);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && typeof __NutstyBridge.quitApp === "function") {
                    __NutstyBridge.quitApp();
                } else {
                    Qt.quit();
                }
            }
        };
        xhr.send(JSON.stringify({ app_dir: appPath }));
    }

    function startListeningAlong(friend) {
        return SocialEngine.startListeningAlong(win, friend);
    }

    function exitListeningAlong() {
        return SocialEngine.exitListeningAlong(win);
    }

    // Host side: may invite while a track is loaded and this window is not following someone else
    readonly property bool canInviteToListen: win.currentTrack !== null && win.currentTrack !== undefined && !win.listeningAlongFriend
    function sendListenInvite(friend) {
        return SocialEngine.sendListenInvite(win, friend);
    }

    function acceptListenInvite(invite) {
        return SocialEngine.acceptListenInvite(win, invite);
    }

    function stopAllCoListening() {
        return SocialEngine.stopAllCoListening(win);
    }

    function kickCoListener(kEmail, kName) {
        return SocialEngine.kickCoListener(win, kEmail, kName);
    }

    function suggestTrackToHost(trk) {
        return SocialEngine.suggestTrackToHost(win, trk);
    }

    function sendChatMessage(text) {
        return SocialEngine.sendChatMessage(win, text);
    }

    function playArtistShuffle(artistItem, candidateTracks) {
        return PlaybackEngine.playArtistShuffle(win, artistItem, candidateTracks);
    }

    property var currentAlbumMetadata: null
    property var localAlbums: []

    function refreshLocalAlbums() {
        localAlbumsProc.running = false;
        localAlbumsProc.command = [win.appDir + "/bin/nutsty-library", "albums"];
        localAlbumsProc.running = true;
    }

    function addTracksToQueue(tracks) {
        return PlaybackEngine.addTracksToQueue(win, tracks);
    }

    function downloadEntireAlbum(tracks) {
        return PlaybackEngine.downloadEntireAlbum(win, tracks);
    }

    function loadArtistDetails(artistNameOrId) {
        return PlaybackEngine.loadArtistDetails(win, artistNameOrId);
    }

    function goBackFromArtist() {
        return PlaybackEngine.goBackFromArtist(win);
    }

    function loadAlbumDetails(alb) {
        return PlaybackEngine.loadAlbumDetails(win, alb);
    }

    function loadPlaylistTracks(pl) {
        return PlaybackEngine.loadPlaylistTracks(win, pl);
    }

    // Every delete goes through the confirm dialog first, which says whether Spotify loses it too
    function requestDeletePlaylist(plId) {
        if (!plId) return;
        var pl = null;
        for (var i = 0; i < win.customPlaylists.length; i++) {
            var p = win.customPlaylists[i];
            if (p && (p.id === plId || p.playlistId === plId)) { pl = p; break; }
        }
        if (!pl) return;
        deletePlaylistModalLoader.ensure().openFor(pl);
    }

    function deleteCustomPlaylist(plId) {
        if (!plId) return;
        if (win.selectedCustomPlaylist && (win.selectedCustomPlaylist.id === plId || win.selectedCustomPlaylist.playlistId === plId)) {
            win.currentView = "library";
            mainGrid.downloadsSubTab = "playlists";
        }
        playlistStore.remove(plId, () => win.showToast(I18n.tr("Đã xóa danh sách phát", "Playlist deleted")));
    }

    function checkAuthStatus() {
        authStatusProc.running = false;
        authStatusProc.command = ["python3", "-u", win.appDir + "/backend/ytmusic_helper.py", "auth_status"];
        authStatusProc.running = true;
    }

    property var currentTrack: null
    property string currentResolvedCover: ""
    onCurrentResolvedCoverChanged: {
        if (win.currentResolvedCover && win.isPlaying) {
            win.fetchSongPalette(win.currentResolvedCover);
        }
    }
    onIsLoadingAudioChanged: {
        if (!win.isLoadingAudio && win.listeningAlongFriend && win.currentTrack)
            Qt.callLater(win.socialTick);
    }
    onCurrentTrackChanged: {
        roomSeekCommit.stop();
        seekDebounceTimer.stop();
        win.receivedSeekStamps = ({});
        listenAlongSeekSafetyTimer.stop();
        if (win.listeningAlongFriend) switchSyncTimer.restart();
        win.lastManualSeekTimestamp = 0;
        bassPulseWake();
        win.currentResolvedCover = "";
        win.triggerUserActiveBoost();
        var coverUrl = win.getTrackCoverUrl(win.currentTrack);
        if (coverUrl) {
            win.fetchSongPalette(coverUrl);
        } else {
            win.paletteRequestUrl = "";
            win.songAccentColor = win.wallpaperAccentColor;
        }
        win.syncCurrentTrackLiked();
        win.syncNowPlaying(true);
        trackChangeReportTimer.restart();
        win.fxOnTrackChanged();
        win.peekTrackInNotch();
        win.keepUpNext();
    }
    // A new track briefly peeks out of the center notch (boring.notch's sneak peek). Not on the
    // track restored at launch, and not in Now Playing, where the cover is already on screen.
    readonly property double launchedAt: Date.now()
    function peekTrackInNotch() {
        var t = win.currentTrack;
        if (!t || win.isNowPlayingOpen || Date.now() - win.launchedAt < 5000) return;
        var title = t.title || t.name || "";
        topHeader.pushTrackPeek(t.videoId || t.path || title, title, t.artist || "", win.getTrackCoverUrl(t) || "");
    }
    property bool isPlaying: false

    // Idle easter egg (notch_idle.js): nothing playing, window on screen and the pointer still
    // for a while, the center notch calls out. Pointer movement re-arms it; a gag already playing
    // runs to its end (a click on it still closes it).
    property double idleSince: Date.now()
    property int idlePlayed: 0
    property string idleLastGag: ""
    readonly property bool idleEligible: !win.isPlaying && win.visible
        && (typeof win.minimized !== "undefined" ? !win.minimized : true)
    function noteUserActive() {
        var now = Date.now();
        if (now - win.idleSince < 400 && win.idlePlayed === 0) return;
        win.idleSince = now;
        win.idlePlayed = 0;
        if (idleGagTimer.running) idleGagTimer.restart();
    }
    function playIdleGag(forced) {
        if (!topHeader.notchMode) return false;
        var gag = forced || IdleGag.pick(Math.random(), win.idleLastGag);
        win.idleLastGag = gag;
        if (forced) topHeader.forceIdleGag(gag, IdleGag.durationOf(gag));
        else topHeader.pushIdleGag(gag, IdleGag.durationOf(gag));
        return true;
    }
    Timer {
        id: idleGagTimer
        interval: Math.max(1000, IdleGag.nextDelay(win.idlePlayed))
        running: win.idleEligible && IdleGag.nextDelay(win.idlePlayed) > 0
        onTriggered: {
            win.playIdleGag("");
            win.idlePlayed += 1;
        }
    }
    // Song gacha (gacha_logic.js): after a while without music the center notch says "Ê" and offers
    // a roll; the reel picks from liked songs, Home's picks and the library, and plays the winner.
    property double gachaQuietSince: Date.now()
    property double gachaLastInvite: 0
    function gachaPool() {
        var homeSongs = [];
        (win.homeSections || []).forEach(sec => (sec && sec.items || []).forEach(it => {
            if (it && it.videoId && !it.browseId && !it.playlistId) homeSongs.push(it);
        }));
        return Gacha.buildPool([win.likedTracksList, win.homeQuickPicks, homeSongs, win.allTracks],
                               t => win.getTrackCoverUrl(t), t => PlaybackEngine.trackKeyOf(t));
    }
    function inviteGacha(force, quick) {
        if (!topHeader.notchMode) return false;
        var lines = [I18n.tr("đang không biết chọn gì hả?", "can't decide what to play?"),
                     I18n.tr("bí rồi thì gacha nè!", "stuck? let fate pick!")];
        var line = lines[Math.floor(Math.random() * lines.length)];
        if (force) topHeader.dismissActivity();
        // covers for the button's stack, which deals through them under the pointer
        var covers = Gacha.pickCandidates(win.gachaPool(), Math.random).map(function (t) { return win.getTrackCoverUrl(t); });
        var shown = topHeader.pushGachaInvite(line, quick ? Gacha.HOVER_INVITE_MS : Gacha.INVITE_MS, covers, quick);
        // a lever called up by hand does not use up the notch's own half-hourly offer
        if (shown && !quick) win.gachaLastInvite = Date.now();
        return shown;
    }
    function rollGacha() {
        var cands = Gacha.pickCandidates(win.gachaPool(), Math.random);
        if (cands.length < 2) {
            win.showToast(I18n.tr("Chưa đủ bài để gacha", "Not enough songs to roll yet"));
            return;
        }
        topHeader.startGacha(cands);
    }
    function playGachaWinner(track) {
        if (!track) return;
        if (PlaybackEngine.isTrackOnline(track)) win.startRadioFromTrack(track);
        else win.playTrack(track);
    }
    Timer {
        id: gachaInviteTimer
        interval: 5000
        repeat: true
        running: !win.isPlaying && win.visible && !win.isCoListeningActive && win.gachaMode !== "off"
        onTriggered: {
            var now = Date.now();
            // the cheap checks first; the pool is only gathered once the time has come
            if (!Gacha.shouldInvite(now, win.gachaQuietSince, win.gachaLastInvite, Gacha.MIN_POOL)) return;
            if (topHeader.activity !== null) return;
            if (win.gachaPool().length < Gacha.MIN_POOL) return;
            win.inviteGacha(false);
        }
    }

    // The recap plays its own snippets: the player pauses while it is open and resumes after
    // Recap: the playing track fades out over ~0.9s and pauses on entry,
    // then resumes at volume 0 and fades back to the user's level on exit.
    property bool resumeAfterRecap: false
    property real recapSavedVolume: 100
    property real recapFadeVol: 0
    property bool recapFadingOut: false
    onRecapFadeVolChanged: {
        if (!recapFadeAnim.running) return;
        var v = Math.round(win.recapFadeVol);
        if (v !== Math.round(win.volume)) win.setVolume(v);
    }
    NumberAnimation {
        id: recapFadeAnim
        target: win
        property: "recapFadeVol"
        easing.type: Easing.InOutQuad
        onFinished: {
            if (!win.recapFadingOut) return;
            win.recapFadingOut = false;
            if (win.isPlaying) win.togglePlay();
            win.setVolume(win.recapSavedVolume);
        }
    }
    function recapFadeTo(to, ms) {
        recapFadeAnim.stop();
        recapFadeAnim.from = win.recapFadeVol;
        recapFadeAnim.to = to;
        recapFadeAnim.duration = ms;
        recapFadeAnim.start();
    }
    Connections {
        target: profileView
        function onStoryActiveChanged() {
            if (profileView.storyActive) {
                if (!win.isPlaying || win.recapFadingOut) return;
                win.resumeAfterRecap = true;
                win.recapSavedVolume = win.volume;
                win.recapFadeVol = win.volume;
                win.recapFadingOut = true;
                win.recapFadeTo(0, 900);
            } else if (win.resumeAfterRecap) {
                win.resumeAfterRecap = false;
                if (win.recapFadingOut) {
                    // Left before the fade finished: still playing, just fade back up.
                    win.recapFadingOut = false;
                } else {
                    win.recapFadeVol = 0;
                    win.setVolume(0);
                    if (!win.isPlaying) win.togglePlay();
                }
                win.recapFadeTo(win.recapSavedVolume, 1200);
            }
        }
    }
    onIsPlayingChanged: {
        if (!win.isPlaying) win.gachaQuietSince = Date.now();
        bassPulseWake();
        win.triggerUserActiveBoost();
        if (win.isPlaying && win.currentTrack) {
            var coverUrl = win.getTrackCoverUrl(win.currentTrack);
            if (coverUrl && (!win.songAccentColor || win.songAccentColor === win.wallpaperAccentColor)) {
                win.fetchSongPalette(coverUrl);
            }
        }
        win.syncNowPlaying(true);
        if (!win.isPlaying && !win.isLoadingAudio) win.reportListeningProgress();
    }
    property real currentTime: 0.0
    property real lastSyncTime: 0.0
    property double lastSyncTimestamp: 0

    // High-precision drift-free 25 FPS clock interpolator for buttery smooth lyrics & progress (cuts CPU load by 60%)
    // Adaptive Throttling: 40ms (25 FPS) when active or desktop lyrics enabled; 250ms (4 FPS) when unfocused
    Timer {
        id: smoothProgressTimer
        // Lite mode: every tick repaints the whole window, so 4 FPS there too
        interval: ((win.isWindowEffectivelyActive || win.desktopLyricsLive) && !win.liteMode) ? 40 : 250
        repeat: true
        running: (win.visible || win.desktopLyricsEnabled) && win.isPlaying
                 && ((!win.isLoadingAudio && win.lastSyncTimestamp > 0) || (win.isLoadingAudio && win.mixActive !== null))
        onTriggered: {
            // AutoMix blend: the incoming song starts at a known moment (blendAtMs) and offset (inStart),
            // so its clock runs from there before mpv reports the new file, instead of sitting at 0:00
            if (win.isLoadingAudio && win.mixActive) {
                var m = win.mixActive;
                win.currentTime = (m.inStart || 0) + Math.max(0, (Date.now() - m.blendAtMs) / 1000.0);
                return;
            }
            var elapsed = (Date.now() - win.lastSyncTimestamp) / 1000.0;
            var newT = win.lastSyncTime + elapsed;
            if (win.totalDuration > 0 && newT > win.totalDuration) {
                newT = win.totalDuration;
            }
            win.currentTime = newT;
        }
    }
    property real totalDuration: 0.0
    property real volume: 100.0
    // mpv outlives a UI restart and keeps its level: the first status after start brings the slider to it
    property bool volumeSyncedFromMpv: false

    property bool isShuffle: false
    // "off" | "all" (loop the queue / playlist) | "one" (loop the current song); see playback_engine.js
    property string repeatMode: "off"
    readonly property bool isRepeat: repeatMode === "one"
    function cycleRepeatMode() {
        win.repeatMode = win.repeatMode === "off" ? "all" : (win.repeatMode === "all" ? "one" : "off");
        win.queueEndedKey = "";
        win.saveSettings();
    }
    // Shuffle without repeats: keys heard this round, and the order they played in (for Previous)
    property var shufflePlayed: ({})
    property var shuffleHistory: []
    property string queueEndedKey: ""
    function resetShuffleRound() {
        win.shufflePlayed = ({});
        win.shuffleHistory = [];
        win.shuffleNextPick = null;
    }
    onIsShuffleChanged: resetShuffleRound()
    onPlayingPlaylistIdChanged: resetShuffleRound()
    onPlayingSourceTitleChanged: resetShuffleRound()
    property bool isNowPlayingOpen: false
    property alias showAmberolDetails: win.isNowPlayingOpen
    property bool isMochySidePanelOpen: false
    property bool upNextTunerOpen: false
    property bool coverTunerOpen: false
    property string mochyActiveTab: "lyrics" // "lyrics" | "queue" | "comments" | "eq"
    // the player bar's lyrics / queue buttons and the Y / Q keys: open that side panel tab, or close it
    function toggleMochyTab(tab) {
        if (win.isMochySidePanelOpen && win.mochyActiveTab === tab) {
            win.isMochySidePanelOpen = false;
        } else {
            win.mochyActiveTab = tab;
            win.isMochySidePanelOpen = true;
            if (win.isNowPlayingOpen) win.isNowPlayingOpen = false;
        }
    }
    property bool isEqEnabled: false
    property var eqGains: EqEngine.FLAT_EQ.slice()
    property var eqCustomPresets: []

    Timer {
        id: eqApplyTimer
        interval: 16
        repeat: false
        onTriggered: win.pushEqToDaemon()
    }
    Timer {
        id: eqSaveTimer
        interval: 350
        repeat: false
        onTriggered: win.saveSettings()
    }
    // Speed, pitch and reverb (Liner keys, see speed_pitch_engine.js / backend/audio_fx.py)
    property var fxState: SpeedPitch.normalize(null)
    property string fxTrackKey: ""
    property bool fxRestoredFromSettings: false
    Timer {
        id: fxApplyTimer
        interval: 16
        repeat: false
        onTriggered: win.pushFxToDaemon()
    }
    Timer {
        id: fxSaveTimer
        interval: 350
        repeat: false
        onTriggered: win.saveSettings()
    }
    function pushFxToDaemon() {
        var payload = SpeedPitch.toPayload(win.fxState);
        Quickshell.execDetached([
            win.appDir + "/bin/nutsty-bridge",
            "set_fx", JSON.stringify(payload)
        ]);
    }
    function setFxState(next) {
        win.fxState = SpeedPitch.normalize(next);
        fxApplyTimer.restart();
        fxSaveTimer.restart();
    }
    // Liner resets speed and pitch on a new track unless "Keep across tracks" is on
    function fxOnTrackChanged() {
        var t = win.currentTrack;
        var key = t ? String(t.videoId || t.path || "") : "";
        if (key === win.fxTrackKey) return;
        var hadTrack = win.fxTrackKey !== "";
        win.fxTrackKey = key;
        if (!hadTrack || !key || win.fxState.keepSpeedAcrossTracks) return;
        if (win.fxState.playbackRate === 1 && win.fxState.pitchSemitones === 0) return;
        win.setFxState(SpeedPitch.resetSpeedAndPitch(win.fxState));
    }
    function pushEqToDaemon() {
        Quickshell.execDetached([
            win.appDir + "/bin/nutsty-bridge",
            "set_eq", win.isEqEnabled ? "1" : "0", JSON.stringify(EqEngine.normalizeEqGains(win.eqGains))
        ]);
    }
    function setEqEnabled(on) {
        win.isEqEnabled = !!on;
        eqApplyTimer.restart();
        eqSaveTimer.restart();
    }
    function setEqGains(gains) {
        win.eqGains = EqEngine.normalizeEqGains(gains);
        eqApplyTimer.restart();
        eqSaveTimer.restart();
    }
    function saveEqCustomPreset(name) {
        var trimmed = String(name || "").trim().slice(0, EqEngine.EQ_PRESET_NAME_MAX);
        if (!trimmed) return;
        var next = [{
            id: "eq_" + Date.now() + "_" + Math.floor(Math.random() * 1000),
            name: trimmed,
            gains: EqEngine.normalizeEqGains(win.eqGains)
        }];
        var prev = EqEngine.normalizeEqCustomPresets(win.eqCustomPresets);
        for (var i = 0; i < prev.length; ++i) {
            if (prev[i].name.toLowerCase() !== trimmed.toLowerCase()) {
                next.push(prev[i]);
            }
        }
        win.eqCustomPresets = EqEngine.normalizeEqCustomPresets(next);
        win.saveSettings();
    }
    function deleteEqCustomPreset(presetId) {
        var prev = EqEngine.normalizeEqCustomPresets(win.eqCustomPresets);
        var out = [];
        for (var i = 0; i < prev.length; ++i) {
            if (prev[i].id !== presetId) out.push(prev[i]);
        }
        win.eqCustomPresets = out;
        win.saveSettings();
    }
    property int mochyPanelStyle: 2 // 1: Flush Split-Rail, 2: Bento Glass Island (User Choice)
    // Preview of the frameless right panel: every tab and the tab buttons share the Up Next lean
    // Right panel look (preview): "classic" framed, "tilt" leaning plane, "type" giant outline type
    // Playing Next list leans in perspective; off keeps it straight
    property bool upNextTilt: false
    // Right sidebar look: 1 floats on the wallpaper with no frame, 2 sits on a frosted card (liner's queue drawer)
    property int sidebarStyle: 2
    onIsNowPlayingOpenChanged: {
        if (win.isNowPlayingOpen) {
            win.isMochySidePanelOpen = false;
        }
        if (typeof bottomPlayer !== "undefined" && bottomPlayer) {
            bottomPlayer.triggerBackdropUpdate();
        }
    }
    onIsMochySidePanelOpenChanged: {
        if (typeof bottomPlayer !== "undefined" && bottomPlayer) {
            bottomPlayer.triggerBackdropUpdate();
        }
    }
    property real widgetX: 60
    property real widgetY: 820

    readonly property var nextTrack: {
        if (!win.currentTrack || !win.currentTracks || win.currentTracks.length <= 1) return null;
        var curIdx = win.currentTracks.findIndex(t => win.isSameTrack(t, win.currentTrack));
        if (curIdx === -1) return null;
        var nextIdx = (curIdx + 1) % win.currentTracks.length;
        return win.currentTracks[nextIdx] || null;
    }

    // Lyrics prefetch (Mochy pattern): resolve the NEXT track's lyrics in the background while the
    // current one plays, so lyrics_helper writes them to the persistent .lrc cache and the switch is instant.
    onNextTrackChanged: lyricsPrefetchTimer.restart()
    Timer {
        id: lyricsPrefetchTimer
        interval: 5000 // after the current track's own lyrics request has settled
        repeat: false
        onTriggered: {
            var t = win.nextTrack;
            if (!t || lyricsPrefetchProc.running) return;
            var title = t.title || t.name || "";
            if (title === "") return;
            var path = t.path || t.file_path || t.filePath || "";
            var dur = (t.duration && Number(t.duration) > 1) ? String(Math.round(Number(t.duration))) : "";
            lyricsPrefetchProc.command = ["python3", "-u", win.appDir + "/backend/lyrics_helper.py",
                                          title, t.artist || "", t.videoId || "", path, dur];
            lyricsPrefetchProc.running = true;
        }
    }
    Process {
        id: lyricsPrefetchProc
        running: false
    }

    Shortcut {
        sequences: ["F11", "Shift+F11"]
        context: Qt.ApplicationShortcut
        onActivated: win.maximized = !win.maximized
    }

    Shortcut {
        sequence: "Ctrl+K"
        context: Qt.ApplicationShortcut
        onActivated: topHeader.searchOpen ? topHeader.closeNotchSearch() : topHeader.openNotchSearch()
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.ApplicationShortcut
        // the recap story closes itself on Esc (claimsKeys)
        enabled: win.shortcutsPanelOpen || topHeader.searchOpen
                 || (!ShortcutKeys.claimsKeys(win.activeFocusItem) && (win.isMochySidePanelOpen || win.isNowPlayingOpen || notchCoach.active))
        onActivated: {
            if (win.shortcutsPanelOpen) {
                shortcutsPanelLoader.item.closeModal();
            } else if (topHeader.searchOpen) {
                topHeader.closeNotchSearch();
            } else if (win.isMochySidePanelOpen) {
                win.isMochySidePanelOpen = false;
            } else if (win.isNowPlayingOpen) {
                win.isNowPlayingOpen = false;
            } else if (notchCoach.active) {
                notchCoach.skip();
            }
        }
    }

    // --- keyboard shortcuts (components/shortcuts.js lists them for the "?" panel and Settings) ---
    // The keys stay off while a text field has the keyboard, or while the focused item reads them
    // itself (claimsKeys: the tick rulers, the recap story).
    readonly property bool shortcutsPanelOpen: shortcutsPanelLoader.item !== null && shortcutsPanelLoader.item.isOpen
    // the Mixtape room plays its own deck: its keys belong to the tape even if focus slipped out of it
    readonly property bool mixtapeOpen: mixtapeViewLoader.item !== null && mixtapeViewLoader.item.isOpen
    readonly property bool keysFree: !((searchView && searchView.isInputActiveFocus)
                                       || win.mixtapeOpen
                                       || ShortcutKeys.isTextItem(win.activeFocusItem)
                                       || ShortcutKeys.claimsKeys(win.activeFocusItem))

    function toggleShortcutsPanel() { shortcutsPanelLoader.ensure().toggle(); }

    function toggleMute() {
        if (win.volume > 0) {
            bottomPlayer.prevVolume = win.volume;
            win.setVolume(0);
        } else {
            win.setVolume(bottomPlayer.prevVolume > 0 ? bottomPlayer.prevVolume : 100);
        }
        bottomPlayer.peekVolume(900);
    }

    function stepVolume(dir) { win.setVolume(ShortcutKeys.stepVolume(win.volume, dir)); bottomPlayer.peekVolume(1000); }

    function stepSeek(dir) {
        if (!win.currentTrack) return;
        win.seekAudio(ShortcutKeys.stepSeek(win.currentTime, win.totalDuration, dir));
    }

    function openNowPlayingTab(tab) {
        if (win.isNowPlayingOpen && ytNowPlayingView.activeTab === tab) {
            win.isNowPlayingOpen = false;
            return;
        }
        win.isMochySidePanelOpen = false;
        win.isNowPlayingOpen = true;
        ytNowPlayingView.activeTab = tab;
    }

    Shortcut {
        sequence: "Space"
        context: Qt.ApplicationShortcut
        enabled: win.keysFree
        onActivated: win.togglePlay()
    }
    Shortcut { sequence: "Ctrl+Right"; context: Qt.ApplicationShortcut; enabled: win.keysFree; onActivated: win.playNext() }
    Shortcut { sequence: "Ctrl+Left"; context: Qt.ApplicationShortcut; enabled: win.keysFree; onActivated: win.playPrev() }
    Shortcut { sequence: "Right"; context: Qt.ApplicationShortcut; enabled: win.keysFree; onActivated: win.stepSeek(1) }
    Shortcut { sequence: "Left"; context: Qt.ApplicationShortcut; enabled: win.keysFree; onActivated: win.stepSeek(-1) }
    Shortcut { sequence: "Up"; context: Qt.ApplicationShortcut; enabled: win.keysFree; onActivated: win.stepVolume(1) }
    Shortcut { sequence: "Down"; context: Qt.ApplicationShortcut; enabled: win.keysFree; onActivated: win.stepVolume(-1) }
    Shortcut { sequence: "M"; context: Qt.ApplicationShortcut; enabled: win.keysFree; onActivated: win.toggleMute() }
    Shortcut { sequence: "L"; context: Qt.ApplicationShortcut; enabled: win.keysFree; onActivated: win.toggleLikeCurrentTrack() }
    Shortcut {
        sequence: "S"
        context: Qt.ApplicationShortcut
        enabled: win.keysFree
        onActivated: { win.isShuffle = !win.isShuffle; win.saveSettings(); }
    }
    Shortcut { sequence: "R"; context: Qt.ApplicationShortcut; enabled: win.keysFree; onActivated: win.cycleRepeatMode() }
    Shortcut {
        sequence: "N"
        context: Qt.ApplicationShortcut
        enabled: win.keysFree
        onActivated: {
            if (!win.isNowPlayingOpen) win.isMochySidePanelOpen = false;
            win.isNowPlayingOpen = !win.isNowPlayingOpen;
        }
    }
    Shortcut { sequence: "Y"; context: Qt.ApplicationShortcut; enabled: win.keysFree; onActivated: win.toggleMochyTab("lyrics") }
    Shortcut { sequence: "Q"; context: Qt.ApplicationShortcut; enabled: win.keysFree; onActivated: win.toggleMochyTab("queue") }
    Shortcut {
        sequence: "Ctrl+,"
        context: Qt.ApplicationShortcut
        onActivated: settingsModal.visible = !settingsModal.visible
    }
    Shortcut { sequences: ["?", "Shift+?"]; context: Qt.ApplicationShortcut; enabled: win.keysFree; onActivated: win.toggleShortcutsPanel() }
    Shortcut { sequence: "Ctrl+/"; context: Qt.ApplicationShortcut; onActivated: win.toggleShortcutsPanel() }

    Component.onCompleted: {
        NotchDrop.judge = p => win.upNextVerdict(p);
        // A crash during Listen Along can leave the suspension flag behind
        Quickshell.execDetached(["python3", win.appDir + "/backend/player_daemon.py", "lossless_suspend", "0"]);
        win.coListeningWasActive = win.isCoListeningActive;
        win.refreshTidalStatus();
        win.loadHomeFeed();
        win.checkAuthStatus();
        win.loadCustomPlaylists();
        win.loadFavoritePlaylists();
        win.refreshLocalAlbums();
        win.fetchFriendsDataFast();
        win.fetchFriendsNotesFast();
        win.fetchCurrentUserProfile();
    }

    Component.onDestruction: {
        win.reportListeningProgress();
        win.sendOfflineSignal();
        Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "pause"]);
    }

    // Concentric Window Corner Mask: R_outer = 24px (R_inner = 16px + 8px margin)
    Item {
        id: windowCornerMask
        anchors.fill: parent
        visible: false
        layer.enabled: !(win.maximized || win.fullscreen) && !(win.liteMode && Qt.platform.os === "windows")
        layer.smooth: true

        Rectangle {
            anchors.fill: parent
            radius: (win.maximized || win.fullscreen) ? 0 : 24
            color: "#ffffff"
        }
    }

    // Master Container with Nutsty Calm Deep Acrylic Aesthetic
    Rectangle {
        id: masterContainer
        anchors.fill: parent
        radius: (win.maximized || win.fullscreen) ? 0 : 24
        color: "transparent"
        border.color: "transparent"
        border.width: 0
        clip: true
        focus: true
        // pointer activity anywhere in the window re-arms the idle easter egg (passive: steals nothing)
        // (only real movement: Qt also sends hover updates when content moves under a still pointer)
        HoverHandler {
            property point lastPos: Qt.point(-1, -1)
            onPointChanged: {
                var p = point.scenePosition;
                if (Math.abs(p.x - lastPos.x) + Math.abs(p.y - lastPos.y) < 3) return;
                lastPos = p;
                win.noteUserActive();
            }
        }
        PointHandler { onActiveChanged: win.noteUserActive() }
        Keys.onPressed: (event) => {
            if (win.mixtapeOpen) {
                // focus slipped out of the room: its keys still go to the tape, not the player bar
                if (mixtapeViewLoader.item.takeKey(event.key)) event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Space) {
                if (searchView && searchView.isInputActiveFocus) return;
                var af = win.activeFocusItem;
                if (af && (("cursorPosition" in af) || ("selectedText" in af))) return;
                event.accepted = true;
                win.togglePlay();
            }
        }

        MouseArea {
            id: userActivitySniffer
            anchors.fill: parent
            z: -1
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            onPositionChanged: win.triggerUserActiveBoost()
        }
        // Any wheel or touchpad scroll, on any page, wakes the player bar's frosted glass. It sits
        // on top but takes no buttons or hover and passes the wheel on, so nothing under it notices.
        MouseArea {
            id: scrollGlassSniffer
            anchors.fill: parent
            z: 100000
            acceptedButtons: Qt.NoButton
            hoverEnabled: false
            onWheel: wheel => { win.triggerBackdropUpdate(400); wheel.accepted = false; }
        }
        // Lite mode on Windows: this layer re-renders the whole window on any change, and the Win32
        // window region from launcher_win.py already rounds the corners there (Linux still needs it)
        layer.enabled: !(win.maximized || win.fullscreen) && !(win.liteMode && Qt.platform.os === "windows")
        layer.smooth: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: windowCornerMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

        // Outer 1px Concentric Hairline Border (R_outer = 24px)
        Rectangle {
            id: windowOuterHairlineBorder
            anchors.fill: parent
            radius: (win.maximized || win.fullscreen) ? 0 : 24
            color: "transparent"
            border.width: (win.maximized || win.fullscreen) ? 0 : 1
            border.color: Qt.rgba(1.0, 1.0, 1.0, 0.16)
            z: 9999
        }

        // =====================================================================
        // Dynamic Backdrop Atmosphere & Foundation:
        // 1. Solid Dark Base Foundation (#0a0b0e):
        //    Always opaque, preventing terminal windows or background apps from bleeding through.
        // 2. Desktop Wallpaper Atmosphere (active when PAUSED / IDLE):
        //    Renders win.currentWallpaperPath with deep frosted MultiEffect blur (blurMax: 64).
        //    Gives the exact Linux Wayland frosted wallpaper aesthetic!
        // 3. Active Song Velvet Aurora Atmosphere (active when PLAYING):
        //    Renders win.currentTrack artwork with ultra-diffuse velvet blur (blurMax: 64).
        //    Cross-fades smoothly over 400ms when playing/pausing music.
        // 4. Adaptive Dark Scrim:
        //    Preserves high-contrast readability for all text, cards, and buttons.
        // =====================================================================
        // Master Live Application Surface (Wallpaper + Ambient + Scrolling UI)
        // Provides the non-recursive live backdrop source for floating overlays:
        // PlayerBarBottom, Popovers, and Modals.
        // =====================================================================
        Item {
            id: masterAppSurface
            anchors.fill: parent

            Item {
                id: masterBackdropStack
                anchors.fill: parent
                z: -1000

                // 1. Solid dark foundation to completely block background windows/terminals
                Rectangle {
                    anchors.fill: parent
                    color: "#0a0b0e"
                }

                // 2. Desktop Wallpaper Atmosphere Wrapper (when paused / idle)
                Item {
                    id: wallpaperAtmosphereWrapper
                    anchors.fill: parent
                    clip: true
                    visible: false

                    Image {
                        id: wallpaperAtmosphereImg
                        anchors.centerIn: parent
                        width: parent.width * 1.15
                        height: parent.height * 1.15
                        source: win.formatFileUrl(win.currentWallpaperPath)
                        sourceSize: Qt.size(360, 200)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                    }
                }

                // width/height, not anchors.fill: an anchored blur keeps its old texture size after
                // maximize -> restore and part of the backdrop goes black
                MultiEffect {
                    id: wallpaperAtmosphereEffect
                    width: masterBackdropStack.width
                    height: masterBackdropStack.height
                    source: wallpaperAtmosphereWrapper
                    visible: wallpaperAtmosphereImg.status === Image.Ready && opacity > 0.02 && (typeof win === "undefined" || !win || Boolean(win.isWindowEffectivelyActive))
                    blurEnabled: opacity > 0.02 && (typeof win === "undefined" || !win || Boolean(win.isWindowEffectivelyActive))
                    blur: 1.0
                    blurMax: Theme.blurAtmosphere
                    saturation: 1.55
                    brightness: 0.02
                    opacity: (win.currentTrack && win.isPlaying) ? 0.0 : 0.88
                    Behavior on opacity {
                        NumberAnimation {
                            duration: 400
                            easing.type: Easing.InOutQuad
                        }
                    }
                }

                // 3. Fluid 2D Chromatic Liquid Warp Artwork Background (1:1 Mochy-Music DirectWarp)
                LiquidWarpBackdrop {
                    id: songAtmosphereEffect
                    anchors.fill: parent
                    source: win.getTrackCoverUrl(win.currentTrack)
                    driveProgress: win.mixBackdropP
                    running: Boolean(win.isPlaying && (typeof win === "undefined" || !win || Boolean(win.isWindowEffectivelyActive)))
                    zoom: 1.6
                    darkScrim: 0.0
                    pulseOn: win.isPlaying && !win.isLoadingAudio
                    pulseSlots: win.bassPulseEnabled && win.currentBassSlots ? win.currentBassSlots.hit : null
                    bodySlots: win.bassPulseEnabled && win.currentBassSlots ? win.currentBassSlots.body : null
                    playhead: win.currentTime
                    playheadStampMs: win.currentTimeStampMs
                    opacity: (win.currentTrack && win.isPlaying) ? 0.88 : 0.0
                    visible: opacity > 0.02
                    Behavior on opacity {
                        NumberAnimation {
                            duration: 400
                            easing.type: Easing.InOutQuad
                        }
                    }
                }
            }

            // 4. Adaptive Dark Scrim (Applied over masterBackdropStack to guarantee text readability)
            Rectangle {
                id: masterScrimOverlay
                anchors.fill: parent
                z: -999
                gradient: Gradient {
                    GradientStop {
                        position: 0.0
                        color: win.isPlaying ? Qt.rgba(0.02, 0.02, 0.04, 0.70) : Qt.rgba(0.02, 0.02, 0.04, 0.52)
                        Behavior on color { ColorAnimation { duration: 400; easing.type: Easing.OutQuad } }
                    }
                    GradientStop {
                        position: 0.40
                        color: win.isPlaying ? Qt.rgba(0.01, 0.01, 0.02, 0.55) : Qt.rgba(0.01, 0.01, 0.02, 0.38)
                        Behavior on color { ColorAnimation { duration: 400; easing.type: Easing.OutQuad } }
                    }
                    GradientStop {
                        position: 1.0
                        color: win.isPlaying ? Qt.rgba(0.01, 0.01, 0.02, 0.35) : Qt.rgba(0.01, 0.01, 0.02, 0.22)
                        Behavior on color { ColorAnimation { duration: 400; easing.type: Easing.OutQuad } }
                    }
                }
            }

        // Ambient Edge Vignette (Option 2 - Cinematic Spatial Depth)
        Item {
            id: ambientVignette
            anchors.fill: parent
            z: 0
            opacity: 0.35

            // Top subtle shade
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 80
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(0.0, 0.0, 0.02, 0.45) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }

            // Bottom subtle shade: kept completely transparent so floating player bar refracts rich atmosphere
            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 120
                color: "transparent"
            }

            // Left edge subtle shade
            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 60
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(0.0, 0.0, 0.02, 0.35) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }

            // Right edge subtle shade
            Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 60
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 1.0; color: Qt.rgba(0.0, 0.0, 0.02, 0.35) }
                }
            }
        }

        // Profile page backdrop: the whole window goes near black under a dot grid while the
        // profile page is open, fading in with the card's morph
        Item {
            id: profileBackdrop
            anchors.fill: parent
            z: 0
            opacity: profileView.visible ? profileView.morph : 0
            visible: opacity > 0.001
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(win.accentColor.r * 0.05, win.accentColor.g * 0.05, win.accentColor.b * 0.06, 0.58)
            }
            DotGrid {
                anchors.fill: parent
            }
        }

        // Note: masterBackdropStack serves as the Single Source of Truth (SSOT) backdrop
        // for all Liquid Glass components (PlayerBarBottom, Modals, Popovers, and ShinyCardContainer).
        // This eliminates nested ShaderEffectSources, prevents infinite FBO dirty-render loops,
        // keeps RAM stable (~180-220 MB), and ensures full vibrant colors are sampled by liquid_glass_frost.frag.


        // 1. Main Application Backdrop & Scrolling Content
        Item {
            id: mainContentBackdrop
            anchors.fill: parent
            // hidden (not just transparent) while the welcome card covers it, so it costs no frames
            opacity: win.homeRevealed ? 1 : 0
            // visible as soon as it is revealed, so the departing card can find the avatar to fly to
            visible: win.homeRevealed || opacity > 0.001
            Behavior on opacity { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }

            ColumnLayout {
                anchors.fill: parent
                spacing: 8

            // Top Nutsty Header & Search
            TopHeaderBar {
                id: topHeader
                Layout.fillWidth: true
                appIconChoice: win.appIconChoice
                appIconCustomSource: win.appIconCustomSource
                // cards answered in (or timed out of) the notch go back to their owners
                onFriendPeekAction: (peek, actionId) => win.openFriendPeek(peek, actionId)
                onNotchAction: (key, actionId) => {
                    if (key === "suggest") suggestTrackToast.notchAnswered(actionId);
                    else if (key === "invite") listenInviteToast.notchAnswered(actionId);
                    else if (key === "resume") resumeListeningToast.notchAnswered(actionId);
                }
                onNotchActionEnded: key => {
                    if (key === "suggest") suggestTrackToast.dismiss();
                    else if (key === "invite") listenInviteToast.dismiss();
                    else if (key === "resume") resumeListeningToast.dismiss();
                }
                // Sắp phát (#13)
                upNextEntries: win.upNext
                sleepActive: win.isSleepTimerActive
                sleepRemaining: win.sleepTimerRemainingSeconds
                sleepTotal: win.sleepTimerTotalSeconds
                sleepMode: win.sleepTimerMode
                onSleepTimerClicked: frostifyIpc.toggleSleepTimer()
                audioSpecs: win.audioSpecs
                isPlaying: win.isPlaying
                coverOf: t => win.getTrackCoverUrl(t)
                onUpNextUndo: PlaybackEngine.removeUpNext(win, win.lastUpNextKeys, true)
                onUpNextRemove: key => PlaybackEngine.removeUpNext(win, [key], false)
                onUpNextClear: PlaybackEngine.removeUpNext(win, win.upNext.map(e => e.key), false)
                onUpNextMove: (from, to) => PlaybackEngine.moveUpNext(win, from, to)
                onUpNextShuffle: win.lastUpNextOrder = PlaybackEngine.shuffleUpNext(win)
                onGachaInviteAccepted: win.rollGacha()
                gachaOnHover: win.gachaMode === "always" && !win.isPlaying && !win.isCoListeningActive  // a song already playing needs no roll
                onGachaHoverSummoned: if (win.gachaPool().length >= Gacha.MIN_POOL) win.inviteGacha(false, true)
                onGachaWon: track => win.playGachaWinner(track)
                onUpNextUnshuffle: { if (win.lastUpNextOrder) PlaybackEngine.orderUpNext(win, win.lastUpNextOrder); win.lastUpNextOrder = null; }
                onUpNextPlay: key => {
                    var e = win.upNext.find(x => x.key === key);
                    if (e) PlaybackEngine.triggerRapidTrackSwitch(win, e.track);
                }
                currentTab: win.currentTab
                currentView: win.currentView
                moods: win.homeMoods
                selectedMood: win.selectedMood
                onMoodSelected: (title, params) => win.selectMood(title, params)
                isSidebarVisible: win.showSidebar
                isNowPlayingOpen: win.isNowPlayingOpen
                isMaximized: Boolean(win.visibility === 4 || win.maximized)
                notchMode: true
                activeLyrics: win.activeLyrics
                lyricsTime: win.lyricsTime
                songLength: win.totalDuration
                lyricsTitle: win.currentTrack ? (win.currentTrack.title || win.currentTrack.name || "") : ""
                lyricsLoading: (typeof ytNowPlayingView !== "undefined" && ytNowPlayingView) ? ytNowPlayingView.isLoadingLyrics : false
                lyricsLive: !win.inBackground
                // the Lyrics tab already shows them
                lyricStripEnabled: win.notchLyricsEnabled && !(win.isMochySidePanelOpen && win.mochyActiveTab === "lyrics")
                liteMode: win.liteMode
                notchBassEnabled: win.notchBassEnabled
                bassSlots: win.currentBassSlots ? win.currentBassSlots.hit : null
                trebleSlots: win.currentBassSlots ? win.currentBassSlots.treble : null
                bassPlayhead: win.currentTime
                bassPlayheadStampMs: win.currentTimeStampMs
                bassPlaying: win.isPlaying && !win.isLoadingAudio && win.isWindowEffectivelyActive
                // everyone in the session but me: the host when I joined, the guests when I host
                perchPeers: {
                    if (!win.isCoListeningActive) return win.testPerchPeers;
                    var out = (win.activeCoListenersDetails || []).slice();
                    if (win.listeningAlongFriend) out.unshift(SocialEngine.normalizePeer(win.listeningAlongFriend));
                    return out;
                }
                frameHeight: masterContainer.height
                onCollapseRequested: win.isNowPlayingOpen = false
                accentColor: win.accentColor
                backgroundSourceItem: masterBackdropStack
                userAvatar: win.currentUserAvatar
                userName: win.currentUserName

                // the faces in the notch: the host manages listeners there; a guest has no card, so it is the profile
                onCoListenersClicked: (cx, cy) => {
                    if (win.activeCoListenersDetails && win.activeCoListenersDetails.length > 0)
                        coListenersPopover.openAt(win.activeCoListenersDetails, cx, cy, true);
                    else topHeader.profileClicked();
                }
                onProfileClicked: {
                    win.isNowPlayingOpen = false;
                    if (win.currentView !== "profile") win.previousView = win.currentView;
                    win.currentView = "profile";
                }
                mixtapeNewCount: win.mixtapeNewCount
                mixtapeLeadColor: win.mixtapeLeadColor
                mixtapeLeadArt: win.mixtapeLeadArt
                mixtapeLeadSender: win.mixtapeLeadSender
                mixtapeArtSource: win.mixtapeArtBase !== "" && win.mixtapeLeadArt >= 0
                    ? win.mixtapeArtBase + "render/cassette_" + win.mixtapeLeadArt + win.mixtapeArtExt : ""
                mixtapeFirstRun: !win.mixtapeFirstRunSeen
                notchMixtapePeekEnabled: win.notchMixtapePeekEnabled
                onMixtapeRequested: win.openMixtapeShelf()
                onMixtapeFirstRunDismissed: win.dismissMixtapeFirstRun()
                onHomeClicked: {
                    win.isNowPlayingOpen = false;
                    if (win.currentView !== "home") win.previousView = win.currentView;
                    win.currentView = "home";
                    win.mainSectionTitle = "Home";
                }
                localTracks: win.allTracks
                profileName: (Quickshell.env("NUTSTY_PROFILE") || "").toLowerCase()
                apiBase: win.localApiUrl
                // search in the notch: SoundCloud and library songs play their own file or URL,
                // the rest go through YouTube Music (matched by title when they have no videoId)
                onSearchPlayRequested: trk => win.playNotchSearchSong(trk)
                onSearchArtistRequested: nameOrId => {
                    win.isNowPlayingOpen = false;
                    win.loadArtistDetails(nameOrId);
                }
                onSearchSeeAllRequested: (q, local) => {
                    win.isNowPlayingOpen = false;
                    if (local) win.filterLocalSearch(q);
                    else if (q) win.performYTSearch(q);
                }
                onSearchClicked: {
                    win.isNowPlayingOpen = false;
                    if (win.currentView !== "search") win.previousView = win.currentView;
                    win.currentView = "search";
                    if (win.lastYTQuery && win.lastYTQuery.trim().length > 0 && win.categorizedSearchData && win.categorizedSearchData.songs) {
                        win.searchViewMode = "results";
                        if (searchView) searchView.viewMode = "results";
                    } else {
                        win.searchViewMode = "suggestions";
                        if (searchView) searchView.viewMode = "suggestions";
                        Qt.callLater(function() {
                            if (searchView) searchView.focusInput();
                        });
                    }
                }
                onLibraryClicked: {
                    win.isNowPlayingOpen = false;
                    var inLibSection = (win.currentView === "library" || win.currentView === "custom_playlist_detail");
                    if (!inLibSection) {
                        if (win.currentView !== "library") win.previousView = win.currentView;
                        if (win.lastLibraryView === "custom_playlist_detail" && win.selectedCustomPlaylist) {
                            win.currentView = "custom_playlist_detail";
                        } else {
                            win.currentView = "library";
                            win.currentAlbumMetadata = null;
                            mainGrid.albumMetadata = null;
                            mainGrid.downloadsSubTab = win.lastLibrarySubTab || "playlists";
                            if (mainGrid.downloadsSubTab === "tracks") {
                                win.browsingTracks = win.allTracks;
                            }
                            win.mainSectionTitle = "Downloads";
                            mainGrid.sectionTitle = "Downloads";
                            if (!playlistStore.loaded) win.loadCustomPlaylists();
                            if (!win.localAlbums || win.localAlbums.length === 0) win.refreshLocalAlbums();
                        }
                    } else {
                        // Already in library: if inside a custom playlist detail, pop back to playlists list
                        if (win.currentView === "custom_playlist_detail") {
                            win.currentView = "library";
                            win.lastLibraryView = "library";
                            mainGrid.downloadsSubTab = win.lastLibrarySubTab || "playlists";
                        }
                    }
                }
                onSettingsClicked: {
                    settingsModal.visible = true;
                }
                unreadNotificationsCount: win.unreadFriendRequestsCount + (win.hasAppUpdate ? 1 : 0) + win.notificationStore.unread
                onNotificationsClicked: (xPos, yPos, centered) => notificationCenter.toggleAt(xPos, yPos, centered)

                onTabSelected: tab => win.filterByTab(tab)
                onCloseWindowRequested: {
                    var profile = (Quickshell.env("NUTSTY_PROFILE") || "").toLowerCase();
                    if (profile && profile !== "user1") {
                        win.sendOfflineSignal();
                        Qt.quit();
                    } else {
                        win.sendToBackground();
                    }
                }
                onMinimizeWindowRequested: {
                    win.sendToBackground();
                }
                onMaximizeWindowRequested: {
                    // Quickshell on Linux has no visibility/showNormal: only win.maximized says it is maximized
                    if (win.fullscreen) {
                        win.fullscreen = false;
                    } else if (win.visibility === 4 || win.maximized) {
                        if (typeof win.showNormal === "function") win.showNormal();
                        else win.maximized = false;
                    } else {
                        if (typeof win.showMaximized === "function") win.showMaximized();
                        else win.maximized = true;
                    }
                }
                onToggleSidebarRequested: {
                    win.showSidebar = !win.showSidebar;
                }

                onBackRequested: {
                    if (win.isNowPlayingOpen) {
                        win.isNowPlayingOpen = false;
                        return;
                    }
                    win.currentAlbumMetadata = null;
                    mainGrid.albumMetadata = null;
                    if (win.currentView === "playlist" || win.currentView === "search") {
                        win.currentView = (win.previousView && win.previousView !== win.currentView) ? win.previousView : "home";
                    } else if (win.currentView === "library" && win.previousView === "home") {
                        win.currentView = "home";
                    } else {
                        win.currentView = "home";
                    }
                }

                onSearchRequested: (query, mode) => {
                    win.pendingSearchQuery = query;
                    win.pendingSearchMode = mode;
                    if (!query || query.trim() === "") {
                        topHeader.suggestions = [];
                        if (mode === "offline") {
                            win.browsingTracks = win.allTracks;
                        }
                        if (win.currentView === "search" && (!win.categorizedSearchData || !win.categorizedSearchData.songs || win.categorizedSearchData.songs.length === 0)) {
                            win.searchViewMode = "suggestions";
                        }
                        return;
                    }
                    if (mode === "online" || win.currentView === "home" || win.currentView === "search") {
                        if (win.currentView !== "search" && win.currentView !== "playlist") {
                            win.previousView = win.currentView;
                        }
                        win.currentView = "search";
                        win.searchViewMode = "suggestions";
                        win.lastYTQuery = query;
                    }
                    suggestionsDebounce.restart();
                    if (mode === "offline") {
                        win.filterLocalSearch(query);
                    }
                }

                onSearchSubmitted: (query, mode) => {
                    win.isNowPlayingOpen = false;
                    win.searchViewMode = "results";
                    if (mode === "online" || win.currentView === "home" || win.currentView === "search" || win.currentView === "playlist") {
                        if (query && query.trim().length > 0) {
                            win.performYTSearch(query.trim());
                        }
                    } else {
                        win.filterLocalSearch(query);
                    }
                }
                onDownloadPopoverRequested: {
                    var dlPopover = downloadPopoverLoader.ensure();
                    dlPopover.isOpen = !dlPopover.isOpen;
                }
            }

            // Main Content Area: YouTube Music Split Experience OR Full-Width Browsing
            Item {
                id: mainContentContainer
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 8
                Layout.rightMargin: (win.isMochySidePanelOpen && win.mochyPanelStyle === 1) ? 0 : 8
                clip: true

                // 1. Browsing Area (Home Feed, Local Library/Downloads, or Artist Page)
                Item {
                    id: browsingContainer
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    // final-width snap so HomeFeed flush-fit recomputes card count once, not per frame.
                    width: parent.width - ((win.isMochySidePanelOpen && !win.isNowPlayingOpen) ? (mochySidePanel.targetPanelWidth + (win.mochyPanelStyle === 1 ? 0 : 16)) : 0)
                    // Stays rendered under the shape reveal; culled only once Now Playing fully covers it
                    visible: !(win.isNowPlayingOpen && ytNowPlayingView.revealReach >= 0.999)
                    enabled: !win.isNowPlayingOpen

                    StackLayout {
                        id: centerStack
                        anchors.fill: parent
                        currentIndex: win.currentView === "home" ? 0 : (win.currentView === "artist" ? 2 : (win.currentView === "search" ? 3 : (win.currentView === "custom_playlist_detail" ? 4 : (win.currentView === "profile" ? 5 : 1))))

                        HomeFeedView {
                            id: homeView
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            backgroundSourceItem: masterBackdropStack
                            moods: win.homeMoods
                            selectedMood: win.selectedMood
                            sections: win.homeSections
                            quickPicks: win.homeQuickPicks
                            featuredPlaylists: win.homeFeaturedPlaylists
                            isLoading: win.isLoadingHome
                            currentTrack: win.currentTrack
                            isPlaying: win.isPlaying
                            isLoadingAudio: win.uiLoadingAudio
                            accentColor: win.accentColor
                            accountName: win.authAccountName
                            accountThumb: win.currentUserAvatar
                            friendsNotes: win.mergedFriendsList
                            myLatestNote: win.myLatestNote
                            // the mixtape room covers this page: its TapHandlers (the notes bar) would
                            // still take a click made inside the room
                            enabled: !win.mixtapeOpen

                            onMoodSelected: (title, params) => win.selectMood(title, params)
                            onTrackPlayRequested: trk => {
                                win.startRadioFromTrack(trk);
                            }
                            onPlaySectionRequested: trks => {
                                if (!trks || trks.length === 0) return;
                                win.currentTracks = trks.slice();
                                win.shuffleNextPick = null;
                                win.playingPlaylistId = "home_section";
                                win.playingSourceTitle = "";
                                var first = win.currentTracks[0];
                                if (first) {
                                    if ((first.path && first.path.startsWith("ytdl://")) || first.videoId) {
                                        win.playOnlineTrack(first, false);
                                    } else {
                                        win.playTrack(first);
                                    }
                                }
                            }
                            onPlaylistSelected: pl => win.handleSelectPlaylist(pl)
                            onTrackContextMenuRequested: (trk, gx, gy) => trackContextMenu.openAt(trk, gx, gy, false)
                            onPostNoteRequested: postNoteModal.openModal()
                            onUserNoteDetailRequested: userNoteDetailModalLoader.ensure().openModal(win.myLatestNote)
                            onPlayFriendTrackRequested: trk => win.playFriendTrack(trk)
                            onAddFriendRequested: win.promptAddFriend()
                            onOpenStoryRequested: (friendData, idx) => {
                                win.refreshFriendsFeedNow();
                                friendStoryModalLoader.ensure().openWithIndex(idx);
                            }
                            likedCount: win.likedTracksList.length
                            downloadsCount: win.allTracks.length
                            myPlaylists: win.homeShortcutPlaylists
                            playingSourceId: win.playingPlaylistId
                            onLibraryOpenRequested: (kind, pl) => win.openLibrarySource(kind, pl)
                            onLibraryPlayRequested: (kind, pl) => win.playLibrarySource(kind, pl)
                        }

                        MainTrackGrid {
                            id: mainGrid
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            tracks: (win.currentView === "library") ? (mainGrid.downloadsSubTab === "favorites" ? win.likedTracksList : (mainGrid.downloadsSubTab === "tracks" ? win.allTracks : win.browsingTracks)) : win.browsingTracks
                            currentTrack: win.currentTrack
                            isPlaying: win.isPlaying
                            isLoadingAudio: win.uiLoadingAudio
                            sectionTitle: win.mainSectionTitle
                            isLoading: win.isSearchingYT
                            albumMetadata: win.currentAlbumMetadata
                            localAlbums: win.localAlbums
                            customPlaylists: win.customPlaylists
                            favoritePlaylists: win.favoritePlaylists
                            accentColor: win.accentColor

                            onToggleFavoritePlaylistRequested: pl => win.toggleFavoritePlaylist(pl)

                            onAddAlbumToQueueRequested: trks => win.addTracksToQueue(trks)
                            onDownloadAlbumRequested: trks => win.downloadEntireAlbum(trks)
                            onAlbumSelected: alb => win.loadAlbumDetails(alb)

                            onPlayAllRequested: {
                                if (!mainGrid.sortedTracks || mainGrid.sortedTracks.length === 0) return;
                                var src = win.resolveMainGridSource();
                                win.currentTracks = mainGrid.sortedTracks.slice();
                                win.shuffleNextPick = null;
                                win.playingPlaylistId = src.id;
                                win.playingSourceTitle = src.title;
                                win.isShuffle = false;
                                var first = win.currentTracks[0];
                                if (first) {
                                    if ((first.path && first.path.startsWith("ytdl://")) || first.videoId) {
                                        win.playOnlineTrack(first, false);
                                    } else {
                                        win.playTrack(first);
                                    }
                                }
                            }
                            onTrackPlayRequested: trk => {
                                if (win.isContextMenuActive) return;
                                if (trk && (trk.type === "album" || (trk.browseId && String(trk.browseId).startsWith("MPREb_")))) {
                                    win.loadAlbumDetails(trk);
                                    return;
                                }
                                // Keep the whole sorted collection in the queue even when picking a song from inline search
                                var activeList = (mainGrid.fullSortedTracks && mainGrid.fullSortedTracks.length > 0)
                                    ? mainGrid.fullSortedTracks
                                    : ((mainGrid.sortedTracks && mainGrid.sortedTracks.length > 0)
                                        ? mainGrid.sortedTracks
                                        : ((mainGrid.tracks && mainGrid.tracks.length > 0) ? mainGrid.tracks : win.browsingTracks));
                                var src = win.resolveMainGridSource();
                                win.playingPlaylistId = src.id;
                                win.playingSourceTitle = src.title;
                                if (activeList && activeList.length > 0) {
                                    PlaybackEngine.syncQueueOrder(win, activeList);
                                }
                                if (trk && ((trk.path && trk.path.startsWith("ytdl://")) || trk.videoId)) {
                                    win.playOnlineTrack(trk, false);
                                } else {
                                    win.playTrack(trk);
                                }
                            }
                            onQueueOrderChanged: trks => {
                                var src = win.resolveMainGridSource();
                                if (src.id && win.playingPlaylistId === src.id && trks && trks.length > 0) {
                                    PlaybackEngine.syncQueueOrder(win, trks);
                                }
                            }
                            onTrackDetailsRequested: trk => {
                                win.currentTrack = trk;
                                win.isNowPlayingOpen = true;
                            }
                            onTrackContextMenuRequested: (trk, gx, gy) => trackContextMenu.openAt(trk, gx, gy, false)
                            onShufflePlayRequested: {
                                if (!mainGrid.sortedTracks || mainGrid.sortedTracks.length === 0) return;
                                var list = mainGrid.sortedTracks.slice();
                                for (var i = list.length - 1; i > 0; i--) {
                                    var j = Math.floor(Math.random() * (i + 1));
                                    var temp = list[i];
                                    list[i] = list[j];
                                    list[j] = temp;
                                }
                                var src = win.resolveMainGridSource();
                                win.currentTracks = list;
                                win.shuffleNextPick = null;
                                win.isShuffle = true;
                                win.playingPlaylistId = src.id;
                                win.playingSourceTitle = src.title;
                                var first = list[0];
                                if (first) {
                                    if ((first.path && first.path.startsWith("ytdl://")) || first.videoId) {
                                        win.playOnlineTrack(first, false);
                                    } else {
                                        win.playTrack(first);
                                    }
                                }
                            }
                            onBatchDeleteRequested: paths => win.batchDeleteTracks(paths)
                            onBatchUnlikeRequested: trks => win.batchRemoveLikedTracks(trks)
                            onCreatePlaylistRequested: trks => createPlaylistModalLoader.ensure().openCreate(trks)
                            onPlaylistSelected: pl => win.handleSelectPlaylist(pl)
                            onPlayPlaylistRequested: (pl, shuffle) => win.playCustomPlaylist(pl, shuffle)
                            onEditPlaylistRequested: pl => createPlaylistModalLoader.ensure().openEdit(pl)
                            onDeletePlaylistRequested: plId => win.requestDeletePlaylist(plId)
                            onSpotifyImportRequested: spotifyImportModal.openModal()
                            // "Phát nhóm này": one date / letter / artist group of the library timeline
                            onGroupPlayRequested: trks => {
                                if (!trks || trks.length === 0) return;
                                var src = win.resolveMainGridSource();
                                win.currentTracks = trks.slice();
                                win.shuffleNextPick = null;
                                win.playingPlaylistId = src.id || "library_group";
                                win.playingSourceTitle = src.title;
                                win.isShuffle = false;
                                var first = trks[0];
                                if ((first.path && first.path.startsWith("ytdl://")) || first.videoId) {
                                    win.playOnlineTrack(first, false);
                                } else {
                                    win.playTrack(first);
                                }
                            }
                        }

                        ArtistDetailView {
                            id: artistView
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            artistData: win.currentArtistData
                            isLoading: win.isLoadingArtist
                            currentTrack: win.currentTrack
                            isPlaying: win.isPlaying
                            followedArtists: win.followedArtists

                            onBackRequested: win.goBackFromArtist()
                            onPlayTrackRequested: (trk, index, trackList) => {
                                if (win.isContextMenuActive) return;
                                win.currentTracks = trackList.slice();
                                win.shuffleNextPick = null;
                                win.playingPlaylistId = "artist_tracks";
                                win.playingSourceTitle = (win.currentArtistData && win.currentArtistData.name) ? win.currentArtistData.name : "";
                                if (trk) {
                                    if ((trk.path && trk.path.startsWith("ytdl://")) || trk.videoId) {
                                        win.playOnlineTrack(trk, false);
                                    } else {
                                        win.playTrack(trk);
                                    }
                                }
                            }
                            onStartRadioRequested: item => {
                                if (item && item.id) {
                                    win.startRadioFromTrack(item);
                                }
                            }
                            onShuffleArtistRequested: artistObj => {
                                win.playArtistShuffle(artistObj ? (artistObj.metadata || artistObj) : null, artistObj ? (artistObj.popular || []) : []);
                            }
                            onViewAlbumRequested: alb => win.loadAlbumDetails(alb)
                            onOpenArtistRequested: (name, chId) => win.loadArtistDetails(chId || name)
                            onTrackContextMenuRequested: (trk, gx, gy) => trackContextMenu.openAt(trk, gx, gy, false)
                            onToggleFollowRequested: (chId, aName, currFollowed) => win.toggleFollowArtist(chId, aName, currFollowed)
                        }

                        CategorizedSearchView {
                            id: searchView
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            searchData: win.categorizedSearchData
                            isLoading: win.isSearchingYT
                            currentQuery: win.lastYTQuery
                            accentColor: win.accentColor
                            currentTrack: win.currentTrack
                            isPlaying: win.isPlaying
                            isLoadingAudio: win.uiLoadingAudio
                            viewMode: win.searchViewMode
                            backgroundSourceItem: masterBackdropStack

                            onTrackPlayRequested: trk => {
                                if (win.isContextMenuActive) return;
                                if (trk && (trk.type === "album" || (trk.browseId && String(trk.browseId).startsWith("MPREb_")))) {
                                    win.loadAlbumDetails(trk);
                                    return;
                                }
                                if (searchView.activeTab === "songs" && searchView.songsFilterItems && searchView.songsFilterItems.length > 0) {
                                    win.currentTracks = searchView.songsFilterItems.slice();
                                } else if (win.categorizedSearchData && win.categorizedSearchData.songs && win.categorizedSearchData.songs.length > 0) {
                                    win.currentTracks = win.categorizedSearchData.songs.slice();
                                }
                                win.shuffleNextPick = null;
                                win.playingPlaylistId = "";
                                win.playingSourceTitle = "";
                                if (trk && ((trk.path && trk.path.startsWith("ytdl://")) || trk.videoId)) {
                                    win.playOnlineTrack(trk, false);
                                } else {
                                    win.playTrack(trk);
                                }
                                win.isNowPlayingOpen = false;
                            }
                            onArtistShuffleRequested: (artistItem, candidateTracks) => {
                                win.playArtistShuffle(artistItem, candidateTracks);
                            }
                            onStartRadioRequested: trk => {
                                win.startRadioFromTrack(trk);
                                win.isNowPlayingOpen = false;
                            }
                            onArtistSelected: (aName, bId) => {
                                win.loadArtistDetails(bId || aName);
                            }
                            onAlbumSelected: alb => {
                                win.loadAlbumDetails(alb);
                            }
                            onPlaylistSelected: pl => win.handleSelectPlaylist(pl)
                            onTrackContextMenuRequested: (trk, gx, gy) => {
                                trackContextMenu.openAt(trk, gx, gy, false);
                            }
                            onSearchRequested: q => {
                                win.fetchSearchSuggestions(q);
                            }
                            onSearchSubmitted: q => {
                                win.isNowPlayingOpen = false;
                                win.searchViewMode = "results";
                                searchView.viewMode = "results";
                                win.lastYTQuery = q;
                                win.performYTSearch(q);
                            }
                            onSuggestionClicked: q => {
                                win.isNowPlayingOpen = false;
                                win.searchViewMode = "results";
                                searchView.viewMode = "results";
                                win.lastYTQuery = q;
                                win.performYTSearch(q);
                            }
                            onSuggestionFillRequested: q => {
                                searchView.setSearchInput(q);
                            }
                            onBackRequested: {
                                win.currentView = (win.previousView && win.previousView !== "search") ? win.previousView : "home";
                            }
                        }

                        PlaylistDetailView {
                            id: playlistDetailView
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            playlist: win.selectedCustomPlaylist
                            currentTrack: win.currentTrack
                            isPlaying: win.isPlaying
                            isLoadingAudio: win.uiLoadingAudio
                            accentColor: win.accentColor

                            onBackRequested: {
                                win.currentView = "library";
                                win.lastLibraryView = "library";
                                mainGrid.downloadsSubTab = "playlists";
                                win.browsingTracks = win.allTracks;
                            }
                            onPlayAllRequested: trks => win.playCustomPlaylistTracks(trks, false)
                            onShuffleRequested: trks => win.playCustomPlaylistTracks(trks, true)
                            onEditRequested: pl => createPlaylistModalLoader.ensure().openEdit(pl)
                            onDeleteRequested: plId => win.requestDeletePlaylist(plId)
                            onLibraryTabRequested: key => win.openLibraryTab(key)
                            onOtherPlaylistRequested: pl => win.handleSelectPlaylist(pl)
                            onCreatePlaylistRequested: createPlaylistModalLoader.ensure().openCreate([])
                            onTrackPlayRequested: (trk, index, trackList) => {
                                if (win.isContextMenuActive) return;
                                win.currentTracks = trackList.slice();
                                win.shuffleNextPick = null;
                                win.playingPlaylistId = win.selectedCustomPlaylist ? (win.selectedCustomPlaylist.id || win.selectedCustomPlaylist.playlistId || "custom_playlist") : "custom_playlist";
                                win.playingSourceTitle = win.selectedCustomPlaylist ? (win.selectedCustomPlaylist.title || win.selectedCustomPlaylist.name) : "";
                                if (trk) {
                                    if ((trk.path && trk.path.startsWith("ytdl://")) || trk.videoId) {
                                        win.playOnlineTrack(trk, false);
                                    } else {
                                        win.playTrack(trk);
                                    }
                                }
                            }
                            onRemoveTrackRequested: (plId, trk) => win.removeTrackFromCustomPlaylist(plId, trk)
                            onAddTracksRequested: pl => playlistTrackSearchModal.openModal(pl)
                            onReorderTrackRequested: (plId, fromIdx, toIdx) => win.reorderTrackInCustomPlaylist(plId, fromIdx, toIdx)
                            onTrackContextMenuRequested: (trk, gx, gy) => trackContextMenu.openAt(trk, gx, gy, false)
                        }

                        ProfileView {
                            id: profileView
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            // the recap story covers the whole window, not just the page
                            storyHost: masterContainer
                            storyRadius: masterContainer.radius
                            userName: win.currentUserName
                            userTag: win.currentUserTag
                            avatarUrl: win.currentUserAvatar
                            joinedAt: win.listenerCardJoinedAt
                            cardNumber: win.listenerCardNumber
                            liteMode: win.liteMode
                            accentColor: win.accentColor
                            playlists: win.customPlaylists
                            forceRecap: Quickshell.env("NUTSTY_FORCE_RECAP") === "1"
                            onTrackRequested: row => win.playFromHistory(row)
                            onArtistRequested: name => { if (name) win.loadArtistDetails(name); }
                            onPlaylistRequested: pl => win.openCustomPlaylistDetail(pl)
                            appVersion: win.appVersion
                            onAboutRequested: whatsNewModalLoader.ensure().openModal(win.updateReleaseNotes)
                            mixtapeNewCount: win.mixtapeNewCount
                            mixtapeLeadColor: win.mixtapeLeadColor
                            onMixtapeRequested: win.openMixtapeShelf()
                        }
                    }
                }

                // Live tuner for the Up Next lean; opened with `ipc call nutsty toggleUpNextTuner`
                LiveTuner {
                    target: mochySidePanel
                    accentColor: win.accentColor
                    title: I18n.tr("Chỉnh độ nghiêng Phát tiếp theo", "Tune the Up Next lean")
                    defaults: ({ upNextRotY: 16, upNextRotX: 0, upNextRotZ: 0, upNextPerspective: 780, upNextPivotX: 0.42, upNextPivotY: 0.61 })
                    rows: [
                        { label: I18n.tr("Xoay ngang (mép trái lùi xa)", "Turn sideways (left edge recedes)"), prop: "upNextRotY", from: -45, to: 45 },
                        { label: I18n.tr("Ngả trước sau (dương: đầu trên lùi xa)", "Tip back (positive: top recedes)"), prop: "upNextRotX", from: -30, to: 30 },
                        { label: I18n.tr("Xoay phẳng trên màn hình", "Roll in the screen plane"), prop: "upNextRotZ", from: -15, to: 15 },
                        { label: I18n.tr("Khoảng cách nhìn (nhỏ: phối cảnh mạnh)", "Viewing distance (small: stronger perspective)"), prop: "upNextPerspective", from: 300, to: 3000, step: 10, digits: 0 },
                        { label: I18n.tr("Điểm tựa ngang (0 trái, 1 phải)", "Pivot across (0 left, 1 right)"), prop: "upNextPivotX", from: 0, to: 1, step: 0.01, digits: 2 },
                        { label: I18n.tr("Tầm mắt (0 đỉnh, 1 đáy danh sách)", "Eye height (0 top, 1 bottom of list)"), prop: "upNextPivotY", from: 0, to: 1, step: 0.01, digits: 2 }
                    ]
                    visible: win.upNextTunerOpen && mochySidePanel.visible
                    anchors.top: parent.top
                    anchors.topMargin: 16
                    anchors.right: mochySidePanel.left
                    anchors.rightMargin: 16
                    z: 50
                }
                // Live tuner for the big type cover; opened with `ipc call nutsty toggleCoverTuner`
                LiveTuner {
                    target: mochySidePanel
                    accentColor: win.accentColor
                    title: I18n.tr("Chỉnh bìa kiểu Chữ lớn", "Tune the Big type cover")
                    defaults: ({ coverTop: -10, coverLeft: -22, coverRight: -13, coverLength: 0.99, coverFeather: 59, coverFadeStart: 0.62, coverLyricsAt: 0.94, auraSpill: 30, auraStrength: 0.71 })
                    rows: [
                        { label: I18n.tr("Mép trên (âm: đẩy lên)", "Top edge (negative: up)"), prop: "coverTop", from: -200, to: 200, step: 1, digits: 0 },
                        { label: I18n.tr("Mép trái (âm: tràn ra ngoài)", "Left edge (negative: spill out)"), prop: "coverLeft", from: -300, to: 200, step: 1, digits: 0 },
                        { label: I18n.tr("Mép phải (âm: tràn ra ngoài)", "Right edge (negative: spill out)"), prop: "coverRight", from: -100, to: 200, step: 1, digits: 0 },
                        { label: I18n.tr("Độ dài (so với bề ngang bảng)", "Length (times the panel width)"), prop: "coverLength", from: 0.5, to: 2.0, step: 0.01, digits: 2 },
                        { label: I18n.tr("Độ mờ ba mép trên, trái, phải", "Blur on the top and side edges"), prop: "coverFeather", from: 0, to: 160, step: 1, digits: 0 },
                        { label: I18n.tr("Đáy bắt đầu mờ (0 đỉnh, 1 đáy bìa)", "Bottom fade starts (0 top, 1 bottom)"), prop: "coverFadeStart", from: 0.1, to: 0.98, step: 0.01, digits: 2 },
                        { label: I18n.tr("Lời bắt đầu (0 đỉnh, 1 đáy bìa)", "Lyrics start (0 top, 1 bottom)"), prop: "coverLyricsAt", from: 0.3, to: 1.2, step: 0.01, digits: 2 },
                        { label: I18n.tr("Quầng tỏa ra ngoài bảng", "Glow spread past the panel"), prop: "auraSpill", from: 0, to: 400, step: 1, digits: 0 },
                        { label: I18n.tr("Độ đậm quầng tỏa", "Glow strength"), prop: "auraStrength", from: 0, to: 1, step: 0.01, digits: 2 }
                    ]
                    visible: win.coverTunerOpen && mochySidePanel.visible
                    // Far left of the window, clear of the cover and its glow
                    anchors.top: parent.top
                    anchors.topMargin: 16
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    z: 50
                }

                // 2. Mochy Signature Side Panel (Poster & Expressive Typography)
                MochySidePanel {
                    id: mochySidePanel
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    // Same top and bottom edges as the browsing area on the left, so both columns line up
                    anchors.rightMargin: win.mochyPanelStyle === 1 ? 0 : 8
                    // Style 2 floats its card clear of the window's bottom edge, like liner's drawer
                    anchors.bottomMargin: win.sidebarStyle === 2 ? 14 : 0
                    upNextTilt: win.upNextTilt
                    cardLook: win.sidebarStyle === 2
                    glassSource: masterBackdropStack
                    glassScrim: masterScrimOverlay
                    // Fixed width + transform slide: content never re-lays out per frame (no FBO realloc / cover reflow)
                    width: targetPanelWidth
                    property real revealProgress: (win.isMochySidePanelOpen && !win.isNowPlayingOpen) ? 1.0 : 0.0
                    // Swiftify bounce on a transform-only value: overshoots on open, critically damped on close (no re-flash)
                    Behavior on revealProgress {
                        SpringAnimation {
                            spring: 4
                            damping: (win.isMochySidePanelOpen && !win.isNowPlayingOpen) ? 0.32 : 1.0
                            epsilon: 0.002
                        }
                    }
                    readonly property real occupiedWidth: width * Math.min(1.0, revealProgress)
                    transform: Translate { x: (1.0 - mochySidePanel.revealProgress) * (mochySidePanel.width + 24) }
                    visible: revealProgress > 0.001 && !win.isNowPlayingOpen
                    opacity: Math.max(0.0, Math.min(1.0, revealProgress))
                    enabled: win.isMochySidePanelOpen && !win.isNowPlayingOpen
                    z: 10

                    // Keyed to the slide, not the open flag: closing keeps blur and glass alive until the panel is off screen
                    isEffectivelyActive: win.isWindowEffectivelyActive && !win.isNowPlayingOpen && revealProgress > 0.001

                    activeTab: win.mochyActiveTab
                    currentTrack: win.currentTrack
                    currentTracks: win.currentTracks
                    currentTime: win.currentTime
                    lyricsOffsetMs: win.lyricsOffsetMs
                    syncTime: win.lastSyncTime
                    syncStamp: win.lastSyncTimestamp
                    totalDuration: win.totalDuration
                    isPlaying: win.isPlaying
                    accentColor: win.accentColor
                    activeLyrics: win.activeLyrics
                    isLoadingLyrics: (typeof ytNowPlayingView !== "undefined" && ytNowPlayingView) ? ytNowPlayingView.isLoadingLyrics : false
                    resolvedSquareImage: win.currentResolvedCover

                    isLiked: win.isCurrentTrackLiked

                    onCloseRequested: win.isMochySidePanelOpen = false
                    isLoggedIn: win.isAuthLoggedIn
                    isEqEnabled: win.isEqEnabled
                    eqGains: win.eqGains
                    eqCustomPresets: win.eqCustomPresets
                    fx: win.fxState
                    onFxUpdated: next => win.setFxState(next)
                    bitPerfectActive: win.bitPerfectActive
                    onTabRequested: tab => win.mochyActiveTab = tab
                    onEqEnabledToggled: enabled => win.setEqEnabled(enabled)
                    onEqGainsUpdated: gains => win.setEqGains(gains)
                    onEqSavePresetRequested: name => win.saveEqCustomPreset(name)
                    onEqDeletePresetRequested: presetId => win.deleteEqCustomPreset(presetId)
                    onOpenDetailsRequested: {
                        win.isMochySidePanelOpen = false;
                        win.isNowPlayingOpen = true;
                    }
                    onSeekRequested: sec => win.seekAudio(sec)
                    onPlayPauseRequested: win.togglePlay()
                    onNextRequested: win.playNext()
                    onPreviousRequested: win.playPrev()
                    onToggleLikeRequested: win.toggleLikeCurrentTrack()
                    onTrackPlayRequested: (trk, idx) => {
                        if (win.isContextMenuActive) return;
                        if (trk) {
                            if ((trk.path && trk.path.startsWith("ytdl://")) || trk.videoId) {
                                win.playOnlineTrack(trk, false);
                            } else {
                                win.playTrack(trk);
                            }
                        }
                    }
                    onTrackContextMenuRequested: (trk, gx, gy) => trackContextMenu.openAt(trk, gx, gy, false)
                    onQueueMoveRequested: (from, to) => win.moveQueueTrack(from, to)
                }

                // 3. YouTube Music Split-Screen Now Playing View (Full-Width Experience)
                YTMusicNowPlayingView {
                    id: ytNowPlayingView
                    objectName: "ytMusicNowPlayingView"
                    anchors.fill: parent
                    chromeInNotch: topHeader.notchMode
                    notchHost: topHeader.nowPlayingNotchHost
                    lyricsOffsetMs: win.lyricsOffsetMs
                    onLyricsOffsetRequested: ms => win.setLyricsOffset(ms)
                    onLyricsSourcePicked: key => {
                        win.lyricsSource = key;
                        win.saveSettings();
                        ytNowPlayingView.applyLyricsSource(key);
                    }
                    visible: revealReach > 0.0
                    enabled: win.isNowPlayingOpen

                    // Shape reveal (open/close): a random spinning petal grows from the window centre.
                    // The layer exists only mid-animation, so the open view renders with zero overhead.
                    property real revealReach: 0.0
                    property real revealSpin: 0.0
                    property real revealSpinTo: 0.0
                    property vector4d revealShape: Qt.vector4d(8, 0.32, 0.45, 0)
                    readonly property point revealOrigin: Qt.point(width / 2, height / 2)
                    readonly property var revealShapes: [
                        Qt.vector4d(9, 0.09, 1.0, 0),   // cookie9
                        Qt.vector4d(6, 0.10, 1.0, 0),   // cookie6
                        Qt.vector4d(4, 0.42, 0.55, 0),  // clover4
                        Qt.vector4d(8, 0.28, 0.6, 0),   // clover8
                        Qt.vector4d(8, 0.14, 2.2, 0),   // sunny
                        Qt.vector4d(8, 0.26, 2.6, 0),   // verySunny
                        Qt.vector4d(10, 0.16, 1.5, 0),  // softBurst
                        Qt.vector4d(12, 0.24, 2.8, 0),  // burst
                        Qt.vector4d(8, 0.32, 0.45, 0),  // flower
                        Qt.vector4d(6, 0.18, 0.5, 0),   // puffy
                        Qt.vector4d(5, 0.12, 3.0, 0),   // pentagon
                        Qt.vector4d(6, 0.08, 4.0, 0)    // gem
                    ]
                    // Pixel radius that reaches the farthest window corner from the origin
                    readonly property real revealFullRadius: {
                        var ox = revealOrigin.x, oy = revealOrigin.y;
                        var dx = Math.max(ox, width - ox), dy = Math.max(oy, height - oy);
                        return Math.sqrt(dx * dx + dy * dy) / Math.max(0.05, 1.0 - revealShape.y) + 2;
                    }

                    function prepareReveal() {
                        var s = revealShapes[Math.floor(Math.random() * revealShapes.length)];
                        revealShape = s;
                    }

                    Connections {
                        target: win
                        function onIsNowPlayingOpenChanged() {
                            revealCloseAnim.stop();
                            revealOpenAnim.stop();
                            revealCloseWarmup.stop();
                            if (win.isNowPlayingOpen) {
                                ytNowPlayingView.revealArmed = false;
                                if (ytNowPlayingView.revealReach <= 0.0) ytNowPlayingView.prepareReveal();
                                ytNowPlayingView.revealSpinTo = ytNowPlayingView.revealSpin + Math.PI * 1.6;
                                revealOpenAnim.start();
                            } else {
                                ytNowPlayingView.revealSpinTo = ytNowPlayingView.revealSpin + Math.PI * 1.4;
                                // Turn the mask layer and its backdrop copies on while the view is still full
                                // (reach 1 shows everything), and start shrinking only once they have rendered.
                                // Starting both in one frame showed an empty, unmasked frame before the animation.
                                ytNowPlayingView.revealArmed = true;
                                revealCloseWarmup.restart();
                            }
                        }
                    }
                    property bool revealArmed: false
                    Timer {
                        id: revealCloseWarmup
                        interval: 34   // about two frames at 60 Hz
                        onTriggered: if (!win.isNowPlayingOpen) revealCloseAnim.start()
                    }
                    SequentialAnimation {
                        id: revealOpenAnim
                        ParallelAnimation {
                            SequentialAnimation {
                                NumberAnimation { target: ytNowPlayingView; property: "revealReach"; to: 0.2; duration: 260; easing.type: Easing.OutBack; easing.overshoot: 2.4 }
                                PauseAnimation { duration: 60 }
                                NumberAnimation { target: ytNowPlayingView; property: "revealReach"; to: 1.0; duration: 280; easing.type: Easing.InBack; easing.overshoot: 1.2 }
                            }
                            NumberAnimation { target: ytNowPlayingView; property: "revealSpin"; to: ytNowPlayingView.revealSpinTo; duration: 600 }
                        }
                    }
                    ParallelAnimation {
                        id: revealCloseAnim
                        NumberAnimation { target: ytNowPlayingView; property: "revealReach"; to: 0.0; duration: 520; easing.type: Easing.OutCubic }
                        NumberAnimation { target: ytNowPlayingView; property: "revealSpin"; to: ytNowPlayingView.revealSpinTo; duration: 520; easing.type: Easing.OutCubic }
                        onFinished: ytNowPlayingView.revealArmed = false
                    }

                    layer.enabled: revealReach > 0.0 && (revealArmed || revealReach < 0.999)
                    layer.effect: ShaderEffect {
                        property variant source
                        property vector2d u_size: Qt.vector2d(ytNowPlayingView.width, ytNowPlayingView.height)
                        property vector2d u_origin: Qt.vector2d(ytNowPlayingView.revealOrigin.x, ytNowPlayingView.revealOrigin.y)
                        property vector4d u_shape: ytNowPlayingView.revealShape
                        property real u_reach: ytNowPlayingView.revealReach * ytNowPlayingView.revealFullRadius
                        property real u_spin: ytNowPlayingView.revealSpin
                        fragmentShader: Qt.resolvedUrl("assets/shaders/shape_reveal.frag.qsb")
                    }

                    // Opaque copy of the app backdrop under the view while the shape mask is active:
                    // the view itself is transparent (backdrop lives in masterBackdropStack).
                    ShaderEffectSource {
                        z: -1000
                        anchors.fill: parent
                        visible: ytNowPlayingView.layer.enabled
                        live: visible
                        sourceItem: visible ? masterBackdropStack : null
                        sourceRect: visible ? ytNowPlayingView.mapToItem(masterBackdropStack, 0, 0, ytNowPlayingView.width, ytNowPlayingView.height) : Qt.rect(0, 0, 0, 0)
                    }
                    // The dark scrim and edge vignette sit outside masterBackdropStack; copy them too so the
                    // inside of the petal is exactly as opaque as the settled view (not a brighter, clear blur).
                    ShaderEffectSource {
                        z: -999
                        anchors.fill: parent
                        visible: ytNowPlayingView.layer.enabled
                        live: visible
                        sourceItem: visible ? masterScrimOverlay : null
                        sourceRect: visible ? ytNowPlayingView.mapToItem(masterScrimOverlay, 0, 0, ytNowPlayingView.width, ytNowPlayingView.height) : Qt.rect(0, 0, 0, 0)
                    }
                    ShaderEffectSource {
                        z: -998
                        anchors.fill: parent
                        visible: ytNowPlayingView.layer.enabled
                        live: visible
                        sourceItem: visible ? ambientVignette : null
                        sourceRect: visible ? ytNowPlayingView.mapToItem(ambientVignette, 0, 0, ytNowPlayingView.width, ytNowPlayingView.height) : Qt.rect(0, 0, 0, 0)
                    }

                    track: win.currentTrack
                    appDir: win.appDir
                    audioSpecs: win.audioSpecs
                    animatedCoverEnabled: win.animatedCoverEnabled
                    canvasPreference: win.canvasPreference
                    currentTime: win.currentTime
                    totalDuration: win.totalDuration
                    isPlaying: win.isPlaying
                    isLoadingAudio: win.uiLoadingAudio
                    isShuffle: win.isShuffle
                    repeatMode: win.repeatMode
                    volume: win.bitPerfectActive ? 100 : win.volume
                    queueTracks: win.currentTracks
                    playingPlaylistTitle: win.playingSourceTitle || I18n.tr("Hàng đợi", "Queue")
                    accentColor: win.accentColor
                    backgroundSourceItem: masterBackdropStack
                    listeningAlongFriend: win.listeningAlongFriend
                    lyricsRomanizationEnabled: win.lyricsRomanizationEnabled
                    mixUpcoming: win.mixUpcoming
                    mixActive: win.mixActive

                    onExitListeningAlongRequested: win.exitListeningAlong()
                    onSeekRequested: sec => win.seekAudio(sec)
                    onPlayPauseRequested: win.togglePlay()
                    onNextRequested: win.playNext()
                    onPrevRequested: win.playPrev()
                    onShuffleToggleRequested: { win.isShuffle = !win.isShuffle; win.saveSettings(); }
                    onRepeatToggleRequested: win.cycleRepeatMode()
                    onVolumeChangeRequested: v => win.setVolume(v)
                    onPlayTrackRequested: (trk, index) => {
                        if (trk && ((trk.path && trk.path.startsWith("ytdl://")) || trk.videoId)) {
                            win.playOnlineTrack(trk, false);
                        } else {
                            win.playTrack(trk);
                        }
                    }
                    onTrackContextMenuRequested: (trk, gx, gy, isQ) => trackContextMenu.openAt(trk, gx, gy, isQ)
                    onNowPlayingMenuRequested: (trk, gx, gy) => trackContextMenu.openAt(trk, gx, gy, false, true)
                    isSleepTimerActive: win.isSleepTimerActive
                    sleepTimerRemainingSeconds: win.sleepTimerRemainingSeconds
                    sleepTimerTotalSeconds: win.sleepTimerTotalSeconds
                    sleepTimerMode: win.sleepTimerMode
                    sleepTimerFade: win.sleepTimerFade
                    onSleepTimerStartRequested: (seconds, fade) => win.startSleepTimer(seconds, "duration", fade)
                    onSleepTimerEndOfTrackRequested: win.startSleepTimer(0, "end_of_track")
                    onSleepTimerCancelRequested: win.cancelSleepTimer()
                    onPlaylistSelected: pl => {
                        win.handleSelectPlaylist(pl);
                        win.isNowPlayingOpen = false;
                    }
                    onArtistSelected: (name, chId) => {
                        win.loadArtistDetails(chId || name);
                        win.isNowPlayingOpen = false;
                    }
                    onCollapseRequested: {
                        win.isNowPlayingOpen = false;
                    }
                    onRateSongRequested: (vid, r) => win.rateSong(vid, r)
                    onSongDisliked: trk => win.handleDislikedTrack(trk)
                    onDownloadRequested: trk => win.downloadTrack(trk)
                    onQueueUpdated: newTracks => { win.currentTracks = newTracks; }
                    onSquareCoverResolved: (url, isSquare) => {
                        if (url) {
                            win.currentResolvedCover = url;
                            win.fetchSongPalette(url);
                        }
                    }
                }
            }
        }
    }
    }

        // 2. Floating Liquid Glass Player Bar (Centered Glass Capsule Dock)
        PlayerBarBottom {
            id: bottomPlayer
            opacity: win.homeRevealed ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 16
            anchors.horizontalCenter: parent.horizontalCenter
            readonly property real targetCenterOffset: (win.isMochySidePanelOpen && !win.isNowPlayingOpen)
                ? -Math.round((mochySidePanel.targetPanelWidth + (win.mochyPanelStyle === 1 ? 0 : 16)) / 2)
                : 0
            anchors.horizontalCenterOffset: targetCenterOffset
            // Targets bind to the FINAL panel width so these Behaviors run once instead of restarting every frame
            Behavior on anchors.horizontalCenterOffset { SpringAnimation { spring: 4; damping: 0.32; epsilon: 0.5 } }
            readonly property real targetMaxAvailableWidth: (win.isMochySidePanelOpen && !win.isNowPlayingOpen)
                ? (parent.width - mochySidePanel.targetPanelWidth - (win.mochyPanelStyle === 1 ? 0 : 16) - 40)
                : (parent.width - 32)
            width: Math.min(implicitWidth, targetMaxAvailableWidth)
            Behavior on width { SpringAnimation { spring: 4; damping: 0.32; epsilon: 0.5 } }
            height: 60
            z: 50
            // Now Playing carries its own transport controls: unrender the bar (and its glass layer) while open
            visible: !win.isNowPlayingOpen && !profileView.storyActive
            backgroundSourceItem: masterAppSurface
            mixing: ytNowPlayingView.autoMixing

            currentTrack: win.currentTrack
            audioSpecs: win.audioSpecs
            resolvedSquareImage: win.currentResolvedCover
            isLiked: win.isCurrentTrackLiked
            isPlaying: win.isPlaying
            isLoadingAudio: win.uiLoadingAudio
            currentTime: win.currentTime
            totalDuration: win.totalDuration
            volume: win.bitPerfectActive ? 100 : win.volume
            volumeLocked: win.bitPerfectActive
            isShuffle: win.isShuffle
            repeatMode: win.repeatMode
            isLyricsActive: win.isMochySidePanelOpen && win.mochyActiveTab === "lyrics"
            isNowPlayingOpen: win.isNowPlayingOpen
            isQueueActive: win.isMochySidePanelOpen && win.mochyActiveTab === "queue"
            isSleepTimerActive: win.isSleepTimerActive
            sleepTimerRemainingSeconds: win.sleepTimerRemainingSeconds
            accentColor: win.accentColor
            listeningAlongFriend: win.listeningAlongFriend
            activeCoListenersDetails: win.activeCoListenersDetails

            property real lastBarClickTime: 0
            onBarClicked: {
                var now = Date.now();
                if (now - lastBarClickTime < 220) return;
                lastBarClickTime = now;
                if (win.isNowPlayingOpen) win.isNowPlayingOpen = false;
                win.isMochySidePanelOpen = !win.isMochySidePanelOpen;
            }
            onToggleLikeClicked: win.toggleLikeCurrentTrack()
            onPlayPauseClicked: win.togglePlay()
            onNextClicked: win.playNext()
            onPrevClicked: win.playPrev()
            onOpenDetailsRequested: {
                win.isMochySidePanelOpen = false;
                win.isNowPlayingOpen = true;
                if (typeof ytNowPlayingView !== "undefined" && ytNowPlayingView) {
                    ytNowPlayingView.activeTab = "artwork";
                }
            }
            onLyricsClicked: win.toggleMochyTab("lyrics")
            onQueueClicked: win.toggleMochyTab("queue")
            onToggleShuffle: {
                win.isShuffle = !win.isShuffle;
                win.saveSettings();
            }
            onToggleRepeat: win.cycleRepeatMode()
            onOpenArtistRequested: (name, chId) => {
                win.loadArtistDetails(chId || name);
            }
            onSeekRequested: sec => win.seekAudio(sec)
            onReqVolumeChange: vol => win.setVolume(vol)
            onCloseClicked: {
                win.isMochySidePanelOpen = false;
                win.isPlaying = false;
                win.currentTrack = null;
                win.currentTime = 0.0;
                win.totalDuration = 0.0;
                win.isNowPlayingOpen = false;
                if (typeof __NutstyBridge !== "undefined" && __NutstyBridge.stopImmediate) {
                    __NutstyBridge.stopImmediate();
                } else {
                    Quickshell.execDetached(["python3", win.appDir + "/backend/player_daemon.py", "stop"]);
                }
            }
            onExitListeningAlongRequested: win.exitListeningAlong()
            peersInNotch: topHeader.facesShown
            onOpenCoListenersRequested: (tx, ty) => coListenersPopover.openAt(win.activeCoListenersDetails, tx, ty)
            onSendChatMessageRequested: text => win.sendChatMessage(text)
        }

        // Google Account / Cloud Settings Modal
        SettingsModal {
            id: settingsModal
            speakerHits: speakerVisible && win.currentBassSlots ? win.currentBassSlots.hit : null
            speakerTime: speakerVisible ? win.currentTime : 0
            speakerStamp: speakerVisible ? win.currentTimeStampMs : 0
            speakerPlaying: win.isPlaying && !win.isLoadingAudio && win.isWindowEffectivelyActive && !win.liteMode && win.volume > 0
            objectName: "settingsModal"
            accountSync: accountSync
            spotifySync: spotifySync
            friendsCount: (win.friendsList || []).length
            backgroundSourceItem: masterBackdropStack
            isLoggedIn: win.isAuthLoggedIn
            accountName: win.authAccountName
            accountThumb: win.currentUserAvatar
            accountEmail: win.authAccountEmail
            syncHistoryToGoogle: win.syncHistoryToGoogle
            desktopLyricsEnabled: win.desktopLyricsEnabled
            taskbarLyricsEnabled: win.taskbarLyricsEnabled
            discordPresenceEnabled: win.discordPresenceEnabled
            discordPresenceStatus: discordPresence.status
            discordSignedIn: discordPresence.signedIn
            discordAccountName: discordPresence.accountName
            discordAccountAvatar: discordPresence.accountAvatar
            discordSigningIn: discordPresence.signingIn
            discordLoginError: discordPresence.loginError
            taskbarLyricsPlacement: win.taskbarLyricsPlacement
            taskbarLyricsAlign: win.taskbarLyricsAlign
            lyricsRomanizationEnabled: win.lyricsRomanizationEnabled
            notchLyricsEnabled: win.notchLyricsEnabled
            notchFriendPeeksEnabled: win.notchFriendPeeksEnabled
            notchBassEnabled: win.notchBassEnabled
            notchMixtapePeekEnabled: win.notchMixtapePeekEnabled
            gachaMode: win.gachaMode
            kineticOptions: win.kineticOptions
            animatedCoverEnabled: win.animatedCoverEnabled
            canvasPreference: win.canvasPreference
            crossfadeEnabled: win.crossfadeEnabled
            crossfadeSeconds: win.crossfadeSeconds
            scrollEdgeFadeEnabled: Theme.scrollEdgeFadeEnabled
            upNextTilt: win.upNextTilt
            sidebarStyle: win.sidebarStyle
            liteMode: win.liteModePreference
            liteModeAutoActive: win.softwareRendering
            closeBehavior: win.closeBehavior
            fontHistoryUrl: win.localApiUrl + "/api/listening/profile"
            onImportFontRequested: (role, url) => {
                if (Qt.platform.os === "windows") {
                    AppFonts.importFile(role, win.desktopBridge ? win.desktopBridge.storeFont(url) : "");
                } else {
                    fontCopy.result = "";
                    fontCopy.roleKey = role;
                    fontCopy.command = ["python3", win.appDir + "/backend/font_store.py", url];
                    fontCopy.running = true;
                }
            }
            appIconChoice: win.appIconChoice
            appIconCustomSource: win.appIconCustomSource
            appIconBusy: appIconProcess.running
            appIconFailed: win.appIconFailed
            onAppIconRequested: choice => win.selectAppIcon(choice)
            autoMixEnabled: win.autoMixEnabled
            bassPulseEnabled: win.bassPulseEnabled
            cacheLimitMb: win.cacheLimitMb
            cacheUsage: win.cacheUsage
            cacheBusy: win.cacheBusy
            lyricsPreset: win.desktopLyricsPreset
            customX: win.desktopLyricsCustomX
            customY: win.desktopLyricsCustomY
            currentLanguage: win.currentLanguage
            streamingQuality: win.streamingQuality
            downloadQuality: win.downloadQuality
            spotifySpdc: win.spotifySpdc
            lyricsSource: win.lyricsSource
            previewLyrics: win.activeLyrics
            previewTime: win.currentTime
            previewIsPlaying: win.isPlaying
            previewTrack: win.currentTrack
            previewWallpaper: win.formatFileUrl(win.currentWallpaperPath)
            lyricsHost: desktopLyrics
            appVersion: win.appVersion
            latestVersion: win.latestVersion
            hasAppUpdate: win.hasAppUpdate
            isCheckingUpdate: win.isCheckingUpdate
            isDownloadingUpdate: win.isDownloadingUpdate
            updateProgress: win.updateDownloadProgress
            updateStatusMessage: win.updateStatusMessage

            onCloseRequested: settingsModal.visible = false
            onOpenWhatsNewRequested: whatsNewModalLoader.ensure().openModal(win.updateReleaseNotes)
            onOpenSupportRequested: { settingsModal.visible = false; supportSheetLoader.ensure().openModal(); }
            onStarOnGithubRequested: win.openExternalUrl("https://github.com/trancongduyhieu/Nutsty")
            onCheckUpdateRequested: win.checkForUpdates(true, true)
            onOpenUpdateUrlRequested: win.openExternalUrl(win.updateUrl)
            onStartDirectUpdateRequested: { settingsModal.visible = false; win.openUpdateModal(); }
            onApplyUpdateRequested: win.applyUpdateAndRestart()
            onSpotifyImportRequested: {
                spotifyImportModal.openModal();
            }
            onSaveSpotifySpdcRequested: spdc => {
                win.spotifySpdc = spdc;
                win.saveSettings();
            }
            onSaveLyricsSourceRequested: src => {
                win.lyricsSource = src;
                win.saveSettings();
            }
            onSaveCanvasPreferenceRequested: pref => {
                win.canvasPreference = pref;
                win.animatedCoverEnabled = (pref !== "off");
                win.saveSettings();
            }
            onSelectLanguageRequested: lang => {
                win.currentLanguage = lang;
                I18n.locale = lang;
                win.saveSettings();
            }
            onSelectStreamingQualityRequested: qual => {
                win.streamingQuality = qual;
                win.saveSettings();
                Quickshell.execDetached(["python3", win.appDir + "/backend/player_daemon.py", "set_streaming_quality", qual]);
            }
            onSelectDownloadQualityRequested: qual => {
                win.downloadQuality = qual;
                win.saveSettings();
            }
            onToggleSyncHistoryRequested: enabled => {
                win.syncHistoryToGoogle = enabled;
                win.saveSettings();
            }
            onToggleCrossfadeRequested: enabled => {
                win.crossfadeEnabled = enabled;
                win.saveSettings();
            }
            onToggleScrollEdgeFadeRequested: enabled => {
                Theme.scrollEdgeFadeEnabled = enabled;
                win.saveSettings();
            }
            onToggleUpNextTiltRequested: enabled => {
                win.upNextTilt = enabled;
                win.saveSettings();
            }
            onSelectLiteModeRequested: mode => {
                win.liteModePreference = mode;
                win.saveSettings();
            }
            onSelectCloseBehaviorRequested: mode => {
                win.closeBehavior = mode;
                win.saveSettings();
            }
            onSelectSidebarStyleRequested: style => {
                win.sidebarStyle = style;
                win.saveSettings();
            }
            onSelectCrossfadeSecondsRequested: secs => {
                win.crossfadeSeconds = secs;
                win.saveSettings();
            }
            onRefreshCacheUsageRequested: win.runCacheCommand(["usage"])
            onSelectCacheLimitRequested: mb => {
                win.cacheLimitMb = mb;
                win.saveSettings();
                win.runCacheCommand(["enforce", String(mb)]);
            }
            onClearCacheRequested: win.runCacheCommand(["clear"])
            playlistBackupBusy: win.playlistBackupBusy
            onExportPlaylistsRequested: fileUrl => win.runPlaylistBackup("export", fileUrl)
            onImportPlaylistsRequested: fileUrl => win.runPlaylistBackup("import", fileUrl)
            autoMixLocked: win.bitPerfectActive
            onToggleAutoMixRequested: enabled => {
                if (win.bitPerfectActive) return;
                win.autoMixEnabled = enabled;
                win.autoMixBeforeLossless = enabled;
                win.autoMixPlan = null;
                win.autoMixRequestedKey = "";
                win.saveSettings();
            }
            onToggleBassPulseRequested: enabled => {
                win.bassPulseEnabled = enabled;
                win.saveSettings();
            }
            onToggleAnimatedCoverRequested: enabled => {
                win.animatedCoverEnabled = enabled;
                win.saveSettings();
            }
            onToggleDesktopLyricsRequested: enabled => {
                win.desktopLyricsEnabled = enabled;
                win.saveSettings();
            }
            onToggleTaskbarLyricsRequested: enabled => {
                win.taskbarLyricsEnabled = enabled;
                win.saveSettings();
            }
            onToggleDiscordPresenceRequested: enabled => {
                win.discordPresenceEnabled = enabled;
                win.saveSettings();
            }
            onDiscordLoginRequested: discordPresence.login()
            onDiscordLoginCancelRequested: discordPresence.cancelLogin()
            onDiscordLogoutRequested: discordPresence.logout()
            onChangeTaskbarLyricsPlacementRequested: placement => {
                win.taskbarLyricsPlacement = placement;
                win.saveSettings();
            }
            onChangeTaskbarLyricsAlignRequested: align => {
                win.taskbarLyricsAlign = align;
                win.saveSettings();
            }
            onToggleLyricsRomanizationRequested: enabled => {
                win.lyricsRomanizationEnabled = enabled;
                win.saveSettings();
            }
            onToggleNotchLyricsRequested: enabled => {
                win.notchLyricsEnabled = enabled;
                win.saveSettings();
            }
            onToggleNotchBassRequested: enabled => {
                win.notchBassEnabled = enabled;
                win.saveSettings();
            }
            onToggleNotchMixtapePeekRequested: enabled => {
                win.notchMixtapePeekEnabled = enabled;
                win.saveSettings();
            }
            onSelectGachaModeRequested: mode => {
                win.gachaMode = mode;
                win.saveSettings();
            }
            onToggleNotchFriendPeeksRequested: enabled => {
                win.notchFriendPeeksEnabled = enabled;
                win.saveSettings();
            }
            onChangeKineticOptionRequested: (key, value) => {
                var o = Object.assign({}, win.kineticOptions);
                o[key] = value;
                win.kineticOptions = o;
                win.saveSettings();
            }
            onSelectLyricsPresetRequested: preset => {
                win.desktopLyricsPreset = preset;
                win.saveSettings();
            }
            onResetLyricsPositionRequested: {
                win.desktopLyricsCustomX = -1;
                win.desktopLyricsCustomY = -1;
                var wpKey = win.getWallpaperKey(win.currentWallpaperPath);
                if (win.desktopLyricsWallpaperPositions && win.desktopLyricsWallpaperPositions[wpKey]) {
                    var updated = Object.assign({}, win.desktopLyricsWallpaperPositions);
                    delete updated[wpKey];
                    win.desktopLyricsWallpaperPositions = updated;
                }
                win.saveSettings();
            }
            onConnectRequested: rawAuth => {
                settingsModal.isProcessing = true;
                settingsModal.statusMessage = I18n.tr("Đang kết nối và kiểm tra thông tin đăng nhập...", "Connecting and validating credentials...");
                saveAuthProc.running = false;
                saveAuthProc.command = ["python3", "-u", win.appDir + "/backend/ytmusic_helper.py", "save_auth", rawAuth];
                saveAuthProc.running = true;
            }
            onLogoutRequested: {
                settingsModal.isProcessing = true;
                settingsModal.statusMessage = I18n.tr("Đang đăng xuất...", "Logging out...");
                logoutProc.running = false;
                logoutProc.command = ["python3", "-u", win.appDir + "/backend/ytmusic_helper.py", "logout"];
                logoutProc.running = true;
            }
            onLaunchBrowserLoginRequested: {
                settingsModal.isProcessing = true;
                settingsModal.statusMessage = I18n.tr("Đang mở trình duyệt đăng nhập... Vui lòng đăng nhập Google.", "Opening browser window... Please sign in with Google.");
                browserLoginProc.running = false;
                browserLoginProc.command = ["python3", "-u", win.appDir + "/backend/browser_login.py"];
                browserLoginProc.running = true;
            }
            onCancelBrowserLoginRequested: {
                browserLoginProc.running = false;
                settingsModal.isProcessing = false;
                settingsModal.statusMessage = I18n.tr("Đã hủy chờ đăng nhập.", "Login cancelled.");
            }
            onLaunchSpotifyBrowserLoginRequested: {
                settingsModal.spotifyAutoSyncing = true;
                settingsModal.spotifyStatusSuccess = true;
                settingsModal.spotifyStatusMessage = I18n.tr("Đang mở trình duyệt để kết nối Spotify...", "Opening browser window to link Spotify...");
                spotifyBrowserLoginProc.running = false;
                spotifyBrowserLoginProc.command = ["python3", "-u", win.appDir + "/backend/browser_login.py", "--service", "spotify"];
                spotifyBrowserLoginProc.running = true;
            }
            onCancelSpotifyBrowserLoginRequested: {
                spotifyBrowserLoginProc.running = false;
                settingsModal.spotifyAutoSyncing = false;
                settingsModal.spotifyStatusMessage = I18n.tr("Đã hủy kết nối Spotify.", "Spotify login cancelled.");
            }
        }

        Connections {
            target: (typeof __NutstyBridge !== "undefined" && __NutstyBridge) ? __NutstyBridge : null
            ignoreUnknownSignals: true
            function onOpenSettingsRequested(tab) {
                console.log("[Nutsty QML] onOpenSettingsRequested triggered! tab=" + tab);
                win.visible = true;
                settingsModal.currentTab = (typeof tab === "number") ? tab : 0;
                settingsModal.visible = true;
                if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && typeof __NutstyBridge.restoreWindow === "function") {
                    __NutstyBridge.restoreWindow(win);
                }
            }
        }


        LosslessExplainModal {
            id: losslessExplainModal
            backgroundSourceItem: masterBackdropStack
            isWindows: win.isWindowsPlatform
            onAccepted: mode => win.enableLossless(mode)
        }

        PostNoteModal {
            id: postNoteModal
            backgroundSourceItem: masterBackdropStack
            currentTrack: win.currentTrack
            resolvedCover: win.currentResolvedCover
            availableTracks: (win.currentTracks && win.currentTracks.length > 0) ? win.currentTracks : (win.browsingTracks && win.browsingTracks.length > 0 ? win.browsingTracks : win.allTracks)
            userAvatar: win.currentUserAvatar
            userName: win.authAccountName
            accentColor: win.accentColor
            isPreviewPlaying: win.isPlaying && win.isSameTrack(postNoteModal.previewingTrack, win.currentTrack)
            onCloseRequested: {
                if (postNoteModal.previewingTrack !== null) {
                    postNoteModal.restoreAudioBeforePreviewRequested();
                }
                postNoteModal.visible = false;
            }
            onNoteSubmitted: (text, trk) => {
                if (postNoteModal.previewingTrack !== null) {
                    win.currentTrack = postNoteModal.previewingTrack;
                    win.trackBeforeNotePreview = null;
                    win.wasPlayingBeforeNotePreview = true;
                    postNoteModal.previewingTrack = null;
                }
                win.postDailyNote(text, trk);
                postNoteModal.visible = false;
            }
            onPreviewTrackRequested: trk => {
                if (win.trackBeforeNotePreview === null) {
                    win.trackBeforeNotePreview = win.currentTrack;
                    win.wasPlayingBeforeNotePreview = win.isPlaying;
                    win.queueBeforeNotePreview = win.currentTracks ? win.currentTracks.slice() : [];
                }
                postNoteModal.previewingTrack = trk;
                win.playOnlineTrack(trk, false);
                win.showAmberolDetails = false;
            }
            onTogglePreviewRequested: {
                win.togglePlay();
            }
            onRestoreAudioBeforePreviewRequested: {
                postNoteModal.previewingTrack = null;
                if (win.trackBeforeNotePreview !== null) {
                    if (win.queueBeforeNotePreview !== null) {
                        win.currentTracks = win.queueBeforeNotePreview;
                        win.queueBeforeNotePreview = null;
                    }
                    if (win.wasPlayingBeforeNotePreview) {
                        win.playOnlineTrack(win.trackBeforeNotePreview, false);
                        win.showAmberolDetails = false;
                    } else {
                        if (win.isPlaying) win.togglePlay();
                        win.currentTrack = win.trackBeforeNotePreview;
                    }
                    win.trackBeforeNotePreview = null;
                    win.wasPlayingBeforeNotePreview = false;
                }
            }
        }

        LazyModalLoader {
            id: userNoteDetailModalLoader
            anchors.fill: parent
            z: 10007
            sourceComponent: UserNoteDetailModal {
                backgroundSourceItem: masterBackdropStack
                userAvatar: win.currentUserAvatar
                userName: win.authAccountName

                accentColor: win.accentColor
                isTrackPlaying: win.isPlaying
                onChangeNoteRequested: {
                    postNoteModal.openModal();
                }
                onDeleteNoteRequested: {
                    win.deleteMyNote();
                }
                onPlayTrackRequested: trk => {
                    win.playOnlineTrack(trk, true);
                }
            }
        }

        SpotifyImportModal {
            id: spotifyImportModal
            backgroundSourceItem: masterBackdropStack
            accentColor: win.accentColor
            spotifySpdc: win.spotifySpdc
            onPlaylistImported: playlistId => {
                win.loadCustomPlaylists();
            }
            onOpenPlaylistRequested: playlistId => {
                win.openCustomPlaylistDetail({ id: playlistId });
            }
            onOpenSettingsRequested: {
                spotifyImportModal.closeModal();
                settingsModal.openModal();
            }
            onLaunchSpotifyBrowserLoginRequested: {
                settingsModal.startSpotifyBrowserLoginFlow();
            }
        }


        TrackContextMenu {
            id: trackContextMenu
            dlMgr: downloadManager
            // masterAppSurface is a sibling of this menu inside masterContainer, so sampling it is not recursive
            backgroundSourceItem: masterAppSurface
            liteMode: win.liteMode
            customPlaylists: win.customPlaylists
            onPlayNextRequested: trk => win.insertTrackPlayNext(trk)
            onAddToQueueRequested: trk => win.appendTrackToQueue(trk)
            onStartRadioRequested: trk => {
                if (trk) win.startRadioFromTrack(trk)
            }
            onOpenFolderRequested: trk => win.openTrackFolder(trk)
            onDownloadTrackRequested: trk => win.downloadTrack(trk)
            onRemoveFromQueueRequested: trk => win.removeTrackFromQueue(trk)
            onRemoveFromPlaylistRequested: (trk, plId) => win.removeTrackFromCustomPlaylist(plId, trk)
            onDeleteTrackRequested: trk => win.deleteLocalTrack(trk)
            onAddToPlaylistRequested: (trk, plId) => win.addTrackToCustomPlaylist(plId, trk)
            onCreatePlaylistWithTrackRequested: trk => createPlaylistModalLoader.ensure().openCreate([trk])
            onPickPlaylistRequested: trk => addToPlaylistModalLoader.ensure().openFor(trk)
            onViewArtistRequested: trk => win.loadArtistDetails(trk.artist || trk.author)
            onToggleFavoriteRequested: trk => {
                if (win.isTrackLiked(trk)) win.removeTrackFromLiked(trk);
                else win.addTrackToLiked(trk);
            }
            onLikeRequested: trk => {
                var vid = trk.videoId || (trk.path && String(trk.path).startsWith("ytdl://") ? String(trk.path).replace("ytdl://", "") : "");
                if (vid) PlaybackEngine.rateSong(win, vid, "LIKE");
                if (!win.isTrackLiked(trk)) win.addTrackToLiked(trk);
            }
            onDislikeRequested: trk => win.handleDislikedTrack(trk)
            onLyricsSourceSelected: src => {
                win.lyricsSource = src;
                win.saveSettings();
                ytNowPlayingView.applyLyricsSource(src);
            }
        }

        LazyModalLoader {
            id: addToPlaylistModalLoader
            anchors.fill: parent
            z: 10009
            sourceComponent: AddToPlaylistModal {
                accentColor: win.accentColor
                // The whole app surface (pages + backdrop), so the glass bends the cards behind it.
                // The modal lives in masterContainer, outside this item, so the capture never contains itself.
                backgroundSourceItem: masterAppSurface
                liteMode: win.liteMode
                playlists: win.customPlaylists
                onAddRequested: (trk, plId) => win.addTrackToCustomPlaylist(plId, trk)
                onCreateRequested: trk => createPlaylistModalLoader.ensure().openCreate([trk])
            }
        }

        LazyModalLoader {
            id: deletePlaylistModalLoader
            anchors.fill: parent
            z: 10010
            sourceComponent: DeletePlaylistModal {
                accentColor: win.accentColor
                backgroundSourceItem: masterAppSurface
                liteMode: win.liteMode
                writeBack: spotifySync.writeBack && spotifySync.enabled
                onConfirmed: pl => {
                    // Unlink first: a sync between the two steps then cannot treat it as a lost file
                    if (pl.spotifyLink && pl.spotifyLink.id) spotifySync.forget(pl.spotifyLink.id);
                    win.deleteCustomPlaylist(pl.id || pl.playlistId);
                }
            }
        }

        DownloadManager {
            id: downloadManager
            onTaskCompleted: (videoId, title, path) => {
                libLoader.reload();
                Qt.callLater(function() {
                    libLoader.reload();
                });
            }
        }

        LazyModalLoader {
            id: downloadPopoverLoader
            anchors.fill: parent
            z: 9999
            sourceComponent: DownloadQueuePopover {
                dlMgr: downloadManager
                accentColor: win.accentColor
                backgroundSourceItem: masterBackdropStack
            }
        }

        Loader {
            id: welcomeOverlayLoader
            anchors.fill: parent
            z: 9999
            active: false
            sourceComponent: WelcomeCardOverlay {
                userName: win.getCurrentUserName()
                userTag: win.currentUserTag
                avatarUrl: win.currentUserAvatar
                suggestedName: win.currentUserName || win.localUserName || win.authAccountName
                googleAvatar: (win.authAccountThumb && !win.authAccountThumb.includes("ui-avatars.com")) ? win.authAccountThumb : ""
                onProfileChosen: (name, avatar) => win.applyOnboardingProfile(name, avatar)
                // the music step signs in through the same flows as Settings
                services: QtObject {
                    readonly property string googleState: settingsModal.isProcessing ? "busy"
                        : (win.isAuthLoggedIn ? "ok" : (settingsModal.statusIsError ? "error" : ""))
                    readonly property string googleName: win.authAccountName
                    readonly property string googleAvatar: (win.authAccountThumb && !win.authAccountThumb.includes("ui-avatars.com")) ? win.authAccountThumb : ""
                    readonly property string spotifyState: settingsModal.spotifyAutoSyncing ? "busy"
                        : (win.spotifySpdc.length > 10 ? "ok"
                           : (settingsModal.spotifyStatusMessage !== "" && !settingsModal.spotifyStatusSuccess ? "error" : ""))
                    readonly property bool tidalLoggedIn: !!(win.tidalStatus && win.tidalStatus.logged_in)
                    readonly property string apiUrl: win.localApiUrl
                    readonly property var sync: spotifySync
                    function connectGoogle() { settingsModal.startBrowserLoginFlow(); }
                    function cancelGoogle() { settingsModal.cancelBrowserLoginRequested(); }
                    function connectSpotify() { settingsModal.startSpotifyBrowserLoginFlow(); }
                    function cancelSpotify() { settingsModal.cancelSpotifyBrowserLoginRequested(); }
                    function openUrl(url) { win.openExternalUrl(url); }
                    function refreshTidal() { win.refreshTidalStatus(); }
                }
                joinedAt: win.listenerCardJoinedAt
                cardNumber: win.listenerCardNumber
                liteMode: win.liteMode
                flyTarget: topHeader.profileButton
                onDeparting: win.homeRevealed = true
                onLanding: topHeader.pulseProfile()
                onFinished: win.finishWelcome()
            }
        }

        LazyModalLoader {
            id: whatsNewModalLoader
            anchors.fill: parent
            z: 9998
            sourceComponent: WhatsNewModal {
                backgroundSourceItem: masterBackdropStack
                accentColor: win.accentColor
                versionString: win.appVersion
            }
        }

        LazyModalLoader {
            id: shortcutsPanelLoader
            anchors.fill: parent
            z: 9998
            sourceComponent: KeyboardShortcutsPanel {
                backgroundSourceItem: masterBackdropStack
                accentColor: win.accentColor
                flowActive: win.isPlaying && win.currentTrack !== null
            }
        }

        LazyModalLoader {
            id: updateModalLoader
            anchors.fill: parent
            z: 9998
            releaseDelay: 120000
            sourceComponent: UpdateModal {
                backgroundSourceItem: masterBackdropStack
                accentColor: win.accentColor
                appVersion: win.appVersion
                latestVersion: win.latestVersion
                hasAppUpdate: win.hasAppUpdate
                isChecking: win.isCheckingUpdate
                releaseNotes: win.updateReleaseNotes
                packageBytes: win.updatePackageBytes
                updateState: win.updateState
                onPlanRequested: win.planUpdate()
                onStartRequested: win.startDirectUpdate()
                onCancelRequested: win.cancelDirectUpdate()
                onApplyRequested: win.applyUpdateAndRestart()
                onCheckRequested: win.checkForUpdates(true, true)
                onReleasePageRequested: win.openExternalUrl("https://github.com/trancongduyhieu/Nutsty/releases")
            }
        }

        LazyModalLoader {
            id: supportSheetLoader
            anchors.fill: parent
            z: 9998
            sourceComponent: SupportSheet {
                backgroundSourceItem: masterBackdropStack
                accentColor: win.accentColor
                onLaterRequested: {
                    // opened from Settings after already giving: closing it must not start asking again
                    if (win.supportState === "done") return;
                    win.supportState = "later";
                    win.supportNextAt = Date.now() + 30 * 24 * 3600 * 1000;
                    win.saveSettings();
                }
                onDonatedRequested: {
                    win.supportState = "done";
                    win.saveSettings();
                }
                onStarRequested: win.openExternalUrl("https://github.com/trancongduyhieu/Nutsty")
            }
        }

        // Counts a minute of listening while music plays; past the threshold it asks once the screen is quiet
        Timer {
            id: supportListenTimer
            interval: 60000
            repeat: true
            running: win.isPlaying && win.supportState !== "done" && win.supportAsks < 2
            onTriggered: {
                win.supportListenSeconds += 60;
                if (win.supportListenSeconds % 600 === 0) win.saveSettings();
                win.maybeAskForSupport();
            }
        }

        LazyModalLoader {
            id: friendStoryModalLoader
            anchors.fill: parent
            z: 9999
            sourceComponent: FriendStoryModal {
                backgroundSourceItem: masterBackdropStack
                friendsNotes: win.mergedFriendsList
                accentColor: win.accentColor
                onListenAlongRequested: friendData => {
                    win.startListeningAlong(friendData);
                }
                canInvite: win.canInviteToListen
                myTrackTitle: win.currentTrack ? (win.currentTrack.title || win.currentTrack.name || "") : ""
                onInviteRequested: friendData => win.sendListenInvite(friendData)
                onGiftMixtapeRequested: friendData => win.openMixtapeForFriend(friendData)
                onPlayTrackRequested: trk => {
                    win.playOnlineTrack(trk, true);
                }
            }
        }

        LazyModalLoader {
            id: mixtapeViewLoader
            anchors.fill: parent
            z: 9980
            sourceComponent: MixtapeView {
                cornerRadius: masterContainer.radius
                accentColor: win.accentColor
                liteMode: win.liteMode
                apiUrl: win.localApiUrl
                userName: win.currentUserName
                userEmail: win.getCurrentUserEmail()
                profileName: (Quickshell.env("NUTSTY_PROFILE") || "").toLowerCase()
                friendsList: win.mergedFriendsList
                localTracks: win.allTracks
                // back from the room: the pack may have just arrived and tapes may have been opened
                onCloseRequested: win.refreshMixtapeInbox()
                onInboxChanged: (newCount, leadCol) => {
                    win.mixtapeNewCount = newCount;
                    if (leadCol) win.mixtapeLeadColor = leadCol;
                }
                onSeekLockChanged: locked => { win.mixtapeSeekLocked = locked; }
            }
        }

        LazyModalLoader {
            id: createPlaylistModalLoader
            anchors.fill: parent
            z: 10010
            sourceComponent: CreatePlaylistModal {
                accentColor: win.accentColor
                backgroundSourceItem: masterAppSurface
                liteMode: win.liteMode
                appDir: win.appDir
                songCover: win.currentTrack ? (win.currentResolvedCover || win.currentTrack.image || win.currentTrack.cover || win.currentTrack.thumbnail || "") : ""
                onPlaylistCreated: (title, desc, cover, tracks) => win.createCustomPlaylist(title, desc, cover, tracks)
                onPlaylistUpdated: (plId, title, desc, cover) => win.updateCustomPlaylist(plId, title, desc, cover)
            }
        }

        PlaylistTrackSearchModal {
            id: playlistTrackSearchModal
            accentColor: win.accentColor
            backgroundSourceItem: masterBackdropStack
            currentTrack: win.currentTrack
            isPlaying: win.isPlaying
            availableTracks: (win.currentTracks && win.currentTracks.length > 0) ? win.currentTracks : win.browsingTracks
            onTrackAddRequested: trk => {
                if (win.selectedCustomPlaylist) {
                    var plId = win.selectedCustomPlaylist.id || win.selectedCustomPlaylist.playlistId;
                    win.addTrackToCustomPlaylist(plId, trk);
                }
            }
            onPreviewTrackRequested: trk => win.togglePreviewTrack(trk)
        }
        // The search modal follows the open playlist instead of holding its own copy
        Binding {
            target: playlistTrackSearchModal
            property: "playlist"
            value: win.selectedCustomPlaylist
            when: playlistTrackSearchModal.visible && win.selectedCustomPlaylist !== null
        }

        CoListenersPopover {
            id: coListenersPopover
            accentColor: win.accentColor
            backgroundSourceItem: masterBackdropStack
            allowControl: win.allowCoListenerControl
            onStopAllRequested: win.stopAllCoListening()
            onKickRequested: (kEmail, kName) => win.kickCoListener(kEmail, kName)
            onToggleAllowControlRequested: allowed => win.setAllowCoListenerControl(allowed)
            friends: win.mergedFriendsList
            canInvite: win.canInviteToListen
            onInviteRequested: friend => win.sendListenInvite(friend)
        }

        NotificationCenter {
            id: notificationCenter
            store: win.notificationStore
            accentColor: win.accentColor
            friendRequestCount: win.unreadFriendRequestsCount
            hasUpdate: win.hasAppUpdate
            latestVersion: win.latestVersion
            onFriendRequestsRequested: (xPos, yPos) => friendRequestsPopover.toggleAt(win.pendingFriendRequests, xPos, yPos)
            onUpdateRequested: win.openUpdateModal()
        }

        FriendRequestsPopover {
            id: friendRequestsPopover
            accentColor: win.accentColor
            backgroundSourceItem: masterBackdropStack
            onAcceptRequested: (reqId, fromEmail, fromName) => {
                win.respondFriendRequest(reqId, fromEmail, "accept");
            }
            onRejectRequested: (reqId, fromEmail) => {
                win.respondFriendRequest(reqId, fromEmail, "reject");
            }
        }

        LazyModalLoader {
            id: manageFriendsModalLoader
            anchors.fill: parent
            z: 9999
            sourceComponent: ManageFriendsModal {
                accentColor: win.accentColor
                backgroundSourceItem: masterBackdropStack
                currentUserEmail: win.getCurrentUserEmail()
                currentUserName: win.getCurrentUserName()
                currentUserAvatar: win.getCurrentUserAvatar()
                currentUserPin: win.currentUserPin
                currentUserTag: win.currentUserTag
                    ? win.currentUserTag
                    : (win.getCurrentUserName() + (win.currentUserPin ? ("#" + win.currentUserPin) : ""))
                friends: win.friendsDetails
                onSendFriendRequestRequested: targetEmail => {
                    win.sendFriendRequest(targetEmail);
                }
                onUnfriendRequested: targetEmail => {
                    win.unfriendUser(targetEmail);
                }
                onRefreshFriendsRequested: {
                    win.fetchFriendsDataFast();
                    win.fetchFriendsNotesFast();
                    win.fetchCurrentUserProfile();
                }
                onRegeneratePinRequested: {
                    win.regenerateUserPin();
                }
            }
        }

        SuggestTrackToast {
            id: suggestTrackToast
            notchHost: topHeader
            anchors.top: parent.top
            anchors.topMargin: 20
            anchors.horizontalCenter: parent.horizontalCenter
            accentColor: win.accentColor
            onPlayNowRequested: trk => {
                if ((trk.path && trk.path.startsWith("ytdl://")) || trk.videoId) {
                    win.playOnlineTrack(trk, false);
                } else {
                    win.playTrack(trk);
                }
            }
            onPlayNextRequested: trk => {
                win.insertTrackPlayNext(trk);
                win.showToast(I18n.tr("Sẽ phát kế tiếp: " + (trk.title || trk.name || I18n.tr("Bài hát", "Track")), "Will play next: " + (trk.title || trk.name || "Track")));
            }
            onEnqueueRequested: trk => {
                win.appendTrackToQueue(trk);
                win.showToast(I18n.tr("Đã thêm vào hàng đợi", "Added to queue"), "success");
            }
        }

        ListenInviteToast {
            id: listenInviteToast
            notchHost: topHeader
            anchors.top: parent.top
            anchors.topMargin: suggestTrackToast.isShown && !suggestTrackToast.inNotch ? 140 : 20
            anchors.horizontalCenter: parent.horizontalCenter
            accentColor: win.accentColor
            onAcceptRequested: inv => win.acceptListenInvite(inv)
        }

        ResumeListeningToast {
            id: resumeListeningToast
            notchHost: topHeader
            anchors.top: parent.top
            anchors.topMargin: (suggestTrackToast.isShown && !suggestTrackToast.inNotch ? 140 : 20) + (listenInviteToast.isShown && !listenInviteToast.inNotch ? 130 : 0)
            anchors.horizontalCenter: parent.horizontalCenter
            accentColor: win.accentColor
            onContinueRequested: p => win.resumeFromOtherDevice(p)
            onDismissed: p => accountSync.dismissResume(p)
        }

        FloatingChatBubble {
            id: floatingChatContainer
            accentColor: win.accentColor
        }

        AppToast {
            id: toastNotification
            z: 10000
            anchors.horizontalCenter: parent.horizontalCenter
            message: win.toastMessage
            kind: win.toastKind
            shown: win.toastVisible
            accentColor: win.accentColor
            onHoldChanged: hold => hold ? toastTimer.stop() : toastTimer.restart()
            onDismissed: win.toastVisible = false
        }

        // the card lifted toward the notch (#13)
        NotchDragGhost {
            z: 9999
            liteMode: win.liteMode
        }

        // first-run notch tour, started by finishWelcome()
        NotchCoachMarks {
            id: notchCoach
            z: 9998
            liteMode: win.liteMode
            header: topHeader
            playing: !!win.currentTrack
            onFinished: completed => {
                if (completed) win.showToast(I18n.tr("Xong rồi, tai thỏ giờ là của bạn.", "All set. The notch is yours."), "success");
            }
        }
    }

    Timer {
        id: delayedSettingsRead
        interval: 100
        running: false
        repeat: false
        onTriggered: {
            win.loadSettings();
        }
    }

    FileView {
        id: versionFile
        path: win.appDir + "/VERSION"
        blockLoading: true
    }

    FileView {
        id: settingsFileView
        path: Quickshell.env("HOME") + "/.config/noctalia/nutsty_settings" + (Quickshell.env("NUTSTY_PROFILE") ? ("_" + Quickshell.env("NUTSTY_PROFILE").toLowerCase()) : "") + ".json"
        watchChanges: true
        onFileChanged: {
            reload();
            delayedSettingsRead.restart();
        }
        onLoadedChanged: {
            if (loaded) win.loadSettings();
        }
        onLoadFailed: { win.settingsMissing = true; win.settingsSettled(); }
        Component.onCompleted: {
            if (loaded) win.loadSettings();
        }
    }

    FileView {
        id: legacySettingsFileView
        path: Quickshell.env("HOME") + "/.config/noctalia/frostify_settings.json"
        onLoadedChanged: {
            if (loaded && (!settingsFileView.loaded || !settingsFileView.text() || settingsFileView.text().trim() === "")) {
                win.loadSettings();
            }
        }
        onLoadFailed: { win.legacySettingsMissing = true; win.settingsSettled(); }
    }

    FileView {
        id: userCacheFileView
        path: Quickshell.env("HOME") + "/.config/noctalia/nutsty_user_cache" + (Quickshell.env("NUTSTY_PROFILE") ? ("_" + Quickshell.env("NUTSTY_PROFILE").toLowerCase()) : "") + ".json"
        watchChanges: true
        onFileChanged: {
            reload();
            win.loadUserCache();
        }
        onLoadedChanged: {
            if (loaded) win.loadUserCache();
        }
        Component.onCompleted: {
            if (loaded) win.loadUserCache();
        }
    }

    function loadUserCache() {
        if (!userCacheFileView.loaded) return;
        var raw = userCacheFileView.text();
        if (!raw || raw.trim() === "") return;
        try {
            var c = JSON.parse(raw);
            if (c.name) win.authAccountName = c.name;
            if (c.avatar && !c.avatar.includes("ui-avatars.com")) win.authAccountThumb = c.avatar;
            if (c.email) win.authAccountEmail = c.email;
        } catch(e) {}
    }

    FileView {
        id: assetsPaletteFileView
        path: win.appDir + "/assets/nutsty_palette.json"
        watchChanges: false
        onLoadedChanged: {
            if (loaded && (!paletteFileView.text() || paletteFileView.text().trim() === "")) {
                paletteFileView.parsePalette();
            }
        }
        Component.onCompleted: {
            if (loaded && (!paletteFileView.text() || paletteFileView.text().trim() === "")) {
                paletteFileView.parsePalette();
            }
        }
    }

    FileView {
        id: paletteFileView

        path: Quickshell.env("HOME") + "/.config/noctalia/nutsty_palette.json"
        watchChanges: true
        onFileChanged: {
            reload();
            delayedPaletteTimer.restart();
        }
        onLoadedChanged: {
            if (loaded) parsePalette();
        }
        Component.onCompleted: {
            if (loaded) parsePalette();
        }

        function parsePalette() {
            var raw = text();
            if (!raw || raw.trim() === "") {
                raw = assetsPaletteFileView.text();
            }
            if (!raw || raw.trim() === "") return;
            try {
                var p = JSON.parse(raw);
                if (p.wallpaper) {
                    var wp = p.wallpaper.replace(/\\/g, "/");
                    win.currentWallpaperPath = wp;
                    win.syncLyricsPositionForWallpaper(wp);
                }
                var col = p.highlightColor || p.accentColor || "#deb06c";
                win.wallpaperAccentColor = col;
            } catch(e) {}
        }
    }

    Timer {
        id: delayedPaletteTimer
        interval: 100
        repeat: false
        onTriggered: paletteFileView.parsePalette()
    }

    function loadSettings() {
        var raw = settingsFileView.text();
        if (!raw || raw.trim() === "") {
            raw = legacySettingsFileView.text();
        }
        if (!raw || raw.trim() === "") {
            // the compat FileView (Windows) reads synchronously and reports a missing file as empty
            if (settingsFileView.loaded) { win.settingsMissing = true; win.settingsSettled(); }
            return;
        }
        try {
            var obj = JSON.parse(raw);
            win.settingsEverParsed = true;
            Qt.callLater(win.decideWelcome);
            if (obj.listenerCardStampedAt !== undefined) win.listenerCardStampedAt = Number(obj.listenerCardStampedAt) || 0;
            // max(): a read-back of an older file must never drop minutes counted since
            if (obj.supportListenSeconds !== undefined) win.supportListenSeconds = Math.max(win.supportListenSeconds, Number(obj.supportListenSeconds) || 0);
            if (typeof obj.supportState === "string") win.supportState = obj.supportState;
            if (obj.supportNextAt !== undefined) win.supportNextAt = Number(obj.supportNextAt) || 0;
            if (obj.supportAsks !== undefined) win.supportAsks = Math.max(win.supportAsks, Number(obj.supportAsks) || 0);
            if (typeof obj.localUserName === "string") win.localUserName = obj.localUserName;
            if (typeof obj.localUserAvatar === "string") win.localUserAvatar = obj.localUserAvatar;
            if (obj.isShuffle !== undefined) win.isShuffle = !!obj.isShuffle;
            if (obj.repeatMode === "off" || obj.repeatMode === "all" || obj.repeatMode === "one") win.repeatMode = obj.repeatMode;
            else if (obj.isRepeat !== undefined) win.repeatMode = obj.isRepeat ? "one" : "off";
            if (obj.syncHistoryToGoogle !== undefined) win.syncHistoryToGoogle = !!obj.syncHistoryToGoogle;
            if (obj.followedArtists !== undefined && Array.isArray(obj.followedArtists)) {
                win.followedArtists = obj.followedArtists;
            }
            if (obj.widgetX !== undefined) win.widgetX = Number(obj.widgetX);
            if (obj.widgetY !== undefined) win.widgetY = Number(obj.widgetY);
            if (obj.desktopLyricsEnabled !== undefined) win.desktopLyricsEnabled = !!obj.desktopLyricsEnabled;
            if (obj.taskbarLyricsEnabled !== undefined) win.taskbarLyricsEnabled = !!obj.taskbarLyricsEnabled;
            if (obj.discordPresenceEnabled !== undefined) win.discordPresenceEnabled = !!obj.discordPresenceEnabled;
            if (obj.taskbarLyricsPlacement !== undefined && typeof obj.taskbarLyricsPlacement === "string") win.taskbarLyricsPlacement = obj.taskbarLyricsPlacement;
            if (obj.taskbarLyricsAlign !== undefined && typeof obj.taskbarLyricsAlign === "string") win.taskbarLyricsAlign = obj.taskbarLyricsAlign;
            if (obj.lyricsRomanizationEnabled !== undefined) win.lyricsRomanizationEnabled = !!obj.lyricsRomanizationEnabled;
            if (obj.notchLyricsEnabled !== undefined) win.notchLyricsEnabled = !!obj.notchLyricsEnabled;
            if (obj.notchBassEnabled !== undefined) win.notchBassEnabled = !!obj.notchBassEnabled;
            if (obj.notchMixtapePeekEnabled !== undefined) win.notchMixtapePeekEnabled = !!obj.notchMixtapePeekEnabled;
            if (["off", "sometimes", "always"].indexOf(obj.gachaMode) >= 0) win.gachaMode = obj.gachaMode;
            if (obj.notchFriendPeeksEnabled !== undefined) win.notchFriendPeeksEnabled = !!obj.notchFriendPeeksEnabled;
            if (obj.kineticOptions && typeof obj.kineticOptions === "object")
                win.kineticOptions = Object.assign({}, win.kineticOptions, obj.kineticOptions);
            else if (obj.kineticAlwaysPeak === true)
                win.kineticOptions = Object.assign({}, win.kineticOptions, { peaks: "every" });
            if (obj.canvasPreference !== undefined && typeof obj.canvasPreference === "string") {
                win.canvasPreference = obj.canvasPreference;
                win.animatedCoverEnabled = (win.canvasPreference !== "off");
            } else if (obj.animatedCoverEnabled !== undefined) {
                win.animatedCoverEnabled = !!obj.animatedCoverEnabled;
                win.canvasPreference = win.animatedCoverEnabled ? "apple_first" : "off";
            }
            if (obj.desktopLyricsPreset !== undefined) win.desktopLyricsPreset = Number(obj.desktopLyricsPreset);
            if (obj.desktopLyricsCustomX !== undefined) win.desktopLyricsCustomX = Number(obj.desktopLyricsCustomX);
            if (obj.desktopLyricsCustomY !== undefined) win.desktopLyricsCustomY = Number(obj.desktopLyricsCustomY);
            if (obj.desktopLyricsWallpaperPositions !== undefined && typeof obj.desktopLyricsWallpaperPositions === "object") {
                win.desktopLyricsWallpaperPositions = obj.desktopLyricsWallpaperPositions;
            }
            if (win.currentWallpaperPath) {
                var curWpKey = win.getWallpaperKey(win.currentWallpaperPath);
                if (win.desktopLyricsWallpaperPositions && win.desktopLyricsWallpaperPositions[curWpKey]) {
                    win.syncLyricsPositionForWallpaper(win.currentWallpaperPath);
                } else if (win.desktopLyricsCustomX >= 0 && win.desktopLyricsCustomY >= 0) {
                    var initWpPos = Object.assign({}, win.desktopLyricsWallpaperPositions || {});
                    initWpPos[curWpKey] = { x: win.desktopLyricsCustomX, y: win.desktopLyricsCustomY };
                    win.desktopLyricsWallpaperPositions = initWpPos;
                }
            }
            if (obj.language !== undefined && (obj.language === "vi" || obj.language === "en")) {
                win.currentLanguage = obj.language;
                I18n.locale = win.currentLanguage;
            } else {
                win.currentLanguage = I18n.locale;
            }
            if (obj.streamingQuality !== undefined && (obj.streamingQuality === "high_opus" || obj.streamingQuality === "high_aac" || obj.streamingQuality === "medium" || obj.streamingQuality === "low")) {
                win.streamingQuality = obj.streamingQuality;
            }
            if (obj.downloadQuality !== undefined && (obj.downloadQuality === "high_opus" || obj.downloadQuality === "high_aac" || obj.downloadQuality === "medium" || obj.downloadQuality === "low")) {
                win.downloadQuality = obj.downloadQuality;
            }
            if (obj.spotifySpdc !== undefined) {
                win.spotifySpdc = obj.spotifySpdc.toString();
            }
            if (obj.lyricsOffsets && typeof obj.lyricsOffsets === "object") {
                win.lyricsOffsets = obj.lyricsOffsets;
            }
            if (obj.lyricsSource !== undefined && typeof obj.lyricsSource === "string") {
                win.lyricsSource = obj.lyricsSource;
            }
            if (obj.crossfadeEnabled !== undefined) win.crossfadeEnabled = !!obj.crossfadeEnabled;
            if (!fontSave.running && obj.typography) AppFonts.restore(obj.typography);
            if (obj.scrollEdgeFadeEnabled !== undefined) Theme.scrollEdgeFadeEnabled = !!obj.scrollEdgeFadeEnabled;
            if (["auto", "on", "off"].indexOf(obj.liteMode) >= 0) win.liteModePreference = obj.liteMode;
            if (typeof obj.upNextTilt === "boolean") win.upNextTilt = obj.upNextTilt;
            if (obj.sidebarStyle === 1 || obj.sidebarStyle === 2) win.sidebarStyle = obj.sidebarStyle;
            if (["widget", "background"].indexOf(obj.closeBehavior) >= 0) win.closeBehavior = obj.closeBehavior;
            if (obj.cacheLimitMb !== undefined) win.cacheLimitMb = [1024, 1536, 2048].indexOf(parseInt(obj.cacheLimitMb)) >= 0 ? parseInt(obj.cacheLimitMb) : 1536;
            if (obj.crossfadeSeconds !== undefined) win.crossfadeSeconds = Math.max(2, Math.min(12, parseInt(obj.crossfadeSeconds) || 6));
            if (obj.autoMixEnabled !== undefined) win.autoMixEnabled = !!obj.autoMixEnabled;
            if (obj.bassPulseEnabled !== undefined) win.bassPulseEnabled = !!obj.bassPulseEnabled;
            if (!eqSaveTimer.running) {
                if (obj.isEqEnabled !== undefined) win.isEqEnabled = !!obj.isEqEnabled;
                if (obj.eqGains !== undefined) win.eqGains = EqEngine.normalizeEqGains(obj.eqGains);
            }
            if (obj.eqCustomPresets !== undefined) win.eqCustomPresets = EqEngine.normalizeEqCustomPresets(obj.eqCustomPresets);
            if (!fxSaveTimer.running) {
                win.fxState = SpeedPitch.normalize(obj);
                // mpv can outlive the QML instance. Restore the saved rate once,
                // including when updating from the old Listen Along correction.
                if (!win.fxRestoredFromSettings) {
                    win.fxRestoredFromSettings = true;
                    fxApplyTimer.restart();
                }
            }
            var ll = LosslessLogic.normalizeLosslessSettings(obj, win.isWindowsPlatform);
            win.losslessEnabled = ll.losslessEnabled;
            win.losslessQuality = ll.losslessQuality;
            win.losslessQualityChosen = ll.losslessQualityChosen;
            win.dacOutputMode = ll.dacOutputMode;
            if (typeof obj.autoMixBeforeLossless === "boolean") win.autoMixBeforeLossless = obj.autoMixBeforeLossless;
            if (win.bitPerfectActive) win.autoMixEnabled = false;
            if (!win.dacStartupChecked) {
                win.dacStartupChecked = true;
                // mpv may still run with the flags of the last session; no-op when they already match
                if (win.bitPerfectActive) Qt.callLater(win.restartMpvForDac);
            }
            if (obj.liquidGlassPreset !== undefined) win.liquidGlassPreset = obj.liquidGlassPreset;
            if (obj.liquidGlassBlur !== undefined) win.liquidGlassBlur = obj.liquidGlassBlur;
            if (obj.liquidGlassDisplacement !== undefined) win.liquidGlassDisplacement = obj.liquidGlassDisplacement;
            if (obj.liquidGlassBevelWidth !== undefined) win.liquidGlassBevelWidth = obj.liquidGlassBevelWidth;
            if (obj.liquidGlassAberration !== undefined) win.liquidGlassAberration = obj.liquidGlassAberration;
            if (obj.liquidGlassColorBleed !== undefined) win.liquidGlassColorBleed = obj.liquidGlassColorBleed;
            if (obj.lastSeenVersion !== undefined) {
                win.lastSeenVersion = obj.lastSeenVersion.toString();
            } else {
                win.lastSeenVersion = "";
            }
            if (win.lastSeenVersion !== win.appVersion) {
                Qt.callLater(win.requestWhatsNew);
            }
            console.log("DEBUG Nutsty settings loaded: isShuffle=" + win.isShuffle + ", repeatMode=" + win.repeatMode + ", lyricsPreset=" + win.desktopLyricsPreset + ", language=" + win.currentLanguage + ", streamingQuality=" + win.streamingQuality + ", downloadQuality=" + win.downloadQuality + ", lyricsSource=" + win.lyricsSource + ", canvasPreference=" + win.canvasPreference);
        } catch(e) {}
    }

    function triggerBackdropUpdate(ms) {
        if (typeof bottomPlayer !== "undefined" && bottomPlayer && typeof bottomPlayer.triggerBackdropUpdate === "function") {
            bottomPlayer.triggerBackdropUpdate(ms);
        }
    }

    function saveSettings() {
        var data = JSON.stringify({
            isShuffle: win.isShuffle,
            repeatMode: win.repeatMode,
            lastSeenVersion: win.lastSeenVersion,
            listenerCardStampedAt: win.listenerCardStampedAt,
            supportListenSeconds: win.supportListenSeconds,
            supportState: win.supportState,
            supportNextAt: win.supportNextAt,
            supportAsks: win.supportAsks,
            localUserName: win.localUserName,
            localUserAvatar: win.localUserAvatar,
            syncHistoryToGoogle: win.syncHistoryToGoogle,
            followedArtists: win.followedArtists,
            widgetX: win.widgetX,
            widgetY: win.widgetY,
            desktopLyricsEnabled: win.desktopLyricsEnabled,
            taskbarLyricsEnabled: win.taskbarLyricsEnabled,
            discordPresenceEnabled: win.discordPresenceEnabled,
            taskbarLyricsPlacement: win.taskbarLyricsPlacement,
            taskbarLyricsAlign: win.taskbarLyricsAlign,
            lyricsRomanizationEnabled: win.lyricsRomanizationEnabled,
            notchLyricsEnabled: win.notchLyricsEnabled,
            notchFriendPeeksEnabled: win.notchFriendPeeksEnabled,
            notchBassEnabled: win.notchBassEnabled,
            notchMixtapePeekEnabled: win.notchMixtapePeekEnabled,
            gachaMode: win.gachaMode,
            kineticOptions: win.kineticOptions,
            animatedCoverEnabled: win.animatedCoverEnabled,
            canvasPreference: win.canvasPreference,
            desktopLyricsPreset: win.desktopLyricsPreset,
            desktopLyricsCustomX: win.desktopLyricsCustomX,
            desktopLyricsCustomY: win.desktopLyricsCustomY,
            desktopLyricsWallpaperPositions: win.desktopLyricsWallpaperPositions,
            language: win.currentLanguage,
            streamingQuality: win.streamingQuality,
            downloadQuality: win.downloadQuality,
            spotifySpdc: win.spotifySpdc,
            lyricsSource: win.lyricsSource,
            lyricsOffsets: win.lyricsOffsets,
            crossfadeEnabled: win.crossfadeEnabled,
            crossfadeSeconds: win.crossfadeSeconds,
            typography: AppFonts.settings,
            scrollEdgeFadeEnabled: Theme.scrollEdgeFadeEnabled,
            liteMode: win.liteModePreference,
            upNextTilt: win.upNextTilt,
            sidebarStyle: win.sidebarStyle,
            closeBehavior: win.closeBehavior,
            cacheLimitMb: win.cacheLimitMb,
            autoMixEnabled: win.autoMixEnabled,
            bassPulseEnabled: win.bassPulseEnabled,
            isEqEnabled: win.isEqEnabled,
            eqGains: EqEngine.normalizeEqGains(win.eqGains),
            eqCustomPresets: EqEngine.normalizeEqCustomPresets(win.eqCustomPresets),
            playbackRate: win.fxState.playbackRate,
            pitchSemitones: win.fxState.pitchSemitones,
            isPitchLinked: win.fxState.isPitchLinked,
            keepSpeedAcrossTracks: win.fxState.keepSpeedAcrossTracks,
            isReverbEnabled: win.fxState.isReverbEnabled,
            reverbLevel: win.fxState.reverbLevel,
            losslessEnabled: win.losslessEnabled,
            losslessQuality: win.losslessQuality,
            losslessQualityChosen: win.losslessQualityChosen,
            dacOutputMode: win.dacOutputMode,
            dacModeStandalone: true,
            autoMixBeforeLossless: win.autoMixBeforeLossless,
            liquidGlassPreset: win.liquidGlassPreset,
            liquidGlassBlur: win.liquidGlassBlur,
            liquidGlassDisplacement: win.liquidGlassDisplacement,
            liquidGlassBevelWidth: win.liquidGlassBevelWidth,
            liquidGlassAberration: win.liquidGlassAberration,
            liquidGlassColorBleed: win.liquidGlassColorBleed
        });
        var profSuffix = Quickshell.env("NUTSTY_PROFILE") ? ("_" + Quickshell.env("NUTSTY_PROFILE").toLowerCase()) : "";
        var settingsFileName = "nutsty_settings" + profSuffix + ".json";
        if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && typeof __NutstyBridge.writeConfigFile === "function") {
            __NutstyBridge.writeConfigFile(settingsFileName, data);
        } else {
            Quickshell.execDetached(["python3", "-c",
                "import sys, os\np = os.path.expanduser('~/.config/noctalia/" + settingsFileName + "')\nos.makedirs(os.path.dirname(p), exist_ok=True)\nwith open(p, 'w', encoding='utf-8') as f: f.write(sys.argv[1])",
                data
            ]);
        }
    }

    function toggleFollowArtist(channelId, artistName, isCurrentlyFollowed) {
        var chId = channelId || "";
        var aName = artistName || "";
        if (!chId && !aName) return;

        var nextState = !isCurrentlyFollowed;
        var list = win.followedArtists ? win.followedArtists.slice(0) : [];
        if (nextState) {
            var exists = false;
            for (var i = 0; i < list.length; i++) {
                if ((chId && list[i].channelId === chId) || (aName && (list[i].name || "").toLowerCase() === aName.toLowerCase())) {
                    exists = true;
                    break;
                }
            }
            if (!exists) {
                list.push({ channelId: chId, name: aName, timestamp: Date.now() });
            }
        } else {
            var filtered = [];
            for (var j = 0; j < list.length; j++) {
                if ((chId && list[j].channelId === chId) || (aName && (list[j].name || "").toLowerCase() === aName.toLowerCase())) {
                    continue;
                }
                filtered.push(list[j]);
            }
            list = filtered;
        }
        win.followedArtists = list;
        win.saveSettings();

        // Sync subscription to cloud account if logged in and channelId is available
        if (win.isAuthLoggedIn && chId) {
            Quickshell.execDetached([
                "python3", win.appDir + "/backend/ytmusic_helper.py",
                "subscribe", chId, nextState ? "true" : "false"
            ]);
        }
    }

    FileView {
        id: authChangeFileView
        path: "/tmp/nutsty_auth_changed" + (Quickshell.env("NUTSTY_PROFILE") ? ("_" + Quickshell.env("NUTSTY_PROFILE").toLowerCase()) : "")
        watchChanges: true
        onFileChanged: {
            reload();
            win.checkAuthStatus();
            win.loadHomeFeed();
        }
    }

    FileView {
        id: sessionFileView
        path: "/tmp/nutsty_current_track" + (Quickshell.env("NUTSTY_PROFILE") ? ("_" + Quickshell.env("NUTSTY_PROFILE").toLowerCase()) : "") + ".json"
        watchChanges: false
    }

    property var likedSongsMap: ({})
    property int likedSongsRevision: 0

    // Liked songs saved with no length ("0", "--:--") borrow it from the downloaded copy when there is one
    readonly property var downloadedDurationByVid: {
        var m = ({});
        var all = win.allTracks || [];
        for (var i = 0; i < all.length; i++) {
            var t = all[i];
            if (t && t.videoId && t.duration && t.duration !== "0" && t.duration !== "--:--") m[t.videoId] = t.duration;
        }
        return m;
    }
    function likedDurationMissing(d) {
        var s = String(d === undefined || d === null ? "" : d).trim();
        return s === "" || s === "0" || s === "--:--" || s === "0:00";
    }
    // Once the player knows the length of a liked song that was saved without one, keep it
    onTotalDurationChanged: {
        if (!(win.totalDuration > 0) || !win.currentTrack) return;
        var vid = String(win.currentTrack.videoId || "").replace("ytdl://", "").replace("yt_", "").trim();
        if (!vid && win.currentTrack.path && String(win.currentTrack.path).startsWith("ytdl://")) vid = String(win.currentTrack.path).replace("ytdl://", "");
        var item = vid && win.likedSongsMap ? win.likedSongsMap[vid] : null;
        if (!item || !win.likedDurationMissing(item.duration)) return;
        var secs = Math.round(win.totalDuration);
        var updated = Object.assign({}, win.likedSongsMap);
        updated[vid] = Object.assign({}, item, { duration: Math.floor(secs / 60) + ":" + (secs % 60 < 10 ? "0" : "") + (secs % 60) });
        win.likedSongsMap = updated;
        win.likedSongsRevision++;
        Quickshell.execDetached(["python3", win.appDir + "/backend/ytmusic_helper.py", "liked_duration", vid, String(secs)]);
    }

    readonly property var likedTracksList: {
        var dummy = win.likedSongsRevision;
        var durByVid = win.downloadedDurationByVid;
        var list = [];
        if (win.likedSongsMap) {
            var keys = Object.keys(win.likedSongsMap);
            for (var i = 0; i < keys.length; i++) {
                var item = win.likedSongsMap[keys[i]];
                if (item) {
                    var obj = Object.assign({}, item);
                    if (!obj.image && obj.videoId) {
                        obj.image = "https://i.ytimg.com/vi/" + obj.videoId + "/hqdefault.jpg";
                    }
                    if (!obj.cover) obj.cover = obj.image || "";
                    if (!obj.artUrl) obj.artUrl = obj.image || "";
                    if (!obj.path && obj.videoId) {
                        obj.path = "ytdl://" + obj.videoId;
                    }
                    if (!obj.name && obj.title) {
                        obj.name = obj.title;
                    }
                    if (win.likedDurationMissing(obj.duration) && obj.videoId && durByVid[obj.videoId]) {
                        obj.duration = durByVid[obj.videoId];
                    }
                    list.push(obj);
                }
            }
        }
        return list;
    }
    FileView {
        id: likedSongsFileView
        path: Quickshell.env("HOME") + "/.config/noctalia/nutsty_liked_songs" + (Quickshell.env("NUTSTY_PROFILE") ? ("_" + Quickshell.env("NUTSTY_PROFILE").toLowerCase()) : "") + ".json"
        watchChanges: false
        onLoadedChanged: {
            if (loaded) parseLikedSongs();
        }
        Component.onCompleted: {
            if (loaded) parseLikedSongs();
        }
        // Re-read after a backup import merged songs into the file
        onTextChanged: parseLikedSongs()

        function parseLikedSongs() {
            var raw = text();
            if (!raw || raw.trim() === "") return;
            try {
                win.likedSongsMap = JSON.parse(raw);
                win.likedSongsRevision++;
                win.syncCurrentTrackLiked();
            } catch(e) {}
        }
    }

    // Library Data Loader
    LibraryLoader {
        id: libLoader
        onLoaded: {
            win.allTracks = libLoader.allTracks;
            if (win.currentView === "library") {
                win.browsingTracks = win.allTracks;
            }
            // Do not auto-populate win.currentTracks with allTracks!
            // Queue remains empty until user explicitly clicks a track, album or playlist.

            if (!statusProcess.running) {
                statusProcess.command = [win.appDir + "/bin/nutsty-bridge", "status"];
                statusProcess.running = true;
            }
            win.refreshLocalAlbums();
        }
    }

    function selectPlaylist(pid) {
        if (pid === "all") {
            win.browsingTracks = win.allTracks;
            mainGrid.sectionTitle = "Downloads & All Tracks";
        } else if (pid === "simp" || pid === "nutsty") {
            win.browsingTracks = win.allTracks.filter(t => t.source === "Nutsty Music" || t.source === "Nutsty" || t.source === "Nutsty");
            mainGrid.sectionTitle = I18n.tr("Bài hát Nutsty", "Nutsty Tracks");
        } else if (pid === "downloads") {
            win.browsingTracks = win.allTracks.filter(t => t.source === "Downloads");
            mainGrid.sectionTitle = "Downloads";
        } else if (pid === "ado") {
            win.browsingTracks = win.allTracks.filter(t => (t.artist && t.artist.toLowerCase().includes("ado")) || (t.name && t.name.toLowerCase().includes("ado")));
            mainGrid.sectionTitle = I18n.tr("Bộ sưu tập Ado", "Ado Collection");
        } else if (pid && (pid.startsWith("custom_pl_") || pid.startsWith("custom_"))) {
            for (var i = 0; i < win.customPlaylists.length; i++) {
                if (win.customPlaylists[i].id === pid) {
                    win.browsingTracks = win.customPlaylists[i].tracks || [];
                    mainGrid.sectionTitle = win.customPlaylists[i].title || I18n.tr("Danh sách phát", "Playlist");
                    break;
                }
            }
        }
    }

    function filterByTab(tab) {
        win.currentTab = tab;
        win.showAmberolDetails = false;
        if (tab === "all") {
            win.browsingTracks = win.allTracks;
        } else if (tab === "music") {
            win.browsingTracks = win.allTracks.filter(t => t.source === "Nutsty Music" || t.source === "Downloads");
        } else if (tab === "ado") {
            win.browsingTracks = win.allTracks.filter(t => (t.artist && t.artist.toLowerCase().includes("ado")) || (t.name && t.name.toLowerCase().includes("ado")));
        } else if (tab === "ytmusic") {
            if (win.ytMusicTracks.length > 0) {
                win.browsingTracks = win.ytMusicTracks;
            } else {
                win.performYTSearch("Trending");
            }
        }
    }

    function filterBySearch(q) {
        if (q && q.trim() !== "") {
            win.currentView = "library";
            win.showAmberolDetails = false;
            win.mainSectionTitle = I18n.tr("Tìm kiếm", "Search") + ': "' + q + '"';
            mainGrid.sectionTitle = I18n.tr("Tìm kiếm", "Search") + ': "' + q + '"';
        } else {
            win.mainSectionTitle = win.currentTab === "ytmusic" ? I18n.tr("Phát trực tuyến", "Cloud Stream") : "Downloads";
            mainGrid.sectionTitle = win.mainSectionTitle;
        }
        if (win.currentTab === "ytmusic") {
            win.lastYTQuery = q;
            ytSearchDebounce.restart();
            return;
        }
        if (!q || q.trim() === "") {
            win.browsingTracks = win.allTracks;
            return;
        }
        var lower = q.toLowerCase();
        win.browsingTracks = win.allTracks.filter(t => (t.name && t.name.toLowerCase().includes(lower)) || (t.artist && t.artist.toLowerCase().includes(lower)));
    }

    // A song picked in the notch search. SoundCloud and library songs play their own URL or file;
    // Spotify / Apple / Tidal songs first get their scored YouTube Music match (/api/source_match).
    function playNotchSearchSong(trk) {
        var t = Object.assign({}, trk);
        if (t.source === "soundcloud" || (t.path && !t.videoId && t.path.indexOf("ytdl://") !== 0)) { win.playTrack(t); return; }
        if (t.videoId) { win.playOnlineTrack(t, false); return; }
        var xhr = new XMLHttpRequest();
        xhr.open("GET", win.localApiUrl + "/api/source_match?title=" + encodeURIComponent(t.title || "")
                 + "&artist=" + encodeURIComponent(t.artist || "") + "&durationMs=" + (t.durationMs || 0)
                 + "&image=" + encodeURIComponent(t.image || "") + "&album=" + encodeURIComponent(t.album || ""));
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            var hit = null;
            try { hit = JSON.parse(xhr.responseText); } catch (e) {}
            if (xhr.status === 200 && hit && hit.videoId) win.playOnlineTrack(hit, false);
            else win.showToast(I18n.tr("Không tìm thấy bài \"" + (t.title || "") + "\" trên YouTube Music để phát",
                                       "Could not find \"" + (t.title || "") + "\" on YouTube Music to play"), "error");
        };
        xhr.send();
    }

    function playTrack(trk) {
        if (radioProc) {
            radioProc.running = false;
            radioProc.targetVid = "";
        }
        return PlaybackEngine.playTrack(win, trk, pollTimer);
    }

    // Replay a row from the listening history: a stream id or a cached stream file plays online,
    // anything else is a local file looked up in the library
    function playFromHistory(row) {
        if (!row) return;
        var key = String(row.track_id || "");
        var cached = key.match(/audio_cache[\\\/]([A-Za-z0-9_-]{11})\.[A-Za-z0-9]+$/);
        var videoId = cached ? cached[1] : (/^[A-Za-z0-9_-]{11}$/.test(key) ? key : "");
        var title = row.title || "";
        if (videoId) {
            win.playOnlineTrack({ id: videoId, videoId: videoId, title: title, name: title, artist: row.artist || "",
                                  image: row.cover_url || "", path: "ytdl://" + videoId }, false);
            return;
        }
        var local = (win.allTracks || []).find(t => t.path === key);
        win.playTrack(local || { path: key, title: title, name: title, artist: row.artist || "", image: row.cover_url || "" });
    }

    function togglePlay() {
        return PlaybackEngine.togglePlay(win, pollTimer);
    }

    function playNext(autoAdvance) {
        return PlaybackEngine.playNext(win, autoAdvance === true);
    }

    function playPrev() {
        return PlaybackEngine.playPrev(win);
    }

    function seekLocalOnly(sec) {
        return PlaybackEngine.seekLocalOnly(win, sec);
    }

    function seekAudio(sec) {
        return PlaybackEngine.seekAudio(win, sec);
    }

    function setVolume(vol) {
        // A whole-timer sleep fade owns mpv's volume until it ends or is cancelled
        if (sleepTimerController.volumeLocked) return;
        if (win.bitPerfectActive) return;
        return PlaybackEngine.setVolume(win, vol);
    }

    // fade: "none" | "final" | "entire" (ignored for end_of_track, which always fades its last 5 s)
    function startSleepTimer(seconds, mode, fade) {
        if (mode === "end_of_track") {
            sleepTimerController.startEndOfTrack();
        } else {
            sleepTimerController.startDuration(Math.round(seconds), fade);
        }
    }

    function cancelSleepTimer() {
        sleepTimerController.cancel();
    }

    function rateSong(vid, rating) {
        if (win.currentTrack) {
            var curVid = win.currentTrack.videoId || (win.currentTrack.path && win.currentTrack.path.startsWith("ytdl://") ? win.currentTrack.path.replace("ytdl://", "") : "");
            var cleanCurVid = curVid ? String(curVid).replace("ytdl://", "").replace("yt_", "").trim() : "";
            var cleanVid = vid ? String(vid).replace("ytdl://", "").replace("yt_", "").trim() : "";
            if (cleanVid && cleanCurVid && cleanVid === cleanCurVid) {
                if (rating === "LIKE") {
                    win.addTrackToLiked(win.currentTrack);
                    return;
                } else if (rating === "INDIFFERENT" || rating === "DISLIKE") {
                    win.removeTrackFromLiked(win.currentTrack);
                    if (rating === "DISLIKE") {
                        PlaybackEngine.rateSong(win, vid, rating);
                    }
                    return;
                }
            }
        }
        return PlaybackEngine.rateSong(win, vid, rating);
    }

    property bool isCurrentTrackLiked: false

    function syncCurrentTrackLiked() {
        win.isCurrentTrackLiked = win.isTrackLiked(win.currentTrack, win.likedSongsMap);
    }

    onLikedSongsRevisionChanged: {
        win.syncCurrentTrackLiked();
    }

    function isTrackLiked(trk, map) {
        if (!trk) return false;
        var useMap = map || win.likedSongsMap;
        if (!useMap) return false;
        var vid = trk.videoId || (trk.path && trk.path.startsWith("ytdl://") ? trk.path.replace("ytdl://", "") : "");
        var clean = vid ? String(vid).replace("ytdl://", "").replace("yt_", "").trim() : "";
        if (clean) {
            if (useMap[clean]) return true;
            var mapKeys = Object.keys(useMap);
            for (var k = 0; k < mapKeys.length; k++) {
                var itm = useMap[mapKeys[k]];
                if (itm && itm.videoId && itm.videoId === clean) return true;
            }
        }

        var title = (trk.title || trk.name || "").trim().toLowerCase();
        var artist = (trk.artist || "").trim().toLowerCase();
        if (title) {
            var key = "title_" + title + "_" + artist;
            if (useMap[key]) return true;
            var keys = Object.keys(useMap);
            for (var i = 0; i < keys.length; i++) {
                var s = useMap[keys[i]];
                if (s) {
                    var st = (s.title || s.name || "").trim().toLowerCase();
                    var sa = (s.artist || "").trim().toLowerCase();
                    if (st && st === title) {
                        if (!artist || !sa || sa === artist || title.length > 5) {
                            return true;
                        }
                    }
                }
            }
        }
        return false;
    }

    function toggleLikeCurrentTrack() {
        if (!win.currentTrack) return;
        var trk = win.currentTrack;
        // Logic if-else 1-chạm chuẩn xác: nếu đã tim thì huỷ tim, nếu chưa tim thì gắn tim
        if (win.isCurrentTrackLiked) {
            win.isCurrentTrackLiked = false;
            win.removeTrackFromLiked(trk);
        } else {
            win.isCurrentTrackLiked = true;
            win.addTrackToLiked(trk);
        }
    }

    function addTrackToLiked(trk) {
        if (!trk) return;
        var vid = trk.videoId || (trk.path && trk.path.startsWith("ytdl://") ? trk.path.replace("ytdl://", "") : "");
        var cleanVid = vid ? String(vid).replace("ytdl://", "").replace("yt_", "").trim() : "";
        var title = (trk.title || trk.name || "").trim();
        var artist = (trk.artist || "").trim();
        var key = cleanVid ? cleanVid : ("title_" + title.toLowerCase() + "_" + artist.toLowerCase());

        var updated = Object.assign({}, win.likedSongsMap || {});
        // Xoá bản ghi cũ nếu trùng ID hoặc title + artist để tránh trùng lặp
        if (cleanVid && updated[cleanVid]) delete updated[cleanVid];
        if (updated[key]) delete updated[key];
        var allKeys = Object.keys(updated);
        for (var i = 0; i < allKeys.length; i++) {
            var item = updated[allKeys[i]];
            if (item) {
                var it = (item.title || item.name || "").trim().toLowerCase();
                var ia = (item.artist || "").trim().toLowerCase();
                if (it && it === title.toLowerCase()) {
                    if (!artist || !ia || ia === artist.toLowerCase() || title.length > 5) {
                        delete updated[allKeys[i]];
                    }
                }
            }
        }

        var trkImg = trk.image || trk.cover || trk.thumbnail || trk.artUrl || (cleanVid ? ("https://i.ytimg.com/vi/" + cleanVid + "/hqdefault.jpg") : "");
        var trkDur = String(trk.duration || trk.durationMs || 0);
        var trkPath = trk.path || (cleanVid ? ("ytdl://" + cleanVid) : "");

        updated[key] = {
            videoId: cleanVid,
            title: title,
            name: title,
            artist: artist,
            image: trkImg,
            cover: trkImg,
            artUrl: trkImg,
            path: trkPath,
            duration: trkDur,
            timestamp: Math.floor(Date.now() / 1000)
        };

        win.likedSongsMap = updated;
        win.likedSongsRevision++;
        win.isCurrentTrackLiked = true;
        win.showToast(I18n.tr("Đã thêm vào bài hát yêu thích", "Added to favorite songs"), "success");
        if (typeof ytNowPlayingView !== "undefined" && ytNowPlayingView) {
            ytNowPlayingView.currentLikeStatus = "LIKE";
        }
        Quickshell.execDetached([
            "python3", win.appDir + "/backend/ytmusic_helper.py",
            "rate_song", cleanVid || key, "LIKE", title, artist, trkImg, trkDur, trkPath
        ]);
    }

    function removeTrackFromLiked(trk) {
        if (!trk) return;
        var vid = trk.videoId || (trk.path && trk.path.startsWith("ytdl://") ? trk.path.replace("ytdl://", "") : "");
        var cleanVid = vid ? String(vid).replace("ytdl://", "").replace("yt_", "").trim() : "";
        var title = (trk.title || trk.name || "").trim().toLowerCase();
        var artist = (trk.artist || "").trim().toLowerCase();
        var key = cleanVid ? cleanVid : ("title_" + title + "_" + artist);

        var updated = Object.assign({}, win.likedSongsMap || {});
        if (cleanVid && updated[cleanVid]) delete updated[cleanVid];
        if (updated[key]) delete updated[key];

        var keys = Object.keys(updated);
        for (var i = 0; i < keys.length; i++) {
            var item = updated[keys[i]];
            if (item) {
                var it = (item.title || item.name || "").trim().toLowerCase();
                var ia = (item.artist || "").trim().toLowerCase();
                if (it && it === title) {
                    if (!artist || !ia || ia === artist || title.length > 5) {
                        delete updated[keys[i]];
                    }
                }
            }
        }

        win.likedSongsMap = updated;
        win.likedSongsRevision++;
        win.isCurrentTrackLiked = false;
        win.showToast(I18n.tr("Đã xóa khỏi bài hát yêu thích", "Removed from favorite songs"));
        if (typeof ytNowPlayingView !== "undefined" && ytNowPlayingView) {
            ytNowPlayingView.currentLikeStatus = "INDIFFERENT";
        }
        Quickshell.execDetached([
            "python3", win.appDir + "/backend/ytmusic_helper.py",
            "rate_song", cleanVid || key, "INDIFFERENT", trk.title || trk.name || "", trk.artist || ""
        ]);
    }

    function batchRemoveLikedTracks(tracks) {
        if (!tracks || tracks.length === 0) return;
        var updated = Object.assign({}, win.likedSongsMap || {});
        var payload = [];
        var removedCount = 0;
        var curVid = "";
        if (win.currentTrack) {
            var rawCur = win.currentTrack.videoId || (win.currentTrack.path && win.currentTrack.path.startsWith("ytdl://") ? win.currentTrack.path.replace("ytdl://", "") : "");
            curVid = rawCur ? String(rawCur).replace("ytdl://", "").replace("yt_", "").trim() : "";
        }
        var currentUnliked = false;

        for (var j = 0; j < tracks.length; j++) {
            var trk = tracks[j];
            if (!trk) continue;
            var vid = trk.videoId || (trk.path && trk.path.startsWith("ytdl://") ? trk.path.replace("ytdl://", "") : "");
            var cleanVid = vid ? String(vid).replace("ytdl://", "").replace("yt_", "").trim() : "";
            var title = (trk.title || trk.name || "").trim();
            var artist = (trk.artist || "").trim();
            var lowTitle = title.toLowerCase();
            var lowArtist = artist.toLowerCase();
            var key = cleanVid ? cleanVid : ("title_" + lowTitle + "_" + lowArtist);

            var hit = false;
            if (cleanVid && updated[cleanVid]) { delete updated[cleanVid]; hit = true; }
            if (updated[key]) { delete updated[key]; hit = true; }
            if (lowTitle) {
                var allKeys = Object.keys(updated);
                for (var i = 0; i < allKeys.length; i++) {
                    var item = updated[allKeys[i]];
                    if (!item) continue;
                    var it = (item.title || item.name || "").trim().toLowerCase();
                    var ia = (item.artist || "").trim().toLowerCase();
                    if (it && it === lowTitle && (!lowArtist || !ia || ia === lowArtist)) {
                        delete updated[allKeys[i]];
                        hit = true;
                    }
                }
            }
            if (hit) removedCount++;
            if (curVid && cleanVid && curVid === cleanVid) currentUnliked = true;
            payload.push({ videoId: cleanVid, path: trk.path || "", title: title, artist: artist });
        }

        if (payload.length === 0) return;
        win.likedSongsMap = updated;
        win.likedSongsRevision++;
        if (currentUnliked) {
            win.isCurrentTrackLiked = false;
            if (typeof ytNowPlayingView !== "undefined" && ytNowPlayingView) {
                ytNowPlayingView.currentLikeStatus = "INDIFFERENT";
            }
        }
        var shown = removedCount > 0 ? removedCount : payload.length;
        win.showToast(I18n.tr("Đã bỏ thích " + shown + " bài", "Removed " + shown + (shown === 1 ? " song from favorites" : " songs from favorites")));
        Quickshell.execDetached([
            "python3", win.appDir + "/backend/ytmusic_helper.py",
            "batch_unlike", JSON.stringify(payload)
        ]);
    }

    function handleDislikedTrack(trk) {
        return PlaybackEngine.handleDislikedTrack(win, trk);
    }

    // "Phát tiếp theo" / "Thêm vào hàng đợi" from a menu or a host's suggestion: the same "Sắp phát"
    // as a drop on the notch, with the same landing in the notch (minus the drag)
    function insertTrackPlayNext(trk) {
        if (trk) win.queueFromMenu([trk], true);
    }

    function appendTrackToQueue(trk) {
        if (trk) win.queueFromMenu([trk], false);
    }

    // ---- Up next ("Sắp phát", issue #13) ---------------------------------------------------
    // Songs put in line by hand play right after the current one (PlaybackEngine.enqueueUpNext).
    // They come from a drop on the notch (NotchDrop, judged here first), or a menu.
    property var upNext: []
    property var lastUpNextKeys: []
    property var lastUpNextOrder: null     // up next's order before the last "Trộn", for its undo
    onCurrentTracksChanged: {
        win.keepUpNext();
        if (win.activeCoListeners.length > 0) roomQueueSyncTimer.restart();
    }
    function isLegacyRoomHost() { return SocialEngine.isLegacyRoomHost(win); }
    function roomQueueForTrackChange(track) {
        return SocialEngine.roomQueueForTrackChange(win, track);
    }
    Timer {
        id: roomQueueSyncTimer
        interval: 220
        onTriggered: {
            if (win.activeCoListeners.length > 0) SocialEngine.sendRoomQueue(win);
        }
    }
    // up next survives a song or playlist picked by hand; the notch says so once, with a way out
    function keepUpNext() {
        if (PlaybackEngine.pruneUpNext(win) === "kept" && win.upNext.length > 0) topHeader.upNextKept(win.upNext.length);
    }
    function listenAlongHostName() {
        var f = win.listeningAlongFriend;
        return f ? (f.user_name || f.name || I18n.tr("chủ phòng", "the host")) : "";
    }
    // can this drop go in? {ok, reason}: `reason` is what the notch says while the card is over it
    function upNextVerdict(p) {
        if (!p) return { ok: false, reason: "" };
        var guest = PlaybackEngine.isListenAlongGuest(win);
        if (p.kind === "track") {
            if (win.currentTrack && win.isSameTrack(p.item, win.currentTrack))
                return { ok: false, reason: I18n.tr("Bài này đang phát", "This song is playing") };
            if (!guest && PlaybackEngine.upNextIndexOf(win, p.item) >= 0)
                return { ok: false, reason: I18n.tr("Bài này đã có trong Sắp phát", "Already in Up next") };
        }
        if (guest) {
            if (p.kind !== "track")
                return { ok: false, reason: I18n.tr("Đang nghe cùng: chỉ gợi ý được từng bài", "Listening along: suggest one song at a time") };
            return { ok: true, reason: I18n.tr("Thả để gợi ý cho ", "Drop to suggest to ") + win.listenAlongHostName() };
        }
        return { ok: true, reason: "" };
    }
    Connections {
        target: NotchDrop
        function onSwallowed(p) { win.dropToUpNext(p); }
        function onRefused(p, reason) { if (reason) win.showToast(reason); }
    }

    function suggestToHostFromNotch(trk) {
        var f = win.listeningAlongFriend;
        var hostId = f ? (f.tag || f.user_id || f.user_email || "") : "";
        if (!hostId) { topHeader.upNextRejected(); return; }
        win.sendSocialEventFast("track_suggest", hostId, { track: trk });
        topHeader.upNextReceived("", win.upNext.length, I18n.tr("Đã gợi ý cho ", "Suggested to ") + win.listenAlongHostName(), false);
    }

    function dropToUpNext(p) {
        if (!p) return;
        if (PlaybackEngine.isListenAlongGuest(win)) {
            if (p.kind === "track") win.suggestToHostFromNotch(p.item);
            else topHeader.upNextRejected();
            return;
        }
        var it = p.item;
        var tracks = null;
        if (p.kind === "track") tracks = [it];
        else if (p.kind === "tracks") tracks = it || [];
        else if (p.kind === "library") {
            tracks = p.libraryKind === "liked" ? win.likedTracksList
                : p.libraryKind === "downloads" ? win.allTracks
                : ((playlistStore.find(it.id || it.playlistId) || it).tracks || []);
        } else if (p.kind === "playlist" && playlistStore.isCustom(it)) {
            tracks = (playlistStore.find(it.id || it.playlistId) || it).tracks || [];
        }
        if (tracks !== null) { win.commitUpNext(tracks, p.image, false, false, p.title || ""); return; }
        // an online playlist or album: its songs come first
        var id = p.kind === "album" ? (it.browseId || it.playlistId || it.id || "") : (it.playlistId || it.browseId || it.id || "");
        if (!id) { topHeader.upNextRejected(); return; }
        topHeader.upNextLoading(I18n.tr("Đang lấy bài từ ", "Getting songs from ") + (p.title || I18n.tr("danh sách phát", "the playlist")));
        upNextFetchProc.running = false;
        upNextFetchProc.drop = p;
        upNextFetchProc.lastLine = "";
        upNextFetchProc.command = ["python3", "-u", win.appDir + "/backend/ytmusic_helper.py", p.kind === "album" ? "album" : "playlist", id];
        upNextFetchProc.running = true;
    }

    function queueFromMenu(tracks, atFront) {
        if (PlaybackEngine.isListenAlongGuest(win)) {
            win.suggestToHostFromNotch(tracks[0]);
            return;
        }
        var t = tracks[0];
        if (t && win.currentTrack && win.isSameTrack(t, win.currentTrack) && tracks.length === 1) {
            win.showToast(I18n.tr("Bài này đang phát", "This song is playing"));
            return;
        }
        topHeader.upNextNudge();
        win.commitUpNext(tracks, win.getTrackCoverUrl(t), !!atFront, true);
    }

    // puts `tracks` in Sắp phát (all of them: the list is virtualised) and tells the notch
    function commitUpNext(tracks, cover, atFront, fromMenu, title) {
        var list = (tracks || []).filter(t => !!t);
        var before = win.upNext.length;
        var res = PlaybackEngine.enqueueUpNext(win, list, atFront);
        if (res.added.length === 0 && !res.playedNow) {
            topHeader.upNextRejected();
            win.showToast(list.length === 0 ? I18n.tr("Danh sách phát rỗng", "Playlist is empty")
                : list.length === 1 && res.isCurrent ? I18n.tr("Bài này đang phát", "This song is playing")
                : list.length === 1 ? I18n.tr("Bài này đã có trong Sắp phát", "Already in Up next")
                : I18n.tr("Các bài này đã có trong Sắp phát", "These songs are already in Up next"));
            return;
        }
        var n = res.added.length;
        win.lastUpNextKeys = res.added;
        var text;
        if (res.playedNow) text = n > 0 ? I18n.tr("Đang phát, " + n + " bài nữa trong Sắp phát", "Playing now, " + n + " more in Up next")
                                        : I18n.tr("Đang phát", "Playing now");
        else if (n === 1) text = atFront && fromMenu ? I18n.tr("Sẽ phát tiếp theo", "Playing next") : I18n.tr("Đã thêm vào Sắp phát", "Added to Up next");
        else text = I18n.tr("Đã thêm " + n + " bài vào Sắp phát", "Added " + n + " songs to Up next");
        var what = res.playedNow ? (win.currentTrack ? (win.currentTrack.title || "") : "")
            : n === 1 ? (list.find(t => PlaybackEngine.trackKeyOf(t) === res.added[0]) || list[0]).title || ""
            : (title || "");
        topHeader.upNextReceived(cover || win.getTrackCoverUrl(list[0]), before, text, !res.playedNow, what);
    }

    Process {
        id: upNextFetchProc
        property var drop: null
        property string lastLine: ""
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => { if (data && data.trim() !== "") upNextFetchProc.lastLine = data; }
        }
        onExited: {
            var p = upNextFetchProc.drop;
            upNextFetchProc.drop = null;
            if (!p) return;
            var tracks = [];
            try {
                var res = JSON.parse(upNextFetchProc.lastLine);
                tracks = Array.isArray(res) ? res : (res && Array.isArray(res.tracks) ? res.tracks : []);
            } catch (e) { tracks = []; }
            if (tracks.length === 0) {
                topHeader.upNextRejected();
                win.showToast(I18n.tr("Không lấy được bài từ ", "Could not get the songs from ") + (p.title || I18n.tr("danh sách này", "this list")), "error");
                return;
            }
            win.commitUpNext(tracks, p.image, false, false, p.title || "");
        }
    }

    function removeTrackFromQueue(trk) {
        return PlaybackEngine.removeTrackFromQueue(win, trk);
    }

    function moveQueueTrack(from, to) {
        return PlaybackEngine.moveQueueTrack(win, from, to);
    }

    function deleteLocalTrack(trk) {
        return PlaybackEngine.deleteLocalTrack(win, trk);
    }

    function openTrackFolder(trk) {
        if (!trk || !trk.path) return;
        var path = String(trk.path);
        if (path.startsWith("file://")) path = decodeURIComponent(path.substring(7));
        var cut = Math.max(path.lastIndexOf("/"), path.lastIndexOf("\\"));
        if (cut <= 0) return;
        // Plain xdg-open: the Windows bridge maps it to os.startfile, it has no sh
        Quickshell.execDetached(["xdg-open", path.substring(0, cut)]);
    }

    function downloadTrack(trk) {
        if (!trk) return;
        // the downloader fetches YouTube ids; a SoundCloud stream would be dropped without a word
        if (PlaybackEngine.isDirectStream(trk)) {
            win.showToast(I18n.tr("Chưa tải được bài phát từ SoundCloud", "Songs played from SoundCloud cannot be downloaded yet"));
            return;
        }
        downloadManager.enqueue(trk);
    }

    function shufflePlayBrowsing() {
        return PlaybackEngine.shufflePlayBrowsing(win);
    }

    function shufflePlayDownloads() {
        return PlaybackEngine.shufflePlayBrowsing(win);
    }

    function batchDeleteTracks(paths) {
        return PlaybackEngine.batchDeleteTracks(win, paths);
    }

    PlaylistStore {
        id: playlistStore
        onWrote: op => {
            accountSync.schedule();
            spotifySync.schedule();   // two-way: the edit or rename goes up to Spotify shortly
        }
        onWriteFailed: (op, error) => {
            win.showToast(error === "offline"
                ? I18n.tr("Không lưu được danh sách phát: dịch vụ nền chưa chạy", "Could not save the playlist: the background service is not running")
                : I18n.tr("Không lưu được thay đổi danh sách phát, đã khôi phục", "Could not save the playlist change, it was restored"));
        }
    }

    readonly property var favoritePlaylists: playlistStore.favoritePlaylists

    // Two-way sync with the user's own Spotify library (only on the device where it is switched on)
    SpotifySync {
        id: spotifySync
        hasCookie: win.spotifySpdc.length > 10
        onRemoteChanged: changed => {
            if (changed.playlists) playlistStore.reload();
            if (changed.liked) likedSongsFileView.reload();
            accountSync.schedule();
        }
    }

    // Same playlists, liked songs, plays and listening spot on every device of this account
    AccountSync {
        id: accountSync
        onRemoteChanged: changed => {
            if (changed.playlists || changed.favorites) playlistStore.reload();
            if (changed.liked) likedSongsFileView.reload();
        }
        onLinked: tag => {
            // A new account on this device: its friends and notes replace the old ones
            win.fetchCurrentUserProfile();
            win.fetchFriendsDataFast();
            win.fetchFriendsNotesFast();
            win.showToast(I18n.tr("Đã nối máy này vào tài khoản, đang đồng bộ", "This device is linked to your account, syncing now"), "success");
        }
        onDetached: tag => {
            win.fetchCurrentUserProfile();
            win.fetchFriendsDataFast();
            win.fetchFriendsNotesFast();
            win.showToast(I18n.tr("Máy này đã có tài khoản riêng, không còn đồng bộ với các máy kia", "This device now has its own account and no longer syncs with the others"), "success");
        }
        onResumeOffered: p => {
            // Something is already playing here: this device's own spot will win on the next report
            if (win.isPlaying || win.listeningAlongFriend || resumeListeningToast.isShown) return;
            resumeListeningToast.showProgress(p);
        }
    }

    function reportListeningProgress() {
        if (!win.currentTrack || win.listeningAlongFriend) return;
        accountSync.reportProgress(win.currentTrack, win.currentTime, win.totalDuration, win.isPlaying);
    }

    function resumeFromOtherDevice(p) {
        accountSync.dismissResume(p);
        var trk = p && p.track ? p.track : null;
        if (!trk) return;
        if (trk.videoId) win.playOnlineTrack(trk, false);
        else win.playTrack(trk);
        // Set after play: starting a track clears the pending seek
        if ((Number(p.position) || 0) > 1) win.pendingListenAlongSeekPosition = Number(p.position);
    }

    Timer {
        id: progressReportTimer
        interval: 120000
        repeat: true
        running: win.isPlaying && !!win.currentTrack
        onTriggered: win.reportListeningProgress()
    }

    Timer {
        // A new song: tell the other devices once it has played a little
        id: trackChangeReportTimer
        interval: 15000
        repeat: false
        onTriggered: win.reportListeningProgress()
    }

    onLikedSongsMapChanged: {
        accountSync.schedule();
        spotifySync.schedule();
    }

    function loadFavoritePlaylists() {
        playlistStore.reload();
    }

    function isPlaylistFavorite(plId) {
        return playlistStore.isFavorite(plId ? String(plId) : "");
    }

    function isCustomPlaylist(pl) {
        return playlistStore.isCustom(pl);
    }

    function toggleFavoritePlaylist(pl) {
        if (!pl) return;
        var pid = String(pl.id || pl.playlistId || pl.browseId || "");
        if (!pid) return;
        var cover = win.getTrackCoverUrl(pl) || pl.image || pl.thumbnail || "";
        var entry = {
            id: pid,
            playlistId: pid,
            browseId: pid,
            title: pl.title || pl.name || "Playlist",
            name: pl.title || pl.name || "Playlist",
            subtitle: pl.subtitle || pl.artist || "",
            artist: pl.artist || pl.subtitle || "",
            image: cover,
            thumbnail: cover,
            type: pl.type || "playlist",
            trackCount: pl.trackCount || pl.itemCount || (pl.tracks ? pl.tracks.length : 0),
            tracks: pl.tracks || []
        };
        playlistStore.toggleFavorite(entry, res => win.showToast(res.isFavorite
            ? I18n.tr("Đã thêm vào danh sách phát yêu thích", "Added to favorite playlists")
            : I18n.tr("Đã xóa khỏi danh sách phát yêu thích", "Removed from favorite playlists")));
    }

    function loadCustomPlaylists() {
        playlistStore.reload();
    }

    function handleSelectPlaylist(pl) {
        if (!pl) return;
        if (playlistStore.isCustom(pl)) {
            win.openCustomPlaylistDetail(pl);
        } else {
            win.loadPlaylistTracks(pl);
        }
    }

    function openCustomPlaylistDetail(pl) {
        if (!pl) return;
        var pid = pl.id || pl.playlistId || "";
        playlistStore.select(pid, playlistStore.find(pid) || pl);
        win.currentView = "custom_playlist_detail";
        win.lastLibraryView = "custom_playlist_detail";
    }

    function createCustomPlaylist(title, desc, cover, tracks) {
        var cleanTitle = (title && title.trim()) ? title.trim() : ("Playlist #" + ((win.customPlaylists ? win.customPlaylists.length : 0) + 1));
        playlistStore.create(cleanTitle, desc, cover, tracks || [],
            () => win.showToast(I18n.tr("Đã tạo danh sách phát mới", "New playlist created"), "success"));
    }

    function createCustomPlaylistFromTracks(tracks) {
        if (!tracks || tracks.length === 0) return;
        win.createCustomPlaylist("", "", "", tracks);
    }

    function updateCustomPlaylist(plId, newTitle, newDesc, newCover) {
        if (!plId) return;
        playlistStore.update(plId, newTitle, newDesc, newCover,
            () => win.showToast(I18n.tr("Đã cập nhật danh sách phát", "Playlist updated"), "success"));
    }

    // Home "Của bạn": the playlist that is playing comes first, then the stored order
    readonly property var homeShortcutPlaylists: {
        var list = (win.customPlaylists || []).slice();
        var pid = win.playingPlaylistId;
        if (!pid) return list;
        var idx = list.findIndex(p => p && (p.id || p.playlistId) === pid);
        if (idx > 0) list.unshift(list.splice(idx, 1)[0]);
        return list;
    }

    // Opens the library on a tab ("playlists", "favorites", "tracks")
    function openLibraryTab(tab) {
        win.isNowPlayingOpen = false;
        win.showAmberolDetails = false;
        if (win.currentView !== "library" && win.currentView !== "custom_playlist_detail") win.previousView = win.currentView;
        win.currentView = "library";
        win.lastLibraryView = "library";
        win.currentAlbumMetadata = null;
        mainGrid.albumMetadata = null;
        mainGrid.downloadsSubTab = tab;
        win.lastLibrarySubTab = tab;
        if (tab === "tracks") win.browsingTracks = win.allTracks;
        win.mainSectionTitle = "Downloads";
        mainGrid.sectionTitle = "Downloads";
        if (!playlistStore.loaded) win.loadCustomPlaylists();
    }

    function openLibrarySource(kind, pl) {
        if (kind === "liked") win.openLibraryTab("favorites");
        else if (kind === "downloads") win.openLibraryTab("tracks");
        else win.handleSelectPlaylist(pl);
    }

    // SSOT for the active collection being shown inside MainTrackGrid so skipping stays inside it
    function resolveMainGridSource() {
        if (win.currentView === "library" && !mainGrid.albumMetadata) {
            if (mainGrid.downloadsSubTab === "favorites") {
                return { id: "liked", title: I18n.tr("Bài hát yêu thích", "Favorite Songs") };
            }
            if (mainGrid.downloadsSubTab === "tracks") {
                return { id: "downloads", title: I18n.tr("Đã tải", "Downloaded") };
            }
        }
        if (mainGrid.albumMetadata) {
            var albId = mainGrid.albumMetadata.browseId || mainGrid.albumMetadata.id || mainGrid.albumMetadata.title || "album";
            return { id: String(albId), title: mainGrid.albumMetadata.title || win.mainSectionTitle || "" };
        }
        if (win.currentView === "playlist") {
            return { id: win.activePlaylistId || "playlist", title: win.mainSectionTitle || "" };
        }
        if (win.currentView === "artist") {
            return { id: "artist_tracks", title: win.mainSectionTitle || "" };
        }
        return { id: "", title: "" };
    }

    function playLibrarySource(kind, pl) {
        if (kind === "playlist") {
            win.playCustomPlaylist(pl, false);
            return;
        }
        var tracks = kind === "liked" ? win.likedTracksList : win.allTracks;
        if (!tracks || tracks.length === 0) {
            win.showToast(I18n.tr("Danh sách phát rỗng", "Playlist is empty"));
            return;
        }
        var srcTitle = kind === "liked" ? I18n.tr("Bài hát yêu thích", "Liked songs") : I18n.tr("Đã tải", "Downloads");
        win.playCustomPlaylistTracks(tracks, false, kind, srcTitle);
    }

    function playCustomPlaylist(pl, shuffle) {
        if (!pl || !pl.tracks || pl.tracks.length === 0) {
            win.showToast(I18n.tr("Danh sách phát rỗng", "Playlist is empty"));
            return;
        }
        win.playCustomPlaylistTracks(pl.tracks, shuffle, pl.id || pl.playlistId || "custom_playlist", pl.title || pl.name || "");
    }

    function playCustomPlaylistTracks(tracks, shuffle, sourceId, sourceTitle) {
        if (!tracks || tracks.length === 0) return;
        var list = tracks.slice();
        if (shuffle) {
            for (var i = list.length - 1; i > 0; i--) {
                var j = Math.floor(Math.random() * (i + 1));
                var temp = list[i];
                list[i] = list[j];
                list[j] = temp;
            }
        }
        var fallbackId = win.selectedCustomPlaylist ? (win.selectedCustomPlaylist.id || win.selectedCustomPlaylist.playlistId || "") : "";
        var fallbackTitle = win.selectedCustomPlaylist ? (win.selectedCustomPlaylist.title || win.selectedCustomPlaylist.name || "") : "";
        win.playingPlaylistId = (sourceId !== undefined && sourceId !== null) ? String(sourceId) : fallbackId;
        win.playingSourceTitle = (sourceTitle !== undefined && sourceTitle !== null) ? String(sourceTitle) : fallbackTitle;
        win.currentTracks = list;
        win.shuffleNextPick = null;
        var first = list[0];
        if (first) {
            if ((first.path && first.path.startsWith("ytdl://")) || first.videoId) {
                win.playOnlineTrack(first, false);
            } else {
                win.playTrack(first);
            }
        }
    }

    function togglePreviewTrack(trk) {
        if (!trk) return;
        if (win.currentTrack && win.isSameTrack(win.currentTrack, trk)) {
            win.togglePlay();
        } else {
            if ((trk.path && trk.path.startsWith("ytdl://")) || trk.videoId) {
                win.playOnlineTrack(trk, false);
            } else {
                win.playTrack(trk);
            }
            if (playlistTrackSearchModal.visible) {
                win.showAmberolDetails = false;
            }
        }
    }

    function syncPlayingCustomPlaylist(plId) {
        if (!plId || win.playingPlaylistId !== plId) return;
        var pl = playlistStore.find(plId);
        if (pl && pl.tracks && pl.tracks.length > 0) {
            PlaybackEngine.syncQueueOrder(win, pl.tracks);
        }
    }

    function addTrackToCustomPlaylist(plId, track) {
        if (!plId || !track) return;
        playlistStore.addTracks(plId, [track], () => {
            win.syncPlayingCustomPlaylist(plId);
            win.showToast(I18n.tr("Đã thêm vào danh sách phát", "Added to playlist"), "success");
        });
        win.syncPlayingCustomPlaylist(plId);
    }

    function reorderTrackInCustomPlaylist(plId, fromIdx, toIdx) {
        playlistStore.reorder(plId, fromIdx, toIdx, () => win.syncPlayingCustomPlaylist(plId));
        win.syncPlayingCustomPlaylist(plId);
    }

    function removeTrackFromCustomPlaylist(plId, track) {
        if (!plId || !track) return;
        var targetIdent = track.path || track.videoId || "";
        var link = null;
        for (var i = 0; i < win.customPlaylists.length; i++) {
            var p = win.customPlaylists[i];
            if (p && (p.id === plId || p.playlistId === plId)) { link = p.spotifyLink || null; break; }
        }
        var readOnly = !!link && (link.editable === false || (link.editable === undefined && !link.owned));
        var msg = readOnly
            ? (link.kind === "album"
               ? I18n.tr("Đã xóa trong Nutsty. Album trên Spotify thì không sửa được", "Removed in Nutsty. Albums on Spotify can't be edited")
               : I18n.tr("Đã xóa trong Nutsty. Playlist của người khác thì không sửa được trên Spotify", "Removed in Nutsty. Someone else's playlist can't be edited on Spotify"))
            : I18n.tr("Đã xóa khỏi danh sách", "Removed from playlist");
        playlistStore.removeTrack(plId, track, () => win.showToast(msg));
        if (targetIdent && win.playingPlaylistId === plId && win.currentTracks && win.currentTracks.length > 0) {
            win.currentTracks = win.currentTracks.filter(t => t.path !== targetIdent && t.videoId !== targetIdent);
        }
    }

    Timer {
        id: seekDebounceTimer
        interval: 50
        repeat: false
        property real targetSec: 0.0
        onTriggered: {
            Quickshell.execDetached([win.appDir + "/bin/nutsty-bridge", "seek", String(targetSec)]);
        }
    }

    Timer {
        id: rapidNavDebounceTimer
        interval: 160
        repeat: false
        property var pendingTrack: null
        onTriggered: {
            var trk = pendingTrack || win.currentTrack;
            if (trk) {
                if (PlaybackEngine.isTrackOnline(trk)) {
                    PlaybackEngine.playOnlineTrack(win, trk, false, radioProc, prewarmTimer, pollTimer);
                } else {
                    PlaybackEngine.playTrack(win, trk, pollTimer);
                }
            }
        }
    }

    // AutoMix: one loudness analysis per track, about a minute before it ends
    Process {
        id: autoMixProc
        property string planKey: ""
        property string nextKey: ""
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                try {
                    var plan = JSON.parse(data);
                    if (plan && plan.ok) {
                        plan.key = autoMixProc.planKey;
                        plan.nextKey = autoMixProc.nextKey;
                        win.autoMixPlan = plan;
                    }
                } catch(e) {}
            }
        }
    }

    // Length of the track a blend is about to switch to (measured once, during the mix preview)
    Process {
        id: mixDurProc
        property string forKey: ""
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                try {
                    var r = JSON.parse(data);
                    if (!(r && r.duration > 0) || mixDurProc.forKey !== win.mixNextDurationKey) return;
                    win.mixNextDuration = r.duration;
                    // Arrived after the switch: fill in the length while the blend is still loading
                    if (win.mixActive && win.isLoadingAudio && !(win.totalDuration > 0)
                            && PlaybackEngine.trackKeyOf(win.currentTrack) === mixDurProc.forKey)
                        win.totalDuration = r.duration;
                } catch(e) {}
            }
        }
    }
    // Bass pulse: one measurement at a time; the playing track goes before the next one
    Process {
        id: bassProc
        property string forKey: ""
        property var pending: null      // {key, path, title, artist} waiting for the running one
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                try {
                    var r = JSON.parse(data);
                    var key = bassProc.forKey;
                    if (r && r.ok && r.slots && r.slots.length) {
                        var m = {}, keep = [key, PlaybackEngine.trackKeyOf(win.currentTrack)];
                        // keep the playing track, the one just measured and two more
                        var old = Object.keys(win.bassSlotsByKey);
                        for (var i = old.length - 1; i >= 0 && Object.keys(m).length < 2; i--)
                            if (keep.indexOf(old[i]) < 0) m[old[i]] = win.bassSlotsByKey[old[i]];
                        for (var j = 0; j < keep.length; j++)
                            if (keep[j] && win.bassSlotsByKey[keep[j]]) m[keep[j]] = win.bassSlotsByKey[keep[j]];
                        m[key] = { hit: r.slots, body: r.body || [], treble: r.treble || [] };
                        win.bassSlotsByKey = m;
                    } else if (r) {
                        // failed, or plays from Tidal (not measured): not asked again this session
                        var f = win.bassFailedKeys; f[key] = true; win.bassFailedKeys = f;
                    }
                } catch(e) {}
            }
        }
        onExited: {
            var next = bassProc.pending;
            bassProc.pending = null;
            if (next && win.bassWanted) win.startBassProc(next);
            else if (next) win.bassPrefetchKey = "";   // dropped: the next-track check asks again
        }
    }
    function startBassProc(job) {
        bassProc.forKey = job.key;
        bassProc.command = ["python3", win.appDir + "/backend/player_daemon.py", "bass_envelope", job.path, job.title, job.artist, String(job.duration)];
        bassProc.running = true;
    }
    function requestBassPulse(trk, isCurrent) {
        if (!bassWanted || liteMode || !trk) return;
        var key = PlaybackEngine.trackKeyOf(trk);
        var path = PlaybackEngine.playablePathOf(win, trk);
        if (!key || !path || bassSlotsByKey[key] || bassFailedKeys[key]) return;
        if (bassProc.running && bassProc.forKey === key) return;
        var job = { key: key, path: path, title: trk.title || trk.name || "", artist: trk.artist || "",
                    duration: PlaybackEngine.extractTrackDuration(trk) || 0 };
        if (!bassProc.running) { startBassProc(job); return; }
        // the playing track takes the waiting slot over the next one; a next one never displaces it
        var waiting = bassProc.pending;
        if (isCurrent || !waiting || waiting.key !== PlaybackEngine.trackKeyOf(win.currentTrack)) bassProc.pending = job;
        else bassPrefetchKey = "";   // the playing track keeps the slot: ask for the next one again later
    }

    function requestMixNextDuration(key, path, title, artist) {
        mixDurProc.running = false;
        mixDurProc.forKey = key;
        mixDurProc.command = ["python3", win.appDir + "/backend/player_daemon.py", "media_duration", path || "", title || "", artist || ""];
        mixDurProc.running = true;
    }

    function requestAutoMixPlan(key, nextKey, nextPath, nextTitle, nextArtist, baseSeconds) {
        autoMixProc.running = false;
        autoMixProc.planKey = key;
        autoMixProc.nextKey = nextKey;
        autoMixProc.command = ["python3", win.appDir + "/backend/player_daemon.py", "automix_plan", nextPath || "", nextTitle || "", nextArtist || "", String(baseSeconds)];
        autoMixProc.running = true;
    }

    Timer {
        id: prewarmTimer
        interval: 4000
        repeat: false
        property string targetVid: ""
        onTriggered: {
            if (targetVid && !win.listeningAlongFriend) {
                Quickshell.execDetached(["python3", win.appDir + "/backend/player_daemon.py", "prewarm", targetVid]);
            }
        }
    }

    Timer {
        id: pollTimer
        property var statusXhr: null
        interval: win.listeningAlongFriend && win.isLoadingAudio ? 100
                : (!win.visible && !win.desktopLyricsEnabled) ? 2000 : (win.isPlaying ? 250 : (win.isLoadingAudio ? 180 : 800))
        running: true
        repeat: true
        onTriggered: {
            if (!statusXhr) {
                statusXhr = new XMLHttpRequest();
                statusXhr.onreadystatechange = function() {
                    if (statusXhr.readyState === XMLHttpRequest.DONE) {
                        if (statusXhr.status === 200 && statusXhr.responseText) {
                            PlaybackEngine.handlePlayerStatus(win, statusXhr.responseText, listenAlongSeekSafetyTimer, sessionFileView);
                        } else if (!statusProcess.running) {
                            statusProcess.command = [win.appDir + "/bin/nutsty-bridge", "status"];
                            statusProcess.running = true;
                        }
                    }
                };
            }
            if (statusXhr.readyState === XMLHttpRequest.UNSENT || statusXhr.readyState === XMLHttpRequest.DONE) {
                // The daemon is shared by every profile window; the profile picks which mpv it reads
                var statusProfile = (Quickshell.env("NUTSTY_PROFILE") || "").toLowerCase();
                statusXhr.open("GET", (win.localApiUrl || "http://127.0.0.1:17890") + "/api/player/status"
                               + (statusProfile ? "?profile=" + encodeURIComponent(statusProfile) : ""), true);
                try {
                    statusXhr.send();
                } catch(e) {
                    if (!statusProcess.running) {
                        statusProcess.command = [win.appDir + "/bin/nutsty-bridge", "status"];
                        statusProcess.running = true;
                    }
                }
            }
        }
    }

    Process {
        id: statusProcess
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => PlaybackEngine.handlePlayerStatus(win, data, listenAlongSeekSafetyTimer, sessionFileView)
        }
    }
    // dev frame probe (IPC nutsty startFrameProbe / frameProbeResult); off unless asked
    FrameAnimation {
        id: frameProbe
        property var times: []
        running: false
        onTriggered: if (times.length < 4000) times.push(frameTime * 1000)
    }

    // Windows media session (headset buttons, media keys); Linux gets these over MPRIS (nutsty-tray)
    readonly property var mediaSessionInfo: {
        var t = win.currentTrack;
        if (!t) return ["", "", "", "stopped"];
        return [t.title || t.name || "", t.artist || "", win.getTrackCoverUrl(t), win.isPlaying ? "playing" : "paused"];
    }
    onMediaSessionInfoChanged: {
        if (win.isWindowsPlatform && typeof __NutstyBridge !== "undefined" && __NutstyBridge && __NutstyBridge.updateMediaSession)
            __NutstyBridge.updateMediaSession(mediaSessionInfo[0], mediaSessionInfo[1], mediaSessionInfo[2], mediaSessionInfo[3]);
    }
    Connections {
        target: (win.isWindowsPlatform && typeof __NutstyBridge !== "undefined") ? __NutstyBridge : null
        ignoreUnknownSignals: true
        function onMediaCommand(cmd) {
            if (cmd === "next") win.playNext();
            else if (cmd === "previous") win.playPrev();
            else if ((cmd === "play" && !win.isPlaying) || (cmd === "pause" && win.isPlaying)) win.togglePlay();
        }
    }
    } // end win (FloatingWindow)

    IpcHandler {
        target: "nutsty"
        function openWhatsNew() { frostifyIpc.openWhatsNew(); }
        function openWindow() { frostifyIpc.openWindow(); }
        function openMixtape() { frostifyIpc.openWindow(); win.openMixtapeShelf(); }
        function closeMixtape() { if (mixtapeViewLoader.item) mixtapeViewLoader.item.close(); }
        function closeWindow() { frostifyIpc.closeWindow(); }
        function toggle() { frostifyIpc.toggle(); }
        function toggleDetails() { frostifyIpc.toggleDetails(); }
        function openArtwork() { frostifyIpc.openArtwork(); }
        function scrollArtworkDown() { frostifyIpc.scrollArtworkDown(); }
        function dislikeCurrentTrack() { frostifyIpc.dislikeCurrentTrack(); }
        function openSettings() { frostifyIpc.openSettings(); }
        function openSettingsLyrics() { frostifyIpc.openSettingsLyrics(); }
        function openSpotifyImport() { frostifyIpc.openSpotifyImport(); }
        function cancelSpotifyImport() { frostifyIpc.cancelSpotifyImport(); }
        function closeSpotifyImport() { frostifyIpc.closeSpotifyImport(); }
        function testSpotifyImporting(title: string, track: string, percent: int) { frostifyIpc.testSpotifyImporting(title, track, percent); }
        function testSpotifyGunshot(track: string) { frostifyIpc.testSpotifyGunshot(track); }
        function testSpotifyPreview(title: string, trackCount: int, image: string) { frostifyIpc.testSpotifyPreview(title, trackCount, image); }
        function testSpotifyCompleted(title: string, trackCount: int, image: string) { frostifyIpc.testSpotifyCompleted(title, trackCount, image); }
        function testPlayCustomPlaylist() { frostifyIpc.testPlayCustomPlaylist(); }
        function setNowPlayingTab(tab: string) { frostifyIpc.setNowPlayingTab(tab); }
        function setMochyTab(tab: string) { frostifyIpc.setMochyTab(tab); }
        function toggleUpNextTuner() { frostifyIpc.toggleUpNextTuner(); }
        function toggleCoverTuner() { frostifyIpc.toggleCoverTuner(); }
        function setUpNextTilt(on: bool) { frostifyIpc.setUpNextTilt(on); }
        function expandSpotifySettings() { frostifyIpc.expandSpotifySettings(); }
        function testSpotifyConnected(spdc: string) { frostifyIpc.testSpotifyConnected(spdc); }
        function testSpotifyDisconnected() { frostifyIpc.testSpotifyDisconnected(); }
        function testSpotifyLogout() { frostifyIpc.testSpotifyLogout(); }
        function testSpotifyInput(t: string) { frostifyIpc.testSpotifyInput(t); }
        function testSpotifyValidate(t: string) { frostifyIpc.testSpotifyValidate(t); }
        function openLyricsSettings() { frostifyIpc.openLyricsSettings(); }
        function closeSettings() { frostifyIpc.closeSettings(); }
        function toggleStreamingQualityMenu() { frostifyIpc.toggleStreamingQualityMenu(); }
        function toggleDownloadQualityMenu() { frostifyIpc.toggleDownloadQualityMenu(); }
        function toggleCanvasPrefMenu() { frostifyIpc.toggleCanvasPrefMenu(); }
        function toggleLyricsSourceMenu() { frostifyIpc.toggleLyricsSourceMenu(); }
        function showLibrary() { frostifyIpc.showLibrary(); }
        function showHome() { frostifyIpc.showHome(); }
        function selectMood(title: string, params: string) { frostifyIpc.selectMood(title, params); }
        function openContextMenuForTest(isQueue: bool, forceLocal: bool) { frostifyIpc.openContextMenuForTest(isQueue, forceLocal); }
        function openLyricsSourceMenuForTest() { frostifyIpc.openLyricsSourceMenuForTest(); }
        function closeContextMenu() { frostifyIpc.closeContextMenu(); }
        function openArtist(artistNameOrId: string) { frostifyIpc.openArtist(artistNameOrId); }
        function openAlbum(browseId: string) { frostifyIpc.openAlbum(browseId); }
        function openPlaylist(pid: string, title: string) { frostifyIpc.openPlaylist(pid, title); }
        function setSortByInAlbum(s: string) { frostifyIpc.setSortByInAlbum(s); }
        function goBackFromArtist() { frostifyIpc.goBackFromArtist(); }
        function playTrackByIndex(idx: int) { frostifyIpc.playTrackByIndex(idx); }
        function playBrowsingTrack(idx: int) { frostifyIpc.playBrowsingTrack(idx); }
        function playTrackObj(title: string, artist: string, image: string, path: string) { frostifyIpc.playTrackObj(title, artist, image, path); }
        function switchNowPlayingTab(tab: string) { frostifyIpc.switchNowPlayingTab(tab); }
        function selectNowPlayingMood(index: int) { frostifyIpc.selectNowPlayingMood(index); }
        function testSelectMode() { frostifyIpc.testSelectMode(); }
        function setDownloadsSubTab(tab: string) { frostifyIpc.setDownloadsSubTab(tab); }
        function setSortBy(s: string) { frostifyIpc.setSortBy(s); }
        function toggleSortPopover() { frostifyIpc.toggleSortPopover(); }
        function toggleMaximize() { frostifyIpc.toggleMaximize(); }
        function togglePlay() { frostifyIpc.togglePlay(); }
        function playNext() { frostifyIpc.playNext(); }
        function playPrev() { frostifyIpc.playPrev(); }
        function typeSearch(q: string) { frostifyIpc.typeSearch(q); }
        // notch search: open it with a query and source ("" leaves them), or close it
        function notchSearch(q: string, source: string) {
            win.visible = true;
            if (source) topHeader.notchSearchCtl.source = source;
            topHeader.openNotchSearch();
            if (q) topHeader.notchSearchCtl.query = q;
        }
        function closeNotchSearch() { topHeader.closeNotchSearch(); }
        function notchSourceMenu(open: bool) { topHeader.sourceMenuOpen = open; }
        function setNotchBass(on: bool) { win.notchBassEnabled = on; }
        function setGachaMode(mode: string) { if (["off", "sometimes", "always"].indexOf(mode) >= 0) win.gachaMode = mode; }
        // dev: the notch's "beat comes back" moment now (it needs a song playing with its bass measured)
        function testNotchDrop() { topHeader.testNotchDrop(); }
        // dev: show a friend's peek (kind "song" or "note") from the first friend in the feed
        function friendPeek(kind: string, index: int) {
            var list = win.friendsNotes || [];
            var f = list[Math.max(0, Math.min(list.length - 1, index))];
            if (!f) return;
            var p = { kind: kind, key: FriendPeek.keyOf(f), who: f.user_name || f.name || "", face: f.avatar || "",
                      note: kind === "note" ? (f.note_text || "một bài nữa thôi rồi ngủ, hứa đó") : "",
                      title: (f.now_playing && f.now_playing.title) || "Dù Cho Mai Về Sau", artist: (f.now_playing && f.now_playing.artist) || "buitruonglinh",
                      cover: (f.now_playing && (f.now_playing.cover || f.now_playing.image)) || (win.currentTrack ? win.getTrackCoverUrl(win.currentTrack) : ""), friend: f };
            topHeader.pushFriendPeek(p);
        }
        // dev: frame pacing while something animates. startFrameProbe, do it, then frameProbeResult
        // (measure with the window on screen: niri hands a hidden window about one frame a second)
        function startFrameProbe() { frameProbe.times = []; frameProbe.running = true; }
        function frameProbeResult(): string {
            frameProbe.running = false;
            var t = frameProbe.times.slice().sort(function(a, b) { return a - b; });
            if (!t.length) return "no frames";
            var sum = 0; for (var i = 0; i < t.length; i++) sum += t[i];
            var over = t.filter(function(x) { return x > 25; }).length;
            // where the long frames fell (ms from the start), the first one is the render loop waking up
            var at = [], el = 0;
            for (var j = 0; j < frameProbe.times.length; j++) { el += frameProbe.times[j]; if (frameProbe.times[j] > 25) at.push(Math.round(el) + ":" + Math.round(frameProbe.times[j])); }
            return "frames " + t.length + " avg " + (sum / t.length).toFixed(1) + "ms p95 " + t[Math.floor(t.length * 0.95)].toFixed(1)
                 + "ms max " + t[t.length - 1].toFixed(1) + "ms over25ms " + over + " [" + at.join(" ") + "]";
        }
        function submitSearch(q: string) { frostifyIpc.submitSearch(q); }
        function switchSearchTab(tab: string) { frostifyIpc.switchSearchTab(tab); }
        function toggleSleepTimer() { frostifyIpc.toggleSleepTimer(); }
        function openPostNoteModal() { frostifyIpc.openPostNoteModal(); }
        function closePostNoteModal() { frostifyIpc.closePostNoteModal(); }
        function openUserNoteDetail() { frostifyIpc.openUserNoteDetail(); }
        function closeUserNoteDetail() { frostifyIpc.closeUserNoteDetail(); }
        function openFriendNote(idx: int) { frostifyIpc.openFriendNote(idx); }
        function closeFriendNote() { frostifyIpc.closeFriendNote(); }
        function testListenAlong() { frostifyIpc.testListenAlong(); }
        function testListenAlongFriend(emailOrName: string) { frostifyIpc.testListenAlongFriend(emailOrName); }
        function testExitListenAlong() { frostifyIpc.testExitListenAlong(); }
        function testPlayUserNote() { frostifyIpc.testPlayUserNote(); }
        function testPlayFriendNote() { frostifyIpc.testPlayFriendNote(); }
        function testSeekAudio(sec: real) { frostifyIpc.testSeekAudio(sec); }
        function testSendChatMessage(text: string) { frostifyIpc.testSendChatMessage(text); }
        function testSuggestTrack(title: string, artist: string, videoId: string) { frostifyIpc.testSuggestTrack(title, artist, videoId); }
        function openPlaylistByIndex(idx: int) { frostifyIpc.openPlaylistByIndex(idx); }
        function openPlaylistSearchModal() { frostifyIpc.openPlaylistSearchModal(); }
        function testPlaylistSearch(query: string) { frostifyIpc.testPlaylistSearch(query); }
        function testPreviewPlaylistModalTrack(index: int) { frostifyIpc.testPreviewPlaylistModalTrack(index); }
        function testAddPlaylistModalTrack(index: int) { frostifyIpc.testAddPlaylistModalTrack(index); }
        function closePlaylistSearchModal() { frostifyIpc.closePlaylistSearchModal(); }
        function toggleLike() { frostifyIpc.toggleLike(); }
        function toggleVolumePopup() { frostifyIpc.toggleVolumePopup(); }
        function toggleMochyPanel() { frostifyIpc.toggleMochyPanel(); }
        function setMochyPanelStyle(s: int) { frostifyIpc.setMochyPanelStyle(s); }
        function toggleMoodIsland() { frostifyIpc.toggleMoodIsland(); }
    }

    IpcHandler {
        id: frostifyIpc
        target: "frostify"
        function testShufflePlay() { mainGrid.shufflePlayRequested(); }
        // Notch activity check: a toast, or the peek of the playing track, grown out of the center notch
        function notchToast(msg: string, kind: string) { win.showToast(msg, kind); }
        function closeNowPlaying() { win.isNowPlayingOpen = false; }
        function setView(v: string) { win.currentView = v; }
        function openSettingsTab(tab: int) { frostifyIpc.openSettings(); settingsModal.currentTab = tab; }
        // Listen Along chat check: a message lands in the bell like one from a friend would
        function testChatMessage(from: string, text: string) { if (!topHeader.notchChat(from, "", text)) floatingChatContainer.spawnBubble(from, "", text); win.notificationStore.addChat(from, "", text); win.osNotify("chat", from, text); }
        // System notification click check: what a click on a friend-event notification does
        function testOpenFromNotification() { win.openFromNotification(); }
        // Same, with the sender's avatar (a web address or a local file)
        function testNotifyAvatar(from: string, text: string, avatar: string) { win.osNotify("chat", from, text, avatar); }
        // your own message in the notch, without sending it anywhere
        function testMyChat(text: string) { topHeader.notchChat(topHeader.userName, topHeader.userAvatar, text, true); }
        // a pretend friend perched on the notch while not listening along ("" clears it)
        function testPerch(names: string) { win.testPerchPeers = names ? names.split(",").map(function (n) { return { name: n, email: n }; }) : []; }
        // a pretend guest joining for real (goes through the same path as a "join" event)
        function testJoin(name: string) { win.ensureCoListenerRegistered({ from_email: name, from_name: name, event: "join" }, false); }
        function testLeaveAll() { win.activeCoListeners = []; win.activeCoListenersDetails = []; }
        function openNotifications() { topHeader.openNotifications(); }
        function idleGag(gag: string) { win.playIdleGag(gag); }
        function notchSuggest() { suggestTrackToast.showSuggestion("Test", "", win.currentTrack || { title: "Test track", artist: "Test artist", videoId: "dQw4w9WgXcQ" }); }
        function notchInvite() { listenInviteToast.showInvite({ sender_name: "Test", track: { title: "Test track", artist: "Test artist" } }, false); }
        function notchPeek() { var t = win.currentTrack; if (t) topHeader.pushTrackPeek("ipc" + Date.now(), t.title || t.name || "", t.artist || "", win.getTrackCoverUrl(t) || ""); }
        // Bass pulse check: turn it on/off for this run (not saved) and read what the backdrop gets
        function setBassPulse(on: bool) { win.bassPulseEnabled = on; }
        function bassPulseState(): string {
            var slots = win.currentBassSlots;
            return JSON.stringify({ enabled: win.bassPulseEnabled, playing: win.isPlaying, liteMode: win.liteMode,
                                    key: PlaybackEngine.trackKeyOf(win.currentTrack), slots: slots ? slots.hit.length : 0,
                                    measuring: bassProc.running ? bassProc.forKey : "", cached: Object.keys(win.bassSlotsByKey),
                                    prefetch: win.bassPrefetchKey, t: win.currentTime, dur: win.totalDuration,
                                    pulse: songAtmosphereEffect.pulse, body: songAtmosphereEffect.body, scale: songAtmosphereEffect.children.length ? 1 + songAtmosphereEffect.pulseZoom * songAtmosphereEffect.pulse + songAtmosphereEffect.bodyZoom * songAtmosphereEffect.body : 1 });
        }
        // Preview the AutoMix card without waiting for a track end: "upcoming" | "active" | "clear"
        function testAutoMixCard(phase: string): string {
            // Nothing queued: show the card with two library tracks (nothing starts playing)
            if (!win.currentTrack && phase !== "clear") {
                var lib = (win.allTracks || []).filter(t => t && (t.image || t.cover));
                if (lib.length >= 2) { win.currentTracks = lib.slice(0, 6); win.currentTrack = lib[0]; }
            }
            var list = win.currentTracks || [];
            var cur = win.currentTrack;
            var other = null;
            for (var i = 0; i < list.length; ++i) { if (!win.isSameTrack(list[i], cur)) { other = list[i]; break; } }
            if (!other) other = (win.allTracks || []).find(t => t && (t.image || t.cover) && !win.isSameTrack(t, cur)) || null;
            win.mixUpcoming = null;
            win.mixActive = null;
            if (!cur || !other || phase === "clear") return "queue=" + list.length + " cur=" + !!cur + " other=" + !!other;
            var key = t => PlaybackEngine.trackKeyOf(t);
            if (phase === "active") {
                win.mixActive = { from: other, to: cur, fromKey: key(other), toKey: key(cur), blendAtMs: Date.now() + 2500, durMs: 9000 };
            } else {
                win.mixUpcoming = { from: cur, to: other, fromKey: key(cur), toKey: key(other), fadeAtMs: Date.now() + 9000, durMs: 8000 };
            }
            return phase + " " + key(cur) + " -> " + key(other);
        }
        function toggleLike() { win.toggleLikeCurrentTrack(); }
        function toggleVolumePopup() { bottomPlayer.peekVolume(2500); }
        function toggleMochyPanel() {
            if (win.isNowPlayingOpen) win.isNowPlayingOpen = false;
            win.isMochySidePanelOpen = !win.isMochySidePanelOpen;
        }
        function setSidebarStyle(s: int) { if (s === 1 || s === 2) win.sidebarStyle = s; }
        function setMochyPanelStyle(s: int) {
            win.mochyPanelStyle = s;
            console.log("[MochyPanel] Style set to:", win.mochyPanelStyle);
        }
        function setMochyTab(tab: string) {
            win.mochyActiveTab = tab;
            win.isMochySidePanelOpen = true;
            if (win.isNowPlayingOpen) win.isNowPlayingOpen = false;
        }
        function setUpNextTilt(on: bool) {
            win.upNextTilt = on;
            win.saveSettings();
        }
        function toggleUpNextTuner() {
            win.upNextTunerOpen = !win.upNextTunerOpen;
            if (win.upNextTunerOpen) setMochyTab("queue");
        }
        function toggleCoverTuner() {
            win.coverTunerOpen = !win.coverTunerOpen;
            if (win.coverTunerOpen) setMochyTab("lyrics");
        }
        function toggleMoodIsland() {
            if (typeof topHeader !== "undefined" && topHeader) {
                topHeader.isMoodIslandExpanded = !topHeader.isMoodIslandExpanded;
            }
        }
        function togglePlayerBar() { bottomPlayer.barClicked(); }
        function openWhatsNew() {
            whatsNewModalLoader.ensure().openModal(win.updateReleaseNotes);
        }
        function closeWhatsNew() {
            if (whatsNewModalLoader.item) whatsNewModalLoader.item.closeModal();
        }
        function getAccentColorInfo() {
            console.log("[NutstyAccent]", "accentColor:", win.accentColor, "songAccentColor:", win.songAccentColor, "wallpaperAccentColor:", win.wallpaperAccentColor, "isPlaying:", win.isPlaying, "track:", win.currentTrack ? win.currentTrack.title : "null", "cover:", win.currentTrack ? win.currentTrack.image : "null");
        }

        function testPostNote(text: string) { win.postDailyNote(text, null); }
        function testInviteFriend(name: string): string {
            var f = (win.mergedFriendsList || []).find(x => [x.user_name, x.name, x.tag, x.user_email].some(v => v && String(v).toLowerCase() === name.toLowerCase()));
            return f ? String(win.sendListenInvite(f)) : "not found";
        }
        function testAcceptInvite(): string {
            if (!listenInviteToast.isShown) return "no invite";
            listenInviteToast.accept();
            return "accepted";
        }
        function getInviteToast(): string {
            return JSON.stringify({ shown: listenInviteToast.isShown, from: listenInviteToast.senderName, track: listenInviteToast.track ? listenInviteToast.track.title : null, leaves: listenInviteToast.leavesCurrentSession });
        }
        function testDeleteNote() { win.deleteMyNote(); }
        function getSocialState(): string {
            var f = win.listeningAlongFriend;
            return JSON.stringify({
                host: f ? (f.tag || f.user_email || f.user_name || "?") : null,
                coListeners: win.activeCoListeners || [],
                allowControl: win.allowCoListenerControl,
                guestCanControlHost: win.guestCanControlHost,
                track: win.currentTrack ? (win.currentTrack.title || "") : null,
                time: Math.round(win.currentTime),
                playing: win.isPlaying,
                myNote: win.myLatestNote ? (win.myLatestNote.note_text || "(track)") : null,
                friendNotes: (win.friendsNotes || []).map(function(n) { return (n.user_name || "?") + ":" + (n.note_text || "(track)"); })
            });
        }

        function testSendChatMessage(text: string) {
            win.sendChatMessage(text);
        }
        function testSuggestTrack(title: string, artist: string, videoId: string) {
            var trk = {
                title: title,
                artist: artist,
                videoId: videoId,
                id: videoId,
                path: "ytdl://" + videoId,
                image: "https://i.ytimg.com/vi/" + videoId + "/hqdefault.jpg"
            };
            win.suggestTrackToHost(trk);
        }
        function testPlayUserNote() {
            var noteModal = userNoteDetailModalLoader.item;
            if (noteModal && noteModal.attachedTrack) {
                noteModal.playTrackRequested(noteModal.attachedTrack);
            }
        }
        function testPlayFriendNote() {
            var storyModal = friendStoryModalLoader.item;
            if (storyModal && storyModal.attachedTrack) {
                storyModal.playTrackRequested(storyModal.attachedTrack);
            }
        }
        function openUserNoteDetail() { userNoteDetailModalLoader.ensure().openModal(win.myLatestNote); }
        function closeUserNoteDetail() { if (userNoteDetailModalLoader.item) userNoteDetailModalLoader.item.closeModal(); }
        function openFriendNote(idx: int) { friendStoryModalLoader.ensure().openWithIndex(idx); }
        function closeFriendNote() { if (friendStoryModalLoader.item) friendStoryModalLoader.item.close(); }
        function openManageFriends() { manageFriendsModalLoader.ensure().openModal(); }
        function closeManageFriends() { if (manageFriendsModalLoader.item) manageFriendsModalLoader.item.closeModal(); }
        function testToggleEditProfile() {
            var friendsModal = manageFriendsModalLoader.ensure();
            friendsModal.isEditingProfile = !friendsModal.isEditingProfile;
        }
        function testSaveProfile(newName: string, newDisc: string) {
            win.updateUserProfile(newName, newDisc, function(ok, res) {
                if (ok && res && res.user) {
                    var friendsModal = manageFriendsModalLoader.item;
                    if (friendsModal) {
                        friendsModal.isEditingProfile = false;
                        friendsModal.currentUserName = res.user.username;
                        friendsModal.currentUserPin = res.user.discriminator;
                        friendsModal.currentUserTag = res.user.tag;
                    }
                }
            });
        }
        function testOpenNotifications() {
            win.fetchFriendsDataFast(function() {
                friendRequestsPopover.toggleAt(win.pendingFriendRequests, 600, 60);
            });
        }
        function testAcceptRequest(reqId: string, fromEmail: string) {
            win.respondFriendRequest(reqId, fromEmail, "accept");
        }
        function testCloseNotifications() {
            friendRequestsPopover.closePopover();
        }
        function testListenAlong() {
            if (win.friendsNotes && win.friendsNotes.length > 0) {
                var shira = win.friendsNotes.find(f => (f.user_email && f.user_email.indexOf("shiraori") !== -1) || (f.user_name && f.user_name.indexOf("Shiraori") !== -1));
                if (shira) {
                    win.startListeningAlong(shira);
                } else {
                    win.startListeningAlong(win.friendsNotes[0]);
                }
            }
        }
        function testListenAlongFriend(emailOrName: string) {
            if (win.friendsNotes && win.friendsNotes.length > 0) {
                var found = win.friendsNotes.find(f => (f.user_email && f.user_email.toLowerCase() === emailOrName.toLowerCase()) || (f.user_name && f.user_name.toLowerCase() === emailOrName.toLowerCase()));
                if (found) {
                    win.startListeningAlong(found);
                }
            }
        }
        function testExitListenAlong() {
            win.exitListeningAlong();
        }
        function testSeekAudio(sec: real) {
            win.seekAudio(sec);
        }
        function openPostNoteModal() { postNoteModal.openModal(); }
        function openPostNotePicker() { postNoteModal.openModal(); postNoteModal.isPickingTrack = true; }
        function testNoteSearch(query: string) {
            postNoteModal.openModal();
            postNoteModal.isPickingTrack = true;
            postNoteModal.trackSearchQuery = query;
            postNoteModal.performOnlineSearch();
        }
        function testPreviewNoteTrack(index: int) {
            if (postNoteModal.onlineSearchResults && postNoteModal.onlineSearchResults.length > index) {
                var trk = postNoteModal.onlineSearchResults[index];
                postNoteModal.previewTrackRequested(trk);
            }
        }
        function testSelectNoteTrack(index: int) {
            if (postNoteModal.onlineSearchResults && postNoteModal.onlineSearchResults.length > index) {
                var trk = postNoteModal.onlineSearchResults[index];
                postNoteModal.restoreAudioBeforePreviewRequested();
                postNoteModal.attachedTrack = trk;
                postNoteModal.isPickingTrack = false;
            }
        }
        function closePostNoteModal() { postNoteModal.visible = false; }
        function openPlaylistByIndex(idx: int) {
            win.visible = true;
            win.isNowPlayingOpen = false;
            win.showAmberolDetails = false;
            if (win.customPlaylists && win.customPlaylists.length > idx) {
                win.openCustomPlaylistDetail(win.customPlaylists[idx]);
            }
        }
        function openPlaylistSearchModal() {
            if (!win.selectedCustomPlaylist && win.customPlaylists && win.customPlaylists.length > 0) {
                playlistStore.select(win.customPlaylists[0].id, win.customPlaylists[0]);
            }
            if (win.selectedCustomPlaylist) {
                playlistTrackSearchModal.openModal(win.selectedCustomPlaylist);
            }
        }
        function testPlaylistSearch(query: string) {
            if (!win.selectedCustomPlaylist && win.customPlaylists && win.customPlaylists.length > 0) {
                playlistStore.select(win.customPlaylists[0].id, win.customPlaylists[0]);
            }
            if (win.selectedCustomPlaylist) {
                playlistTrackSearchModal.openModal(win.selectedCustomPlaylist);
            }
            playlistTrackSearchModal.trackSearchQuery = query;
            playlistTrackSearchModal.performOnlineSearch();
        }
        function testPreviewPlaylistModalTrack(index: int) {
            if (playlistTrackSearchModal.onlineSearchResults && playlistTrackSearchModal.onlineSearchResults.length > index) {
                var trk = playlistTrackSearchModal.onlineSearchResults[index];
                playlistTrackSearchModal.previewTrackRequested(trk);
            }
        }
        function testAddPlaylistModalTrack(index: int) {
            if (playlistTrackSearchModal.onlineSearchResults && playlistTrackSearchModal.onlineSearchResults.length > index) {
                var trk = playlistTrackSearchModal.onlineSearchResults[index];
                if (win.selectedCustomPlaylist) {
                    var plId = win.selectedCustomPlaylist.id || win.selectedCustomPlaylist.playlistId;
                    win.addTrackToCustomPlaylist(plId, trk);
                }
            }
        }
        function closePlaylistSearchModal() { playlistTrackSearchModal.closeModal(); }
        function toggleSleepTimer() {
            if (win.isNowPlayingOpen && ytNowPlayingView.activeTab === "sleep") {
                ytNowPlayingView.activeTab = "artwork";
                return;
            }
            ytNowPlayingView.activeTab = "sleep";
            win.isNowPlayingOpen = true;
        }
        // fade: "none" | "final" | "entire"
        function startSleepTimerFor(seconds: int, fade: string) {
            win.startSleepTimer(seconds, "duration", fade);
        }
        function cancelSleepTimer() {
            win.cancelSleepTimer();
        }
        // shows the notch's Hi-Res readout on every song (look only; playback is unchanged)
        // the gacha: the invite right now, or a roll straight away
        function gachaInvite() { win.inviteGacha(true); }
        function testGacha() { win.rollGacha(); }
        function testHiRes(on: bool) {
            topHeader.hiResPreview = on;
        }
        // puts `count` library songs from `from` in Sắp phát as if a playlist had been dropped on the notch
        function testDropMany(from: int, count: int) {
            var list = (win.allTracks || []).slice(from, from + count);
            win.commitUpNext(list, list.length > 0 ? win.getTrackCoverUrl(list[0]) : "", false, false, "Test");
        }
        // takes those songs back out again
        function testUndoDrop(from: int, count: int) {
            var keys = (win.allTracks || []).slice(from, from + count).map(t => PlaybackEngine.trackKeyOf(t));
            PlaybackEngine.removeUpNext(win, keys, true);
        }
        function playNext() { win.playNext(); }
        function playPrev() { win.playPrev(); }
        function toggleMaximize() {
            win.maximized = !win.maximized;
        }
        function openWindow() {
            win.visible = true;
            if (!statusProcess.running) {
                statusProcess.command = [win.appDir + "/bin/nutsty-bridge", "status"];
                statusProcess.running = true;
            }
            Qt.callLater(function() { if (ytNowPlayingView) ytNowPlayingView.updateActiveLyric(true); });
        }
        function closeWindow() {
            win.sendToBackground();
        }
        function toggle() {
            win.visible = !win.visible;
            if (win.visible) {
                if (!statusProcess.running) {
                    statusProcess.command = [win.appDir + "/bin/nutsty-bridge", "status"];
                    statusProcess.running = true;
                }
                Qt.callLater(function() { if (ytNowPlayingView) ytNowPlayingView.updateActiveLyric(true); });
            }
        }
        function toggleDetails() {
            win.isNowPlayingOpen = !win.isNowPlayingOpen;
        }
        function openArtwork() {
            win.visible = true;
            win.isNowPlayingOpen = true;
        }
        function scrollArtworkDown() {
        }
        function dislikeCurrentTrack() {
            win.handleDislikedTrack(win.currentTrack);
        }
        function openSettings() {
            win.visible = true;
            settingsModal.currentTab = 0;
            settingsModal.visible = true;
            if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && typeof __NutstyBridge.restoreWindow === "function") {
                __NutstyBridge.restoreWindow(win);
            }
        }
        function openSettingsLyrics() {
            win.visible = true;
            settingsModal.currentTab = 1;
            settingsModal.visible = true;
            if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && typeof __NutstyBridge.restoreWindow === "function") {
                __NutstyBridge.restoreWindow(win);
            }
        }
        function testUpdatePreview() {
            win.visible = true;
            win.hasAppUpdate = true;
            win.latestVersion = "v1.0.4.1";
            win.appVersion = "1.0.4.1";
            win.updateUrl = "https://github.com/trancongduyhieu/Nutsty/releases";
            settingsModal.currentTab = 0;
            settingsModal.visible = true;
            if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && typeof __NutstyBridge.restoreWindow === "function") {
                __NutstyBridge.restoreWindow(win);
            }
        }
        function openSpotifyImport() {
            win.visible = true;
            spotifyImportModal.openModal();
        }
        function cancelSpotifyImport() {
            spotifyImportModal.cancelImport();
        }
        function closeSpotifyImport() {
            spotifyImportModal.closeModal();
        }
        function testSpotifyImporting(title: string, track: string, percent: int) {
            if (spotifyImportModal.isImporting && spotifyImportModal.importPlaylistId !== "test_mock_playlist") return;
            win.visible = true;
            if (!spotifyImportModal.isImporting) {
                // Dev preview: open the actual transfer view without starting a backend import.
                spotifyImportModal.invalidatePreview();
                ++spotifyImportModal.transferGeneration;
                spotifyImportModal.modalOpen = true;
                spotifyImportModal.opacity = 1.0;
                spotifyImportModal.pendingResult = false;
                spotifyImportModal.importCompleted = false;
                spotifyImportModal.importedPlaylistId = "";
                spotifyImportModal.importPlaylistTitle = title || "Top Hits 2026";
                spotifyImportModal.importPlaylistId = "test_mock_playlist";
                spotifyImportModal.jobId = "";
                spotifyImportModal.importPlaylistCover = win.currentTrack ? win.getTrackCoverUrl(win.currentTrack) : "";
                spotifyImportModal.linkSource = "youtube";
                spotifyImportModal.importReadingGuest = false;
                spotifyImportModal.importUnmatched = 0;
                spotifyImportModal.importUnmatchedTitles = [];
                spotifyImportModal.importDirect = 0;
                spotifyImportModal.cancelPending = false;
                spotifyImportModal.cancelInFlight = false;
                spotifyImportModal.allPlaylistTracks = [
                    "Nơi Này Có Anh - Sơn Tùng M-TP",
                    "Chúng Ta Của Hiện Tại - Sơn Tùng M-TP",
                    "Âm Thầm Bên Em - Sơn Tùng M-TP",
                    "Chạy Ngay Đi - Sơn Tùng M-TP",
                    "Lạc Trôi - Sơn Tùng M-TP",
                    "Cơn Mưa Ngang Qua - Sơn Tùng M-TP",
                    "Hãy Trao Cho Anh - Sơn Tùng M-TP",
                    "Buông Đôi Tay Nhau Ra - Sơn Tùng M-TP",
                    "Khuôn Mặt Đáng Thương - Sơn Tùng M-TP",
                    "Em Của Ngày Hôm Qua - Sơn Tùng M-TP"
                ];
                spotifyImportModal.importTotal = spotifyImportModal.allPlaylistTracks.length;
                spotifyImportModal.importCurrent = 0;
                spotifyImportModal.importPercent = 0;
                spotifyImportModal.importCurrentTrack = "";
                spotifyImportModal.triggerCenterSlide();
                spotifyImportModal.isImporting = true;
            }
            spotifyImportModal.importPercent = Math.max(0, Math.min(100, percent));
            spotifyImportModal.importCurrent = Math.floor(spotifyImportModal.importTotal * spotifyImportModal.importPercent / 100);
            spotifyImportModal.importCurrentTrack = track || spotifyImportModal.allPlaylistTracks[Math.min(spotifyImportModal.importCurrent, spotifyImportModal.importTotal - 1)];
        }
        function testSpotifyGunshot(track: string) {
            spotifyImportModal.testGunshot(track);
        }
        function testSpotifyPreview(title: string, trackCount: int, image: string) {
            win.visible = true;
            spotifyImportModal.openModal();
            spotifyImportModal.resolvedPlaylist = {
                "title": title || "Cyberpunk Neon Mix",
                "trackCount": trackCount > 0 ? trackCount : 24,
                "image": image || ""
            };
        }
        function testSpotifyCompleted(title: string, trackCount: int, image: string) {
            if (spotifyImportModal.isImporting && spotifyImportModal.importPlaylistId !== "test_mock_playlist") return;
            win.visible = true;
            spotifyImportModal.openModal();
            spotifyImportModal.isImporting = false;
            spotifyImportModal.importCompleted = true;
            spotifyImportModal.importTotal = trackCount > 0 ? trackCount : 50;
            spotifyImportModal.importCurrent = spotifyImportModal.importTotal;
            spotifyImportModal.resolvedPlaylist = {
                "title": title || "Top Hits 2026",
                "trackCount": spotifyImportModal.importTotal,
                "image": image || ""
            };
        }
        function testPlayCustomPlaylist() {
            win.visible = true;
            win.isNowPlayingOpen = true;
            var testTracks = [
                { "videoId": "vid_titanic", "title": "My Heart Will Go On - Love Theme from \"Titanic\"", "artist": "Céline Dion", "image": "" },
                { "videoId": "vid_untold", "title": "แปลไม่ออก (Untold Answer)", "artist": "BILLKIN", "image": "" },
                { "videoId": "vid_shinunoga", "title": "Shinunoga E-Wa", "artist": "Fujii Kaze", "image": "" },
                { "videoId": "vid_justfriend", "title": "แค่เพื่อนมั้ง (Just Friend?)", "artist": "NANON", "image": "" }
            ];
            win.currentTracks = testTracks;
            win.currentTrack = testTracks[0];
            win.isPlaying = true;
            if (typeof ytNowPlayingView !== "undefined" && ytNowPlayingView) ytNowPlayingView.activeTab = "up_next";
        }
        function setNowPlayingTab(tab: string) {
            win.visible = true;
            win.isNowPlayingOpen = true;
            if (typeof ytNowPlayingView !== "undefined" && ytNowPlayingView) ytNowPlayingView.activeTab = tab || "up_next";
        }
        function expandSpotifySettings() {
            settingsModal.currentTab = 0;
            settingsModal.visible = true;
            settingsModal.spotifyExpanded = true;
        }
        function testSpotifyConnected(spdc: string) {
            win.spotifySpdc = spdc && spdc.length > 0 ? spdc : "AQD1234567890abcdef1234567890";
            settingsModal.spotifySpdc = win.spotifySpdc;
            settingsModal.currentTab = 0;
            settingsModal.visible = true;
            settingsModal.spotifyExpanded = true;
        }
        function testSpotifyDisconnected() {
            win.spotifySpdc = "";
            settingsModal.currentTab = 0;
            settingsModal.visible = true;
            settingsModal.spotifyExpanded = true;
            settingsModal.manualSpotifyExpanded = true;
        }
        function testSpotifyLogout() {
            settingsModal.saveSpotifySpdcRequested("");
            settingsModal.spotifySpdc = "";
            win.spotifySpdc = "";
            settingsModal.currentTab = 0;
            settingsModal.visible = true;
            settingsModal.spotifyExpanded = true;
            settingsModal.manualSpotifyExpanded = true;
        }
        function testSpotifyInput(t: string) {
            win.spotifySpdc = "";
            settingsModal.currentTab = 0;
            settingsModal.visible = true;
            settingsModal.spotifyExpanded = true;
            settingsModal.manualSpotifyExpanded = true;
            settingsModal.testSpotifyInput(t);
        }
        function testSpotifyValidate(t: string) {
            testSpotifyInput(t);
            settingsModal.validateAndSaveSpotifyCookie(t);
        }
        function openLyricsSettings() {
            settingsModal.visible = true;
            settingsModal.currentTab = 1;
        }
        function closeSettings() {
            settingsModal.visible = false;
        }
        function toggleStreamingQualityMenu() {
            win.visible = true;
            settingsModal.visible = true;
            settingsModal.currentTab = 0;
            settingsModal.toggleStreamingQualityMenu();
        }
        function toggleDownloadQualityMenu() {
            win.visible = true;
            settingsModal.visible = true;
            settingsModal.currentTab = 0;
            settingsModal.toggleDownloadQualityMenu();
        }
        function toggleCanvasPrefMenu() {
            win.visible = true;
            settingsModal.visible = true;
            settingsModal.currentTab = 0;
            settingsModal.scrollSettings(500);
            settingsModal.toggleCanvasPrefMenu();
        }
        function toggleLyricsSourceMenu() {
            win.visible = true;
            settingsModal.visible = true;
            settingsModal.currentTab = 1;
            settingsModal.toggleLyricsSourceMenu();
        }
        function showLibrary() {
            win.isNowPlayingOpen = false;
            win.showAmberolDetails = false;
            if (downloadPopoverLoader.item && downloadPopoverLoader.item.isOpen) downloadPopoverLoader.item.close();
            win.currentView = "library";
            libLoader.reload();
            win.browsingTracks = win.allTracks;
            mainGrid.downloadsSubTab = win.lastLibrarySubTab || "playlists";
            mainGrid.sectionTitle = "Downloads";
        }
        function showHome() {
            win.isNowPlayingOpen = false;
            win.showAmberolDetails = false;
            win.currentView = "home";
            homeView.scrollToTop();
        }
        function selectMood(title: string, params: string) {
            win.selectMood(title, params);
        }
        function openContextMenuForTest(isQueue: bool, forceLocal: bool) {
            var trk = null;
            if (forceLocal && win.allTracks && win.allTracks.length > 0) {
                trk = win.allTracks[0];
            } else {
                trk = win.currentTrack || (win.homeQuickPicks && win.homeQuickPicks.length > 0 ? win.homeQuickPicks[0] : null) || (win.allTracks && win.allTracks.length > 0 ? win.allTracks[0] : null);
            }
            if (trk) {
                trackContextMenu.openAt(trk, 600, 320, isQueue);
            }
        }
        function openLyricsSourceMenuForTest() {
            if (!win.currentTrack) return;
            trackContextMenu.openAt(win.currentTrack, 900, 260, false, true);
            trackContextMenu.isLyricsSourceSubmenuOpen = true;
        }
        function closeContextMenu() {
            trackContextMenu.closeMenu();
        }
        function openArtist(artistNameOrId: string) {
            win.visible = true;
            win.loadArtistDetails(artistNameOrId);
        }
        function openAlbum(browseId: string) {
            win.visible = true;
            win.isNowPlayingOpen = false;
            win.loadAlbumDetails(browseId);
        }
        function openPlaylist(pid: string, title: string) {
            win.visible = true;
            win.isNowPlayingOpen = false;
            win.loadPlaylistTracks({ id: pid, playlistId: pid, browseId: pid, title: title || "Playlist" });
        }
        function setSortByInAlbum(s: string) {
            mainGrid.sortBy = s;
        }
        function goBackFromArtist() {
            win.goBackFromArtist();
        }
        function playTrackByIndex(idx: int) {
            if (win.allTracks && idx >= 0 && idx < win.allTracks.length) {
                win.currentTracks = win.allTracks;
                win.playTrack(win.allTracks[idx]);
            }
        }
        function playBrowsingTrack(idx: int) {
            if (win.browsingTracks && idx >= 0 && idx < win.browsingTracks.length) {
                mainGrid.trackPlayRequested(win.browsingTracks[idx]);
            }
        }
        function togglePlay() {
            win.togglePlay();
        }
        function playTrackObj(title: string, artist: string, image: string, path: string) {
            var trk = {
                id: "yt_test",
                title: title,
                name: title,
                artist: artist,
                image: image,
                path: path,
                videoId: (path && path.startsWith("ytdl://")) ? path.replace("ytdl://", "") : ""
            };
            if (path && path.startsWith("ytdl://")) {
                win.playOnlineTrack(trk, false);
            } else {
                win.playTrack(trk);
            }
        }
        function switchNowPlayingTab(tab: string) {
            if (ytNowPlayingView) ytNowPlayingView.activeTab = tab;
        }
        function selectNowPlayingMood(index: int) {
            if (ytNowPlayingView) ytNowPlayingView.selectMoodChip(index);
        }
        function testSelectMode() {
            win.isNowPlayingOpen = false;
            win.currentView = "library";
            win.browsingTracks = win.allTracks;
            mainGrid.sectionTitle = "Downloads";
            mainGrid.isSelectionMode = true;
            if (win.allTracks && win.allTracks.length > 0) {
                mainGrid.selectedTrackPaths = [win.allTracks[0].path];
            }
        }
        function setDownloadsSubTab(tab: string) {
            win.isNowPlayingOpen = false;
            win.currentView = "library";
            mainGrid.sectionTitle = "Downloads";
            mainGrid.downloadsSubTab = tab;
        }
        function setSortBy(s: string) {
            win.isNowPlayingOpen = false;
            win.currentView = "library";
            mainGrid.sectionTitle = "Downloads";
            mainGrid.sortBy = s;
        }
        function toggleSortPopover() {
            mainGrid.toggleSortPopover();
        }
        function typeSearch(q: string) {
            win.visible = true;
            win.isNowPlayingOpen = false;
            win.currentView = "search";
            win.searchViewMode = "suggestions";
            if (searchView) {
                searchView.setSearchInput(q);
                searchView.focusInput();
            }
            win.fetchSearchSuggestions(q);
        }
        function submitSearch(q: string) {
            win.visible = true;
            win.isNowPlayingOpen = false;
            win.currentView = "search";
            if (searchView) {
                searchView.setSearchInput(q);
                searchView.viewMode = "results";
            }
            win.searchViewMode = "results";
            win.performYTSearch(q);
        }
        function switchSearchTab(tab: string) {
            if (searchView) searchView.activeTab = tab;
        }
    }

    // =========================================================================
    // Magical Harry Potter Desktop Lyrics Widget on Maid Skirt (Layer Bottom)
    // =========================================================================
    DesktopLyricsWidget {
        id: desktopLyrics
        visible: win.desktopLyricsEnabled
        activeLyrics: win.activeLyrics
        currentTime: win.lyricsTime
        isPlaying: win.isPlaying
        currentTrack: win.currentTrack
        enabled: win.desktopLyricsEnabled
        lyricsRomanizationEnabled: win.lyricsRomanizationEnabled
        kineticOptions: win.kineticOptions
        lyricsPreset: win.desktopLyricsPreset
        customX: win.desktopLyricsCustomX
        customY: win.desktopLyricsCustomY
        onPositionChanged: (newX, newY) => {
            win.desktopLyricsCustomX = newX;
            win.desktopLyricsCustomY = newY;
            var wpKey = win.getWallpaperKey(win.currentWallpaperPath);
            var updated = Object.assign({}, win.desktopLyricsWallpaperPositions || {});
            updated[wpKey] = { x: newX, y: newY };
            win.desktopLyricsWallpaperPositions = updated;
            win.saveSettings();
        }
        onPlayPauseRequested: win.togglePlay()
        onVolumeChangeRequested: (delta) => {
            var newVol = Math.max(0.0, Math.min(100.0, win.volume + delta));
            win.setVolume(newVol);
        }
    }

    // =========================================================================
    // Windows Taskbar Lyrics (Powered by native kamol1dn/spicy-taskbar TaskbarLyrics.exe)
    // Synchronized via high-speed WebSocket bridge to ws://localhost:9012/
    // =========================================================================
    Timer {
        id: taskbarLyricsPushTimer
        interval: 1000
        repeat: true
        running: Qt.platform.os === "windows" && win.taskbarLyricsEnabled && win.currentTrack !== null
        onTriggered: {
            if (typeof __NutstyBridge !== "undefined" && typeof __NutstyBridge.updateTaskbarPlayback === "function") {
                __NutstyBridge.updateTaskbarPlayback(win.isPlaying, win.currentTime, win.totalDuration, win.currentTrack, null);
            }
        }
    }
    Connections {
        target: win
        function onCurrentTrackChanged() {
            if (Qt.platform.os === "windows" && typeof __NutstyBridge !== "undefined" && typeof __NutstyBridge.updateTaskbarPlayback === "function") {
                __NutstyBridge.updateTaskbarPlayback(win.isPlaying, win.currentTime, win.totalDuration, win.currentTrack, null);
            }
        }
        function onIsPlayingChanged() {
            if (Qt.platform.os === "windows" && typeof __NutstyBridge !== "undefined" && typeof __NutstyBridge.updateTaskbarPlayback === "function") {
                __NutstyBridge.updateTaskbarPlayback(win.isPlaying, win.currentTime, win.totalDuration, win.currentTrack, null);
            }
        }
        function onActiveLyricsChanged() {
            if (Qt.platform.os === "windows" && typeof __NutstyBridge !== "undefined" && typeof __NutstyBridge.updateTaskbarLyrics === "function") {
                __NutstyBridge.updateTaskbarLyrics(win.activeLyrics);
            }
        }
    }

    // =========================================================================
    // Nutsty Desktop Music Mini Controller Widget (Layer Bottom)
    // Visible when Full Nutsty window is closed/minimized (!win.visible)
    // =========================================================================
    DesktopMusicWidget {
        id: desktopMusicWidget
        visible: false
        currentTrack: win.currentTrack
        nextTrack: win.nextTrack
        currentTime: win.currentTime
        duration: win.totalDuration
        isPlaying: win.isPlaying
        widgetX: win.widgetX
        widgetY: win.widgetY

        onPlayPauseClicked: win.togglePlay()
        onNextClicked: win.playNext()
        onPrevClicked: win.playPrev()
        onSeekRequested: (sec) => win.seekAudio(sec)
        onOpenFullAppRequested: {
            win.visible = true;
            if (typeof win.showNormal === "function") win.showNormal();
            if (typeof win.show === "function") win.show();
            if (typeof win.raise === "function") win.raise();
            if (typeof win.requestActivate === "function") win.requestActivate();
            if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && __NutstyBridge.restoreWindow) {
                __NutstyBridge.restoreWindow(win);
            }
            win.syncDesktopMusicWidget();
        }
        onHideWidgetRequested: win.widgetDismissed = true
        onQuitRequested: win.quitNutsty()
        onSavePositionRequested: (newX, newY) => {
            win.widgetX = newX;
            win.widgetY = newY;
            win.saveSettings();
        }
    }
} // end appScope

