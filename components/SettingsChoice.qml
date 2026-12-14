pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "."

ComboBox {
    id: picker
    required property color accentColor
    required property var options
    required property var selectedKey
    required property string title
    signal picked(var key)
    Accessible.name: title
    model: options.map(option => option.label)
    currentIndex: options.findIndex(option => option.key === selectedKey)
    onActivated: index => {
        const option = options[index]
        if (option && option.key !== selectedKey) picked(option.key)
    }
    onVisibleChanged: if (!visible) popup.close()
    leftPadding: 11
    rightPadding: 32
    implicitHeight: 36
    implicitWidth: 180
    background: Rectangle {
        radius: 9
        color: "transparent"
        border.color: picker.visualFocus || picker.hovered || picker.down ? picker.accentColor : Qt.rgba(1,1,1,0.32)
    }
    indicator: AppIcon {
        x: picker.width - width - 9
        y: (picker.height - height) / 2
        source: "../assets/icons/material/ms-expand_more.svg"
        color: picker.down ? picker.accentColor : Theme.textPrimary
        rotation: picker.down ? 180 : 0
    }
    contentItem: Text {
        text: picker.displayText
        font.family: Theme.fontFamily
        font.pixelSize: 14
        verticalAlignment: Text.AlignVCenter
        color: Theme.textPrimary
        elide: Text.ElideRight
    }
    delegate: ItemDelegate {
        id: entry
        required property int index
        required property string modelData
        readonly property bool chosen: index === picker.currentIndex
        width: ListView.view.width
        height: 34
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
            font.family: Theme.fontFamily
            font.pixelSize: 14
            verticalAlignment: Text.AlignVCenter
            color: entry.chosen ? picker.accentColor : Theme.textPrimary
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
        width: Math.max(208, picker.width)
        x: picker.width - width
        padding: 5
        margins: 8
        implicitHeight: Math.min(316, list.contentHeight + 10)
        background: Rectangle {
            radius: 12
            color: "#11131b"
            border.color: Qt.rgba(1,1,1,0.32)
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
