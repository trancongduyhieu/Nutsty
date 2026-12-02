import QtQuick
import "."

// A friend's new song or note under the notch's row (friend_peek.js, "friend" activity): the cover,
// who and what in two lines, and one quiet action. The friend's face is not drawn here: TopHeaderBar
// flies it from behind your avatar onto faceTarget (the cover's corner, or the slot for a note).
// Laid out at its final width; the notch's clip uncovers it as it grows, so nothing reflows.
Item {
    id: root

    property var info: ({})
    property color accentColor: Theme.accent
    property real show: 1           // words, cover and button (0..1)
    property real coverShow: show   // an outgoing peek keeps its cover solid under the incoming one
    property real textShift: 0
    // the action takes clicks only once the face has landed, so it cannot slide under a pointer
    // that was on its way to an icon above
    property bool armed: true
    readonly property Item faceTarget: faceSpot
    signal action(string actionId)

    readonly property bool isNote: info.kind === "note"
    readonly property bool hasCover: !isNote && !!info.cover

    implicitHeight: 58
    readonly property int pad: 14

    // the cover (song), or an empty slot the face fills (note)
    Item {
        id: art
        x: root.pad
        width: 40; height: 40
        anchors.verticalCenter: parent.verticalCenter
        RoundedImage {
            anchors.fill: parent
            radius: 8
            visible: root.hasCover
            source: root.hasCover ? root.info.cover : ""
            sourceSize: Qt.size(80, 80)
            opacity: root.coverShow
            scale: 0.92 + 0.08 * root.coverShow
            placeholderColor: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.2)
        }
        // where the face lands: on the cover's corner, or in the middle of the slot
        Item {
            id: faceSpot
            width: root.isNote ? 36 : 22; height: width
            x: root.isNote ? (art.width - width) / 2 : art.width - 6 - width / 2
            y: root.isNote ? (art.height - height) / 2 : art.height - 6 - height / 2
        }
    }

    Column {
        x: art.x + art.width + 11
        width: btn.x - x - 10
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: root.textShift
        opacity: root.show
        spacing: 2
        Text {
            width: parent.width
            elide: Text.ElideRight
            text: root.info.who || ""
            color: "#ffffff"
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
        Text {
            width: parent.width
            elide: Text.ElideRight
            textFormat: Text.StyledText
            readonly property string esc: (root.isNote ? root.info.note : root.info.title || "")
                .replace(/&/g, "&amp;").replace(/</g, "&lt;")
            readonly property string by: (root.info.artist || "").replace(/&/g, "&amp;").replace(/</g, "&lt;")
            text: root.isNote
                ? "<i>“" + esc + "”</i>"
                : I18n.tr("đang nghe ", "listening to ") + "<font color='#ffffff'>" + esc + "</font>" + (by ? " · " + by : "")
            color: Qt.rgba(1, 1, 1, 0.68)
            font.family: Theme.fontFamily
            font.pixelSize: 12
        }
    }

    // No capsule: icon and words sit on the notch's black like its other controls; a soft tint
    // comes up only under the pointer.
    Rectangle {
        id: btn
        x: root.width - root.pad + 4 - width
        anchors.verticalCenter: parent.verticalCenter
        width: btnRow.implicitWidth + 20
        height: 30
        radius: 15
        opacity: root.show
        color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, btnMouse.containsMouse && root.armed ? 0.14 : 0)
        Behavior on color { ColorAnimation { duration: 120 } }
        scale: btnMouse.pressed && root.armed ? 0.95 : 1
        Behavior on scale { NumberAnimation { duration: 100 } }
        Accessible.role: Accessible.Button
        Accessible.name: btnLabel.text
        Row {
            id: btnRow
            anchors.centerIn: parent
            spacing: 6
            AppIcon {
                anchors.verticalCenter: parent.verticalCenter
                source: "../assets/icons/" + (root.isNote ? "chat-message-new-symbolic.svg" : "system-users-symbolic.svg")
                color: root.accentColor
                iconSize: 14
            }
            Text {
                id: btnLabel
                anchors.verticalCenter: parent.verticalCenter
                text: root.isNote ? I18n.tr("Xem", "View") : I18n.tr("Nghe cùng", "Listen along")
                color: root.accentColor
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
        }
        MouseArea {
            id: btnMouse
            // a little past the tint on every side, so a near miss still lands on the action
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: root.armed ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: if (root.armed) root.action(root.isNote ? "view" : "listen")
        }
    }
}
