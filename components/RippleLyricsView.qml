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
                                               : accent.hslLightness < 0.4 ? Qt.lighter(accent, 1.6) : accent

    FontLoader { id: face; source: "../assets/fonts/Fraunces-Italic.ttf" }
    FontMetrics {
        id: metrics
        font.family: face.name
        font.italic: true
        font.weight: Font.Black
        font.pixelSize: 66
        font.letterSpacing: -1.8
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
                const diff = Math.abs(total*0.54-left)
                if (diff < best) { split = i; best = diff }
            }
        }
        const rows = [widths.slice(0,split).reduce((a,b) => a+b,0), widths.slice(split).reduce((a,b) => a+b,0)]
        const factor = Math.min(1.13, 604/Math.max(...rows))
        const items = []
        let x = 0
        for (let i = 0; i < groups.length; ++i) {
            const row = i >= split ? 1 : 0
            if (!i || i === split) x = 340 - (rows[row]-14)*factor/2
            const y = 130 + (rows[1] ? (row-0.5)*76*factor : 0)
            let prefix = ""
            for (const w of groups[i].parts) {
                items.push({text:w.w, start:w.s, x:x+metrics.advanceWidth(prefix)*factor, y,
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
    readonly property var current: {
        if (page) for (let i = page.items.length-1; i >= 0; --i)
            if (time >= page.items[i].start) return page.items[i]
        return null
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
            readonly property real age: root.current ? root.time-root.current.start : 0
            readonly property point origin: root.current ? Qt.point(root.current.center,root.current.y) : Qt.point(0,0)
            readonly property color tint: root.ink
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
                rotation: root.gpu ? 0 : 1.3*Math.cos(phase)
                opacity: reveal*(2-reveal)
            }
        }
    }
}
