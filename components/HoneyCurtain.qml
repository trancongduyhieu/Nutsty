import QtQuick

// The onboarding hand-off: a honey panel with "Nutsty" in outline riding its right edge sweeps in
// from the left, covers the page, then carries on off the right. `wipe` is the panel's right edge
// in page widths: 0..1 covers, span..1+span uncovers.
Item {
    id: root
    anchors.fill: parent
    clip: true

    property real wipe: 0
    property real span: 1.45
    property string serifFamily: "Instrument Serif"

    visible: wipe > 0 && wipe < 1 + span

    Rectangle {
        x: root.width * (root.wipe - root.span)
        width: root.width * root.span
        height: root.height
        color: Theme.accentGreen
        Text {
            anchors.right: parent.right
            anchors.rightMargin: root.width * 0.04
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -root.wipe * root.height * 0.04
            text: "Nutsty"
            color: "transparent"
            style: Text.Outline
            styleColor: "#B88A48"
            font.family: root.serifFamily
            font.italic: true
            font.pixelSize: root.height * 0.62
        }
    }
}
