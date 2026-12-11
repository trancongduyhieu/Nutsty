import QtQuick
import QtQuick.Shapes
import "."

// The player bar's volume: a speaker that tells the level by its waves (0 to 3) and, when the pointer
// rests on it, slides a thin fader out to its left. The width it takes is `trackWidth`; the bar's
// middle gives that much up, so the rest of the bar keeps its place.
// Click the speaker to mute, the wheel steps 5 (Shift: 1), a press on the rail glides there and a drag
// follows the pointer. Pulling past either end stretches the rail a little and it springs back.
Item {
    id: fader

    property real volume: 100
    property real prevVolume: 100        // where a mute returns to: a faint mark on the rail while muted
    property color accentColor: Theme.accent
    readonly property color rose: "#f43f5e" // muted, as the Muted Rose of delete buttons
    property bool locked: false          // bit-perfect: the DAC sets the level, the control is off

    signal volumeRequested(real v)
    signal muteToggled()

    readonly property bool dragging: railMouse.pressed
    readonly property bool open: intentOpen || dragging || peeking
    readonly property real trackWidth: track.width
    readonly property real railLength: 88

    property bool intentOpen: false
    property bool peeking: false
    // Lite mode: the bar still makes room, but in one quick step instead of a glide
    readonly property bool liteMode: typeof win !== "undefined" && win && !!win.liteMode

    // a level change from elsewhere (keys, the IPC) opens the fader for a moment, with its number
    function peek(ms) {
        if (fader.locked) return;
        fader.peeking = true;
        peekTimer.interval = ms || 1000;
        peekTimer.restart();
    }

    implicitWidth: track.width + speaker.width
    implicitHeight: 40
    width: implicitWidth
    opacity: fader.locked ? 0.45 : 1.0

    HoverHandler {
        id: hover
        enabled: !fader.locked
        onHoveredChanged: {
            if (hovered) {
                closeTimer.stop();
            } else {
                openTimer.stop();
                if (!fader.dragging) closeTimer.restart();
            }
        }
    }
    // Hover intent: the speaker opens the fader only for a pointer that comes to rest on it.
    // Every move of more than a couple of px starts the wait again (speakerMouse), so a pointer
    // sweeping across the bar never opens it, however slowly it crosses those 40 px.
    Timer { id: openTimer; interval: 180; onTriggered: if (speakerMouse.containsMouse) fader.intentOpen = true }
    Timer { id: closeTimer; interval: 500; onTriggered: if (!hover.hovered && !fader.dragging) fader.intentOpen = false }
    Timer { id: peekTimer; interval: 1000; onTriggered: fader.peeking = false }
    onLockedChanged: if (locked) { intentOpen = false; peeking = false; }

    function step(delta) { fader.volumeRequested(Math.max(0, Math.min(100, Math.round(fader.volume + delta)))); }

    // ------------------------------------------------------------------ the fader
    Item {
        id: track
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        height: parent.height
        width: fader.open ? fader.railLength + 16 : 0
        clip: true
        opacity: fader.open ? 1 : 0
        visible: width > 0.5
        // Making room is the one authored move: an unhurried glide out, a quicker tuck back in.
        // The speaker stays under the pointer the whole time (the bar's middle gives up the width).
        Behavior on width {
            NumberAnimation {
                duration: fader.liteMode ? 120 : (fader.open ? 320 : 240)
                easing.type: fader.open ? Easing.OutQuart : Easing.InOutCubic
            }
        }
        // the rail fades in behind the opening edge and is gone early on the way back
        Behavior on opacity {
            NumberAnimation {
                duration: fader.open ? 200 : 140
                easing.type: Easing.OutCubic
            }
        }

        // the drawn level glides to a clicked spot, then sticks to the pointer while it drags
        property bool follow: false
        property real shown: fader.volume
        Behavior on shown { enabled: !track.follow; SpringAnimation { spring: 5; damping: 0.42; epsilon: 0.05 } }
        readonly property real level: Math.max(0, Math.min(100, shown)) / 100

        // rubber band past either end, in px (negative: past the start)
        property real stretch: 0
        Behavior on stretch { enabled: !fader.dragging; SpringAnimation { spring: 6; damping: 0.3; epsilon: 0.05 } }

        readonly property bool thick: railMouse.containsMouse || fader.dragging

        Rectangle {
            id: rail
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            width: fader.railLength
            height: track.thick ? 6 : 3
            radius: height / 2
            color: Qt.rgba(fader.accentColor.r, fader.accentColor.g, fader.accentColor.b, 0.22)
            Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutExpo } }
            transform: Scale {
                origin.x: track.stretch >= 0 ? 0 : rail.width
                xScale: 1 + Math.abs(track.stretch) / rail.width
            }

            // where a click would land
            Rectangle {
                height: parent.height
                radius: parent.radius
                width: Math.max(0, Math.min(rail.width, railMouse.mouseX - rail.x))
                color: Qt.rgba(fader.accentColor.r, fader.accentColor.g, fader.accentColor.b, 0.30)
                opacity: railMouse.containsMouse && !fader.dragging ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 150 } }
            }

            Rectangle {
                height: parent.height
                radius: parent.radius
                width: rail.width * track.level
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(fader.accentColor.r, fader.accentColor.g, fader.accentColor.b, 0.55) }
                    GradientStop { position: 1.0; color: fader.accentColor }
                }
            }

            // the level a mute will return to
            Rectangle {
                x: rail.width * Math.max(0, Math.min(100, fader.prevVolume)) / 100 - 1
                anchors.verticalCenter: parent.verticalCenter
                width: 2
                height: rail.height + 6
                radius: 1
                color: Qt.rgba(fader.accentColor.r, fader.accentColor.g, fader.accentColor.b, 0.45)
                opacity: fader.volume === 0 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 250 } }
            }

            // the fader cap, a mixer's slim handle rather than a dot
            Rectangle {
                id: cap
                x: rail.width * track.level - width / 2
                anchors.verticalCenter: parent.verticalCenter
                width: 4
                height: fader.dragging ? 16 : 14
                radius: 2
                color: "#ffffff"
                Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                transform: Scale {
                    origin.y: cap.height / 2
                    yScale: track.thick ? 1 : 0
                    Behavior on yScale { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                }
            }
        }

        Text {
            id: levelText
            readonly property bool shownNow: fader.dragging || fader.peeking
            text: Math.round(fader.volume)
            x: rail.x + rail.width * track.level - width / 2
            y: rail.y - height - 4 + (shownNow ? 0 : 3)
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.weight: Font.Medium
            font.features: { "tnum": 1 }
            color: fader.volume === 0 ? fader.rose : Qt.rgba(1, 1, 1, 0.92)
            style: Text.Raised
            styleColor: Qt.rgba(0, 0, 0, 0.35)
            opacity: shownNow ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            Behavior on y { NumberAnimation { duration: 250; easing.type: Easing.OutExpo } }
        }

        MouseArea {
            id: railMouse
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            enabled: fader.open && !fader.locked

            function levelAt(mx) { return (mx - rail.x) / rail.width; }
            function apply(mx) {
                var raw = levelAt(mx);
                var past = raw < 0 ? raw * rail.width : (raw > 1 ? (raw - 1) * rail.width : 0);
                track.stretch = past === 0 ? 0 : (past > 0 ? 1 : -1) * Math.min(7, Math.sqrt(Math.abs(past)) * 1.6);
                fader.volumeRequested(Math.round(Math.max(0, Math.min(1, raw)) * 100));
            }

            onPressed: mouse => {
                track.follow = false;
                followTimer.restart();
                apply(mouse.x);
            }
            onPositionChanged: mouse => { if (pressed) apply(mouse.x); }
            onReleased: {
                followTimer.stop();
                track.follow = false;
                track.stretch = 0;
                if (!hover.hovered) closeTimer.restart();
            }
            onCanceled: { followTimer.stop(); track.follow = false; track.stretch = 0; }
            onWheel: wheel => {
                fader.step((wheel.angleDelta.y > 0 ? 1 : -1) * ((wheel.modifiers & Qt.ShiftModifier) ? 1 : 5));
                fader.peek(900);
            }
        }
        Timer { id: followTimer; interval: 140; onTriggered: if (railMouse.pressed) track.follow = true }
    }

    // ------------------------------------------------------------------ the speaker
    Item {
        id: speaker
        anchors.right: parent.right
        width: 40
        height: parent.height
        readonly property int waves: fader.volume <= 0 ? 0 : (fader.volume < 34 ? 1 : (fader.volume < 67 ? 2 : 3))
        readonly property color ink: fader.volume === 0 ? fader.rose : (fader.open ? fader.accentColor : "#ffffff")
        scale: speakerMouse.containsMouse ? 1.08 : 1.0
        Behavior on scale { NumberAnimation { duration: 120 } }

        Item {
            id: glyph
            anchors.centerIn: parent
            width: 20
            height: 20

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: 0
                    strokeColor: "transparent"
                    fillColor: speaker.ink
                    startX: 9.5; startY: 3
                    PathLine { x: 5; y: 7 }
                    PathLine { x: 2.5; y: 7 }
                    PathLine { x: 2.5; y: 13 }
                    PathLine { x: 5; y: 13 }
                    PathLine { x: 9.5; y: 17 }
                    PathLine { x: 9.5; y: 3 }
                }
            }

            Repeater {
                // the three waves, nearest first: [startX, startY, endY, radius]
                model: [[12.4, 7.6, 12.4, 3.2], [14.4, 5.6, 14.4, 6.0], [16.4, 3.7, 16.3, 8.8]]
                Shape {
                    required property var modelData
                    required property int index
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    readonly property bool on: speaker.waves > index
                    opacity: on ? 1 : 0
                    scale: on ? 1 : 0.6
                    transformOrigin: Item.Left
                    Behavior on opacity { NumberAnimation { duration: 220 } }
                    Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                    ShapePath {
                        strokeWidth: 1.7
                        strokeColor: speaker.ink
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        startX: modelData[0]; startY: modelData[1]
                        PathArc { x: modelData[0]; y: modelData[2]; radiusX: modelData[3]; radiusY: modelData[3] }
                    }
                }
            }

            // muted: a cross where the waves were
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                opacity: fader.volume === 0 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }
                ShapePath {
                    strokeWidth: 1.7
                    strokeColor: fader.rose
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    startX: 13; startY: 7.5
                    PathLine { x: 18; y: 12.5 }
                    PathMove { x: 18; y: 7.5 }
                    PathLine { x: 13; y: 12.5 }
                }
            }
        }

        MouseArea {
            id: speakerMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: !fader.locked
            cursorShape: Qt.PointingHandCursor
            property point rest: Qt.point(-1, -1)
            onEntered: { rest = Qt.point(mouseX, mouseY); if (!fader.intentOpen) openTimer.restart(); }
            onPositionChanged: mouse => {
                if (fader.intentOpen) return;
                if (Math.abs(mouse.x - rest.x) + Math.abs(mouse.y - rest.y) > 2) {
                    rest = Qt.point(mouse.x, mouse.y);
                    openTimer.restart();
                }
            }
            onExited: openTimer.stop()
            onClicked: fader.muteToggled()
            onWheel: wheel => {
                fader.intentOpen = true;
                fader.step((wheel.angleDelta.y > 0 ? 1 : -1) * ((wheel.modifiers & Qt.ShiftModifier) ? 1 : 5));
                fader.peek(900);
            }
        }
    }
}
