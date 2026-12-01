import QtQuick
import QtQuick.Effects
import "."
import "notch_lyrics.js" as NL

// The line being sung, one line tall under the center notch's row (SimpMusic's Apple Music lyric
// strip). A fixed slot: the line sits centered, and one too long for it scrolls left on a loop
// (Compose basicMarquee: waits 1.2 s, 30 px/s, the copy a third of the slot behind). Words light
// up as they are sung, the light travelling inside a word. On a new line the old one rises away as
// the new one rises in. Three dots before the first line and in long gaps.
Item {
    id: root
    property var lines: []
    property real time: 0
    property real songEnd: 0
    property color litColor: "#ffffff"
    readonly property color unsungColor: Qt.rgba(1, 1, 1, 0.45)
    readonly property int lineIndex: NL.lineIndexAt(lines, time, songEnd)
    clip: true

    onLineIndexChanged: change()
    onLinesChanged: change()
    Component.onCompleted: change()

    // whatever showed becomes the outgoing strip and rises away
    property bool flip: false
    function change() {
        var idx = lineIndex;
        var line = idx >= 0 && lines ? lines[idx] : null;
        var words = line ? NL.wordsOf(line, NL.nextStart(lines, idx, songEnd)) : [];
        var cur = flip ? b : a, nxt = flip ? a : b;
        if (cur.lineKey === idx + "|" + (line ? line.text : "")) return;
        flip = !flip;
        nxt.load(idx + "|" + (line ? line.text : ""), words, idx < 0);
        cur.leaving = true;
        nxt.leaving = false;
        changeAnim.restart();
    }
    property real t: 1
    NumberAnimation on t { id: changeAnim; running: false; from: 0; to: 1; duration: 340; easing.type: Easing.OutCubic }
    readonly property real travel: height * 0.35

    Strip { id: a }
    Strip { id: b; lineKey: "none" }

    component Strip: Item {
        id: st
        property string lineKey: ""
        property var words: []
        property bool dots: false
        property bool leaving: true
        width: root.width
        height: root.height
        visible: leaving ? root.t < 1 : true
        y: leaving ? -root.travel * root.t : root.travel * (1 - root.t)
        opacity: leaving ? 1 - root.t : root.t

        function load(key, w, d) {
            marquee.stop();
            scrollX = 0;
            lineKey = key;
            dots = d;
            words = w;
            line.measure();
            if (overflows) marquee.restart();
        }

        readonly property real lineW: line.implicitWidth
        readonly property bool overflows: words.length > 0 && lineW > width
        onOverflowsChanged: { marquee.stop(); scrollX = 0; if (overflows) marquee.restart(); }
        readonly property real gap: width / 3
        readonly property real period: lineW + gap
        property real scrollX: 0
        SequentialAnimation {
            id: marquee
            loops: Animation.Infinite
            PauseAnimation { duration: 1200 }
            NumberAnimation { target: st; property: "scrollX"; from: 0; to: st.period; duration: st.period / 30 * 1000 }
            ScriptAction { script: st.scrollX = 0 }
        }

        // the scrolling row fades out at the slot's edges instead of being cut
        Item {
            id: rowHost
            anchors.fill: parent
            visible: st.words.length > 0
            layer.enabled: st.overflows
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: edgeMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
            Row {
                x: st.overflows ? -st.scrollX : Math.round((st.width - st.lineW) / 2)
                anchors.verticalCenter: parent.verticalCenter
                spacing: st.gap
                SweptLine { id: line; words: st.words }
                SweptLine { words: st.words; visible: st.overflows; xs: line.xs }
            }
        }
        Item {
            id: edgeMask
            anchors.fill: parent
            visible: false
            layer.enabled: true
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 14 / Math.max(28, edgeMask.width); color: "white" }
                    GradientStop { position: 1 - 14 / Math.max(28, edgeMask.width); color: "white" }
                    GradientStop { position: 1; color: "transparent" }
                }
            }
        }

        Row {
            visible: st.dots
            anchors.centerIn: parent
            spacing: 4
            Repeater {
                model: 3
                Rectangle { width: 5; height: 5; radius: 2.5; color: root.unsungColor }
            }
        }
    }

    // A line drawn twice: dim, then the lit copy clipped to where the voice has got to.
    component SweptLine: Item {
        id: sl
        property var words: []
        property var xs: []
        readonly property string text: NL.textOf(words)
        implicitWidth: dim.implicitWidth
        implicitHeight: dim.implicitHeight
        width: implicitWidth
        height: implicitHeight
        // each word's left and right edge, measured once per line
        function measure() {
            var out = [], head = "";
            for (var i = 0; i < words.length; i++) {
                var x0 = probe.advanceWidth(head);
                head += words[i].w;
                out.push([x0, probe.advanceWidth(head)]);
                if (words[i].space) head += " ";
            }
            xs = out;
        }
        readonly property real sweepX: NL.sweepAt(words, xs, root.time, implicitWidth)
        FontMetrics { id: probe; font: dim.font }
        Text {
            id: dim
            text: sl.text
            color: root.unsungColor
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.Medium
        }
        Item {
            width: Math.min(sl.width, Math.max(0, sl.sweepX))
            height: dim.height
            clip: true
            Text { text: sl.text; color: root.litColor; font: dim.font }
        }
    }
}
