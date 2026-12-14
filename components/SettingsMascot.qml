pragma ComponentBehavior: Bound
import QtQuick
import "."

Item {
    id: stage
    required property bool animate
    property var hits: null
    property real playhead: 0
    property real stamp: 0
    property bool playing: false
    readonly property bool running: visible && animate
    readonly property real seat: height * 0.66
    readonly property real unit: height / 206
    implicitWidth: 190 * unit
    implicitHeight: 206

    NotchBassPulse {
        id: pulse
        active: stage.running && stage.playing && stage.stamp > 0
        slots: stage.hits
        playhead: stage.playhead
        playheadStampMs: stage.stamp
    }
    readonly property real drive: pulse.on ? Math.min(1, pulse.depth / 2.4) : 0

    Image {
        id: box
        width: stage.width
        height: width / 2
        y: stage.seat - height * 0.2
        source: "../assets/mascot/speaker.png"
        sourceSize.width: Math.round(width * Screen.devicePixelRatio)
        mipmap: true

        // Cone centers in the 380 x 190 speaker reference. Keep the cabinet fixed.
        Repeater {
            model: [89, 215]
            delegate: Item {
                required property int modelData
                width: box.width * 80 / 380
                height: width
                x: box.width * modelData / 380 - width / 2
                y: box.height * 103 / 190 - height / 2
                opacity: stage.drive
                visible: opacity > 0.001

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "transparent"
                    border.width: Math.max(1, width * 0.066)
                    border.color: Qt.rgba(0.06, 0.06, 0.08, 0.54)
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width * 0.84
                    height: width
                    radius: width / 2
                    scale: 1 + 0.11 * stage.drive
                    color: Qt.rgba(0.08, 0.08, 0.1, 0.28)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.13)

                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width * 0.30
                        height: width
                        radius: width / 2
                        color: Qt.rgba(1, 1, 1, 0.14)
                    }
                }
            }
        }
    }

    Image {
        anchors.horizontalCenter: parent.horizontalCenter
        y: stage.seat - height * 0.5
        width: stage.width * 0.45
        height: 8 * stage.unit
        source: "../assets/mascot/mascot_seat_shadow.png"
        opacity: 0.6
    }
    SeatedMascot {
        id: seated
        anchors.horizontalCenter: parent.horizontalCenter
        height: 183 * stage.unit
        // Align the longest swing with the shoe line of the seated drawings.
        lowerLegScale: 0.79
        y: stage.seat - 519 * k
        animate: stage.running
    }
}
