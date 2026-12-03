import QtQuick
import "."

// One track in the notch peek (cover, title over artist, eq glyph). NotchActivityRow stacks two
// of these to swap tracks in place: each part fades / blooms / slides from the values below.
Row {
    id: peek
    property color accentColor: Theme.accent
    property real maxTextWidth: 300
    property var info: ({})
    property real coverShow: 1     // 0..1, cover opacity and bloom
    property real textShow: 1      // 0..1, text opacity
    property real textShift: 0     // px, text slide
    property real coverFrom: 0.82  // cover scale at coverShow 0
    property real coverDrop: 0     // px the cover falls from at coverShow 0 (a fresh peek drops in)
    property bool live: false      // the playing track: its bars move (off for the outgoing layer)
    property bool liteMode: false
    spacing: 10

    RoundedImage {
        width: 32; height: 32
        radius: 7
        anchors.verticalCenter: parent.verticalCenter
        source: peek.info.cover || ""
        sourceSize: Qt.size(64, 64)
        initialsText: peek.info.title || ""
        fallbackIconColor: peek.accentColor
        opacity: peek.coverShow
        scale: peek.coverFrom + (1 - peek.coverFrom) * peek.coverShow
        transform: Translate { y: -peek.coverDrop * (1 - peek.coverShow) }
    }

    Column {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        width: Math.min(Math.max(lTitle.implicitWidth, lArtist.implicitWidth), peek.maxTextWidth)
        opacity: peek.textShow
        transform: Translate { y: peek.textShift }

        Text {
            id: lTitle
            width: parent.width
            text: peek.info.title || ""
            color: "#ffffff"
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            id: lArtist
            width: parent.width
            visible: text !== ""
            text: peek.info.artist || ""
            color: Qt.rgba(1, 1, 1, 0.60)
            font.family: Theme.fontFamily
            font.pixelSize: 11
            elide: Text.ElideRight
        }
    }

    // four bars that move like a level meter while the track plays; they grow up from nothing as
    // the peek arrives. Lite mode: they hold still at a resting shape.
    Item {
        id: bars
        anchors.verticalCenter: parent.verticalCenter
        width: 4 * 3 + 3 * 2.5
        height: 16
        opacity: peek.coverShow
        property real t: 0
        readonly property bool moving: peek.live && !peek.liteMode && peek.visible
        FrameAnimation {
            running: bars.moving
            onTriggered: bars.t += Math.min(0.05, frameTime)
        }
        Repeater {
            model: 4
            Rectangle {
                required property int index
                // each bar its own two-sine wobble, so the four never move in step
                readonly property real level: bars.moving
                    ? 0.5 + 0.28 * Math.sin(bars.t * (5.1 + index * 1.7) + index * 1.9)
                          + 0.2 * Math.sin(bars.t * (8.3 - index * 1.1) + index)
                    : [0.45, 0.8, 0.6, 0.35][index]
                x: index * 5.5
                width: 3
                radius: 1.5
                height: Math.max(3, bars.height * Math.min(1, Math.max(0.15, level)) * peek.coverShow)
                y: (bars.height - height) / 2
                color: peek.accentColor
            }
        }
    }
}
