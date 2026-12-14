import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "."

ColumnLayout {
    id: root
    property string selection: "default"
    property string customSource: ""
    property bool busy: false
    property bool failed: false
    property color accentColor: Theme.accent
    signal selected(string choice)

    readonly property bool wide: width >= 520
    readonly property string mood: selection.split("@")[0]
    readonly property string chosenTint: selection.split("@")[1] || ""
    readonly property var logos: [
        { id: "default", label: I18n.tr("Mặc định", "Default") },
        { id: "gold", label: I18n.tr("Viền vàng", "Gold") },
        { id: "mono", label: I18n.tr("Đơn sắc", "Mono") },
        { id: "pixel", label: I18n.tr("Điểm ảnh", "Pixel") },
        { id: "glass", label: I18n.tr("Kính lỏng", "Liquid glass") }
    ]
    readonly property var mascots: [
        { id: "honey", label: I18n.tr("Mật ong", "Honey") },
        { id: "midnight", label: I18n.tr("Đêm tím", "Midnight") },
        { id: "paper", label: I18n.tr("Giấy kem", "Cream") },
        { id: "sleepy", label: I18n.tr("Buồn ngủ", "Sleepy") },
        { id: "surprised", label: I18n.tr("Giật mình", "Startled") },
        { id: "laughing", label: I18n.tr("Cười lớn", "Laughing") }
    ]
    readonly property var colors: [
        { hex: "", label: I18n.tr("Màu gốc", "Original") },
        { hex: "deb06c", label: I18n.tr("Vàng mật ong", "Honey gold") },
        { hex: "f4e6d2", label: I18n.tr("Kem nhạt", "Soft cream") },
        { hex: "eaa18b", label: I18n.tr("Hồng đào", "Peach") },
        { hex: "a5c8a8", label: I18n.tr("Xanh bạc hà", "Mint") },
        { hex: "93addc", label: I18n.tr("Xanh lam", "Blue") },
        { hex: "a892c8", label: I18n.tr("Tím hoa cà", "Lilac") },
        { hex: "2c2346", label: I18n.tr("Tím đêm", "Midnight violet") }
    ]
    readonly property bool mascotSelected: mascots.some(option => option.id === mood)
    readonly property var selectedOption: logos.concat(mascots).find(option => option.id === mood) || logos[0]

    function bundledArt(choice) {
        return choice === "default" ? Qt.resolvedUrl("../assets/icons/nutsty.png")
             : Qt.resolvedUrl("../assets/app-icons/" + choice + ".png");
    }

    spacing: 12

    Text {
        text: I18n.tr("Biểu tượng ứng dụng", "App icon")
        font.family: Theme.fontFamily
        font.pixelSize: 13
        font.bold: true
        color: Theme.textPrimary
    }

    GridLayout {
        Layout.fillWidth: true
        columns: root.wide ? 2 : 1
        columnSpacing: 18
        rowSpacing: 12

        ColumnLayout {
            Layout.fillWidth: !root.wide
            Layout.preferredWidth: root.wide ? 118 : -1
            Layout.alignment: Qt.AlignTop
            spacing: 6

            Image {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: root.wide ? 96 : 72
                Layout.preferredHeight: root.wide ? 96 : 72
                sourceSize: Qt.size(192, 192)
                fillMode: Image.PreserveAspectFit
                source: root.customSource || root.bundledArt(root.mood)
                asynchronous: true
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.selectedOption.label
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.bold: true
                color: Theme.textPrimary
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.busy ? I18n.tr("Đang áp dụng…", "Applying…")
                                : I18n.tr("Đang dùng", "In use")
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: Theme.textSecondary
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 10

            IconStrip {
                Layout.fillWidth: true
                title: I18n.tr("Biểu trưng Nutsty", "Nutsty logo")
                options: root.logos
            }

            IconStrip {
                Layout.fillWidth: true
                title: I18n.tr("Linh vật", "Mascot")
                options: root.mascots
            }

            ColumnLayout {
                Layout.fillWidth: true
                visible: root.mascotSelected
                spacing: 4

                Text {
                    text: I18n.tr("Màu nền linh vật", "Mascot background")
                          + (root.chosenTint ? " · " + (root.colors.find(option => option.hex === root.chosenTint)?.label || "") : "")
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Theme.textSecondary
                }

                Flow {
                    Layout.fillWidth: true
                    Layout.preferredHeight: implicitHeight
                    spacing: 4

                    Repeater {
                        model: root.visible && root.mascotSelected ? root.colors : []

                        delegate: Button {
                            id: swatch
                            required property var modelData
                            readonly property bool original: !modelData.hex
                            readonly property bool selected: modelData.hex === root.chosenTint
                            width: original ? 62 : 32
                            height: 34
                            text: original ? modelData.label : ""
                            enabled: !root.busy
                            hoverEnabled: true
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: modelData.label
                            Accessible.checkable: true
                            Accessible.checked: selected
                            onClicked: if (!selected || root.failed)
                                root.selected(root.mood + (original ? "" : "@" + modelData.hex))

                            PickerTip {
                                visible: !swatch.original && (swatch.hovered || swatch.visualFocus)
                                text: swatch.modelData.label
                            }

                            background: Rectangle {
                                radius: 7
                                color: "transparent"
                                border.width: 1
                                border.color: swatch.visualFocus ? Theme.textPrimary : swatch.selected ? root.accentColor
                                            : swatch.hovered ? Qt.rgba(1, 1, 1, 0.35) : Qt.rgba(1, 1, 1, 0.16)
                            }

                            contentItem: Item {
                                Text {
                                    anchors.centerIn: parent
                                    visible: swatch.original
                                    text: swatch.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    color: swatch.selected ? root.accentColor : Theme.textPrimary
                                }
                                Rectangle {
                                    anchors.centerIn: parent
                                    visible: !swatch.original
                                    width: 20; height: 20
                                    radius: 4
                                    color: swatch.original ? "transparent" : "#" + swatch.modelData.hex
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, 0.14)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    component IconStrip: ColumnLayout {
        id: strip
        property string title
        property var options
        spacing: 4

        Text {
            text: strip.title
            font.family: Theme.fontFamily
            font.pixelSize: 11
            color: Theme.textSecondary
        }

        GridLayout {
            Layout.fillWidth: true
            columnSpacing: 4
            rowSpacing: 4
            columns: width >= strip.options.length * 64 + (strip.options.length - 1) * columnSpacing
                     ? strip.options.length : 3

            Repeater {
                model: root.visible ? strip.options : []

                delegate: Button {
                    id: tile
                    required property var modelData
                    readonly property bool selected: root.mood === modelData.id
                    text: modelData.label
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 61
                    padding: 2
                    enabled: !root.busy
                    hoverEnabled: true
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: text
                    Accessible.checkable: true
                    Accessible.checked: selected
                    onClicked: if (!selected || root.failed)
                        root.selected(selected ? root.selection : modelData.id)

                    PickerTip {
                        visible: tile.hovered && tileLabel.truncated
                        text: tile.text
                    }

                    background: Rectangle {
                        radius: 8
                        color: "transparent"
                        border.width: 1
                        border.color: tile.visualFocus ? Theme.textPrimary : tile.selected ? root.accentColor
                                      : tile.hovered ? Qt.rgba(1, 1, 1, 0.22) : "transparent"
                    }

                    contentItem: Column {
                        spacing: 3

                        Image {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 36; height: 36
                            sourceSize: Qt.size(72, 72)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            source: tile.selected && root.customSource ? root.customSource : root.bundledArt(tile.modelData.id)
                        }

                        Text {
                            id: tileLabel
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: tile.text
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            color: tile.selected ? root.accentColor : Theme.textPrimary
                        }
                    }
                }
            }
        }
    }

    component PickerTip: ToolTip {
        id: tip
        delay: 420
        padding: 7
        contentItem: Text {
            text: tip.text
            font.family: Theme.fontFamily
            font.pixelSize: 11
            color: Theme.textPrimary
        }
        background: Rectangle {
            radius: 6
            color: Qt.rgba(0.06 + root.accentColor.r * 0.08, 0.06 + root.accentColor.g * 0.08,
                           0.08 + root.accentColor.b * 0.12, 0.96)
            border.color: Qt.rgba(1, 1, 1, 0.16)
        }
    }

    Text {
        visible: root.failed
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: I18n.tr("Chưa lưu được biểu tượng. Hãy thử lại.", "Couldn't save the icon. Try again.")
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: "#fda4af"
    }
}
