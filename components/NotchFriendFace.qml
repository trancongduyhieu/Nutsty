import QtQuick
import "."

// A friend's face on its way between your avatar and their peek in the notch (TopHeaderBar owns the
// clock and the two ends: fpPerch, fpLand, fpLandSize, fpSquash, liteMode, fpArc).
Item {
    id: ff
    property var host: null
    property bool shown: true
    property var peek: null
    property real travel: 0      // 0 behind your avatar, 1 landed
    property real fade: 1
    property bool landed: false
    readonly property point pos: host.liteMode ? host.fpLand : host.fpArc(travel, host.fpPerch, host.fpLand)
    readonly property real size: host.liteMode ? host.fpLandSize : 20 + (host.fpLandSize - 20) * travel
    visible: shown && peek !== null && opacity > 0.001
    width: size; height: size
    x: pos.x - size / 2
    y: pos.y - size / 2
    // behind your avatar near the perch, over the peek once it is out
    z: travel < 0.3 ? -0.5 : 30
    opacity: (host.liteMode ? travel : Math.min(1, travel * 4)) * fade
    transform: Scale {
        origin.x: ff.width / 2; origin.y: ff.height
        xScale: 1 + 0.16 * (ff.landed ? host.fpSquash : 0)
        yScale: 1 - 0.18 * (ff.landed ? host.fpSquash : 0)
    }
    Rectangle { anchors.fill: parent; radius: width / 2; color: Qt.rgba(0.03, 0.03, 0.05, 1) }
    RoundedImage {
        anchors.centerIn: parent
        width: parent.width - 4; height: width; radius: width / 2
        source: ff.peek ? (ff.peek.face || "") : ""
        initialsText: ff.peek && ff.peek.who ? ff.peek.who.charAt(0).toUpperCase() : ""
        placeholderColor: Qt.darker(host.accentColor, 2.4)
        sourceSize: Qt.size(72, 72)
        borderWidth: 1
        borderColor: host.accentColor
    }
    // online, on a song's face once it is out
    Rectangle {
        visible: !!(ff.peek && ff.peek.kind === "song")
        width: 8; height: 8; radius: 4
        x: parent.width - 7; y: -1
        color: "#3ddc84"
        border.color: Qt.rgba(0.03, 0.03, 0.05, 1); border.width: 2
        opacity: ff.travel
    }
}
