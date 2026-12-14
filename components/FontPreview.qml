pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "."

GridLayout {
    id: preview
    property var tracks: []
    property bool loading: false
    property bool failed: false
    required property color accentColor
    columns: width >= 450 ? 2 : 1
    columnSpacing: 20
    rowSpacing: 8
    ColumnLayout {
        Layout.preferredWidth: preview.columns === 2 ? 180 : -1
        Layout.fillWidth: preview.columns === 1
        Layout.minimumWidth: 0
        spacing: 4
        Text {
            Layout.fillWidth: true
            text: I18n.tr("Xin chào", "Hello")
            font: AppFonts.textFont("heading", 32, Font.Bold)
            color: preview.accentColor
            elide: Text.ElideRight
        }
        Text {
            Layout.fillWidth: true
            text: I18n.tr("Đã phát gần đây", "Recently played")
            font: AppFonts.textFont("subheading", 17, Font.DemiBold)
            color: Theme.textPrimary
            elide: Text.ElideRight
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 260
        spacing: 8
        Text {
            Layout.fillWidth: true
            visible: !preview.tracks.length
            text: preview.loading ? I18n.tr("Đang tải…", "Loading…")
                : preview.failed ? I18n.tr("Không tải được lịch sử nghe.", "Could not load listening history.")
                : I18n.tr("Bài bạn nghe sẽ hiện ở đây.", "Songs you play will appear here.")
            font: AppFonts.textFont("global", 13)
            color: Theme.textSecondary
            wrapMode: Text.Wrap
        }
        Repeater {
            model: preview.tracks
            delegate: RowLayout {
                id: song
                required property var modelData
                Layout.fillWidth: true
                spacing: 10
                RoundedImage {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    radius: 8
                    source: song.modelData.cover_url || ""
                    sourceSize: Qt.size(96, 96)
                    initialsText: song.modelData.title || ""
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        Layout.fillWidth: true
                        text: song.modelData.title || ""
                        textFormat: Text.PlainText
                        font: AppFonts.textFont("global", 14, Font.DemiBold)
                        elide: Text.ElideRight
                        color: Theme.textPrimary
                    }
                    Text {
                        Layout.fillWidth: true
                        text: song.modelData.artist || ""
                        textFormat: Text.PlainText
                        font: AppFonts.textFont("global", 12)
                        elide: Text.ElideRight
                        color: Theme.textSecondary
                    }
                }
            }
        }
    }
}
