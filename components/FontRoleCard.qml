pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "."

GridLayout {
    id: root
    required property string roleKey
    required property string label
    required property color accentColor
    signal importRequested()
    readonly property bool narrow: width < 452
    columns: narrow ? 2 : 4
    columnSpacing: 10
    rowSpacing: 4
    Text {
        Layout.preferredWidth: 104
        text: root.label
        font.family: "Inter"
        font.pixelSize: 14
        font.weight: Font.Medium
        color: Theme.textPrimary
    }
    FontPicker {
        Layout.fillWidth: true
        Layout.minimumWidth: 100
        roleKey: root.roleKey
        accentColor: root.accentColor
        Accessible.name: root.label
        onImportRequested: root.importRequested()
    }
    Item {
        implicitWidth: 102
        implicitHeight: 30
        Row {
            spacing: 6
            Repeater {
                model: [
                    { style: "bold", glyph: "B", vi: "Đậm", en: "Bold" },
                    { style: "italic", glyph: "i", vi: "Nghiêng", en: "Italic" },
                    { style: "light", glyph: "L", vi: "Mảnh", en: "Light" }
                ]

                delegate: Button {
                    id: chip
                    required property var modelData
                    readonly property bool active: AppFonts.styleOn(root.roleKey, modelData.style)

                    visible: AppFonts.canStyle(root.roleKey, modelData.style)
                    implicitWidth: 30
                    implicitHeight: 30
                    focusPolicy: Qt.StrongFocus
                    Accessible.checkable: true
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: I18n.tr(modelData.vi, modelData.en)
                    Accessible.checked: active
                    ToolTip.visible: hovered || visualFocus
                    ToolTip.text: Accessible.name
                    onClicked: AppFonts.toggleStyle(root.roleKey, modelData.style)

                    background: Rectangle {
                        radius: 8
                        color: chip.active ? root.accentColor : "transparent"
                        border.width: 1
                        border.color: chip.active ? root.accentColor
                                    : chip.visualFocus || chip.hovered ? Qt.rgba(1, 1, 1, 0.5)
                                    : Qt.rgba(1, 1, 1, 0.14)
                    }

                    contentItem: Text {
                        text: I18n.tr(chip.modelData.glyph, chip.modelData.glyph)
                        color: chip.active ? "#101015" : "#ffffff"
                        font.family: "Inter"
                        font.pixelSize: 15
                        font.weight: chip.modelData.style === "bold" ? Font.Bold
                                   : chip.modelData.style === "light" ? Font.Light
                                   : Font.Normal
                        font.italic: chip.modelData.style === "italic"
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }
    }
    Button {
        id: reset
        Layout.alignment: Qt.AlignRight
        implicitWidth: 30
        implicitHeight: 30
        padding: 5
        Accessible.name: I18n.tr("Đặt lại", "Reset") + " · " + root.label
        ToolTip.visible: hovered || visualFocus
        ToolTip.text: Accessible.name
        onClicked: AppFonts.resetFont(root.roleKey)
        background: Rectangle {
            color: "transparent"
            radius: 8
            border.width: reset.visualFocus ? 1 : 0
            border.color: root.accentColor
        }
        contentItem: AppIcon {
            source: "../assets/icons/view-refresh-symbolic.svg"
            color: reset.hovered || reset.visualFocus ? root.accentColor : Theme.textSecondary
        }
    }
}
