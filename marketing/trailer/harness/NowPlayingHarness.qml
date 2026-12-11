import QtQuick
import QtQuick.Effects
import "../../../components"
import "lyrics_demo.js" as Demo

// Nutsty's real Now Playing lyrics page, fed with original demo lyrics and a drawn cover, so the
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

        // Solid velvet base eliminates transparent edge bleed from MultiEffect blur
        Rectangle {
            anchors.fill: parent
            color: "#0b0d13"
        }

        // Overscanned cover + blur so the 64px blur kernel never samples past the frame edges
        Image {
            id: bg
            anchors.fill: parent
            anchors.margins: -96
            source: "demo-cover.jpg"
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(128, 128)
            smooth: true
            visible: false
        }
        MultiEffect {
            anchors.fill: bg
            source: bg
            blurEnabled: true
            blur: 0.92
            blurMax: 64
            brightness: -0.06
            contrast: 0.06
            saturation: 0.45
        }
        // Subtle directional depth gradient keeping the right lyric column crisp without crushing to flat black
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.rgba(0.04, 0.05, 0.08, 0.08) }
                GradientStop { position: 0.48; color: Qt.rgba(0.05, 0.06, 0.10, 0.22) }
                GradientStop { position: 1.0; color: Qt.rgba(0.04, 0.05, 0.09, 0.30) }
            }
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
