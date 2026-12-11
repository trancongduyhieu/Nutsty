import QtQuick
import QtQuick.Layouts
import "."
import "notch_search.js" as NS

// Search in the center notch: the query, the chosen source and what it found, plus the panel
// the notch grows down to show (songs as squares, artists as circles). TopHeaderBar sizes the
// notch from implicitWidth / implicitHeight and clips this to the notch while it morphs.
Item {
    id: root

    property color accentColor: Theme.accent
    property string apiBase: "http://127.0.0.1:17890"
    property string profile: ""
    property var localTracks: []
    property real maxWidth: 720

    property string query: ""
    property string source: "auto"
    property var songs: []
    property var artists: []
    property bool loading: false
    property string error: ""
    // the query the shown results belong to (results stay up while the next ones load)
    property string shownQuery: ""

    readonly property bool hasQuery: query.trim().length > 0
    readonly property var src: NS.sourceOf(source)
    readonly property bool ytLike: src.backend === "ytmusic"
    readonly property bool canSeeAll: NS.canSeeAll(source)

    signal songPicked(var track, Item cover)
    signal artistPicked(string nameOrId)
    signal seeAllRequested(string query, bool local)

    function sourceLabel(id) {
        switch (id) {
        case "auto": return I18n.tr("Tự động", "Auto");
        case "ytmusic": return "YouTube Music";
        case "soundcloud": return "SoundCloud";
        case "spotify": return "Spotify";
        case "apple": return "Apple Music";
        case "tidal": return "Tidal";
        case "local": return I18n.tr("Thư viện máy", "This computer");
        }
        return id;
    }
    function sourceNote(id) {
        switch (id) {
        case "auto": return "YouTube Music";
        case "spotify":
        case "apple": return I18n.tr("phát qua YouTube", "plays via YouTube");
        case "tidal": return I18n.tr("lossless khi bật", "lossless when on");
        case "local": return I18n.tr("đã tải về", "downloaded");
        }
        return "";
    }

    property int reqSeq: 0
    function run() {
        var q = query.trim();
        reqSeq++;
        if (!q) { songs = []; artists = []; loading = false; error = ""; shownQuery = ""; return; }
        if (source === "local") {
            songs = NS.filterLocal(localTracks, q);
            artists = [];
            error = "";
            loading = false;
            shownQuery = q;
            return;
        }
        loading = true;
        var seq = reqSeq, srcId = source;
        var xhr = new XMLHttpRequest();
        xhr.open("GET", apiBase + NS.apiPath(q, srcId, profile));
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || seq !== root.reqSeq) return;
            root.loading = false;
            var res = null;
            try { res = JSON.parse(xhr.responseText); } catch (e) {}
            if (xhr.status !== 200 || !res) { root.error = "failed"; return; }
            if (!NS.isCurrent(res, root.query, srcId)) return;
            root.error = res.error || "";
            root.songs = res.songs || [];
            root.artists = res.artists || [];
            root.shownQuery = q;
        };
        xhr.send();
    }
    // typing waits a moment; Enter and a new source ask at once
    function runNow() { debounce.stop(); run(); }
    function clear() { query = ""; runNow(); }
    Timer { id: debounce; interval: NS.DEBOUNCE_MS; onTriggered: root.run() }
    onQueryChanged: { if (query.trim()) debounce.restart(); else runNow(); }
    onSourceChanged: { songs = []; artists = []; error = ""; if (hasQuery) runNow(); }

    // --- layout ---------------------------------------------------------------------
    readonly property int pad: 14
    readonly property int cardGap: 12
    // as many ~100px squares as fit, then stretched to fill the row edge to edge
    readonly property int nCards: Math.max(3, Math.min(10, Math.floor((maxWidth - 2 * pad + cardGap) / (100 + cardGap))))
    readonly property int cardW: Math.floor((maxWidth - 2 * pad - cardGap * (nCards - 1)) / nCards)
    readonly property int cardH: cardW + 40
    readonly property int avatar: 60
    readonly property int artistH: avatar + 26
    readonly property int nArtists: Math.max(3, Math.floor((maxWidth - 2 * pad + artistGap) / (avatar + 8 + artistGap)))
    readonly property int artistGap: 18
    // the artists row keeps its place for YouTube-like sources even when a query finds none,
    // so the panel (and its footer) holds still while typing instead of jumping up and down
    // songsOnly: picking a song for something (a note): no artists, no "see all" page to wander to
    property bool songsOnly: false
    readonly property bool showArtists: ytLike && !songsOnly
    readonly property bool showFooter: !songsOnly && (canSeeAll || (source !== "soundcloud" && !ytLike))

    implicitWidth: maxWidth
    implicitHeight: pad + 18 + cardH
                    + (showArtists ? 12 + 18 + artistH : 0)
                    + (showFooter ? 10 + 28 : 0) + pad

    // The panel floats over the home page: without this, a click on a card or "See all" also
    // reaches whatever sits underneath (a playlist card) and both act.
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true }

    Column {
        x: root.pad; y: root.pad
        width: root.width - 2 * root.pad
        spacing: 0

        Item {
            width: parent.width; height: 18
            Text {
                anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                text: root.source === "local" ? I18n.tr("Trong máy", "On this computer") : I18n.tr("Bài hát", "Songs")
                color: Theme.textPrimary; opacity: 0.62
                font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 0.4
            }
            CircularSpinner {
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                size: 12; strokeWidth: 1.6
                color: root.accentColor
                running: root.loading && root.songs.length > 0
                visible: running
            }
        }

        Item {
            width: parent.width; height: root.cardH

            Row {
                id: songRow
                spacing: root.cardGap
                visible: root.songs.length > 0
                Repeater {
                    model: root.songs.slice(0, root.nCards)
                    delegate: Item {
                        id: card
                        required property var modelData
                        required property int index
                        width: root.cardW; height: root.cardH
                        // staggered in, as each batch of results lands
                        opacity: 0; scale: 0.94
                        Component.onCompleted: appear.start()
                        SequentialAnimation {
                            id: appear
                            PauseAnimation { duration: 28 * card.index }
                            ParallelAnimation {
                                NumberAnimation { target: card; property: "opacity"; to: 1; duration: 200; easing.type: Easing.OutCubic }
                                NumberAnimation { target: card; property: "scale"; to: 1; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
                            }
                        }
                        HoverHandler { id: cardHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.songPicked(card.modelData, cover) }

                        RoundedImage {
                            id: cover
                            width: root.cardW; height: root.cardW
                            radius: 10
                            source: card.modelData.image || card.modelData.cover || ""
                            sourceSize: Qt.size(240, 240)
                            initialsText: card.modelData.title || card.modelData.name || ""
                            fallbackIcon: "../assets/icons/material/ms-music_note.svg"
                            fallbackIconColor: root.accentColor
                            borderWidth: 1
                            borderColor: cardHover.hovered ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.07)
                            scale: cardHover.hovered ? 1.04 : 1.0
                            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                            Rectangle {
                                anchors.right: parent.right; anchors.bottom: parent.bottom
                                anchors.margins: 6
                                width: 28; height: 28; radius: 14
                                color: root.accentColor
                                opacity: cardHover.hovered ? 1 : 0
                                scale: cardHover.hovered ? 1 : 0.7
                                Behavior on opacity { NumberAnimation { duration: 140 } }
                                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                                AppIcon {
                                    anchors.centerIn: parent
                                    source: "../assets/icons/material/ms-play_arrow-fill.svg"
                                    iconSize: 18
                                    color: "#ffffff"
                                }
                            }
                        }
                        Text {
                            y: root.cardW + 7
                            width: parent.width
                            text: card.modelData.title || card.modelData.name || ""
                            color: Theme.textPrimary
                            font.pixelSize: 12; font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            y: root.cardW + 23
                            width: parent.width
                            text: card.modelData.artist || ""
                            color: Theme.textSecondary
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            // loading the first batch, nothing found, or the source needs signing in
            Column {
                anchors.centerIn: parent
                spacing: 8
                visible: root.songs.length === 0
                CircularSpinner {
                    anchors.horizontalCenter: parent.horizontalCenter
                    size: 22; strokeWidth: 2.2
                    color: root.accentColor
                    running: root.loading
                    visible: running
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !root.loading && root.shownQuery !== "" || root.error !== ""
                    text: root.error === "spotify_login"
                          ? I18n.tr("Đăng nhập Spotify trong Cài đặt để tìm trên Spotify", "Sign in to Spotify in Settings to search Spotify")
                          : root.error === "tidal_login"
                          ? I18n.tr("Đăng nhập Tidal trong Cài đặt (mục Lossless) để tìm trên Tidal", "Sign in to Tidal in Settings (Lossless) to search Tidal")
                          : root.error !== ""
                          ? I18n.tr("Không tìm được lúc này, thử lại sau", "Search failed, try again in a moment")
                          : I18n.tr("Không thấy bài nào khớp", "No songs match")
                    color: Theme.textSecondary
                    font.pixelSize: 12
                }
            }
        }

        Item { width: 1; height: 12; visible: root.showArtists }
        Text {
            visible: root.showArtists
            height: 18
            text: I18n.tr("Nghệ sĩ", "Artists")
            color: Theme.textPrimary; opacity: 0.62
            font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 0.4
            verticalAlignment: Text.AlignVCenter
        }
        Item {
            visible: root.showArtists
            width: parent.width; height: root.artistH
        Text {
            anchors.centerIn: parent
            visible: root.artists.length === 0 && !root.loading && root.shownQuery !== ""
            text: I18n.tr("Không thấy nghệ sĩ nào", "No artists found")
            color: Theme.textSecondary
            font.pixelSize: 12
        }
        Row {
            height: root.artistH
            spacing: root.artistGap
            Repeater {
                model: root.artists.slice(0, root.nArtists)
                delegate: Item {
                    id: art
                    required property var modelData
                    required property int index
                    width: root.avatar + 8; height: root.artistH
                    opacity: 0; scale: 0.9
                    Component.onCompleted: artAppear.start()
                    SequentialAnimation {
                        id: artAppear
                        PauseAnimation { duration: 120 + 30 * art.index }
                        ParallelAnimation {
                            NumberAnimation { target: art; property: "opacity"; to: 1; duration: 200; easing.type: Easing.OutCubic }
                            NumberAnimation { target: art; property: "scale"; to: 1; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
                        }
                    }
                    HoverHandler { id: artHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.artistPicked(art.modelData.browseId || art.modelData.name) }
                    RoundedImage {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: root.avatar; height: root.avatar
                        radius: root.avatar / 2
                        source: art.modelData.image || ""
                        sourceSize: Qt.size(120, 120)
                        initialsText: art.modelData.name || ""
                        borderWidth: 1
                        borderColor: artHover.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45) : Qt.rgba(1, 1, 1, 0.07)
                        scale: artHover.hovered ? 1.06 : 1.0
                        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    }
                    Text {
                        y: root.avatar + 7
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: art.modelData.name || ""
                        color: Theme.textSecondary
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }
            }
        }
        }

        Item { width: 1; height: 10; visible: root.showFooter }
        Item {
            width: parent.width; height: 28
            visible: root.showFooter
            Rectangle {
                id: seeAll
                visible: root.canSeeAll
                anchors.horizontalCenter: parent.horizontalCenter
                height: 28; radius: 14
                width: seeAllText.implicitWidth + 28
                color: seeAllHover.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.22)
                                           : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.12)
                border.width: 1
                border.color: seeAllHover.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45)
                                                  : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25)
                Behavior on color { ColorAnimation { duration: 140 } }
                HoverHandler { id: seeAllHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.seeAllRequested(root.query.trim(), root.source === "local") }
                Text {
                    id: seeAllText
                    anchors.centerIn: parent
                    text: I18n.tr("Xem tất cả kết quả", "See all results")
                    color: "#ffffff"
                    font.pixelSize: 12; font.weight: Font.DemiBold
                }
            }
            Text {
                visible: !root.canSeeAll
                anchors.centerIn: parent
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: root.source === "tidal"
                      ? I18n.tr("Tìm trên Tidal, phát bản khớp trên YouTube Music; bật Lossless để nghe chất lượng Tidal",
                                "Found on Tidal, played from the matching YouTube Music song; turn on Lossless for Tidal quality")
                      : I18n.tr("Tìm trên " + root.sourceLabel(root.source) + ", phát bản khớp trên YouTube Music",
                                "Found on " + root.sourceLabel(root.source) + ", played from the matching YouTube Music song")
                color: Theme.textSecondary
                opacity: 0.8
                font.pixelSize: 11
            }
        }
    }
}
