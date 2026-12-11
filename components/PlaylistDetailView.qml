import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import QtQuick.Effects
import "."

Rectangle {
    id: root
    color: "transparent"

    property var playlist: null
    property var currentTrack: null
    property bool isPlaying: false
    property bool isLoadingAudio: false
    property color accentColor: Theme.accent

    signal backRequested()
    signal playAllRequested(var tracks)
    signal shuffleRequested(var tracks)
    signal editRequested(var playlist)
    signal deleteRequested(string plId)
    signal trackPlayRequested(var track, int index, var trackList)
    signal removeTrackRequested(string plId, var track)
    signal trackContextMenuRequested(var track, real globalX, real globalY)
    signal addTracksRequested(var playlist)
    signal reorderTrackRequested(string plId, int fromIndex, int toIndex)
    // Library rail (same column as Favorites / Downloaded)
    signal libraryTabRequested(string key)
    signal otherPlaylistRequested(var playlist)
    signal createPlaylistRequested()
    readonly property bool showLibraryRail: width >= 900
    readonly property bool liteMode: typeof win !== "undefined" && win && Boolean(win.liteMode)

    onPlaylistChanged: {
        if (scrollArea) scrollArea.positionViewAtBeginning();
        if (root.visible) triggerDetailReveal();
    }
    onVisibleChanged: {
        if (visible) triggerDetailReveal();
    }

    function triggerDetailReveal() {
        if (root.liteMode) {
            detailStage.opacity = 1.0;
            detailSlide.y = 0;
            return;
        }
        detailRevealAnim.restart();
    }

    // Square icon button shared with the library rows: hairline at rest, accent on hover, Muted Rose for danger
    component PlIconButton: Rectangle {
        id: ib
        property string icon: ""
        property string tip: ""
        property bool danger: false
        signal clicked()
        implicitWidth: 40
        implicitHeight: 40
        Layout.preferredWidth: 40
        Layout.preferredHeight: 40
        radius: 10
        opacity: enabled ? 1 : 0.4
        color: ib.danger ? (ibHover.hovered ? Qt.rgba(0.937, 0.267, 0.267, 0.24) : Qt.rgba(0.957, 0.247, 0.369, 0.12))
                         : (ibHover.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.12) : "transparent")
        border.width: 1
        border.color: ib.danger ? (ibHover.hovered ? Qt.rgba(0.937, 0.267, 0.267, 0.48) : Qt.rgba(0.957, 0.247, 0.369, 0.26))
                                : (ibHover.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45) : Qt.rgba(1, 1, 1, 0.16))
        Behavior on color { ColorAnimation { duration: 140 } }
        Behavior on border.color { ColorAnimation { duration: 140 } }
        Accessible.role: Accessible.Button
        Accessible.name: ib.tip
        AppIcon {
            anchors.centerIn: parent
            source: ib.icon
            iconSize: 15
            color: ib.danger ? (ibHover.hovered ? "#ffe4e6" : "#fda4af") : "#ffffff"
        }
        HoverHandler { id: ibHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: ib.clicked() }
        ToolTip.visible: ibHover.hovered && ib.tip !== ""
        ToolTip.delay: 450
        ToolTip.text: ib.tip
    }

    // Kept in step with a Spotify playlist by Spotify sync (backend/spotify_sync.py)
    readonly property bool spotifyLinked: !!(root.playlist && root.playlist.spotifyLink)
    readonly property var spotifyLink: root.spotifyLinked ? root.playlist.spotifyLink : null
    // A saved album, or a playlist someone else owns: Spotify lets nobody change it from here
    readonly property bool spotifyAlbum: root.spotifyLinked && root.spotifyLink.kind === "album"
    readonly property bool spotifyReadOnly: root.spotifyLinked
        && (root.spotifyLink.editable === false || (root.spotifyLink.editable === undefined && !root.spotifyLink.owned))

    readonly property var playlistTracks: {
        if (!playlist || !playlist.tracks) return [];
        if (playlist.tracks.length !== undefined) return playlist.tracks;
        return [];
    }

    readonly property string totalDurationFormatted: {
        var totalSecs = 0;
        for (var i = 0; i < playlistTracks.length; i++) {
            var t = playlistTracks[i];
            if (t && t.duration) {
                if (typeof t.duration === "number") {
                    totalSecs += t.duration;
                } else if (typeof t.duration === "string") {
                    var parts = t.duration.split(":");
                    if (parts.length === 2) {
                        totalSecs += parseInt(parts[0]) * 60 + parseInt(parts[1]);
                    } else if (parts.length === 3) {
                        totalSecs += parseInt(parts[0]) * 3600 + parseInt(parts[1]) * 60 + parseInt(parts[2]);
                    }
                }
            }
        }
        if (totalSecs <= 0) return "";
        var mins = Math.floor(totalSecs / 60);
        var hrs = Math.floor(mins / 60);
        var remMins = mins % 60;
        if (hrs > 0) {
            return hrs + I18n.tr(" giờ ", " hr ") + (remMins > 0 ? (remMins + I18n.tr(" phút", " min")) : "");
        }
        return mins + I18n.tr(" phút", " min");
    }

    LibraryRail {
        id: libraryRail
        visible: root.showLibraryRail
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: 20
        anchors.bottomMargin: 96
        width: 248
        accentColor: root.accentColor
        activeTab: ""
        activePlaylistId: root.playlist ? (root.playlist.id || root.playlist.playlistId || "") : ""
        favoritesCount: (typeof win !== "undefined" && win && win.likedTracksList) ? win.likedTracksList.length : 0
        downloadedCount: (typeof win !== "undefined" && win && win.allTracks) ? win.allTracks.length : 0
        playlists: (typeof win !== "undefined" && win && win.customPlaylists) ? win.customPlaylists : []
        savedCount: (typeof win !== "undefined" && win && win.favoritePlaylists) ? win.favoritePlaylists.length : 0
        onTabRequested: key => root.libraryTabRequested(key)
        onPlaylistRequested: pl => root.otherPlaylistRequested(pl)
        onCreatePlaylistRequested: root.createPlaylistRequested()
    }

    ParallelAnimation {
        id: detailRevealAnim
        NumberAnimation { target: detailStage; property: "opacity"; from: 0.25; to: 1.0; duration: 170; easing.type: Easing.OutExpo }
        NumberAnimation { target: detailSlide; property: "y"; from: 8; to: 0; duration: 180; easing.type: Easing.OutExpo }
    }

    Item {
        id: detailStage
        anchors.fill: parent
        anchors.margins: 20
        anchors.leftMargin: root.showLibraryRail ? libraryRail.width + 28 : 20
        transform: Translate { id: detailSlide; y: 0 }

        ListView {
            id: scrollArea
            anchors.fill: parent
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            cacheBuffer: 360
            topMargin: 2
            spacing: 2
            model: root.visible ? root.playlistTracks : []

            onOriginYChanged: {
                if (atYBeginning || Math.abs(contentY - originY) < 80) positionViewAtBeginning();
            }
            Component.onCompleted: Qt.callLater(positionViewAtBeginning)

            ScrollBar.vertical: LiquidScrollBar {}

            header: ColumnLayout {
                id: mainCol
                width: Math.max(0, scrollArea.width - 12)
                spacing: 24

            // Top Navigation when left rail folds away (Mochy open): same compact bar as Favorites/Downloaded
            RowLayout {
                Layout.fillWidth: true
                visible: !root.showLibraryRail
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 10
                    color: backArea.containsMouse ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.12) : "transparent"
                    border.color: backArea.containsMouse ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45) : Qt.rgba(1, 1, 1, 0.16)
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: root.liteMode ? 1 : 140 } }
                    Behavior on border.color { ColorAnimation { duration: root.liteMode ? 1 : 140 } }

                    AppIcon {
                        anchors.centerIn: parent
                        source: "../assets/icons/go-previous-symbolic.svg"
                        iconSize: 15
                        color: backArea.containsMouse ? "#ffffff" : Qt.rgba(255, 255, 255, 0.8)
                    }

                    MouseArea {
                        id: backArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.backRequested()
                    }
                }

                Text {
                    text: I18n.tr("Danh sách phát", "Playlists")
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: Qt.rgba(255, 255, 255, 0.65)
                }

                Item { Layout.fillWidth: true }

                LibraryCompactBar {
                    accentColor: root.accentColor
                    activeTab: "playlists"
                    compactLabels: mainCol.width < 640
                    onTabRequested: key => root.libraryTabRequested(key)
                }
            }

            // Hero Header Row: Collage/Cover + Metadata + Action Buttons
            RowLayout {
                Layout.fillWidth: true
                spacing: root.showLibraryRail ? 24 : 18

                // Large Artwork (scales slightly when Mochy side panel is open so actions breathe)
                PlaylistCollageThumbnail {
                    readonly property real artDim: root.showLibraryRail ? 170 : 136
                    Layout.preferredWidth: artDim
                    Layout.preferredHeight: artDim
                    width: artDim
                    height: artDim
                    radius: root.showLibraryRail ? 16 : 12
                    playlistCover: root.playlist ? (root.playlist.image || root.playlist.thumbnail || "") : ""
                    customCover: root.playlist ? (root.playlist.customCover || "") : ""
                    tracks: root.playlistTracks
                    playlistTitle: root.playlist ? (root.playlist.title || root.playlist.name || "") : ""
                    accentColor: root.accentColor
                }

                // Metadata Column
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    // Title
                    Text {
                        Layout.fillWidth: true
                        text: root.playlist ? (root.playlist.title || root.playlist.name || I18n.tr("Danh sách phát", "Playlist")) : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: root.showLibraryRail ? 28 : 24
                        font.weight: Font.Bold
                        color: "#ffffff"
                        elide: Text.ElideRight
                    }

                    // One meta line: where it comes from, then size. Source in the accent, facts muted.
                    Row {
                        spacing: 8
                        Rectangle {
                            visible: root.spotifyLinked
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18; height: 18; radius: 5
                            color: root.accentColor
                            AppIcon {
                                anchors.centerIn: parent
                                source: "../assets/icons/spotify-link.svg"
                                iconSize: 11
                                color: "#14100a"
                            }
                            HoverHandler { id: linkHover }
                            ToolTip.visible: linkHover.hovered
                            ToolTip.text: I18n.tr("Đồng bộ với Spotify", "Synced with Spotify")
                            ToolTip.delay: 300
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.spotifyAlbum ? I18n.tr("Album trên Spotify", "Album on Spotify")
                                  : root.spotifyReadOnly ? I18n.tr("Playlist của người khác trên Spotify", "Someone else's Spotify playlist")
                                  : I18n.tr("Danh sách phát của bạn", "Your playlist")
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: root.accentColor
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "·  " + root.playlistTracks.length + I18n.tr(" bài", root.playlistTracks.length === 1 ? " song" : " songs")
                                  + (root.totalDurationFormatted !== "" ? "  ·  " + root.totalDurationFormatted : "")
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            color: Qt.rgba(1, 1, 1, 0.62)
                        }
                    }

                    // Description (if present)
                    Text {
                        Layout.fillWidth: true
                        visible: root.playlist && root.playlist.description && root.playlist.description.length > 0
                        text: root.playlist ? (root.playlist.description || "") : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        color: Theme.textSecondary
                        elide: Text.ElideRight
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                    }

                    // Why edits here stay here, said once in plain muted text (no chip)
                    Text {
                        visible: root.spotifyReadOnly
                        Layout.fillWidth: true
                        text: root.spotifyAlbum ? I18n.tr("Spotify không cho sửa album, nên thay đổi ở đây chỉ lưu trong Nutsty.", "Spotify doesn't allow editing albums, so changes here stay in Nutsty.")
                                                : I18n.tr("Playlist này không phải của bạn, nên thay đổi ở đây chỉ lưu trong Nutsty.", "This playlist isn't yours, so changes here stay in Nutsty.")
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: Qt.rgba(1, 1, 1, 0.5)
                        elide: Text.ElideRight
                    }

                    // Action row, same language as the library: one solid Play, the rest are quiet icon buttons
                    RowLayout {
                        Layout.topMargin: 8
                        spacing: 8

                        Rectangle {
                            id: playBtn
                            readonly property bool hasTracks: root.playlistTracks.length > 0
                            enabled: hasTracks
                            opacity: hasTracks ? 1 : 0.4
                            Layout.preferredHeight: 40
                            Layout.preferredWidth: playRow.implicitWidth + 32
                            radius: 10
                            color: playHover.hovered ? Qt.lighter(root.accentColor, 1.1) : root.accentColor
                            scale: playTap.pressed ? 0.96 : 1
                            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                            Accessible.role: Accessible.Button
                            Accessible.name: playText.text
                            Row {
                                id: playRow
                                anchors.centerIn: parent
                                spacing: 8
                                AppIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: "../assets/icons/media-playback-start-symbolic.svg"
                                    iconSize: 15
                                    color: "#14100a"
                                }
                                Text {
                                    id: playText
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: I18n.tr("Phát", "Play")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 14
                                    font.weight: Font.Bold
                                    color: "#14100a"
                                }
                            }
                            HoverHandler { id: playHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { id: playTap; onTapped: root.playAllRequested(root.playlistTracks) }
                        }
                        PlIconButton {
                            enabled: playBtn.hasTracks
                            icon: "../assets/icons/media-playlist-shuffle-symbolic.svg"
                            tip: I18n.tr("Phát ngẫu nhiên", "Shuffle play")
                            onClicked: root.shuffleRequested(root.playlistTracks)
                        }
                        PlIconButton {
                            Layout.leftMargin: 8
                            icon: "../assets/icons/list-add-symbolic.svg"
                            tip: I18n.tr("Thêm bài", "Add songs")
                            onClicked: root.addTracksRequested(root.playlist)
                        }
                        PlIconButton {
                            icon: "../assets/icons/accessories-text-editor-symbolic.svg"
                            tip: I18n.tr("Sửa tên và ảnh bìa", "Edit name and cover")
                            onClicked: root.editRequested(root.playlist)
                        }
                        PlIconButton {
                            danger: true
                            icon: "../assets/icons/user-trash-symbolic.svg"
                            tip: I18n.tr("Xóa danh sách phát", "Delete playlist")
                            onClicked: if (root.playlist) root.deleteRequested(root.playlist.id || root.playlist.playlistId)
                        }
                    }
                }
            }

            // Empty State (Centered in Viewport - ui-layout-design-rules)
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: plEmptyState.implicitHeight + 80
                Layout.topMargin: Math.max(30, (scrollArea.height - 240) / 4)
                visible: root.playlistTracks.length === 0

                EmptyState {
                    id: plEmptyState
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 32, 340)
                    icon: "../assets/icons/material/ms-library_music-fill.svg"
                    shape: "puffy"
                    accentColor: root.accentColor
                    title: I18n.pick("playlist.empty", ["Danh sách phát chưa có bài hát nào", "Trống trơn, thêm bài vào nhé", "Danh sách mới tinh, chưa bóc tem", "Chờ bài đầu tiên ghé chơi", "Vắng như chùa Bà Đanh", "Thêm vài bài cho có không khí", "Danh sách đẹp đó, chỉ thiếu nhạc thôi"], ["This playlist has no tracks yet", "All empty, add a few songs", "Brand new, still in the wrapper", "Waiting for its first song", "Quiet as a library", "Add a few songs to warm it up", "Nice playlist, just missing the music"])
                    description: I18n.tr("Tìm kiếm bài hát yêu thích để thêm ngay vào danh sách phát này", "Search and add your favorite songs directly to this playlist")
                    actionText: I18n.tr("Tìm & thêm bài hát", "Search & Add Songs")
                    onActionClicked: root.addTracksRequested(root.playlist)
                }
            }

            // Bottom breathing room between the hero header and the first track row
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 4
                visible: root.playlistTracks.length > 0
            }
        }

            // Virtualized track rows (60fps on large Spotify/custom playlists)
            delegate: Item {
                id: plRowItem
                required property var modelData
                required property int index
                width: Math.max(0, scrollArea.width - 12)
                height: 52

                readonly property var trk: modelData
                readonly property bool isCurrent: {
                    if (!root.currentTrack || !trk) return false;
                    if (root.currentTrack.path && trk.path && root.currentTrack.path === trk.path) return true;
                    if (root.currentTrack.videoId && trk.videoId && root.currentTrack.videoId === trk.videoId) return true;
                    return false;
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 8
                    // Same row language as the library: hover tint, accent hairline on the playing song
                    color: rowMouse.containsMouse ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.08) : "transparent"
                    border.width: 1
                    border.color: isCurrent ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45)
                                  : (rowMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : "transparent")

                    Behavior on color { ColorAnimation { duration: 100 } }

                    // dragged up, the song goes to the notch's "Sắp phát" (#13)
                    NotchDragArea {
                        id: rowMouse
                        anchors.fill: parent
                        ghostAnchor: parent
                        dragPayload: trk ? ({ kind: "track", item: trk, title: trk.title || trk.name || "",
                                              image: trk.image || trk.cover || trk.thumbnail || trk.artUrl || "" }) : null
                        onTapped: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                var pos = rowMouse.mapToItem(null, mouse.x, mouse.y);
                                root.trackContextMenuRequested(trk, pos.x, pos.y);
                            } else {
                                root.trackPlayRequested(trk, plRowItem.index, root.playlistTracks);
                            }
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 14
                        spacing: 12
                        z: 1

                        // Index Number or Play/Pause Indicator
                        Item {
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24

                            CircularSpinner {
                                anchors.centerIn: parent
                                visible: isCurrent && root.isLoadingAudio
                                size: 14
                                strokeWidth: 2.0
                                color: root.accentColor
                            }

                            AppIcon {
                                anchors.centerIn: parent
                                visible: isCurrent && !root.isLoadingAudio && root.isPlaying
                                source: "../assets/icons/audio-volume-high-symbolic.svg"
                                iconSize: 14
                                color: root.accentColor
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: !isCurrent || (!root.isLoadingAudio && !root.isPlaying)
                                text: String(plRowItem.index + 1)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: isCurrent ? root.accentColor : Theme.textMuted
                            }
                        }

                        // Track Artwork (RoundedImage)
                        RoundedImage {
                            Layout.preferredWidth: 38
                            Layout.preferredHeight: 38
                            radius: 6
                            source: trk ? (trk.image || trk.cover || trk.thumbnail || "") : ""
                            sourceSize: Qt.size(76, 76)
                            asynchronous: true
                            initialsText: trk ? (trk.title || trk.name || "") : ""
                        }

                        // Title and Artist
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                Layout.fillWidth: true
                                text: trk ? (trk.title || trk.name || "") : ""
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: isCurrent ? root.accentColor : "#ffffff"
                                elide: Text.ElideRight
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    Layout.fillWidth: true
                                    text: trk ? (trk.artist || "") : ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    color: Theme.textSecondary
                                    elide: Text.ElideRight
                                }

                                // Added in Nutsty, not on the Spotify side of a linked playlist
                                Text {
                                    visible: root.spotifyLinked && trk && !trk.spotifyId
                                    text: I18n.tr("Chỉ có trên Nutsty", "Only in Nutsty")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    color: Theme.textMuted
                                }
                            }
                        }

                        // Duration (Fixed width + AlignRight to keep column strictly aligned)
                        Text {
                            Layout.preferredWidth: 46
                            Layout.alignment: Qt.AlignVCenter
                            horizontalAlignment: Text.AlignRight
                            text: {
                                if (!trk || !trk.duration) return "";
                                if (typeof trk.duration === "number") {
                                    var m = Math.floor(trk.duration / 60);
                                    var s = Math.floor(trk.duration % 60);
                                    return m + ":" + (s < 10 ? "0" : "") + s;
                                }
                                return String(trk.duration);
                            }
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: Theme.textMuted
                        }

                        // Action Buttons Container (Fixed width 88px prevents column shifting)
                        Item {
                            Layout.preferredWidth: 88
                            Layout.preferredHeight: 28
                            Layout.alignment: Qt.AlignVCenter

                            Row {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 4

                                // Move Up Button (↑)
                                Rectangle {
                                    width: 26
                                    height: 26
                                    radius: 13
                                    visible: plRowItem.index > 0
                                    opacity: (rowMouse.containsMouse || upArea.containsMouse) ? 1.0 : 0.0
                                    color: upArea.containsMouse ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25) : "transparent"
                                    border.color: upArea.containsMouse ? root.accentColor : "transparent"
                                    border.width: 1

                                    Behavior on opacity { NumberAnimation { duration: 120 } }
                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    AppIcon {
                                        anchors.centerIn: parent
                                        source: "../assets/icons/go-up-symbolic.svg"
                                        iconSize: 13
                                        color: upArea.containsMouse ? root.accentColor : Qt.rgba(255, 255, 255, 0.6)
                                    }

                                    MouseArea {
                                        id: upArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.playlist && plRowItem.index > 0) {
                                                root.reorderTrackRequested(root.playlist.id || root.playlist.playlistId, plRowItem.index, plRowItem.index - 1);
                                            }
                                        }
                                    }
                                }

                                // Move Down Button (↓)
                                Rectangle {
                                    width: 26
                                    height: 26
                                    radius: 13
                                    visible: plRowItem.index < root.playlistTracks.length - 1
                                    opacity: (rowMouse.containsMouse || downArea.containsMouse) ? 1.0 : 0.0
                                    color: downArea.containsMouse ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25) : "transparent"
                                    border.color: downArea.containsMouse ? root.accentColor : "transparent"
                                    border.width: 1

                                    Behavior on opacity { NumberAnimation { duration: 120 } }
                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    AppIcon {
                                        anchors.centerIn: parent
                                        source: "../assets/icons/go-down-symbolic.svg"
                                        iconSize: 13
                                        color: downArea.containsMouse ? root.accentColor : Qt.rgba(255, 255, 255, 0.6)
                                    }

                                    MouseArea {
                                        id: downArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.playlist && plRowItem.index < root.playlistTracks.length - 1) {
                                                root.reorderTrackRequested(root.playlist.id || root.playlist.playlistId, plRowItem.index, plRowItem.index + 1);
                                            }
                                        }
                                    }
                                }

                                // Remove Track Button (Muted Rose hover)
                                Rectangle {
                                    width: 28
                                    height: 28
                                    radius: 14
                                    color: remArea.containsMouse ? Qt.rgba(244, 63, 94, 0.2) : "transparent"
                                    opacity: rowMouse.containsMouse || remArea.containsMouse ? 1.0 : 0.0

                                    Behavior on opacity { NumberAnimation { duration: 120 } }
                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    AppIcon {
                                        anchors.centerIn: parent
                                        source: "../assets/icons/user-trash-symbolic.svg"
                                        iconSize: 13
                                        color: remArea.containsMouse ? "#f43f5e" : Qt.rgba(255, 255, 255, 0.6)
                                    }

                                    MouseArea {
                                        id: remArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.playlist) {
                                                root.removeTrackRequested(root.playlist.id || root.playlist.playlistId, trk);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            footer: Item {
                width: scrollArea.width
                height: 100
            }
        }
    } // end detailStage
    ScrollEdgeFade {
        flickable: scrollArea
        fadeLength: 40
    }
}
