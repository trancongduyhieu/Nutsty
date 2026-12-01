import QtQuick
import QtQuick.Layouts
import "."

// Title + hint on the left, switch on the right (Liner's OptionToggle anatomy).
RowLayout {
    id: root

    property string title: ""
    property string hint: ""
    property string titleIcon: ""
    property bool checked: false
    property color accentColor: Theme.accent
    signal toggled()

    spacing: 12

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                Layout.fillWidth: root.titleIcon === ""
                text: root.title
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.Medium
                color: "#ffffff"
                elide: Text.ElideRight
            }

            AppIcon {
                visible: root.titleIcon !== ""
                source: root.titleIcon
                iconSize: 13
                color: root.accentColor
            }

            Item { Layout.fillWidth: root.titleIcon !== "" }
        }

        Text {
            Layout.fillWidth: true
            text: root.hint
            font.family: Theme.fontFamily
            font.pixelSize: 11
            lineHeight: 1.2
            color: Qt.rgba(1, 1, 1, 0.48)
            wrapMode: Text.Wrap
        }
    }

    SpotifySwitch {
        checked: root.checked
        accentColor: root.accentColor
        Accessible.role: Accessible.CheckBox
        Accessible.name: root.title
        Accessible.checked: root.checked
        onToggled: root.toggled()
    }
}
