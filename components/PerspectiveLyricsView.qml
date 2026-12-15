pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "notch_lyrics.js" as Lyrics

Item {
    id: root
    property var activeLyrics: []
    property real currentTime: 0
    property bool isPlaying: false
    property real horizontalPosition: 0
    property color ink: "#f5f5f5"
    implicitWidth: 780
    implicitHeight: Math.round(Math.min(540, width * 0.695))
    clip: true
    layer.enabled: GraphicsInfo.api === GraphicsInfo.Software

    FontLoader { id: face; source: "../assets/fonts/Inter-Bold.ttf" }
    FontMetrics {
        id: metrics
        font.family: face.name
        font.weight: Font.Bold
        font.pixelSize: 80
        font.letterSpacing: -3
    }

    // Interpolate sparse player samples without restarting a word on a late tick.
    property real clock: 0
    property real sample: 0
    property real elapsed: 0
    function sync(reset) {
        clock = reset || !isPlaying || currentTime < sample - 0.12
              ? currentTime : Math.max(currentTime, clock)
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
            root.clock = Math.max(root.clock, root.sample + root.elapsed)
        }
    }

    readonly property int line: Lyrics.lineIndexAt(activeLyrics, clock, 0)
    readonly property var pages: {
        if (line < 0 || (face.status !== FontLoader.Ready && face.status !== FontLoader.Error)
                || (face.status === FontLoader.Ready && metrics.font.family !== face.name)) return []
        const words = Lyrics.wordsOf(activeLyrics[line], Lyrics.nextStart(activeLyrics, line, 0))
        const units = []
        for (let i = 0; i < words.length; ++i) {
            const text = words[i].w.toUpperCase()
            if (i && !words[i-1].space) {
                const unit = units[units.length-1]
                unit.text += text
                unit.parts.push(words[i])
            } else {
                units.push({text, start: words[i].s, parts: [words[i]]})
            }
        }
        // Measure the whole phrase before revealing it, so earlier words never reflow.
        const result = []
        const count = Math.ceil(units.length / 8)
        for (let p = 0; p < count; ++p) {
            const part = units.slice(Math.round(p*units.length/count), Math.round((p+1)*units.length/count))
            result.push(arrange(part))
        }
        return result
    }
    function arrange(words) {
        const rows = []
        let row = null
        for (let i = 0; i < words.length; ++i) {
            const w = words[i]
            const advance = metrics.advanceWidth(w.text) + 4
            if (!row || words.length === 3 || row.width + advance > (words.length > 5 ? 620 : 476) || row.wordCount >= (words.length > 5 ? 2 : 3)) {
                row = {items: [], width: 0, wordCount: 0}
                rows.push(row)
            }
            // Keep timed syllables together on one row, with no inserted spaces.
            let prefix = ""
            for (const part of w.parts) {
                const text = part.w.toUpperCase()
                row.items.push({
                    text, start: part.s, x: row.width + metrics.advanceWidth(prefix),
                    center: row.width + advance/2,
                    outline: w.parts.length > 1 ? prefix.length > 0
                           : rows.length === 3 ? false : (rows.length - 1 + row.items.length) % 2 === 1,
                    top: metrics.tightBoundingRect(text).y
                })
                prefix += text
            }
            row.wordCount++
            row.width += advance + 17
        }
        let span = 0
        const items = []
        for (let r = 0; r < rows.length; ++r) {
            const offset = r === 3 && rows[r].wordCount === 1 ? 174
                         : r === 3 ? 24 : r === 2 && rows.length === 3 ? 112 : r * 44
            rows[r].offset = offset
            span = Math.max(span, offset + rows[r].width - 17)
            for (const item of rows[r].items) {
                item.row = r
                items.push(item)
            }
        }
        const dots = words.length === 1 && /^[.…]+$/.test(words[0].text)
        return {items, span, rows, dots, start:words[0].start, h:rows.length * 82}
    }
    readonly property int pageIndex: {
        for (let i = pages.length-1; i >= 0; --i)
            if (clock >= pages[i].start) return i
        return -1
    }
    readonly property var page: pageIndex < 0 ? null : pages[pageIndex]
    readonly property real age: page && page.dots ? 1 : page ? Math.max(0, clock-page.start) : 0
    readonly property real side: Math.max(-1, Math.min(1, (0.5-horizontalPosition)*2.6))
    readonly property real fit: page ? Math.min(page.dots ? 1.05 : 1.36,
                                                  width*0.985/page.span, height*0.84/page.h) : 1
    // Leave space for the near edge of the projected text and the floating motion.
    readonly property real margin: (width - block.width*fit)/2
    readonly property real bias: !page ? 0 : page.dots ? -width*0.12
        : page.rows.length === 1 ? -margin*0.74
        : Math.max(width*0.052-margin, -margin*0.40)
    readonly property real rise: page && page.rows.length >= 4 ? 1.47 : 1.22

    Item {
        id: block
        width: root.page ? root.page.span : 0
        height: root.page ? root.page.h : 0
        x: (root.width-width)/2 + 2*Math.sin(root.clock*3.2) + root.side * (root.bias + (root.page && root.page.rows.length === 4 ? 0.24*root.margin : 0))
        y: (root.height-height)/2
           + (root.height+height*root.fit)*0.46*Math.pow(Math.max(0, 1-root.age/root.rise), 3)
        scale: root.fit
        transform: Rotation {
            origin.x: block.width/2
            origin.y: block.height/2
            axis { x: 0; y: 1; z: 0 }
            angle: root.side * 21
        }
        Repeater {
            model: root.page ? root.page.items : []
            delegate: Item {
                id: word
                required property var modelData
                required property int index
                readonly property real progress: index === 0 ? 1 : Math.min(1, Math.max(0, (root.clock-modelData.start)*6.5))
                readonly property real spread: 24 * Math.pow(1-progress, 2)
                readonly property real slack: root.page ? block.width-root.page.rows[modelData.row].width+17 : 0
                readonly property real indent: slack/2 + root.side * ((root.page ? root.page.rows[modelData.row].offset : 0)-slack/2)
                // Sample a travelling wave at each word's center. Timed syllables
                // share the same pivot, so the word tilts as a single shape.
                readonly property real u: (indent + modelData.center) / Math.max(1, block.width)
                readonly property real phase: root.clock*5.3 + 0.24 + (u-0.5)*1.45
                readonly property real swell: Math.sin(root.clock*2.4 - u*2.6)
                readonly property real lift: (3.45 + 1.95*u)*Math.sin(phase) + 1.1*swell
                visible: progress > 0
                x: modelData.x + indent
                y: modelData.row*82 + (root.page && root.page.dots ? 46 : 72) + modelData.top + lift
                transform: Rotation {
                    origin.x: word.modelData.center - word.modelData.x
                    origin.y: -word.modelData.top - 30
                    angle: 0.85*Math.cos(word.phase) - 0.3*Math.cos(root.clock*2.4 - word.u*2.6)
                }
                opacity: Math.min(1,progress*1.6)
                // Only the entering word needs horizontal motion trails.
                Repeater {
                    model: !word.visible ? 0 : word.progress < 1 ? 9 : 1
                    delegate: Shape {
                        required property int index
                        width: Math.ceil(metrics.advanceWidth(word.modelData.text)) + 8
                        height: 100
                        x: (index-4)*word.spread/4
                        opacity: word.progress < 1 ? 0.26 : 1
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeColor: root.ink
                            strokeWidth: word.modelData.outline ? 1.8 : -1
                            fillColor: word.modelData.outline ? "transparent" : root.ink
                            joinStyle: ShapePath.RoundJoin
                            PathText { text: word.modelData.text; font: metrics.font }
                        }
                    }
                }
            }
        }
    }
}
