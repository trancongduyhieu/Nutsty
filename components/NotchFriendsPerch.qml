import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import QtQuick.Effects
import "."

// Friends listening along with you (issue #12): who is here (the owner stacks their faces behind
// your avatar in the notch's row), and their messages. A message lights the sender's face, a streak
// of light runs along the notch's rim from the faces' side to the bottom middle, and the message
// drips out like liquid: the notch's bottom swells, a drop pulls away on a thinning neck, lands with a squash and
// spreads into a bubble. Once read, the bubble pulls back and the notch swallows it.
//
// The owner lays this item over the whole header and hands it the center notch's geometry. The
// liquid is a metaball pass (white shapes, blurred, cut at half coverage) cut off at the notch's
// bottom edge, filled like the open notch: the frosted backdrop and the same smoke on top, so the
// drop and the notch read as one surface.
Item {
    id: root
    property var peers: []
    property color accentColor: Theme.accent
    property bool liteMode: false
    // center notch geometry (header coordinates)
    property real band: 6
    property real flare: 8
    property real leftWall: 0
    property real rightWall: 0
    property real notchBottom: 36
    property real cornerR: 15
    // the open notch's backdrop: the item its glass samples and where this item sits on it
    property Item backdrop: null
    property point backdropOrigin: Qt.point(0, 0)
    // the notch's darkness over the backdrop, so the liquid matches it (glass: smoke 0.5 + band 0.35)
    property real smokeAlpha: 0.675
    property real solidAlpha: 0.948

    // a message is out of the notch: the owner opens the notch's glass for it
    readonly property bool busy: drip.alive
    readonly property real cx: Math.round((leftWall + rightWall) / 2)
    readonly property real restY: notchBottom - 14

    // --- who is here ------------------------------------------------------------------------------
    // The faces themselves sit in the notch's row, stacked behind your avatar (the owner draws them
    // from this model: key, name, avatar, leaving, ping). A face that leaves shrinks away, then the
    // owner calls drop(key).
    property alias faces: perched
    function drop(key) {
        for (var i = 0; i < perched.count; i++) if (perched.get(i).key === key) { perched.remove(i); return; }
    }

    function keyOf(p) {
        return String(p.email || p.user_id || p.tag || p.name || "").toLowerCase();
    }
    ListModel { id: perched }
    property int perchedRev: 0
    Connections {
        target: perched
        function onCountChanged() { root.perchedRev++; }
        function onDataChanged() { root.perchedRev++; }
    }
    onPeersChanged: sync()
    Component.onCompleted: sync()
    function sync() {
        var want = {}, list = peers || [], i;
        for (i = 0; i < list.length; i++) {
            var k = keyOf(list[i]);
            if (k) want[k] = list[i];
        }
        var have = {};
        for (i = 0; i < perched.count; i++) {
            var row = perched.get(i);
            if (row.leaving) {
                if (want[row.key] && !have[row.key]) { perched.setProperty(i, "leaving", false); have[row.key] = true; }
                continue;
            }
            if (!want[row.key]) perched.setProperty(i, "leaving", true);
            else {
                have[row.key] = true;
                perched.setProperty(i, "name", String(want[row.key].name || ""));
                perched.setProperty(i, "avatar", String(want[row.key].avatar || ""));
            }
        }
        for (var key in want) {
            if (!have[key]) perched.append({ key: key, name: String(want[key].name || ""), avatar: String(want[key].avatar || ""), leaving: false, ping: 0 });
        }
    }
    // "Mai, Tùng": everyone still here, for the faces' tooltip
    readonly property string names: {
        var _d = perchedRev, out = [];
        for (var i = 0; i < perched.count; i++) if (!perched.get(i).leaving) out.push(perched.get(i).name);
        return out.join(", ");
    }
    readonly property int stayingCount: {
        var _d = perchedRev, n = 0;
        for (var i = 0; i < perched.count; i++) if (!perched.get(i).leaving) n++;
        return n;
    }

    // --- a message -------------------------------------------------------------------------------
    // Messages arriving while one is out wait their turn (a few at most).
    property var waiting: []
    // mine: your own message, its light runs from your avatar (beside the faces)
    function showMessage(name, avatar, text, mine) {
        if (!text) return;
        if (drip.alive) {
            var q = waiting.slice();
            if (q.length >= 3) q.shift();
            q.push({ name: name, avatar: avatar, text: text, mine: !!mine });
            waiting = q;
            return;
        }
        var k = -1, low = String(name || "").toLowerCase();
        for (var i = 0; !mine && i < perched.count; i++) {
            var row = perched.get(i);
            if (!row.leaving && (row.name.toLowerCase() === low || (avatar && row.avatar === avatar))) { k = i; break; }
        }
        if (k >= 0) perched.setProperty(k, "ping", perched.get(k).ping + 1);
        drip.start(name, avatar || (k >= 0 ? perched.get(k).avatar : ""), text, k >= 0 || !!mine);
    }
    function next() {
        if (waiting.length === 0) return;
        var q = waiting.slice(), m = q.shift();
        waiting = q;
        showMessage(m.name, m.avatar, m.text, m.mine);
    }

    QtObject {
        id: drip
        property bool alive: false
        property string who: ""
        property string avatar: ""
        property string text: ""
        property real spark: 0      // 0..1 along the rim, faces' side to the bottom middle
        property real swell: 0      // the notch's bottom bulging down
        property real dropY: root.restY
        property real dropW: 28
        property real dropH: 28
        property real tailR: 0
        property real content: 0
        property real inner: 0      // the light under the drop while it gathers
        function start(w, a, t, fromBead) {
            seq.stop();
            who = w; avatar = a; text = t;
            spark = fromBead ? 0 : 1;
            swell = 0; dropY = root.restY; dropW = 28; dropH = 28; tailR = 0; content = 0; inner = 0;
            alive = true;
            sparkAnim.duration = fromBead ? 560 : 1;
            seq.start();
        }
    }
    // From the Text, not msgRow: a Row lays out (and sets its implicitWidth) only at the next
    // polish, after seq.start() has already frozen `to: root.pillW`, so a new message got the
    // previous message's width and its words ran out of the bubble.
    readonly property real pillW: 20 + msgRow.spacing + msgText.width + 30
    readonly property real pillH: 34

    SequentialAnimation {
        id: seq
        // the notch fetches the message from the faces' side along its rim
        NumberAnimation { id: sparkAnim; target: drip; property: "spark"; to: 1; duration: 560; easing.type: Easing.InOutSine }
        // the bottom swells and the drop gathers in it
        ParallelAnimation {
            NumberAnimation { target: drip; property: "swell"; to: 1; duration: 260; easing.type: Easing.OutCubic }
            NumberAnimation { target: drip; property: "dropY"; to: root.notchBottom - 2; duration: 260; easing.type: Easing.OutCubic }
            NumberAnimation { target: drip; property: "tailR"; to: 10; duration: 260; easing.type: Easing.OutCubic }
            NumberAnimation { target: drip; property: "inner"; to: 1; duration: 260 }
        }
        // it falls away on a neck that thins as it goes
        ParallelAnimation {
            NumberAnimation { target: drip; property: "dropY"; to: root.notchBottom + 32; duration: 440; easing.type: Easing.InQuad }
            NumberAnimation { target: drip; property: "tailR"; to: 0; duration: 440; easing.type: Easing.InQuad }
            NumberAnimation { target: drip; property: "swell"; to: 0.2; duration: 440; easing.type: Easing.InQuad }
            NumberAnimation { target: drip; property: "dropW"; to: 24; duration: 440; easing.type: Easing.InQuad }
            NumberAnimation { target: drip; property: "dropH"; to: 31; duration: 440; easing.type: Easing.InQuad }
        }
        // snap: the notch's bottom wobbles; the drop lands with a squash and spreads into a bubble
        ParallelAnimation {
            NumberAnimation { target: drip; property: "swell"; to: 0; duration: 520; easing.type: Easing.OutElastic; easing.amplitude: 1.0; easing.period: 0.45 }
            SequentialAnimation {
                ParallelAnimation {
                    NumberAnimation { target: drip; property: "dropY"; to: root.notchBottom + 40; duration: 120; easing.type: Easing.OutQuad }
                    NumberAnimation { target: drip; property: "dropW"; to: 40; duration: 120; easing.type: Easing.OutQuad }
                    NumberAnimation { target: drip; property: "dropH"; to: 22; duration: 120; easing.type: Easing.OutQuad }
                }
                ParallelAnimation {
                    NumberAnimation { target: drip; property: "dropY"; to: root.notchBottom + 36; duration: 520; easing.type: Easing.OutBack }
                    NumberAnimation { target: drip; property: "dropW"; to: root.pillW; duration: 560; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
                    NumberAnimation { target: drip; property: "dropH"; to: root.pillH; duration: 520; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
                    NumberAnimation { target: drip; property: "inner"; to: 0; duration: 520 }
                    SequentialAnimation {
                        PauseAnimation { duration: 180 }
                        NumberAnimation { target: drip; property: "content"; to: 1; duration: 520; easing.type: Easing.OutCubic }
                    }
                }
            }
        }
        PauseAnimation { duration: 2800 }
        // read: the words go, the bubble pulls back into a drop and the notch swallows it
        NumberAnimation { target: drip; property: "content"; to: 0; duration: 200; easing.type: Easing.InCubic }
        ParallelAnimation {
            NumberAnimation { target: drip; property: "dropW"; to: 26; duration: 300; easing.type: Easing.InOutCubic }
            NumberAnimation { target: drip; property: "dropH"; to: 28; duration: 300; easing.type: Easing.InOutCubic }
        }
        ParallelAnimation {
            NumberAnimation { target: drip; property: "dropY"; to: root.restY; duration: 360; easing.type: Easing.InCubic }
            SequentialAnimation {
                PauseAnimation { duration: 150 }
                NumberAnimation { target: drip; property: "swell"; to: 0.75; duration: 170; easing.type: Easing.OutQuad }
            }
        }
        NumberAnimation { target: drip; property: "swell"; to: 0; duration: 560; easing.type: Easing.OutElastic; easing.amplitude: 1.0; easing.period: 0.4 }
        ScriptAction { script: { drip.alive = false; root.next(); } }
    }

    // the rim streak: light runs from the faces' side down the notch's left edge to the middle
    Item {
        anchors.fill: parent
        visible: drip.alive && drip.spark > 0 && drip.spark < 1
        opacity: Math.min(1, (1 - drip.spark) * 5)
        layer.enabled: visible && !root.liteMode
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: root.accentColor
            shadowBlur: 0.7
            shadowOpacity: 1
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 0
        }
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Qt.lighter(root.accentColor, 1.25)
                strokeWidth: 2.2
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                trim.end: drip.spark
                trim.start: Math.max(0, drip.spark - 0.32)
                startX: root.leftWall - root.flare; startY: root.band
                PathArc { x: root.leftWall; y: root.band + root.flare; radiusX: root.flare; radiusY: root.flare }
                PathLine { x: root.leftWall; y: root.notchBottom - root.cornerR }
                PathArc { x: root.leftWall + root.cornerR; y: root.notchBottom; radiusX: root.cornerR; radiusY: root.cornerR; direction: PathArc.Counterclockwise }
                PathLine { x: root.cx; y: root.notchBottom }
            }
        }
    }

    // a soft light of the accent under the bubble
    RectangularShadow {
        visible: drip.alive && !root.liteMode
        x: root.cx - drip.dropW / 2
        y: drip.dropY - drip.dropH / 2 + 5
        width: drip.dropW
        height: drip.dropH
        radius: Math.min(width, height) / 2
        blur: 22
        spread: -2
        color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.6 * Math.max(drip.content, drip.inner * 0.6))
    }

    // the liquid, shown only below the notch's bottom edge (above it the notch itself is drawn)
    Item {
        id: gooArea
        visible: drip.alive
        x: root.cx - 320
        y: 0
        width: 640
        height: root.notchBottom + 120
        readonly property real ox: x

        // made only while a message is out: the effects bind their layers when they are created
        Loader {
            anchors.fill: parent
            active: drip.alive && !root.liteMode
            sourceComponent: Item {
                Item {
                    id: gooSrc
                    anchors.fill: parent
                    visible: false
                    layer.enabled: true
                    // the notch's lower body, so the drop can join it
                    Rectangle {
                        x: root.leftWall - gooArea.ox; y: root.notchBottom - 44
                        width: root.rightWall - root.leftWall; height: 44
                        radius: root.cornerR
                        color: "white"
                    }
                    // the swelling under the middle of the notch
                    Rectangle {
                        width: 46; height: 46; radius: 23
                        x: root.cx - gooArea.ox - 23
                        y: root.notchBottom - 46 + 14 * drip.swell
                        color: "white"
                    }
                    // the tail that becomes the neck
                    Rectangle {
                        width: drip.tailR * 2; height: width; radius: drip.tailR
                        x: root.cx - gooArea.ox - drip.tailR
                        y: root.notchBottom + (drip.dropY - root.notchBottom) * 0.42 - drip.tailR
                        color: "white"
                    }
                    // the drop, later the bubble
                    Rectangle {
                        width: drip.dropW; height: drip.dropH
                        radius: Math.min(width, height) / 2
                        x: root.cx - gooArea.ox - width / 2
                        y: drip.dropY - height / 2
                        color: "white"
                    }
                }
                MultiEffect {
                    id: gooBlur
                    anchors.fill: parent
                    source: gooSrc
                    visible: false
                    layer.enabled: true
                    blurEnabled: true
                    blur: 1.0
                    blurMax: 20
                    autoPaddingEnabled: false
                }

                // the open notch's surface over the liquid's area: the frosted backdrop and its smoke
                // (or the solid fill without a backdrop), cut once to the liquid's shape
                Item {
                    id: surface
                    width: gooArea.width; height: gooArea.height
                    visible: false
                    layer.enabled: true
                    Loader {
                        anchors.fill: parent
                        active: root.backdrop !== null
                        sourceComponent: Item {
                            ShaderEffectSource {
                                id: crop
                                sourceItem: root.backdrop
                                sourceRect: Qt.rect(root.backdropOrigin.x + gooArea.x, root.backdropOrigin.y + gooArea.y, gooArea.width, gooArea.height)
                                width: gooArea.width; height: gooArea.height
                                visible: false
                                live: true
                            }
                            MultiEffect {
                                anchors.fill: parent
                                source: crop
                                blurEnabled: true
                                blur: 1.0
                                blurMax: Theme.blurAtmosphere
                                saturation: 1.55
                                brightness: -0.08
                            }
                        }
                    }
                    Rectangle {
                        anchors.fill: parent
                        color: Qt.rgba(0, 0, 0, root.backdrop ? root.smokeAlpha : root.solidAlpha)
                    }
                }
                Item {
                    id: below
                    y: root.notchBottom
                    width: parent.width
                    height: Math.max(0, parent.height - y)
                    clip: true

                    MultiEffect {
                        y: -below.y
                        width: gooArea.width; height: gooArea.height
                        source: surface
                        maskEnabled: true
                        maskSource: gooBlur
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 0.15
                        autoPaddingEnabled: false
                    }
                }
            }
        }
        // no GPU: the drop alone, plain, no blur pass
        Item {
            visible: root.liteMode
            y: root.notchBottom
            width: parent.width
            height: Math.max(0, parent.height - y)
            clip: true
            Rectangle {
                visible: root.liteMode
                width: drip.dropW; height: drip.dropH
                radius: Math.min(width, height) / 2
                x: root.cx - gooArea.ox - width / 2
                y: drip.dropY - height / 2 - root.notchBottom
                color: Qt.rgba(0, 0, 0, root.solidAlpha)
            }
        }
    }

    // the words, revealed left to right as the bubble opens
    Row {
        id: msgRow
        visible: drip.alive
        x: root.cx - implicitWidth / 2
        y: drip.dropY - height / 2
        spacing: 8
        RoundedImage {
            width: 20; height: 20
            radius: 10
            anchors.verticalCenter: parent.verticalCenter
            source: drip.avatar
            initialsText: drip.who.charAt(0).toUpperCase()
            placeholderColor: Qt.darker(root.accentColor, 2.4)
            sourceSize: Qt.size(48, 48)
            borderWidth: 1
            borderColor: root.accentColor
            scale: 0.4 + 0.6 * Math.min(1, drip.content * 1.6)
            opacity: Math.min(1, drip.content * 2)
        }
        Item {
            width: msgText.width
            height: msgText.implicitHeight
            anchors.verticalCenter: parent.verticalCenter
            Item {
                width: parent.width * Math.max(0, Math.min(1, (drip.content - 0.15) / 0.85))
                height: parent.height
                clip: true
                Text {
                    id: msgText
                    width: Math.min(implicitWidth, 320)
                    text: drip.text
                    elide: Text.ElideRight
                    color: "#ffffff"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    opacity: Math.min(1, drip.content * 1.5)
                    transform: Translate { y: 4 * (1 - drip.content) }
                }
            }
        }
    }
}
