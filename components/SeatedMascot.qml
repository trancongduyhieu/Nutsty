pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects

// Shared 420 × 915 rig. Crop coordinates use the 1024 × 1536 neutral artwork.
Item {
    id: mascot
    property bool animate: true
    property real lift: 0
    property real lowerLegScale: 1
    property real texScale: 2
    readonly property bool moving: visible && animate
    readonly property bool eyesClosed: moving && blinkAnim.running && blinkAnim.closed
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
        layer.enabled: mascot.moving && GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: MultiEffect {
            shadowEnabled: mascot.moving
            shadowColor: "#000000"
            shadowOpacity: 0.32
            shadowBlur: 0.45; shadowHorizontalOffset: 3; shadowVerticalOffset: 2
        }
        Repeater {
            model: [
                { side: "l", box: [79, 536, 210, 915], pivot: [91, 20], crop: Qt.rect(292, 923, 217, 570) },
                { side: "r", box: [210, 536, 341, 915], pivot: [40, 20], crop: Qt.rect(509, 923, 217, 570) }
            ]
            Image {
                id: leg
                sourceClipRect: leg.modelData.crop
                required property var modelData
                readonly property real kick: mascot.kick(leg.modelData.side) * (1 + 0.8 * mascot.lift)
                source: "../assets/mascot/awake.png"
                x: leg.modelData.box[0] * mascot.k; y: leg.modelData.box[1] * mascot.k
                width: (leg.modelData.box[2] - leg.modelData.box[0]) * mascot.k
                height: (leg.modelData.box[3] - leg.modelData.box[1]) * mascot.k
                smooth: true; mipmap: true
                transform: [
                    Scale {
                        origin.x: leg.modelData.pivot[0] * mascot.k; origin.y: leg.modelData.pivot[1] * mascot.k
                        yScale: mascot.lowerLegScale * (1 - 0.13 * mascot.amp * leg.kick)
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
            Image {
                anchors.fill: parent
                sourceClipRect: Qt.rect(162, 0, 694, 952)
                source: "../assets/mascot/awake.png"
                smooth: true; mipmap: true
            }
            Image {
                id: mascotLids
                source: "../assets/mascot/eyelids.svg"
                x: parent.width * (390 - 162) / 694
                y: parent.height * 230 / 952
                width: parent.width * 240 / 694
                height: parent.height * 160 / 952
                mipmap: true
                visible: mascot.eyesClosed
            }
        }
    }

    // Swap drawings on a single frame so irises never bleed through the lids.
    SequentialAnimation {
        id: blinkAnim
        property bool closed: false
        property int hold: 125
        PropertyAction { target: blinkAnim; property: "closed"; value: true }
        PauseAnimation { duration: blinkAnim.hold }
        PropertyAction { target: blinkAnim; property: "closed"; value: false }
        PauseAnimation { duration: 125 }
    }
    Timer {
        running: mascot.moving; repeat: true
        interval: 3200
        onTriggered: {
            const r = Math.random()
            blinkAnim.loops = r >= 0.18 && r < 0.33 ? 2 : 1
            blinkAnim.hold = r < 0.18 ? 1300 + Math.random() * 900 : 125
            blinkAnim.restart()
            interval = 2400 + Math.random() * 3600;
        }
    }
}
