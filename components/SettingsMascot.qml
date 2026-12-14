pragma ComponentBehavior: Bound
import QtQuick
import "."

Item {
    id: stage
    required property color accentColor
    required property bool animate
    readonly property bool running: visible && animate
    // Drawing, duration, torso angles, lower-leg angles (degrees), easing.
    // Paired entry/exit angles carry momentum across changes of drawing.
    readonly property var rest: [
        ["sit", 15000], ["sway", 23630],
        ["nod", 1350, -2, 1, 0, 0, Easing.InOutSine],
        ["hand", 165, 1, 0], ["chin", 145, 0, -1], ["sleeve", 145, -1, -3],
        ["yawn", 1230, -3, 2, 0, 0, Easing.InOutSine],
        ["sleeve", 140, 2, 1], ["chin", 135, 1, 0], ["hand", 175, 0, -1],
        ["nod", 240, -1, -1, 0, -13, Easing.InQuad],
        ["ankles", 130, 0, -1, 12, 0], ["swing", 130, 0, -2, 2, -16],
        ["lift", 120, 2, 0], ["knees", 115, 0, -1], ["fold", 135, 1, -2],
        ["tuck", 160, 2, -2], ["prop", 170, 2, -2], ["brace", 210, 1, -3],
        ["lean", 600, 2, -6, 0, 0, Easing.InQuad],
        ["cheek", 200, 4, -2], ["elbow", 175, 2, -3],
        ["pillow", 220, 3, -1], ["lower", 280, 2, 0, 0, 0, Easing.OutSine],
        ["sleep", 0]
    ]
    readonly property var wake: [
        ["stir", 340, -2, 2, 0, 0, Easing.InSine],
        ["peek", 220, -2, 3], ["push", 180, -4, 3],
        ["forearm", 175, -3, 3], ["rise", 205, -3, 4],
        ["edge", 180, -3, 2], ["tuck", 140, -3, 2],
        ["fold", 125, -2, 1], ["knees", 110, -1, 0], ["lift", 115, 0, 2],
        ["swing", 140, -2, 0, -16, 2], ["ankles", 135, -1, 0, 0, 12],
        ["rub", 300, -1, 2, -13, 0, Easing.OutCubic],
        ["crown", 800, 2, -2, 0, 0, Easing.InOutSine],
        ["rub", 260, -2, 0, 0, 0, Easing.OutSine], ["sit", 0]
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

    property real progress: 0
    readonly property var stroke: timeline[step] || []
    readonly property real tilt: (stroke[2] ?? 0) * (1 - progress) + (stroke[3] ?? 0) * progress
    readonly property real kick: (stroke[4] ?? 0) * (1 - progress) + (stroke[5] ?? 0) * progress
    NumberAnimation {
        id: travel
        target: stage
        property: "progress"
        from: 0
        to: 1
    }

    function play(up, index) {
        clock.stop()
        travel.stop()
        progress = 0
        waking = up
        step = index
        frame = timeline[step][0]
        const delay = timeline[step][1]
        if (running && delay > 0) {
            if (stroke.length > 2) {
                travel.duration = delay
                travel.easing.type = stroke[6] ?? Easing.Linear
                travel.start()
            }
            clock.interval = delay
            clock.start()
        }
    }

    function activity() {
        if (!running || waking) return
        // Join the return path at the current height, even during a turn.
        const entry = {
            sleep: "stir", lower: "stir", pillow: "stir", elbow: "push", cheek: "push",
            lean: "forearm", brace: "edge", prop: "edge", tuck: "fold", fold: "knees",
            knees: "lift", lift: "swing", swing: "ankles", ankles: "rub",
            yawn: "rub", sleeve: "rub", chin: "rub", hand: "rub"
        }[frame]
        if (entry) play(true, wake.findIndex(draw => draw[0] === entry))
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
        width: stage.width * (["cheek", "elbow", "pillow", "lower", "sleep", "stir", "peek", "push", "forearm", "rise"].includes(stage.frame) ? 0.82 : 0.45)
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
    // Soften only the first instant of short poses. Leave the speaker and text sharp.
    Item {
        id: actor
        width: stage.width
        height: stage.height + 12 * stage.unit
        readonly property real holdMs: stage.stroke[1] ?? 0
        readonly property bool moving: stage.running && holdMs > 0 && holdMs <= 300
        layer.enabled: moving && GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: ShaderEffect {
            property variant source
            readonly property real fade: Math.max(0, 1 - stage.progress * actor.holdMs / 85)
            readonly property real trail: 0.005 * fade * fade
            fragmentShader: Qt.resolvedUrl("../assets/shaders/font_motion.frag.qsb")
        }

        Repeater {
            // Source bounds, contact line and scale at 190 px. Match head size
            // across poses, not their full bounding boxes (knees and arms move).
            readonly property string original: "../assets/mascot/rest-poses.png"
            readonly property string bridge: "../assets/mascot/rest-transitions.png"
            readonly property string ink: "../assets/mascot/sleep-motion.png"
            readonly property string ease: "../assets/mascot/sleep-inbetweens.png"
            model: [
                { name: "hand", sheet: ease, crop: Qt.rect(98,0,230,509), seatY: 342, scale: 0.307, dx: 0 },
                { name: "ankles", sheet: ease, crop: Qt.rect(473,0,302,519), seatY: 340, scale: 0.305, dx: 4 },
                { name: "knees", sheet: ease, crop: Qt.rect(878,0,337,420), seatY: 340, scale: 0.304, dx: 7 },
                { name: "brace", sheet: ease, crop: Qt.rect(19,510,398,360), seatY: 312, scale: 0.296, dx: -1 },
                { name: "cheek", sheet: ease, crop: Qt.rect(420,519,400,317), seatY: 291, scale: 0.304, dx: -4 },
                { name: "pillow", sheet: ease, crop: Qt.rect(842,560,412,270), seatY: 244, scale: 0.337, dx: -4 },
                { name: "stir", sheet: ease, crop: Qt.rect(12,900,408,304), seatY: 269, scale: 0.326, dx: -6 },
                { name: "forearm", sheet: ease, crop: Qt.rect(430,840,402,360), seatY: 320, scale: 0.284, dx: -6 },
                { name: "edge", sheet: ease, crop: Qt.rect(867,831,387,423), seatY: 340, scale: 0.28, dx: 2 },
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
            delegate: Item {
                id: pose
                z: 1
                required property var modelData
                readonly property real ratio: Math.max(0.001, stage.unit * modelData.scale)
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: modelData.dx * stage.unit
                width: modelData.crop.width * ratio
                height: modelData.crop.height * ratio
                y: stage.seat - modelData.seatY * ratio
                visible: stage.frame === modelData.name
                // Split just below the seat. The knee overlaps the thigh so the
                // lower leg can swing without lifting the planted hands.
                readonly property bool hinged: ["nod", "ankles", "swing", "rub"].includes(modelData.name)
                readonly property real hip: modelData.seatY * ratio
                readonly property real knee: hip + 6 * stage.unit
                readonly property real jointX: width / 2
                readonly property real pivotX: width / 2 - modelData.dx * stage.unit

                Image {
                    id: drawing
                    z: 1
                    width: pose.width
                    height: pose.hinged ? pose.knee : pose.height
                    source: stage.running ? pose.modelData.sheet : ""
                    sourceClipRect: Qt.rect(pose.modelData.crop.x, pose.modelData.crop.y,
                                           pose.modelData.crop.width, Math.round(height / pose.ratio))
                    asynchronous: true
                    mipmap: true
                    transform: [
                        Scale {
                            origin.x: pose.pivotX
                            origin.y: pose.hip
                            yScale: 1 + breathing.amount
                        },
                        Rotation {
                            origin.x: pose.pivotX
                            origin.y: pose.hip
                            angle: pose.visible ? stage.tilt : 0
                        }
                    ]
                }
                Image {
                    z: 0
                    visible: pose.hinged
                    width: pose.width
                    y: pose.knee - 6 * stage.unit
                    height: Math.max(0, pose.height - y)
                    source: pose.hinged ? drawing.source : ""
                    sourceClipRect: Qt.rect(pose.modelData.crop.x, pose.modelData.crop.y + pose.modelData.seatY,
                                           pose.modelData.crop.width, pose.modelData.crop.height - pose.modelData.seatY)
                    asynchronous: true
                    mipmap: true
                    transform: Rotation {
                        origin.x: pose.jointX
                        origin.y: 6 * stage.unit
                        angle: pose.visible ? stage.kick : 0
                    }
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
