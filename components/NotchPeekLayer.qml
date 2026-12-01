import QtQuick
import "."

// One track in the notch peek (cover, title over artist, eq glyph). NotchActivityRow stacks two
// of these to swap tracks in place: each part fades / blooms / slides from the values below.
Row {
    id: layer
    property color accentColor: Theme.accent
    property real maxTextWidth: 300
    property var info: ({})
    property real coverShow: 1     // 0..1, cover opacity and bloom
    property real textShow: 1      // 0..1, text opacity
    property real textShift: 0     // px, text slide
    property real coverFrom: 0.82  // cover scale at coverShow 0
    spacing: 10

    RoundedImage {
        width: 32; height: 32
        radius: 7
        anchors.verticalCenter: parent.verticalCenter
        source: layer.info.cover || ""
        sourceSize: Qt.size(64, 64)
        initialsText: layer.info.title || ""
        fallbackIconColor: layer.accentColor
        opacity: layer.coverShow
        scale: layer.coverFrom + (1 - layer.coverFrom) * layer.coverShow
    }

    Column {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        width: Math.min(Math.max(lTitle.implicitWidth, lArtist.implicitWidth), layer.maxTextWidth)
        opacity: layer.textShow
        transform: Translate { y: layer.textShift }

        Text {
            id: lTitle
            width: parent.width
            text: layer.info.title || ""
            color: "#ffffff"
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            id: lArtist
            width: parent.width
            visible: text !== ""
            text: layer.info.artist || ""
            color: Qt.rgba(1, 1, 1, 0.60)
            font.family: Theme.fontFamily
            font.pixelSize: 11
            elide: Text.ElideRight
        }
    }

    AppIcon {
        anchors.verticalCenter: parent.verticalCenter
        source: "../assets/icons/material/ms-graphic_eq.svg"
        iconSize: 16
        color: layer.accentColor
        opacity: layer.coverShow
    }
}
