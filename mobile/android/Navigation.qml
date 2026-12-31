pragma ComponentBehavior: Bound
import QtQuick
import "../../components" as Shared

Shared.LiquidGlass {
    id: nav
    required property var host
    required property Item backdrop
    backgroundSourceItem: backdrop
    radius: height / 2
    frost: 30
    displacement: 6
    bevelWidth: 9
    opaque: true
    tintColor: Qt.rgba(0.05, 0.06, 0.08, 0.58)
    readonly property real span: (width - 10) / host.tabs.length

    // Solve the damped spring in seconds, so interrupted drags keep their velocity
    // and 60 Hz and 120 Hz displays follow the same curve.
    component EdgeSpring: FrameAnimation {
        required property real goal
        required property real stiffness
        required property real ratio
        property real value: 0
        property real velocity: 0
        running: nav.visible && (Math.abs(goal - value) > 0.0001 || Math.abs(velocity) > 0.001)
        onTriggered: {
            const omega = Math.sqrt(stiffness)
            const decay = ratio * omega
            const frequency = Math.sqrt(stiffness - decay * decay)
            const offset = value - goal
            const dt = Math.min(frameTime, 0.064)
            const c = Math.cos(frequency * dt)
            const s = Math.sin(frequency * dt) / frequency
            const damp = Math.exp(-decay * dt)
            value = goal + damp * (offset * c + (velocity + decay * offset) * s)
            velocity = damp * (velocity * c - (decay * velocity + stiffness * offset) * s)
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: "transparent"
        border.color: Qt.rgba(1, 1, 1, 0.14)
    }

    Item {
        id: rail
        anchors.fill: parent
        anchors.margins: 5
        readonly property real position: drag.active
            ? Math.max(0, Math.min(nav.host.tabs.length - 1, drag.centroid.position.x / nav.span - 0.5))
            : nav.host.page

        EdgeSpring { id: lead; goal: rail.position; ratio: 0.93; stiffness: 560 }
        EdgeSpring { id: trail; goal: rail.position; ratio: 0.95; stiffness: 270 }
        EdgeSpring {
            id: lift
            goal: drag.active ? 1 : 0
            ratio: drag.active ? 0.74 : 0.88
            stiffness: drag.active ? 420 : 260
        }
        Rectangle {
            x: Math.min(lead.value, trail.value) * nav.span + 3
            width: nav.span * (1 + Math.abs(lead.value - trail.value)) - 6
            height: parent.height
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.17)
            scale: 1 + lift.value * 0.08
        }
        Repeater {
            model: nav.host.tabs
            delegate: ActionButton {
                required property int index
                required property var modelData
                x: index * nav.span
                width: nav.span
                height: rail.height
                iconName: modelData.icon
                text: modelData.name
                Accessible.selected: nav.host.page === index
                glyph: 22
                padding: 0
                verticalPadding: (height - glyph) / 2
                horizontalPadding: (width - glyph) / 2
                scale: Math.round(rail.position) === index ? 1.08 : 0.94
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                onClicked: nav.host.selectPage(index)
            }
        }
        DragHandler {
            id: drag
            target: null
            yAxis.enabled: false
            onGrabChanged: (transition, point) => {
                if (transition === PointerDevice.UngrabExclusive && nav.enabled
                        && point.position.y >= -24 && point.position.y <= rail.height + 24)
                    nav.host.selectPage(Math.max(0, Math.min(nav.host.tabs.length - 1,
                                                       Math.floor(point.position.x / nav.span))))
            }
        }
    }
}
