import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import QtQuick.Effects
import "."

Rectangle {
    id: root
    color: "transparent"
    radius: Theme.radiusCard
    clip: true

    property var moods: []
    property string selectedMood: "All"
    property var sections: []
    property var quickPicks: []
    property var featuredPlaylists: []
    property bool isLoading: false
    property var currentTrack: null
    property bool isPlaying: false
    property bool isLoadingAudio: false
    property Item backgroundSourceItem: null
    property color accentColor: (typeof win !== "undefined" && win.accentColor) ? win.accentColor : Theme.accent
    property string accountName: ""
    property string accountThumb: ""
    property int arrowStylePreset: 1
    readonly property real accentLum: (0.299 * root.accentColor.r + 0.587 * root.accentColor.g + 0.114 * root.accentColor.b)

    property var friendsNotes: []
    property var myLatestNote: null
    // "Của bạn" shortcuts
    property int likedCount: 0
    property int downloadsCount: 0
    property var myPlaylists: []
    property string playingSourceId: ""

    readonly property var activeMoodList: (root.moods && root.moods.length > 0) ? root.moods : [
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

    // Staggered Cascade Animation & Seen State Cache (Mochy-Music RevealSeenState)
    property var seenKeys: ({})
    function hasSeen(key) {
        if (!key) return false;
        return !!root.seenKeys[key];
    }
    function markSeen(key) {
        if (!key) return;
        if (!root.seenKeys[key]) {
            root.seenKeys[key] = true;
        }
    }
    function clearSeen() {
        root.seenKeys = ({});
    }

    onSelectedMoodChanged: {
        root.clearSeen();
        // If switching to an uncached mood that has no sections yet, reset reveal state to show clean skeleton wave
        var hasData = (root.sections && root.sections.length > 0);
        if (!hasData) {
            root.hasInitialLoaded = false;
            root.skeletonOpacity = 1.0;
        }
    }
    onSectionsChanged: {
        checkRevealTrigger();
    }
    onQuickPicksChanged: {
        checkRevealTrigger();
    }
    onFeaturedPlaylistsChanged: {
        checkRevealTrigger();
    }

    // RevealWhenLoaded (Mochy-Music 3-Beat Staggered Transition & In-Place Swap)
    property bool hasInitialLoaded: false
    property real skeletonOpacity: 1.0

    SequentialAnimation {
        id: revealWhenLoadedAnim
        // Nhịp 1: Khung xương BonesHost mờ dần (opacity -> 0 trong 200ms)
        NumberAnimation {
            target: root
            property: "skeletonOpacity"
            to: 0.0
            duration: 200
            easing.type: Easing.OutQuad
        }
        // Nhịp 2: Khoảng đệm quang học ngắn 50ms
        PauseAnimation {
            duration: 50
        }
        // Nhịp 3: Chuyển cờ hasInitialLoaded = true -> Dữ liệu thật xuất hiện với Staggered Cascade
        ScriptAction {
            script: {
                root.hasInitialLoaded = true;
                root.skeletonOpacity = 1.0;
            }
        }
    }

    function checkRevealTrigger() {
        if (!root.hasInitialLoaded && !revealWhenLoadedAnim.running) {
            var hasData = (root.sections && root.sections.length > 0) ||
                          (root.selectedMood === "All" && ((root.quickPicks && root.quickPicks.length > 0) || (root.featuredPlaylists && root.featuredPlaylists.length > 0)));
            if (!root.isLoading && hasData) {
                revealWhenLoadedAnim.restart();
            }
        }
    }

    onIsLoadingChanged: checkRevealTrigger()
    Component.onCompleted: checkRevealTrigger()

    // what a card is, for clicks and for a drag to the notch (#13)
    function cardKind(m) {
        if (!m) return "playlist";
        if (m.type === "album" || (m.browseId && String(m.browseId).startsWith("MPREb_")) || (m.playlistId && String(m.playlistId).startsWith("MPREb_"))) return "album";
        if (m.type === "track" || (m.path && m.path.indexOf("ytdl://") === 0) || m.videoId) return "track";
        return "playlist";
    }
    function dragPayloadFor(kind, m) {
        if (!m) return null;
        return { kind: kind, item: m, image: m.thumbnail || m.cover || m.image || m.artUrl || "", title: m.title || m.name || "" };
    }

    signal moodSelected(string title, string params)
    signal trackPlayRequested(var trk)
    signal playSectionRequested(var trackList)
    signal playlistSelected(var pl)
    signal trackContextMenuRequested(var trk, real globalX, real globalY)
    signal postNoteRequested()
    signal userNoteDetailRequested()
    signal playFriendTrackRequested(var trk)
    signal addFriendRequested()
    signal openStoryRequested(var friendData, int index)
    signal libraryOpenRequested(string kind, var pl)
    signal libraryPlayRequested(string kind, var pl)

    function getGreeting() {
        var h = new Date().getHours();
        var greet = "";
        if (h >= 5 && h < 12) greet = I18n.pick("home.greet.morning", ["Chào buổi sáng", "Dậy chưa hay còn nướng tiếp?", "Cà phê chưa? Nhạc có rồi nè", "Mắt nhắm mắt mở cũng phải có nhạc", "Sáng nay chọn nhạc gì cho tỉnh?", "Ngày mới, bật nhạc chữa lành", "Gét gô, sáng nay quẩy nhẹ", "Sáng sớm đã lên đồ cho tai"], ["Good Morning", "Up yet, or snoozing again?", "Coffee yet? The music's ready", "Eyes half open, music fully on", "What wakes you up this morning?", "New day, some healing tunes", "Let's go, an easy morning bop", "Dressing your ears for the day"]);
        else if (h >= 12 && h < 18) greet = I18n.pick("home.greet.afternoon", ["Chào buổi chiều", "Ăn trưa no rồi, nghe gì cho tỉnh", "Hai giờ chiều, mí mắt nặng trĩu", "Việc dí sát gáy, có nhạc đỡ cho", "Cà phê chiều kèm một bài nhé", "Chiều nay quẩy nhẹ cho tỉnh ngủ", "Ngồi lì cả buổi rồi, nhún nhẹ đi", "Chiều nay nghe gì cho chữa lành?"], ["Good Afternoon", "Lunch is done, now wake up", "2 p.m. and the eyelids are winning", "Work breathing down your neck? Music helps", "Afternoon coffee, plus one song", "A little afternoon bop to stay awake", "Sat still all day? Have a little bounce", "Some afternoon healing, maybe?"]);
        else if (h >= 18 && h < 22) greet = I18n.pick("home.greet.evening", ["Chào buổi tối", "Tối nay ăn gì, nghe gì?", "Xong việc rồi, giờ là của bạn", "Tắm xong nằm nghe nhạc là hết bài", "Tối nay quẩy hay nằm im chữa lành?", "Tối rồi, tai cũng cần được thương", "Một ngày dài, nhạc vô là hết mệt", "Tối nay tâm trạng gì cũng có nhạc"], ["Good Evening", "What's for dinner, and what's playing?", "Work's done, the evening is yours", "Fresh shower, lying down, music on. Unbeatable", "Party tonight, or a quiet heal?", "It's evening, your ears deserve some love", "Long day. Music fixes that", "Whatever the mood tonight, there's a song"]);
        else greet = I18n.pick("home.greet.night", ["Chào buổi khuya", "Khuya rồi, chưa ngủ à?", "Hội cú đêm điểm danh", "Mai dậy nổi không đấy?", "Thức giờ này là mai tới công chuyện", "Đêm khuya, mở nhỏ thôi kẻo hàng xóm", "Đêm khuya tâm sự với tai nghe", "Một bài nữa thôi rồi ngủ, hứa đó"], ["Good Night", "Late already, still up?", "Night owls, roll call", "Are you even waking up tomorrow?", "Up this late? Tomorrow's gonna hurt", "Late night, keep it down for the neighbours", "Late-night heart-to-heart with your headphones", "One more song, then bed. Promise"]);

        if (root.accountName && root.accountName.trim() !== "") {
            // a question or exclamation keeps its mark at the end: "Up yet, Shiraori?" not "Up yet?, Shiraori"
            var mark = /[?!]$/.test(greet) ? greet.slice(-1) : "";
            return (mark ? greet.slice(0, -1) : greet) + ", " + root.accountName.trim() + mark;
        }
        return greet;
    }

    function openFriendNote(idx) {
        if (friendsPulseBar) friendsPulseBar.openFriendNote(idx);
    }

    function scrollToTop() {
        feedListView.positionViewAtBeginning();
    }

    function formatMoodTitle(title) {
        return I18n.formatMoodChipTitle(title);
    }

    function formatSectionTitle(title) {
        return I18n.formatSectionTitle(title);
    }

    function formatSectionSubtitle(sub) {
        if (!sub) return "";
        var s = String(sub).trim();
        if (root.accountName && s.toLowerCase() === root.accountName.trim().toLowerCase()) {
            return "";
        }
        var upper = s.toUpperCase();
        if (upper === "LOADING") return I18n.tr("ĐANG TẢI", "LOADING");
        if (upper === "DISCOVER") return I18n.tr("KHÁM PHÁ", "DISCOVER");
        if (upper === "LET'S START WITH A RADIO") return I18n.tr("BẮT ĐẦU VỚI MỘT ĐÀI PHÁT", "LET'S START WITH A RADIO");
        if (upper === "START RADIO") return I18n.tr("BẮT ĐẦU ĐÀI PHÁT", "START RADIO");
        return s;
    }

    function chunkArray(arr, size) {
        if (!arr || !arr.length) return [];
        var res = [];
        for (var i = 0; i < arr.length; i += size) {
            res.push(arr.slice(i, i + size));
        }
        return res;
    }

    // Dynamic feed sections model with 3-beat RevealWhenLoaded & In-Place Swap
    readonly property var activeFeedSections: {
        // 1. If real sections exist and reveal is ready, return real sections
        if (root.sections && root.sections.length > 0 && root.hasInitialLoaded) {
            return root.sections;
        }

        // 2. Fallbacks: ONLY for "All" when not loading (e.g. offline cache)
        if (root.selectedMood === "All" && !root.isLoading && root.hasInitialLoaded) {
            var fallbacks = [];
            if (root.quickPicks && root.quickPicks.length > 0) {
                fallbacks.push({
                    type: "fallback_quick_picks",
                    title: I18n.tr("Tuyển tập nhanh", "Quick picks"),
                    subtitle: I18n.tr("BẮT ĐẦU VỚI MỘT ĐÀI PHÁT", "LET'S START WITH A RADIO"),
                    items: root.quickPicks
                });
            }
            if (root.featuredPlaylists && root.featuredPlaylists.length > 0) {
                fallbacks.push({
                    type: "fallback_playlists",
                    title: I18n.tr("Danh sách phát nổi bật cho bạn", "Featured playlists for you"),
                    items: root.featuredPlaylists
                });
            }
            if (fallbacks.length > 0) return fallbacks;
        }

        // 3. Loading state (Initial boot or uncached mood fetch): BonesHost Skeleton Wave
        return [
            {
                type: "skeleton_section",
                title: root.selectedMood === "All" ? I18n.tr("Được đề xuất cho bạn", "Recommended for you") : root.formatMoodTitle(root.selectedMood),
                subtitle: I18n.tr("ĐANG TẢI", "LOADING"),
                items: [1, 2, 3, 4, 5, 6]
            },
            {
                type: "skeleton_section",
                title: I18n.tr("Nghe lại", "Listen again"),
                subtitle: I18n.tr("KHÁM PHÁ", "DISCOVER"),
                items: [1, 2, 3, 4, 5, 6]
            }
        ];
    }

    // =========================================================================
    // VIRTUALIZED MAIN VIEWPORT (ListView with Culling, Recycling & CacheBuffer)
    // =========================================================================
    ListView {
        id: feedListView
        anchors.fill: parent
        clip: true
        spacing: 28
        boundsBehavior: Flickable.StopAtBounds
        pixelAligned: true
        maximumFlickVelocity: 6000
        flickDeceleration: 1500
        cacheBuffer: 260
        reuseItems: true
        model: root.activeFeedSections

        onContentYChanged: {
            if (typeof win !== "undefined" && win && typeof win.triggerBackdropUpdate === "function") {
                win.triggerBackdropUpdate();
            }
        }

        ScrollBar.vertical: LiquidScrollBar {
            backgroundSourceItem: root.backgroundSourceItem
        }

        // ---------------------------------------------------------------------
        // 1. Header: Greeting & Mood Pills Bar
        // ---------------------------------------------------------------------
        header: Item {
            width: feedListView.width
            height: headerCol.implicitHeight + 16

            ColumnLayout {
                id: headerCol
                anchors.top: parent.top
                anchors.topMargin: 12
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                spacing: 16

                // 1. Greeting Text
                Text {
                    text: root.getGreeting()
                    font.family: Theme.fontFamily
                    font.pixelSize: 28
                    font.bold: true
                    color: Theme.textPrimary
                }

                // 3. Friends Pulse: 24h Ephemeral Music Notes Bar (Stories Style)
                FriendsPulseBar {
                    id: friendsPulseBar
                    Layout.fillWidth: true
                    Layout.preferredHeight: height
                    friendsNotes: root.friendsNotes
                    myLatestNote: root.myLatestNote
                    currentTrack: root.currentTrack
                    isPlaying: root.isPlaying
                    accentColor: root.accentColor
                    userAvatar: root.accountThumb
                    userName: root.accountName
                    onPostNoteClicked: root.postNoteRequested()
                    onUserNoteDetailClicked: root.userNoteDetailRequested()
                    onOpenStoryRequested: (friendData, idx) => root.openStoryRequested(friendData, idx)
                    onPlayTrackRequested: track => root.playFriendTrackRequested(track)
                    onAddFriendClicked: root.addFriendRequested()
                }

                // 4. Your library: liked songs, downloads, playlists - one click to play
                YourLibraryShortcuts {
                    Layout.fillWidth: true
                    Layout.topMargin: 8
                    accentColor: root.accentColor
                    likedCount: root.likedCount
                    downloadsCount: root.downloadsCount
                    playlists: root.myPlaylists
                    playingId: root.playingSourceId
                    isPlaying: root.isPlaying
                    onOpenRequested: (kind, pl) => root.libraryOpenRequested(kind, pl)
                    onPlayRequested: (kind, pl) => root.libraryPlayRequested(kind, pl)
                }
            }
        }

        // ---------------------------------------------------------------------
        // 2. Footer: Bottom Padding for Floating Player Bar Dock
        // ---------------------------------------------------------------------
        footer: Item {
            width: feedListView.width
            height: 120
        }

        // ---------------------------------------------------------------------
        // 3. Delegate: Virtualized Section Renderer (3-Archetype Architecture)
        // ---------------------------------------------------------------------
        delegate: Item {
            id: secDelegate
            width: feedListView.width
            height: sectionCol.implicitHeight

            readonly property var sectionData: modelData

            // Responsive Metric Engine: Flush-fit 100% width, zero edge gaps ("không thiếu không dư")
            readonly property real availableContentWidth: Math.max(300, secDelegate.width - 48)

            // Video Carousel (16:9 Landscape cards - "Nghe lại")
            // Responsive Flush-fit: Exactly 3 cards when side panel is open, 5 cards when closed
            readonly property int cardVideoCount: Math.max(3, Math.round((availableContentWidth + 16) / 240))
            property real cardVideoWidth: (availableContentWidth - (cardVideoCount - 1) * 16) / cardVideoCount
            Behavior on cardVideoWidth { SpringAnimation { spring: 4; damping: 0.4; epsilon: 0.25 } }
            property real cardVideoHeight: Math.round((cardVideoWidth - 8) * 9 / 16) + 78
            Behavior on cardVideoHeight { SpringAnimation { spring: 4; damping: 0.4; epsilon: 0.25 } }

            // Square Carousel (1:1 Album/Playlist cards) - Flush-fit 100% width, zero edge gaps
            // Exactly 4 cards when side panel is open, 6 cards when closed
            readonly property int cardSquareCount: Math.max(4, Math.round((availableContentWidth + 16) / 180))
            property real cardSquareWidth: (availableContentWidth - (cardSquareCount - 1) * 16) / cardSquareCount
            Behavior on cardSquareWidth { SpringAnimation { spring: 4; damping: 0.4; epsilon: 0.25 } }
            property real cardSquareHeight: Math.round(cardSquareWidth - 8) + 78
            Behavior on cardSquareHeight { SpringAnimation { spring: 4; damping: 0.4; epsilon: 0.25 } }

            // Multi-row Track Grid (4 rows per column - "Bản cover & Phối lại")
            // Exactly 2 columns when side panel is open, 3 columns when closed
            readonly property int cardGridColCount: Math.max(2, Math.round((availableContentWidth + 14) / 340))
            property real cardGridColWidth: (availableContentWidth - (cardGridColCount - 1) * 14) / cardGridColCount
            Behavior on cardGridColWidth { SpringAnimation { spring: 4; damping: 0.4; epsilon: 0.25 } }
            readonly property real cardGridColHeight: 240

            property var activeFlickable: {
                if (!sectionData) return null;
                if (sectionData.type === "video_carousel") return videoFlick;
                if (sectionData.type === "track_grid") return trackGridFlick;
                if (sectionData.type === "album_carousel" || sectionData.type === "card_carousel") return albumFlick;
                if (sectionData.type === "fallback_quick_picks") return fallbackQuickPicksFlick;
                if (sectionData.type === "fallback_playlists") return fallbackPlaylistFlick;
                return null;
            }

            NumberAnimation {
                id: scrollAnim
                target: null
                property: "contentX"
                duration: 320
                easing.type: Easing.OutCubic
            }

            function scrollBy(delta) {
                if (!activeFlickable) return;
                var maxX = Math.max(0, activeFlickable.contentWidth - activeFlickable.width);
                var targetX = Math.max(0, Math.min(maxX, activeFlickable.contentX + delta));
                scrollAnim.stop();
                scrollAnim.target = activeFlickable;
                scrollAnim.to = targetX;
                scrollAnim.restart();
            }

            ColumnLayout {
                id: sectionCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                spacing: 12

                // --- Section Header Row ---
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    opacity: (secDelegate.sectionData && secDelegate.sectionData.type === "skeleton_section") ? root.skeletonOpacity : 1.0

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            text: root.formatSectionSubtitle(secDelegate.sectionData ? secDelegate.sectionData.subtitle : "")
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.bold: true
                            color: Theme.textSecondary
                            visible: text.length > 0
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.formatSectionTitle(secDelegate.sectionData ? secDelegate.sectionData.title : "")
                            font.family: Theme.fontFamily
                            font.pixelSize: 22
                            font.bold: true
                            color: Theme.textPrimary
                        }
                    }

                    // Right Controls: Carousel Navigation (< and >) - Standardized NavArrowButton
                    RowLayout {
                        id: arrowNavControls
                        spacing: 8
                        visible: secDelegate.activeFlickable && secDelegate.activeFlickable.contentWidth > secDelegate.activeFlickable.width

                        NavArrowButton {
                            direction: "left"
                            accentColor: root.accentColor
                            btnSize: 32
                            iconSize: 14
                            canScroll: (secDelegate.activeFlickable && secDelegate.activeFlickable.contentX > 2)
                            onClicked: {
                                var spacing = (secDelegate.sectionData && (secDelegate.sectionData.type === "track_grid" || secDelegate.sectionData.type === "fallback_quick_picks")) ? 14 : 16;
                                var cardStep = (secDelegate.sectionData && secDelegate.sectionData.type === "video_carousel") ? (secDelegate.cardVideoWidth + spacing) : ((secDelegate.sectionData && (secDelegate.sectionData.type === "track_grid" || secDelegate.sectionData.type === "fallback_quick_picks")) ? (secDelegate.cardGridColWidth + spacing) : (secDelegate.cardSquareWidth + spacing));
                                var step = secDelegate.activeFlickable ? (Math.max(1, Math.round((secDelegate.activeFlickable.width + spacing) / cardStep)) * cardStep) : 564;
                                secDelegate.scrollBy(-step);
                            }
                        }

                        NavArrowButton {
                            direction: "right"
                            accentColor: root.accentColor
                            btnSize: 32
                            iconSize: 14
                            canScroll: (secDelegate.activeFlickable && secDelegate.activeFlickable.contentX < (secDelegate.activeFlickable.contentWidth - secDelegate.activeFlickable.width - 10))
                            onClicked: {
                                var spacing = (secDelegate.sectionData && (secDelegate.sectionData.type === "track_grid" || secDelegate.sectionData.type === "fallback_quick_picks")) ? 14 : 16;
                                var cardStep = (secDelegate.sectionData && secDelegate.sectionData.type === "video_carousel") ? (secDelegate.cardVideoWidth + spacing) : ((secDelegate.sectionData && (secDelegate.sectionData.type === "track_grid" || secDelegate.sectionData.type === "fallback_quick_picks")) ? (secDelegate.cardGridColWidth + spacing) : (secDelegate.cardSquareWidth + spacing));
                                var step = secDelegate.activeFlickable ? (Math.max(1, Math.round((secDelegate.activeFlickable.width + spacing) / cardStep)) * cardStep) : 564;
                                secDelegate.scrollBy(step);
                            }
                        }
                    }
                }

                // =============================================================
                // Archetype 1: Video Carousel (16:9 Landscape Video Cards - Image 1 & 2)
                // =============================================================
                ListView {
                    id: videoFlick
                    Layout.fillWidth: true
                    height: secDelegate.cardVideoHeight + 8
                    visible: secDelegate.sectionData && secDelegate.sectionData.type === "video_carousel"
                    orientation: ListView.Horizontal
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.HorizontalFlick
                    snapMode: ListView.SnapToItem
                    pixelAligned: true
                    reuseItems: true
                    cacheBuffer: 160
                    clip: true
                    spacing: 16
                    model: (secDelegate.sectionData && secDelegate.sectionData.type === "video_carousel") ? (secDelegate.sectionData.items || []) : []

                    delegate: Rectangle {
                        id: vCard
                        width: secDelegate.cardVideoWidth
                        height: secDelegate.cardVideoHeight
                        radius: 10
                        clip: true
                        color: vCardMouse.containsMouse ? Qt.rgba(1.0, 1.0, 1.0, 0.05) : "transparent"
                        border.color: vCardMouse.containsMouse ? Qt.rgba(1.0, 1.0, 1.0, 0.15) : "transparent"
                        border.width: 1
                        Behavior on color { ColorAnimation { duration: 120 } }
                        Behavior on border.color { ColorAnimation { duration: 120 } }

                        property real revealOpacity: 1.0

                        opacity: revealOpacity * (NotchDrop.source === vCard && (NotchDrop.dragging || NotchDrop.flying) ? 0.35 : 1)
                        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                        readonly property string itemKey: String((modelData ? (modelData.videoId || modelData.path || modelData.title) : "") || "")
                        property string lastCheckedKey: ""
                        readonly property int staggerIndex: index
                        transform: Translate { id: vTrans; y: 0 }

                        function checkReveal() {
                            if (!itemKey) {
                                vRevealAnim.stop();
                                revealOpacity = 1.0;
                                vTrans.y = 0;
                                return;
                            }
                            if (itemKey === lastCheckedKey) return;
                            lastCheckedKey = itemKey;

                            if (root.hasSeen(itemKey)) {
                                vRevealAnim.stop();
                                revealOpacity = 1.0;
                                vTrans.y = 0;
                            } else {
                                root.markSeen(itemKey);
                                revealOpacity = 0.0;
                                vTrans.y = 14;
                                vRevealAnim.restart();
                            }
                        }

                        onItemKeyChanged: checkReveal()
                        Component.onCompleted: checkReveal()

                        Connections {
                            target: root
                            function onSeenKeysChanged() {
                                vCard.lastCheckedKey = "";
                                vCard.checkReveal();
                            }
                        }

                        SequentialAnimation {
                            id: vRevealAnim
                            PauseAnimation { duration: Math.max(0, (vCard.staggerIndex % 8) * 35) }
                            ParallelAnimation {
                                NumberAnimation {
                                    target: vCard
                                    property: "revealOpacity"
                                    from: 0.0
                                    to: 1.0
                                    duration: 260
                                    easing.type: Easing.OutCubic
                                }
                                NumberAnimation {
                                    target: vTrans
                                    property: "y"
                                    from: 14
                                    to: 0
                                    duration: 260
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 4
                            spacing: 8

                            // 16:9 Widescreen Artwork Container
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.round(width * 9 / 16) // ~142px

                                RoundedImage {
                                    id: vCoverImg
                                    anchors.fill: parent
                                    radius: 10
                                    source: {
                                        var u = modelData.image || "";
                                        if (u.indexOf("i.ytimg.com") !== -1) return u.split("?")[0];
                                        if (u.indexOf("googleusercontent.com") !== -1 || u.indexOf("ggpht.com") !== -1) {
                                            return u.replace(/=w\d+-h\d+[^=]*$/, "=w540-h304-l90-rj");
                                        }
                                        return u;
                                    }
                                    fillMode: Image.PreserveAspectCrop
                                    autoCropBlackBars: false
                                    sourceSize: Qt.size(360, 202)
                                    asynchronous: true
                                }

                                // 1px Subtle Border Overlay
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 10
                                    color: "transparent"
                                    border.color: vCardMouse.containsMouse ? Qt.rgba(1.0, 1.0, 1.0, 0.30) : Qt.rgba(1.0, 1.0, 1.0, 0.10)
                                    border.width: 1
                                    z: 1
                                    Behavior on border.color { ColorAnimation { duration: 120 } }
                                }

                                // Centered Play Button (Image 1 & 2)
                                Rectangle {
                                    width: 44
                                    height: 44
                                    radius: 22
                                    anchors.centerIn: parent
                                    color: Qt.rgba(0, 0, 0, 0.55)
                                    border.color: Qt.rgba(1, 1, 1, 0.25)
                                    border.width: 1
                                    opacity: vCardMouse.containsMouse ? 1.0 : 0.85
                                    scale: vCardMouse.containsMouse ? 1.08 : 1.0
                                    z: 2
                                    Behavior on opacity { NumberAnimation { duration: 120 } }
                                    Behavior on scale { NumberAnimation { duration: 120 } }

                                    readonly property bool isThisTrack: !!(root.currentTrack && modelData && (root.currentTrack.path === modelData.path || (modelData.videoId && root.currentTrack.videoId === modelData.videoId)))
                                    readonly property bool isThisLoading: isThisTrack && root.isLoadingAudio

                                    CircularSpinner {
                                        anchors.centerIn: parent
                                        size: 22
                                        strokeWidth: 2.5
                                        color: "#ffffff"
                                        visible: parent.isThisLoading
                                        running: parent.isThisLoading
                                    }

                                    AppIcon {
                                        anchors.centerIn: parent
                                        anchors.horizontalCenterOffset: 1
                                        visible: !parent.isThisLoading
                                        source: (parent.isThisTrack && root.isPlaying)
                                                ? "../assets/icons/media-playback-pause-symbolic.svg"
                                                : "../assets/icons/media-playback-start-symbolic.svg"
                                        iconSize: 20
                                        color: "#ffffff"
                                    }
                                }
                            }

                            // Metadata Text
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 3

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.title || modelData.name || ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.bold: true
                                    color: (root.currentTrack && root.currentTrack.path === modelData.path) ? root.accentColor : Theme.textPrimary
                                    elide: Text.ElideRight
                                    maximumLineCount: 2
                                    wrapMode: Text.Wrap
                                    lineHeight: 1.15
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.subtitle || ((modelData.artist || "") + (modelData.views ? " • " + modelData.views : "")) || "YouTube Music"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    color: Theme.textSecondary
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }

                                Item { Layout.fillHeight: true }
                            }
                        }

                        NotchDragArea {
                            id: vCardMouse
                            dragPayload: root.dragPayloadFor("track", modelData)
                            ghostAnchor: vCard
                            anchors.fill: parent
                            hoverEnabled: true
                            preventStealing: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onTapped: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    var pt = vCard.mapToItem(null, mouse.x, mouse.y);
                                    root.trackContextMenuRequested(modelData, pt.x, pt.y);
                                } else {
                                    root.trackPlayRequested(modelData);
                                }
                            }
                        }
                    }
                }
                ScrollEdgeFade {
                    flickable: videoFlick
                    fadeLength: 24
                }

                // =============================================================
                // Archetype 2: Multi-row Track Grid (4 Rows per Column - Image 2)
                // =============================================================
                ListView {
                    id: trackGridFlick
                    Layout.fillWidth: true
                    height: 248
                    visible: secDelegate.sectionData && secDelegate.sectionData.type === "track_grid"
                    orientation: ListView.Horizontal
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.HorizontalFlick
                    snapMode: ListView.SnapToItem
                    pixelAligned: true
                    reuseItems: true
                    cacheBuffer: 160
                    clip: true
                    spacing: 14
                    model: (secDelegate.sectionData && secDelegate.sectionData.type === "track_grid") ? root.chunkArray(secDelegate.sectionData.items, 4) : []

                    delegate: Item {
                        id: colWrapper
                        width: secDelegate.cardGridColWidth
                        height: secDelegate.cardGridColHeight
                        readonly property var chunkTracks: modelData

                        Column {
                            anchors.fill: parent
                            spacing: 8

                            Repeater {
                                model: colWrapper.chunkTracks

                                Rectangle {
                                    id: gridItem
                                    // lifted toward the notch: the card waits, dimmed, until the ghost lands or flies back
                                    opacity: NotchDrop.source === gridItem && (NotchDrop.dragging || NotchDrop.flying) ? 0.35 : 1
                                    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                    width: colWrapper.width
                                    height: 54
                                    radius: 6
                                    clip: true
                                    color: (root.currentTrack && root.currentTrack.path === modelData.path)
                                           ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.14)
                                           : (rowMouse.containsMouse ? Qt.rgba(1.0, 1.0, 1.0, 0.07) : Qt.rgba(1.0, 1.0, 1.0, 0.02))
                                    border.color: (root.currentTrack && root.currentTrack.path === modelData.path)
                                                  ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45)
                                                  : (rowMouse.containsMouse ? Qt.rgba(1.0, 1.0, 1.0, 0.18) : Qt.rgba(1.0, 1.0, 1.0, 0.06))
                                    border.width: 1
                                    Behavior on color { ColorAnimation { duration: 100 } }
                                    Behavior on border.color { ColorAnimation { duration: 100 } }

                                    readonly property string itemKey: String((modelData ? (modelData.videoId || modelData.path || modelData.title) : "") || "")
                                    property string lastCheckedKey: ""
                                    readonly property int staggerIndex: colWrapper.index * 4 + index
                                    transform: Translate { id: gridTrans; y: 0 }

                                    function checkReveal() {
                                        if (!itemKey) {
                                            gridRevealAnim.stop();
                                            opacity = 1.0;
                                            gridTrans.y = 0;
                                            return;
                                        }
                                        if (itemKey === lastCheckedKey) return;
                                        lastCheckedKey = itemKey;

                                        if (root.hasSeen(itemKey)) {
                                            gridRevealAnim.stop();
                                            opacity = 1.0;
                                            gridTrans.y = 0;
                                        } else {
                                            root.markSeen(itemKey);
                                            opacity = 0.0;
                                            gridTrans.y = 14;
                                            gridRevealAnim.restart();
                                        }
                                    }

                                    onItemKeyChanged: checkReveal()
                                    Component.onCompleted: checkReveal()

                                    Connections {
                                        target: root
                                        function onSeenKeysChanged() {
                                            gridItem.lastCheckedKey = "";
                                            gridItem.checkReveal();
                                        }
                                    }

                                    SequentialAnimation {
                                        id: gridRevealAnim
                                        PauseAnimation { duration: Math.max(0, (gridItem.staggerIndex % 8) * 35) }
                                        ParallelAnimation {
                                            NumberAnimation {
                                                target: gridItem
                                                property: "opacity"
                                                from: 0.0
                                                to: 1.0
                                                duration: 260
                                                easing.type: Easing.OutCubic
                                            }
                                            NumberAnimation {
                                                target: gridTrans
                                                property: "y"
                                                from: 14
                                                to: 0
                                                duration: 260
                                                easing.type: Easing.OutCubic
                                            }
                                        }
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 5
                                        spacing: 10

                                        Item {
                                            width: 44
                                            height: 44

                                            RoundedImage {
                                                id: rowImg
                                                anchors.fill: parent
                                                radius: 6
                                                source: {
                                                    var u = modelData.image || "";
                                                    if (u.indexOf("i.ytimg.com") !== -1) return u.split("?")[0];
                                                    if (u.indexOf("googleusercontent.com") !== -1 || u.indexOf("ggpht.com") !== -1) {
                                                        return u.replace(/=w\d+-h\d+[^=]*$/, "=w120-h120-l90-rj");
                                                    }
                                                    return u;
                                                }
                                                fillMode: Image.PreserveAspectCrop
                                                sourceSize: Qt.size(88, 88)
                                                asynchronous: true
                                            }

                                            Rectangle {
                                                anchors.fill: parent
                                                radius: 6
                                                color: Qt.rgba(0, 0, 0, 0.45)
                                                visible: !!(rowMouse.containsMouse || (root.currentTrack && modelData && (root.currentTrack.path === modelData.path || (modelData.videoId && root.currentTrack.videoId === modelData.videoId))))

                                                readonly property bool isThisTrack: !!(root.currentTrack && modelData && (root.currentTrack.path === modelData.path || (modelData.videoId && root.currentTrack.videoId === modelData.videoId)))
                                                readonly property bool isThisLoading: isThisTrack && root.isLoadingAudio

                                                CircularSpinner {
                                                    anchors.centerIn: parent
                                                    size: 18
                                                    strokeWidth: 2.2
                                                    color: root.accentColor
                                                    visible: parent.isThisLoading
                                                    running: parent.isThisLoading
                                                }

                                                AppIcon {
                                                    anchors.centerIn: parent
                                                    visible: !parent.isThisLoading
                                                    source: (parent.isThisTrack && root.isPlaying)
                                                            ? "../assets/icons/media-playback-pause-symbolic.svg"
                                                            : "../assets/icons/media-playback-start-symbolic.svg"
                                                    iconSize: 18
                                                    color: root.accentColor
                                                }
                                            }

                                            Rectangle {
                                                anchors.fill: parent
                                                radius: 6
                                                color: "transparent"
                                                border.color: Qt.rgba(1, 1, 1, 0.12)
                                                border.width: 1
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2

                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.title || modelData.name || ""
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 13
                                                font.bold: true
                                                color: (root.currentTrack && root.currentTrack.path === modelData.path) ? root.accentColor : Theme.textPrimary
                                                elide: Text.ElideRight
                                                maximumLineCount: 1
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: (modelData.subtitle || modelData.artist || I18n.tr("Phát trực tuyến", "Cloud Stream")).split("\n")[0]
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                color: Theme.textSecondary
                                                elide: Text.ElideRight
                                                maximumLineCount: 1
                                            }
                                        }
                                    }

                                    NotchDragArea {
                                        id: rowMouse
                                        dragPayload: root.dragPayloadFor("track", modelData)
                                        ghostAnchor: gridItem
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        preventStealing: true
                                        cursorShape: Qt.PointingHandCursor
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        onTapped: mouse => {
                                            if (mouse.button === Qt.RightButton) {
                                                var pt = gridItem.mapToItem(null, mouse.x, mouse.y);
                                                root.trackContextMenuRequested(modelData, pt.x, pt.y);
                                            } else {
                                                root.trackPlayRequested(modelData);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                ScrollEdgeFade {
                    flickable: trackGridFlick
                    fadeLength: 24
                }

                // =============================================================
                // Archetype 3: Large Square Album & Playlist Carousel (Image 3)
                // =============================================================
                ListView {
                    id: albumFlick
                    Layout.fillWidth: true
                    height: secDelegate.cardSquareHeight + 8
                    visible: secDelegate.sectionData && (secDelegate.sectionData.type === "album_carousel" || secDelegate.sectionData.type === "card_carousel")
                    orientation: ListView.Horizontal
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.HorizontalFlick
                    snapMode: ListView.SnapToItem
                    pixelAligned: true
                    reuseItems: true
                    cacheBuffer: 160
                    clip: true
                    spacing: 16
                    model: (secDelegate.sectionData && (secDelegate.sectionData.type === "album_carousel" || secDelegate.sectionData.type === "card_carousel")) ? (secDelegate.sectionData.items || []) : []

                    delegate: Rectangle {
                        id: aCard
                        width: secDelegate.cardSquareWidth
                        height: secDelegate.cardSquareHeight
                        radius: 10
                        clip: true
                        color: aCardMouse.containsMouse ? Qt.rgba(1.0, 1.0, 1.0, 0.05) : "transparent"
                        border.color: aCardMouse.containsMouse ? Qt.rgba(1.0, 1.0, 1.0, 0.15) : "transparent"
                        border.width: 1
                        Behavior on color { ColorAnimation { duration: 120 } }
                        Behavior on border.color { ColorAnimation { duration: 120 } }

                        property real revealOpacity: 1.0

                        opacity: revealOpacity * (NotchDrop.source === aCard && (NotchDrop.dragging || NotchDrop.flying) ? 0.35 : 1)
                        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                        readonly property string itemKey: String((modelData ? (modelData.browseId || modelData.playlistId || modelData.id || modelData.title) : "") || "")
                        property string lastCheckedKey: ""
                        readonly property int staggerIndex: index
                        transform: Translate { id: aTrans; y: 0 }

                        function checkReveal() {
                            if (!itemKey) {
                                aRevealAnim.stop();
                                revealOpacity = 1.0;
                                aTrans.y = 0;
                                return;
                            }
                            if (itemKey === lastCheckedKey) return;
                            lastCheckedKey = itemKey;

                            if (root.hasSeen(itemKey)) {
                                aRevealAnim.stop();
                                revealOpacity = 1.0;
                                aTrans.y = 0;
                            } else {
                                root.markSeen(itemKey);
                                revealOpacity = 0.0;
                                aTrans.y = 14;
                                aRevealAnim.restart();
                            }
                        }

                        onItemKeyChanged: checkReveal()
                        Component.onCompleted: checkReveal()

                        Connections {
                            target: root
                            function onSeenKeysChanged() {
                                aCard.lastCheckedKey = "";
                                aCard.checkReveal();
                            }
                        }

                        SequentialAnimation {
                            id: aRevealAnim
                            PauseAnimation { duration: Math.max(0, (aCard.staggerIndex % 8) * 35) }
                            ParallelAnimation {
                                NumberAnimation {
                                    target: aCard
                                    property: "revealOpacity"
                                    from: 0.0
                                    to: 1.0
                                    duration: 260
                                    easing.type: Easing.OutCubic
                                }
                                NumberAnimation {
                                    target: aTrans
                                    property: "y"
                                    from: 14
                                    to: 0
                                    duration: 260
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 4
                            spacing: 8

                            // 1:1 Large Square Artwork
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: width // 1:1 square! (~167px)

                                RoundedImage {
                                    id: aCoverImg
                                    anchors.fill: parent
                                    radius: 10
                                    source: {
                                        var u = modelData.image || "";
                                        if (u.indexOf("i.ytimg.com") !== -1) return u.split("?")[0];
                                        if (u.indexOf("googleusercontent.com") !== -1 || u.indexOf("ggpht.com") !== -1) {
                                            return u.replace(/=w\d+-h\d+[^=]*$/, "=w360-h360-l90-rj");
                                        }
                                        return u;
                                    }
                                    fillMode: Image.PreserveAspectCrop
                                    autoCropBlackBars: true
                                    sourceSize: Qt.size(240, 240)
                                    asynchronous: true
                                }

                                // 1px Subtle Border Overlay
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 10
                                    color: "transparent"
                                    border.color: aCardMouse.containsMouse ? Qt.rgba(1.0, 1.0, 1.0, 0.35) : Qt.rgba(1.0, 1.0, 1.0, 0.12)
                                    border.width: 1
                                    z: 1
                                    Behavior on border.color { ColorAnimation { duration: 120 } }
                                }

                                // Creator Avatar Badge for Community Playlists (Image 3)
                                Rectangle {
                                    id: creatorBadge
                                    width: 26
                                    height: 26
                                    radius: 13
                                    anchors.left: parent.left
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 8
                                    z: 2
                                    visible: Boolean(modelData && modelData.creatorInitial && modelData.creatorInitial.length > 0)
                                    color: modelData.creatorColor || "#00bcd4"
                                    border.color: "#121214"
                                    border.width: 2

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.creatorInitial || ""
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        font.bold: true
                                        color: "#ffffff"
                                    }
                                }

                                // Bottom-Right Hover Play Circle
                                Rectangle {
                                    width: 38
                                    height: 38
                                    radius: 19
                                    color: root.accentColor
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 8
                                    visible: aCardMouse.containsMouse
                                    scale: aCardMouse.containsMouse ? 1.0 : 0.8
                                    z: 3
                                    Behavior on scale { NumberAnimation { duration: 120 } }

                                    AppIcon {
                                        anchors.centerIn: parent
                                        anchors.horizontalCenterOffset: 1
                                        source: "../assets/icons/media-playback-start-symbolic.svg"
                                        iconSize: 16
                                        color: "#000000"
                                    }
                                }

                                // Top-Right Favorite Heart Button
                                Rectangle {
                                    id: aFavBtn
                                    readonly property string plKey: String((modelData ? (modelData.id || modelData.playlistId || modelData.browseId) : "") || "")
                                    readonly property bool isFav: (typeof win !== "undefined" && win.isPlaylistFavorite && plKey)
                                                                  ? win.isPlaylistFavorite(aFavBtn.plKey)
                                                                  : false
                                    width: 32
                                    height: 32
                                    radius: 16
                                    color: isFav ? Qt.rgba(0, 0, 0, 0.65) : (aFavArea.containsMouse ? Qt.rgba(0, 0, 0, 0.75) : Qt.rgba(0, 0, 0, 0.45))
                                    border.color: isFav ? root.accentColor : Qt.rgba(255, 255, 255, 0.2)
                                    border.width: 1
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 8
                                    visible: aFavBtn.isFav || aCardMouse.containsMouse
                                    scale: aFavArea.containsMouse ? 1.1 : 1.0
                                    z: 4
                                    Behavior on scale { NumberAnimation { duration: 120 } }
                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    AppIcon {
                                        anchors.centerIn: parent
                                        source: "../assets/icons/emblem-favorite-symbolic.svg"
                                        iconSize: 15
                                        color: aFavBtn.isFav ? root.accentColor : "#ffffff"
                                    }

                                    MouseArea {
                                        id: aFavArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mouse => {
                                            mouse.accepted = true;
                                            if (typeof win !== "undefined" && win.toggleFavoritePlaylist) {
                                                win.toggleFavoritePlaylist(modelData);
                                            }
                                        }
                                    }
                                }
                            }

                            // Text Metadata
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 3

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.title || modelData.name || ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 14
                                    font.bold: true
                                    color: Theme.textPrimary
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.subtitle || modelData.artist || I18n.tr("Danh sách phát", "Playlist")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    color: Theme.textSecondary
                                    elide: Text.ElideRight
                                    maximumLineCount: 2
                                    wrapMode: Text.Wrap
                                }

                                Item { Layout.fillHeight: true }
                            }
                        }

                        NotchDragArea {
                            id: aCardMouse
                            dragPayload: root.dragPayloadFor(root.cardKind(modelData), modelData)
                            ghostAnchor: aCard
                            anchors.fill: parent
                            hoverEnabled: true
                            preventStealing: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onTapped: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    var pt = aCard.mapToItem(null, mouse.x, mouse.y);
                                    root.trackContextMenuRequested(modelData, pt.x, pt.y);
                                } else {
                                    var kind = root.cardKind(modelData);
                                    if (kind === "album") {
                                        root.playlistSelected(modelData);
                                    } else if (kind === "track") {
                                        root.trackPlayRequested(modelData);
                                    } else {
                                        root.playlistSelected(modelData);
                                    }
                                }
                            }
                        }
                    }
                }
                ScrollEdgeFade {
                    flickable: albumFlick
                    fadeLength: 24
                }

                // =============================================================
                // Case C: Fallback Quick Picks (Virtualized Multi-Row Carousel)
                // =============================================================
                ListView {
                    id: fallbackQuickPicksFlick
                    Layout.fillWidth: true
                    height: 248
                    visible: secDelegate.sectionData && secDelegate.sectionData.type === "fallback_quick_picks"
                    orientation: ListView.Horizontal
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.HorizontalFlick
                    snapMode: ListView.SnapToItem
                    pixelAligned: true
                    reuseItems: true
                    cacheBuffer: 160
                    clip: true
                    spacing: 14
                    model: (secDelegate.sectionData && secDelegate.sectionData.type === "fallback_quick_picks") ? root.chunkArray(secDelegate.sectionData.items, 4) : []

                    delegate: Item {
                        id: qpColWrapper
                        width: secDelegate.cardGridColWidth
                        height: secDelegate.cardGridColHeight
                        readonly property var chunkTracks: modelData

                        Column {
                            anchors.fill: parent
                            spacing: 8

                            Repeater {
                                model: qpColWrapper.chunkTracks

                                Rectangle {
                                    id: qpCard
                                    // lifted toward the notch: the card waits, dimmed, until the ghost lands or flies back
                                    opacity: NotchDrop.source === qpCard && (NotchDrop.dragging || NotchDrop.flying) ? 0.35 : 1
                                    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                    width: qpColWrapper.width
                                    height: 54
                                    radius: 6
                                    clip: true
                                    color: (root.currentTrack && root.currentTrack.path === modelData.path)
                                           ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.12)
                                           : (qpMouse.containsMouse ? Qt.rgba(1.0, 1.0, 1.0, 0.07) : Qt.rgba(1.0, 1.0, 1.0, 0.02))
                                    border.color: (root.currentTrack && root.currentTrack.path === modelData.path)
                                                  ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45)
                                                  : (qpMouse.containsMouse ? Qt.rgba(1.0, 1.0, 1.0, 0.18) : Qt.rgba(1.0, 1.0, 1.0, 0.06))
                                    border.width: 1
                                    Behavior on color { ColorAnimation { duration: 100 } }
                                    Behavior on border.color { ColorAnimation { duration: 100 } }

                                    readonly property string itemKey: String((modelData ? (modelData.videoId || modelData.path || modelData.title) : "") || "")
                                    property string lastCheckedKey: ""
                                    readonly property int staggerIndex: qpColWrapper.index * 4 + index
                                    transform: Translate { id: qpTrans; y: 0 }

                                    function checkReveal() {
                                        if (!itemKey) {
                                            qpRevealAnim.stop();
                                            opacity = 1.0;
                                            qpTrans.y = 0;
                                            return;
                                        }
                                        if (itemKey === lastCheckedKey) return;
                                        lastCheckedKey = itemKey;

                                        if (root.hasSeen(itemKey)) {
                                            qpRevealAnim.stop();
                                            opacity = 1.0;
                                            qpTrans.y = 0;
                                        } else {
                                            root.markSeen(itemKey);
                                            opacity = 0.0;
                                            qpTrans.y = 14;
                                            qpRevealAnim.restart();
                                        }
                                    }

                                    onItemKeyChanged: checkReveal()
                                    Component.onCompleted: checkReveal()

                                    Connections {
                                        target: root
                                        function onSeenKeysChanged() {
                                            qpCard.lastCheckedKey = "";
                                            qpCard.checkReveal();
                                        }
                                    }

                                    SequentialAnimation {
                                        id: qpRevealAnim
                                        PauseAnimation { duration: Math.max(0, (qpCard.staggerIndex % 8) * 35) }
                                        ParallelAnimation {
                                            NumberAnimation {
                                                target: qpCard
                                                property: "opacity"
                                                from: 0.0
                                                to: 1.0
                                                duration: 260
                                                easing.type: Easing.OutCubic
                                            }
                                            NumberAnimation {
                                                target: qpTrans
                                                property: "y"
                                                from: 14
                                                to: 0
                                                duration: 260
                                                easing.type: Easing.OutCubic
                                            }
                                        }
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 6
                                        spacing: 12

                                        RoundedImage {
                                            id: qpImg
                                            width: 44
                                            height: 44
                                            radius: 4
                                            source: modelData.image || ""
                                            fillMode: Image.PreserveAspectCrop
                                            sourceSize: Qt.size(64, 64)
                                            asynchronous: true

                                            Rectangle {
                                                anchors.fill: parent
                                                radius: 4
                                                color: Qt.rgba(0, 0, 0, 0.4)
                                                visible: qpMouse.containsMouse || (root.currentTrack && modelData && (root.currentTrack.path === modelData.path || (modelData.videoId && root.currentTrack.videoId === modelData.videoId)))

                                                readonly property bool isThisTrack: !!(root.currentTrack && modelData && (root.currentTrack.path === modelData.path || (modelData.videoId && root.currentTrack.videoId === modelData.videoId)))
                                                readonly property bool isThisLoading: isThisTrack && root.isLoadingAudio

                                                CircularSpinner {
                                                    anchors.centerIn: parent
                                                    size: 18
                                                    strokeWidth: 2.2
                                                    color: root.accentColor
                                                    visible: parent.isThisLoading
                                                    running: parent.isThisLoading
                                                }

                                                AppIcon {
                                                    anchors.centerIn: parent
                                                    visible: !parent.isThisLoading
                                                    source: (parent.isThisTrack && root.isPlaying)
                                                            ? "../assets/icons/media-playback-pause-symbolic.svg"
                                                            : "../assets/icons/media-playback-start-symbolic.svg"
                                                    iconSize: 18
                                                    color: root.accentColor
                                                }
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2

                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.title || modelData.name || ""
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 13
                                                font.bold: true
                                                color: (root.currentTrack && root.currentTrack.path === modelData.path) ? root.accentColor : Theme.textPrimary
                                                elide: Text.ElideRight
                                                maximumLineCount: 1
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: (modelData.artist || I18n.tr("Phát trực tuyến", "Cloud Stream")).split("\n")[0]
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                color: Theme.textSecondary
                                                elide: Text.ElideRight
                                                maximumLineCount: 1
                                            }
                                        }
                                    }

                                    NotchDragArea {
                                        id: qpMouse
                                        dragPayload: root.dragPayloadFor("track", modelData)
                                        ghostAnchor: qpCard
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        preventStealing: true
                                        cursorShape: Qt.PointingHandCursor
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        onTapped: mouse => {
                                            if (mouse.button === Qt.RightButton) {
                                                var pt = qpCard.mapToItem(null, mouse.x, mouse.y);
                                                root.trackContextMenuRequested(modelData, pt.x, pt.y);
                                            } else {
                                                root.trackPlayRequested(modelData);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                ScrollEdgeFade {
                    flickable: fallbackQuickPicksFlick
                    fadeLength: 24
                }

                // =============================================================
                // Case D: Fallback Featured Playlists (Virtualized Horizontal Carousel)
                // =============================================================
                ListView {
                    id: fallbackPlaylistFlick
                    Layout.fillWidth: true
                    height: secDelegate.cardSquareHeight + 8
                    visible: secDelegate.sectionData && secDelegate.sectionData.type === "fallback_playlists"
                    orientation: ListView.Horizontal
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.HorizontalFlick
                    snapMode: ListView.SnapToItem
                    pixelAligned: true
                    reuseItems: true
                    cacheBuffer: 160
                    clip: true
                    spacing: 16
                    model: (secDelegate.sectionData && secDelegate.sectionData.type === "fallback_playlists") ? (secDelegate.sectionData.items || []) : []

                    delegate: Rectangle {
                        id: plCard
                        width: secDelegate.cardSquareWidth
                        height: secDelegate.cardSquareHeight
                        radius: Theme.radiusCard
                        clip: true
                        color: plMouse.containsMouse ? Qt.rgba(1.0, 1.0, 1.0, 0.06) : Qt.rgba(1.0, 1.0, 1.0, 0.02)
                        border.color: plMouse.containsMouse ? Qt.rgba(1.0, 1.0, 1.0, 0.18) : Qt.rgba(1.0, 1.0, 1.0, 0.06)
                        border.width: 1
                        Behavior on color { ColorAnimation { duration: 120 } }
                        Behavior on border.color { ColorAnimation { duration: 120 } }

                        property real revealOpacity: 1.0

                        opacity: revealOpacity * (NotchDrop.source === plCard && (NotchDrop.dragging || NotchDrop.flying) ? 0.35 : 1)
                        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                        readonly property string itemKey: String((modelData ? (modelData.browseId || modelData.playlistId || modelData.id || modelData.title) : "") || "")
                        property string lastCheckedKey: ""
                        readonly property int staggerIndex: index
                        transform: Translate { id: plTrans; y: 0 }

                        function checkReveal() {
                            if (!itemKey) {
                                plRevealAnim.stop();
                                revealOpacity = 1.0;
                                plTrans.y = 0;
                                return;
                            }
                            if (itemKey === lastCheckedKey) return;
                            lastCheckedKey = itemKey;

                            if (root.hasSeen(itemKey)) {
                                plRevealAnim.stop();
                                revealOpacity = 1.0;
                                plTrans.y = 0;
                            } else {
                                root.markSeen(itemKey);
                                revealOpacity = 0.0;
                                plTrans.y = 14;
                                plRevealAnim.restart();
                            }
                        }

                        onItemKeyChanged: checkReveal()
                        Component.onCompleted: checkReveal()

                        Connections {
                            target: root
                            function onSeenKeysChanged() {
                                plCard.lastCheckedKey = "";
                                plCard.checkReveal();
                            }
                        }

                        SequentialAnimation {
                            id: plRevealAnim
                            PauseAnimation { duration: Math.max(0, (plCard.staggerIndex % 8) * 35) }
                            ParallelAnimation {
                                NumberAnimation {
                                    target: plCard
                                    property: "revealOpacity"
                                    from: 0.0
                                    to: 1.0
                                    duration: 260
                                    easing.type: Easing.OutCubic
                                }
                                NumberAnimation {
                                    target: plTrans
                                    property: "y"
                                    from: 14
                                    to: 0
                                    duration: 260
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 10

                            RoundedImage {
                                id: plImg
                                Layout.fillWidth: true
                                Layout.preferredHeight: width
                                radius: 6
                                source: modelData.image || ""
                                fillMode: Image.PreserveAspectCrop
                                sourceSize: Qt.size(200, 200)
                                asynchronous: true

                                Rectangle {
                                    width: 40
                                    height: 40
                                    radius: 20
                                    color: root.accentColor
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 8
                                    visible: plMouse.containsMouse

                                    AppIcon {
                                        anchors.centerIn: parent
                                        anchors.horizontalCenterOffset: 1
                                        source: "../assets/icons/media-playback-start-symbolic.svg"
                                        iconSize: 18
                                        color: "#000000"
                                    }
                                }

                                // Top-Right Favorite Heart Button
                                Rectangle {
                                    id: dFavBtn
                                    readonly property string plKey: String((modelData ? (modelData.id || modelData.playlistId || modelData.browseId) : "") || "")
                                    readonly property bool isFav: (typeof win !== "undefined" && win.isPlaylistFavorite && plKey)
                                                                  ? win.isPlaylistFavorite(dFavBtn.plKey)
                                                                  : false
                                    width: 32
                                    height: 32
                                    radius: 16
                                    color: isFav ? Qt.rgba(0, 0, 0, 0.65) : (dFavArea.containsMouse ? Qt.rgba(0, 0, 0, 0.75) : Qt.rgba(0, 0, 0, 0.45))
                                    border.color: isFav ? root.accentColor : Qt.rgba(255, 255, 255, 0.2)
                                    border.width: 1
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 8
                                    visible: dFavBtn.isFav || plMouse.containsMouse
                                    scale: dFavArea.containsMouse ? 1.1 : 1.0
                                    z: 4
                                    Behavior on scale { NumberAnimation { duration: 120 } }
                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    AppIcon {
                                        anchors.centerIn: parent
                                        source: "../assets/icons/emblem-favorite-symbolic.svg"
                                        iconSize: 15
                                        color: dFavBtn.isFav ? root.accentColor : "#ffffff"
                                    }

                                    MouseArea {
                                        id: dFavArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mouse => {
                                            mouse.accepted = true;
                                            if (typeof win !== "undefined" && win.toggleFavoritePlaylist) {
                                                win.toggleFavoritePlaylist(modelData);
                                            }
                                        }
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData.title || ""
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.bold: true
                                color: Theme.textPrimary
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData.subtitle || I18n.tr("Danh sách phát", "Playlist")
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                color: Theme.textSecondary
                                elide: Text.ElideRight
                                maximumLineCount: 2
                                wrapMode: Text.Wrap
                            }

                            Item { Layout.fillHeight: true }
                        }

                        NotchDragArea {
                            id: plMouse
                            dragPayload: root.dragPayloadFor("playlist", modelData)
                            ghostAnchor: plCard
                            anchors.fill: parent
                            hoverEnabled: true
                            preventStealing: true
                            cursorShape: Qt.PointingHandCursor
                            onTapped: mouse => { if (mouse.button === Qt.LeftButton) root.playlistSelected(modelData); }
                        }
                    }
                }
                ScrollEdgeFade {
                    flickable: fallbackPlaylistFlick
                    fadeLength: 24
                }

                // =============================================================
                // Case E: Skeleton Placeholder Row (Initial Loading State)
                // =============================================================
                BonesHost {
                    id: skeletonBonesHost
                    Layout.fillWidth: true
                    height: 250
                    visible: secDelegate.sectionData && secDelegate.sectionData.type === "skeleton_section"
                    opacity: root.skeletonOpacity

                    ListView {
                        anchors.fill: parent
                        orientation: ListView.Horizontal
                        boundsBehavior: Flickable.StopAtBounds
                        flickableDirection: Flickable.HorizontalFlick
                        clip: true
                        interactive: false
                        spacing: 16
                        model: [
                            { tw: 120, sw: 80 },
                            { tw: 140, sw: 95 },
                            { tw: 110, sw: 75 },
                            { tw: 130, sw: 85 },
                            { tw: 125, sw: 90 },
                            { tw: 135, sw: 80 }
                        ]

                        delegate: SkeletonTrackCard {
                            width: secDelegate.cardSquareWidth
                            height: secDelegate.cardSquareHeight
                            titleWidth: modelData.tw
                            subtitleWidth: modelData.sw
                        }
                    }
                }

                Item { height: 16 }
            }
        }
    }
    ScrollEdgeFade {
        flickable: feedListView
        fadeLength: 40
    }
}
