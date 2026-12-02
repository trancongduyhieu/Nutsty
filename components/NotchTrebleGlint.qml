import QtQuick

// The highs on the center notch: each hat tick (the "treble" channel, measured by
// `nutsty-bridge onsets`) catches the notch's lower edge as a short glint of light, like a lamp on
// a metal rim. The kick moves the notch (NotchBassPulse); the highs only light it, so the two never
// fight. Glints land left, then right, like a drummer's two hands, at a spot fixed per tick (the same
// song glints the same way every time), slide a few pixels outward and fade in ~120 ms.
// Busy hats (more than 7 a second for 2 s) glint dimmer instead of strobing. Rests while `active` is
// false (setting off, paused, notch open, Lite mode, window hidden).
Item {
    id: root

    property bool active: false
    property var slots: null           // treble channel, 0..255 per 25 ms, nonzero on a tick's slot
    property real playhead: 0
    property real playheadStampMs: 0
    // the straight part of the notch's lower edge, in this item's parent coordinates
    property real edgeLeft: 0
    property real edgeRight: 0
    property real edgeY: 0
    property color accentColor: "white"
    property real dim: 0               // 0..1: fades the glints while something louder happens

    readonly property bool on: active && !!slots && slots.length > 0 && edgeRight - edgeLeft > 40
    readonly property color coreColor: Qt.tint("#ffffff", Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.35))

    property real enable: 0
    property real gain: 1
    property real nowS: 0
    property int lastSlot: -1
    property real lastGlintS: -99
    property int sideFlip: 0
    property var ticks: []
    // the glints in flight: {t0, side, u, level}; a pool of 4, the oldest is reused
    property var glints: []
    property int frameTick: 0           // bumps every frame so the delegates re-read their glint

    function nowPos() { return playhead + Math.min(0.5, Math.max(0, Date.now() - playheadStampMs) / 1000); }
    function tickAt(j) { return slots && j >= 0 && j < slots.length ? slots[j] / 255 : 0; }
    onOnChanged: if (on) lastSlot = -1;

    FrameAnimation {
        running: root.on || root.enable > 0 || root.glints.length > 0
        onTriggered: {
            var dt = Math.min(0.1, Math.max(0, frameTime));
            root.enable = root.on ? Math.min(1, root.enable + dt / 0.25) : Math.max(0, root.enable - dt / 0.25);
            if (root.on) root.step(dt);
            else root.nowS += dt;   // let the ones in flight finish their fade
            var had = root.glints.length > 0;
            if (had) root.glints = root.glints.filter(g => root.nowS - g.t0 < 0.6 && root.nowS >= g.t0);
            // the glints only need a new frame while one is in flight (or the last just left)
            if (had || root.glints.length > 0) root.frameTick++;
        }
    }

    function step(dt) {
        var t = nowPos();
        if (Math.abs(t - nowS) > 1) { lastSlot = -1; glints = []; }   // a seek
        nowS = t;
        var i = Math.floor(t * 40);
        var from = lastSlot >= 0 && i > lastSlot && i - lastSlot <= 8 ? lastSlot + 1 : i;
        if (i === lastSlot) from = i + 1;
        lastSlot = i;
        for (var k = from; k <= i; k++) {
            var v = tickAt(k);
            if (v < 0.16 || nowS - lastGlintS < 0.07) continue;
            lastGlintS = nowS;
            ticks = ticks.filter(s => nowS - s < 2).concat([nowS]);
            sideFlip = 1 - sideFlip;
            // a spot per tick that does not change between plays: 22..72% of the way to the corner
            var h = Math.sin(k * 12.9898) * 43758.5453;
            var g = glints.length >= 4 ? glints.slice(1) : glints.slice();
            g.push({ t0: nowS, side: sideFlip ? 1 : -1, u: 0.22 + 0.5 * (h - Math.floor(h)), level: Math.pow(v, 0.8) });
            glints = g;
        }
        gain += ((ticks.length > 14 ? 0.55 : 1) - gain) * (1 - Math.exp(-dt / 1.0));
    }

    Repeater {
        model: 4
        Item {
            id: glint
            readonly property var g: (root.frameTick, index < root.glints.length ? root.glints[index] : null)
            readonly property real age: g ? Math.max(0, root.nowS - g.t0) : 0
            readonly property real level: g ? g.level * root.gain * root.enable * (1 - root.dim) : 0
            // in over 12 ms, out with an exponential ease (~120 ms)
            readonly property real alpha: g ? level * Math.min(1, age / 0.012) * Math.exp(-age / 0.12) : 0
            readonly property real half: (root.edgeRight - root.edgeLeft) / 2
            readonly property real mid: root.edgeLeft + half
            // it slides outward a little as it fades, and stretches: light running along the edge
            readonly property real len: (22 + 26 * (g ? g.level : 0)) * (1 + 0.3 * (1 - Math.exp(-age / 0.15)))
            readonly property real cx: g ? mid + g.side * (half * g.u + 9 * (1 - Math.exp(-age / 0.15))) : mid
            visible: alpha > 0.004
            opacity: alpha
            x: Math.max(root.edgeLeft, Math.min(root.edgeRight - len, cx - len / 2))
            y: root.edgeY
            width: len
            height: 0

            // the light's own spread, 4px across the edge
            Rectangle {
                width: parent.width; height: 4; radius: 2
                y: -2
                opacity: 0.32
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 0.5; color: Qt.lighter(root.accentColor, 1.3) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }
            // the bright line, on the 1px hairline
            Rectangle {
                width: parent.width; height: 1
                y: -0.5
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 0.5; color: root.coreColor }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }
        }
    }
}
