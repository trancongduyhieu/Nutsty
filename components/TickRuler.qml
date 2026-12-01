import QtQuick
import QtQuick.Shapes
import "."

// Horizontal tick ruler from Liner's TickRuler: the scale slides under a fixed pointer.
// Drag (left raises the value), wheel or arrow keys move it one step per tick.
Item {
    id: root
    readonly property bool claimsKeys: true  // its arrow keys win over the app shortcuts (shortcuts.js)

    property real value: 0
    property real from: 0
    property real to: 1
    property real stepSize: 0.1
    property color accentColor: Theme.accent
    property string accessibleName: ""
    property string valueText: ""
    signal moved(real value)

    readonly property real tickGap: 8
    readonly property real tickWidth: 3
    readonly property int ghostTicks: 24
    readonly property int count: Math.round((to - from) / stepSize) + 1
    readonly property int activeIndex: Math.round((value - from) / stepSize)
    property bool dragging: false
    // Index under the pointer; eases toward the value except while dragging, like Liner's 200 ms slide
    property real shownIndex: activeIndex
    Behavior on shownIndex {
        enabled: !root.dragging
        NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
    }

    implicitHeight: 40
    activeFocusOnTab: true
    Accessible.role: Accessible.Slider
    Accessible.name: root.accessibleName
    Accessible.description: root.valueText

    function snap(raw) {
        var stepped = Math.round((raw - from) / stepSize) * stepSize + from;
        return Math.min(to, Math.max(from, Number(stepped.toFixed(3))));
    }
    function commit(raw) {
        var next = root.snap(raw);
        if (Math.abs(next - root.value) > 1e-6) root.moved(next);
    }

    Keys.onPressed: event => {
        var delta = (event.key === Qt.Key_Right || event.key === Qt.Key_Up) ? root.stepSize
                  : (event.key === Qt.Key_Left || event.key === Qt.Key_Down) ? -root.stepSize : 0;
        if (delta === 0) return;
        event.accepted = true;
        root.commit(root.value + delta);
    }

    // Focus ring, accent-tinted (the ruler is the control, so it carries the focus)
    Rectangle {
        anchors.fill: parent
        radius: 6
        color: "transparent"
        border.width: 2
        border.color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55)
        visible: root.activeFocus
    }

    // Fixed pointer
    Shape {
        width: 16
        height: 12
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        opacity: 0.45
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "#ffffff"
            strokeColor: "#ffffff"
            strokeWidth: 2.5
            joinStyle: ShapePath.RoundJoin
            startX: 2; startY: 1.5
            PathLine { x: 14; y: 1.5 }
            PathLine { x: 8; y: 10.5 }
            PathLine { x: 2; y: 1.5 }
        }
    }

    // Sliding scale; ticks fade toward both edges (Liner's 22% / 78% mask)
    Item {
        id: scaleBox
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: 17
        anchors.bottomMargin: 4
        clip: true

        Repeater {
            model: root.count + root.ghostTicks * 2

            delegate: Rectangle {
                id: tick
                required property int index
                readonly property int tickIndex: index - root.ghostTicks
                readonly property real cx: scaleBox.width / 2 + (tickIndex - root.shownIndex) * root.tickGap
                readonly property real edge: Math.abs(cx - scaleBox.width / 2) / Math.max(1, scaleBox.width / 2)
                readonly property real fade: edge <= 0.56 ? 1.0 : Math.max(0, (1.0 - edge) / 0.44)
                readonly property bool isActive: tickIndex === root.activeIndex
                visible: cx > -root.tickWidth && cx < scaleBox.width + root.tickWidth && fade > 0.01
                x: cx - root.tickWidth / 2
                width: root.tickWidth
                height: scaleBox.height
                radius: width / 2
                color: "#ffffff"
                opacity: fade * (isActive ? 1.0 : 0.35)
                Behavior on opacity { NumberAnimation { duration: 200 } }
            }
        }
    }

    MouseArea {
        id: dragArea
        anchors.fill: parent
        preventStealing: true
        cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property real originX: 0
        property real originValue: 0
        onPressed: mouse => {
            root.forceActiveFocus();
            originX = mouse.x;
            originValue = root.value;
            root.dragging = true;
        }
        onPositionChanged: mouse => {
            if (!pressed) return;
            root.commit(originValue + (originX - mouse.x) / root.tickGap * root.stepSize);
        }
        onReleased: root.dragging = false
        onCanceled: root.dragging = false
        onWheel: wheel => {
            wheel.accepted = true;
            root.commit(root.value + (wheel.angleDelta.y > 0 ? root.stepSize : -root.stepSize));
        }
    }
}
