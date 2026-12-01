import QtQuick
import QtQuick.Layouts
import "."
import "notch_search.js" as NS

// Which catalog the notch search asks: drops from the source pill. Picks write ctl.source.
Rectangle {
    id: root

    property Item ctl: null
    property color accentColor: Theme.accent
    property bool open: false
    signal picked(string id)

    width: 248
    height: col.implicitHeight + 12
    radius: 14
    color: Qt.rgba(0.06 + accentColor.r * 0.08, 0.06 + accentColor.g * 0.08, 0.08 + accentColor.b * 0.12, 0.96)
    border.width: 1
    border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.35)
    visible: opacity > 0.01
    opacity: open ? 1 : 0
    scale: open ? 1 : 0.94
    transformOrigin: Item.TopLeft
    Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.4 } }

    // eat clicks between the rows so they do not reach the dim layer underneath
    MouseArea { anchors.fill: parent }

    Column {
        id: col
        x: 6; y: 6
        width: root.width - 12
        spacing: 2
        Repeater {
            model: NS.SOURCES
            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property bool selected: root.ctl && root.ctl.source === modelData.id
                width: col.width
                height: 32
                radius: 8
                color: selected ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.26)
                       : rowHover.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.14) : "transparent"
                border.width: selected || rowHover.hovered ? 1 : 0
                border.color: selected ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45)
                                       : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25)
                HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.picked(row.modelData.id) }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8
                    SourceMark { source: row.modelData; size: 18 }
                    Text {
                        text: root.ctl ? root.ctl.sourceLabel(row.modelData.id) : ""
                        color: "#ffffff"
                        font.pixelSize: 13
                        font.weight: row.selected ? Font.DemiBold : Font.Normal
                    }
                    Text {
                        Layout.fillWidth: true
                        text: root.ctl && row.modelData.id !== "auto" ? root.ctl.sourceNote(row.modelData.id) : ""
                        color: Theme.textSecondary
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                    AppIcon {
                        source: "../assets/icons/material/ms-check.svg"
                        iconSize: 16
                        color: root.accentColor
                        visible: row.selected
                    }
                }
            }
        }
    }
}
