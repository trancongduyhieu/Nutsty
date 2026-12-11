import QtQuick
import "../../../components"

// Nutsty's real notch (TopHeaderBar in notch mode), alone on a transparent window, with a scripted
// sequence of what it does. render_lyrics.py sets `t` each frame; each step fires once when `t`
// passes its time.
// preset 0: a song dropped in, friends joining, a chat line.
// preset 1: search: the source list, a query typed, demo results, one song picked.
// preset 2: a 24-hour note written in the notch: typed, its song swapped through search, posted.
Item {
    id: win
    property real zoom: 1
    readonly property real tall: preset >= 1 ? 520 : 240 // only the top strip: small enough for 4-6x
    width: 1276 * zoom
    height: tall * zoom

    property int preset: 0
    property string lang: "vi"
    property real t: 0
    property color backdrop: "transparent"
    property string fakeAppDir: ""
    readonly property color accentColor: "#deb06c"
    function startSystemMove() {}

    readonly property bool vi: lang === "vi"
    function cover(i) { return Qt.resolvedUrl(i ? "demo-cover-" + i + ".jpg" : "demo-cover.jpg").toString(); }

    readonly property var dropSteps: [
        [0.8, function () { header.pushTrackPeek("demo", vi ? "Phố Đêm" : "City Lights", "Minh Anh, Bảo Ngọc", cover(0)); }],
        [3.0, function () { header.pushToast(vi ? "Đã thêm vào Sắp phát" : "Added to Up next", "success"); }],
        [5.5, function () { header.perchPeers = [{ name: "Minh Anh", email: "minhanh@demo" }]; }],
        [6.3, function () { header.perchPeers = [{ name: "Minh Anh", email: "minhanh@demo" }, { name: "Bảo Ngọc", email: "baongoc@demo" }]; }],
        [7.6, function () { header.notchChat("Minh Anh", "", vi ? "Đoạn điệp khúc này hay quá" : "This chorus is so good", false); }]
    ]

    // demo results: invented songs and artists with drawn covers, never a real catalogue
    readonly property string query: vi ? "phố đêm" : "city lights"
    readonly property var demoSongs: [
        { title: vi ? "Phố Đêm" : "City Lights", artist: "Minh Anh, Bảo Ngọc", image: cover(0), videoId: "demo0" },
        { title: vi ? "Phố Đêm (Acoustic)" : "City Lights (Acoustic)", artist: "Minh Anh", image: cover(1), videoId: "demo1" },
        { title: vi ? "Đêm Nay Phố Lạ" : "Strange Streets Tonight", artist: "Lam Phong", image: cover(2), videoId: "demo2" },
        { title: vi ? "Phố Mùa Đông" : "Winter Avenue", artist: "Hạ Vy", image: cover(3), videoId: "demo3" },
        { title: vi ? "Đèn Đường" : "Streetlamp", artist: "Bảo Ngọc", image: cover(4), videoId: "demo4" },
        { title: vi ? "Đêm Ven Sông" : "Riverside Night", artist: "Nhật Minh", image: cover(5), videoId: "demo5" },
        { title: vi ? "Chuyến Xe Cuối" : "Last Bus Home", artist: "Lam Phong", image: cover(6), videoId: "demo6" }
    ]
    readonly property var demoArtists: [
        { name: "Minh Anh" }, { name: "Bảo Ngọc" }, { name: "Lam Phong" }, { name: "Hạ Vy" }, { name: "Nhật Minh" }
    ]
    property bool resultsIn: false
    function findCover(item, src) {
        if (item.hasOwnProperty("initialsText") && String(item.source) === src) return item;
        for (var i = 0; i < item.children.length; i++) {
            var hit = findCover(item.children[i], src);
            if (hit) return hit;
        }
        return null;
    }
    readonly property var searchSteps: [
        [0.5, function () { header.openNotchSearch(); }],
        [1.3, function () { header.sourceMenuOpen = true; }],
        [3.4, function () { header.sourceMenuOpen = false; }],
        [6.4, function () {
            var s = win.demoSongs[0];
            header.pickSearchSong(s, win.findCover(header, s.image));
        }]
    ]
    // stands in for PostNoteModal, which owns posting in the app
    QtObject {
        id: noteHost
        signal noteSubmitted(string text, var track)
        property string userName: "Shiraori"
        property string userAvatar: Qt.resolvedUrl("user-avatar.png").toString()
    }
    function findNoteBar(item) {
        if (item.hasOwnProperty("canPost") && typeof item.setText === "function") return item;
        for (var i = 0; i < item.children.length; i++) {
            var hit = findNoteBar(item.children[i]);
            if (hit) return hit;
        }
        return null;
    }
    readonly property string noteLine: vi ? "Bài này nghe lúc 2 giờ sáng là hết sảy" : "This one hits different at 2 a.m."
    readonly property string noteQuery: vi ? "đèn đường" : "streetlamp"
    readonly property var noteSteps: [
        [0.5, function () { header.openNoteComposer(noteHost, win.demoSongs[0]); }],
        [3.4, function () { header.pickNoteSong(); }],
        [5.4, function () { header.notchSearchCtl.songPicked(win.demoSongs[4], null); }],
        [6.6, function () { header.postNote(); }]
    ]
    readonly property var steps: preset === 2 ? noteSteps : preset === 1 ? searchSteps : dropSteps
    property int nextStep: 0
    onTChanged: {
        while (nextStep < steps.length && t >= steps[nextStep][0]) {
            steps[nextStep][1]();
            nextStep++;
        }
        if (preset === 2) {
            var bar = findNoteBar(header);
            var m = Math.max(0, Math.min(noteLine.length, Math.floor((t - 1.0) * 18)));
            if (bar && t >= 1.0 && t < 6.6 && bar.text !== noteLine.substring(0, m)) bar.setText(noteLine.substring(0, m));
            var c2 = header.notchSearchCtl;
            var q = Math.max(0, Math.min(noteQuery.length, Math.floor((t - 3.8) * 12)));
            if (t >= 3.8 && t < 5.4 && c2.query !== noteQuery.substring(0, q)) c2.query = noteQuery.substring(0, q);
            if (t >= 4.3 && t < 5.4) {
                if (c2.songs !== demoSongs) { c2.songs = demoSongs; c2.artists = demoArtists; }
                c2.loading = false; c2.error = ""; c2.shownQuery = noteQuery;
            }
            return;
        }
        if (preset !== 1) return;
        var ctl = header.notchSearchCtl;
        // the query is typed in, a letter at a time
        var n = Math.max(0, Math.min(query.length, Math.floor((t - 3.8) * 11)));
        if (t >= 3.8 && t < 6.4 && ctl.query !== query.substring(0, n)) ctl.query = query.substring(0, n);
        // the backend is not there (apiBase points nowhere): hand the list the demo answer instead
        if (t >= 4.2 && t < 6.4) {
            if (ctl.songs !== demoSongs) { ctl.songs = demoSongs; ctl.artists = demoArtists; }
            ctl.loading = false; ctl.error = ""; ctl.shownQuery = query;
        }
    }

    Item {
        width: 1276
        height: win.tall
        scale: win.zoom
        transformOrigin: Item.TopLeft

        TopHeaderBar {
            id: header
            width: parent.width
            notchMode: true
            frameHeight: win.tall
            currentView: "library"
            apiBase: "http://127.0.0.1:9"
            userAvatar: Qt.resolvedUrl("user-avatar.png").toString() // the owner's own picture
        }
    }
}
