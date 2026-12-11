import QtQuick
import "../../../components"
import "lyrics_demo.js" as Demo

// One of Nutsty's real desktop-lyrics presets, fed with original demo lyrics (lyrics_demo.js),
// so the trailer shows the real look without any copyrighted song. render_lyrics.py loads this
// into a hidden GPU window and sets `t` (seconds) before grabbing each frame.
Item {
    id: root
    width: 1600 * zoom
    height: 760 * zoom

    property real zoom: 1

    property int preset: 2
    property string lang: "vi"
    property real t: 0
    property color backdrop: "#16171b"

    Rectangle { anchors.fill: parent; color: root.backdrop }

    Item {
      width: 1600
      height: 760
      scale: root.zoom
      transformOrigin: Item.TopLeft

      LyricsPresetView {
        anchors.centerIn: parent
        width: Math.min(parent.width - 120, implicitWidth)
        height: implicitHeight
        preset: root.preset
        activeLyrics: Demo.build(root.lang, true)
        currentTime: root.t
        isPlaying: true
        currentTrack: ({ title: "Nutsty Demo", artist: "Nutsty" })
        magicFontFamily: "Instrument Serif"
      }
    }
}
