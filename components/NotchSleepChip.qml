import QtQuick
import QtQuick.Controls
import "."
import "notch_status_logic.js" as Status

// The sleep timer (#15), the way a timer sits in the Dynamic Island: a timer glyph and the time left
// in the cover's colour, nothing else. Over the last minute it breathes slowly, dozing off (none in
// Lite mode).
Item {
    id: chip
    property int remaining: 0          // seconds left
    property real total: 0             // the timer's length, or the song's for "end of track"
    property bool endOfTrack: false
    property color accentColor: Theme.accent
    property bool liteMode: false
    property bool bare: false          // the owner draws the capsule (the bubble beside the notch)
    readonly property bool hovered: hover.hovered
    readonly property real drowsy: Status.drowsy(remaining, total)
    readonly property color tone: Qt.lighter(accentColor, 1.3)
    signal clicked()

    implicitWidth: row.implicitWidth + 20
    implicitHeight: 28
    Accessible.role: Accessible.Button
    Accessible.name: tip.text

    Rectangle {
        visible: !chip.bare
        anchors.fill: parent
        radius: height / 2
        color: Qt.rgba(0, 0, 0, 0.62)
    }
    HoverHandler { id: hover }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 5
        opacity: 1 - 0.45 * chip.drowsy * breath.v
        AppIcon {
            anchors.verticalCenter: parent.verticalCenter
            source: "../assets/icons/sleep-timer-symbolic.svg"
            iconSize: 13
            color: chip.tone
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Status.countdown(chip.remaining)
            color: chip.tone
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
    }

    // 0..1..0 over 4 s, only while dozing
    QtObject { id: breath; property real v: 0 }
    SequentialAnimation {
        running: chip.drowsy > 0 && !chip.liteMode && chip.visible
        loops: Animation.Infinite
        onRunningChanged: if (!running) breath.v = 0
        NumberAnimation { target: breath; property: "v"; from: 0; to: 1; duration: 2000; easing.type: Easing.InOutSine }
        NumberAnimation { target: breath; property: "v"; from: 1; to: 0; duration: 2000; easing.type: Easing.InOutSine }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: chip.clicked()
    }
    ToolTip {
        id: tip
        visible: hover.hovered
        delay: 500
        text: chip.endOfTrack
            ? I18n.tr("Hẹn giờ ngủ: nhạc dừng khi hết bài này", "Sleep timer: music stops when this song ends")
            : I18n.tr("Hẹn giờ ngủ: nhạc dừng sau ", "Sleep timer: music stops in ") + Status.countdown(chip.remaining)
    }
}
