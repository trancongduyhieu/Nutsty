import QtQuick
import "."

// The switch of a Spotify setting card, same as the other Settings toggles: accent track when on, a hairline track when off.
// Own file, not an inline component: Quickshell hot reload cannot resolve an inline component added later.
Rectangle {
    id: sw
    property bool checked: false
    property color accentColor: Theme.accent
    signal toggled()

    width: 44
    height: 24
    radius: 12
    // off: a hairline track, not a muddy accent tint over the dark card
    color: checked ? accentColor : "transparent"
    border.width: checked ? 0 : 1
    border.color: Qt.rgba(1, 1, 1, 0.22)
    Behavior on color { ColorAnimation { duration: 150 } }

    Rectangle {
        width: 18
        height: 18
        radius: 9
        color: "#ffffff"
        anchors.verticalCenter: parent.verticalCenter
        x: sw.checked ? parent.width - width - 3 : 3
        Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -6
        cursorShape: Qt.PointingHandCursor
        onClicked: sw.toggled()
    }
}
