import QtQuick
import QtQuick.Effects
import "../../../components"

// The whole Home screen of Nutsty (notch header over the real HomeFeedView), on the trailer's
// wallpaper, fed with invented songs, friends and drawn covers. render_lyrics.py drives `t`.
Item {
    id: win
    property real zoom: 1
    width: 1276 * zoom
    height: 816 * zoom

    property int preset: 0
    property string lang: "vi"
    property real t: 0
    property color backdrop: "transparent"
    property string fakeAppDir: ""
    readonly property color accentColor: "#deb06c"
    function startSystemMove() {}
    readonly property bool vi: lang === "vi"
    readonly property bool isWindowEffectivelyActive: true   // PlayerBarBottom blurs only for an active window
    function cover(i) { return Qt.resolvedUrl(i ? "demo-cover-" + i + ".jpg" : "demo-cover.jpg").toString(); }

    function song(i, title, artist) {
        return { id: "demo" + i, type: "track", title: title, name: title, artist: artist,
                 subtitle: artist, image: cover(i), path: "demo://" + i, aspectRatio: "1:1", videoId: "demo" + i, source: "YouTube Music" };
    }
    readonly property var mixes: [
        song(0, vi ? "Phố Đêm" : "City Lights", "Minh Anh, Bảo Ngọc"),
        song(7, vi ? "Nắng Sớm" : "Early Sun", "Hạ Vy"),
        song(8, vi ? "Biển Xanh" : "Blue Tide", "Lam Phong"),
        song(9, vi ? "Hẹn Mai" : "See You Tomorrow", "Nhật Minh"),
        song(10, vi ? "Mùa Hoa" : "Bloom", "Hoài Vi"),
        song(11, vi ? "Chiều Vàng" : "Golden Hour", "Bảo Ngọc"),
        song(12, vi ? "Mây Tím" : "Violet Sky", "Minh Anh"),
        song(13, vi ? "Lửa Nhỏ" : "Little Flame", "Lam Phong")
    ]
    readonly property var grid: [
        song(14, vi ? "Gió Ngược" : "Headwind", "Hạ Vy"),
        song(15, vi ? "Ga Cuối" : "Last Stop", "Nhật Minh"),
        song(16, vi ? "Hồ Thu" : "Autumn Lake", "Hoài Vi"),
        song(17, vi ? "Đèn Lồng" : "Lanterns", "Minh Anh"),
        song(18, vi ? "Mưa Rào" : "Summer Rain", "Lam Phong"),
        song(1, vi ? "Phố Đêm (Acoustic)" : "City Lights (Acoustic)", "Minh Anh"),
        song(2, vi ? "Đêm Nay Phố Lạ" : "Strange Streets Tonight", "Lam Phong"),
        song(3, vi ? "Phố Mùa Đông" : "Winter Avenue", "Hạ Vy"),
        song(4, vi ? "Đèn Đường" : "Streetlamp", "Bảo Ngọc"),
        song(5, vi ? "Đêm Ven Sông" : "Riverside Night", "Nhật Minh"),
        song(6, vi ? "Chuyến Xe Cuối" : "Last Bus Home", "Lam Phong"),
        song(9, vi ? "Hẹn Mai" : "See You Tomorrow", "Nhật Minh")
    ]
    readonly property var sections: [
        { title: vi ? "Bài trộn cho bạn" : "Mixed for you", subtitle: "", type: "album_carousel", items: mixes },
        { title: vi ? "Thịnh hành cho bạn" : "Trending for you", subtitle: "", type: "track_grid", items: grid },
        { title: vi ? "Mới phát hành" : "New releases", subtitle: "", type: "album_carousel", items: mixes.slice().reverse() }
    ]
    readonly property var friends: [
        { name: "Minh Anh", avatar: Qt.resolvedUrl("friend-1.jpg").toString(), email: "minhanh@demo", is_online: true, note_text: vi ? "Nghe bài này đi" : "Play this one", track: mixes[0] },
        { name: "Bảo Ngọc", avatar: Qt.resolvedUrl("friend-2.jpg").toString(), email: "baongoc@demo", is_online: true, note_text: vi ? "Chill cuối tuần" : "Weekend chill", track: mixes[5] },
        { name: "Hoài Vi", avatar: Qt.resolvedUrl("friend-3.jpg").toString(), email: "hoaivi@demo", is_online: false, note_text: vi ? "Ai nghe cùng không" : "Anyone listening?", track: mixes[4] },
        { name: "Lam Phong", avatar: Qt.resolvedUrl("friend-4.jpg").toString(), email: "lamphong@demo", is_online: true, note_text: "", track: mixes[2] }
    ]

    Item {
        id: stage
        width: 1276
        height: 816
        scale: win.zoom
        transformOrigin: Item.TopLeft
        clip: true

        Item {
        id: surface
        anchors.fill: parent
        // the wallpaper behind the window (the desktop behind Nutsty's glass)
        Item {
            id: backdropStack
            anchors.fill: parent
            // the trailer's own black silk, so the window sits on the same cloth as the scenes around it
            Image {
                anchors.fill: parent
                source: "../public/obsidian-silk.jpg"
                fillMode: Image.PreserveAspectCrop
                smooth: true
            }
            Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.25 }
        }

        HomeFeedView {
            anchors.fill: parent
            anchors.topMargin: 44
            backgroundSourceItem: backdropStack
            accentColor: win.accentColor
            moods: [{ title: "All", params: "" }, { title: "Relax", params: "" }, { title: "Feel good", params: "" },
                    { title: "Focus", params: "" }, { title: "Romance", params: "" }, { title: "Party", params: "" }]
            selectedMood: "All"
            sections: win.sections
            quickPicks: win.grid
            isLoading: false
            accountName: "Shiraori"
            accountThumb: Qt.resolvedUrl("user-avatar.png").toString()
            friendsNotes: win.friends
            likedCount: 128
            downloadsCount: 46
            myPlaylists: [{ id: "p1", title: vi ? "Đi làm" : "Commute", count: 32, image: cover(8) },
                          { id: "p2", title: vi ? "Đêm muộn" : "Late night", count: 21, image: cover(12) }]
            currentTrack: win.mixes[0]
            isPlaying: true
        }
        }

        PlayerBarBottom {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 16
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, parent.width - 32)
            height: 60
            z: 50
            backgroundSourceItem: surface
            currentTrack: win.mixes[0]
            resolvedSquareImage: win.cover(0)
            isPlaying: true
            isLiked: true
            currentTime: 62 + win.t
            totalDuration: 214
            volume: 72
            accentColor: win.accentColor
        }

        TopHeaderBar {
            width: parent.width
            notchMode: true
            frameHeight: 816
            currentView: "home"
            apiBase: "http://127.0.0.1:9"
            userAvatar: Qt.resolvedUrl("user-avatar.png").toString()
        }
    }
}
