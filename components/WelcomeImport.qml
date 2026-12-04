import QtQuick
import Quickshell

// Onboarding step between the mascot and the name page: bring your music in.
// Three services sit side by side and each connects on its own, through the same sign-in flows
// as Settings (the shell hands them over as `services`). A connected Spotify opens into its
// playlist covers, all picked, so one press syncs them. Nothing here is required: Continue always
// works, and a honey curtain sweeps across to the name page.
Item {
    id: root
    anchors.fill: parent

    property bool liteMode: false
    // From the shell (a mock in previews):
    //   googleState / spotifyState: "" | "busy" | "ok" | "error"; googleName, googleAvatar, googleMessage
    //   tidalLoggedIn, apiUrl, sync (SpotifySync)
    //   connectGoogle(), cancelGoogle(), connectSpotify(), cancelSpotify(), openUrl(url), refreshTidal()
    property var services: null

    property real t: 0
    property real wipe: 0
    readonly property real curtainSpan: 1.45
    readonly property real travel: 1 + curtainSpan
    readonly property bool sweeping: wipeAnim.running
    // once the curtain has covered the page, nothing of it may show as the curtain moves off
    readonly property bool covered: wipe >= 1
    property bool leaving: false

    // the curtain covers the page: the next step goes in underneath
    signal finished()

    readonly property string googleState: services ? services.googleState : ""
    readonly property string spotifyState: services ? services.spotifyState : ""
    readonly property var sync: services ? services.sync : null
    readonly property bool tidalOk: !!(services && services.tidalLoggedIn)

    // Tidal sign-in: "" idle, "starting", "pending" (waiting for the browser), "expired", "error"
    property string tidalLogin: ""
    property string tidalCode: ""

    // Spotify picks, seeded to everything once the list arrives
    property var picked: ({})
    property bool pickedLiked: true
    property bool committed: false
    property int choiceRetries: 0
    // the picked records turn while the sync is really running
    property real spin: 0
    FrameAnimation {
        running: root.visible && !root.liteMode && root.committed && !!(root.sync && root.sync.running)
        onTriggered: root.spin = (root.spin + frameTime * 200) % 360
    }

    readonly property var choiceList: sync && sync.choices ? sync.choices : []
    readonly property int pickedCount: {
        var n = 0;
        for (var i = 0; i < choiceList.length; i++) if (picked[choiceList[i].id]) n++;
        return n;
    }
    readonly property bool anyConnected: googleState === "ok" || spotifyState === "ok" || tidalOk

    function clamp(v, a, b) { return Math.max(a, Math.min(b, v)); }
    function phase(start, len) { return clamp((t - start) / len, 0, 1); }
    function ease(x) { var u = 1 - x; return 1 - u * u * u; }

    function show() {
        wipeAnim.stop();
        root.wipe = 0;
        root.leaving = false;
        root.committed = false;
        if (root.tidalLogin !== "pending") root.tidalLogin = "";
        root.t = root.liteMode ? 10 : 0;
        root.forceActiveFocus();
        if (root.spotifyState === "ok") root.loadChoices();
    }

    function proceed() {
        if (root.leaving) return;
        root.leaving = true;
        // a connected Spotify with its list on screen syncs what is picked, pressed or not
        if (root.spotifyState === "ok" && !root.committed && root.choiceList.length > 0) root.commit();
        if (root.liteMode) { root.finished(); return; }
        wipeAnim.restart();
    }

    SequentialAnimation {
        id: wipeAnim
        NumberAnimation { target: root; property: "wipe"; from: 0; to: 1; duration: 520; easing.type: Easing.InCubic }
        ScriptAction { script: root.finished() }
        NumberAnimation { target: root; property: "wipe"; to: root.travel; duration: 760; easing.type: Easing.OutCubic }
    }

    FrameAnimation {
        running: root.visible && !root.liteMode && root.t < 3
        onTriggered: root.t += frameTime
    }

    // --- Spotify playlists ----------------------------------------------------------------
    function loadChoices() {
        if (!root.sync || root.sync.choicesLoading) return;
        if (root.choiceList.length > 0) { root.seedPicks(); return; }
        root.sync.loadChoices();
    }

    function seedPicks() {
        var p = {};
        for (var i = 0; i < root.choiceList.length; i++) p[root.choiceList[i].id] = true;
        root.picked = p;
        root.pickedLiked = true;
    }

    function togglePick(id) {
        if (root.committed) return;
        var p = Object.assign({}, root.picked);
        p[id] = !p[id];
        root.picked = p;
    }

    function pickAll(on) {
        if (root.committed) return;
        var p = {};
        for (var i = 0; i < root.choiceList.length; i++) p[root.choiceList[i].id] = on;
        root.picked = p;
        root.pickedLiked = on;
    }

    function commit() {
        if (!root.sync || root.committed) return;
        var ids = [];
        for (var i = 0; i < root.choiceList.length; i++)
            if (root.picked[root.choiceList[i].id]) ids.push(root.choiceList[i].id);
        if (ids.length === 0 && !root.pickedLiked) return;
        root.committed = true;
        root.sync.confirmSelection(ids, root.pickedLiked);
    }

    onSpotifyStateChanged: if (spotifyState === "ok") { root.choiceRetries = 0; root.loadChoices(); }
    onChoiceListChanged: if (!root.committed) root.seedPicks()

    // the cookie is written a beat after the sign-in reports back: a first "no_cookie" gets retried
    Connections {
        target: root.sync
        function onChoicesErrorChanged() {
            if (root.sync.choicesError === "no_cookie" && root.spotifyState === "ok" && root.choiceRetries < 3) {
                root.choiceRetries++;
                choiceRetry.restart();
            }
        }
    }
    Timer { id: choiceRetry; interval: 1500; onTriggered: if (root.sync) root.sync.loadChoices() }

    function spotifyError(code) {
        if (code === "auth_expired") return I18n.tr("Phiên Spotify hết hạn rồi, đăng nhập lại nha.", "Your Spotify session expired, sign in again.");
        if (code === "rate_limited") return I18n.tr("Spotify đang bắt chờ, Nutsty sẽ tự thử lại.", "Spotify asked us to wait, Nutsty will retry on its own.");
        if (code === "no_cookie") return I18n.tr("Chưa thấy phiên Spotify, thử đăng nhập lại nha.", "No Spotify session yet, try signing in again.");
        return I18n.tr("Chưa lấy được danh sách playlist.", "Could not load your playlists.");
    }

    // --- Tidal sign-in: a link and a code, confirmed in the browser ---------------------------
    function tidalRequest(method, path, onDone) {
        var xhr = new XMLHttpRequest();
        var profile = (Quickshell.env("NUTSTY_PROFILE") || "").toLowerCase();
        xhr.open(method, (root.services ? root.services.apiUrl : "http://127.0.0.1:17890") + path
                 + "?profile=" + encodeURIComponent(profile));
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            var data = null;
            try { data = JSON.parse(xhr.responseText); } catch (e) {}
            onDone(xhr.status === 200 ? data : null);
        };
        if (method === "POST") xhr.setRequestHeader("Content-Type", "application/json");
        xhr.send(method === "POST" ? "{}" : null);
    }

    function startTidal() {
        root.tidalLogin = "starting";
        root.tidalRequest("POST", "/api/tidal/login/start", function(data) {
            if (!data || !data.url) { root.tidalLogin = "error"; return; }
            root.tidalCode = data.code || "";
            root.tidalLogin = "pending";
            if (root.services) root.services.openUrl(data.url);
            tidalPoll.restart();
        });
    }

    Timer {
        id: tidalPoll
        interval: 2000
        repeat: true
        onTriggered: root.tidalRequest("GET", "/api/tidal/login/poll", function(data) {
            if (root.tidalLogin !== "pending") return;
            var s = data ? data.state : "error";
            if (s === "pending") return;
            tidalPoll.stop();
            if (s === "ok") {
                root.tidalLogin = "";
                if (root.services) root.services.refreshTidal();
            } else {
                root.tidalLogin = (s === "expired") ? "expired" : "error";
            }
        })
    }

    Keys.onEscapePressed: root.proceed()
    Keys.onReturnPressed: root.proceed()
    Keys.onEnterPressed: root.proceed()

    // --- Layout ------------------------------------------------------------------------------
    readonly property real side: Math.max(28, width * 0.065)
    readonly property real listWidth: Math.min(580, width * 0.5)
    readonly property real copyWidth: Math.min(420, width - listWidth - side * 3)
    // both columns hang from one line, placed so the list with Spotify's crate open sits centred
    readonly property real expandedHeight: 410
    readonly property real stageTop: Math.max(side * 0.6, (height - expandedHeight) / 2)

    readonly property color cream: "#FFF4DC"
    readonly property color honey: Theme.accentGreen
    readonly property color ink: "#1A1408"
    readonly property color rose: Qt.rgba(244 / 255, 63 / 255, 94 / 255, 1)

    // a low warm light behind the services
    Canvas {
        visible: !root.covered
        anchors.fill: parent
        opacity: root.ease(root.phase(0, 0.8))
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d");
            ctx.reset();
            var cx = width - root.side - root.listWidth / 2, cy = height * 0.5;
            var g = ctx.createRadialGradient(cx, cy, 0, cx, cy, Math.max(width, height) * 0.55);
            g.addColorStop(0, "rgba(222, 176, 108, 0.18)");
            g.addColorStop(0.55, "rgba(164, 114, 50, 0.05)");
            g.addColorStop(1, "rgba(164, 114, 50, 0)");
            ctx.fillStyle = g;
            ctx.fillRect(0, 0, width, height);
        }
    }

    Column {
        id: copy
        visible: !root.covered
        x: root.side
        width: root.copyWidth
        // the title's first line sits level with the first service's name
        y: root.stageTop + 12
        spacing: 0

        Text {
            id: title
            readonly property real p: root.ease(root.phase(0.1, 0.5))
            width: parent.width
            wrapMode: Text.WordWrap
            text: I18n.tr("Nhạc của bạn đang ở đâu?", "Where does your music live?")
            color: root.cream
            font.family: Theme.fontFamily
            font.pixelSize: root.clamp(root.width * 0.036, 30, 46)
            font.weight: Font.Bold
            font.letterSpacing: -1.2
            lineHeight: 0.98
            opacity: p
            transform: Translate { y: (1 - title.p) * 18 }
        }

        Item { width: 1; height: 16 }

        Text {
            readonly property real p: root.ease(root.phase(0.25, 0.5))
            width: parent.width
            wrapMode: Text.WordWrap
            text: I18n.tr("Nối chỗ nào thì nhạc chỗ đó về Nutsty. Không xài cái nào thì cứ bỏ qua, mai mốt vào Cài đặt nối cũng được.",
                          "Connect a service and its music comes to Nutsty. Skip the ones you don't use, Settings has them all later.")
            color: Qt.rgba(1, 0.94, 0.84, 0.66)
            font.family: Theme.fontFamily
            font.pixelSize: 15
            lineHeight: 1.25
            opacity: p
        }

        Item { width: 1; height: 32 }

        Row {
            readonly property real p: root.ease(root.phase(0.5, 0.5))
            spacing: 20
            opacity: p

            HoneySlabButton {
                id: nextButton
                text: root.anyConnected ? I18n.tr("Tiếp tục", "Continue") : I18n.tr("Để sau", "Skip for now")
                enabled: !root.leaving
                onClicked: root.proceed()
            }
        }

        Item { width: 1; height: 14 }

        Text {
            text: I18n.tr("Esc để bỏ qua", "Esc to skip")
            color: Qt.rgba(1, 0.94, 0.84, 0.36)
            font.family: Theme.fontFamily
            font.pixelSize: 12
            opacity: root.ease(root.phase(0.7, 0.5))
        }
    }

    Column {
        id: list
        visible: !root.covered
        x: root.width - root.side - root.listWidth
        width: root.listWidth
        // fixed top: Spotify opening its crate grows the list downward, nothing above it moves
        y: root.stageTop
        spacing: 0

        ServiceRow {
            order: 0
            iconSource: Qt.resolvedUrl("../assets/icons/spotify-symbolic.svg")
            name: "Spotify"
            status: root.spotifyState
            detail: {
                if (root.spotifyState === "busy") return I18n.tr("Đăng nhập trên trình duyệt vừa mở rồi quay lại đây nha.", "Sign in on the browser that just opened, then come back.");
                if (root.spotifyState === "ok") return root.committed ? I18n.tr("Đã kết nối.", "Connected.") : I18n.tr("Đĩa nào ló ra thì đem về. Bấm bìa để cất lại.", "Records sticking out come along. Tap a sleeve to put one back.");
                if (root.spotifyState === "error") return I18n.tr("Chưa kết nối được Spotify. Thử lại nhé.", "Could not connect to Spotify. Try again.");
                return I18n.tr("Đem playlist và bài đã thích về, sau đó Nutsty tự giữ cho khớp.", "Bring your playlists and liked songs, Nutsty keeps them matched after.");
            }
            actionText: root.spotifyState === "busy" ? I18n.tr("Hủy", "Cancel")
                       : root.spotifyState === "error" ? I18n.tr("Thử lại", "Try again") : I18n.tr("Kết nối", "Connect")
            onAct: {
                if (!root.services) return;
                if (root.spotifyState === "busy") root.services.cancelSpotify();
                else root.services.connectSpotify();
            }

            // the covers, all picked: tap one to leave it out
            Item {
                id: picker
                width: parent.width
                readonly property bool open: root.spotifyState === "ok"
                readonly property real wanted: !open ? 0
                                              : (root.sync && root.sync.choicesLoading) || (root.choiceList.length === 0 && !(root.sync && root.sync.choicesError)) ? 56
                                              : (root.sync && root.sync.choicesError && root.choiceList.length === 0) ? 56
                                              : crate.height + 12 + footer.height + 4
                height: wanted
                clip: true
                Behavior on height { enabled: !root.liteMode; NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }

                Row {
                    visible: picker.open && root.choiceList.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    CircularSpinner {
                        visible: !!(root.sync && (root.sync.choicesLoading || choiceRetry.running))
                        size: 16; color: root.honey
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.sync && root.sync.choicesError && !choiceRetry.running
                              ? root.spotifyError(root.sync.choicesError)
                              : I18n.tr("Đang lấy danh sách playlist...", "Getting your playlists...")
                        color: root.sync && root.sync.choicesError && !choiceRetry.running ? "#fda4af" : Qt.rgba(1, 0.94, 0.84, 0.6)
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                    }
                    SmallButton {
                        visible: !!(root.sync && root.sync.choicesError && !root.sync.choicesLoading && !choiceRetry.running)
                        anchors.verticalCenter: parent.verticalCenter
                        text: I18n.tr("Thử lại", "Try again")
                        onClicked: { root.choiceRetries = 0; root.sync.loadChoices(); }
                    }
                }

                // the crate: one sleeve per playlist; a picked one has its record half out
                ListView {
                    id: crate
                    visible: root.choiceList.length > 0
                    width: parent.width
                    height: crate.sleeve + 28
                    orientation: ListView.Horizontal
                    clip: true
                    spacing: 0
                    boundsBehavior: Flickable.StopAtBounds
                    readonly property real sleeve: 84
                    readonly property real peek: 40
                    readonly property bool scrollable: contentWidth > width + 2
                    // Liked songs ride first, drawn rather than fetched
                    model: [{ id: "liked", liked: true }].concat(root.choiceList)
                    delegate: SleeveTile {
                        required property var modelData
                        liked: !!modelData.liked
                        title: modelData.liked ? I18n.tr("Bài đã thích", "Liked Songs") : (modelData.title || "")
                        image: modelData.liked ? "" : (modelData.image || "")
                        picked: modelData.liked ? root.pickedLiked : !!root.picked[modelData.id]
                        onToggled: {
                            if (modelData.liked) { if (!root.committed) root.pickedLiked = !root.pickedLiked; }
                            else root.togglePick(modelData.id);
                        }
                    }

                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: event => {
                            var d = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                            crate.contentX = root.clamp(crate.contentX - d, 0, Math.max(0, crate.contentWidth - crate.width));
                        }
                    }
                }

                Item {
                    id: footer
                    visible: root.choiceList.length > 0
                    y: crate.height + 12
                    width: parent.width
                    height: 34

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - syncButton.width - 16
                        elide: Text.ElideRight
                        text: {
                            if (root.committed) {
                                if (root.sync && root.sync.running) return I18n.tr("Đang kéo nhạc về, cứ đi tiếp không sao.", "Bringing your music over, feel free to move on.");
                                if (root.sync && root.sync.lastError) return root.spotifyError(root.sync.lastError);
                                return I18n.tr("Xong. Playlist nằm trong mục Danh sách phát.", "Done. Your playlists are in Playlists.");
                            }
                            return I18n.tr(root.pickedCount + "/" + root.choiceList.length + " playlist",
                                           root.pickedCount + " of " + root.choiceList.length + " playlists")
                                   + (root.pickedLiked ? I18n.tr(" và Bài đã thích", " + Liked Songs") : "");
                        }
                        color: root.committed && root.sync && root.sync.lastError && !root.sync.running ? "#fda4af" : Qt.rgba(1, 0.94, 0.84, 0.66)
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                    }

                    Row {
                        id: syncButton
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12

                        // the crate scrolls when it holds more than fits
                        Row {
                            visible: crate.scrollable
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6
                            NavArrowButton {
                                direction: "left"
                                accentColor: root.honey
                                btnSize: 30; iconSize: 13
                                canScroll: crate.contentX > 2
                                onClicked: crate.contentX = Math.max(0, crate.contentX - crate.width * 0.7)
                            }
                            NavArrowButton {
                                direction: "right"
                                accentColor: root.honey
                                btnSize: 30; iconSize: 13
                                canScroll: crate.contentX < crate.contentWidth - crate.width - 2
                                onClicked: crate.contentX = Math.min(crate.contentWidth - crate.width, crate.contentX + crate.width * 0.7)
                            }
                        }

                        Text {
                            visible: !root.committed
                            anchors.verticalCenter: parent.verticalCenter
                            readonly property bool all: root.pickedLiked && root.pickedCount === root.choiceList.length
                            text: all ? I18n.tr("Bỏ hết", "Clear all") : I18n.tr("Chọn hết", "Pick all")
                            color: allArea.containsMouse ? root.cream : Qt.rgba(1, 0.94, 0.84, 0.55)
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            MouseArea {
                                id: allArea
                                anchors.fill: parent
                                anchors.margins: -6
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.pickAll(!parent.all)
                            }
                        }

                        // the turning records already show the sync working; lite mode keeps them still
                        CircularSpinner {
                            visible: root.liteMode && root.committed && !!(root.sync && root.sync.running)
                            size: 16; color: root.honey
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        SmallButton {
                            visible: !root.committed
                            anchors.verticalCenter: parent.verticalCenter
                            filled: true
                            enabled: root.pickedCount > 0 || root.pickedLiked
                            text: I18n.tr("Đồng bộ " + root.pickedCount + " playlist", "Sync " + root.pickedCount + (root.pickedCount === 1 ? " playlist" : " playlists"))
                            onClicked: root.commit()
                        }
                    }
                }
            }
        }

        ServiceRow {
            order: 1
            iconSource: Qt.resolvedUrl("../assets/icons/ytmusic-symbolic.svg")
            name: "YouTube Music"
            status: root.googleState
            accountName: root.services ? (root.services.googleName || "") : ""
            accountAvatar: root.services ? (root.services.googleAvatar || "") : ""
            detail: {
                if (root.googleState === "busy") return I18n.tr("Đăng nhập Google trên trình duyệt vừa mở rồi quay lại đây nha.", "Sign in with Google on the browser that just opened, then come back.");
                if (root.googleState === "ok") return I18n.tr("Trang chủ, gợi ý và playlist YouTube Music đã về.", "Your YouTube Music home, picks and playlists are in.");
                if (root.googleState === "error") return I18n.tr("Chưa đăng nhập được Google. Thử lại nhé.", "Could not sign in with Google. Try again.");
                return I18n.tr("Trang chủ, gợi ý và playlist của bạn. Tên và ảnh Google lên luôn thẻ.", "Your home, picks and playlists. Your Google name and photo go on the card too.");
            }
            actionText: root.googleState === "busy" ? I18n.tr("Hủy", "Cancel")
                       : root.googleState === "error" ? I18n.tr("Thử lại", "Try again") : I18n.tr("Đăng nhập", "Sign in")
            onAct: {
                if (!root.services) return;
                if (root.googleState === "busy") root.services.cancelGoogle();
                else root.services.connectGoogle();
            }
        }

        ServiceRow {
            order: 2
            last: true
            iconSource: Qt.resolvedUrl("../assets/icons/tidal-symbolic.svg")
            name: "Tidal"
            status: root.tidalOk ? "ok"
                  : (root.tidalLogin === "starting" || root.tidalLogin === "pending") ? "busy"
                  : (root.tidalLogin === "error" || root.tidalLogin === "expired") ? "error" : ""
            code: root.tidalLogin === "pending" ? root.tidalCode : ""
            detail: {
                if (root.tidalOk) return I18n.tr("Đã kết nối. Bài nào có trên Tidal sẽ phát bản lossless.", "Connected. Songs on Tidal play in lossless.");
                if (root.tidalLogin === "starting") return I18n.tr("Đang mở trang đăng nhập Tidal...", "Opening the Tidal sign-in page...");
                if (root.tidalLogin === "pending") return I18n.tr("Xác nhận trên trình duyệt, mã phải khớp:", "Confirm in the browser, the code should match:");
                if (root.tidalLogin === "expired") return I18n.tr("Mã hết hạn rồi, bấm lấy mã mới nha.", "The code expired, press for a new one.");
                if (root.tidalLogin === "error") return I18n.tr("Không kết nối được Tidal. Thử lại sau.", "Could not reach Tidal. Try again later.");
                return I18n.tr("Phát bản lossless chất lượng cao. Cần gói Tidal trả phí.", "Plays songs in lossless quality. Needs a paid Tidal plan.");
            }
            actionText: root.tidalLogin === "pending" ? I18n.tr("Hủy", "Cancel")
                       : root.tidalLogin === "expired" ? I18n.tr("Lấy mã mới", "New code")
                       : root.tidalLogin === "error" ? I18n.tr("Thử lại", "Try again") : I18n.tr("Đăng nhập", "Sign in")
            actionEnabled: root.tidalLogin !== "starting"
            onAct: {
                if (root.tidalLogin === "pending") { tidalPoll.stop(); root.tidalLogin = ""; }
                else root.startTidal();
            }
        }
    }

    HoneyCurtain {
        wipe: root.wipe
        span: root.curtainSpan
    }

    // --- Pieces ------------------------------------------------------------------------------

    // One service: icon well, name, one line of state, and its action (or the account once connected).
    // Whatever is put inside it (Spotify's covers) opens underneath.
    component ServiceRow: Rectangle {
        id: row
        property int order: 0
        property url iconSource
        property string name
        property string status: ""
        property string detail
        property string actionText
        property bool actionEnabled: true
        property string accountName: ""
        property string accountAvatar: ""
        property string code: ""
        default property alias extra: extraColumn.data
        signal act()

        readonly property bool ok: status === "ok"
        readonly property bool bad: status === "error"
        readonly property real p: root.ease(root.phase(0.3 + order * 0.09, 0.55))

        property bool last: false
        width: parent ? parent.width : 0
        height: body.height + 40
        // no box: the services read as one list, split by hairlines
        color: "transparent"
        opacity: p
        transform: Translate { x: (1 - row.p) * 36 }

        Rectangle {
            visible: !row.last
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: Qt.rgba(1, 0.96, 0.86, 0.09)
        }

        Column {
            id: body
            y: 20
            width: row.width
            spacing: 18

            Item {
                width: parent.width
                height: 48

                // icon well: fills with honey the moment the service connects
                Rectangle {
                    id: well
                    width: 48; height: 48
                    radius: 12
                    color: row.ok ? root.honey
                         : row.bad ? Qt.rgba(244 / 255, 63 / 255, 94 / 255, 0.14)
                         : Qt.rgba(0.87, 0.69, 0.42, 0.13)
                    Behavior on color { ColorAnimation { duration: 260 } }
                    AppIcon {
                        anchors.centerIn: parent
                        source: row.iconSource
                        iconSize: 24
                        color: row.ok ? root.ink : row.bad ? "#fda4af" : root.cream
                    }
                    // a quick pop when it lands
                    SequentialAnimation on scale {
                        id: pop
                        running: false
                        NumberAnimation { to: 1.12; duration: 140; easing.type: Easing.OutCubic }
                        NumberAnimation { to: 1; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 2.4 }
                    }
                }

                Column {
                    x: well.width + 14
                    width: parent.width - x - actionSlot.width - 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    Text {
                        text: row.name
                        color: root.cream
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        font.weight: Font.Bold
                    }
                    Row {
                        width: parent.width
                        spacing: 6
                        Text {
                            width: Math.min(implicitWidth, parent.width - (codeText.visible ? codeText.width + 6 : 0))
                            text: row.detail
                            elide: Text.ElideRight
                            color: row.bad ? "#fda4af" : Qt.rgba(1, 0.94, 0.84, 0.6)
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                        }
                        Text {
                            id: codeText
                            visible: row.code !== ""
                            text: row.code
                            color: root.honey
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            font.letterSpacing: 1.5
                        }
                    }
                }

                Item {
                    id: actionSlot
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: row.ok ? account.width : actionRow.width
                    height: 34

                    Row {
                        id: actionRow
                        visible: !row.ok
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10
                        CircularSpinner {
                            visible: row.status === "busy"
                            size: 16; color: root.honey
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        SmallButton {
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.actionText
                            enabled: row.actionEnabled
                            onClicked: row.act()
                        }
                    }

                    Row {
                        id: account
                        visible: row.ok
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        RoundedImage {
                            visible: row.accountAvatar !== ""
                            width: 28; height: 28; radius: 14
                            source: row.accountAvatar
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            visible: row.accountName !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.accountName
                            width: Math.min(implicitWidth, 160)
                            elide: Text.ElideRight
                            color: root.cream
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.Medium
                        }
                        AppIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            source: Qt.resolvedUrl("../assets/icons/emblem-ok-symbolic.svg")
                            iconSize: 18
                            color: root.honey
                        }
                    }
                }
            }

            Column {
                id: extraColumn
                // under the service's name, not under its icon: it belongs to that line
                x: 62
                width: parent.width - 62
                visible: children.length > 0 && childrenRect.height > 0
            }
        }

        onOkChanged: if (ok && !root.liteMode && root.visible) pop.restart()
    }

    // Small honey action: outlined, filled when it is the one to press
    component SmallButton: Rectangle {
        id: btn
        property alias text: btnText.text
        property bool filled: false
        signal clicked()
        width: btnText.implicitWidth + 28
        height: 34
        radius: 8
        opacity: enabled ? 1 : 0.4
        color: btn.filled ? (btnArea.containsMouse ? Theme.accentGreenHover : root.honey)
                          : (btnArea.pressed ? Qt.rgba(0.87, 0.69, 0.42, 0.30)
                             : btnArea.containsMouse ? Qt.rgba(0.87, 0.69, 0.42, 0.24) : Qt.rgba(0.87, 0.69, 0.42, 0.13))
        border.width: 1
        border.color: btn.filled ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0.87, 0.69, 0.42, 0.45)
        scale: btnArea.pressed && enabled ? 0.96 : 1
        Behavior on color { ColorAnimation { duration: 140 } }
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Text {
            id: btnText
            anchors.centerIn: parent
            color: btn.filled ? root.ink : root.honey
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.Bold
        }
        MouseArea {
            id: btnArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: btn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: if (btn.enabled) btn.clicked()
        }
    }

    // A playlist as a record sleeve. Picked: the honey-label record rolls half out to the right.
    // Left out: the record slides back in and the sleeve dims.
    component SleeveTile: Item {
        id: tile
        property string title
        property string image: ""
        property bool picked: true
        property bool liked: false
        signal toggled()
        readonly property real s: crate.sleeve
        readonly property real d: s * 0.92
        width: s + crate.peek + 10
        height: s + 28

        property real out: picked ? 1 : 0
        Behavior on out { enabled: !root.liteMode; NumberAnimation { duration: 460; easing.type: Easing.OutBack; easing.overshoot: 1.3 } }
        readonly property real lift: tileArea.containsMouse && !root.committed && !root.liteMode ? 1 : 0
        property real liftAnim: lift
        Behavior on liftAnim { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        VinylDisc {
            width: tile.d; height: tile.d
            x: (tile.s - tile.d) / 2 + tile.out * (tile.s - tile.d + crate.peek - (tile.s - tile.d) / 2)
            y: (tile.s - tile.d) / 2 - tile.liftAnim * 2
            rotation: tile.out * 150 + (tile.picked ? root.spin : 0)
            opacity: 0.35 + 0.65 * tile.out
        }

        Item {
            id: sleeveItem
            width: tile.s; height: tile.s
            y: -tile.liftAnim * 4
            opacity: 0.45 + 0.55 * tile.out

            Rectangle {
                visible: tile.liked
                anchors.fill: parent
                radius: 4
                gradient: Gradient {
                    GradientStop { position: 0; color: "#eed08c" }
                    GradientStop { position: 1; color: "#a8722f" }
                }
                AppIcon {
                    anchors.centerIn: parent
                    source: Qt.resolvedUrl("../assets/icons/emblem-favorite-symbolic.svg")
                    iconSize: 30
                    color: root.ink
                }
            }
            RoundedImage {
                visible: !tile.liked
                anchors.fill: parent
                radius: 4
                source: tile.image
                sourceSize: Qt.size(168, 168)
                fallbackIcon: Qt.resolvedUrl("../assets/icons/queue-music-symbolic.svg")
                fallbackIconColor: root.honey
                placeholderColor: "#2A1D0E"
                useInitialsFallback: false
            }
            // the sleeve's edge casts onto the record behind it
            Rectangle {
                x: parent.width - 1
                width: 7; height: parent.height
                opacity: tile.out
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.42) }
                    GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0) }
                }
            }
            Rectangle {
                anchors.fill: parent
                radius: 4
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(1, 0.96, 0.86, tile.lift > 0 ? 0.22 : 0.1)
            }
        }

        Text {
            y: tile.s + 8
            width: tile.s
            text: tile.title
            elide: Text.ElideRight
            color: Qt.rgba(1, 0.94, 0.84, 0.35 + 0.45 * tile.out)
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.weight: tile.picked ? Font.Medium : Font.Normal
        }

        MouseArea {
            id: tileArea
            width: tile.s + crate.peek * tile.out
            height: tile.s
            hoverEnabled: true
            enabled: !root.committed
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.toggled()
        }
    }
}
