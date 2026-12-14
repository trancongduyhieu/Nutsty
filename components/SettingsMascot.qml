pragma ComponentBehavior: Bound
import QtQuick
import "."

Item {
    id: stage
    required property color accentColor
    required property bool animate
    readonly property bool running: visible && animate
    property int phase: 0 // seated, drowsy, yawn, lean, asleep, waking
    readonly property real seat: height * 0.66
    readonly property real unit: height / 206
    implicitWidth: 190 * unit
    implicitHeight: 206

    // Only entering the character wakes her. Pointer updates elsewhere in the
    // settings window must not keep restarting the sleep countdown.
    HoverHandler {
        onHoveredChanged: if (hovered) stage.activity()
    }

    function activity() {
        if (!running || phase === 5) return
        phase = phase >= 3 ? 5 : 0
        clock.restart()
    }
    Component.onCompleted: if (running) clock.restart()
    onRunningChanged: {
        phase = 0
        if (running) clock.restart()
        else clock.stop()
    }
    Timer {
        id: clock
        interval: [15000, 24000, 3600, 2400, 5100, 1500][stage.phase]
        onTriggered: {
            stage.phase = stage.phase === 5 ? 0 : stage.phase + 1
            if (stage.phase !== 4) restart()
        }
    }

    Image {
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width
        height: width / 2
        y: stage.seat - height * 0.2
        source: "../assets/mascot/speaker.png"
        sourceSize.width: Math.round(width * Screen.devicePixelRatio)
        mipmap: true
    }
    Image {
        anchors.horizontalCenter: parent.horizontalCenter
        y: stage.seat - height * 0.5
        width: stage.width * (stage.phase === 4 ? 0.89 : 0.45)
        height: 8 * stage.unit
        source: "../assets/mascot/mascot_seat_shadow.png"
        opacity: 0.6
    }
    SeatedMascot {
        anchors.horizontalCenter: parent.horizontalCenter
        height: 171 * stage.unit
        y: stage.seat - 519 * k
        animate: stage.running
        opacity: stage.phase < 2 ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { enabled: stage.running; NumberAnimation { duration: 135 } }
        transform: Rotation {
            origin.x: stage.width / 5
            origin.y: stage.unit * 97
            Behavior on angle { enabled: stage.running; NumberAnimation { duration: 900; easing.type: Easing.InOutSine } }
            angle: stage.phase === 1 ? -5 : 0
        }
    }
    Repeater {
        // Sprite bounds and the contact point on the top of the speaker.
        model: [[180,0,332,668,416],[664,66,550,480,409],[20,780,600,320,288],[727,610,378,644,388]]
        delegate: Image {
            id: pose
            required property var modelData
            required property int index
            readonly property real ratio: stage.unit * 0.27
            anchors.horizontalCenter: parent.horizontalCenter
            width: modelData[2] * ratio
            height: modelData[3] * ratio
            y: stage.seat - modelData[4] * ratio
            source: stage.running ? "../assets/mascot/rest-poses.png" : ""
            sourceClipRect: Qt.rect(modelData[0], modelData[1], modelData[2], modelData[3])
            asynchronous: true
            mipmap: true
            opacity: stage.phase === index + 2 ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { enabled: stage.running; NumberAnimation { duration: 145 } }
            transform: Scale {
                origin.x: pose.width / 2
                origin.y: pose.modelData[4] * pose.ratio
                yScale: 1 + breathing.amount
            }
            SequentialAnimation {
                id: breathing
                property real amount: 0
                running: pose.visible && stage.running
                loops: Animation.Infinite
                NumberAnimation { target: breathing; property: "amount"; to: 0.025; duration: 1550; easing.type: Easing.InOutSine }
                NumberAnimation { target: breathing; property: "amount"; to: 0; duration: 1900; easing.type: Easing.InOutSine }
            }
        }
    }

    Item {
        id: snore
        anchors.fill: parent
        visible: stage.phase === 4
        property real elapsed: 0
        NumberAnimation on elapsed {
            running: snore.visible && stage.running
            from: 0; to: 5100; duration: 5100
            loops: Animation.Infinite
        }
        Repeater {
            model: 6
            delegate: Text {
                required property int index
                readonly property real progress: Math.max(0, Math.min(1, (snore.elapsed - index * 520) / 2050))
                text: I18n.tr("NUTSTY", "NUTSTY").charAt(index)
                font: AppFonts.textFont("heading", 15, Font.Bold)
                color: stage.accentColor
                x: stage.width * (0.33 + 0.34 * progress + 0.12 * Math.sin(progress * Math.PI))
                y: stage.seat - stage.unit * (32 + 112 * progress)
                scale: stage.unit * (0.4 + 0.8 * progress)
                rotation: -18 + 32 * progress
                opacity: Math.sin(progress * Math.PI)
            }
        }
    }
}
