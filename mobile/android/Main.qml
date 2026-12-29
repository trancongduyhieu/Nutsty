import QtQuick
import QtQuick.Controls.Basic
import "../../components" as Shared

Window {
    id: root
    width: 394
    height: 853
    visible: true
    color: "#0a0b0e"
    title: "Nutsty"

    readonly property var now: player.playback
    readonly property var tracks: ["Blue Hour", "Salt Air", "Last Light"]
    readonly property color accent: Shared.Theme.accent
    readonly property real topInset: player.screen.top ?? 0
    readonly property real bottomInset: player.screen.bottom ?? 0
    readonly property real textScale: Math.min(1.5, player.screen.fontScale ?? 1)
    readonly property bool ready: now.index !== undefined
    readonly property string currentTitle: now.title || tracks[0]
    readonly property string artist: now.artist || Shared.I18n.tr("Trên thiết bị", "On device")
    readonly property string cover: Qt.resolvedUrl("cover.jpg")
    property bool opened: false

    FontLoader { source: "../../assets/fonts/Inter-Regular.ttf" }
    FontLoader { source: "../../assets/fonts/Inter-SemiBold.ttf" }
    FontLoader { source: "../../assets/fonts/Inter-Bold.ttf" }
    Component.onCompleted: Shared.I18n.locale = Qt.locale().name.startsWith("en") ? "en" : "vi"

    function play(index) {
        player.command("track", index)
        opened = true
    }

    Shortcut {
        sequence: "Back"
        enabled: root.opened
        onActivated: root.opened = false
    }
    Shortcut {
        sequence: "Escape"
        enabled: root.opened
        onActivated: root.opened = false
    }
    onOpenedChanged: player.command("back", opened ? 1 : 0)

    Item {
        id: library
        anchors.fill: parent
        anchors.topMargin: root.topInset
        anchors.bottomMargin: root.bottomInset + 90
        enabled: !root.opened
        visible: sheet.progress < 1
        scale: 1 - sheet.progress * 0.055
        opacity: 1 - sheet.progress * 0.65
        transformOrigin: Item.Top

        Row {
            id: header
            x: 20
            height: 62
            width: parent.width - 40
            spacing: 12
            Image {
                width: 36
                height: 36
                anchors.verticalCenter: parent.verticalCenter
                source: "../../assets/app-icons/honey.png"
                sourceSize: Qt.size(108, 108)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: header.width - 108
                text: Shared.I18n.tr("Thư viện", "Library")
                color: "white"
                font.family: "Inter"
                font.pixelSize: 25 * root.textScale
                font.bold: true
                elide: Text.ElideRight
            }
            ActionButton {
                anchors.verticalCenter: parent.verticalCenter
                iconName: "folder-music"
                text: Shared.I18n.tr("Chọn nhạc trên máy", "Choose audio on device")
                tint: root.accent
                onClicked: player.command("pick", 0)
            }
        }

        ListView {
            id: list
            anchors.top: header.bottom
            anchors.bottom: parent.bottom
            width: parent.width
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.tracks
            header: Item {
                width: list.width
                height: artwork.height + caption.height + 36
                Shared.RoundedImage {
                    id: artwork
                    width: Math.min(parent.width - 56, 340, Math.max(144,
                        list.height - 3 * (48 + 12 * root.textScale) - caption.height - 42))
                    height: width
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 10
                    source: root.cover
                    radius: 20
                    borderColor: Qt.rgba(1, 1, 1, 0.16)
                    borderWidth: 1
                    TapHandler { onTapped: root.play(0) }
                }
                Column {
                    id: caption
                    anchors.top: artwork.bottom
                    anchors.topMargin: 13
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 2
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Shared.I18n.tr("Giờ xanh", "Blue Hour")
                        font.family: Shared.I18n.isVietnamese ? "Noto Serif" : "Instrument Serif"
                        font.pixelSize: 30 * root.textScale
                        color: "white"
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Shared.I18n.tr("Nutsty · 3 bài mẫu", "Nutsty · 3 demo tracks")
                        font.family: "Inter"
                        font.pixelSize: 14 * root.textScale
                        color: "#bfc1cb"
                    }
                }
            }
            delegate: Button {
                id: row
                required property int index
                required property string modelData
                readonly property bool current: root.now.index === index
                anchors.horizontalCenter: parent.horizontalCenter
                width: list.width - 40
                height: 48 + 12 * root.textScale
                text: modelData
                enabled: root.ready
                onClicked: root.play(index)
                background: Rectangle {
                    color: "transparent"
                    border.width: 1
                    border.color: row.current ? Qt.alpha(root.accent, 0.45) : Qt.rgba(1, 1, 1, 0.09)
                    radius: 12
                    anchors.bottomMargin: 8
                    anchors.fill: parent
                }
                contentItem: Row {
                    spacing: 14
                    Shared.AppIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        iconSize: 16
                        source: Qt.resolvedUrl("../../assets/icons/media-playback-" +
                            (row.current && root.now.playing ? "pause" : "start") + "-symbolic.svg")
                        color: row.current ? root.accent : "#bfc1cb"
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 44 - 36 * root.textScale
                        color: row.current ? root.accent : "#f7f7fa"
                        text: row.modelData
                        font.family: "Inter"
                        font.weight: Font.DemiBold
                        font.pixelSize: 16 * root.textScale
                        elide: Text.ElideRight
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "0:18"
                        color: "#bfc1cb"
                        font.family: "Inter"
                        font.pixelSize: 13 * root.textScale
                    }
                }
                leftPadding: 17
                rightPadding: 16
                bottomPadding: 8
            }
        }
    }

    PlayerSheet {
        id: sheet
        anchors.fill: parent
        host: root
    }
}
