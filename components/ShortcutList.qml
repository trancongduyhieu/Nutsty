import QtQuick
import "."
import "shortcuts.js" as Shortcuts

// Every shortcut from shortcuts.js, grouped, with accent keycaps. Shared by the floating
// shortcuts panel ("?") and Settings > Shortcuts. columns: 1 or 2 groups side by side.
Item {
    id: root
    property color accentColor: Theme.accent
    property int columns: 1
    property int columnGap: 28
    implicitHeight: grid.implicitHeight

    readonly property bool vi: I18n.locale === "vi"
    readonly property real columnWidth: (width - columnGap * (columns - 1)) / Math.max(1, columns)

    Grid {
        id: grid
        width: root.width
        columns: root.columns
        columnSpacing: root.columnGap
        rowSpacing: 18

        Repeater {
            model: Shortcuts.GROUPS
            delegate: Column {
                id: group
                required property var modelData
                width: root.columnWidth
                spacing: 2

                Text {
                    text: root.vi ? group.modelData.vi : group.modelData.en
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: 0.6
                    font.capitalization: Font.AllUppercase
                    color: root.accentColor
                    bottomPadding: 6
                }

                Repeater {
                    model: group.modelData.items
                    delegate: Item {
                        id: row
                        required property var modelData
                        width: group.width
                        height: Math.max(30, label.implicitHeight + 8)

                        Text {
                            id: label
                            anchors.left: parent.left
                            anchors.right: caps.left
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.vi ? row.modelData.vi : row.modelData.en
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            color: Theme.textPrimary
                            wrapMode: Text.WordWrap
                        }

                        Row {
                            id: caps
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Repeater {
                                model: row.modelData.keys
                                delegate: Row {
                                    id: combo
                                    required property var modelData
                                    required property int index
                                    spacing: 4

                                    Text {
                                        visible: combo.index > 0
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: I18n.tr("hoặc", "or")
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        color: Theme.textSecondary
                                        rightPadding: 2
                                    }

                                    Repeater {
                                        model: combo.modelData
                                        delegate: Rectangle {
                                            id: cap
                                            required property var modelData
                                            readonly property string capText: Shortcuts.capLabel(cap.modelData, root.vi)
                                            height: 22
                                            width: Math.max(22, capLabel.implicitWidth + 12)
                                            radius: 6
                                            color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.16)
                                            border.width: 1
                                            border.color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.38)

                                            Text {
                                                id: capLabel
                                                anchors.centerIn: parent
                                                text: cap.capText
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 11
                                                font.bold: true
                                                color: Qt.lighter(root.accentColor, 1.35)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
