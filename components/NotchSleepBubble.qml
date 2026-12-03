import QtQuick
import "."
import "window_frame_logic.js" as Frame

// The sleep timer (#15) as its own little island, budded off the center notch's LEFT side (the
// download bubble takes the right), like the Dynamic Island splitting in two for a second activity.
// It pops out from under the notch edge on a bouncy spring and tucks back when the timer ends.
// The owner places it: anchorX is the notch's left edge.
Item {
    id: root
    property bool shown: false
    property real anchorX: 0            // left edge of the center notch
    property real centerY: 0
    property real gap: 8
    property alias remaining: chip.remaining
    property alias total: chip.total
    property alias endOfTrack: chip.endOfTrack
    property alias accentColor: chip.accentColor
    property alias liteMode: chip.liteMode
    readonly property alias drowsy: chip.drowsy
    signal clicked()

    readonly property real size: 28
    property real t: 0
    property real vel: 0

    // same springs as the download bubble: open bounces as it detaches, close is critically damped
    FrameAnimation {
        running: Math.abs(root.t - (root.shown ? 1 : 0)) > 0.0005 || Math.abs(root.vel) > 0.002
        onTriggered: {
            var target = root.shown ? 1 : 0;
            if (root.liteMode) { root.t = target; root.vel = 0; return; }
            var s = Frame.springStep(root.t, root.vel, target, root.shown ? 0.5 : 0.38, root.shown ? 0.62 : 1.0, frameTime);
            var done = Math.abs(s[0] - target) <= 0.0005 && Math.abs(s[1]) <= 0.002;
            root.vel = done ? 0 : s[1];
            root.t = done ? target : s[0];
        }
    }

    width: chip.implicitWidth + 4
    height: size
    // starts tucked 60% under the notch edge, ends one gap clear of it (mirrored: it moves left)
    x: anchorX - width * 0.4 - Math.max(0, t) * (width * 0.6 + gap)
    y: centerY - size / 2
    visible: t > 0.01
    opacity: Math.min(1, Math.max(0, t * 2.5))
    transform: Scale {
        origin.x: root.width; origin.y: root.height / 2
        xScale: (0.4 + 0.6 * Math.min(1.1, Math.max(0, root.t))) * (1 + Math.min(0.2, Math.abs(root.vel) * 0.04))
        yScale: (0.4 + 0.6 * Math.min(1.1, Math.max(0, root.t))) * (1 - Math.min(0.12, Math.abs(root.vel) * 0.022))
    }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Qt.rgba(0, 0, 0, 0.62)
        border.width: 1
        border.color: chip.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55) : Qt.rgba(1, 1, 1, 0.10)
        Behavior on border.color { ColorAnimation { duration: 140 } }
    }
    NotchSleepChip {
        id: chip
        bare: true
        anchors.centerIn: parent
        // the content fades in once the island is most of the way out
        opacity: Math.min(1, Math.max(0, (root.t - 0.5) * 2.5))
        onClicked: root.clicked()
    }
}
