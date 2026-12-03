import QtQuick
import QtQuick.Effects

// The card lifted toward the notch (NotchDrop), drawn over the whole window. It follows the pointer
// and has weight: it hangs from where it was grabbed and swings behind the pointer as it moves,
// rocking side to side a few times before it settles when the pointer stops; over the open mouth it is pulled toward it and shrinks, as if the notch were
// already drawing it in. Let go over the mouth, it is drawn in (240 ms, InCubic); anywhere else, or
// refused, it flies back to its card (320 ms); either flight leaves at the speed it was let go with. Lite mode: no shadow, no pull, no swing.
Item {
    id: root
    anchors.fill: parent
    property bool liteMode: false
    property real hotGlow: 0

    readonly property var payload: NotchDrop.payload
    // NotchDrop speaks window coordinates; this layer may sit inside a framed container
    property point origin: Qt.point(0, 0)
    readonly property real mouthDrawY: NotchDrop.mouthBottom + 40

    // the swing: an underdamped spring pulled toward an angle set by how fast the pointer moves
    property real sway: 0
    property real swayVel: 0
    property real lastX: NaN
    property real pointerVx: 0
    property real lastGX: NaN
    property real lastGY: NaN
    FrameAnimation {
        running: NotchDrop.dragging || root.hotGlow > 0.001 || Math.abs(root.sway) > 0.05 || Math.abs(root.swayVel) > 0.05
        onTriggered: {
            var dt = Math.min(0.05, frameTime);
            if (dt <= 0) return;
            var t = NotchDrop.hot && NotchDrop.verdict.ok && !root.liteMode ? 1 : 0;
            root.hotGlow += (t - root.hotGlow) * (1 - Math.exp(-dt / 0.08));
            if (Math.abs(root.hotGlow - t) < 0.001) root.hotGlow = t;

            if (root.liteMode || !NotchDrop.dragging) {
                root.lastX = NaN;
                root.pointerVx = 0;
                root.lastGX = NaN; root.lastGY = NaN;
                if (root.liteMode) { root.sway = 0; root.swayVel = 0; return; }
            } else {
                var x = NotchDrop.cursorX;
                var v = isNaN(root.lastX) ? 0 : (x - root.lastX) / dt;
                root.lastX = x;
                root.pointerVx += (v - root.pointerVx) * (1 - Math.exp(-dt / 0.05));
                // how fast the card itself is drawn moving (the pointer plus the mouth's pull), for
                // the flight to carry on from when it is let go
                var gx = ghost.x + ghost.width / 2, gy = ghost.y + ghost.height / 2;
                if (!isNaN(root.lastGX)) {
                    var a = 1 - Math.exp(-dt / 0.04);
                    ghost.vx += ((gx - root.lastGX) / dt - ghost.vx) * a;
                    ghost.vy += ((gy - root.lastGY) / dt - ghost.vy) * a;
                }
                root.lastGX = gx; root.lastGY = gy;
            }
            // it trails the pointer: moving right, the bottom hangs back to the left; over the open
            // mouth the notch's pull straightens it
            var target = Math.max(-12, Math.min(12, root.pointerVx * 0.016)) * (1 - root.hotGlow);
            root.swayVel += (170 * (target - root.sway) - 6 * root.swayVel) * dt;
            root.sway += root.swayVel * dt;
        }
    }

    Item {
        id: ghost
        property real cx: 0
        property real cy: 0
        property real k: 1
        property bool intoMouth: false
        readonly property real pull: NotchDrop.dragging ? 0.45 * root.hotGlow : 0
        visible: NotchDrop.dragging || NotchDrop.flying
        width: 84; height: 84
        x: (NotchDrop.dragging ? NotchDrop.cursorX + (NotchDrop.mouthX - NotchDrop.cursorX) * pull : cx) - width / 2 - root.origin.x
        y: (NotchDrop.dragging ? NotchDrop.cursorY + (root.mouthDrawY - NotchDrop.cursorY) * pull : cy) - height / 2 - root.origin.y
        scale: NotchDrop.dragging ? 1 - 0.3 * root.hotGlow : k
        layer.enabled: !root.liteMode && visible
        layer.effect: MultiEffect { shadowEnabled: true; shadowBlur: 0.8; shadowVerticalOffset: 8; shadowColor: Qt.rgba(0, 0, 0, 0.55) }

        RoundedImage {
            anchors.fill: parent
            radius: 12
            source: root.payload ? (root.payload.image || "") : ""
            initialsText: root.payload ? (root.payload.title || "") : ""
            fallbackIcon: "../assets/icons/material/ms-queue_music.svg"
        }
        // the refused reason: a short shake as it leaves
        property real shake: 0
        transform: [
            Rotation { origin.x: ghost.width / 2; origin.y: ghost.height * 0.12; angle: root.sway },
            Translate { x: ghost.shake }
        ]
        SequentialAnimation {
            id: shakeAnim
            NumberAnimation { target: ghost; property: "shake"; to: -7; duration: 45 }
            NumberAnimation { target: ghost; property: "shake"; to: 6; duration: 70 }
            NumberAnimation { target: ghost; property: "shake"; to: -3; duration: 60 }
            NumberAnimation { target: ghost; property: "shake"; to: 0; duration: 60 }
        }

        // The flight starts from where the card is drawn and how fast it is moving there, so letting
        // go mid-throw carries straight on instead of stopping dead and then setting off: the eased
        // path plus a term that only bends its start (zero at both ends, zero slope at the end).
        property real vx: 0                 // the drawn card's speed, px/s, kept while dragging
        property real vy: 0
        property real fromX: 0
        property real fromY: 0
        property real fromK: 1
        property real toX: 0
        property real toY: 0
        property real toK: 1
        property real startVx: 0
        property real startVy: 0
        property bool flightIn: true
        property real flightT: 0
        readonly property real flightDur: flightIn ? (root.liteMode ? 160 : 240) : 320
        function ease(t) { return flightIn ? t * t * t : 1 - Math.pow(1 - t, 3); }
        function placeFlight() {
            var t = flightT, T = flightDur / 1000;
            var e = ease(t);
            var e0 = flightIn ? 0 : 3;      // the easing's slope at t = 0
            var h = t * t * t - 2 * t * t + t;
            cx = fromX + (toX - fromX) * e + (startVx * T - (toX - fromX) * e0) * h;
            cy = fromY + (toY - fromY) * e + (startVy * T - (toY - fromY) * e0) * h;
            k = fromK + (toK - fromK) * e;
        }
        function fly(into) {
            fromX = cx; fromY = cy; fromK = k;
            flightIn = into;
            toX = into ? NotchDrop.mouthX : NotchDrop.startX;
            toY = into ? NotchDrop.mouthTop + 14 : NotchDrop.startY;
            toK = into ? 0.1 : 1;
            // keep the speed toward where it is going; speed away from it or sideways would swing the
            // card off its path (past the window's top when let go above the mouth), so little of it
            // is carried: enough that it eases out of its motion instead of stopping dead
            var dx = toX - fromX, dy = toY - fromY, d = Math.hypot(dx, dy);
            var ux = d > 1 ? dx / d : 0, uy = d > 1 ? dy / d : 0;
            var along = vx * ux + vy * uy;
            var px = vx - along * ux, py = vy - along * uy, pl = Math.hypot(px, py);
            var lite = root.liteMode;
            along = lite ? 0 : Math.max(-320, Math.min(2600, along));
            var pf = lite ? 0 : (pl > 700 ? 700 / pl : 1);
            startVx = along * ux + px * pf;
            startVy = along * uy + py * pf;
            flightT = 0;
            placeFlight();
            flightAnim.restart();
        }
        onFlightTChanged: if (NotchDrop.flying) placeFlight()
        NumberAnimation {
            id: flightAnim
            target: ghost; property: "flightT"; from: 0; to: 1
            duration: ghost.flightDur; easing.type: Easing.Linear
            onFinished: NotchDrop.landed(ghost.flightIn)
        }
    }

    Connections {
        target: NotchDrop
        // freeze where the card is drawn now, then fly it in or back
        function onDraggingChanged() {
            if (!NotchDrop.dragging) return;
            root.origin = root.mapToItem(null, 0, 0);
            ghost.vx = 0; ghost.vy = 0;
        }
        function onReleased(into) {
            ghost.cx = ghost.x + ghost.width / 2 + root.origin.x;
            ghost.cy = ghost.y + ghost.height / 2 + root.origin.y;
            ghost.k = ghost.scale;
            ghost.fly(into);
        }
        function onRefused() { shakeAnim.restart(); }
    }
}
