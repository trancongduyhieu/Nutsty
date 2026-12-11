import QtQuick
import QtQuick.Layouts
import "."
import "notch_search.js" as NS

// Which catalog the notch search asks. Not a floating card: TopHeaderBar grows the notch down
// under the search row and lays this inside it, so the list is part of the notch's own black
// body. Two columns while the notch is wide enough, one otherwise. Picks write ctl.source.
Item {
    id: root

    property Item ctl: null
    property color accentColor: Theme.accent
    signal picked(string id)

    readonly property int pad: 8
    readonly property int gap: 4
    readonly property int rowH: 34
    readonly property int cols: width >= 440 ? 2 : 1
    readonly property int rows: Math.ceil(NS.SOURCES.length / cols)
    readonly property real cellW: (width - 2 * pad - gap * (cols - 1)) / cols
    implicitHeight: 2 + rows * rowH + (rows - 1) * gap + pad + 2

    // eat clicks between the rows so they do not reach the dim layer underneath
    MouseArea { anchors.fill: parent }

    Grid {
        x: root.pad; y: 2
        // rows only: with a top-to-bottom flow the grid works out its columns, so the two can never
        // disagree for a frame while the width crosses the two-column breakpoint
        rowSpacing: root.gap
        columnSpacing: root.gap
        flow: Grid.TopToBottom
        rows: root.rows
        Repeater {
            model: NS.SOURCES
            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property bool selected: root.ctl && root.ctl.source === modelData.id
                width: root.cellW
                height: root.rowH
                // concentric with the notch's open bottom corners (radius 22, inset 8)
                radius: 12
                // no honey fill (a thin tint over the notch's black reads muddy): the check marks
                // the pick, a hairline frames it, hover lights the hairline
                color: "transparent"
                border.width: 1
                border.color: rowHover.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45)
                    : selected ? Qt.rgba(1, 1, 1, 0.16) : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }
                HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.picked(row.modelData.id) }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 9
                    anchors.rightMargin: 10
                    spacing: 9
                    SourceMark { source: row.modelData; size: 18 }
                    Text {
                        text: root.ctl ? root.ctl.sourceLabel(row.modelData.id) : ""
                        color: "#ffffff"
                        font.pixelSize: 13
                        font.weight: row.selected ? Font.DemiBold : Font.Medium
                    }
                    Text {
                        Layout.fillWidth: true
                        text: root.ctl && row.modelData.id !== "auto" ? root.ctl.sourceNote(row.modelData.id) : ""
                        color: "#ffffff"
                        opacity: 0.5
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                    AppIcon {
                        source: "../assets/icons/material/ms-check.svg"
                        iconSize: 15
                        color: root.accentColor
                        visible: row.selected
                    }
                }
            }
        }
    }
}
