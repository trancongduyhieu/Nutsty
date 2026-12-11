import QtQuick
import QtQuick.Effects
import "../../../components"
import "lyrics_demo.js" as Demo

// DuetHarness: Nutsty's real Now Playing lyrics page on a transparent backdrop, fed with original demo lyrics and a drawn cover, so the
// trailer shows the duet layout without any copyrighted song. render_lyrics.py drives `t`.
Item {
    id: root
    property real zoom: 1
    width: 1276 * zoom
    height: 816 * zoom

    property int preset: 0 // unused here, set by the runner
    property string lang: "vi"
    property real t: 0
    property color backdrop: "#000000"
    property string fakeAppDir: ""

    readonly property var demoTrack: ({
        title: lang === "vi" ? "Phố Đêm" : "City Lights",
        artist: "Minh Anh, Bảo Ngọc",
        thumbnail: Qt.resolvedUrl("demo-cover.jpg").toString(),
        duration: 214
    })

    Item {
        id: stage
        width: 1276
        height: 816
        scale: root.zoom
        transformOrigin: Item.TopLeft
        clip: true

        // no backdrop: the trailer lays the lyrics on its own silk. The blurred cover stays hidden,
        // only as the view's glass source.
        Image {
            id: bg
            anchors.fill: parent
            source: "demo-cover.jpg"
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(128, 128)
            visible: false
        }

        YTMusicNowPlayingView {
            id: view
            anchors.fill: parent
            appDir: root.fakeAppDir // assets only, no backend: the view cannot look the demo song up online
            track: root.demoTrack
            totalDuration: 214
            currentTime: root.t
            isPlaying: true
            activeTab: "lyrics"
            backgroundSourceItem: bg
        }
    }

    // after the view has reacted to the track (and failed to find lyrics), hand it ours
    Timer {
        interval: 600
        running: true
        onTriggered: {
            view.activeLyrics = Demo.build(root.lang, true);
            view.hasLyrics = true;
            view.isLoadingLyrics = false;
        }
    }
}
