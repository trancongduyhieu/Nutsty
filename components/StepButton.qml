import QtQuick
import QtQuick.Layouts
import "."

// Small accent-tinted square button carrying one icon (the - / + of RulerControl).
Rectangle {
    id: root

    property string iconSource: ""
    property string accessibleName: ""
    property color accentColor: Theme.accent
    signal clicked()

    Layout.preferredWidth: 36
    Layout.preferredHeight: 28
    implicitWidth: 36
    implicitHeight: 28
    radius: 6
    opacity: enabled ? 1.0 : 0.4
    color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b,
                   area.pressed ? 0.30 : (hover.hovered && enabled ? 0.22 : 0.11))
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, hover.hovered && enabled ? 0.18 : 0.07)
    scale: area.pressed ? 0.94 : 1.0
    Behavior on color { ColorAnimation { duration: 120 } }
    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

    Accessible.role: Accessible.Button
    Accessible.name: root.accessibleName

    HoverHandler { id: hover }

    AppIcon {
        anchors.centerIn: parent
        source: root.iconSource
        iconSize: 14
        color: "#ffffff"
    }

    MouseArea {
        id: area
        anchors.fill: parent
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
