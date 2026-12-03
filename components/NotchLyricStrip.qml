import QtQuick
import QtQuick.Effects
import "."
import "notch_lyrics.js" as NL

// The line being sung, one line tall under the center notch's row (SimpMusic's Apple Music lyric
// strip). A fixed slot: the line sits centered, and one too long for it scrolls left on a loop
// (Compose basicMarquee: waits 1.2 s, 30 px/s, the copy a third of the slot behind). Words light
// up as they are sung, the light travelling inside a word. On a new line the old one rises away as
// the new one rises in. The song's title before the first line, in long gaps and while a new
// song's lyrics load (three dots only when there is no title).
Item {
    id: root
    property var lines: []
    property real time: 0
    property real songEnd: 0
    property string title: ""
    // false while nobody can see the window: the strip holds its line instead of following time
    property bool live: true
    property color litColor: "#ffffff"
    readonly property color unsungColor: Qt.rgba(1, 1, 1, 0.45)
    // read time only while live, so a hidden window doesn't re-pick the line on every tick
    property real heldTime: 0
    onLiveChanged: if (!live) heldTime = time
    readonly property real at: live ? time : heldTime
    readonly property int lineIndex: NL.lineIndexAt(lines, at, songEnd)
    clip: true

    onLineIndexChanged: change()
    onLinesChanged: change()
    onTitleChanged: if (lineIndex < 0) change()
    Component.onCompleted: change()

    // whatever showed becomes the outgoing strip and rises away
    property bool flip: false
    function change() {
        var idx = lineIndex;
        var line = idx >= 0 && lines ? lines[idx] : null;
        var words = line ? NL.wordsOf(line, NL.nextStart(lines, idx, songEnd)) : [];
        var cur = flip ? b : a, nxt = flip ? a : b;
        // the same line (or the same title) again posts nothing
        var key = line ? idx + "|" + line.text : "title|" + title;
        if (cur.lineKey === key) return;
        flip = !flip;
        nxt.load(key, words, idx < 0 ? title : "");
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
        property string titleText: ""
        property bool leaving: true
        width: root.width
        height: root.height
        visible: leaving ? root.t < 1 : true
        y: leaving ? -root.travel * root.t : root.travel * (1 - root.t)
        opacity: leaving ? 1 - root.t : root.t

        // w: the line's words; t: the title to show instead (no line), or "" with words
        function load(key, w, t) {
            marquee.stop();
            scrollX = 0;
            lineKey = key;
            titleText = t;
            dots = w.length === 0 && !t;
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
            paused: running && !root.live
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

        Text {
            visible: st.titleText !== ""
            anchors.fill: parent
            text: st.titleText
            color: root.unsungColor
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.Medium
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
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
        readonly property real sweepX: NL.sweepAt(words, xs, root.at, implicitWidth)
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
