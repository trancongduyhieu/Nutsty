import QtQuick
import QtQuick.Layouts
import "."

// One group heading in the library timeline ("Hôm nay", "Tháng 11", "B", an artist name).
// The same item pins to the top of the list in compact form while that group is scrolling past.
Item {
    id: header

    property var group: null            // { vi, en, count }
    property color accentColor: Theme.accent
    property bool compact: false
    signal playRequested()

    readonly property string label: group ? I18n.tr(group.vi, group.en) : ""
    // Instrument Serif has no Vietnamese diacritics: those labels fall back to Noto Serif (DESIGN.md)
    readonly property bool hasVietnamese: /[àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ]/i.test(label)

    implicitHeight: compact ? 44 : 58
    HoverHandler { id: headerHover }

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: divider.top
        anchors.bottomMargin: header.compact ? 8 : 10
        anchors.leftMargin: 4
        spacing: 14

        Text {
            id: labelText
            Layout.maximumWidth: header.width * 0.6
            text: header.label
            elide: Text.ElideRight
            font.family: header.hasVietnamese ? "Noto Serif" : "Instrument Serif"
            font.pixelSize: header.hasVietnamese ? (header.compact ? 19 : 28) : (header.compact ? 24 : 38)
            font.weight: Font.Normal
            color: Theme.textPrimary
            Layout.alignment: Qt.AlignBaseline
        }
        Text {
            text: header.group ? (header.group.count + I18n.tr(" bài", header.group.count === 1 ? " song" : " songs")) : ""
            font.family: Theme.fontFamily
            font.pixelSize: 12
            color: Qt.rgba(1, 1, 1, 0.5)
            Layout.alignment: Qt.AlignBaseline
        }
        Item { Layout.fillWidth: true }

        // Text button: accent label, hairline only on hover
        Rectangle {
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: playRow.implicitWidth + 20
            implicitHeight: 30
            radius: 8
            // One quiet action per group: it shows when the pointer is on the heading
            opacity: headerHover.hovered ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 140 } }
            enabled: headerHover.hovered
            color: "transparent"
            border.width: 1
            border.color: playHover.hovered ? Qt.rgba(header.accentColor.r, header.accentColor.g, header.accentColor.b, 0.45) : "transparent"
            Behavior on border.color { ColorAnimation { duration: 140 } }
            Accessible.role: Accessible.Button
            Accessible.name: playText.text
            Row {
                id: playRow
                anchors.centerIn: parent
                spacing: 6
                AppIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    source: "../assets/icons/media-playback-start-symbolic.svg"
                    iconSize: 12
                    color: header.accentColor
                }
                Text {
                    id: playText
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.tr("Phát nhóm này", "Play group")
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: header.accentColor
                }
            }
            HoverHandler { id: playHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: header.playRequested() }
        }
    }

    Rectangle {
        id: divider
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Qt.rgba(1, 1, 1, 0.08)
    }
}
