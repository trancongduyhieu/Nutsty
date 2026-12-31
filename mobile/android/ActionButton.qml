import QtQuick
import QtQuick.Controls.Basic
import "../../components" as Shared

Button {
    id: control
    required property string iconName
    property color tint: "white"
    property color fill: "transparent"
    property int glyph: 22
    implicitWidth: 48
    implicitHeight: 48
    opacity: enabled ? 1 : 0.38
    Accessible.name: text
    background: Rectangle {
        color: control.fill
        radius: 10
        border.width: control.visualFocus ? 1 : 0
        border.color: Qt.rgba(1, 1, 1, 0.65)
        scale: control.down ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: 100 } }
    }
    contentItem: Shared.AppIcon {
        source: Qt.resolvedUrl("../../assets/icons/" + control.iconName + "-symbolic.svg")
        iconSize: control.glyph
        color: control.tint
        scale: control.down ? 0.88 : 1
        Behavior on scale { NumberAnimation { duration: 100 } }
    }
    padding: (width - glyph) / 2
}
