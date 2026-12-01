import QtQuick
import QtQuick.Shapes
import QtQuick.Controls.Basic
import "."
import "window_frame_logic.js" as Frame

// A small round island that buds off the center notch's right side while downloads run
// (the Dynamic Island's detached minimal presentation), with a progress ring. It pops out
// from under the notch edge on a bouncy spring, stretching along its path, and tucks back
// when the last download ends. The owner places it: anchorX is the notch's right edge.
Item {
    id: root

    property real progress: -1          // 0..1 while downloading, -1 when idle
    property int activeCount: 0
    property real anchorX: 0            // right edge of the center notch
    property real centerY: 0
    property real gap: 8
    property color accentColor: Theme.accent
    signal clicked()

    readonly property real size: 28
    readonly property bool wanted: progress >= 0
    property real t: 0
    property real vel: 0
    property real shownProgress: Math.max(0, progress)
    Behavior on shownProgress { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

    // open: response 0.5, damping 0.62 (a clear bounce as it detaches); close: 0.38, critically damped
    FrameAnimation {
        running: Math.abs(root.t - (root.wanted ? 1 : 0)) > 0.0005 || Math.abs(root.vel) > 0.002
        onTriggered: {
            var target = root.wanted ? 1 : 0;
            var s = Frame.springStep(root.t, root.vel, target, root.wanted ? 0.5 : 0.38, root.wanted ? 0.62 : 1.0, frameTime);
            var done = Math.abs(s[0] - target) <= 0.0005 && Math.abs(s[1]) <= 0.002;
            root.vel = done ? 0 : s[1];
            root.t = done ? target : s[0];
        }
    }

    width: size
    height: size
    // starts tucked 60% under the notch edge, ends one gap clear of it
    x: anchorX - size * 0.6 + Math.max(0, t) * (size * 0.6 + gap)
    y: centerY - size / 2
    visible: t > 0.01
    opacity: Math.min(1, Math.max(0, t * 2.5))
    transform: Scale {
        origin.x: root.width / 2; origin.y: root.height / 2
        // stretch along the path while it moves fast, squash back as it settles
        xScale: (0.4 + 0.6 * Math.min(1.1, Math.max(0, root.t))) * (1 + Math.min(0.28, Math.abs(root.vel) * 0.05))
        yScale: (0.4 + 0.6 * Math.min(1.1, Math.max(0, root.t))) * (1 - Math.min(0.14, Math.abs(root.vel) * 0.025))
    }

    Accessible.role: Accessible.Button
    Accessible.name: tip.text

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Qt.rgba(0, 0, 0, 0.62)
        border.width: 1
        border.color: hover.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55) : Qt.rgba(1, 1, 1, 0.10)
        Behavior on border.color { ColorAnimation { duration: 140 } }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"
            strokeColor: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.22)
            strokeWidth: 2
            PathAngleArc { centerX: root.size / 2; centerY: root.size / 2; radiusX: root.size / 2 - 4; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.accentColor
            strokeWidth: 2
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.size / 2; centerY: root.size / 2
                radiusX: root.size / 2 - 4; radiusY: radiusX
                startAngle: -90
                sweepAngle: Math.max(4, 360 * Math.min(1, root.shownProgress))
            }
        }
    }

    AppIcon {
        anchors.centerIn: parent
        source: "../assets/icons/download-symbolic.svg"
        iconSize: 12
        color: "#ffffff"
    }

    HoverHandler { id: hover }
    ToolTip {
        id: tip
        visible: hover.hovered
        delay: 300
        text: I18n.tr("Đang tải " + root.activeCount + " bài · " + Math.round(root.shownProgress * 100) + "%",
                      "Downloading " + root.activeCount + (root.activeCount === 1 ? " track · " : " tracks · ") + Math.round(root.shownProgress * 100) + "%")
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
