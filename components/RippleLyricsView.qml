pragma ComponentBehavior: Bound
import QtQuick
import "notch_lyrics.js" as Lyrics

Item {
    id: root
    property var activeLyrics: []
    property real currentTime: 0
    property bool isPlaying: false
    property color accent: "#deb06c"
    property bool lightBackground: false
    implicitWidth: 680
    implicitHeight: Math.min(260, width * 260/680)
    readonly property bool gpu: GraphicsInfo.api !== GraphicsInfo.Software
    readonly property color paper: lightBackground ? "#211b21" : "#fff0d7"
    readonly property color ink: lightBackground ? Qt.darker(accent, 1.65)
                                               : accent.hslLightness < 0.27 ? Qt.lighter(accent, 1.6) : accent

    FontLoader { id: face; source: "../assets/fonts/Fraunces-Italic.ttf" }
    FontMetrics {
        id: metrics
        font.family: face.name
        font.italic: true
        font.weight: Font.Black
        font.pixelSize: 66
        font.letterSpacing: -2.5
    }

    property real time: 0
    property real sample: 0
    property real elapsed: 0
    function sync(reset) {
        time = reset || !isPlaying || currentTime < sample - 0.12 ? currentTime : Math.max(time, currentTime)
        sample = currentTime
        elapsed = 0
    }
    onCurrentTimeChanged: sync(false)
    onActiveLyricsChanged: sync(true)
    Component.onCompleted: sync(true)
    FrameAnimation {
        running: root.visible && root.isPlaying && root.elapsed < 0.5
        onTriggered: {
            root.elapsed = Math.min(0.5, root.elapsed + frameTime)
            root.time = Math.max(root.time, root.sample + root.elapsed)
        }
    }
    readonly property int line: Lyrics.lineIndexAt(activeLyrics, time, 0)
    // Freeze the two-row layout before the reveal. Keep timed syllables together.
    readonly property var pages: {
        if (line < 0 || face.status !== FontLoader.Ready) return []
        const words = Lyrics.wordsOf(activeLyrics[line], Lyrics.nextStart(activeLyrics, line, 0))
        const groups = []
        for (let i = 0; i < words.length; ++i) {
            if (!i || words[i-1].space) groups.push({text:"", parts:[]})
            const unit = groups[groups.length-1]
            unit.text += words[i].w
            unit.parts.push(words[i])
        }
        const result = []
        const n = Math.ceil(groups.length/9)
        for (let i = 0; i < n; ++i)
            result.push(arrange(groups.slice(Math.round(i*groups.length/n), Math.round((i+1)*groups.length/n))))
        return result
    }
    function arrange(groups) {
        const widths = groups.map(g => metrics.advanceWidth(g.text)+14)
        const total = widths.reduce((a,b) => a+b, 0)
        let split = groups.length
        if (total > 560 && groups.length > 1) {
            let left = 0, best = total
            for (let i = 1; i < groups.length; ++i) {
                left += widths[i-1]
                // Favour a balanced word count and let short endings sit together.
                const imbalance = Math.abs(i - Math.ceil(groups.length/2))
                const diff = Math.abs(total*0.5-left) + imbalance*total*(groups.length <= 5 ? 0.21 : 0.085)
                if (diff < best) { split = i; best = diff }
            }
        }
        const rows = [widths.slice(0,split).reduce((a,b) => a+b,0), widths.slice(split).reduce((a,b) => a+b,0)]
        const factor = Math.min(1.04, 585/Math.max(...rows))
        const items = []
        let x = 0
        for (let i = 0; i < groups.length; ++i) {
            const row = i >= split ? 1 : 0
            if (!i || i === split) x = 340 - (rows[row]-14)*factor/2
            const y = 130 + (rows[1] ? (row-0.5)*69*factor : 0)
            let prefix = ""
            for (const w of groups[i].parts) {
                items.push({text:w.w, start:w.s, row, advance:metrics.advanceWidth(w.w)*factor, x:x+metrics.advanceWidth(prefix)*factor, y,
                            center:x+(widths[i]-14)*factor/2})
                prefix += w.w
            }
            x += widths[i]*factor
        }
        return {items, factor, start:items[0].start}
    }
    readonly property var page: {
        for (let i = pages.length-1; i >= 0; --i)
            if (time >= pages[i].start) return pages[i]
        return null
    }
    // A soft leading edge crosses the word instead of fading it in as a block.
    function leadingEdge(row) {
        if (!page) return 700
        for (let i = page.items.length-1; i >= 0; --i) {
            const w = page.items[i]
            if (w.row !== row || time < w.start) continue
            const next = page.items[i+1]
            const duration = next ? Math.min(0.28, next.start-w.start) : 0.28
            const t = Math.min(1, (time-w.start)/Math.max(0.06, duration))
            return w.x + t*(w.advance + 60)
        }
        return -80
    }

    Item {
        anchors.centerIn: parent
        width: 680; height: 260
        scale: Math.min(root.width/680, root.height/260)
        visible: root.page !== null
        layer.enabled: root.gpu && visible
        layer.effect: ShaderEffect {
            property variant source
            readonly property real seconds: root.time
            readonly property point reveal: Qt.point(root.leadingEdge(0),root.leadingEdge(1))
            readonly property real splitY: root.page && root.page.items[0].y < 130 ? 130 : 260
            readonly property color tint: root.line%2 ? root.paper : root.ink
            fragmentShader: Qt.resolvedUrl("../assets/shaders/lyric_ripple.frag.qsb")
        }
        Repeater {
            model: root.page ? root.page.items : []
            delegate: Text {
                required property var modelData
                readonly property real reveal: Math.min(1,Math.max(0,(root.time-modelData.start+0.035)/0.24))
                readonly property real phase: modelData.center*.024 - root.time*3.4
                text: modelData.text
                textFormat: Text.PlainText
                font: metrics.font
                color: root.line%2 ? root.paper : root.ink
                style: Text.Raised
                styleColor: root.line%2 ? root.ink : Qt.rgba(0,0,0,0.45)
                transformOrigin: Item.TopLeft
                scale: root.page ? root.page.factor : 1
                x: modelData.x
                y: modelData.y - (baselineOffset-21)*scale + 5*(1-reveal) + (root.gpu ? 0 : 3*Math.sin(phase))
                // Straighten the italic face around its optical center.
                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(1, 0.17, 0, -8, 0, 1.08, 0, -4,
                                         0, 0, 1, 0, 0, 0, 0, 1)
                }
                rotation: root.gpu ? 0 : 1.3*Math.cos(phase)
                opacity: reveal*(2-reveal)
            }
        }
    }
}
