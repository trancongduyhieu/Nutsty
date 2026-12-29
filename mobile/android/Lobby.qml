pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "../../components" as Shared

Flickable {
    id: lobby
    required property var host
    readonly property real inset: width * 0.06
    readonly property real storySize: Math.min(52, width * 0.12)
    readonly property real usableHeight: height - host.miniSpace
    readonly property bool compact: usableHeight < 540
    readonly property var people: [
        { name: Shared.I18n.tr("Bạn", "You"), ink: "#384865" },
        { name: "Linh", ink: "#80414e" }, { name: "Nam", ink: "#2c5b56" },
        { name: "An", ink: "#675184" }, { name: "Vy", ink: "#715135" }
    ]
    contentWidth: width
    contentHeight: recent.y + recent.height + 12
    bottomMargin: host.miniSpace
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    Item {
        id: header
        width: parent.width
        height: lobby.compact ? 50 : 64
        Text {
            x: lobby.inset
            anchors.verticalCenter: parent.verticalCenter
            text: "Nutsty"
            font.family: "Inter"
            font.pixelSize: Math.min(36, 31 * lobby.host.textScale)
            font.bold: true
            font.letterSpacing: -1
            color: "white"
        }
        ActionButton {
            anchors.right: parent.right
            anchors.rightMargin: lobby.inset - 4
            anchors.verticalCenter: parent.verticalCenter
            iconName: "folder-music"
            text: Shared.I18n.tr("Chọn nhạc trên máy", "Choose audio on device")
            onClicked: lobby.host.command("pick", 0)
        }
    }

    Row {
        id: stories
        anchors.top: header.bottom
        x: lobby.inset
        width: parent.width - 2 * x
        height: lobby.storySize + (lobby.compact ? 36 : 46)
        spacing: (width - lobby.people.length * lobby.storySize) / (lobby.people.length - 1)
        Repeater {
            model: lobby.people
            delegate: Item {
                id: friend
                required property int index
                required property var modelData
                width: lobby.storySize
                height: stories.height
                Rectangle {
                    width: parent.width
                    height: width
                    y: 8
                    radius: width / 2
                    color: friend.index === 0 ? "transparent" : friend.modelData.ink
                    border.color: Qt.rgba(1, 1, 1, 0.2)
                    border.width: 1
                    Rectangle {
                        visible: friend.index === 1 || friend.index === 2
                        anchors.fill: parent
                        anchors.margins: -4
                        radius: width / 2
                        color: "transparent"
                        border.width: 2
                        border.color: lobby.host.accent
                    }
                    Text {
                        anchors.centerIn: parent
                        text: friend.modelData.name[0]
                        font.family: "Inter"
                        font.bold: true
                        color: "white"
                        font.pixelSize: 19
                    }
                }
                Text {
                    y: lobby.storySize + 16
                    width: parent.width
                    text: friend.modelData.name
                    font.family: "Inter"
                    font.pixelSize: Math.min(13 * lobby.host.textScale, width / 3)
                    horizontalAlignment: Text.AlignHCenter
                    color: "white"
                }
                TapHandler { onTapped: story.openFor(friend.index) }
            }
        }
    }

    Item {
        id: room
        width: parent.width
        anchors.top: stories.bottom
        height: Math.max(lobby.compact ? 146 : 218,
                         lobby.usableHeight - stories.height - header.height - recent.height - 14)
        Image {
            anchors.fill: parent
            source: lobby.host.covers[0]
            sourceSize.width: 960
            fillMode: Image.PreserveAspectCrop
            clip: true
        }
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0.04, 0.05, 0.08, 0.33)
        }
        Column {
            x: lobby.inset
            anchors.bottom: parent.bottom
            anchors.bottomMargin: lobby.compact ? 10 : 18
            width: parent.width - 2 * x
            spacing: 6
            Row {
                visible: !lobby.compact
                spacing: -4
                Repeater {
                    model: 3
                    delegate: Rectangle {
                        required property int index
                        width: 32
                        height: width
                        radius: width / 2
                        color: lobby.people[index + 1].ink
                        border.color: "#0b0c10"
                        border.width: 2
                        Text {
                            anchors.centerIn: parent
                            text: lobby.people[parent.index + 1].name[0]
                            font.family: "Inter"
                            font.bold: true
                            font.pixelSize: 12
                            color: "white"
                        }
                    }
                }
            }
            Text {
                text: lobby.host.tracks[0]
                font.family: "Instrument Serif"
                font.pixelSize: Math.min(lobby.width * 0.14, lobby.compact ? 39 : 62)
                color: "white"
            }
            Text {
                width: parent.width
                text: Shared.I18n.tr("Linh và 2 người khác", "Linh and 2 others")
                font.family: "Inter"
                font.pixelSize: Math.min(15 * lobby.host.textScale, 20)
                color: "white"
            }
            Button {
                id: join
                text: Shared.I18n.tr("Nghe cùng", "Listen together")
                enabled: lobby.host.ready
                height: 48
                leftPadding: 18
                rightPadding: 18
                onClicked: story.openFor(1)
                background: Rectangle {
                    color: lobby.host.accent
                    radius: height / 2
                }
                contentItem: Row {
                    spacing: 10
                    Shared.AppIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        source: Qt.resolvedUrl("../../assets/icons/system-users-symbolic.svg")
                        color: "#14100a"
                        iconSize: 20
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: join.text
                        color: "#14100a"
                        font.family: "Inter"
                        font.bold: true
                        font.pixelSize: Math.min(15 * lobby.host.textScale, 19)
                    }
                }
            }
        }
    }

    Column {
        id: recent
        anchors.top: room.bottom
        anchors.topMargin: lobby.compact ? 6 : 12
        x: lobby.inset
        width: parent.width - 2 * x
        spacing: lobby.compact ? 6 : 10
        Text {
            text: Shared.I18n.tr("Nghe tiếp", "Keep listening")
            color: "white"
            font.family: "Inter"
            font.bold: true
            font.pixelSize: Math.min(22 * lobby.host.textScale, lobby.compact ? 20 : 26)
        }
        Row {
            width: parent.width
            spacing: 12
            Repeater {
                model: lobby.host.tracks
                delegate: Button {
                    id: album
                    required property int index
                    required property string modelData
                    width: (recent.width - 24) / 3
                    height: cover.height + caption.height + 8
                    enabled: lobby.host.ready
                    Accessible.name: modelData
                    background: null
                    contentItem: null
                    onClicked: lobby.host.play(index)
                    Shared.RoundedImage {
                        id: cover
                        width: parent.width
                        height: Math.min(width, lobby.usableHeight * (lobby.compact ? 0.12 : 0.14))
                        source: lobby.host.covers[album.index]
                        sourceSize: Qt.size(300, 300)
                        radius: 12
                    }
                    Text {
                        id: caption
                        y: cover.height + 8
                        width: parent.width
                        text: album.modelData
                        color: "white"
                        font.family: "Inter"
                        font.pixelSize: Math.min(14 * lobby.host.textScale, width / 5.5)
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    Dialog {
        id: story
        parent: Overlay.overlay
        modal: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        anchors.centerIn: parent
        width: Math.min(lobby.width - 32, 380)
        property int friendIndex: 0
        function openFor(index) {
            friendIndex = index
            open()
        }
        background: Rectangle {
            radius: 20
            color: "#111522"
            border.color: Qt.rgba(1, 1, 1, 0.16)
        }
        contentItem: Column {
            spacing: 14
            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                font.family: "Inter"
                font.pixelSize: 18 * lobby.host.textScale
                font.bold: true
                color: "white"
                text: story.friendIndex === 0 ? Shared.I18n.tr("Tin của bạn", "Your story")
                      : lobby.people[story.friendIndex].name
            }
            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                font.family: "Inter"
                font.pixelSize: 15 * lobby.host.textScale
                color: "#d3d6e2"
                text: story.friendIndex === 0 ? Shared.I18n.tr("Chưa có tin.", "No story yet.")
                      : story.friendIndex === 1 ? Shared.I18n.tr("Phòng mẫu · Blue Hour", "Demo room · Blue Hour")
                      : Shared.I18n.tr("Chưa có tin mới.", "No new stories.")
            }
            Button {
                id: sample
                visible: story.friendIndex === 1
                width: parent.width
                height: 48
                text: Shared.I18n.tr("Nghe thử", "Listen to sample")
                background: Rectangle {
                    color: lobby.host.accent
                    radius: 24
                }
                contentItem: Text {
                    text: sample.text
                    color: "#14100a"
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    font.family: "Inter"
                    font.bold: true
                    font.pixelSize: 15 * lobby.host.textScale
                }
                onClicked: {
                    story.close()
                    lobby.host.play(0)
                }
            }
        }
    }
}
