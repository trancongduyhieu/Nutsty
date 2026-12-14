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
    property bool lightBackground: false
    implicitWidth: 440
    implicitHeight: 300

    FontLoader { id: heavy; source: "../assets/fonts/Barlow-Black.ttf" }
    readonly property bool gpu: GraphicsInfo.api !== GraphicsInfo.Software
    // Late position samples must not replay the entrance of an already sung word.
    // Hold the displayed time until the sample catches up, but honor real seeks.
    property real sample: 0
    property real elapsed: 0
    property real time: 0
    function sync(reset) {
        const rewind = currentTime < sample - 0.12
        sample = currentTime
        elapsed = 0
        time = reset || rewind || !isPlaying ? sample : Math.max(time, sample)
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
            // Prefer complete 4/5-word groups. Six ends on a solo beat,
            // seven and eleven need one trio. Never leave a two-word page.
            for (let first = 0; first < units.length;) {
                const left = units.length - first
                const groups = Math.ceil(left / 5)
                const size = left === 2 ? 1 : left === 6 ? 5 : Math.ceil(left / groups)
                const last = first + size
                const end = last < units.length ? units[last].start
                    : Math.min(next, Lyrics.lineEnd(line, next) + 0.55)
                pages.push({ start: units[first].start, end: end, rows: units.slice(first,last) })
                first = last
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
    FontMetrics {
        id: face
        font.family: heavy.name
        font.weight: Font.Black
        font.pixelSize: 80
        font.hintingPreference: Font.PreferNoHinting
    }

    // Estimate the ink edges after the same bend as stacked.frag. An ascender
    // near the center and a comma at the outer edge reach different heights.
    function edges(text, bounds, bend) {
        if (!gpu || bounds.height <= 0) return [-0.5, 0.5]
        let top = 1, bottom = -1, cursor = 0
        for (const letter of Array.from(text)) {
            const box = face.tightBoundingRect(letter)
            const x = Math.max(-1, Math.min(1,
                2 * (cursor + box.x + box.width/2 - bounds.x) / Math.max(1, bounds.width) - 1))
            cursor += face.advanceWidth(letter)
            if (!box.height) continue
            const edge = x*x * (1 - 0.23*x*x)
            const arc = bend * 0.38 * (edge - 0.25) - 0.048*x
            const thickness = 0.88 - 0.22*edge
            const start = arc + ((box.y-bounds.y)/bounds.height - 0.5)*thickness
            top = Math.min(top, start)
            bottom = Math.max(bottom, start + box.height/bounds.height*thickness)
        }
        return bottom > top ? [top,bottom] : [-0.5,0.5]
    }

    // Lay out the entire phrase once, including rows that have not entered yet.
    function arrange(rows) {
        let cursor = 0
        const result = []
        for (let i=0; i<rows.length; ++i) {
            const word = rows[i]
            const solo = rows.length === 1
            const five = rows.length === 5
            const tier = solo ? 2 : Math.round(i * 3 / (rows.length-1))
            const bend = solo ? 0.14 : five ? [1,0.65,0,-0.55,-1][i] : [1,0.78,-0.12,-1][tier]
            const bounds = face.tightBoundingRect(word.text)
            const ratio = bounds.width / Math.max(1,bounds.height)
            const maxHeight = solo ? 92 : five ? [36,43,49,47,43][i] : [43,54,63,58][tier]
            const h = Math.min(maxHeight, 480/Math.max(1,ratio))
            const target = solo ? 310 : [211,211,209,280][tier]
            const natural = h*ratio*(solo ? 1 : [1.3,1.34,1.35,1.18][tier])
            const w = Math.min(338,Math.max(32, natural < target
                ? natural + Math.min(natural*0.13,(target-natural)*0.35)
                : target + (natural-target)*0.12))
            const limits = solo ? [-0.5,0.5] : edges(word.text,bounds,bend)
            const center = cursor - h*limits[0]
            result.push({text: word.text, start: word.start, center, h, w, bend, bounds})
            const gap = 8
            const descender = bounds.y + bounds.height > 6
            cursor = center + h*limits[1] + gap - (gpu && descender ? 1 : 0)
        }
        for (const row of result) row.center += (rows.length === 1 ? 150 : 145) - (cursor-8)/2
        return result
    }
    readonly property var layoutRows: page && (face.font.family === heavy.name || heavy.status === FontLoader.Error) ? arrange(page.rows) : []
    readonly property real unit: Math.min(width/440, height/300)
    Item {
        anchors.centerIn: parent
        width: 440; height: 300
        scale: root.unit
        layer.enabled: root.gpu && root.page !== null
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: !root.lightBackground ? "#9affdeb1" : "#ac06060b"
            shadowVerticalOffset: 0
            shadowBlur: 0.42
        }
        Repeater {
            model: root.layoutRows
            delegate: Item {
                id: row
                required property var modelData
                readonly property real progress: Math.min(1,Math.max(0,(root.time-modelData.start)/0.117))
                readonly property rect bounds: modelData.bounds
                readonly property real inkH: modelData.h
                readonly property real inkW: modelData.w
                width: inkW*1.14
                height: inkH*2
                x: 220-width/2
                y: modelData.center - height/2
                opacity: progress*(2-progress)
                scale: 1-0.24*Math.pow(1-progress,2)
                visible: progress > 0
                layer.enabled: root.gpu && visible
                layer.effect: ShaderEffect {
                    property variant source
                    readonly property real bend: row.modelData.bend
                    readonly property real curvature: root.layoutRows.length === 1 ? 0.12 : 1
                    fragmentShader: Qt.resolvedUrl("../assets/shaders/stacked.frag.qsb")
                }
                Text {
                    id: label
                    text: row.modelData.text
                    textFormat: Text.PlainText
                    color: root.ink
                    font: face.font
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
