import QtQuick
import QtQuick.Shapes

// The onboarding's one big button: a honey slab with the label and a dark arrow well at the end.
// On hover the arrow slides out and a fresh one slides in. Return, Enter and Space press it.
Rectangle {
    id: root
    property alias text: label.text
    readonly property bool hot: area.containsMouse && root.enabled
    signal clicked()

    width: label.implicitWidth + 24 + 12 + arrowWell.width + 7
    height: 52
    radius: 14
    activeFocusOnTab: true
    opacity: enabled ? 1 : 0.42
    color: area.pressed && enabled ? "#c9974f" : (hot ? Theme.accentGreenHover : Theme.accentGreen)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.22)
    scale: area.pressed && enabled ? 0.97 : 1
    Behavior on color { ColorAnimation { duration: 160 } }
    Behavior on opacity { NumberAnimation { duration: 200 } }
    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    Keys.onReturnPressed: if (enabled) root.clicked()
    Keys.onEnterPressed: if (enabled) root.clicked()
    Keys.onSpacePressed: if (enabled) root.clicked()

    Text {
        id: label
        x: 24
        anchors.verticalCenter: parent.verticalCenter
        color: "#1A1408"
        font.family: Theme.fontFamily
        font.pixelSize: 16
        font.weight: Font.Bold
        font.letterSpacing: -0.2
    }

    // concentric well at the end: 52 - 2 * 7 = 38, radius 14 - 7 = 7
    Rectangle {
        id: arrowWell
        width: 38; height: 38; radius: 7
        anchors.right: parent.right
        anchors.rightMargin: 7
        anchors.verticalCenter: parent.verticalCenter
        color: "#1A1408"
        clip: true
        Repeater {
            model: 2
            Shape {
                width: 16; height: 12
                anchors.verticalCenter: parent.verticalCenter
                x: (arrowWell.width - width) / 2 + (root.hot ? 1 : 0) * arrowWell.width - index * arrowWell.width
                Behavior on x { NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Theme.accentGreen
                    strokeWidth: 2.2
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg { path: "M1 6 L14 6 M9 1 L14 6 L9 11" }
                }
            }
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (root.enabled) root.clicked()
    }
}
