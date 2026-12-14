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
    readonly property real seat: height * 0.66 + shake * 0.88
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

    // Restart the damped vibration only on a new attack, never on a timer.
    property real age: 1
    property real previousDrive: 0
    FrameAnimation {
        running: pulse.on
        onRunningChanged: {
            stage.age = 1
            stage.previousDrive = 0
        }
        onTriggered: {
            if (stage.drive > stage.previousDrive + 0.012 && stage.age > 0.105)
                stage.age = 0
            else if (stage.age < 1)
                stage.age += frameTime
            stage.previousDrive = stage.drive
        }
    }
    readonly property real cone: 0.55 * drive * Math.cos(55 * age) * Math.exp(-2 * age)
    readonly property real shake: 0.35 * unit * drive * drive * Math.sin(74 * age + 0.8) * Math.exp(-5 * age)

    Image {
        id: box
        width: stage.width
        height: width / 2
        y: stage.seat - height * 0.2
        source: "../assets/mascot/speaker.png"
        sourceSize.width: Math.round(width * Screen.devicePixelRatio)
        mipmap: true

        layer.enabled: pulse.on && GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: ShaderEffect {
            property variant source
            readonly property real excursion: stage.cone
            fragmentShader: Qt.resolvedUrl("../assets/shaders/speaker_cone.frag.qsb")
        }
        x: stage.shake * 0.36
        rotation: stage.shake * 0.28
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
