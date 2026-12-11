import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import QtQuick.Effects
import "."
import "library_timeline.js" as Timeline

Rectangle {
    id: root
    color: "transparent"

    property var tracks: []
    property var currentTrack: null
    property bool isPlaying: false
    property bool isLoadingAudio: false
    property string sectionTitle: I18n.tr("Nổi bật và phổ biến", "Featured & Popular")
    property bool isLoading: false
    signal trackPlayRequested(var trk)
    signal trackDetailsRequested(var trk)
    signal trackContextMenuRequested(var trk, real globalX, real globalY)
    signal playAllRequested()
    signal shufflePlayRequested()
    signal addAlbumToQueueRequested(var tracks)
    signal downloadAlbumRequested(var tracks)
    signal albumSelected(var album)
    signal batchDeleteRequested(var paths)
    signal batchUnlikeRequested(var tracks)
    signal createPlaylistRequested(var tracks)
    signal playlistSelected(var playlist)
    signal playPlaylistRequested(var playlist, bool shuffle)
    signal editPlaylistRequested(var playlist)
    signal deletePlaylistRequested(string plId)
    signal toggleFavoritePlaylistRequested(var playlist)
    signal spotifyImportRequested()
    signal groupPlayRequested(var tracks)
    signal queueOrderChanged(var tracks)
    signal openSearchRequested()

    readonly property bool liteMode: typeof win !== "undefined" && win && Boolean(win.liteMode)

    property var albumMetadata: null
    property string downloadsSubTab: "playlists" // "playlists", "favorites", "tracks" (Đã tải)
    onDownloadsSubTabChanged: {
        if (sortPopover.isOpen) {
            sortPopover.isOpen = false;
        }
        if (downloadsSubTab === "tracks" && typeof win !== "undefined" && win && win.browsingTracks !== win.allTracks) {
            win.browsingTracks = win.allTracks;
        }
        if (typeof win !== "undefined" && win && win.lastLibrarySubTab !== downloadsSubTab) {
            win.lastLibrarySubTab = downloadsSubTab;
        }
        if (root.searchQuery !== "") root.searchQuery = "";
        // Selection belongs to one list: switching tabs ends it
        if (root.isSelectionMode) root.isSelectionMode = false;
        if (root.selectedTrackPaths.length > 0) root.clearSelection();
        scrollArea.contentY = 0;
        if (timelineList) {
            timelineList.positionViewAtBeginning();
            Qt.callLater(() => { if (timelineList) timelineList.positionViewAtBeginning(); });
        }
        root.triggerSurfaceReveal();
    }
    onVisibleChanged: {
        if (visible && root.isLibraryShell) root.triggerSurfaceReveal();
    }

    function triggerSurfaceReveal() {
        if (root.liteMode) {
            contentStage.opacity = 1.0;
            stageSlide.y = 0;
            return;
        }
        tabTransitionAnim.restart();
    }
    property var localAlbums: []
    property var customPlaylists: []
    property var favoritePlaylists: (typeof win !== "undefined" && win.favoritePlaylists) ? win.favoritePlaylists : []

    property color accentColor: (typeof win !== "undefined" && win.accentColor) ? win.accentColor : Theme.accent

    readonly property bool isDownloadsView: root.sectionTitle.includes("Download") || (typeof win !== "undefined" && win && win.currentView === "library")
    readonly property bool isPlaylistView: typeof win !== "undefined" && win && win.currentView === "playlist"
    property string sortBy: "recent" // "recent", "oldest" (legacy), "title", "artist", "duration"
    // Direction for the library chips; each key starts in its natural direction (newest / longest first, A-Z)
    property bool sortDesc: true
    property bool _sortEmitPending: false
    function scheduleQueueOrderSync() {
        if (!root.isLibraryTimeline || root._sortEmitPending) return;
        root._sortEmitPending = true;
        Qt.callLater(function() {
            root._sortEmitPending = false;
            if (root.isLibraryTimeline && root.fullSortedTracks && root.fullSortedTracks.length > 0) {
                root.queueOrderChanged(root.fullSortedTracks);
            }
        });
    }
    onSortByChanged: {
        sortDesc = Timeline.defaultDesc(sortBy);
        scheduleQueueOrderSync();
    }
    onSortDescChanged: scheduleQueueOrderSync()
    property string searchQuery: ""

    // Favorites and Downloaded are one timeline surface: rail on the left, rows grouped by date / letter / artist
    readonly property bool isLibraryShell: isDownloadsView && albumMetadata === null
    readonly property bool isLibraryTimeline: isLibraryShell && (downloadsSubTab === "favorites" || downloadsSubTab === "tracks")
    // Narrow window (Mochy panel open): the rail folds away and the segmented tabs come back
    readonly property bool showLibraryRail: isLibraryShell && width >= 900
    readonly property var timeline: isLibraryTimeline ? Timeline.buildGroups(sortedTracks, sortKey, Date.now()) : ({ starts: ({}), groups: [] })
    readonly property var railEntries: Timeline.railEntries(timeline.groups, sortKey)
    readonly property string sortKey: sortBy === "oldest" ? "recent" : sortBy
    property string activeGroupKey: ""
    property bool isSelectionMode: false
    property var selectedTrackPaths: []

    function toggleSortPopover() {
        if (sortPopover.isOpen) {
            sortPopover.isOpen = false;
        } else {
            var pt = sortDropdownBtn.mapToItem(root, 0, sortDropdownBtn.height + 6);
            sortPopover.targetX = Math.max(12, Math.min(pt.x + sortDropdownBtn.width - sortPopover.popoverWidth, root.width - sortPopover.popoverWidth - 12));
            sortPopover.targetY = pt.y;
            sortPopover.isOpen = true;
        }
    }

    function trackKey(trk) {
        if (!trk) return "";
        if (trk.path) return String(trk.path);
        if (trk.videoId) return "ytdl://" + String(trk.videoId);
        var t = String(trk.title || trk.name || "").trim().toLowerCase();
        var a = String(trk.artist || "").trim().toLowerCase();
        return t ? ("title_" + t + "_" + a) : "";
    }

    function isTrackSelected(trk) {
        var k = trackKey(trk);
        return k !== "" && selectedTrackPaths.indexOf(k) !== -1;
    }

    function toggleTrackSelection(trk) {
        var p = trackKey(trk);
        if (!p) return;
        var idx = selectedTrackPaths.indexOf(p);
        var updated = selectedTrackPaths.slice();
        if (idx !== -1) {
            updated.splice(idx, 1);
        } else {
            updated.push(p);
        }
        selectedTrackPaths = updated;
    }

    function selectAllTracks() {
        var arr = [];
        for (var i = 0; i < sortedTracks.length; i++) {
            var k = trackKey(sortedTracks[i]);
            if (k) arr.push(k);
        }
        selectedTrackPaths = arr;
    }

    function clearSelection() {
        selectedTrackPaths = [];
    }

    function getSelectedTracks() {
        var arr = [];
        for (var i = 0; i < sortedTracks.length; i++) {
            var t = sortedTracks[i];
            if (isTrackSelected(t)) arr.push(t);
        }
        return arr;
    }

    function performBatchDelete() {
        var chosenTracks = getSelectedTracks();
        var chosenPaths = selectedTrackPaths.slice();
        if (chosenTracks.length === 0 && chosenPaths.length === 0) return;
        var isFav = (root.downloadsSubTab === "favorites");
        root.clearSelection();
        root.isSelectionMode = false;
        if (isFav) {
            root.batchUnlikeRequested(chosenTracks);
        } else {
            root.batchDeleteRequested(chosenPaths);
        }
    }

    function parseDurationSecs(d) {
        if (!d) return 0;
        if (typeof d === "number") return d;
        var parts = String(d).split(":");
        if (parts.length === 2) {
            return (parseInt(parts[0], 10) || 0) * 60 + (parseInt(parts[1], 10) || 0);
        } else if (parts.length === 3) {
            return (parseInt(parts[0], 10) || 0) * 3600 + (parseInt(parts[1], 10) || 0) * 60 + (parseInt(parts[2], 10) || 0);
        }
        return 0;
    }

    function getTrackTime(t) {
        if (!t) return 0;
        return t.mtime || t.timestamp || t.dateAdded || t.addedAt || t.time || 0;
    }

    // Full collection sorted by the active sort key/direction (never truncated by the inline search box)
    readonly property var fullSortedTracks: {
        if (!root.tracks || root.tracks.length === 0) return [];
        var desc = root.sortBy === "oldest" ? false : root.sortDesc;
        var out = Timeline.sortTracks(root.tracks, root.sortKey, desc);
        // No dates at all: "oldest" still means the reverse of the stored order
        if (root.sortKey === "recent" && !desc && !out.some(t => Timeline.addedAt(t) > 0)) out.reverse();
        return out;
    }

    // Visible list: fullSortedTracks narrowed by the inline search query when typing
    readonly property var sortedTracks: {
        if (!root.fullSortedTracks || root.fullSortedTracks.length === 0) return [];
        if (root.isLibraryTimeline && root.searchQuery.trim() !== "") {
            var q = root.searchQuery;
            return root.fullSortedTracks.filter(t => t && Timeline.matches(t, q));
        }
        return root.fullSortedTracks;
    }

    // Scroll so the group starting at row `idx` sits at the top (works on virtualized ListView)
    function jumpToRow(idx) {
        if (!timelineList || idx < 0 || idx >= timelineList.count) return;
        var oldY = timelineList.contentY;
        timelineList.positionViewAtIndex(idx, ListView.Beginning);
        var targetY = timelineList.contentY;
        if (root.liteMode || Math.abs(targetY - oldY) < 4) {
            root.updateActiveGroup();
            return;
        }
        timelineList.contentY = oldY;
        jumpAnim.from = oldY;
        jumpAnim.to = targetY;
        jumpAnim.restart();
    }

    // O(1) lookup of which group sits at the top of the virtualized ListView
    function updateActiveGroup() {
        var groups = root.timeline.groups;
        if (!root.isLibraryTimeline || groups.length === 0) { root.activeGroupKey = ""; return; }
        var topIdx = timelineList ? timelineList.indexAt(16, timelineList.contentY + 24) : -1;
        if (topIdx < 0) topIdx = 0;
        var current = groups[0];
        for (var i = 0; i < groups.length; i++) {
            if (groups[i].index <= topIdx) current = groups[i];
            else break;
        }
        root.activeGroupKey = current ? current.key : "";
    }
    onTimelineChanged: Qt.callLater(updateActiveGroup)

    LibraryRail {
        id: libraryRail
        visible: root.showLibraryRail
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: 20
        anchors.bottomMargin: 96   // clear of the floating player bar
        width: 248
        accentColor: root.accentColor
        activeTab: root.downloadsSubTab
        favoritesCount: (typeof win !== "undefined" && win && win.likedTracksList) ? win.likedTracksList.length : 0
        downloadedCount: (typeof win !== "undefined" && win && win.allTracks) ? win.allTracks.length : 0
        playlists: root.customPlaylists
        savedCount: root.favoritePlaylists ? root.favoritePlaylists.length : 0
        jumpEntries: root.isLibraryTimeline && root.searchQuery.trim() === "" ? root.railEntries : []
        jumpByLetter: root.sortKey === "title" || root.sortKey === "artist"
        activeJumpKey: root.sortKey === "artist" && root.activeGroupKey !== ""
                       ? ("r" + ((root.timeline.groups.find(g => g.key === root.activeGroupKey) || { short: { vi: "" } }).short.vi))
                       : root.activeGroupKey
        onTabRequested: key => root.downloadsSubTab = key
        onPlaylistRequested: pl => root.playlistSelected(pl)
        onCreatePlaylistRequested: root.createPlaylistRequested([])
        onJumpRequested: idx => root.jumpToRow(idx)
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.visible && root.isSelectionMode
        onActivated: { root.isSelectionMode = false; root.clearSelection(); }
    }

    Shortcut {
        sequences: [StandardKey.Find]
        enabled: root.visible && root.isLibraryTimeline && !root.isSelectionMode && root.tracks && root.tracks.length > 0
        onActivated: root.openSearchRequested()
    }

    NumberAnimation {
        id: jumpAnim
        target: timelineList
        property: "contentY"
        duration: 320
        easing.type: Easing.OutExpo
    }

    // Crisp Operate-mode surface reveal: rail stays anchored while the right surface settles in 170ms
    ParallelAnimation {
        id: tabTransitionAnim
        NumberAnimation {
            target: contentStage
            property: "opacity"
            from: 0.25
            to: 1.0
            duration: 170
            easing.type: Easing.OutExpo
        }
        NumberAnimation {
            target: stageSlide
            property: "y"
            from: 8
            to: 0
            duration: 180
            easing.type: Easing.OutExpo
        }
    }

    Component {
        id: groupHeaderComp
        LibraryGroupHeader {
            property var targetGroup: null
            width: parent ? parent.width : 0
            group: targetGroup
            compact: !!targetGroup && targetGroup.count < 3
            accentColor: root.accentColor
            onPlayRequested: {
                if (targetGroup) root.groupPlayRequested(root.sortedTracks.slice(targetGroup.index, targetGroup.index + targetGroup.count));
            }
        }
    }

    Item {
        id: contentStage
        anchors.fill: parent
        anchors.margins: 20
        anchors.leftMargin: root.showLibraryRail ? libraryRail.width + 28 : 20
        transform: Translate { id: stageSlide; y: 0 }

        // =============================================================
        // Virtualized Timeline ListView for Favorites & Downloaded (60fps)
        // =============================================================
        ListView {
            id: timelineList
            anchors.fill: parent
            visible: root.isLibraryTimeline
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            cacheBuffer: 360
            spacing: 2
            model: (root.isLibraryTimeline && !root.isLoading) ? root.sortedTracks : []

            // Keep the header flush at the top when header height grows after initial load
            onOriginYChanged: {
                if (atYBeginning || Math.abs(contentY - originY) < 80) positionViewAtBeginning();
            }
            onCountChanged: {
                if (atYBeginning || contentY <= originY + 4) Qt.callLater(positionViewAtBeginning);
            }
            Component.onCompleted: Qt.callLater(positionViewAtBeginning)

            onContentYChanged: {
                if (typeof win !== "undefined" && win && typeof win.triggerBackdropUpdate === "function") {
                    win.triggerBackdropUpdate();
                }
                if (sortPopover.isOpen) sortPopover.isOpen = false;
                if (root.isLibraryTimeline) root.updateActiveGroup();
            }

            ScrollBar.vertical: LiquidScrollBar {}

            header: ColumnLayout {
                width: Math.max(0, timelineList.width - 12)
                spacing: 12

                // Unified responsive header:
                // - Wide (rail visible): Title + inline count + moment on one calm baseline
                // - Compact (Mochy open): Title left + LibraryCompactBar right on row 1, meta tucked 4px below
                //   (mirrors Mochy's "Tiếp theo / 120 bài" pairing; title never truncates to "Bài há...")
                ColumnLayout {
                    id: tlHeaderBox
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: 4
                    readonly property bool switcherInline: !root.showLibraryRail
                        && (tlTitleText.implicitWidth + tlCompactInline.implicitWidth + 16 <= width)
                    readonly property string metaSummary: {
                        if (!root.tracks || root.tracks.length === 0) return "";
                        var n = root.tracks.length;
                        var len = Timeline.totalLength(root.tracks);
                        var count = root.searchQuery.trim() !== "" ? (root.sortedTracks.length + " / " + n) : String(n);
                        return count + I18n.tr(" bài", n === 1 ? " song" : " songs") + (len ? " · " + I18n.tr(len.vi, len.en) : "");
                    }
                    readonly property var momentObj: root.tracks ? Timeline.lengthMoment(root.tracks) : null

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Text {
                            id: tlTitleText
                            Layout.alignment: Qt.AlignVCenter
                            text: root.downloadsSubTab === "favorites"
                                  ? I18n.tr("Bài hát yêu thích", "Favorite Songs")
                                  : I18n.tr("Đã tải", "Downloaded")
                            font.family: Theme.fontFamily
                            font.pixelSize: root.showLibraryRail ? 28 : 24
                            font.bold: true
                            color: Theme.textPrimary
                        }

                        // Inline meta only when the left rail is visible (plenty of horizontal room)
                        Text {
                            visible: root.showLibraryRail && tlHeaderBox.metaSummary !== ""
                            text: tlHeaderBox.metaSummary
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            color: Theme.textSecondary
                            Layout.alignment: Qt.AlignBaseline
                        }

                        Text {
                            id: tlLengthMoment
                            visible: root.showLibraryRail && tlHeaderBox.momentObj !== null && tlHeaderBox.width > 640
                            text: tlHeaderBox.momentObj ? I18n.tr(tlHeaderBox.momentObj.vi, tlHeaderBox.momentObj.en) : ""
                            readonly property bool hasVietnamese: /[àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ]/i.test(text)
                            font.family: hasVietnamese ? "Noto Serif" : "Instrument Serif"
                            font.italic: true
                            font.pixelSize: hasVietnamese ? 13 : 16
                            color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.85)
                            Layout.alignment: Qt.AlignBaseline
                            opacity: root.liteMode ? 1 : 0
                            onTextChanged: { if (!root.liteMode) { opacity = 0; tlFadeIn.restart(); } else opacity = 1; }
                            Component.onCompleted: { if (!root.liteMode) tlFadeIn.restart(); else opacity = 1; }
                            NumberAnimation { id: tlFadeIn; target: tlLengthMoment; property: "opacity"; to: 1; duration: 480; easing.type: Easing.OutCubic }
                        }

                        Item { Layout.fillWidth: true }

                        LibraryCompactBar {
                            id: tlCompactInline
                            visible: !root.showLibraryRail && tlHeaderBox.switcherInline
                            Layout.alignment: Qt.AlignVCenter
                            accentColor: root.accentColor
                            activeTab: root.downloadsSubTab
                            compactLabels: tlHeaderBox.width < 640
                            onTabRequested: key => root.downloadsSubTab = key
                        }
                    }

                    // Compact subtitle row (when Mochy is open): sits right under the title, left-aligned
                    RowLayout {
                        visible: !root.showLibraryRail && tlHeaderBox.metaSummary !== ""
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: tlHeaderBox.metaSummary
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: Theme.textSecondary
                            Layout.alignment: Qt.AlignBaseline
                        }

                        Text {
                            visible: tlHeaderBox.momentObj !== null && tlHeaderBox.width > 500
                            text: tlHeaderBox.momentObj ? ("·  " + I18n.tr(tlHeaderBox.momentObj.vi, tlHeaderBox.momentObj.en)) : ""
                            readonly property bool hasVietnamese: /[àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ]/i.test(text)
                            font.family: hasVietnamese ? "Noto Serif" : "Instrument Serif"
                            font.italic: true
                            font.pixelSize: hasVietnamese ? 12 : 15
                            color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.85)
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignBaseline
                        }
                    }

                    // Fallback row only on ultra-narrow viewports where title + switcher cannot share a row
                    LibraryCompactBar {
                        visible: !root.showLibraryRail && !tlHeaderBox.switcherInline
                        Layout.topMargin: 6
                        Layout.alignment: Qt.AlignLeft
                        accentColor: root.accentColor
                        activeTab: root.downloadsSubTab
                        compactLabels: true
                        onTabRequested: key => root.downloadsSubTab = key
                    }
                }

                // Smooth crossfade + subtle vertical settle between ControlBar and SelectionBar (zero layout jump)
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    Layout.bottomMargin: 10
                    visible: root.tracks && root.tracks.length > 0

                    LibraryControlBar {
                        id: timelineControlBar
                        anchors.fill: parent
                        opacity: root.isSelectionMode ? 0.0 : 1.0
                        visible: opacity > 0.01
                        enabled: !root.isSelectionMode
                        transform: Translate {
                            y: (!root.liteMode && root.isSelectionMode) ? -6 : 0
                            Behavior on y { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        }
                        Behavior on opacity { NumberAnimation { duration: root.liteMode ? 1 : 150; easing.type: Easing.OutCubic } }
                        accentColor: root.accentColor
                        sortKey: root.sortKey
                        sortDesc: root.sortBy === "oldest" ? false : root.sortDesc
                        searchQuery: root.searchQuery
                        searchPlaceholder: root.downloadsSubTab === "favorites"
                                           ? I18n.tr("Tìm trong Yêu thích", "Search Favorites")
                                           : I18n.tr("Tìm trong Đã tải", "Search Downloaded")
                        selectionMode: root.isSelectionMode
                        onPlayAllRequested: root.playAllRequested()
                        onShuffleRequested: root.shufflePlayRequested()
                        onSortKeyRequested: key => root.sortBy = key
                        onDirectionToggled: {
                            if (root.sortBy === "oldest") { root.sortBy = "recent"; root.sortDesc = true; }
                            else root.sortDesc = !root.sortDesc;
                        }
                        onSearchEdited: text => root.searchQuery = text
                        onSelectionToggled: {
                            root.isSelectionMode = !root.isSelectionMode;
                            if (!root.isSelectionMode) root.clearSelection();
                        }
                        Connections {
                            target: root
                            function onOpenSearchRequested() { timelineControlBar.openSearch(); }
                        }
                    }

                    LibrarySelectionBar {
                        anchors.fill: parent
                        opacity: root.isSelectionMode ? 1.0 : 0.0
                        visible: opacity > 0.01
                        enabled: root.isSelectionMode
                        transform: Translate {
                            y: (!root.liteMode && !root.isSelectionMode) ? 6 : 0
                            Behavior on y { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        }
                        Behavior on opacity { NumberAnimation { duration: root.liteMode ? 1 : 150; easing.type: Easing.OutCubic } }
                        accentColor: root.accentColor
                        mode: root.downloadsSubTab
                        selectedCount: root.selectedTrackPaths.length
                        totalCount: root.sortedTracks ? root.sortedTracks.length : 0
                        onCloseRequested: { root.isSelectionMode = false; root.clearSelection(); }
                        onSelectAllRequested: root.selectAllTracks()
                        onClearRequested: root.clearSelection()
                        onCreatePlaylistRequested: root.createPlaylistRequested(root.getSelectedTracks())
                        onDeleteRequested: root.performBatchDelete()
                    }
                }
            }

            delegate: Item {
                id: rowWrap
                required property var modelData
                required property int index
                width: Math.max(0, timelineList.width - 12)
                readonly property var groupStart: root.timeline.starts[index] || null
                readonly property real headerTopGap: (groupStart !== null && index > 0) ? 14 : 0
                readonly property real headerBottomGap: groupStart !== null ? 6 : 0
                readonly property real headerH: groupHeaderLoader.active ? (groupStart.count < 3 ? 44 : 58) : 0
                height: headerTopGap + headerH + headerBottomGap + 54

                Loader {
                    id: groupHeaderLoader
                    active: rowWrap.groupStart !== null
                    x: 0
                    y: rowWrap.headerTopGap
                    width: parent.width
                    height: rowWrap.headerH
                    sourceComponent: groupHeaderComp
                    onLoaded: {
                        if (item) item.targetGroup = Qt.binding(() => rowWrap.groupStart);
                    }
                }

                Rectangle {
                    id: dlRow
                    x: 0
                    y: rowWrap.headerTopGap + rowWrap.headerH + rowWrap.headerBottomGap
                    width: parent.width
                    height: 54
                    radius: 8
                    color: dlRow.isSelected
                           ? Qt.rgba(1.0, 1.0, 1.0, 0.08)
                           : (dlRowMouse.containsMouse ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.08) : "transparent")
                    border.color: dlRow.isCurrentTrack
                                  ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45)
                                  : (dlRowMouse.containsMouse ? Qt.rgba(1.0, 1.0, 1.0, 0.18) : "transparent")
                    border.width: 1

                    readonly property bool isCurrentTrack: !!(root.currentTrack && modelData && (root.currentTrack.path === modelData.path || (modelData.videoId && root.currentTrack.videoId === modelData.videoId) || (modelData.videoId && root.currentTrack.path && root.currentTrack.path.indexOf(modelData.videoId) !== -1)))
                    readonly property bool isCurrentPlaying: isCurrentTrack && root.isPlaying
                    readonly property bool isCurrentLoading: isCurrentTrack && root.isLoadingAudio && !root.isPlaying
                    readonly property bool isSelected: root.isTrackSelected(modelData)

                    Behavior on color { ColorAnimation { duration: 100 } }
                    Behavior on border.color { ColorAnimation { duration: 100 } }

                    NotchDragArea {
                        id: dlRowMouse
                        anchors.fill: parent
                        pressAndHoldInterval: 450
                        liftOnHold: false
                        ghostAnchor: dlRow
                        dragPayload: root.isSelectionMode || !modelData ? null
                            : ({ kind: "track", item: modelData, title: modelData.title || modelData.name || "",
                                 image: modelData.thumbnail || modelData.cover || modelData.image || modelData.artUrl || "" })

                        property bool wasLongPress: false
                        onPressed: mouse => { wasLongPress = false; }
                        onPressAndHold: mouse => {
                            if (mouse.button === Qt.LeftButton && !root.isSelectionMode) {
                                wasLongPress = true;
                                root.isSelectionMode = true;
                                root.toggleTrackSelection(modelData);
                            }
                        }
                        onTapped: mouse => {
                            if (wasLongPress) {
                                wasLongPress = false;
                                return;
                            }
                            if (mouse.button === Qt.RightButton) {
                                var pt = dlRow.mapToItem(null, mouse.x, mouse.y);
                                root.trackContextMenuRequested(modelData, pt.x, pt.y);
                            } else if (root.isSelectionMode) {
                                root.toggleTrackSelection(modelData);
                            } else {
                                root.trackPlayRequested(modelData);
                            }
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 16
                        spacing: 14
                        z: 1

                        Item {
                            width: 28
                            height: 28
                            Layout.alignment: Qt.AlignVCenter

                            Rectangle {
                                anchors.centerIn: parent
                                width: 20
                                height: 20
                                radius: 4
                                visible: root.isSelectionMode
                                color: dlRow.isSelected ? root.accentColor : "transparent"
                                border.color: dlRow.isSelected ? root.accentColor : Qt.rgba(1, 1, 1, 0.3)
                                border.width: 1.5
                                Behavior on color { ColorAnimation { duration: 110 } }

                                AppIcon {
                                    anchors.centerIn: parent
                                    visible: dlRow.isSelected
                                    source: "../assets/icons/emblem-ok-symbolic.svg"
                                    iconSize: 12
                                    color: "#000000"
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.toggleTrackSelection(modelData)
                                }
                            }

                            Item {
                                anchors.fill: parent
                                visible: !root.isSelectionMode

                                CircularSpinner {
                                    anchors.centerIn: parent
                                    size: 15
                                    strokeWidth: 2.0
                                    color: root.accentColor
                                    visible: dlRow.isCurrentLoading
                                    running: dlRow.isCurrentLoading
                                }

                                AppIcon {
                                    anchors.centerIn: parent
                                    visible: !dlRow.isCurrentLoading && (dlRowMouse.containsMouse || dlRow.isCurrentTrack)
                                    source: dlRow.isCurrentPlaying
                                            ? "../assets/icons/media-playback-pause-symbolic.svg"
                                            : "../assets/icons/media-playback-start-symbolic.svg"
                                    iconSize: 15
                                    color: dlRow.isCurrentTrack ? root.accentColor : "#ffffff"
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: !dlRow.isCurrentLoading && !dlRowMouse.containsMouse && !dlRow.isCurrentTrack
                                    text: String(index + 1)
                                    color: Theme.textSecondary
                                    font.pixelSize: 13
                                    font.family: Theme.fontFamily
                                }
                            }
                        }

                        Item {
                            width: 42
                            height: 42
                            Layout.alignment: Qt.AlignVCenter

                            RoundedImage {
                                anchors.fill: parent
                                radius: 6
                                source: {
                                    if (!modelData) return "";
                                    var img = modelData.image || modelData.cover || modelData.artUrl || "";
                                    if (!img && modelData.videoId) {
                                        img = "https://i.ytimg.com/vi/" + modelData.videoId + "/hqdefault.jpg";
                                    }
                                    if (!img) return "";
                                    return (img.startsWith("/") && !img.startsWith("file://")) ? ("file://" + img) : img;
                                }
                                fillMode: Image.PreserveAspectCrop
                                autoCropBlackBars: true
                                sourceSize: Qt.size(88, 88)
                                asynchronous: true
                                fallbackIcon: "../assets/icons/media-optical-audio-symbolic.svg"
                                fallbackIconSize: 20
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: 6
                                color: "transparent"
                                border.color: Qt.rgba(1, 1, 1, 0.12)
                                border.width: 1
                                z: 2
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 2

                            Text {
                                Layout.fillWidth: true
                                text: modelData.name || modelData.title || I18n.tr("Bài hát không tên", "Unknown Track")
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.bold: true
                                color: dlRow.isCurrentTrack ? root.accentColor : Theme.textPrimary
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }

                            Text {
                                Layout.fillWidth: true
                                text: {
                                    var art = modelData.artist || I18n.tr("Nghệ sĩ chưa rõ", "Unknown Artist");
                                    var alb = modelData.album || "";
                                    return (alb && alb !== art) ? (art + " • " + alb) : art;
                                }
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                color: Theme.textSecondary
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }

                        Text {
                            Layout.preferredWidth: 52
                            Layout.alignment: Qt.AlignVCenter
                            horizontalAlignment: Text.AlignRight
                            text: Timeline.formatDuration(modelData)
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.features: { "tnum": 1 }
                            color: Theme.textSecondary
                        }

                        Rectangle {
                            width: 32
                            height: 32
                            radius: 16
                            Layout.alignment: Qt.AlignVCenter
                            color: dlDotsH.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                            HoverHandler { id: dlDotsH }

                            AppIcon {
                                anchors.centerIn: parent
                                source: "../assets/icons/view-more-symbolic.svg"
                                iconSize: 16
                                color: dlDotsH.hovered ? "#ffffff" : Theme.textSecondary
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    var pt = dlRow.mapToItem(null, dlRow.width - 200, dlRow.height);
                                    root.trackContextMenuRequested(modelData, pt.x, pt.y);
                                }
                            }
                        }
                    }
                }
            }

            footer: Item {
                width: timelineList.width
                height: Math.max(110, noMatchCol.visible ? (noMatchCol.implicitHeight + 130) : (emptyDlText.visible ? 160 : 110))

                // Search found nothing: centered across the list area
                ColumnLayout {
                    id: noMatchCol
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 48
                    width: Math.min(parent.width - 32, 420)
                    spacing: 14
                    visible: !root.isLoading && root.searchQuery.trim() !== "" && root.sortedTracks.length === 0
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: I18n.tr("Không có bài nào khớp “", "Nothing matches “") + root.searchQuery.trim() + "”"
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                    }
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: I18n.tr("Thử tên bài, tên nghệ sĩ hoặc album, gõ không dấu cũng được.", "Try a song, artist or album name.")
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        color: Theme.textSecondary
                    }
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: clearAllText.implicitWidth + 28
                        implicitHeight: 34
                        radius: 8
                        color: "transparent"
                        border.width: 1
                        border.color: clearAllH.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45) : Qt.rgba(1, 1, 1, 0.16)
                        Text {
                            id: clearAllText
                            anchors.centerIn: parent
                            text: I18n.tr("Xoá tìm kiếm", "Clear search")
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: "#ffffff"
                        }
                        HoverHandler { id: clearAllH; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.searchQuery = "" }
                    }
                }

                Text {
                    id: emptyDlText
                    anchors.top: parent.top
                    anchors.topMargin: 12
                    width: parent.width
                    visible: !root.isLoading && root.downloadsSubTab === "tracks" && (!root.sortedTracks || root.sortedTracks.length === 0) && root.searchQuery.trim() === ""
                    text: I18n.pick("grid.emptySearch", ["Không tìm thấy bài hát nào. Nhập vào thanh tìm kiếm để khám phá!", "Không thấy bài nào. Gõ vào thanh tìm kiếm thử xem!", "Bài hát đi trốn hết rồi. Gõ vào thanh tìm kiếm để lùng nhé!", "Ở đây chưa có gì. Gõ tên bài vào thanh tìm kiếm nhé!", "Tìm hoài không ra. Thử một cái tên khác trên thanh tìm kiếm xem!", "Trống trơn. Gõ vào thanh tìm kiếm, nhạc sẽ tới!", "U là trời, chẳng có bài nào. Gõ vào thanh tìm kiếm đi!"], ["No tracks found. Type in search bar to explore online tracks!", "No songs here. Try the search bar!", "The songs are all hiding. Use the search bar to find them!", "Nothing here yet. Type a song name in the search bar!", "Can't find it. Try another name in the search bar!", "All empty. Type in the search bar and the music will come!", "Oh no, not a single song. Try the search bar!"])
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    color: Theme.textSecondary
                }
            }
        }

        Flickable {
            id: scrollArea
            anchors.fill: parent
            visible: !root.isLibraryTimeline
            contentWidth: width
            contentHeight: contentCol.implicitHeight + 110
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            onContentYChanged: {
                if (typeof win !== "undefined" && win && typeof win.triggerBackdropUpdate === "function") {
                    win.triggerBackdropUpdate();
                }
            }

            ScrollBar.vertical: LiquidScrollBar {}

        ColumnLayout {
            id: contentCol
            width: scrollArea.width
            spacing: 14

            // Section 1: Header Row

                // Hero Album Banner (When viewing an Album or detailed Playlist)
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 24
                    visible: root.albumMetadata !== null

                    // 1. Large Cover Art (160x160) with elegant shadow and subtle glow
                    Item {
                        Layout.preferredWidth: 160
                        Layout.preferredHeight: 160

                        RoundedImage {
                            id: albumHeroCover
                            anchors.fill: parent
                            radius: 8
                            source: {
                                if (!root.albumMetadata || !root.albumMetadata.image) return "";
                                var s = root.albumMetadata.image;
                                return (s.startsWith("/") && !s.startsWith("file://")) ? ("file://" + s) : s;
                            }
                            fillMode: Image.PreserveAspectCrop
                            autoCropBlackBars: true
                            asynchronous: true
                            fallbackIcon: "../assets/icons/media-optical-audio-symbolic.svg"
                            fallbackIconSize: 54
                            fallbackIconColor: Qt.rgba(1, 1, 1, 0.25)
                        }

                        // 1px Hairline Border Overlay
                        Rectangle {
                            anchors.fill: parent
                            radius: 8
                            color: "transparent"
                            border.color: Qt.rgba(1, 1, 1, 0.12)
                            border.width: 1
                            z: 2
                        }
                    }

                    // 2. Album Details & Metadata Column
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 8

                        // Badge: ALBUM / SINGLE / EP
                        Rectangle {
                            height: 22
                            width: badgeText.implicitWidth + 14
                            radius: 4
                            color: Qt.rgba(1, 1, 1, 0.12)

                            Text {
                                id: badgeText
                                anchors.centerIn: parent
                                text: (root.albumMetadata && root.albumMetadata.type ? root.albumMetadata.type : I18n.tr("TUYỂN TẬP", "ALBUM")).toUpperCase()
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.bold: true
                                color: "#ffffff"
                            }
                        }

                        // Album Title (Big & Bold)
                        Text {
                            Layout.fillWidth: true
                            text: root.albumMetadata ? (root.albumMetadata.title || root.albumMetadata.name || "") : ""
                            font.family: Theme.fontFamily
                            font.pixelSize: 26
                            font.bold: true
                            color: Theme.textPrimary
                            elide: Text.ElideRight
                            maximumLineCount: 2
                            wrapMode: Text.Wrap
                        }

                        // Subtitle: Artist • Year • Track count • Duration
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: root.albumMetadata ? (root.albumMetadata.artist || I18n.tr("Nghệ sĩ chưa rõ", "Unknown Artist")) : ""
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.bold: true
                                color: "#ffffff"
                            }

                            Text {
                                visible: root.albumMetadata && !!root.albumMetadata.year
                                text: "•"
                                color: Theme.textSecondary
                                font.pixelSize: 12
                            }

                            Text {
                                visible: root.albumMetadata && !!root.albumMetadata.year
                                text: root.albumMetadata ? root.albumMetadata.year : ""
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                color: Theme.textSecondary
                            }

                            Text {
                                text: "•"
                                color: Theme.textSecondary
                                font.pixelSize: 12
                            }

                            Text {
                                text: (root.sortedTracks ? root.sortedTracks.length : 0) + I18n.tr(" bài hát", " songs")
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                color: Theme.textSecondary
                            }

                            Text {
                                visible: root.albumMetadata && !!root.albumMetadata.duration
                                text: "•"
                                color: Theme.textSecondary
                                font.pixelSize: 12
                            }

                            Text {
                                visible: root.albumMetadata && !!root.albumMetadata.duration
                                text: root.albumMetadata ? root.albumMetadata.duration : ""
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                color: Theme.textSecondary
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.albumMetadata ? root.albumMetadata.description : ""
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: Theme.textSecondary
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            visible: text !== ""
                        }
                    }
                }

                // Normal View Header: Playlists / Search / Online Playlist (identical compact geometry to Timeline)
                ColumnLayout {
                    id: headerGrid
                    Layout.fillWidth: true
                    visible: root.albumMetadata === null
                    spacing: 4
                    readonly property bool showSwitcher: root.isDownloadsView && !root.showLibraryRail
                    readonly property bool switcherInline: showSwitcher
                        && (normalTitleText.implicitWidth + normalCompactInline.implicitWidth + 16 <= width)

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Text {
                            id: normalTitleText
                            Layout.alignment: Qt.AlignVCenter
                            elide: Text.ElideRight
                            text: {
                                if (!root.isDownloadsView) return root.sectionTitle;
                                if (root.downloadsSubTab === "playlists") return I18n.tr("Danh sách phát", "Playlists");
                                if (root.downloadsSubTab === "favorites") return I18n.tr("Bài hát yêu thích", "Favorite Songs");
                                return I18n.tr("Đã tải", "Downloaded");
                            }
                            font.family: Theme.fontFamily
                            font.pixelSize: (!root.isDownloadsView || root.showLibraryRail) ? 28 : 24
                            font.bold: true
                            color: Theme.textPrimary
                        }

                        Item { Layout.fillWidth: true }

                        LibraryCompactBar {
                            id: normalCompactInline
                            visible: headerGrid.showSwitcher && headerGrid.switcherInline
                            Layout.alignment: Qt.AlignVCenter
                            accentColor: root.accentColor
                            activeTab: root.downloadsSubTab
                            compactLabels: headerGrid.width < 640
                            onTabRequested: key => root.downloadsSubTab = key
                        }

                        Text {
                            visible: !root.isDownloadsView && !root.isLoading
                            text: (root.sortedTracks ? root.sortedTracks.length + I18n.tr(" bài", " tracks") : "")
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.bold: true
                            color: Theme.textSecondary
                            Layout.alignment: Qt.AlignVCenter
                        }
                    }

                    // Subtitle count for Playlists when Mochy is open (matches Timeline + Mochy header rhythm)
                    Text {
                        visible: headerGrid.showSwitcher && root.downloadsSubTab === "playlists"
                        readonly property int plCount: (root.customPlaylists ? root.customPlaylists.length : 0) + (root.favoritePlaylists ? root.favoritePlaylists.length : 0)
                        text: plCount + I18n.tr(" danh sách", plCount === 1 ? " playlist" : " playlists")
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: Theme.textSecondary
                    }

                    LibraryCompactBar {
                        visible: headerGrid.showSwitcher && !headerGrid.switcherInline
                        Layout.topMargin: 6
                        Layout.alignment: Qt.AlignLeft
                        accentColor: root.accentColor
                        activeTab: root.downloadsSubTab
                        compactLabels: true
                        onTabRequested: key => root.downloadsSubTab = key
                    }
                }

                // Unified Toolbar: Play All, Shuffle Play, Sort Options
                RowLayout {
                    Layout.fillWidth: true
                    // The library timeline has its own control row; this toolbar serves playlists opened from search
                    visible: root.isPlaylistView && root.sortedTracks && root.sortedTracks.length > 0
                    spacing: 12

                    // Primary Play All Button (Emerald Green Solid)
                    Rectangle {
                        id: playBtn
                        implicitHeight: 36
                        implicitWidth: playRow.implicitWidth + 28
                        Layout.preferredHeight: 36
                        Layout.preferredWidth: implicitWidth
                        radius: 8
                        color: playH.hovered ? Qt.lighter(root.accentColor, 1.15) : root.accentColor
                        scale: playH.hovered ? 1.03 : 1.0
                        Behavior on scale { NumberAnimation { duration: 100 } }
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Row {
                            id: playRow
                            anchors.centerIn: parent
                            spacing: 8

                            AppIcon {
                                source: "../assets/icons/media-playback-start-symbolic.svg"
                                iconSize: 15
                                anchors.verticalCenter: parent.verticalCenter
                                color: (root.accentColor.r * 0.299 + root.accentColor.g * 0.587 + root.accentColor.b * 0.114) > 0.6 ? "#0c0d10" : "#ffffff"
                            }

                            Text {
                                text: I18n.tr("Phát", "Play")
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                                color: (root.accentColor.r * 0.299 + root.accentColor.g * 0.587 + root.accentColor.b * 0.114) > 0.6 ? "#0c0d10" : "#ffffff"
                            }
                        }

                        HoverHandler { id: playH }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.playAllRequested()
                        }
                    }

                    // Shuffle Play Button (Unified SSOT)
                    ShuffleButton {
                        id: shuffleBtn
                        implicitHeight: 36
                        Layout.preferredHeight: 36
                        Layout.preferredWidth: implicitWidth
                        accentColor: root.accentColor
                        text: I18n.tr("Phát ngẫu nhiên", "Shuffle")
                        onClicked: root.shufflePlayRequested()
                    }

                    // Add All to Queue Button
                    Rectangle {
                        id: queueBtn
                        implicitHeight: 36
                        implicitWidth: queueRow.implicitWidth + 28
                        Layout.preferredHeight: 36
                        Layout.preferredWidth: implicitWidth
                        radius: 18
                        visible: root.albumMetadata !== null || root.isPlaylistView
                        color: qH.hovered ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(1, 1, 1, 0.08)
                        border.color: Qt.rgba(1, 1, 1, 0.15)
                        border.width: 1
                        scale: qH.hovered ? 1.03 : 1.0
                        Behavior on scale { NumberAnimation { duration: 100 } }

                        Row {
                            id: queueRow
                            anchors.centerIn: parent
                            spacing: 8

                            AppIcon {
                                source: "../assets/icons/list-add-symbolic.svg"
                                iconSize: 15
                                anchors.verticalCenter: parent.verticalCenter
                                color: "#ffffff"
                            }

                            Text {
                                text: I18n.tr("Hàng đợi", "Queue")
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                                color: "#ffffff"
                            }
                        }

                        HoverHandler { id: qH }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.addAlbumToQueueRequested(root.sortedTracks)
                        }
                    }

                    // Download Entire Album Button
                    Rectangle {
                        id: dlAlbBtn
                        implicitHeight: 36
                        implicitWidth: dlAlbRow.implicitWidth + 28
                        Layout.preferredHeight: 36
                        Layout.preferredWidth: implicitWidth
                        radius: 18
                        visible: root.albumMetadata !== null && (!root.albumMetadata.isLocal)
                        color: dlAlbH.hovered ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(1, 1, 1, 0.08)
                        border.color: Qt.rgba(1, 1, 1, 0.15)
                        border.width: 1
                        scale: dlAlbH.hovered ? 1.03 : 1.0
                        Behavior on scale { NumberAnimation { duration: 100 } }

                        Row {
                            id: dlAlbRow
                            anchors.centerIn: parent
                            spacing: 8

                            AppIcon {
                                source: "../assets/icons/download-symbolic.svg"
                                iconSize: 15
                                anchors.verticalCenter: parent.verticalCenter
                                color: "#ffffff"
                            }

                            Text {
                                text: I18n.tr("Tải tuyển tập", "Download Album")
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                                color: "#ffffff"
                            }
                        }

                        HoverHandler { id: dlAlbH }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.downloadAlbumRequested(root.sortedTracks)
                        }
                    }

                    // Favorite / Like Playlist Button (when viewing a playlist or album)
                    Rectangle {
                        id: favPlBtn
                        readonly property string currentPlId: (typeof win !== "undefined" && win.activePlaylistId) ? win.activePlaylistId : (root.albumMetadata ? (root.albumMetadata.id || root.albumMetadata.browseId) : "")
                        readonly property bool isFav: (typeof win !== "undefined" && win.isPlaylistFavorite) 
                                                      ? win.isPlaylistFavorite(favPlBtn.currentPlId)
                                                      : false
                        implicitHeight: 36
                        implicitWidth: favPlRow.implicitWidth + 28
                        Layout.preferredHeight: 36
                        Layout.preferredWidth: implicitWidth
                        radius: 18
                        visible: root.isPlaylistView || root.albumMetadata !== null
                        color: isFav 
                               ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.22)
                               : (favPlH.hovered ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(1, 1, 1, 0.08))
                        border.color: isFav ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.5) : Qt.rgba(1, 1, 1, 0.15)
                        border.width: 1
                        scale: favPlH.hovered ? 1.03 : 1.0
                        Behavior on scale { NumberAnimation { duration: 100 } }
                        Behavior on color { ColorAnimation { duration: 150 } }
                        Behavior on border.color { ColorAnimation { duration: 150 } }

                        Row {
                            id: favPlRow
                            anchors.centerIn: parent
                            spacing: 8

                            AppIcon {
                                source: "../assets/icons/emblem-favorite-symbolic.svg"
                                iconSize: 15
                                anchors.verticalCenter: parent.verticalCenter
                                color: favPlBtn.isFav ? root.accentColor : "#ffffff"
                            }

                            Text {
                                text: favPlBtn.isFav ? I18n.tr("Đã thích", "Favorited") : I18n.tr("Yêu thích", "Favorite")
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                                color: favPlBtn.isFav ? root.accentColor : "#ffffff"
                            }
                        }

                        HoverHandler { id: favPlH }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var pid = favPlBtn.currentPlId;
                                var plObj = {
                                    id: pid,
                                    playlistId: pid,
                                    browseId: pid,
                                    title: root.sectionTitle || (root.albumMetadata ? (root.albumMetadata.title || root.albumMetadata.name) : I18n.tr("Danh sách phát", "Playlist")),
                                    name: root.sectionTitle || (root.albumMetadata ? (root.albumMetadata.title || root.albumMetadata.name) : I18n.tr("Danh sách phát", "Playlist")),
                                    subtitle: root.albumMetadata ? (root.albumMetadata.artist || "") : "",
                                    artist: root.albumMetadata ? (root.albumMetadata.artist || "") : "",
                                    image: (root.albumMetadata && root.albumMetadata.image) ? root.albumMetadata.image : (root.sortedTracks && root.sortedTracks.length > 0 ? (root.sortedTracks[0].image || "") : ""),
                                    type: root.albumMetadata ? "album" : "playlist",
                                    trackCount: root.sortedTracks ? root.sortedTracks.length : 0,
                                    tracks: root.sortedTracks || []
                                };
                                root.toggleFavoritePlaylistRequested(plObj);
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Modern Minimalist Dropdown Pill for Sort (Liquid Glass Dynamic Accent Tint)
                    Rectangle {
                        id: sortDropdownBtn
                        visible: !root.isLibraryTimeline
                        implicitHeight: 34
                        implicitWidth: sortBtnRow.implicitWidth + 24
                        Layout.preferredHeight: 34
                        Layout.preferredWidth: implicitWidth
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        radius: 17
                        color: sortPopover.isOpen 
                               ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.22) 
                               : (sortBtnH.hovered 
                                  ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.14) 
                                  : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.08))
                        border.color: sortPopover.isOpen 
                                      ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.65) 
                                      : (sortBtnH.hovered 
                                         ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.38) 
                                         : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.20))
                        border.width: 1
                        scale: sortBtnH.hovered && !sortPopover.isOpen ? 1.02 : 1.0
                        Behavior on scale { NumberAnimation { duration: 100 } }
                        Behavior on color { ColorAnimation { duration: 150 } }
                        Behavior on border.color { ColorAnimation { duration: 150 } }

                        Row {
                            id: sortBtnRow
                            anchors.centerIn: parent
                            spacing: 7

                            AppIcon {
                                source: "../assets/icons/view-sort-symbolic.svg"
                                iconSize: 13
                                anchors.verticalCenter: parent.verticalCenter
                                color: (sortPopover.isOpen || sortBtnH.hovered) 
                                       ? root.accentColor 
                                       : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.90)
                                Behavior on color { ColorAnimation { duration: 120 } }
                            }

                            Text {
                                text: {
                                    if (root.sortBy === "recent") return I18n.tr("Mới nhất", "Latest");
                                    if (root.sortBy === "oldest") return I18n.tr("Cũ nhất", "Oldest");
                                    if (root.sortBy === "title") return I18n.tr("Tên A-Z", "Title A-Z");
                                    if (root.sortBy === "artist") return I18n.tr("Nghệ sĩ", "Artist");
                                    if (root.sortBy === "duration") return I18n.tr("Thời lượng", "Duration");
                                    return I18n.tr("Sắp xếp", "Sort");
                                }
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                                color: (sortPopover.isOpen || sortBtnH.hovered) ? root.accentColor : "#ffffff"
                                Behavior on color { ColorAnimation { duration: 120 } }
                            }

                            AppIcon {
                                source: "../assets/icons/go-down-symbolic.svg"
                                iconSize: 9
                                anchors.verticalCenter: parent.verticalCenter
                                color: sortPopover.isOpen 
                                       ? root.accentColor 
                                       : (sortBtnH.hovered ? root.accentColor : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.70))
                                rotation: sortPopover.isOpen ? 180 : 0
                                Behavior on rotation { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                Behavior on color { ColorAnimation { duration: 120 } }
                            }
                        }

                        HoverHandler { id: sortBtnH }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (sortPopover.isOpen) {
                                    sortPopover.isOpen = false;
                                } else {
                                    var pt = sortDropdownBtn.mapToItem(root, 0, sortDropdownBtn.height + 6);
                                    sortPopover.targetX = Math.max(12, Math.min(pt.x + sortDropdownBtn.width - sortPopover.popoverWidth, root.width - sortPopover.popoverWidth - 12));
                                    sortPopover.targetY = pt.y;
                                    sortPopover.isOpen = true;
                                }
                            }
                        }
                    }
                }

                // Skeleton Lazy Loading Grid (Pure Visual Shimmer, Matching TrackCard 176x250 Grid)
                BonesHost {
                    Layout.fillWidth: true
                    visible: root.isLoading
                    implicitHeight: skeletonFlow.implicitHeight

                    Flow {
                        id: skeletonFlow
                        width: parent.width
                        spacing: 16

                        Repeater {
                            model: [
                                { tw: 120, sw: 80 },
                                { tw: 140, sw: 95 },
                                { tw: 110, sw: 75 },
                                { tw: 130, sw: 85 },
                                { tw: 125, sw: 90 },
                                { tw: 135, sw: 80 },
                                { tw: 115, sw: 70 },
                                { tw: 145, sw: 100 },
                                { tw: 120, sw: 85 },
                                { tw: 130, sw: 75 }
                            ]

                            SkeletonTrackCard {
                                titleWidth: modelData.tw
                                subtitleWidth: modelData.sw
                            }
                        }
                    }
                }

                Text {
                    visible: !root.isLoading && (!root.sortedTracks || root.sortedTracks.length === 0) && (!root.isDownloadsView || root.downloadsSubTab === "tracks") && root.searchQuery.trim() === ""
                    text: root.isPlaylistView ? I18n.pick("grid.emptyPlaylist", ["Danh sách phát này đang trống. Thêm bài hát bằng menu chuột phải!", "Danh sách này còn trống trơn. Chuột phải vào bài hát để thêm vào nhé!", "Vắng như chùa Bà Đanh. Chuột phải vào bài hát để thêm!", "Trống như ví cuối tháng. Chuột phải vào bài hát để thêm nhạc!", "Chưa có bài nào ở đây. Chuột phải vào bài hát để rủ nó vào!", "Danh sách đang chờ bài đầu tiên. Chuột phải vào bài hát để thêm!", "Ở đây hơi bị trống. Chuột phải vào bài hát là thêm được ngay!"], ["This playlist is empty. Add songs using the context menu on any song!", "This playlist is bare. Right-click any song to add it!", "Quiet as a library. Right-click a song to add it!", "Empty as a wallet at month's end. Right-click a song to add music!", "No songs here yet. Right-click a song to invite it in!", "Waiting for its first song. Right-click any song to add it!", "Pretty empty in here. Right-click a song to add it right away!"]) : I18n.pick("grid.emptySearch", ["Không tìm thấy bài hát nào. Nhập vào thanh tìm kiếm để khám phá!", "Không thấy bài nào. Gõ vào thanh tìm kiếm thử xem!", "Bài hát đi trốn hết rồi. Gõ vào thanh tìm kiếm để lùng nhé!", "Ở đây chưa có gì. Gõ tên bài vào thanh tìm kiếm nhé!", "Tìm hoài không ra. Thử một cái tên khác trên thanh tìm kiếm xem!", "Trống trơn. Gõ vào thanh tìm kiếm, nhạc sẽ tới!", "U là trời, chẳng có bài nào. Gõ vào thanh tìm kiếm đi!"], ["No tracks found. Type in search bar to explore online tracks!", "No songs here. Try the search bar!", "The songs are all hiding. Use the search bar to find them!", "Nothing here yet. Type a song name in the search bar!", "Can't find it. Try another name in the search bar!", "All empty. Type in the search bar and the music will come!", "Oh no, not a single song. Try the search bar!"])
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    color: Theme.textSecondary
                }

                // Custom Playlists Grid (when in Downloads view and Playlists sub-tab is selected)
                Flow {
                    Layout.fillWidth: true
                    spacing: 16
                    visible: root.isDownloadsView && root.downloadsSubTab === "playlists" && root.albumMetadata === null

                    // 1. Create New Playlist Card
                    Rectangle {
                        width: 176
                        height: 250
                        radius: Theme.radiusCard
                        color: createCardMouse.containsMouse ? Qt.rgba(1.0, 1.0, 1.0, 0.06) : Qt.rgba(1.0, 1.0, 1.0, 0.02)
                        border.color: createCardMouse.containsMouse ? root.accentColor : Qt.rgba(1.0, 1.0, 1.0, 0.12)
                        border.width: 1

                        Behavior on color { ColorAnimation { duration: 120 } }
                        Behavior on border.color { ColorAnimation { duration: 120 } }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 12

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: width
                                radius: 10
                                color: createCardMouse.containsMouse 
                                       ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.18) 
                                       : Qt.rgba(255, 255, 255, 0.04)
                                border.color: Qt.rgba(255, 255, 255, 0.1)
                                border.width: 1

                                Behavior on color { ColorAnimation { duration: 150 } }

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 8

                                    Rectangle {
                                        Layout.alignment: Qt.AlignHCenter
                                        width: 44
                                        height: 44
                                        radius: 22
                                        color: root.accentColor   // solid badge, dark glyph

                                        AppIcon {
                                            anchors.centerIn: parent
                                            source: "../assets/icons/list-add-symbolic.svg"
                                            iconSize: 20
                                            color: "#14100a"
                                        }
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 3

                                Text {
                                    Layout.fillWidth: true
                                    text: I18n.tr("Tạo danh sách mới", "Create Playlist")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                    color: createCardMouse.containsMouse ? root.accentColor : "#ffffff"
                                    elide: Text.ElideRight
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: I18n.tr("Thêm bài hát tùy thích", "Add favorite tracks")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    color: Theme.textSecondary
                                    elide: Text.ElideRight
                                }
                            }

                            Item { Layout.fillHeight: true }
                        }

                        MouseArea {
                            id: createCardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.createPlaylistRequested([])
                        }
                    }

                    // 1b. Action Card: Nhập từ Spotify
                    Rectangle {
                        id: spotifyImportCard
                        width: 176
                        height: 250
                        radius: Theme.radiusCard
                        color: spotifyCardMouse.containsMouse ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.12) : Qt.rgba(1.0, 1.0, 1.0, 0.02)
                        border.color: spotifyCardMouse.containsMouse ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.4) : Qt.rgba(1.0, 1.0, 1.0, 0.06)
                        border.width: 1

                        Behavior on color { ColorAnimation { duration: 150 } }
                        Behavior on border.color { ColorAnimation { duration: 150 } }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 12

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: width
                                radius: 10
                                color: spotifyCardMouse.containsMouse 
                                       ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.22) 
                                       : Qt.rgba(255, 255, 255, 0.04)
                                border.color: Qt.rgba(255, 255, 255, 0.1)
                                border.width: 1

                                Behavior on color { ColorAnimation { duration: 150 } }

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 8

                                    Rectangle {
                                        Layout.alignment: Qt.AlignHCenter
                                        width: 44
                                        height: 44
                                        radius: 22
                                        color: root.accentColor   // solid badge, dark glyph

                                        AppIcon {
                                            anchors.centerIn: parent
                                            source: "../assets/icons/media-playlist-consecutive-symbolic.svg"
                                            iconSize: 20
                                            color: "#14100a"
                                        }
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 3

                                Text {
                                    Layout.fillWidth: true
                                    text: I18n.tr("Nhập từ Spotify", "Import from Spotify")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                    color: spotifyCardMouse.containsMouse ? root.accentColor : "#ffffff"
                                    elide: Text.ElideRight
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: I18n.tr("Chuyển giao danh sách phát", "Transfer playlist")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    color: Theme.textSecondary
                                    elide: Text.ElideRight
                                }
                            }

                            Item { Layout.fillHeight: true }
                        }

                        MouseArea {
                            id: spotifyCardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.spotifyImportRequested()
                        }
                    }

                    // 2. Playlists Cards
                    Repeater {
                        model: root.customPlaylists

                        Rectangle {
                            id: plCard
                            readonly property var plData: modelData
                            width: 176
                            height: 250
                            radius: Theme.radiusCard
                            color: plCardMouse.containsMouse ? Qt.rgba(1.0, 1.0, 1.0, 0.06) : Qt.rgba(1.0, 1.0, 1.0, 0.02)
                            border.color: plCardMouse.containsMouse ? Qt.rgba(1.0, 1.0, 1.0, 0.18) : Qt.rgba(1.0, 1.0, 1.0, 0.06)
                            border.width: 1

                            Behavior on color { ColorAnimation { duration: 120 } }
                            Behavior on border.color { ColorAnimation { duration: 120 } }

                            // Card Background Click Area (z: 0)
                            NotchDragArea {
                                id: plCardMouse
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton
                                ghostAnchor: plCard
                                dragPayload: (plData) ? ({ kind: "playlist", item: plData, title: plData.title || plData.name || "",
                                                         image: plData.cover || plData.thumbnail || plData.image || "" }) : null
                                onTapped: root.playlistSelected(plData)
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 10
                                z: 1

                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: width

                                    PlaylistCollageThumbnail {
                                        anchors.fill: parent
                                        radius: 10
                                        customCover: plData.customCover || ""
                                        tracks: plData.tracks || []
                                        playlistTitle: plData.title || plData.name || ""
                                        accentColor: root.accentColor
                                    }

                                    // Floating Quick Play Button on Hover (z: 20)
                                    Rectangle {
                                        id: plPlayBtn
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        anchors.margins: 8
                                        width: 36
                                        height: 36
                                        radius: 18
                                        color: plPlayMouse.containsMouse ? Qt.lighter(root.accentColor, 1.15) : root.accentColor
                                        opacity: (plCardMouse.containsMouse || plPlayMouse.containsMouse) && (plData.tracks && plData.tracks.length > 0) ? 1.0 : 0.0
                                        scale: plPlayMouse.containsMouse ? 1.08 : 1.0
                                        z: 20

                                        Behavior on opacity { NumberAnimation { duration: 150 } }
                                        Behavior on scale { NumberAnimation { duration: 150 } }
                                        Behavior on color { ColorAnimation { duration: 150 } }

                                        AppIcon {
                                            anchors.centerIn: parent
                                            source: "../assets/icons/media-playback-start-symbolic.svg"
                                            iconSize: 14
                                            color: (root.accentColor.r * 0.299 + root.accentColor.g * 0.587 + root.accentColor.b * 0.114) > 0.6 ? "#0c0d10" : "#ffffff"
                                        }

                                        MouseArea {
                                            id: plPlayMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            preventStealing: true
                                            onClicked: mouse => {
                                                mouse.accepted = true;
                                                root.playPlaylistRequested(plData, false);
                                            }
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 3

                                    Text {
                                        Layout.fillWidth: true
                                        text: plData.title || plData.name || I18n.tr("Danh sách phát", "Playlist")
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        font.weight: Font.Bold
                                        color: plCardMouse.containsMouse ? root.accentColor : "#ffffff"
                                        elide: Text.ElideRight
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: (plData.trackCount || (plData.tracks ? plData.tracks.length : 0)) + " " + I18n.tr("bài hát", "tracks")
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        color: Theme.textSecondary
                                        elide: Text.ElideRight
                                    }
                                }

                                Item { Layout.fillHeight: true }
                            }
                        }
                    }
                }

                // Saved playlists (hearted from YouTube Music / Spotify) live with the other playlists,
                // so Favorites holds songs only
                Text {
                    visible: savedPlaylistsFlow.visible
                    Layout.topMargin: 18
                    text: I18n.tr("Đã lưu", "Saved")
                    font.family: Theme.fontFamily
                    font.pixelSize: 20
                    font.bold: true
                    color: Theme.textPrimary
                }
                Flow {
                    id: savedPlaylistsFlow
                    Layout.fillWidth: true
                    spacing: 16
                    visible: root.isDownloadsView && root.downloadsSubTab === "playlists" && root.albumMetadata === null && root.favoritePlaylists && root.favoritePlaylists.length > 0

                    Repeater {
                        model: root.favoritePlaylists

                        Rectangle {
                            id: favPlCard
                            readonly property var plData: modelData
                            width: 176
                            height: 250
                            radius: Theme.radiusCard
                            color: favCardMouse.containsMouse ? Qt.rgba(1.0, 1.0, 1.0, 0.06) : Qt.rgba(1.0, 1.0, 1.0, 0.02)
                            border.color: favCardMouse.containsMouse ? root.accentColor : Qt.rgba(1.0, 1.0, 1.0, 0.06)
                            border.width: 1
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Behavior on border.color { ColorAnimation { duration: 120 } }

                            // Base Card Click Area (z: 0)
                            NotchDragArea {
                                id: favCardMouse
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton
                                ghostAnchor: favPlCard
                                dragPayload: (modelData) ? ({ kind: "playlist", item: modelData, title: modelData.title || modelData.name || "",
                                                         image: modelData.cover || modelData.thumbnail || modelData.image || "" }) : null
                                onTapped: root.playlistSelected(modelData)
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 10
                                z: 1

                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: width

                                    RoundedImage {
                                        id: favImg
                                        anchors.fill: parent
                                        radius: 10
                                        source: {
                                            if (!modelData) return "";
                                            var s = modelData.image || modelData.thumbnail || "";
                                            return (s.startsWith("/") && !s.startsWith("file://")) ? ("file://" + s) : s;
                                        }
                                        fillMode: Image.PreserveAspectCrop
                                        autoCropBlackBars: true
                                        sourceSize: Qt.size(360, 360)
                                        asynchronous: true
                                        fallbackIcon: "../assets/icons/emblem-favorite-symbolic.svg"
                                        fallbackIconSize: 42
                                        fallbackIconColor: root.accentColor
                                    }

                                    // 1px Hairline Border Overlay
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 10
                                        color: "transparent"
                                        border.color: Qt.rgba(1, 1, 1, 0.12)
                                        border.width: 1
                                        z: 2
                                    }

                                    // Top-Right Remove/Toggle Heart Button (z: 20)
                                    Rectangle {
                                        id: favHBtn
                                        width: 32
                                        height: 32
                                        radius: 16
                                        color: favHBtnMouse.containsMouse 
                                               ? Qt.rgba(244/255, 63/255, 94/255, 0.28) 
                                               : Qt.rgba(0, 0, 0, 0.70)
                                        border.color: favHBtnMouse.containsMouse ? "#f43f5e" : root.accentColor
                                        border.width: 1
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.margins: 6
                                        visible: favCardMouse.containsMouse || favHBtnMouse.containsMouse
                                        scale: favHBtnMouse.containsMouse ? 1.12 : 1.0
                                        Behavior on scale { NumberAnimation { duration: 100 } }
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        Behavior on border.color { ColorAnimation { duration: 120 } }
                                        z: 20

                                        AppIcon {
                                            anchors.centerIn: parent
                                            source: "../assets/icons/emblem-favorite-symbolic.svg"
                                            iconSize: 14
                                            color: favHBtnMouse.containsMouse ? "#f43f5e" : root.accentColor
                                            Behavior on color { ColorAnimation { duration: 120 } }
                                        }

                                        MouseArea {
                                            id: favHBtnMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            preventStealing: true
                                            onClicked: mouse => {
                                                mouse.accepted = true;
                                                root.toggleFavoritePlaylistRequested(modelData);
                                            }
                                        }
                                    }

                                    // Bottom-Right Play Button on Hover (z: 20)
                                    Rectangle {
                                        id: favPlayBtn
                                        width: 38
                                        height: 38
                                        radius: 19
                                        color: favPlayMouse.containsMouse ? Qt.lighter(root.accentColor, 1.15) : root.accentColor
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        anchors.margins: 6
                                        visible: favCardMouse.containsMouse || favPlayMouse.containsMouse
                                        scale: favPlayMouse.containsMouse ? 1.08 : 1.0
                                        Behavior on scale { NumberAnimation { duration: 100 } }
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        z: 20

                                        AppIcon {
                                            anchors.centerIn: parent
                                            anchors.horizontalCenterOffset: 1
                                            source: "../assets/icons/media-playback-start-symbolic.svg"
                                            iconSize: 16
                                            color: (root.accentColor.r * 0.299 + root.accentColor.g * 0.587 + root.accentColor.b * 0.114) > 0.6 ? "#0c0d10" : "#ffffff"
                                        }

                                        MouseArea {
                                            id: favPlayMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            preventStealing: true
                                            onClicked: mouse => {
                                                mouse.accepted = true;
                                                root.playlistSelected(modelData);
                                            }
                                        }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.title || modelData.name || I18n.tr("Danh sách phát", "Playlist")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.bold: true
                                    color: Theme.textPrimary
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: {
                                        var sub = modelData.artist || modelData.subtitle || I18n.tr("Danh sách phát", "Playlist");
                                        var cnt = modelData.trackCount ? (" • " + modelData.trackCount + I18n.tr(" bài", " tracks")) : "";
                                        return sub + cnt;
                                    }
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    color: Theme.textSecondary
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }

                                Item { Layout.fillHeight: true }
                            }
                        }
                    }
                }



                // Grid of tracks (Online searches, or playlists with no hero album)
                Flow {
                    id: trackCardFlow
                    Layout.fillWidth: true
                    spacing: 16
                    visible: !root.isLoading && (!root.isDownloadsView || root.albumMetadata !== null) && !(root.isDownloadsView && (root.downloadsSubTab === "favorites" || root.downloadsSubTab === "playlists"))

                    Repeater {
                        model: trackCardFlow.visible ? root.sortedTracks : []

                        TrackCard {
                            track: modelData
                            accentColor: root.accentColor
                            staggerIndex: index
                            isPlaying: root.currentTrack && root.currentTrack.path === modelData.path && root.isPlaying
                            isSelectionMode: root.isSelectionMode
                            isSelected: root.isTrackSelected(modelData)
                            onSelectionToggled: trk => root.toggleTrackSelection(trk)
                            onPlayRequested: trk => root.trackPlayRequested(trk)
                            onDetailsRequested: trk => root.trackDetailsRequested(trk)
                            onContextMenuRequested: (trk, gx, gy) => root.trackContextMenuRequested(trk, gx, gy)
                        }
                    }
                }
            }
        }
    } // end contentStage

    // Automatically dismiss sort popover if user scrolls
    Connections {
        target: scrollArea
        function onContentYChanged() {
            if (sortPopover.isOpen) sortPopover.isOpen = false;
        }
    }
    ScrollEdgeFade {
        flickable: timelineList
        when: root.isLibraryTimeline
        fadeLength: 40
    }
    ScrollEdgeFade {
        flickable: scrollArea
        when: !root.isLibraryTimeline
        fadeLength: 40
    }


    // Empty state overlay for Favorite Songs & Playlists (Dead-Center Optical Alignment)
    Item {
        id: favEmptyOverlay
        anchors.top: parent.top
        anchors.topMargin: 84
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 100
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: root.showLibraryRail ? libraryRail.width + 28 : 0
        visible: root.isDownloadsView && root.downloadsSubTab === "favorites" && (!root.tracks || root.tracks.length === 0) && root.albumMetadata === null
        z: 10

        EmptyState {
            anchors.centerIn: parent
            width: Math.min(parent.width - 32, 340)
            icon: "../assets/icons/material/ms-favorite-fill.svg"
            shape: "flower"
            accentColor: root.accentColor
            title: I18n.pick("favorites.empty", ["Chưa có bài hát yêu thích", "Chưa thả tim bài nào", "Tim chưa rung động vì bài nào", "Chưa tìm được chân ái à?", "Thả tim đi, đừng keo thế", "Chưa có bài nào lọt vào tim", "Còn độc thân, chưa thương bài nào"], ["No favorite songs yet", "No hearts given yet", "No song has moved you yet", "Haven't found the one yet?", "Go on, don't be stingy with hearts", "No song has stolen your heart yet", "Still single, no song to love yet"])
            description: I18n.tr("Nhấn biểu tượng Trái tim trên thanh phát nhạc để lưu các bài hát bạn yêu thích vào đây.", "Click the Heart icon on the player bar to save your favorite songs here.")
        }
    }

    // Sort Popover Overlay (LiquidGlass / Frosted Dark Glass Dropdown - SettingsModal Parity)
    Item {
        id: sortPopover
        anchors.fill: parent
        z: 9999
        visible: opacity > 0.001
        opacity: isOpen ? 1.0 : 0.0
        enabled: isOpen

        Behavior on opacity {
            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
        }

        property bool isOpen: false
        property real targetX: 0
        property real targetY: 0
        readonly property real popoverWidth: 154

        // Backdrop to dismiss popover when clicking anywhere outside
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            preventStealing: true
            onClicked: sortPopover.isOpen = false
        }

        // Popover Card
        Item {
            id: sortCardWrapper
            x: sortPopover.targetX
            y: sortPopover.targetY
            width: sortPopover.popoverWidth
            height: sortMenuCol.implicitHeight + 10

            scale: sortPopover.isOpen ? 1.0 : 0.94
            transformOrigin: Item.TopRight
            Behavior on scale {
                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
            }

            // Layer 1: Ambient Base Layer (Opaque foundation to completely prevent underlying track borders from shining through)
            Rectangle {
                anchors.fill: parent
                radius: 10
                color: "#0d0e15"
            }

            // Layer 2: Liquid Glass Card (Matching SettingsModal style in Image 2)
            Rectangle {
                anchors.fill: parent
                radius: 10
                color: Qt.rgba(0.06 + root.accentColor.r * 0.08, 0.06 + root.accentColor.g * 0.08, 0.08 + root.accentColor.b * 0.12, 0.96)
                border.color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.35)
                border.width: 1

                Column {
                    id: sortMenuCol
                    anchors.top: parent.top
                    anchors.topMargin: 5
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 3

                    readonly property var sortOptions: [
                        { key: "recent", name: I18n.tr("Mới nhất", "Latest") },
                        { key: "oldest", name: I18n.tr("Cũ nhất", "Oldest") },
                        { key: "title", name: I18n.tr("Tên A-Z", "Title A-Z") },
                        { key: "artist", name: I18n.tr("Nghệ sĩ", "Artist") },
                        { key: "duration", name: I18n.tr("Thời lượng", "Duration") }
                    ]

                    Repeater {
                        model: sortMenuCol.sortOptions
                        delegate: Rectangle {
                            width: sortMenuCol.width - 10
                            anchors.horizontalCenter: parent.horizontalCenter
                            height: 32
                            radius: 7
                            color: (root.sortBy === modelData.key)
                                   ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.26)
                                   : (sortItemMouse.containsMouse ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.14) : "transparent")
                            border.color: (root.sortBy === modelData.key)
                                          ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45)
                                          : (sortItemMouse.containsMouse ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25) : "transparent")
                            border.width: 1

                            Behavior on color { ColorAnimation { duration: 100 } }
                            Behavior on border.color { ColorAnimation { duration: 100 } }

                            Item {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 10

                                Text {
                                    anchors.left: parent.left
                                    anchors.right: sortCheckIcon.left
                                    anchors.rightMargin: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.name
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.bold: root.sortBy === modelData.key
                                    color: (root.sortBy === modelData.key) ? "#ffffff" : (sortItemMouse.containsMouse ? "#ffffff" : Qt.rgba(255, 255, 255, 0.85))
                                    elide: Text.ElideRight
                                }

                                AppIcon {
                                    id: sortCheckIcon
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: "../assets/icons/emblem-ok-symbolic.svg"
                                    iconSize: 11
                                    color: root.accentColor
                                    visible: root.sortBy === modelData.key
                                }
                            }

                            MouseArea {
                                id: sortItemMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.sortBy = modelData.key;
                                    sortPopover.isOpen = false;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

