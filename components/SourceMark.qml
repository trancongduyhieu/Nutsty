import QtQuick
import "."

// A music source's mark in the notch search (notch_search.js SOURCES): the source's own app
// icon, or for Auto / the library a glyph on the source's color dot.
Item {
    id: root
    property var source: null
    property int size: 16
    width: size; height: size

    readonly property string logo: source && source.logo ? source.logo : ""

    Image {
        anchors.fill: parent
        visible: root.logo !== ""
        source: root.logo ? "../assets/icons/" + root.logo : ""
        sourceSize: Qt.size(root.size * 3, root.size * 3)
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        asynchronous: false
    }
    Rectangle {
        anchors.fill: parent
        visible: root.logo === ""
        radius: width / 2
        color: root.source ? root.source.color : Theme.accent
        AppIcon {
            anchors.centerIn: parent
            source: root.source && root.source.glyph ? "../assets/icons/" + root.source.glyph : ""
            iconSize: Math.round(root.size * 0.66)
            color: "#ffffff"
        }
    }
}
