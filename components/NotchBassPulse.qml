import QtQuick

// The center notch moving with the bass (issue #11), from the same per-25 ms "hit" channel as the
// backdrop pulse (backend/bass_envelope.py). Draws nothing: WindowFrameNotches shapes the notch from
// `depth` and lights its rim from `rimGlow`.
// Each kick grows the notch down evenly (up to 4 px) and back.
// - A kick is sized by its peak over the next 100 ms against the loudest of the last 8 s (the slots
//   are known ahead, so it also starts one slot early and peaks on the kick), rises in ~35 ms and
//   lets go with an ease-out: no wobble, and a kick always moves the edge down. Kicks inside 200 ms
//   raise the one in flight instead of stacking; more than 3 a second for 2 s eases the gain to 0.6.
// - The beat coming back after a pause (a hard kick after 1.2 s without a firm one) is a deep breath:
//   about twice a kick, let go slower, the rim lit in the accent and fading. A couple of times a song.
// It rests at exactly 0 whenever `active` is false (paused, notch open, lite mode, window hidden).
Item {
    id: root

    property bool active: false        // the setting on, playing, notch closed, not Lite mode
    property var slots: null           // hit channel, 0..255 per 25 ms
    property real playhead: 0          // seconds, last read
    property real playheadStampMs: 0   // Date.now() when playhead was read

    readonly property real depth: maxDepth * gain * push * enable
    readonly property real rimGlow: deepT < 0 || deepT > 1.2 ? 0 : enable * Math.min(1, deepT / 0.06) * Math.exp(-deepT / 0.38)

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
    function nowPos() { return playhead + Math.min(0.5, Math.max(0, Date.now() - playheadStampMs) / 1000); }

    FrameAnimation {
        running: root.on || root.enable > 0 || root.push > 0.001
        onTriggered: {
            var dt = Math.min(0.1, Math.max(0, frameTime));
            root.enable = root.on ? Math.min(1, root.enable + dt / 0.25) : Math.max(0, root.enable - dt / 0.25);
            if (root.on) root.step(dt);
            else { root.target = 0; root.push = 0; }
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
            if (peak >= 0.85 && nowS - lastFirmS >= 1.2) { deepT0 = nowS; target = Math.max(target, 1.8); lastFirmS = nowS; }
            if (best >= 0.3) lastFirmS = nowS;
        }
        target *= Math.exp(-dt / (nowS - deepT0 < 0.5 ? 0.24 : 0.1));
        if (target < 0.004) target = 0;
        push = target > push ? push + (target - push) * (1 - Math.exp(-dt / 0.035)) : target;
        gain += ((kicks.length > 6 ? 0.6 : 1) - gain) * (1 - Math.exp(-dt / 1.0));
    }
}
