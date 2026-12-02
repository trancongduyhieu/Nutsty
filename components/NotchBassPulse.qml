import QtQuick
import "window_frame_logic.js" as Frame

// The center notch moving with the bass (issue #11), from the same per-25 ms "hit" channel as the
// backdrop pulse (backend/bass_envelope.py). Draws nothing: WindowFrameNotches shapes the notch from
// `depth` and `swell` and lights its rim from `rimGlow` and `rimProgress`.
// Each kick grows the notch down evenly (up to 4 px) and back.
// - A kick is sized by its peak over the next 100 ms against the loudest of the last 8 s (the slots
//   are known ahead, so it also starts one slot early and peaks on the kick), rises in ~35 ms and
//   lets go with an ease-out: no wobble, and a kick always moves the edge down. Kicks inside 200 ms
//   raise the one in flight instead of stacking; more than 3 a second for 2 s eases the gain to 0.6.
// - The beat coming back after a pause (a hard kick after 1.2 s without a firm one) is its own moment,
//   sideways where a kick is downward: the notch bursts out on the same spring that opens it as an
//   island (a mini Dynamic Island, `swell` 0..1, a little overshoot), held ~240 ms, while a line of
//   accent light runs from the middle of its lower edge up to both flare tips and fades. A couple of
//   times a song; the kick that starts it still dips the notch like any other.
// It rests at exactly 0 whenever `active` is false (paused, notch open, lite mode, window hidden).
Item {
    id: root

    property bool active: false        // the setting on, playing, notch closed, not Lite mode
    property var slots: null           // hit channel, 0..255 per 25 ms
    property real playhead: 0          // seconds, last read
    property real playheadStampMs: 0   // Date.now() when playhead was read

    readonly property real depth: maxDepth * gain * push * enable
    // the light: drawn on from the middle outward in ~0.3 s, then fading
    readonly property real rimProgress: deepT < 0 ? 0 : 1 - Math.exp(-deepT / 0.09)
    readonly property real rimGlow: deepT < 0 || deepT > 1.2 ? 0 : enable * Math.min(1, deepT / 0.03) * Math.exp(-Math.max(0, deepT - 0.22) / 0.24)
    property real swell: 0             // the burst sideways, on the island's spring; can overshoot 1
    property real swellVel: 0

    readonly property real maxDepth: 4
    readonly property bool on: active && !!slots && slots.length > 0

    property real enable: 0            // eases to 0 over ~250 ms when switched off
    property real target: 0
    property real push: 0
    property real gain: 1
    property real nowS: 0
    property int lastSlot: -1
    property real lastKickS: -99
    property real lastFirmS: -99
    property var kicks: []
    property real deepT0: -99
    readonly property real deepT: nowS - deepT0

    function hitAt(j) { return slots && j >= 0 && j < slots.length ? slots[j] / 255 : 0; }

    onOnChanged: if (on) { lastSlot = -1; lastFirmS = nowPos(); }   // starting is not the beat coming back
    // dev (IPC testNotchDrop): the moment on demand, wherever the song is
    function testDrop() { if (on) deepT0 = nowS; }
    function nowPos() { return playhead + Math.min(0.5, Math.max(0, Date.now() - playheadStampMs) / 1000); }

    FrameAnimation {
        running: root.on || root.enable > 0 || root.push > 0.001 || Math.abs(root.swell) > 0.0005 || Math.abs(root.swellVel) > 0.002
        onTriggered: {
            var dt = Math.min(0.1, Math.max(0, frameTime));
            root.enable = root.on ? Math.min(1, root.enable + dt / 0.25) : Math.max(0, root.enable - dt / 0.25);
            if (root.on) root.step(dt);
            else { root.target = 0; root.push = 0; }
            // out like the island opens (0.42, 0.62: a touch more bounce than its 0.8), back without one
            var out = root.on && root.deepT >= 0 && root.deepT < 0.24;
            var s = Frame.springStep(root.swell, root.swellVel, out ? 1 : 0, out ? 0.42 : 0.5, out ? 0.62 : 0.95, dt);
            var still = !out && Math.abs(s[0]) <= 0.0005 && Math.abs(s[1]) <= 0.002;
            root.swellVel = still ? 0 : s[1];
            root.swell = still ? 0 : s[0];
        }
    }

    function step(dt) {
        var t = nowPos();
        // a seek: start over instead of reading every slot in between
        if (Math.abs(t - nowS) > 1) { lastSlot = -1; lastFirmS = t; deepT0 = -99; }
        nowS = t;
        var i = Math.floor(t * 40) + 1;
        var from = lastSlot >= 0 && i > lastSlot && i - lastSlot <= 8 ? lastSlot + 1 : i;
        lastSlot = i;
        var best = 0;
        for (var k = from; k <= i; k++) best = Math.max(best, hitAt(k));
        if (best > 0.15) {
            var peak = 0, ref = 0.5;
            for (var q = i; q <= i + 3; q++) peak = Math.max(peak, hitAt(q));
            for (var w = i - 320; w <= i; w += 2) ref = Math.max(ref, hitAt(w));
            var lv = Math.pow(Math.min(1, peak / ref), 1.3);
            if (nowS - lastKickS > 0.2 && lv * maxDepth * gain >= 1.5) {
                lastKickS = nowS;
                kicks = kicks.filter(s => nowS - s < 2).concat([nowS]);
            }
            target = Math.max(target, lv);
            if (peak >= 0.85 && nowS - lastFirmS >= 1.2) { deepT0 = nowS; lastFirmS = nowS; }
            if (best >= 0.3) lastFirmS = nowS;
        }
        target *= Math.exp(-dt / 0.1);
        if (target < 0.004) target = 0;
        push = target > push ? push + (target - push) * (1 - Math.exp(-dt / 0.035)) : target;
        gain += ((kicks.length > 6 ? 0.6 : 1) - gain) * (1 - Math.exp(-dt / 1.0));
    }
}
