import QtQuick
import QtQuick.Effects

// The card lifted toward the notch (NotchDrop), drawn over the whole window. It follows the pointer
// and has weight: it hangs from where it was grabbed and swings behind the pointer as it moves,
// rocking side to side a few times before it settles when the pointer stops; over the open mouth it is pulled toward it and shrinks, as if the notch were
// already drawing it in. Let go over the mouth, it is drawn in (240 ms, InCubic); anywhere else, or
// refused, it flies back to its card (320 ms). Lite mode: no shadow, no pull, no swing.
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
                if (root.liteMode) { root.sway = 0; root.swayVel = 0; return; }
            } else {
                var x = NotchDrop.cursorX;
                var v = isNaN(root.lastX) ? 0 : (x - root.lastX) / dt;
                root.lastX = x;
                root.pointerVx += (v - root.pointerVx) * (1 - Math.exp(-dt / 0.05));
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

        ParallelAnimation {
            id: swallowAnim
            NumberAnimation { target: ghost; property: "cx"; to: NotchDrop.mouthX; duration: root.liteMode ? 160 : 240; easing.type: Easing.InCubic }
            NumberAnimation { target: ghost; property: "cy"; to: NotchDrop.mouthTop + 14; duration: root.liteMode ? 160 : 240; easing.type: Easing.InCubic }
            NumberAnimation { target: ghost; property: "k"; to: 0.1; duration: root.liteMode ? 160 : 240; easing.type: Easing.InCubic }
            onFinished: NotchDrop.landed(true)
        }
        ParallelAnimation {
            id: backAnim
            NumberAnimation { target: ghost; property: "cx"; to: NotchDrop.startX; duration: 320; easing.type: Easing.OutCubic }
            NumberAnimation { target: ghost; property: "cy"; to: NotchDrop.startY; duration: 320; easing.type: Easing.OutCubic }
            NumberAnimation { target: ghost; property: "k"; to: 1; duration: 320; easing.type: Easing.OutCubic }
            onFinished: NotchDrop.landed(false)
        }
    }

    Connections {
        target: NotchDrop
        // freeze where the card is drawn now, then fly it in or back
        function onDraggingChanged() { if (NotchDrop.dragging) root.origin = root.mapToItem(null, 0, 0); }
        function onReleased(into) {
            ghost.cx = ghost.x + ghost.width / 2 + root.origin.x;
            ghost.cy = ghost.y + ghost.height / 2 + root.origin.y;
            ghost.k = ghost.scale;
            if (into) swallowAnim.restart();
            else backAnim.restart();
        }
        function onRefused() { shakeAnim.restart(); }
    }
}
