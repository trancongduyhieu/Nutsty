pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "."

Rectangle {
    id: root

    required property string roleKey
    required property string label

    property bool compact: false
    property color accentColor: Theme.accent
    signal choose()

    implicitHeight: cardCol.implicitHeight + (compact ? 20 : 28)
    radius: 20
    color: "#101015"
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.1)

    ColumnLayout {
        id: cardCol
        anchors.fill: parent
        anchors.margins: root.compact ? 10 : 14
        spacing: root.compact ? 5 : 9

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: root.label
                color: "#ffffff"
                font: AppFonts.textFont("global", 16, Font.Bold)
                elide: Text.ElideRight
            }

            Button {
                id: resetBtn
                padding: 2
                implicitWidth: 26
                implicitHeight: 26
                focusPolicy: Qt.StrongFocus
                Accessible.name: I18n.tr("Đặt lại phông chữ", "Reset font")
                onClicked: AppFonts.resetFont(root.roleKey)

                background: Rectangle {
                    radius: 8
                    color: resetBtn.pressed ? Qt.rgba(1, 1, 1, 0.14)
                         : resetBtn.hovered ? Qt.rgba(1, 1, 1, 0.08)
                         : "transparent"
                    border.width: resetBtn.activeFocus ? 1 : 0
                    border.color: Qt.rgba(1, 1, 1, 0.45)
                }

                contentItem: AppIcon {
                    source: "../assets/icons/view-refresh-symbolic.svg"
                    iconSize: 16
                    color: "#ffffff"
                }
            }
        }

        Button {
            id: chooseBtn
            leftPadding: 12
            rightPadding: 10
            Layout.fillWidth: true
            implicitHeight: root.compact ? 36 : 38
            focusPolicy: Qt.StrongFocus
            Accessible.name: I18n.tr("Chọn phông chữ", "Choose font")
            onClicked: root.choose()

            background: Rectangle {
                radius: 10
                color: chooseBtn.pressed ? Qt.rgba(1, 1, 1, 0.08)
                     : chooseBtn.hovered ? Qt.rgba(1, 1, 1, 0.04)
                     : "transparent"
                border.width: 1
                border.color: chooseBtn.activeFocus ? Qt.rgba(1, 1, 1, 0.5) : Qt.rgba(1, 1, 1, 0.14)
            }

            contentItem: RowLayout {
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: AppFonts.fontLabel(root.roleKey)
                    color: "#ffffff"
                    font: AppFonts.textFont(root.roleKey, 15)
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                }

                AppIcon {
                    source: "../assets/icons/material/ms-expand_more.svg"
                    iconSize: 18
                    color: Qt.rgba(1, 1, 1, 0.7)
                }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignLeft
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
                    implicitWidth: 32
                    implicitHeight: 32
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
                                    : chip.activeFocus ? Qt.rgba(1, 1, 1, 0.5)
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
}
