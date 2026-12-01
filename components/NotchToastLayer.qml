import QtQuick
import "."
import "notification_kinds.js" as Kinds

// One toast in the notch (kind badge + message, two lines at most). NotchActivityRow stacks two
// of these to swap one message for the next in place: each part fades / blooms / slides from the
// values below, like NotchPeekLayer does for tracks.
Row {
    id: layer
    property color accentColor: Theme.accent
    property real maxWidth: 440
    property var info: ({})
    property real badgeShow: 1     // 0..1, badge opacity and bloom
    property real textShow: 1      // 0..1, message opacity
    property real textShift: 0     // px, message slide
    property real badgeFrom: 0.6   // badge scale at badgeShow 0
    readonly property bool isError: Kinds.isError(info.kind)
    readonly property color tone: isError ? Qt.rgba(244 / 255, 63 / 255, 94 / 255, 1) : accentColor
    readonly property alias label: label
    spacing: 10

    Rectangle {
        width: 26; height: 26; radius: 13
        anchors.verticalCenter: parent.verticalCenter
        color: Qt.rgba(layer.tone.r, layer.tone.g, layer.tone.b, 0.22)
        opacity: layer.badgeShow
        scale: layer.badgeFrom + (1 - layer.badgeFrom) * layer.badgeShow
        AppIcon {
            anchors.centerIn: parent
            source: Kinds.icon(layer.info.kind)
            iconSize: 14
            color: Qt.lighter(layer.tone, 1.3)
        }
    }

    Text {
        id: label
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, layer.maxWidth - 24 - 36)
        text: layer.info.message || ""
        color: "#ffffff"
        font.family: Theme.fontFamily
        font.pixelSize: 13
        font.weight: Font.Medium
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        opacity: layer.textShow
        transform: Translate { y: layer.textShift }
    }
}
