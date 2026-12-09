import QtQuick
import QtQuick.Shapes
import QtQuick.Effects

// The Nutsty blank tape (the same one that sits in the Mixtape room: black shell, cream label with
// the honey and rust stripes, "Nutsty" and "C60"), drawn flat. The download screen winds its reels
// with the pack's progress; the Profile card shows it small with a waiting friend's colour.
Item {
    id: tape
    // a compact cassette is 100.4 x 63.8 mm; drawn at 288 x 183, scale it for other sizes
    width: 288; height: 183
    // 0..1: how much of the tape has wound from the left reel onto the right one
    property real frac: 0.5
    // hub angle in degrees (the owner turns it); the fuller pack turns slower
    property real spin: 0
    // the stripe across the label: the Nutsty honey, or the colour of a friend's tape
    property color band: "#deb06c"
    property bool lite: false
    FontLoader { id: artSerif; source: Qt.resolvedUrl("../assets/fonts/InstrumentSerif-Regular.ttf") }
    readonly property string serifFace: artSerif.status === FontLoader.Ready ? artSerif.name : "Instrument Serif"
    readonly property color shell: "#1d1b19"
    readonly property color shellEdge: Qt.rgba(1, 0.96, 0.9, 0.12)
    readonly property color paper: "#ece3cf"
    readonly property color rust: "#9b4a2b"
    readonly property color tapeBrown: "#3d2617"
    // tape packs: the left one empties onto the right one as the pack arrives
    readonly property real rMin: 9
    readonly property real rMax: 19
    readonly property real rLeft: Math.sqrt(rMax * rMax - tape.frac * (rMax * rMax - rMin * rMin))
    readonly property real rRight: Math.sqrt(rMin * rMin + tape.frac * (rMax * rMax - rMin * rMin))

    // soft contact shadow under the shell (offset, blurred: it sits on something)
    Rectangle {
        x: 10; y: 14; width: parent.width - 20; height: parent.height - 8
        radius: 12
        color: "#000000"
        opacity: 0.55
        layer.enabled: !tape.lite
        layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 32 }
    }
    // shell
    Rectangle {
        anchors.fill: parent
        radius: 11
        color: tape.shell
        border.width: 1
        border.color: tape.shellEdge
    }
    // corner screws
    Repeater {
        model: [[13, 13], [275, 13], [13, 170], [275, 170]]
        Rectangle {
            x: modelData[0] - 3.5; y: modelData[1] - 3.5
            width: 7; height: 7; radius: 3.5
            color: "#2e2b27"
            border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.5)
            Rectangle { anchors.centerIn: parent; width: 3.5; height: 1; color: "#141210"; rotation: 35 + index * 20 }
        }
    }
    // paper label: side box, two ruled lines, the honey and rust stripes, maker and length
    Rectangle {
        id: label
        x: 19; y: 15; width: 250; height: 114
        radius: 4
        color: tape.paper
        Rectangle {
            x: 10; y: 9; width: 17; height: 17
            color: "transparent"
            border.width: 1.4; border.color: "#3c332a"
            Text {
                anchors.centerIn: parent
                text: "A"
                font.family: tape.serifFace; font.pixelSize: 14
                color: "#3c332a"
            }
        }
        Repeater {
            model: [17, 30]
            Rectangle { x: 36; y: modelData; width: label.width - 46; height: 1; color: Qt.rgba(0.36, 0.42, 0.52, 0.45) }
        }
        Rectangle { x: 0; y: 85; width: label.width; height: 8; color: tape.band }
        Rectangle { x: 0; y: 96; width: label.width; height: 3; color: tape.rust }
        Rectangle { x: 0; y: 101; width: label.width; height: 1.4; color: tape.rust }
        Text {
            x: 10; y: 70
            text: "Nutsty"
            font.family: tape.serifFace; font.pixelSize: 13
            color: "#8c6a3a"
        }
        Text {
            anchors.right: parent.right; anchors.rightMargin: 10; y: 70
            text: "C60"
            font.family: tape.serifFace; font.pixelSize: 13
            color: "#4a4038"
        }
    }
    // the window through the label: two reels and the tape between them
    Item {
        x: 74; y: 46; width: 140; height: 44
        clip: true
        Rectangle {
            anchors.fill: parent; radius: 22
            color: "#110e0b"
            border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.55)
        }
        Repeater {
            model: 2
            Rectangle {
                readonly property real r: index === 0 ? tape.rLeft : tape.rRight
                x: (index === 0 ? 26 : 114) - r; y: 22 - r
                width: r * 2; height: width; radius: r
                color: tape.tapeBrown
                border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.35)
            }
        }
        // the run of tape across the bottom of the window, from pack to pack
        Rectangle {
            x: 26; y: 22 + Math.max(tape.rLeft, tape.rRight) - 1.2
            width: 88; height: 1.2
            color: tape.tapeBrown
        }
        // hubs: six-toothed, turning slower on the fuller pack (constant tape speed)
        Repeater {
            model: 2
            Item {
                x: (index === 0 ? 26 : 114) - 8
                y: 22 - 8
                width: 16; height: 16
                rotation: tape.spin * (index === 0 ? 14 / tape.rLeft : 14 / tape.rRight) + index * 17
                Rectangle { anchors.fill: parent; radius: 8; color: "#f3ece0" }
                Rectangle { anchors.centerIn: parent; width: 9; height: 9; radius: 4.5; color: "#15110d" }
                Repeater {
                    model: 6
                    Item {
                        anchors.fill: parent
                        rotation: index * 60
                        Rectangle { x: 7; y: 3.4; width: 2; height: 2.6; radius: 0.6; color: "#f3ece0" }
                    }
                }
            }
        }
    }
    // the head end: a raised trapezoid with the capstan and guide holes
    Shape {
        x: 0; y: 0; width: tape.width; height: tape.height
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "#262320"
            strokeColor: tape.shellEdge
            strokeWidth: 1
            startX: 66; startY: 182.5
            PathLine { x: 78; y: 142 }
            PathLine { x: 210; y: 142 }
            PathLine { x: 222; y: 182.5 }
        }
    }
    Repeater {
        model: [104, 184]
        Rectangle {
            x: modelData - 5; y: 158; width: 10; height: 10; radius: 5
            color: "#0f0d0b"
            border.width: 1; border.color: Qt.rgba(1, 0.96, 0.9, 0.08)
        }
    }
    Rectangle { x: 136; y: 160; width: 16; height: 7; radius: 2; color: "#0f0d0b" }
}
