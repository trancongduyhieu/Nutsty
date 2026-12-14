pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "notch_lyrics.js" as Lyrics

Item {
    id: root
    property var activeLyrics: []
    property real currentTime: 0
    property bool isPlaying: false
    property color ink: "#fff8ea"
    implicitWidth: 440
    implicitHeight: 300

    FontLoader { id: heavy; source: "../assets/fonts/Montserrat-Black.ttf" }
    readonly property bool gpu: GraphicsInfo.api !== GraphicsInfo.Software
    property real elapsed: 0
    onCurrentTimeChanged: elapsed = 0
    onActiveLyricsChanged: elapsed = 0
    FrameAnimation {
        running: root.visible && root.isPlaying && root.elapsed < 0.5
        onTriggered: root.elapsed = Math.min(0.5, root.elapsed + frameTime)
    }
    readonly property real time: currentTime + elapsed

    // Balance long lines across pages. Never move an earlier row as a word arrives.
    function paginate(lines) {
        const pages = []
        for (let i = 0; i < lines.length; ++i) {
            const line = lines[i]
            if (!Lyrics.hasText(line)) continue
            const next = i+1 < lines.length ? Number(lines[i+1].time) : Number(line.time)+8
            const words = Lyrics.wordsOf(line, next)
            const units = []
            for (let j = 0; j < words.length; ++j) {
                const word = words[j]
                if (j && !words[j-1].space)
                    units[units.length-1].text += word.w
                else units.push({ text: word.w, start: word.s })
            }
            const count = Math.ceil(units.length / 4)
            for (let n = 0; n < count; ++n) {
                const first = Math.round(n * units.length / count)
                const last = Math.round((n+1) * units.length / count)
                const end = last < units.length ? units[last].start
                    : Math.min(next, Lyrics.lineEnd(line, next) + 0.55)
                pages.push({ start: units[first].start, end: end, rows: units.slice(first,last) })
            }
        }
        return pages
    }
    readonly property var pages: paginate(activeLyrics || [])
    function pageAt(t) {
        let low = 0, high = pages.length
        while (low < high) {
            const mid = (low + high) >> 1
            if (pages[mid].start <= t) low = mid + 1
            else high = mid
        }
        return low && pages[low-1].end > t ? pages[low-1] : null
    }
    readonly property var page: pageAt(time)
    readonly property real unit: Math.min(width/440, height/300)
    Item {
        anchors.centerIn: parent
        width: 440; height: 300
        scale: root.unit
        layer.enabled: root.gpu && root.page !== null
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#b0000000"
            shadowVerticalOffset: 3
            shadowBlur: 0.55
        }
        Repeater {
            model: root.page ? root.page.rows : null
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property int count: root.page ? root.page.rows.length : 0
                readonly property real slot: index + (4-count)/2
                readonly property int tier: Math.round(slot)
                readonly property real progress: Math.min(1,Math.max(0,(root.time-modelData.start)/0.117))
                readonly property rect bounds: metrics.tightBoundingRect
                readonly property real ratio: bounds.width / Math.max(1,bounds.height)
                readonly property real inkH: Math.min(root.gpu ? [39,56,64,60][tier] : 38, 342/Math.max(1,ratio))
                readonly property real inkW: Math.min(342, Math.max(32, inkH*ratio*[1.27,1.19,0.89,1][tier]))
                width: inkW*1.14
                height: inkH*2
                x: 220-width/2
                y: 135 + (slot-1.5)*54 + (slot === 0 ? 10 : slot === 1 ? -2 : slot === 3 ? 5 : 0) - height/2
                opacity: progress*(2-progress)
                scale: 1-0.24*Math.pow(1-progress,2)
                visible: progress > 0
                layer.enabled: root.gpu && visible
                layer.effect: ShaderEffect {
                    property variant source
                    readonly property real bend: 1 - row.slot/1.5
                    readonly property real mirror: row.index === row.count-1 ? 1 : 0
                    fragmentShader: Qt.resolvedUrl("../assets/shaders/stacked.frag.qsb")
                }
                TextMetrics { id: metrics; text: label.text; font: label.font }
                Text {
                    id: label
                    text: row.modelData.text
                    textFormat: Text.PlainText
                    color: root.ink
                    font.family: heavy.name
                    font.weight: Font.Black
                    font.pixelSize: 80
                    font.hintingPreference: Font.PreferNoHinting
                    readonly property real factor: row.inkH / Math.max(1,row.bounds.height)
                    readonly property real horizontal: row.inkW / Math.max(1,row.bounds.width)
                    x: row.width/2 - (row.bounds.x+row.bounds.width/2)*horizontal
                    y: row.height/2 - (baselineOffset+row.bounds.y+row.bounds.height/2)*factor
                    transform: Scale { xScale: label.horizontal; yScale: label.factor }
                    style: root.gpu ? Text.Normal : Text.Raised
                    styleColor: "#99000000"
                }
            }
        }
    }
}
