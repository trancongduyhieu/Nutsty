pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "../../components" as Shared

Item {
    id: view
    required property var host
    required property bool searching
    property bool inQueue: false
    readonly property var indices: {
        if (inQueue && host.local) return [-1]
        const query = searching ? search.text.trim().toLowerCase() : ""
        return host.tracks.map((title, index) => index).filter(index =>
            host.tracks[index].toLowerCase().includes(query) || "nutsty".includes(query))
    }

    Item {
        id: listHeader
        visible: !view.inQueue
        width: parent.width
        height: visible ? 70 : 0
        Text {
            x: 22
            anchors.verticalCenter: parent.verticalCenter
            visible: !view.searching
            color: "white"
            font.family: "Inter"
            font.bold: true
            font.pixelSize: 26 * view.host.textScale
            text: Shared.I18n.tr("Thư viện", "Library")
        }
        ActionButton {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            visible: !view.searching
            iconName: "folder-music"
            text: Shared.I18n.tr("Chọn nhạc trên máy", "Choose audio on device")
            onClicked: view.host.command("pick", 0)
        }
        TextField {
            id: search
            visible: view.searching
            anchors.centerIn: parent
            width: parent.width - 36
            height: 50
            color: "white"
            font.family: "Inter"
            font.pixelSize: 16 * view.host.textScale
            placeholderText: Shared.I18n.tr("Tìm trong bài mẫu", "Search demo tracks")
            placeholderTextColor: "#bfc4d5"
            background: Rectangle {
                color: "transparent"
                radius: 24
                border.color: search.activeFocus ? view.host.accent : Qt.rgba(1, 1, 1, 0.24)
            }
            onAccepted: focus = false
        }
    }

    ListView {
        id: list
        anchors.top: listHeader.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        model: view.indices
        bottomMargin: view.inQueue ? 0 : view.host.miniSpace
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        delegate: Button {
            id: row
            required property int modelData
            readonly property bool current: view.host.now.index === modelData
            width: list.width
            height: Math.max(70, 34 + 28 * view.host.textScale)
            enabled: view.host.ready
            text: modelData < 0 ? view.host.currentTitle : view.host.tracks[modelData]
            background: null
            onClicked: {
                view.host.queueOpen = false
                if (current && view.inQueue) view.host.command("toggle", 0)
                else view.host.play(modelData)
            }
            contentItem: Row {
                spacing: 14
                Shared.RoundedImage {
                    width: 48
                    height: 48
                    anchors.verticalCenter: parent.verticalCenter
                    source: row.modelData < 0 ? "" : view.host.covers[row.modelData]
                    sourceSize: Qt.size(160, 160)
                    radius: 10
                    fallbackIcon: Qt.resolvedUrl("../../assets/icons/audio-only-symbolic.svg")
                }
                Column {
                    width: parent.width - 104
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    Text {
                        width: parent.width
                        text: row.text
                        elide: Text.ElideRight
                        color: row.current ? view.host.accent : "white"
                        font.family: "Inter"
                        font.weight: Font.DemiBold
                        font.pixelSize: 16 * view.host.textScale
                    }
                    Text {
                        width: parent.width
                        text: row.modelData < 0 ? view.host.artist : "Nutsty"
                        elide: Text.ElideRight
                        color: "#d3d6e2"
                        font.family: "Inter"
                        font.pixelSize: 13 * view.host.textScale
                    }
                }
                Shared.AppIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    source: Qt.resolvedUrl("../../assets/icons/media-playback-" +
                        (row.current && view.host.now.playing ? "pause" : "start") + "-symbolic.svg")
                    color: row.current ? view.host.accent : "white"
                    iconSize: 18
                }
            }
            leftPadding: 18
            rightPadding: 18
        }
    }
    Text {
        visible: list.count === 0
        anchors.centerIn: list
        width: parent.width - 40
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        color: "#d3d6e2"
        font.family: "Inter"
        font.pixelSize: 15 * view.host.textScale
        text: Shared.I18n.tr("Không tìm thấy bài hát", "No tracks found")
    }
}
