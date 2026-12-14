pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "."

ColumnLayout {
    id: preview
    property var tracks: []
    property bool loading: false
    property bool failed: false
    spacing: 2
    Text {
        Layout.fillWidth: true
        text: I18n.tr("Xin chào", "Hello")
        font: AppFonts.textFont("heading", 34, Font.Bold)
        color: Theme.textPrimary
        elide: Text.ElideRight
    }
    Text {
        Layout.fillWidth: true
        text: I18n.tr("Đã phát gần đây", "Recently played")
        font: AppFonts.textFont("subheading", 19, Font.DemiBold)
        color: Theme.textPrimary
        elide: Text.ElideRight
    }
    Text {
        Layout.fillWidth: true
        Layout.topMargin: 10
        visible: !preview.tracks.length
        text: preview.loading ? I18n.tr("Đang tải…", "Loading…")
            : preview.failed ? I18n.tr("Không tải được lịch sử nghe.", "Could not load listening history.")
            : I18n.tr("Bài bạn nghe sẽ hiện ở đây.", "Songs you play will appear here.")
        font: AppFonts.textFont("global", 14)
        color: Theme.textSecondary
        wrapMode: Text.Wrap
    }
    Row {
        id: covers
        visible: preview.tracks.length > 0
        Layout.topMargin: 10
        Layout.fillWidth: true
        spacing: 12
        Repeater {
            model: preview.tracks
            delegate: ColumnLayout {
                id: item
                required property var modelData
                width: Math.floor((covers.width - 2 * covers.spacing) / 3)
                spacing: 2
                RoundedImage {
                    Layout.fillWidth: true
                    Layout.preferredHeight: width
                    radius: 14
                    source: item.modelData.cover_url || ""
                    sourceSize: Qt.size(320, 320)
                    initialsText: item.modelData.title || ""
                }
                Text {
                    Layout.topMargin: 4
                    Layout.fillWidth: true
                    text: item.modelData.title || ""
                    font: AppFonts.textFont("global", 13, Font.DemiBold)
                    elide: Text.ElideRight
                    color: Theme.textPrimary
                }
                Text {
                    Layout.fillWidth: true
                    text: item.modelData.artist || ""
                    font: AppFonts.textFont("global", 12)
                    elide: Text.ElideRight
                    color: Theme.textSecondary
                }
            }
        }
    }
}
