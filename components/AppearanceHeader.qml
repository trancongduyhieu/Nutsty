pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "."

Button {
    id: header
    required property string title
    required property string subtitle
    required property bool expanded
    required property Component preview
    property color accentColor: Theme.accent
    Layout.fillWidth: true
    implicitHeight: 76
    leftPadding: 14
    rightPadding: 16
    hoverEnabled: true
    Accessible.name: title + " · " + subtitle + " · " + (expanded
        ? I18n.tr("Thu gọn", "Collapse") : I18n.tr("Mở rộng", "Expand"))
    background: Rectangle {
        radius: 14
        color: "transparent"
        border.color: header.visualFocus ? header.accentColor : header.hovered
            ? Qt.rgba(header.accentColor.r, header.accentColor.g, header.accentColor.b, 0.55)
            : Qt.rgba(1, 1, 1, 0.16)
    }
    contentItem: RowLayout {
        spacing: 14
        Loader {
            Layout.preferredWidth: 56
            Layout.preferredHeight: 56
            sourceComponent: header.preview
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                Layout.fillWidth: true
                text: header.title
                font: AppFonts.textFont("subheading", 15, Font.DemiBold)
                color: Theme.textPrimary
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                text: header.subtitle
                font: AppFonts.textFont("global", 13)
                color: Theme.textSecondary
                elide: Text.ElideRight
            }
        }
        AppIcon {
            source: "../assets/icons/material/ms-expand_more.svg"
            iconSize: 19
            color: header.expanded || header.hovered ? header.accentColor : Theme.textPrimary
            rotation: header.expanded ? 0 : -90
            Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }
    }
}
