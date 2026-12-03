import QtQuick
import QtQuick.Effects
import QtMultimedia
import "."
import "gacha_logic.js" as Gacha
import "window_frame_logic.js" as Frame

// The song gacha in the center notch (gacha_logic.js holds the rules). A reel of covers runs
// right to left under a pointer, ticking as each cover passes it, quick at first and then a long
// slow-down until the last few crawl by; the winner pops, a ring leaves it, its name comes up and
// it starts playing. All of it inside the notch's own row: small covers, the name beside the winner.
// The colour wash behind the whole notch is NotchGachaWash (in TopHeaderBar); it follows washReel.
// Lite mode: a short roll, no sounds, no glow, no wash.
Item {
    id: root

    property var candidates: []
    property var coverOf: null
    property bool liteMode: false
    property color accentColor: Theme.accent
    property int token: 0                   // a new token starts a new roll
    signal won(var track)
    signal finished()

    readonly property int count: candidates ? candidates.length : 0
    readonly property real focusSize: 32
    readonly property real itemSize: 20
    readonly property real slot: 27
    readonly property int sideSlots: 2
    readonly property real reelY: height / 2

    // "rolling" -> "landed"
    property string phase: ""
    property real reel: 0
    property int winner: -1
    readonly property var result: winner >= 0 && winner < count ? candidates[winner] : null
    // covers per second, smoothed: stretches the covers and swells the glow with the spin
    property real speed: 0
    property real lastReel: 0
    property real pointerKick: 0
    property real pointerKickVel: 0
    property real landPop: 1
    property real burst: 0
    property real reveal: 0                 // the winner's name, 0 -> 1

    readonly property real revealW: titleCol.implicitWidth
    implicitWidth: 2 * sideSlots * slot + focusSize + 28 + (reveal > 0 ? (revealW + 14) * reveal : 0)
    implicitHeight: 46

    function coverAt(i) {
        var t = i >= 0 && i < count ? candidates[i] : null;
        return t && coverOf ? (coverOf(t) || "") : "";
    }

    function start() {
        doneTimer.stop();
        burst = 0;
        if (count < 2) { finished(); return; }
        phase = "rolling";
        winner = -1;
        reveal = 0;
        landPop = 1;
        var plan = Gacha.planRoll(reel, count, Math.random, liteMode);
        rollAnim.stop();
        rollAnim.from = Math.round(reel);
        rollAnim.to = plan.landing;
        rollAnim.duration = plan.durationMs;
        pendingWinner = plan.winner;
        lastTick = Math.round(reel);
        // straight off: the lever's pull was the wind-up, a pause here reads as a stall
        rollAnim.start();
    }
    property int pendingWinner: -1
    // the payload's songs and layout arrive with the token: start once they have all landed
    onTokenChanged: if (token > 0) Qt.callLater(start)
    Component.onCompleted: if (token > 0) Qt.callLater(start)

    // the notch opens first, then the reel goes
    NumberAnimation {
        id: rollAnim
        target: root
        property: "reel"
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Gacha.ROLL_BEZIER
        onFinished: root.land()
    }

    function land() {
        winner = pendingWinner;
        phase = "landed";
        if (!liteMode) winSound.play();
        popAnim.restart();
        if (!liteMode) burstAnim.restart();
        revealAnim.restart();
        if (result) won(result);
        doneTimer.restart();
    }
    SequentialAnimation {
        id: popAnim
        NumberAnimation { target: root; property: "landPop"; from: 1; to: 1.12; duration: 120; easing.type: Easing.OutQuad }
        SpringAnimation { target: root; property: "landPop"; to: 1; spring: 5; damping: 0.18 }
    }
    NumberAnimation { id: burstAnim; target: root; property: "burst"; from: 0.001; to: 1; duration: 1100; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0.7, 0.3, 1, 1, 1] }
    NumberAnimation { id: revealAnim; target: root; property: "reveal"; from: 0; to: 1; duration: 520; easing.type: Easing.OutCubic }
    Timer { id: doneTimer; interval: 2800; onTriggered: root.finished() }

    // every cover passing the pointer ticks and knocks the pointer back a little
    property int lastTick: 0
    property double lastTickAt: 0
    onReelChanged: {
        var i = Math.round(reel);
        if (i === lastTick || phase !== "rolling") return;
        lastTick = i;
        pointerKickVel -= 6;
        if (liteMode) return;
        // at full speed the covers pass faster than clicks can sound apart: a rattle
        var now = Date.now();
        if (now - lastTickAt < 28) return;
        lastTickAt = now;
        var fx = ticks[tickNext];
        tickNext = (tickNext + 1) % ticks.length;
        fx.play();
    }
    property int tickNext: 0
    readonly property var ticks: [tick0, tick1, tick2]
    SoundEffect { id: tick0; source: Qt.resolvedUrl("../assets/sounds/gacha_tick.wav"); volume: 0.45 }
    SoundEffect { id: tick1; source: Qt.resolvedUrl("../assets/sounds/gacha_tick.wav"); volume: 0.45 }
    SoundEffect { id: tick2; source: Qt.resolvedUrl("../assets/sounds/gacha_tick.wav"); volume: 0.45 }
    SoundEffect { id: winSound; source: Qt.resolvedUrl("../assets/sounds/gacha_win.wav"); volume: 0.6 }

    FrameAnimation {
        running: root.visible && (root.phase === "rolling" || Math.abs(root.pointerKick) > 0.01 || Math.abs(root.pointerKickVel) > 0.01 || root.speed > 0.05)
        onTriggered: {
            var dt = Math.min(0.05, Math.max(0.001, frameTime));
            var inst = Math.abs(root.reel - root.lastReel) / dt;
            root.lastReel = root.reel;
            root.speed += (inst - root.speed) * (1 - Math.exp(-dt / 0.12));
            if (root.speed < 0.05 && root.phase !== "rolling") root.speed = 0;
            var s = Frame.springStep(root.pointerKick, root.pointerKickVel, 0, 0.21, 0.4, dt);
            root.pointerKick = s[0]; root.pointerKickVel = s[1];
        }
    }
    // the wash's clock and its trailing copy of the reel
    property real washReel: 0
    property real clock: 0
    FrameAnimation {
        running: root.visible && !root.liteMode && root.phase !== ""
        onTriggered: {
            var dt = Math.min(0.05, Math.max(0.001, frameTime));
            root.clock += dt;
            root.washReel += (root.reel - root.washReel) * (1 - Math.exp(-dt / 0.22));
        }
    }
    onPhaseChanged: if (phase === "rolling" && Math.abs(washReel - reel) > count) washReel = reel
    readonly property real rush: Math.min(1, speed / 30)

    // the glow behind the big cover: breathing at rest, swelling with the spin, flaring on a win
    Rectangle {
        id: glow
        visible: !root.liteMode
        readonly property real flare: root.burst > 0 ? Math.sin(root.burst * Math.PI) * 0.55 : 0
        width: root.focusSize * (1.15 + root.rush * 0.35 + flare)
        height: width
        radius: width / 2
        x: root.width / 2 + reelBox.shiftX - width / 2
        y: root.reelY - height / 2
        color: Qt.lighter(root.accentColor, 1.2)
        opacity: 0.35 + 0.3 * root.rush
        layer.enabled: visible
        layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 18 }
    }

    // the win: a ring that leaves the winner and fades as it grows
    Rectangle {
        visible: !root.liteMode && root.burst > 0 && root.burst < 1
        readonly property real d: root.focusSize * (1.1 + root.burst * 2.2)
        width: d; height: d; radius: d / 2
        x: root.width / 2 + reelBox.shiftX - d / 2
        y: root.reelY - d / 2
        color: "transparent"
        border.width: Math.max(1, (1 - root.burst) * 4)
        border.color: Qt.rgba(1, 1, 1, (1 - root.burst) * 0.85)
    }

    // ---- the reel ----
    Item {
        id: reelBox
        anchors.fill: parent
        // the inline reel steps left to make room for the winner's name
        readonly property real shiftX: -(root.revealW + 14) / 2 * root.reveal
        Repeater {
            model: root.count
            delegate: RoundedImage {
                id: cov
                required property int index
                readonly property real d: Gacha.reelDistance(index, root.reel, root.count)
                readonly property real near: Math.max(0, Math.min(1, 1 - Math.abs(d)))
                readonly property bool isWinner: root.phase === "landed" && index === root.winner
                // a fast reel stretches its covers a touch along the spin
                readonly property real stretch: 1 + Math.min(0.14, root.speed / 220)
                readonly property real size: root.itemSize + (root.focusSize - root.itemSize) * near
                // after the win the others step back
                readonly property real fadeOthers: root.phase === "landed" && !isWinner ? root.reveal : 0
                width: size; height: size
                x: root.width / 2 + reelBox.shiftX - d * root.slot - size / 2
                y: root.reelY - size / 2
                z: near
                radius: 6
                source: root.coverAt(index)
                sourceSize: Qt.size(64, 64)
                useInitialsFallback: false
                placeholderColor: Qt.rgba(1, 1, 1, 0.12)
                opacity: Math.max(0, Math.min(1, root.sideSlots + 0.6 - Math.abs(d))) * (1 - fadeOthers)
                visible: opacity > 0.01
                transform: Scale {
                    origin.x: cov.width / 2; origin.y: cov.height / 2
                    xScale: cov.stretch * (cov.isWinner ? root.landPop : 1)
                    yScale: (1 / Math.sqrt(cov.stretch)) * (cov.isWinner ? root.landPop : 1)
                }
            }
        }
        // the pointer: a small wedge in the accent colour above the big cover,
        // knocked back by each cover that passes
        Canvas {
            id: pointer
            readonly property real w: 9
            readonly property real h: 6
            width: w; height: h
            x: root.width / 2 + reelBox.shiftX - w / 2
            y: root.reelY - root.focusSize / 2 - h - 1
            z: 5
            visible: root.phase === "rolling"
            transformOrigin: Item.Top
            rotation: Math.max(-28, Math.min(28, root.pointerKick * 6))
            onPaint: {
                var c = getContext("2d");
                c.reset();
                c.fillStyle = Qt.lighter(root.accentColor, 1.35);
                c.beginPath();
                c.moveTo(0, 0); c.lineTo(w, 0); c.lineTo(w / 2, h); c.closePath();
                c.fill();
            }
            Connections { target: root; function onAccentColorChanged() { pointer.requestPaint(); } }
        }
    }

    // ---- the winner's name, beside it ----
    Column {
        id: titleCol
        spacing: 1
        opacity: root.reveal
        x: root.width / 2 + reelBox.shiftX + root.focusSize / 2 + 14
        y: (root.height - height) / 2 + 8 * (1 - root.reveal)
        width: Math.min(implicitWidth, 240)
        Text {
            width: Math.min(implicitWidth, 240)
            text: root.result ? (root.result.title || root.result.name || "") : ""
            color: "#ffffff"
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            width: Math.min(implicitWidth, 240)
            text: root.result ? (root.result.artist || "") : ""
            color: Qt.rgba(1, 1, 1, 0.7)
            font.family: Theme.fontFamily
            font.pixelSize: 12
            elide: Text.ElideRight
        }
    }

    Accessible.role: Accessible.Animation
    Accessible.name: root.result ? I18n.tr("Trúng: ", "You got: ") + (root.result.title || "") : I18n.tr("Đang quay gacha", "Rolling for a song")
}
