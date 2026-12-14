pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "."

ComboBox {
    id: picker
    required property string roleKey
    required property color accentColor
    signal importRequested()
    readonly property var faces: (roleKey === "global" ? [] : [""]).concat(AppFonts.builtins, AppFonts.files)
    readonly property string follow: I18n.tr("Theo phông chung", "Use global font")
    readonly property string addLabel: I18n.tr("Nhập phông…", "Import font…")
    function faceLabel(face) {
        if (!face) return follow;
        return AppFonts.builtins.includes(face) ? face : AppFonts.loaded[face] || I18n.tr("Không khả dụng", "Unavailable");
    }
    model: faces.map(face => faceLabel(face)).concat([addLabel])
    currentIndex: faces.indexOf(AppFonts.selected(roleKey))
    displayText: AppFonts.selected(roleKey) ? faceLabel(AppFonts.selected(roleKey)) : follow
    onActivated: index => {
        if (index === faces.length) {
            currentIndex = Qt.binding(() => faces.indexOf(AppFonts.selected(roleKey)));
            importRequested();
        } else AppFonts.choose(roleKey, faces[index]);
    }
    leftPadding: 11
    rightPadding: 32
    implicitHeight: 36
    implicitWidth: 175
    background: Rectangle {
        radius: 9
        color: "transparent"
        border.color: picker.visualFocus || picker.hovered || picker.down ? picker.accentColor : Qt.rgba(1,1,1,0.18)
    }
    indicator: AppIcon {
        x: picker.width - width - 9
        y: (picker.height - height) / 2
        source: "../assets/icons/material/ms-expand_more.svg"
        color: picker.down ? picker.accentColor : Theme.textSecondary
        rotation: picker.down ? 180 : 0
    }
    contentItem: Text {
        text: picker.displayText
        font.family: AppFonts.familyFor(picker.roleKey)
        font.pixelSize: 14
        verticalAlignment: Text.AlignVCenter
        color: Theme.textPrimary
        elide: Text.ElideRight
    }
    delegate: ItemDelegate {
        id: entry
        required property int index
        required property string modelData
        readonly property bool add: index === picker.faces.length
        readonly property bool chosen: index === picker.currentIndex
        width: ListView.view.width
        height: 34
        enabled: add || !AppFonts.files.includes(picker.faces[index]) || !!AppFonts.loaded[picker.faces[index]]
        highlighted: picker.highlightedIndex === index
        background: Rectangle {
            radius: 7
            color: entry.highlighted ? Qt.rgba(picker.accentColor.r,picker.accentColor.g,picker.accentColor.b,0.14) : "transparent"
        }
        contentItem: Text {
            leftPadding: 4
            rightPadding: 18
            text: entry.modelData
            elide: Text.ElideRight
            font.family: entry.add || !picker.faces[entry.index] ? "Inter" : entry.modelData
            font.pixelSize: 14
            verticalAlignment: Text.AlignVCenter
            color: entry.chosen || entry.add ? picker.accentColor : Theme.textPrimary
            AppIcon {
                visible: entry.chosen
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                source: "../assets/icons/material/ms-check.svg"
                color: picker.accentColor
            }
        }
    }
    popup: Popup {
        y: picker.height + 3
        width: picker.width
        padding: 5
        margins: 8
        implicitHeight: Math.min(316, list.contentHeight + 10)
        background: Rectangle {
            radius: 12
            color: "#11131b"
            border.color: Qt.rgba(1,1,1,0.18)
        }
        contentItem: ListView {
            id: list
            clip: true
            model: picker.delegateModel
            currentIndex: picker.highlightedIndex
            highlightMoveDuration: 0
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
        }
    }
}
