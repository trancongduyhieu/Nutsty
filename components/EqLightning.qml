import QtQuick
import QtQuick.Shapes
import "."
import "eq_lightning.js" as Bolt

// Lightning arcs between neighbouring EQ thumbs while one is dragged; fades out after release.
// Idle cost is zero: the timer and the Shape stop once energy reaches 0.
Item {
    id: root

    property var thumbs: []          // [{x, y}] thumb centres in this item's coordinates
    property int dragIndex: -1       // band being held, -1 when none
    property real spacing: 38        // distance between bands, scales the jitter
    property color accentColor: Theme.accent
    property real strength: 1.0      // dims with the disabled equalizer

    property real energy: 0
    property int afterglow: 0
    property var strongPaths: []
    property var weakPaths: []
    property var branchPaths: []
    property real strongAlpha: 0
    property real weakAlpha: 0
    property real branchAlpha: 0

    readonly property color core: Qt.tint("#ffffff", Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.18))

    onDragIndexChanged: {
        if (dragIndex < 0 && energy > 0) afterglow = Bolt.AFTERGLOW_FRAMES;
        if (dragIndex >= 0) ticker.start();
    }

    Component.onCompleted: if (dragIndex >= 0) ticker.start()

    function toQt(lists) {
        var out = [];
        for (var i = 0; i < lists.length; i++) {
            var pts = [];
            for (var j = 0; j < lists[i].length; j++) pts.push(Qt.point(lists[i][j].x, lists[i][j].y));
            out.push(pts);
        }
        return out;
    }

    function step() {
        var held = root.dragIndex >= 0;
        root.energy = Bolt.stepEnergy(root.energy, held, root.afterglow);
        if (!held && root.afterglow > 0) root.afterglow--;
        if (root.energy <= 0) {
            ticker.stop();
            root.strongPaths = []; root.weakPaths = []; root.branchPaths = [];
            return;
        }
        var frame = Bolt.buildFrame(root.thumbs, root.dragIndex, root.spacing, root.energy);
        var l = Bolt.layers(frame.arcs, 0.65);
        var br = Bolt.layers(frame.branches, 0);
        root.strongPaths = toQt(l.strong);
        root.weakPaths = toQt(l.weak);
        root.branchPaths = toQt(br.strong);
        root.strongAlpha = l.strongAlpha * root.strength;
        root.weakAlpha = l.weakAlpha * root.strength;
        root.branchAlpha = br.strongAlpha * root.strength;
    }

    Timer {
        id: ticker
        interval: 16
        repeat: true
        onTriggered: root.step()
    }

    Shape {
        anchors.fill: parent
        visible: root.energy > 0
        asynchronous: false

        // Glow: wide, faint, accent
        ShapePath {
            strokeWidth: 5
            strokeColor: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.32 * root.strongAlpha)
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            PathMultiline { paths: root.strongPaths }
        }
        ShapePath {
            strokeWidth: 4
            strokeColor: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.30 * root.weakAlpha)
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            PathMultiline { paths: root.weakPaths }
        }
        // Core: thin, bright
        ShapePath {
            strokeWidth: 1.3
            strokeColor: Qt.rgba(root.core.r, root.core.g, root.core.b, 0.95 * root.strongAlpha)
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            PathMultiline { paths: root.strongPaths }
        }
        ShapePath {
            strokeWidth: 1.1
            strokeColor: Qt.rgba(root.core.r, root.core.g, root.core.b, 0.85 * root.weakAlpha)
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            PathMultiline { paths: root.weakPaths }
        }
        // Branches
        ShapePath {
            strokeWidth: 1
            strokeColor: Qt.rgba(root.core.r, root.core.g, root.core.b, 0.7 * root.branchAlpha)
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            PathMultiline { paths: root.branchPaths }
        }
    }
}
