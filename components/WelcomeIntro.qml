import QtQuick
import QtQuick.Effects

// First-run hello before the listener card, built like a poster. The mascot stands on a slowly
// turning record, "Nutsty" springs up letter by letter and then gets her crooked crown dropped on
// it. Pressing start spins the record up and a honey curtain sweeps across into the card screen.
// Only fresh installs see it; returning users go straight to the card.
Item {
    id: root
    anchors.fill: parent

    property bool liteMode: false
    // seconds since show(); every entrance reads this one clock
    property real t: 0
    // the curtain's right edge in screen widths: 0..1 covers the page, curtainSpan..travel uncovers it
    property real wipe: 0
    readonly property real curtainSpan: 1.45
    readonly property real travel: 1 + curtainSpan
    readonly property bool sweeping: wipeAnim.running
    readonly property bool covered: wipe >= 1

    // record spin in degrees, its speed in degrees per second (pressing start winds it up)
    property real spin: 0
    property real spinSpeed: 14
    // pointer parallax, eased toward the target each frame
    property real lookX: 0
    property real lookY: 0

    signal started()

    // the line that leads into the wordmark; one is picked each time, all read straight into "Nutsty"
    readonly property var leadLines: [
        I18n.tr("Ê ê, lần đầu ghé", "Psst, first time at"),
        I18n.tr("Ủa người mới hả? Mời vào", "Oh, a new face? Step into"),
        I18n.tr("Này này, khách mới của", "Hey hey, fresh face at")
    ]
    property int leadIndex: 0
    // pressing-start hover revs the record a little, so the button and the disc feel connected
    property real hoverRev: 0
    Behavior on hoverRev { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
    property real crownTip: startButton.hot ? 14 : 0
    Behavior on crownTip { SpringAnimation { spring: 4; damping: 0.18 } }

    function show() {
        wipeAnim.stop();
        root.wipe = 0;
        root.spinSpeed = 14;
        root.leadIndex = Math.floor(Math.random() * root.leadLines.length);
        // Lite: everything already in place, nothing turning
        root.t = root.liteMode ? 10 : 0;
        startButton.forceActiveFocus();
    }

    function start() {
        if (root.sweeping || root.covered) return;
        if (!root.liteMode) spinUp.restart();
        wipeAnim.restart();
    }

    function clamp(v, a, b) { return Math.max(a, Math.min(b, v)); }
    function ease(v) { var x = clamp(v, 0, 1), u = 1 - x; return 1 - u * u * u * u; }
    function easeBack(v, k) { var x = clamp(v, 0, 1) - 1, c = k + 1; return 1 + c * x * x * x + k * x * x; }
    function phase(start, dur) { return clamp((root.t - start) / dur, 0, 1); }

    FrameAnimation {
        running: root.visible && !root.covered
        onTriggered: {
            var dt = Math.min(frameTime, 0.05);
            root.t += dt;
            if (root.liteMode) return;
            root.spin = (root.spin + (root.spinSpeed + root.hoverRev) * dt) % 360;
            var k = Math.min(1, dt * 5);
            root.lookX += (hover.targetX - root.lookX) * k;
            root.lookY += (hover.targetY - root.lookY) * k;
        }
    }

    NumberAnimation {
        id: spinUp
        target: root; property: "spinSpeed"; to: 900
        duration: 520; easing.type: Easing.InQuad
    }

    // in from the left until it covers everything, hand over to the card, then on off the right
    SequentialAnimation {
        id: wipeAnim
        NumberAnimation { target: root; property: "wipe"; from: 0; to: 1; duration: 520; easing.type: Easing.InCubic }
        ScriptAction { script: root.started() }
        NumberAnimation { target: root; property: "wipe"; to: root.travel; duration: 760; easing.type: Easing.OutCubic }
    }

    HoverHandler {
        id: hover
        readonly property real targetX: hovered ? (point.position.x / Math.max(1, root.width) - 0.5) : 0
        readonly property real targetY: hovered ? (point.position.y / Math.max(1, root.height) - 0.5) : 0
    }

    // swallow clicks so the card overlay underneath doesn't fly off early
    MouseArea {
        anchors.fill: parent
        enabled: !root.covered
        onWheel: wheel => wheel.accepted = true
    }

    FontLoader { id: serifFont; source: "../assets/fonts/InstrumentSerif-Italic.ttf" }
    readonly property string serifFamily: serifFont.status === FontLoader.Ready && serifFont.name !== "" ? serifFont.name : "Instrument Serif"

    readonly property real mascotHeight: Math.min(height * 0.97, width * 0.62 * 1.5)
    readonly property real mascotWidth: mascotHeight * 2 / 3
    readonly property real side: Math.max(28, width * 0.065)
    readonly property real stageX: width - Math.max(8, width * 0.05) - mascotWidth * 0.48
    readonly property real nameSize: clamp(width * 0.15, 96, 176)

    Item {
        id: poster
        anchors.fill: parent
        visible: !root.covered

        // warm light behind her, painted once per size
        Canvas {
            anchors.fill: parent
            opacity: root.ease(root.phase(0, 0.8))
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                var ctx = getContext("2d");
                ctx.reset();
                var cx = root.stageX, cy = height * 0.44;
                var g = ctx.createRadialGradient(cx, cy, 0, cx, cy, Math.max(width, height) * 0.62);
                g.addColorStop(0, "rgba(222, 176, 108, 0.30)");
                g.addColorStop(0.45, "rgba(164, 114, 50, 0.10)");
                g.addColorStop(1, "rgba(164, 114, 50, 0)");
                ctx.fillStyle = g;
                ctx.fillRect(0, 0, width, height);
            }
        }

        // record and mascot are flattened into one layer before the fade, so her
        // fading body still covers the record instead of letting it show through
        Item {
            id: stage
            anchors.fill: parent
            visible: false
            layer.enabled: true

            // the record she stands on: painted once, turned by the frame clock
            Item {
                id: record
                readonly property real p: root.ease(root.phase(0.05, 0.9))
                width: root.mascotHeight * 0.92
                height: width
                x: root.stageX - width / 2 - root.lookX * 26
                y: root.height * 0.44 - height / 2 - root.lookY * 18
                opacity: p
                scale: 0.86 + 0.14 * p

                VinylDisc {
                    anchors.fill: parent
                    rotation: root.spin
                }
            }

            // she stands on the bottom edge
            Image {
                id: mascot
                readonly property real p: root.ease(root.phase(0.15, 0.8))
                width: root.mascotWidth
                height: root.mascotHeight
                x: root.width - width - Math.max(8, root.width * 0.05) - root.lookX * 12
                y: root.height - height + Math.round(height * 0.04) - root.lookY * 8 + (1 - p) * 34
                opacity: status === Image.Ready ? p : 0
                source: Qt.resolvedUrl("../assets/mascot/welcome.png")
                sourceSize.width: 800
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                smooth: true
                mipmap: true
            }
        }

        // the lowest part of her (and the record behind) melts into the backdrop
        Rectangle {
            id: stageFade
            anchors.fill: parent
            visible: false
            layer.enabled: true
            readonly property real restTop: root.height - root.mascotHeight * 0.96
            gradient: Gradient {
                GradientStop { position: 0.0; color: "white" }
                GradientStop { position: Math.max(0, Math.min(1, (stageFade.restTop + root.mascotHeight * 0.74) / Math.max(1, root.height))); color: "white" }
                GradientStop { position: Math.max(0, Math.min(1, (stageFade.restTop + root.mascotHeight * 0.96) / Math.max(1, root.height))); color: "transparent" }
            }
        }
        MultiEffect {
            anchors.fill: parent
            source: stage
            autoPaddingEnabled: false
            maskEnabled: true
            maskSource: stageFade
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

        Column {
            id: copy
            x: root.side + root.lookX * 6
            width: Math.min(600, root.width - root.mascotWidth - root.side)
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: root.height * 0.04

            Text {
                id: helloLine
                readonly property real p: root.ease(root.phase(0.35, 0.5))
                text: root.leadLines[root.leadIndex % root.leadLines.length]
                color: "#FFF4DC"
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(root.nameSize * 0.26)
                font.weight: Font.Bold
                font.letterSpacing: -0.5
                opacity: p
                transform: Translate { y: (1 - helloLine.p) * 16 }
            }

            // the name, one letter at a time, each springing up from a tilt
            Item {
                id: wordmark
                width: letters.width
                height: root.nameSize * 0.98
                Row {
                    id: letters
                    y: -Math.round(root.nameSize * 0.16)
                    spacing: -Math.round(root.nameSize * 0.055)
                    Repeater {
                        id: letterRepeater
                        model: ["N", "u", "t", "s", "t", "y"]
                        Text {
                            id: letter
                            readonly property real p: root.phase(0.5 + index * 0.065, 0.55)
                            readonly property real pop: root.easeBack(p, 2.2)
                            text: modelData
                            color: Theme.accentGreen
                            font.family: root.serifFamily
                            font.italic: true
                            font.pixelSize: root.nameSize
                            opacity: root.clamp(p * 3, 0, 1)
                            transform: [
                                Rotation { origin.x: letter.width / 2; origin.y: letter.height * 0.8; angle: (1 - letter.pop) * -14 },
                                Translate { y: (1 - letter.pop) * root.nameSize * 0.32 }
                            ]
                        }
                    }
                }

                // her crooked crown drops onto the last letter and lands tilted, about to slip off
                CrookedCrown {
                    id: crown
                    readonly property Item lastLetter: letterRepeater.count > 5 ? letterRepeater.itemAt(5) : null
                    readonly property real p: root.phase(1.15, 0.7)
                    readonly property real land: root.easeBack(p, 2.6)
                    width: root.nameSize * 0.46
                    x: lastLetter ? letters.x + lastLetter.x + lastLetter.width * 0.3 : 0
                    // lands with its rim on the top of the y's right arm
                    y: letters.y + root.nameSize * 0.5 - height - (1 - land) * root.nameSize * 0.9
                    opacity: root.clamp(p * 4, 0, 1)
                    // hovering the button tips it further, as if it's about to slip off
                    rotation: 18 + root.crownTip + (1 - land) * -70
                }
            }

            Item { width: 1; height: 16 }

            Column {
                id: rest
                readonly property real p: root.ease(root.phase(1.25, 0.6))
                width: parent.width
                opacity: p
                transform: Translate { y: (1 - rest.p) * 14 }

                Text {
                    width: Math.min(parent.width, 440)
                    wrapMode: Text.WordWrap
                    lineHeight: 1.3
                    text: I18n.tr("Nhạc trong máy, nhạc trên mạng, kéo cả hội vô nghe chung. Lẹ lên, đĩa quay rồi kìa!",
                                  "Your files, the web's music, the whole crew listening along. Hurry, the record's already spinning!")
                    color: Qt.rgba(1, 0.94, 0.84, 0.7)
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }

                Item { width: 1; height: 32 }

                // one clean honey button; the delight is in what it touches: hovering tips the crown on
                // the wordmark further over and revs the record behind her
                HoneySlabButton {
                    id: startButton
                    text: I18n.tr("Quẩy thôi", "Let's roll")
                    onHotChanged: root.hoverRev = hot ? 90 : 0
                    onClicked: root.start()
                }
                Item { width: 1; height: 12 }

                Text {
                    text: I18n.tr("hoặc nhấn Enter", "or press Enter")
                    color: Qt.rgba(1, 0.94, 0.84, 0.38)
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
            }
        }
    }

    HoneyCurtain {
        wipe: root.wipe
        span: root.curtainSpan
        serifFamily: root.serifFamily
    }
}
