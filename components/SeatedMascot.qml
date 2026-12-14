pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects

// Shared 420 × 915 rig. Joint positions are in the source artwork's coordinates.
Item {
    id: mascot
    property bool animate: true
    property bool neutralTone: false
    property real lift: 0
    property real texScale: 2
    readonly property bool moving: visible && animate
    readonly property real k: height / 915
    implicitHeight: 213
    implicitWidth: 420 * k

    // đung đưa: hai chân lệch nửa nhịp; nhìn chính diện nên chân đá ra trước thì cẳng ngắn lại
    // một đồng hồ chung; mỗi chuyển động một chu kỳ riêng lệch nhau nên không bao giờ lặp khớp
    property real t: 0
    FrameAnimation { running: mascot.moving; onTriggered: mascot.t += frameTime }
    readonly property real phase: t * 2 * Math.PI / 1.9
    // chân phải chậm hơn chút và trôi nhịp, không đối xứng như soi gương
    function legPhase(side) { return side === "l" ? phase : phase * 0.93 + Math.PI + 0.4 * Math.sin(t * 0.37); }
    function kick(side) { return (1 + Math.sin(legPhase(side))) / 2 * (side === "l" ? 1 : 0.85); }
    // thân: thở (co giãn dọc neo ở chỗ ngồi), ngả ngược chiều chân đá trễ một nhịp, lắc chậm, hông nhún khi đá
    readonly property real breathe: 0.015 * Math.sin(t * 2 * Math.PI / 3.6)
    readonly property real lean: amp * 1.1 * Math.sin(phase - 0.5) + 0.6 * Math.sin(t * 2 * Math.PI / 6.5)
    readonly property real bob: amp * 0.5 * Math.abs(Math.sin(phase - 0.3))
    property real amp: 1
    Behavior on amp { NumberAnimation { duration: 900; easing.type: Easing.InOutSine } }
    // lúc đung đưa lúc ngồi yên, nghỉ ngắn rồi đung tiếp, không đều như máy
    Timer {
        id: restTimer
        running: mascot.moving; repeat: true
        interval: 7000
        onTriggered: {
            var resting = mascot.amp > 0.5;
            mascot.amp = resting ? 0.15 : 1;
            interval = resting ? 1800 + Math.random() * 1800 : 6000 + Math.random() * 6000;
        }
    }

    Image { sourceSize.width: Math.ceil(width * mascot.texScale); asynchronous: true;
        source: Qt.resolvedUrl("../assets/mascot/mascot_seat_shadow.png")
        x: 46 * mascot.k; y: 515 * mascot.k
        width: 328 * mascot.k; height: 40 * mascot.k
        opacity: 0.32
        smooth: true
    }

    Item {
        anchors.fill: parent
        layer.enabled: mascot.moving || mascot.neutralTone
        layer.effect: MultiEffect {
            saturation: mascot.neutralTone ? -0.10 : 0
            shadowEnabled: mascot.moving
            shadowColor: mascot.neutralTone ? "#000000" : "#2a1608"
            shadowOpacity: 0.32
            shadowBlur: 0.45; shadowHorizontalOffset: 3; shadowVerticalOffset: 2
        }
        Repeater {
            model: [
                { side: "l", box: [70, 538, 191, 908], pivot: [79.5, 18], off: 0 },
                { side: "r", box: [191, 538, 360, 913], pivot: [70, 18], off: Math.PI }
            ]
            Image { sourceSize.width: Math.ceil(width * mascot.texScale); asynchronous: true;
                id: leg
                required property var modelData
                readonly property real kick: mascot.kick(leg.modelData.side) * (1 + 0.8 * mascot.lift)
                source: Qt.resolvedUrl("../assets/mascot/mascot_leg_" + leg.modelData.side + ".png")
                x: leg.modelData.box[0] * mascot.k; y: leg.modelData.box[1] * mascot.k
                width: (leg.modelData.box[2] - leg.modelData.box[0]) * mascot.k
                height: (leg.modelData.box[3] - leg.modelData.box[1]) * mascot.k
                smooth: true; mipmap: true
                transform: [
                    Scale {
                        origin.x: leg.modelData.pivot[0] * mascot.k; origin.y: leg.modelData.pivot[1] * mascot.k
                        yScale: 1 - 0.13 * mascot.amp * leg.kick
                        xScale: 1 + 0.04 * mascot.amp * leg.kick
                    },
                    Rotation {
                        origin.x: leg.modelData.pivot[0] * mascot.k; origin.y: leg.modelData.pivot[1] * mascot.k
                        angle: 4 * mascot.amp * Math.sin(mascot.legPhase(leg.modelData.side) + 0.6) * (leg.modelData.side === "l" ? 1 : -1)
                    }
                ]
            }
        }
        Item {
            id: mascotUpper
            width: 420 * mascot.k; height: 556 * mascot.k
            // neo ở giữa chỗ ngồi: thân ngả và thở quanh mông, đùi gần trục nên đầu gối gần như đứng yên
            transform: [
                Scale { origin.x: 210 * mascot.k; origin.y: 540 * mascot.k; yScale: 1 + mascot.breathe; xScale: 1 - mascot.breathe * 0.3 },
                Rotation { origin.x: 210 * mascot.k; origin.y: 540 * mascot.k; angle: mascot.lean },
                Translate { y: -mascot.bob }
            ]
            Image { sourceSize.width: Math.ceil(width * mascot.texScale); asynchronous: true;
                anchors.fill: parent
                source: Qt.resolvedUrl("../assets/mascot/mascot_body.png")
                smooth: true; mipmap: true
            }
        Image { sourceSize.width: Math.ceil(width * mascot.texScale); asynchronous: true;
            id: mascotLids
            source: Qt.resolvedUrl("../assets/mascot/mascot_face_closed.png")
            x: 130 * mascot.k; y: 106 * mascot.k
            width: 154 * mascot.k; height: 104 * mascot.k
            smooth: true; mipmap: true
            opacity: 0
        }
        }
    }

    // chớp mắt: phần lớn là chớp nhanh, đôi khi chớp hai lần, đôi khi nhắm mắt tận hưởng một lúc
    SequentialAnimation {
        id: blinkAnim
        property int hold: 90
        NumberAnimation { target: mascotLids; property: "opacity"; to: 1; duration: 70; easing.type: Easing.InQuad }
        PauseAnimation { duration: blinkAnim.hold }
        NumberAnimation { target: mascotLids; property: "opacity"; to: 0; duration: 150; easing.type: Easing.OutQuad }
    }
    SequentialAnimation {
        id: doubleBlink
        NumberAnimation { target: mascotLids; property: "opacity"; to: 1; duration: 60; easing.type: Easing.InQuad }
        PauseAnimation { duration: 60 }
        NumberAnimation { target: mascotLids; property: "opacity"; to: 0; duration: 110 }
        PauseAnimation { duration: 120 }
        NumberAnimation { target: mascotLids; property: "opacity"; to: 1; duration: 60; easing.type: Easing.InQuad }
        PauseAnimation { duration: 70 }
        NumberAnimation { target: mascotLids; property: "opacity"; to: 0; duration: 150; easing.type: Easing.OutQuad }
    }
    Timer {
        running: mascot.moving; repeat: true
        interval: 3200
        onTriggered: {
            var r = Math.random();
            if (r < 0.18) { blinkAnim.hold = 1300 + Math.random() * 900; blinkAnim.restart(); }
            else if (r < 0.33) doubleBlink.restart();
            else { blinkAnim.hold = 90; blinkAnim.restart(); }
            interval = 2400 + Math.random() * 3600;
        }
    }
}
