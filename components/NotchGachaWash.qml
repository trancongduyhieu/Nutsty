import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "."
import "gacha_logic.js" as Gacha

// The gacha's colour wash, behind the whole center notch from the icon row down to its rounded
// bottom. Made of the same stuff as the notch's frosted glass (TopHeaderBar notchGlass): blurred,
// cut to the very same notch path, under the same smoke, so it reads as the glass taking on the
// covers' colours rather than a different material. TopHeaderBar lays it out in the glass's frame;
// bodyX / bodyWidth / bodyHeight are the notch body inside it. The cover under the reel's pointer fills it,
// the ones either side drift through as soft lights, and the colours trail the reel a little
// (NotchGacha.washReel), so a fast spin washes rather than flashes. The covers it shows are held
// after the roll ends so the wash fades out on them instead of going blank. Kept deep and dark,
// near the notch's own tint, so handing back to the song's colours does not jump. Off in Lite mode.
Item {
    id: root
    property var gacha: null                // the NotchGacha whose reel it follows
    property bool active: false
    property bool liteMode: false
    property string maskPath: ""            // the notch outline, as notchGlass draws it
    property real bodyX: 0
    property real bodyWidth: 0
    property real bodyHeight: 0
    // how much of the glass the covers take over; less once the winner lands, as the page
    // behind starts to take on the new song's colours
    readonly property real strength: gacha && gacha.phase === "landed" ? 0.6 : 0.85
    // the source overhangs the notch so the blur's soft rim falls outside it, and is cut back to
    // the notch's own shape by the mask, so nothing spills past the notch
    readonly property real bleed: 28
    readonly property bool on: active && !liteMode && gacha !== null && gacha.count > 0

    opacity: on ? strength : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: on ? 320 : 520; easing.type: Easing.OutCubic } }

    // the covers on screen, held while the wash fades out
    property string cPrev: ""
    property string cHere: ""
    property string cNext: ""
    property string cFar: ""
    property real between: 0
    function refresh() {
        if (!on) return;
        var g = gacha, base = Math.floor(g.washReel);
        between = g.washReel - base;
        cPrev = g.coverAt(Gacha.indexAt(base - 1, g.count));
        cHere = g.coverAt(Gacha.indexAt(base, g.count));
        cNext = g.coverAt(Gacha.indexAt(base + 1, g.count));
        cFar = g.coverAt(Gacha.indexAt(base + 2, g.count));
    }
    onOnChanged: refresh()
    Connections {
        target: root.gacha
        function onWashReelChanged() { root.refresh(); }
        function onCandidatesChanged() { root.refresh(); }
    }
    readonly property real t: gacha ? gacha.clock : 0

    Item {
        id: src
        visible: false
        x: root.bodyX - root.bleed; y: -root.bleed
        width: root.bodyWidth + 2 * root.bleed; height: root.bodyHeight + 2 * root.bleed
        layer.enabled: true    // on from the start: a MultiEffect built before its source has a layer never picks it up
        Image {
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            source: root.cHere; sourceSize: Qt.size(48, 48); asynchronous: true
        }
        Image {
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            source: root.cNext; sourceSize: Qt.size(48, 48); asynchronous: true
            opacity: root.between
        }
        // a light wandering on the left, from the cover that just went by
        Image {
            readonly property real r: src.width * 0.4
            width: r; height: r
            x: src.width * (0.14 + 0.08 * Math.sin(root.t * 0.23)) - r / 2
            y: src.height * (0.5 + 0.22 * Math.sin(root.t * 0.31 + 1.3)) - r / 2
            fillMode: Image.PreserveAspectCrop
            source: root.cPrev; sourceSize: Qt.size(48, 48); asynchronous: true
            opacity: 0.85
        }
        // and one swaying on the right, from the covers on their way in
        Image {
            readonly property real r: src.width * 0.4
            width: r; height: r
            x: src.width * (0.86 + 0.08 * Math.sin(root.t * 0.35)) - r / 2
            y: src.height * (0.5 + 0.22 * Math.sin(root.t * 0.27 + 0.4)) - r / 2
            fillMode: Image.PreserveAspectCrop
            source: root.cFar; sourceSize: Qt.size(48, 48); asynchronous: true
            opacity: 0.85
        }
    }
    // the notch's own outline, in the source's frame
    Item {
        id: shape
        visible: false
        x: src.x; y: src.y; width: src.width; height: src.height
        layer.enabled: true    // on from the start: a MultiEffect built before its source has a layer never picks it up
        Shape {
            x: -src.x; y: -src.y
            width: root.width; height: root.height
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: "white"
                strokeWidth: -1
                PathSvg { path: root.maskPath }
            }
        }
    }
    MultiEffect {
        x: src.x; y: src.y; width: src.width; height: src.height
        source: src
        autoPaddingEnabled: false
        blurEnabled: true; blur: 1.0; blurMax: 56
        saturation: 0.9
        brightness: -0.08
        maskEnabled: true
        maskSource: shape
        // the edge's own coverage, as notchGlass does it
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }
    // the glass's smoke
    Shape {
        width: root.width; height: root.height
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: Qt.rgba(0, 0, 0, 0.5)
            strokeWidth: -1
            PathSvg { path: root.maskPath }
        }
    }
}
