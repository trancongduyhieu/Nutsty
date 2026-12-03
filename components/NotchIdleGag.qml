import QtQuick
import "."
import "window_frame_logic.js" as Frame

// The idle easter egg inside the center notch (notch_idle.js decides when and which).
// Text gags: a call ("Ê", "Này"...) pops in at the center and wobbles, slides to the notch's
// left edge, the line rises in letter by letter, then an ending flourish (stacked question
// marks growing each time, one big mark, or bobbing dots). "nutsty": the six letters drop in,
// bounce out of the notch, one big jump, a wave; every landing dents the notch (impact).
// "gacha": the invite to roll a song (gacha_logic.js) ends with a button instead of a flourish.
// The owner sizes the notch from implicitWidth and lays this item out at the notch width.
Item {
    id: root

    property string gagId: ""
    property int token: 0                 // a new token restarts the timeline
    property color accentColor: Theme.accent
    readonly property bool isNutsty: gagId === "nutsty"
    readonly property bool isGacha: gagId === "gacha"
    property string gachaLine: ""          // the invite's line, picked by the owner
    property var gachaCovers: []            // a few of the reel's covers, for the button's window
    property bool quickStart: false         // called up by hand: the same beats, run in half a second
    property bool liteMode: false
    signal gachaRequested()
    // letters may be outside the notch: the owner lifts its clip while the notch is fully open
    readonly property bool overflowing: isNutsty && t > 0.15 && t < 4.9
    signal impact(real force)

    readonly property var spec: ({
        hey:  { call: I18n.tr("Này", "Hey"),      line: I18n.tr("làm gì mà afk vậy hả", "where did you go"),  fx: "qmarks" },
        e:    { call: I18n.tr("Ê", "Psst"),       line: I18n.tr("không có gì hết", "nothing going on"),        fx: "none" },
        alo:  { call: I18n.tr("Alo alo", "Hello"), line: I18n.tr("còn ở đó không", "anyone there"),            fx: "dots" },
        o:    { call: I18n.tr("Ơ", "Huh"),        line: I18n.tr("nhạc đâu rồi", "where's the music"),          fx: "qmark" },
        gacha: { call: I18n.tr("Ê", "Psst"),      line: root.gachaLine,                                         fx: "gacha" }
    })
    readonly property var cur: spec[gagId] || { call: "", line: "", fx: "none" }
    readonly property int nMarks: cur.fx === "qmarks" || cur.fx === "dots" ? 3 : (cur.fx === "qmark" ? 1 : 0)

    readonly property real pad: 16
    readonly property real gap: 10
    property real t: 0

    // text gag timeline (s). Called up by hand (quickStart) the same beats run in about half a
    // second: the call is already at the left, the line types in fast, the lever springs in last
    readonly property bool quick: quickStart && !isNutsty
    readonly property real callAt: quick ? 0.02 : 0.15
    readonly property real slideAt: quick ? 0 : 1.2
    readonly property real lineAt: quick ? 0.12 : 1.45
    readonly property real charStep: quick ? 0.016 : 0.035
    readonly property real charDur: quick ? 0.24 : 0.28
    readonly property real marksAt: lineAt + lineChars.count * charStep + (quick ? 0.14 : 0.3)
    readonly property int marksShown: isNutsty || t < marksAt ? 0 : Math.min(nMarks, 1 + Math.floor((t - marksAt) / 0.32))
    function markScale(i) { return cur.fx === "qmarks" ? [1, 1.35, 1.75][i] : 1.25; }
    function markStep(i) { return cur.fx === "dots" ? 7 : 9 * markScale(i) * (i === nMarks - 1 ? 1.15 : 0.62); }
    function markOffset(i) { var o = 0; for (var k = 0; k < i; k++) o += markStep(k); return o; }
    readonly property real marksW: marksShown > 0 ? markOffset(marksShown - 1) + markStep(marksShown - 1) : 0

    // the finished line (call, text, every mark) is centered in the notch, so a notch wider than
    // the line (the nav row sets its width) leaves even room on both sides; the call slides to its start
    readonly property real allMarksW: nMarks > 0 ? markOffset(nMarks - 1) + markStep(nMarks - 1) : 0
    readonly property real btnW: isGacha ? gachaBtn.implicitWidth + 12 : 0
    readonly property bool btnShown: isGacha && t >= marksAt
    readonly property real lineFullW: callText.implicitWidth + gap + lineRow.implicitWidth + (nMarks > 0 ? 2 + allMarksW : 0) + btnW
    readonly property real groupLeft: Math.max(pad, Math.round((width - lineFullW) / 2))
    readonly property real lineLeft: groupLeft + callText.implicitWidth + gap
    readonly property real wantW: isNutsty ? 6 * 19 + 2 * pad + 24
        : (t < slideAt ? callText.implicitWidth + 2 * pad + 20
                   : 2 * pad + callText.implicitWidth + gap + lineRow.implicitWidth + (nMarks > 0 ? 4 : 0) + marksW
                     + (btnShown || quick ? btnW : 0))

    // springs: notch width, call pop (es), call slide (ex: 0 center -> 1 left)
    property real w: 120; property real wv: 0
    property real es: 0; property real esv: 0
    property real ex: 0; property real exv: 0
    implicitWidth: Math.round(w)
    implicitHeight: isNutsty ? 46 : isGacha ? 44 : 40

    function restart() {
        t = 0; es = 0; esv = 0; ex = 0; exv = 0; w = wantW; wv = 0; kicked = ({});
        var a = [];
        for (var i = 0; i < 6; i++) a.push({ x: 0, vx: 0, y: -50, vy: 0, r: 0, vr: 0, on: false, flash: 0 });
        letterState = a;
        // the call starts at the left: the notch opens to its full width in one move, no second slide
        if (quick) { ex = 1; w = callText.implicitWidth + 2 * pad + 20; }
    }
    // the payload's line and quick flag land with the token in no set order: restart once they all have
    onTokenChanged: Qt.callLater(restart)
    onGagIdChanged: Qt.callLater(restart)
    onQuickStartChanged: Qt.callLater(restart)
    Component.onCompleted: restart()

    property var letterState: []
    property var kicked: ({})
    readonly property real gravity: 2000

    FrameAnimation {
        running: root.visible && root.gagId !== "" && (root.t < 9 || root.isGacha)
        onTriggered: {
            var dt = Math.min(0.033, frameTime);
            root.t += dt;
            var t = root.t;
            var s = Frame.springStep(root.w, root.wv, root.wantW, 0.42, 0.72, dt); root.w = s[0]; root.wv = s[1];
            if (!root.isNutsty) {
                s = Frame.springStep(root.es, root.esv, t > root.callAt ? 1 : 0, root.quick ? 0.3 : 0.38, 0.55, dt); root.es = s[0]; root.esv = s[1];
                s = Frame.springStep(root.ex, root.exv, t > root.slideAt ? 1 : 0, 0.46, 0.78, dt); root.ex = s[0]; root.exv = s[1];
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
        readonly property real wobble: !root.quick && root.t > 0.25 && root.t < 1.15 ? Math.sin((root.t - 0.25) * 22) * 10 * Math.max(0, 1 - (root.t - 0.25) / 0.9) : 0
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
                readonly property real p: Math.min(1, Math.max(0, (root.t - root.lineAt - index * root.charStep) / root.charDur))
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

    // ---- gacha: the button that rolls a song ----
    Item {
        id: gachaBtn
        visible: root.isGacha
        property real s: 0
        property real sv: 0
        readonly property bool hovered: btnTap.containsMouse
        implicitWidth: fanW + 22
        implicitHeight: 32
        width: implicitWidth; height: implicitHeight
        x: root.lineLeft + lineRow.implicitWidth + 12
        anchors.verticalCenter: parent.verticalCenter
        opacity: Math.min(1, Math.max(0, s * 1.6))
        scale: Math.max(0, s)
        FrameAnimation {
            readonly property real target: root.btnShown ? 1 : 0
            running: root.isGacha && (Math.abs(gachaBtn.s - target) > 0.001 || Math.abs(gachaBtn.sv) > 0.002)
            onTriggered: {
                var st = Frame.springStep(gachaBtn.s, gachaBtn.sv, target, 0.36, 0.45, Math.min(0.033, frameTime));
                gachaBtn.s = st[0]; gachaBtn.sv = st[1];
            }
        }
        onVisibleChanged: if (!visible) { s = 0; sv = 0; fly = 0; riffle = 0; flyAnim.stop(); riffleAnim.stop(); }
        // the notch makes room for it with a small bounce
        readonly property bool popped: root.btnShown
        onPoppedChanged: if (popped && !root.quick) root.wv += 70

        // No frame, no capsule: three of the user's own covers in a loose stack beside a lever.
        // Every couple of seconds the stack riffles and a new cover comes to the top; under the
        // pointer it fans open like a hand of cards and keeps dealing new covers; a press squeezes it shut and the covers fly
        // into the middle of the notch, where the reel takes over.
        readonly property var covers: root.gachaCovers || []
        readonly property int coverCount: covers.length
        readonly property real card: 22
        property int deal: 0                        // which cover is on top
        property real riffle: 0                     // 0..1, the periodic shuffle
        property real fly: 0                        // 0..1, the covers leaving for the reel
        // spread and tilt of the fan: at rest, fanned under the pointer, squeezed by a press
        readonly property real fanTarget: btnTap.pressed ? -0.5 : hovered ? 1 : 0
        property real fan: 0
        Behavior on fan { enabled: !root.liteMode; SpringAnimation { spring: 4; damping: 0.28; epsilon: 0.005 } }
        onFanTargetChanged: fan = fanTarget
        readonly property real spread: 8 + 6 * fan + 4 * riffle
        readonly property real tilt: 13 + 9 * fan + 6 * riffle
        readonly property real fanW: card + 2 * (8 + 6) + 2

        Item {
            id: fanBox
            width: gachaBtn.fanW
            height: parent.height
            visible: gachaBtn.coverCount > 0
            Repeater {
                // back to front: left card, right card, then the one on top
                model: gachaBtn.coverCount > 0 ? [-1, 1, 0] : []
                delegate: Item {
                    id: cardItem
                    required property var modelData
                    readonly property int side: modelData
                    readonly property real cx: fanBox.width / 2 + side * gachaBtn.spread
                    // flying to the middle of the notch
                    readonly property real flyDx: (root.width / 2 - (gachaBtn.x + fanBox.width / 2)) * gachaBtn.fly
                    width: gachaBtn.card; height: gachaBtn.card
                    x: cx - width / 2 + flyDx * (1 + 0.15 * side)
                    y: (fanBox.height - height) / 2 + (side === 0 ? -1.5 * gachaBtn.fan : 1 + Math.abs(side) * 1.5 * gachaBtn.fan)
                    rotation: side * gachaBtn.tilt * (1 - gachaBtn.fly)
                    scale: (side === 0 ? 1.08 : 0.94) * (1 + 0.25 * gachaBtn.fly)
                    opacity: 1 - gachaBtn.fly * gachaBtn.fly
                    // a soft drop shadow, offset downward
                    Rectangle {
                        x: 0; y: 1.5
                        width: parent.width; height: parent.height
                        radius: 5
                        color: Qt.rgba(0, 0, 0, 0.45)
                    }
                    RoundedImage {
                        anchors.fill: parent
                        radius: 5
                        source: gachaBtn.covers[((gachaBtn.deal + (cardItem.side === 0 ? 0 : cardItem.side === 1 ? 1 : 2)) % gachaBtn.coverCount)] || ""
                        sourceSize: Qt.size(48, 48)
                        useInitialsFallback: false
                        borderWidth: cardItem.side === 0 ? 1 : 0
                        borderColor: Qt.rgba(1, 1, 1, 0.55)
                    }
                    // the cards underneath sit in the shade of the top one
                    Rectangle {
                        visible: cardItem.side !== 0
                        anchors.fill: parent
                        radius: 5
                        color: Qt.rgba(0, 0, 0, 0.28 * (1 - gachaBtn.fan * 0.6))
                    }
                }
            }
        }
        AppIcon {
            visible: gachaBtn.coverCount === 0
            anchors.verticalCenter: parent.verticalCenter
            x: (gachaBtn.fanW - width) / 2
            source: "../assets/icons/material/ms-casino.svg"
            iconSize: 17
            color: root.accentColor
        }
        // The lever: a slot machine's arm beside the stack, standing up with a slight lean. It
        // twitches now and then while it waits, leans in under the pointer, and a press pulls it
        // down toward you: the arm swings through the hub and comes out short below it (seen
        // end-on), the knob growing as it nears, so the whole pull stays inside the notch.
        Item {
            id: lever
            readonly property real hubX: gachaBtn.fanW + 9
            readonly property real hubY: gachaBtn.height / 2 + 6
            readonly property real armLen: 17
            property real twitch: 0
            readonly property real leanTarget: (gachaBtn.hovered ? 20 : 10) + twitch
            readonly property real pullTarget: gachaBtn.fly > 0 || btnTap.pressed ? 1 : 0
            property real lean: leanTarget
            property real pull: 0
            Behavior on lean { enabled: !root.liteMode; SpringAnimation { spring: 5; damping: 0.24; epsilon: 0.2 } }
            Behavior on pull { enabled: !root.liteMode; SpringAnimation { spring: 6; damping: 0.3; epsilon: 0.005 } }
            onLeanTargetChanged: lean = leanTarget
            onPullTargetChanged: pull = pullTarget
            // where the knob is along the arm: +1 straight up, about -0.45 pulled down below the hub
            readonly property real reach: 1 - 1.45 * pull
            readonly property real tipY: -armLen * reach
            // the slot it swings in
            Rectangle {
                x: lever.hubX - 3; y: lever.hubY - 3
                width: 6; height: 10
                radius: 3
                color: Qt.rgba(root.accentColor.r * 0.35, root.accentColor.g * 0.35, root.accentColor.b * 0.35, 1)
                border.width: 1
                border.color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55)
            }
            Item {
                x: lever.hubX; y: lever.hubY
                width: 0; height: 0
                rotation: lever.lean * (1 - lever.pull)
                // the arm, light on one side like polished metal
                Rectangle {
                    x: -1.5
                    y: Math.min(0, lever.tipY)
                    width: 3
                    height: Math.abs(lever.tipY)
                    radius: 1.5
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.95) }
                        GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.5) }
                    }
                }
                // the knob
                Rectangle {
                    readonly property real d: 12 * (1 + 0.22 * lever.pull)
                    x: -d / 2; y: lever.tipY - d / 2
                    width: d; height: d
                    radius: d / 2
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.lighter(root.accentColor, 1.6) }
                        GradientStop { position: 1.0; color: Qt.darker(root.accentColor, 1.15) }
                    }
                    Rectangle {
                        x: parent.width * 0.22; y: parent.height * 0.17
                        width: parent.width * 0.34; height: parent.height * 0.25
                        radius: height / 2
                        color: Qt.rgba(1, 1, 1, 0.75)
                    }
                }
            }
            // the hub, over the arm's foot
            Rectangle {
                x: lever.hubX - 4; y: lever.hubY - 4
                width: 8; height: 8; radius: 4
                color: Qt.lighter(root.accentColor, 1.1)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.4)
            }
            SequentialAnimation on twitch {
                running: gachaBtn.visible && root.btnShown && !gachaBtn.hovered && !root.liteMode
                loops: Animation.Infinite
                PauseAnimation { duration: 1700 }
                NumberAnimation { to: 22; duration: 110; easing.type: Easing.OutQuad }
                NumberAnimation { to: 0; duration: 90; easing.type: Easing.InQuad }
                NumberAnimation { to: 9; duration: 80; easing.type: Easing.OutQuad }
                NumberAnimation { to: 0; duration: 80; easing.type: Easing.InQuad }
            }
        }
        // under the pointer the stack never stops dealing: a new cover on top every beat
        Timer {
            interval: 140
            repeat: true
            running: gachaBtn.visible && gachaBtn.hovered && !root.liteMode && gachaBtn.coverCount > 1 && gachaBtn.fly === 0
            onTriggered: {
                riffleAnim.stop();
                gachaBtn.deal = (gachaBtn.deal + 1) % gachaBtn.coverCount;
                dealPulse.restart();
            }
        }
        NumberAnimation {
            id: dealPulse
            target: gachaBtn; property: "riffle"
            from: 0.45; to: 0; duration: 130; easing.type: Easing.OutQuad
        }
        // the riffle: the stack loosens, the top card changes, it settles
        Timer {
            interval: 2200
            repeat: true
            running: gachaBtn.visible && root.btnShown && !gachaBtn.hovered && !root.liteMode && gachaBtn.coverCount > 1
            onTriggered: riffleAnim.restart()
        }
        SequentialAnimation {
            id: riffleAnim
            NumberAnimation { target: gachaBtn; property: "riffle"; to: 1; duration: 150; easing.type: Easing.OutQuad }
            ScriptAction { script: gachaBtn.deal = (gachaBtn.deal + 1) % Math.max(1, gachaBtn.coverCount) }
            NumberAnimation { target: gachaBtn; property: "riffle"; to: 0; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 2 }
        }
        SequentialAnimation {
            id: flyAnim
            NumberAnimation { target: gachaBtn; property: "fly"; to: 1; duration: 240; easing.type: Easing.InCubic }
            ScriptAction { script: root.gachaRequested() }
        }
        MouseArea {
            id: btnTap
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (flyAnim.running) return;
                if (root.liteMode) root.gachaRequested(); else flyAnim.restart();
            }
        }
        Accessible.role: Accessible.Button
        Accessible.name: I18n.tr("Gacha một bài hát", "Roll a random song")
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
