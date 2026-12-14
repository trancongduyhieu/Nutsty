pragma ComponentBehavior: Bound
import QtQuick
import "."

Item {
    id: stage
    required property color accentColor
    required property bool animate
    readonly property bool running: visible && animate
    // Each entry holds one drawing for a specified number of milliseconds.
    // Keep the idle pauses long, with faster spacing through the leg swing.
    readonly property var rest: [
        ["sit", 15000], ["sway", 24175], ["nod", 1600],
        ["chin", 170], ["sleeve", 135], ["yawn", 1580],
        ["sleeve", 130], ["chin", 140], ["nod", 190],
        ["swing", 86], ["lift", 76], ["fold", 88], ["tuck", 120],
        ["prop", 150], ["lean", 1000], ["elbow", 170],
        ["lower", 190], ["sleep", 0]
    ]
    readonly property var wake: [
        ["peek", 165], ["push", 105], ["rise", 135],
        ["tuck", 90], ["fold", 78], ["lift", 74], ["swing", 86],
        ["rub", 215], ["crown", 760], ["rub", 160], ["sit", 0]
    ]
    property bool waking: false
    property int step: 0
    readonly property var timeline: waking ? wake : rest
    property string frame: "sit"
    readonly property real seat: height * 0.66
    readonly property real unit: height / 206
    implicitWidth: 190 * unit
    implicitHeight: 206

    HoverHandler { onHoveredChanged: if (hovered) stage.activity() }

    function play(up, index) {
        clock.stop()
        waking = up
        step = index
        frame = timeline[step][0]
        const delay = timeline[step][1]
        if (running && delay > 0) {
            clock.interval = delay
            clock.start()
        }
    }

    function activity() {
        if (!running || waking) return
        // Join the return path at the current height, even during a turn.
        if (frame === "sleep" || frame === "lower") play(true, 0)
        else if (frame === "elbow") play(true, 1)
        else if (frame === "lean" || frame === "prop") play(true, 3)
        else if (frame === "tuck" || frame === "fold") play(true, 5)
        else if (frame === "lift") play(true, 6)
        else if (frame === "swing" || frame === "yawn" || frame === "sleeve") play(true, 7)
        else play(false, 0)
    }
    Component.onCompleted: play(false, 0)
    onRunningChanged: play(false, 0)
    Timer {
        id: clock
        onTriggered: {
            if (stage.waking && stage.step + 1 === stage.wake.length - 1)
                stage.play(false, 0)
            else stage.play(stage.waking, stage.step + 1)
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
        width: stage.width * (["elbow", "lower", "sleep", "peek", "push", "rise"].includes(stage.frame) ? 0.82 : 0.45)
        Behavior on width { enabled: stage.running; NumberAnimation { duration: 140 } }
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
        visible: stage.frame === "sit" || stage.frame === "sway"
        transform: Rotation {
            origin.x: seated.width / 2
            origin.y: 519 * seated.k
            Behavior on angle { enabled: stage.running; NumberAnimation { duration: 900; easing.type: Easing.InOutSine } }
            angle: stage.frame === "sway" ? -3 : 0
        }
    }
    Repeater {
        // Source bounds, contact line and scale at 190 px. Match head size
        // across poses, not their full bounding boxes (knees and arms move).
        readonly property string original: "../assets/mascot/rest-poses.png"
        readonly property string bridge: "../assets/mascot/rest-transitions.png"
        readonly property string ink: "../assets/mascot/sleep-motion.png"
        model: [
            { name: "nod", sheet: bridge, crop: Qt.rect(38, 10, 360, 730), seatY: 466, scale: 0.235, dx: 2 },
            { name: "sleeve", sheet: bridge, crop: Qt.rect(450, 10, 338, 730), seatY: 466, scale: 0.235, dx: 5 },
            { name: "yawn", sheet: original, crop: Qt.rect(180, 0, 332, 668), seatY: 414, scale: 0.249, dx: 5 },
            { name: "tuck", sheet: bridge, crop: Qt.rect(790, 65, 464, 550), seatY: 490, scale: 0.225, dx: 6 },
            { name: "lean", sheet: original, crop: Qt.rect(664, 66, 550, 480), seatY: 400, scale: 0.244, dx: 0 },
            { name: "lower", sheet: bridge, crop: Qt.rect(10, 805, 625, 350), seatY: 329, scale: 0.24, dx: 0 },
            { name: "sleep", sheet: original, crop: Qt.rect(20, 780, 600, 320), seatY: 294, scale: 0.253, dx: 0 },
            { name: "rise", sheet: bridge, crop: Qt.rect(640, 733, 599, 483), seatY: 464, scale: 0.219, dx: 0 },
            { name: "crown", sheet: original, crop: Qt.rect(727, 610, 378, 644), seatY: 406, scale: 0.264, dx: 0 },
            { name: "chin", sheet: ink, crop: Qt.rect(65,0,225,461), seatY: 306, scale: 0.345, dx: 4 },
            { name: "swing", sheet: ink, crop: Qt.rect(350,0,285,466), seatY: 306, scale: 0.343, dx: 6 },
            { name: "lift", sheet: ink, crop: Qt.rect(655,5,280,401), seatY: 307, scale: 0.34, dx: 5 },
            { name: "fold", sheet: ink, crop: Qt.rect(965,7,269,364), seatY: 308, scale: 0.338, dx: 3 },
            { name: "prop", sheet: ink, crop: Qt.rect(13,466,308,238), seatY: 305, scale: 0.348, dx: -3 },
            { name: "prop", sheet: ink, crop: Qt.rect(13,704,328,101), seatY: 67, scale: 0.348, dx: 0.48 },
            { name: "elbow", sheet: ink, crop: Qt.rect(608,500,309,200), seatY: 248, scale: 0.365, dx: -6 },
            { name: "elbow", sheet: ink, crop: Qt.rect(645,700,283,62), seatY: 48, scale: 0.365, dx: 2.76 },
            { name: "peek", sheet: ink, crop: Qt.rect(4,880,342,260), seatY: 242, scale: 0.367, dx: -8 },
            { name: "push", sheet: ink, crop: Qt.rect(347,856,310,294), seatY: 268, scale: 0.35, dx: -7 },
            { name: "rub", sheet: ink, crop: Qt.rect(978,812,224,442), seatY: 308, scale: 0.341, dx: -2 }
        ]
        delegate: Image {
            id: pose
            required property var modelData
            readonly property real ratio: stage.unit * modelData.scale
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: modelData.dx * stage.unit
            width: modelData.crop.width * ratio
            height: modelData.crop.height * ratio
            y: stage.seat - modelData.seatY * ratio
            source: stage.running ? modelData.sheet : ""
            sourceClipRect: modelData.crop
            asynchronous: true
            mipmap: true
            visible: stage.frame === modelData.name
            transform: Scale {
                origin.x: pose.width / 2
                origin.y: pose.modelData.seatY * pose.ratio
                yScale: 1 + breathing.amount
            }
            SequentialAnimation {
                id: breathing
                property real amount: 0
                running: pose.visible && stage.running && ["sleep", "lean", "nod", "yawn"].includes(stage.frame)
                loops: Animation.Infinite
                NumberAnimation { target: breathing; property: "amount"; to: 0.025; duration: 1550; easing.type: Easing.InOutSine }
                NumberAnimation { target: breathing; property: "amount"; to: 0; duration: 1900; easing.type: Easing.InOutSine }
            }
        }
    }

    Item {
        id: snore
        anchors.fill: parent
        visible: stage.frame === "sleep"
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
