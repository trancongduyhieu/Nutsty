import QtQuick
import "."

// A music source's round mark in the notch search: its brand color and initial
// (notch_search.js SOURCES). Spotify uses its own glyph.
Rectangle {
    id: root
    property var source: null
    property int size: 16
    width: size; height: size
    radius: size / 2
    color: source ? source.color : Theme.accent
    AppIcon {
        anchors.centerIn: parent
        visible: root.source && root.source.id === "spotify"
        source: "../assets/icons/spotify-symbolic.svg"
        iconSize: root.size - 4
        color: "#0b0b0b"
    }
    Text {
        anchors.centerIn: parent
        visible: !(root.source && root.source.id === "spotify")
        text: root.source ? root.source.mark : ""
        color: root.source && root.source.id === "tidal" ? "#0b0b0b" : "#ffffff"
        font.pixelSize: Math.round(root.size * 0.58)
        font.weight: Font.Bold
    }
}
