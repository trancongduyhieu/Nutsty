import QtQuick
import "."
import "window_frame_logic.js" as Frame

// The idle easter egg inside the center notch (notch_idle.js decides when and which).
// Text gags: a call ("Ê", "Này"...) pops in at the center and wobbles, slides to the notch's
// left edge, the line rises in letter by letter, then an ending flourish (stacked question
// marks growing each time, one big mark, or bobbing dots). "nutsty": the six letters drop in,
// bounce out of the notch, one big jump, a wave; every landing dents the notch (impact).
// The owner sizes the notch from implicitWidth and lays this item out at the notch width.
Item {
    id: root

    property string gagId: ""
    property int token: 0                 // a new token restarts the timeline
    property color accentColor: Theme.accent
    readonly property bool isNutsty: gagId === "nutsty"
    // letters may be outside the notch: the owner lifts its clip while the notch is fully open
    readonly property bool overflowing: isNutsty && t > 0.15 && t < 4.9
    signal impact(real force)

    readonly property var spec: ({
        hey:  { call: I18n.tr("Này", "Hey"),      line: I18n.tr("làm gì mà afk vậy hả", "where did you go"),  fx: "qmarks" },
        e:    { call: I18n.tr("Ê", "Psst"),       line: I18n.tr("không có gì hết", "nothing going on"),        fx: "none" },
        alo:  { call: I18n.tr("Alo alo", "Hello"), line: I18n.tr("còn ở đó không", "anyone there"),            fx: "dots" },
        o:    { call: I18n.tr("Ơ", "Huh"),        line: I18n.tr("nhạc đâu rồi", "where's the music"),          fx: "qmark" }
    })
    readonly property var cur: spec[gagId] || { call: "", line: "", fx: "none" }
    readonly property int nMarks: cur.fx === "qmarks" || cur.fx === "dots" ? 3 : (cur.fx === "qmark" ? 1 : 0)

    readonly property real pad: 16
    readonly property real gap: 10
    property real t: 0

    // text gag timeline (s)
    readonly property real lineAt: 1.45
    readonly property real marksAt: lineAt + lineChars.count * 0.035 + 0.3
    readonly property int marksShown: isNutsty || t < marksAt ? 0 : Math.min(nMarks, 1 + Math.floor((t - marksAt) / 0.32))
    function markScale(i) { return cur.fx === "qmarks" ? [1, 1.35, 1.75][i] : 1.25; }
    function markStep(i) { return cur.fx === "dots" ? 7 : 9 * markScale(i) * (i === nMarks - 1 ? 1.15 : 0.62); }
    function markOffset(i) { var o = 0; for (var k = 0; k < i; k++) o += markStep(k); return o; }
    readonly property real marksW: marksShown > 0 ? markOffset(marksShown - 1) + markStep(marksShown - 1) : 0

    // the finished line (call, text, every mark) is centered in the notch, so a notch wider than
    // the line (the nav row sets its width) leaves even room on both sides; the call slides to its start
    readonly property real allMarksW: nMarks > 0 ? markOffset(nMarks - 1) + markStep(nMarks - 1) : 0
    readonly property real lineFullW: callText.implicitWidth + gap + lineRow.implicitWidth + (nMarks > 0 ? 2 + allMarksW : 0)
    readonly property real groupLeft: Math.max(pad, Math.round((width - lineFullW) / 2))
    readonly property real lineLeft: groupLeft + callText.implicitWidth + gap
    readonly property real wantW: isNutsty ? 6 * 19 + 2 * pad + 24
        : (t < 1.2 ? callText.implicitWidth + 2 * pad + 20
                   : 2 * pad + callText.implicitWidth + gap + lineRow.implicitWidth + (nMarks > 0 ? 4 : 0) + marksW)

    // springs: notch width, call pop (es), call slide (ex: 0 center -> 1 left)
    property real w: 120; property real wv: 0
    property real es: 0; property real esv: 0
    property real ex: 0; property real exv: 0
    implicitWidth: Math.round(w)
    implicitHeight: isNutsty ? 46 : 40

    function restart() {
        t = 0; es = 0; esv = 0; ex = 0; exv = 0; w = wantW; wv = 0; kicked = ({});
        var a = [];
        for (var i = 0; i < 6; i++) a.push({ x: 0, vx: 0, y: -50, vy: 0, r: 0, vr: 0, on: false, flash: 0 });
        letterState = a;
    }
    onTokenChanged: restart()
    onGagIdChanged: restart()
    Component.onCompleted: restart()

    property var letterState: []
    property var kicked: ({})
    readonly property real gravity: 2000

    FrameAnimation {
        running: root.visible && root.gagId !== "" && root.t < 9
        onTriggered: {
            var dt = Math.min(0.033, frameTime);
            root.t += dt;
            var t = root.t;
            var s = Frame.springStep(root.w, root.wv, root.wantW, 0.42, 0.72, dt); root.w = s[0]; root.wv = s[1];
            if (!root.isNutsty) {
                s = Frame.springStep(root.es, root.esv, t > 0.15 ? 1 : 0, 0.38, 0.55, dt); root.es = s[0]; root.esv = s[1];
                s = Frame.springStep(root.ex, root.exv, t > 1.2 ? 1 : 0, 0.46, 0.78, dt); root.ex = s[0]; root.exv = s[1];
                return;
            }
            root.stepLetters(t, dt);
        }
    }

    function stepLetters(t, dt) {
        var L = root.letterState, kicked = root.kicked;
        for (var i = 0; i < 6; i++) {
            var l = L[i];
            if (!l.on && t > 0.2 + i * 0.1) { l.on = true; l.vy = 120; }
            if (!l.on) continue;
            // party: every other letter takes a hop on alternating beats
            if (t > 1.0 && t < 3.4) {
                var slot = Math.floor((t - 1.0) / 0.26), key = i + "-" + slot;
                if (!kicked[key] && (slot + i) % 2 === 0 && l.y > -2 && Math.abs(l.vy) < 200) {
                    kicked[key] = true;
                    l.vy = -(220 + Math.random() * 180); l.vx = (Math.random() - 0.5) * 140; l.vr = (Math.random() - 0.5) * 800;
                }
            }
            if (t > 3.5 && !kicked["big" + i]) {
                kicked["big" + i] = true;
                l.vy = -(440 + i * 12); l.vx = (i - 2.5) * 45; l.vr = (i % 2 ? 1 : -1) * 700;
            }
            l.vy += gravity * dt; l.y += l.vy * dt; l.x += l.vx * dt; l.r += l.vr * dt;
            l.vx += (-l.x * 14 - l.vx * 3) * dt;
            if (l.y > 0 && l.vy > 0) {
                var f = l.vy;
                l.y = 0; l.vy = f > 120 ? -f * 0.45 : 0; l.vr *= 0.5;
                if (f > 120) { l.flash = 1; root.impact(f); }
            }
            if (l.y >= 0 && l.vy === 0) { l.vr = 0; l.r += -l.r * Math.min(1, dt * 14); }
            l.flash = Math.max(0, l.flash - dt * 2.5);
            var it = letters.itemAt(i);
            if (!it) continue;
            var wave = t > 4.8 && t < 5.5 ? -Math.max(0, Math.sin((t - 4.8) * 12 - i * 0.9)) * 6 : 0;
            it.dx = l.x; it.dy = l.y + wave; it.rot = l.r; it.flash = l.flash; it.shown = 1;
            it.squash = l.y > -3 && l.flash > 0.6 ? 1.22 : 1;
        }
    }

    // ---- text gags ----
    Text {
        id: callText
        visible: !root.isNutsty
        text: root.cur.call
        color: "#ffffff"
        font.family: Theme.fontFamily
        font.pixelSize: 17
        font.weight: Font.DemiBold
        readonly property real centerX: root.width / 2 + (root.groupLeft + implicitWidth / 2 - root.width / 2) * root.ex
        readonly property real stretch: 1 + Math.min(0.25, Math.abs(root.exv) * 0.06)
        // wobble while it calls out
        readonly property real wobble: root.t > 0.25 && root.t < 1.15 ? Math.sin((root.t - 0.25) * 22) * 10 * Math.max(0, 1 - (root.t - 0.25) / 0.9) : 0
        x: centerX - implicitWidth / 2
        anchors.verticalCenter: parent.verticalCenter
        opacity: Math.min(1, Math.max(0, root.es * 1.5))
        transform: [
            Scale { origin.x: callText.implicitWidth / 2; origin.y: callText.implicitHeight / 2
                    xScale: Math.max(0, root.es) * callText.stretch; yScale: Math.max(0, root.es) / Math.sqrt(callText.stretch) },
            Rotation { origin.x: callText.implicitWidth / 2; origin.y: callText.implicitHeight / 2; angle: callText.wobble }
        ]
    }

    Row {
        id: lineRow
        visible: !root.isNutsty
        x: root.lineLeft
        anchors.verticalCenter: parent.verticalCenter
        Repeater {
            id: lineChars
            model: root.cur.line.split("")
            delegate: Text {
                required property string modelData
                required property int index
                readonly property real p: Math.min(1, Math.max(0, (root.t - root.lineAt - index * 0.035) / 0.28))
                readonly property real e: 1 - Math.pow(1 - p, 3)
                text: modelData
                color: Qt.rgba(1, 1, 1, 0.75)
                font.family: Theme.fontFamily
                font.pixelSize: 14
                opacity: e
                transform: Translate { y: 6 * (1 - e) }
            }
        }
    }

    Repeater {
        model: root.isNutsty ? 0 : root.nMarks
        delegate: Text {
            id: mark
            required property int index
            property real s: 0
            property real sv: 0
            readonly property bool dots: root.cur.fx === "dots"
            readonly property real tilt: dots ? 0 : [-10, 8, -14][index]
            z: index + 1
            text: dots ? "." : "?"
            color: "#ffffff"
            font.family: Theme.fontFamily
            font.pixelSize: dots ? 20 : 16
            font.weight: Font.DemiBold
            x: root.lineLeft + lineRow.implicitWidth + 2 + root.markOffset(index)
            y: (root.height - implicitHeight) / 2 + (dots ? -4 + (root.t > root.marksAt ? Math.sin((root.t - root.marksAt) * 7 - index * 1.1) * 2 : 0) : 0)
            opacity: Math.min(1, Math.max(0, s * 1.6))
            transform: [
                Scale { origin.x: mark.implicitWidth / 2; origin.y: mark.implicitHeight / 2
                        xScale: Math.max(0, mark.s) * (mark.dots ? 1 : root.markScale(mark.index)); yScale: xScale },
                Rotation { origin.x: mark.implicitWidth / 2; origin.y: mark.implicitHeight / 2; angle: mark.tilt * Math.max(0, mark.s) }
            ]
            FrameAnimation {
                readonly property real target: mark.index < root.marksShown ? 1 : 0
                running: Math.abs(mark.s - target) > 0.001 || Math.abs(mark.sv) > 0.002
                onTriggered: {
                    var st = Frame.springStep(mark.s, mark.sv, target, 0.34, 0.42, Math.min(0.033, frameTime));
                    mark.s = st[0]; mark.sv = st[1];
                }
            }
            // each new mark nudges the notch wider with a little bounce
            readonly property bool popped: index < root.marksShown
            onPoppedChanged: if (popped && !dots) root.wv += 40 + index * 25
        }
    }

    // ---- nutsty ----
    Repeater {
        id: letters
        model: root.isNutsty ? 6 : 0
        delegate: Text {
            id: letter
            required property int index
            property real dx: 0
            property real dy: -50
            property real rot: 0
            property real flash: 0
            property real squash: 1
            property real shown: 0
            text: "NUTSTY".charAt(index)
            color: Qt.tint("#ffffff", Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, flash))
            font.family: Theme.fontFamily
            font.pixelSize: 20
            font.weight: Font.DemiBold
            x: root.width / 2 + (index - 2.5) * 19 - implicitWidth / 2 + dx
            y: (root.height - implicitHeight) / 2 + dy
            opacity: shown
            transform: [
                Scale { origin.x: letter.implicitWidth / 2; origin.y: letter.implicitHeight; xScale: letter.squash; yScale: 1 / letter.squash },
                Rotation { origin.x: letter.implicitWidth / 2; origin.y: letter.implicitHeight / 2; angle: letter.rot }
            ]
        }
    }
}
