import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell.Io
import "."

// Frameless editorial 24h music-note strip (Mochy DNA):
// - Pinned leading "+ Thêm bạn" dock (always 1 click away even at 100+ friends)
// - Proportional flush-fit width engine: active notes claim ~1.75x weight vs quiet friends (1.0x),
//   filling the horizontal bar cleanly edge-to-edge when few friends exist and smoothly switching
//   to virtualized horizontal ListView scrolling when crowded or when Mochy sidebar opens.
Item {
    id: root
    width: parent ? parent.width : 800
    height: 88
    implicitHeight: 88
    Layout.fillWidth: true
    Layout.preferredHeight: height

    property var friendsNotes: []
    property color accentColor: Theme.accent
    property var myLatestNote: null
    property var currentTrack: null
    property bool isPlaying: false
    property string userAvatar: ""
    property string userName: ""

    property color userTrackExtractedAccent: "transparent"
    property string lastExtractedUserTrackCover: ""
    property bool layoutReady: false
    readonly property bool liteMode: typeof win !== "undefined" && win && Boolean(win.liteMode)

    signal postNoteClicked()
    signal userNoteDetailClicked()
    signal addFriendClicked()
    signal openStoryRequested(var friendData, int index)
    signal playTrackRequested(var track)

    function openFriendNote(idx) {
        if (root.friendsNotes && idx >= 0 && idx < root.friendsNotes.length) {
            root.openStoryRequested(root.friendsNotes[idx], idx);
        }
    }

    function isSameAsLoadedTrack(trk) {
        if (!trk || !root.currentTrack) return false;
        var curId = String(root.currentTrack.videoId || root.currentTrack.id || "").replace(/^yt_/, "");
        var trkId = String(trk.videoId || trk.id || "").replace(/^yt_/, "");
        if (curId && trkId && curId === trkId) return true;
        var curPath = String(root.currentTrack.path || root.currentTrack.file_path || "");
        var trkPath = String(trk.path || trk.file_path || "");
        if (curPath && trkPath && curPath === trkPath) return true;
        var curTitle = String(root.currentTrack.title || root.currentTrack.name || "").trim().toLowerCase();
        var trkTitle = String(trk.title || trk.name || "").trim().toLowerCase();
        return curTitle.length > 0 && curTitle === trkTitle;
    }

    function playOrToggleTrack(trk) {
        if (!trk) return;
        if (isSameAsLoadedTrack(trk) && typeof win !== "undefined" && win && typeof win.togglePlay === "function") {
            win.togglePlay();
            return;
        }
        root.playTrackRequested(trk);
    }

    function resolveImageUrl(raw) {
        if (!raw) return "";
        var s = String(raw).trim();
        if (!s) return "";
        return (s.startsWith("/") && !s.startsWith("file://")) ? ("file://" + s) : s;
    }

    function resolveCoverUrl(trk) {
        if (!trk) return "";
        var cov = trk.cover || trk.image || trk.thumbnail || trk.artUrl || "";
        if (!cov && trk.videoId) cov = "https://i.ytimg.com/vi/" + trk.videoId + "/hqdefault.jpg";
        return resolveImageUrl(cov);
    }

    function parseNowPlaying(raw) {
        if (!raw) return null;
        if (typeof raw === "object") return raw;
        if (typeof raw === "string" && raw.trim().startsWith("{")) {
            try { return JSON.parse(raw); } catch (e) { return null; }
        }
        return null;
    }

    function validColor(c) {
        return c && String(c).trim() !== "" && String(c) !== "transparent" && String(c) !== "#00000000";
    }

    function escapeHtml(s) {
        return String(s || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    // Virtualized model: index 0 is always the current user's note (avoids Qt ListView negative-originX
    // header offset), followed by active-note friends, then online-listening friends, then online-idle
    // friends, then offline friends. Preserves `origIndex` for FriendStoryModal targeting.
    readonly property var sortedFriendEntries: {
        var src = root.friendsNotes || [];
        var withNotes = [];
        var idleListening = [];
        var idleOnline = [];
        var idleOffline = [];

        for (var i = 0; i < src.length; i++) {
            var item = src[i];
            if (!item) continue;
            var trk = item.track || null;
            var npObj = root.parseNowPlaying(item.now_playing);
            var cleanNote = String(item.note_text || "").replace(/[\r\n]+/g, " ").trim();
            var cleanTrack = (trk && (trk.title || trk.name || trk.id)) ? String(trk.title || trk.name || "").trim() : "";
            var hasNote = cleanNote.length > 0 || cleanTrack.length > 0;
            var isOnline = Boolean(item.is_online);
            var liveTitle = (npObj && (npObj.title || npObj.name)) ? String(npObj.title || npObj.name || "").trim() : "";
            var isListening = isOnline && liveTitle.length > 0 && npObj.is_playing !== false;
            var entry = {
                kind: hasNote ? "note" : "idle",
                raw: item,
                origIndex: i,
                hasNote: hasNote,
                online: isOnline,
                listening: isListening,
                liveTrackTitle: isListening ? liveTitle : "",
                cleanNote: cleanNote,
                cleanTrack: cleanTrack,
                trackObj: trk,
                trackArtist: trk ? String(trk.artist || "").trim() : "",
                displayName: item.user_name || item.name || I18n.tr("Bạn bè", "Friend"),
                avatarUrl: item.avatar_url || item.avatar || ""
            };
            if (hasNote) withNotes.push(entry);
            else if (isListening) idleListening.push(entry);
            else if (isOnline) idleOnline.push(entry);
            else idleOffline.push(entry);
        }

        var meHasNote = root.myLatestNote !== null;
        return [{ kind: "me", hasNote: meHasNote, online: false, listening: false, liveTrackTitle: "" }].concat(
            withNotes, idleListening, idleOnline, idleOffline
        );
    }

    // Proportional flush-fit width calculator keyed off the stable outer scrollContainer.width
    // (never depends on nav-arrow visibility -> zero binding loops).
    // Active notes claim ~1.75x weight over quiet friends (1.0x) so note authors always read
    // wider and richer while the strip expands edge-to-edge to match the cards below.
    readonly property int entrySpacing: 10
    readonly property var slotWidths: {
        var entries = root.sortedFriendEntries || [];
        var n = entries.length;
        if (n === 0) return [];

        var avail = Math.max(0, Math.floor(scrollContainer.width));
        var totalGaps = Math.max(0, n - 1) * root.entrySpacing;
        var usable = Math.max(0, avail - totalGaps);

        var specs = [];
        var sumMin = 0;
        for (var i = 0; i < n; i++) {
            var e = entries[i];
            var isRich = (e.kind === "note") || (e.kind === "me" && e.hasNote);
            var isEmptyMe = (e.kind === "me" && !e.hasNote);
            var spec = isRich
                ? { minW: 224, maxW: 348, weight: 1.75 }
                : (isEmptyMe
                    ? { minW: 188, maxW: 264, weight: 1.35 }
                    : { minW: 122, maxW: 196, weight: 1.0 });
            specs.push(spec);
            sumMin += spec.minW;
        }

        var widths = [];
        if (sumMin >= usable || avail <= 0) {
            for (var j = 0; j < n; j++) widths.push(specs[j].minW);
            return widths;
        }

        // Iterative water-filling: distribute surplus by weight, clamping at maxW so 1-2 items never over-stretch
        var clamped = [];
        var remain = usable - sumMin;
        for (var k = 0; k < n; k++) {
            widths.push(specs[k].minW);
            clamped.push(false);
        }

        for (var pass = 0; pass < 4 && remain > 0.5; pass++) {
            var wSum = 0;
            for (var m = 0; m < n; m++) {
                if (!clamped[m]) wSum += specs[m].weight;
            }
            if (wSum <= 0) break;

            var anyClamped = false;
            var nextRemain = remain;
            for (var p = 0; p < n; p++) {
                if (clamped[p]) continue;
                var share = remain * (specs[p].weight / wSum);
                var cap = specs[p].maxW - widths[p];
                if (share >= cap) {
                    widths[p] = specs[p].maxW;
                    clamped[p] = true;
                    nextRemain -= cap;
                    anyClamped = true;
                } else {
                    widths[p] += share;
                    nextRemain -= share;
                }
            }
            remain = nextRemain;
            if (!anyClamped) break;
        }

        // Floor to integer pixels so sum(widths) + gaps never exceeds avail by a fractional pixel
        for (var q = 0; q < n; q++) widths[q] = Math.floor(widths[q]);
        return widths;
    }

    function widthForIndex(idx, kind, hasNote) {
        var arr = root.slotWidths;
        if (arr && idx >= 0 && idx < arr.length) return arr[idx];
        return (kind === "note" || (kind === "me" && hasNote)) ? 224 : (kind === "me" ? 188 : 122);
    }

    Process {
        id: userTrackPaletteProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                if (!data || data.trim() === "") return;
                try {
                    var parsed = JSON.parse(data);
                    if (parsed && parsed.highlightColor) {
                        root.userTrackExtractedAccent = parsed.highlightColor;
                    }
                } catch (e) {}
            }
        }
    }

    readonly property var myEffectiveTrack: (root.myLatestNote && root.myLatestNote.track
        && (root.myLatestNote.track.title || root.myLatestNote.track.name || root.myLatestNote.track.id))
        ? root.myLatestNote.track : null

    function checkAndExtractUserTrackCover() {
        var trk = root.myEffectiveTrack;
        if (!trk) {
            userTrackExtractedAccent = "transparent";
            lastExtractedUserTrackCover = "";
            return;
        }
        if (validColor(trk.accent_color)) {
            userTrackExtractedAccent = trk.accent_color;
            return;
        }
        if (typeof win !== "undefined" && win.currentTrack && win.isSameTrack(trk, win.currentTrack)
                && win.songAccentColor && win.songAccentColor !== win.wallpaperAccentColor) {
            userTrackExtractedAccent = win.songAccentColor;
            return;
        }
        var cov = trk.cover || trk.image || trk.thumbnail || trk.artUrl || "";
        if (cov && typeof cov === "string" && cov.trim() !== "" && cov !== lastExtractedUserTrackCover) {
            lastExtractedUserTrackCover = cov;
            var appDir = (typeof win !== "undefined" && win.appDir)
                ? win.appDir
                : (Quickshell.env("NUTSTY_APP_DIR") || (Quickshell.env("HOME") + "/Applications/FrostifyLocal"));
            userTrackPaletteProc.running = false;
            userTrackPaletteProc.command = [appDir + "/bin/nutsty-bridge", "palette", cov];
            userTrackPaletteProc.running = true;
        }
    }

    onMyEffectiveTrackChanged: checkAndExtractUserTrackCover()
    Component.onCompleted: {
        checkAndExtractUserTrackCover();
        Qt.callLater(function() { root.layoutReady = true; });
    }

    readonly property color myNoteAccent: {
        var trk = root.myEffectiveTrack;
        if (trk && validColor(trk.accent_color)) return trk.accent_color;
        if (validColor(root.userTrackExtractedAccent)) return root.userTrackExtractedAccent;
        if (root.myLatestNote && validColor(root.myLatestNote.accent_color)) return root.myLatestNote.accent_color;
        var np = parseNowPlaying(root.myLatestNote ? root.myLatestNote.now_playing : null);
        if (np && validColor(np.accent_color)) return np.accent_color;
        if (typeof win !== "undefined" && win.currentTrack && win.songAccentColor && win.songAccentColor !== win.wallpaperAccentColor) {
            return win.songAccentColor;
        }
        return root.accentColor;
    }

    // Active-note / user editorial entry: fills its proportional slotWidth so long quotes and
    // song titles breathe naturally without awkward trailing voids.
    component PulseEntry: Item {
        id: entry
        property bool isMe: false
        property bool hasNote: false
        property bool online: false
        property bool listening: false
        property string liveTrackTitle: ""
        property string displayName: ""
        property string avatarUrl: ""
        property string avatarInitials: "U"
        property string noteText: ""
        property var trackObj: null
        property string trackTitle: ""
        property string trackArtist: ""
        property color noteAccent: root.accentColor
        property bool showLeadingDivider: false

        signal entryClicked()
        signal coverPlayClicked()

        readonly property bool hasTrack: trackTitle.length > 0
        readonly property string coverUrl: root.resolveCoverUrl(trackObj)
        readonly property bool trackOnly: hasNote && noteText.length === 0 && hasTrack
        readonly property real leadingOffset: showLeadingDivider ? 16 : 2
        readonly property real textColWidth: Math.max(88, width - leadingOffset - 52 - 14 - 8)

        height: friendsList.height

        Rectangle {
            visible: entry.showLeadingDivider
            x: 0
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 36
            color: Qt.rgba(1, 1, 1, 0.10)
        }

        HoverHandler { id: entryHover; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            onTapped: {
                if (stampHover.hovered) return;
                entry.entryClicked();
            }
        }

        Row {
            anchors.left: parent.left
            anchors.leftMargin: entry.leadingOffset
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14

            // Avatar (52x52) + two-tier jade presence ring + corner cover-art stamp (24x24)
            Item {
                id: avatarSlot
                width: 52
                height: 52
                anchors.verticalCenter: parent.verticalCenter

                // Soft ambient outer ring when friend is actively listening (Listen Along ready)
                Rectangle {
                    visible: !entry.isMe && entry.listening
                    anchors.fill: parent
                    anchors.margins: -3
                    radius: 29
                    color: "transparent"
                    border.width: 2
                    border.color: entryHover.hovered
                        ? Qt.rgba(63 / 255, 208 / 255, 146 / 255, 0.24)
                        : Qt.rgba(63 / 255, 208 / 255, 146 / 255, 0.14)
                    Behavior on border.color { ColorAnimation { duration: root.liteMode ? 1 : 150 } }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 26
                    color: "transparent"
                    border.width: (!entry.isMe && entry.online) ? 1.5 : 1
                    border.color: {
                        if (!entry.isMe && entry.listening) {
                            return entryHover.hovered ? "#62e3aa" : "#3fd092";
                        }
                        if (!entry.isMe && entry.online) {
                            return entryHover.hovered
                                ? Qt.rgba(63 / 255, 208 / 255, 146 / 255, 0.92)
                                : Qt.rgba(63 / 255, 208 / 255, 146 / 255, 0.72);
                        }
                        return entryHover.hovered
                            ? Qt.rgba(entry.noteAccent.r, entry.noteAccent.g, entry.noteAccent.b, 0.55)
                            : Qt.rgba(1, 1, 1, entry.hasNote ? 0.20 : 0.14);
                    }
                    Behavior on border.color { ColorAnimation { duration: root.liteMode ? 1 : 150 } }
                }

                RoundedImage {
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: 23
                    source: root.resolveImageUrl(entry.avatarUrl)
                    sourceSize: Qt.size(104, 104)
                    fillMode: Image.PreserveAspectCrop
                    initialsText: entry.avatarInitials
                    placeholderColor: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.18)
                    asynchronous: true
                    opacity: entry.hasNote || entryHover.hovered ? 1.0 : 0.82
                    scale: (!root.liteMode && entryHover.hovered) ? 1.03 : 1.0
                    Behavior on opacity { NumberAnimation { duration: root.liteMode ? 1 : 140 } }
                    Behavior on scale { NumberAnimation { duration: root.liteMode ? 1 : 180; easing.type: Easing.OutExpo } }
                }

                // Cover-art stamp pinned to bottom-right of avatar: shifts out on hover, clicks to play
                Item {
                    id: coverStamp
                    visible: entry.hasTrack
                    width: 24
                    height: 24
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.rightMargin: -3
                    anchors.bottomMargin: -2
                    z: 4
                    scale: (!root.liteMode && (entryHover.hovered || stampHover.hovered)) ? 1.08 : 1.0
                    transform: Translate {
                        x: (!root.liteMode && (entryHover.hovered || stampHover.hovered)) ? 2 : 0
                        y: (!root.liteMode && (entryHover.hovered || stampHover.hovered)) ? -2 : 0
                        Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutExpo } }
                        Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutExpo } }
                    }
                    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutExpo } }

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: "#0e1113"
                    }

                    RoundedImage {
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: 4
                        source: entry.coverUrl
                        sourceSize: Qt.size(48, 48)
                        fillMode: Image.PreserveAspectCrop
                        autoCropBlackBars: true
                        asynchronous: true
                        fallbackIcon: "../assets/icons/media-optical-audio-symbolic.svg"
                        fallbackIconSize: 11
                        fallbackIconColor: entry.noteAccent
                    }

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: 4
                        color: Qt.rgba(0, 0, 0, 0.56)
                        opacity: stampHover.hovered ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: root.liteMode ? 1 : 120 } }
                        AppIcon {
                            anchors.centerIn: parent
                            source: "../assets/icons/media-playback-start-symbolic.svg"
                            iconSize: 10
                            color: "#ffffff"
                        }
                    }

                    HoverHandler { id: stampHover; cursorShape: Qt.PointingHandCursor }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            mouse.accepted = true;
                            entry.coverPlayClicked();
                        }
                    }
                    ToolTip.visible: stampHover.hovered
                    ToolTip.delay: 320
                    ToolTip.text: I18n.tr("Phát nhanh", "Play track")
                }

                // Action '+' badge for current user when no cover stamp occupies the corner
                Rectangle {
                    visible: entry.isMe && !entry.hasTrack
                    width: 18
                    height: 18
                    radius: 9
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.rightMargin: -1
                    anchors.bottomMargin: -1
                    z: 4
                    color: root.accentColor
                    border.color: "#0e1113"
                    border.width: 2

                    AppIcon {
                        anchors.centerIn: parent
                        source: "../assets/icons/list-add-symbolic.svg"
                        iconSize: 9
                        color: "#14100a"
                    }
                }
            }

            // Editorial text stack floating directly over the wallpaper
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: entry.textColWidth
                spacing: 2

                Row {
                    id: nameRow
                    spacing: 6
                    visible: entry.hasNote || !entry.isMe

                    Text {
                        text: entry.displayName
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: entryHover.hovered ? Qt.rgba(1, 1, 1, 0.72) : Qt.rgba(1, 1, 1, 0.48)
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        width: Math.min(implicitWidth, entry.textColWidth)
                        Behavior on color { ColorAnimation { duration: root.liteMode ? 1 : 130 } }
                    }
                }

                Text {
                    id: noteDisplay
                    visible: entry.hasNote
                    width: parent.width
                    textFormat: entry.noteText.length > 0 ? Text.StyledText : Text.PlainText
                    text: entry.noteText.length > 0
                        ? ("<font color='#59ffffff'>\u201C</font>" + root.escapeHtml(entry.noteText) + "<font color='#59ffffff'>\u201D</font>")
                        : entry.trackTitle
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    lineHeight: 1.18
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: entryHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.92)
                    Behavior on color { ColorAnimation { duration: root.liteMode ? 1 : 130 } }
                }

                Text {
                    id: trackLine
                    visible: entry.hasNote && (entry.hasTrack && entry.noteText.length > 0 || (entry.trackOnly && entry.trackArtist.length > 0))
                    width: parent.width
                    textFormat: Text.PlainText
                    text: {
                        if (entry.trackOnly) return entry.trackArtist;
                        return entry.trackArtist.length > 0
                            ? (entry.trackTitle + " · " + entry.trackArtist)
                            : entry.trackTitle;
                    }
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: entry.trackOnly
                        ? Qt.rgba(1, 1, 1, 0.46)
                        : Qt.rgba(entry.noteAccent.r, entry.noteAccent.g, entry.noteAccent.b, 0.92)
                }

                Text {
                    visible: !entry.hasNote && entry.isMe
                    width: parent.width
                    text: I18n.tr("Viết ghi chú", "Write a note")
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    color: entryHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.76)
                    Behavior on color { ColorAnimation { duration: root.liteMode ? 1 : 130 } }
                }

                Text {
                    visible: !entry.hasNote && entry.isMe
                    width: parent.width
                    text: I18n.tr("Giữ trong 24 giờ", "Stays for 24h")
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    color: Qt.rgba(1, 1, 1, 0.38)
                }
            }
        }
    }

    // Horizontal slim slot for friends without a current note: two-tier jade presence ring
    // (subtle jade ring when online; brighter ring + soft halo + live track title when listening).
    component CompactIdleFriend: Item {
        id: idle
        property bool online: false
        property bool listening: false
        property string liveTrackTitle: ""
        property string displayName: ""
        property string avatarUrl: ""
        property string avatarInitials: "U"
        property color noteAccent: root.accentColor
        property bool showLeadingDivider: true

        signal entryClicked()

        readonly property real leadingOffset: showLeadingDivider ? 16 : 2
        readonly property real textColWidth: Math.max(54, width - leadingOffset - 42 - 11 - 6)

        height: friendsList.height

        Rectangle {
            visible: idle.showLeadingDivider
            x: 0
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 28
            color: Qt.rgba(1, 1, 1, 0.07)
        }

        HoverHandler { id: idleHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: idle.entryClicked() }

        ToolTip.visible: idleHover.hovered
        ToolTip.delay: 350
        ToolTip.text: {
            if (idle.listening && idle.liveTrackTitle.length > 0) {
                return idle.displayName + " · " + I18n.tr("Đang nghe: ", "Listening: ") + idle.liveTrackTitle;
            }
            return idle.online
                ? (idle.displayName + " · " + I18n.tr("Đang hoạt động", "Online"))
                : idle.displayName;
        }

        Row {
            anchors.left: parent.left
            anchors.leftMargin: idle.leadingOffset
            anchors.verticalCenter: parent.verticalCenter
            spacing: 11

            Item {
                width: 42
                height: 42
                anchors.verticalCenter: parent.verticalCenter

                // Soft ambient ring when actively listening (signals Listen Along availability)
                Rectangle {
                    visible: idle.listening
                    anchors.fill: parent
                    anchors.margins: -3
                    radius: 24
                    color: "transparent"
                    border.width: 2
                    border.color: idleHover.hovered
                        ? Qt.rgba(63 / 255, 208 / 255, 146 / 255, 0.24)
                        : Qt.rgba(63 / 255, 208 / 255, 146 / 255, 0.14)
                    Behavior on border.color { ColorAnimation { duration: root.liteMode ? 1 : 140 } }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 21
                    color: "transparent"
                    border.width: idle.online ? 1.5 : 1
                    border.color: {
                        if (idle.listening) return idleHover.hovered ? "#62e3aa" : "#3fd092";
                        if (idle.online) {
                            return idleHover.hovered
                                ? Qt.rgba(63 / 255, 208 / 255, 146 / 255, 0.92)
                                : Qt.rgba(63 / 255, 208 / 255, 146 / 255, 0.72);
                        }
                        return idleHover.hovered
                            ? Qt.rgba(idle.noteAccent.r, idle.noteAccent.g, idle.noteAccent.b, 0.50)
                            : Qt.rgba(1, 1, 1, 0.13);
                    }
                    Behavior on border.color { ColorAnimation { duration: root.liteMode ? 1 : 140 } }
                }

                RoundedImage {
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: 18
                    source: root.resolveImageUrl(idle.avatarUrl)
                    sourceSize: Qt.size(84, 84)
                    fillMode: Image.PreserveAspectCrop
                    initialsText: idle.avatarInitials
                    placeholderColor: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.16)
                    asynchronous: true
                    opacity: idle.online || idleHover.hovered ? 0.96 : 0.72
                    scale: (!root.liteMode && idleHover.hovered) ? 1.03 : 1.0
                    Behavior on opacity { NumberAnimation { duration: root.liteMode ? 1 : 140 } }
                    Behavior on scale { NumberAnimation { duration: root.liteMode ? 1 : 160; easing.type: Easing.OutExpo } }
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: idle.textColWidth
                spacing: 2

                Text {
                    width: parent.width
                    text: idle.displayName
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: idleHover.hovered
                        ? "#ffffff"
                        : Qt.rgba(1, 1, 1, idle.online ? 0.84 : 0.54)
                    Behavior on color { ColorAnimation { duration: root.liteMode ? 1 : 130 } }
                }

                // Tier 2: Actively listening — static 3-bar audio mark + live playing track title
                Row {
                    visible: idle.listening && idle.liveTrackTitle.length > 0
                    width: parent.width
                    spacing: 5

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1.5
                        height: 8

                        Rectangle { width: 2; height: 5; radius: 1; anchors.bottom: parent.bottom; color: "#3fd092" }
                        Rectangle { width: 2; height: 8; radius: 1; anchors.bottom: parent.bottom; color: "#3fd092" }
                        Rectangle { width: 2; height: 4; radius: 1; anchors.bottom: parent.bottom; color: "#3fd092" }
                    }

                    Text {
                        width: Math.max(20, parent.width - 14)
                        text: idle.liveTrackTitle
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        color: "#3fd092"
                    }
                }

                // Tier 1: Online idle (no active track)
                Text {
                    visible: idle.online && !(idle.listening && idle.liveTrackTitle.length > 0)
                    width: parent.width
                    text: I18n.tr("Trực tuyến", "Online")
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: Qt.rgba(63 / 255, 208 / 255, 146 / 255, 0.78)
                }
            }
        }
    }

    // PINNED LEADING DOCK (Option 3): "+ Thêm bạn" stays permanently reachable at O(1) on the
    // left edge regardless of whether you have 4 or 500 friends.
    Item {
        id: pinnedAddDock
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 74
        z: 12

        HoverHandler { id: addHover; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            id: addTap
            onTapped: root.addFriendClicked()
        }

        ToolTip.visible: addHover.hovered
        ToolTip.delay: 320
        ToolTip.text: I18n.tr("Thêm bạn mới", "Add a friend")

        Column {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 58
            spacing: 5

            Rectangle {
                width: 46
                height: 46
                radius: 23
                anchors.horizontalCenter: parent.horizontalCenter
                color: addHover.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.12) : "transparent"
                border.width: 1
                border.color: addHover.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55) : Qt.rgba(1, 1, 1, 0.16)
                scale: (!root.liteMode && addTap.pressed) ? 0.94 : 1.0
                Behavior on color { ColorAnimation { duration: root.liteMode ? 1 : 140 } }
                Behavior on border.color { ColorAnimation { duration: root.liteMode ? 1 : 140 } }
                Behavior on scale { NumberAnimation { duration: root.liteMode ? 1 : 90; easing.type: Easing.OutCubic } }

                AppIcon {
                    anchors.centerIn: parent
                    source: "../assets/icons/list-add-symbolic.svg"
                    iconSize: 16
                    color: addHover.hovered ? root.accentColor : Qt.rgba(1, 1, 1, 0.74)
                    rotation: (!root.liteMode && addHover.hovered) ? 90 : 0
                    Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutExpo } }
                }
            }

            Text {
                width: 58
                horizontalAlignment: Text.AlignHCenter
                text: I18n.tr("Thêm bạn", "Add")
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.weight: Font.Medium
                elide: Text.ElideRight
                color: addHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.52)
                Behavior on color { ColorAnimation { duration: root.liteMode ? 1 : 130 } }
            }
        }

        // Crisp 1px vertical hairline separating pinned action from the scrollable people strip
        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 2
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 36
            color: Qt.rgba(1, 1, 1, 0.10)
        }
    }

    // Stable scroll viewport to the right of pinnedAddDock (width drives proportional flush-fit math)
    Item {
        id: scrollContainer
        anchors.left: pinnedAddDock.right
        anchors.leftMargin: 10
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom

        readonly property real minScrollX: friendsList.originX
        readonly property real maxScrollX: friendsList.originX + Math.max(0, friendsList.contentWidth - scrollContainer.width)
        readonly property bool overflows: friendsList.contentWidth > scrollContainer.width + 2

        NavArrowButton {
            id: leftNavBtn
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            z: 10
            direction: "left"
            accentColor: root.accentColor
            visible: scrollContainer.overflows && (friendsList.contentX - scrollContainer.minScrollX) > 8
            canScroll: friendsList.contentX > scrollContainer.minScrollX + 1
            onClicked: {
                var targetX = Math.max(scrollContainer.minScrollX, friendsList.contentX - 260);
                scrollAnim.to = targetX;
                scrollAnim.restart();
            }
        }

        NavArrowButton {
            id: rightNavBtn
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            z: 10
            direction: "right"
            accentColor: root.accentColor
            visible: scrollContainer.overflows && (scrollContainer.maxScrollX - friendsList.contentX) > 8
            canScroll: friendsList.contentX < scrollContainer.maxScrollX - 1
            onClicked: {
                var targetX = Math.min(scrollContainer.maxScrollX, friendsList.contentX + 260);
                scrollAnim.to = targetX;
                scrollAnim.restart();
            }
        }

        NumberAnimation {
            id: scrollAnim
            target: friendsList
            property: "contentX"
            duration: root.liteMode ? 1 : 220
            easing.type: Easing.OutCubic
        }

        // Virtualized horizontal ListView (cacheBuffer: 400) for 100+ friends smoothness.
        // Anchored flush to scrollContainer (nav arrows float over ScrollEdgeFade) so toggling
        // arrows never shifts content horizontally or triggers a width/contentWidth binding loop.
        ListView {
            id: friendsList
            anchors.fill: parent
            orientation: ListView.Horizontal
            spacing: root.entrySpacing
            cacheBuffer: 400
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: false
            model: root.sortedFriendEntries

            displaced: Transition {
                enabled: root.layoutReady && !root.liteMode
                NumberAnimation { property: "x"; duration: 240; easing.type: Easing.OutExpo }
            }

            WheelHandler {
                target: friendsList
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    if (!scrollContainer.overflows) return;
                    var delta = (event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x);
                    friendsList.contentX = Math.max(scrollContainer.minScrollX, Math.min(scrollContainer.maxScrollX, friendsList.contentX - delta * 1.2));
                }
            }

            DragHandler {
                target: null
                grabPermissions: PointerHandler.CanTakeOverFromItems | PointerHandler.CanTakeOverFromHandlersOfDifferentType
                property real startContentX: 0
                onActiveChanged: { if (active) startContentX = friendsList.contentX; }
                onTranslationChanged: {
                    if (active && scrollContainer.overflows) {
                        friendsList.contentX = Math.max(scrollContainer.minScrollX, Math.min(scrollContainer.maxScrollX, startContentX - translation.x));
                    }
                }
            }

            delegate: Item {
                id: friendSlot
                required property var modelData
                required property int index

                readonly property string entryKind: modelData ? (modelData.kind || "idle") : "idle"
                readonly property bool entryHasNote: Boolean(modelData && modelData.hasNote)
                readonly property var rawFriend: modelData ? modelData.raw : null
                readonly property var npObj: root.parseNowPlaying(rawFriend ? rawFriend.now_playing : null)
                readonly property color resolvedAccent: {
                    var trk = modelData ? modelData.trackObj : null;
                    if (trk && root.validColor(trk.accent_color)) return trk.accent_color;
                    if (rawFriend && root.validColor(rawFriend.accent_color)) return rawFriend.accent_color;
                    if (npObj && root.validColor(npObj.accent_color)) return npObj.accent_color;
                    return root.accentColor;
                }

                width: root.widthForIndex(index, entryKind, entryHasNote)
                height: friendsList.height

                // Smooth proportional reflow on Mochy open/close, window resize, or note state change
                Behavior on width {
                    enabled: root.layoutReady && !root.liteMode
                    NumberAnimation { duration: 220; easing.type: Easing.OutExpo }
                }

                Loader {
                    id: entryLoader
                    anchors.fill: parent
                    sourceComponent: friendSlot.entryKind === "me"
                        ? meNoteComp
                        : (friendSlot.entryKind === "note" ? activeNoteComp : compactIdleComp)
                }

                Component {
                    id: meNoteComp
                    PulseEntry {
                        isMe: true
                        hasNote: root.myLatestNote !== null
                        displayName: I18n.tr("Ghi chú của bạn", "Your note")
                        avatarUrl: root.userAvatar || ""
                        avatarInitials: root.userName || "U"
                        noteText: root.myLatestNote ? String(root.myLatestNote.note_text || "").replace(/[\r\n]+/g, " ").trim() : ""
                        trackObj: root.myEffectiveTrack
                        trackTitle: root.myEffectiveTrack ? String(root.myEffectiveTrack.title || root.myEffectiveTrack.name || "").trim() : ""
                        trackArtist: root.myEffectiveTrack ? String(root.myEffectiveTrack.artist || "").trim() : ""
                        noteAccent: root.myNoteAccent
                        showLeadingDivider: false
                        onEntryClicked: {
                            if (root.myLatestNote !== null) root.userNoteDetailClicked();
                            else root.postNoteClicked();
                        }
                        onCoverPlayClicked: {
                            if (root.myEffectiveTrack) root.playOrToggleTrack(root.myEffectiveTrack);
                        }
                    }
                }

                Component {
                    id: activeNoteComp
                    PulseEntry {
                        isMe: false
                        hasNote: true
                        online: Boolean(friendSlot.modelData && friendSlot.modelData.online)
                        listening: Boolean(friendSlot.modelData && friendSlot.modelData.listening)
                        liveTrackTitle: friendSlot.modelData ? (friendSlot.modelData.liveTrackTitle || "") : ""
                        displayName: friendSlot.modelData ? friendSlot.modelData.displayName : ""
                        avatarUrl: friendSlot.modelData ? friendSlot.modelData.avatarUrl : ""
                        avatarInitials: displayName
                        noteText: friendSlot.modelData ? friendSlot.modelData.cleanNote : ""
                        trackObj: friendSlot.modelData ? friendSlot.modelData.trackObj : null
                        trackTitle: friendSlot.modelData ? friendSlot.modelData.cleanTrack : ""
                        trackArtist: friendSlot.modelData ? friendSlot.modelData.trackArtist : ""
                        noteAccent: friendSlot.resolvedAccent
                        showLeadingDivider: friendSlot.index > 0
                        onEntryClicked: root.openStoryRequested(friendSlot.rawFriend, friendSlot.modelData.origIndex)
                        onCoverPlayClicked: {
                            if (friendSlot.modelData && friendSlot.modelData.trackObj) {
                                root.playOrToggleTrack(friendSlot.modelData.trackObj);
                            } else {
                                root.openStoryRequested(friendSlot.rawFriend, friendSlot.modelData.origIndex);
                            }
                        }
                    }
                }

                Component {
                    id: compactIdleComp
                    CompactIdleFriend {
                        online: Boolean(friendSlot.modelData && friendSlot.modelData.online)
                        listening: Boolean(friendSlot.modelData && friendSlot.modelData.listening)
                        liveTrackTitle: friendSlot.modelData ? (friendSlot.modelData.liveTrackTitle || "") : ""
                        displayName: friendSlot.modelData ? friendSlot.modelData.displayName : ""
                        avatarUrl: friendSlot.modelData ? friendSlot.modelData.avatarUrl : ""
                        avatarInitials: displayName
                        noteAccent: friendSlot.resolvedAccent
                        showLeadingDivider: friendSlot.index > 0
                        onEntryClicked: root.openStoryRequested(friendSlot.rawFriend, friendSlot.modelData.origIndex)
                    }
                }
            }
        }

        ScrollEdgeFade {
            flickable: friendsList
            horizontal: true
            fadeLength: 28
        }
    }
}
