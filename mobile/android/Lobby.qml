pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Controls.Basic
import "../../components" as Shared

Item {
    id: lobby
    required property var host
    readonly property real inset: Math.min(24, width * 0.055)
    readonly property real storySize: Math.min(68, (width - 2 * inset - 48) / 5)
    readonly property real zoom: Math.min(1.3, host.textScale)
    readonly property bool collapsed: feed.contentY >= 70
    readonly property real glow: Math.max(0, 1 - feed.contentY / 140)
    readonly property var people: [Shared.I18n.tr("Bạn", "You"), "Linh", "Nam", "An", "Vy"]

    component LabelText: Text {
        color: "white"
        font.family: "Inter"
        font.pixelSize: 15 * lobby.zoom
        elide: Text.ElideRight
    }
    component Heading: LabelText {
        color: Qt.rgba(1, 1, 1, 0.69)
        font.bold: true
        font.pixelSize: 18 * lobby.zoom
    }
    component Song: Item {
        id: song
        required property int track
        property bool room: false
        width: feedBody.width
        height: Math.max(58, 46 * lobby.zoom)
        Accessible.role: Accessible.Button
        Accessible.name: room ? Shared.I18n.tr("Nghe cùng", "Listen together") : lobby.host.tracks[track]
        Accessible.onPressAction: lobby.host.play(track)
        opacity: tap.pressed ? 0.65 : 1
        Shared.RoundedImage {
            id: art
            anchors.verticalCenter: parent.verticalCenter
            width: song.room ? 56 : 46
            height: width
            radius: 9
            source: lobby.host.covers[song.track]
            sourceSize: Qt.size(160, 160)
        }
        Column {
            x: art.width + 12
            width: parent.width - x - 38
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            LabelText {
                width: parent.width
                font.bold: true
                text: song.room ? Shared.I18n.tr("Nghe cùng", "Listen together")
                                         : lobby.host.tracks[song.track]
            }
            LabelText {
                width: parent.width
                text: song.room ? Shared.I18n.tr("Linh và 2 bạn · Blue Hour", "Linh and 2 friends · Blue Hour") : "Nutsty"
                font.pixelSize: 13 * lobby.zoom
                color: Qt.rgba(1, 1, 1, 0.55)
            }
        }
        Shared.AppIcon {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            source: song.room ? Qt.resolvedUrl("../../assets/icons/audio-volume-high-symbolic.svg")
                                : Qt.resolvedUrl("../../assets/icons/media-playback-start-symbolic.svg")
            iconSize: 18
            color: song.room ? lobby.host.accent : "#bcbec3"
        }
        TapHandler {
            id: tap
            onTapped: lobby.host.play(song.track)
        }
    }

    Flickable {
        id: feed
        objectName: "homeFeed"
        anchors.fill: parent
        contentWidth: width
        contentHeight: feedBody.y + feedBody.height + 20
        bottomMargin: lobby.host.miniSpace
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        clip: true

        Column {
            id: feedBody
            x: lobby.inset
            y: 68
            width: parent.width - 2 * x
            spacing: 15
            Row {
                width: parent.width
                spacing: (width - 5 * lobby.storySize) / 4
                Repeater {
                    model: lobby.people
                    delegate: Column {
                        id: friend
                        required property int index
                        required property string modelData
                        width: lobby.storySize
                        spacing: 6
                        Rectangle {
                            width: parent.width
                            height: width
                            radius: width / 2
                            color: "transparent"
                            border.color: Qt.rgba(1, 1, 1, friend.index ? 0.55 : 0.95)
                            Shared.RoundedImage {
                                anchors.fill: parent
                                anchors.margins: 3
                                radius: width / 2
                                source: lobby.host.covers[friend.index % 3]
                                sourceSize: Qt.size(220, 220)
                                zoomFactor: friend.index > 2 ? 1.65 : 1
                            }
                        }
                        LabelText {
                            width: parent.width
                            text: friend.modelData
                            font.pixelSize: 13 * lobby.zoom
                            horizontalAlignment: Text.AlignHCenter
                        }
                        TapHandler { onTapped: story.openFor(friend.index) }
                    }
                }
            }
            Song { track: 0; room: true }
            Heading { text: Shared.I18n.tr("Phát gần đây", "Recently played") }
            Row {
                spacing: 9
                Repeater {
                    model: lobby.host.tracks
                    delegate: Column {
                        id: album
                        required property int index
                        required property string modelData
                        width: (feedBody.width - 18) / 3
                        spacing: 4
                        Shared.RoundedImage {
                            width: parent.width
                            height: Math.min(width, 180)
                            radius: 12
                            source: lobby.host.covers[album.index]
                            sourceSize: Qt.size(380, 380)
                        }
                        LabelText { width: parent.width; text: album.modelData; font.bold: true }
                        LabelText { text: "Nutsty"; font.pixelSize: 12 * lobby.zoom; opacity: 0.55 }
                        TapHandler { onTapped: lobby.host.play(album.index) }
                    }
                }
            }
            Column {
                id: online
                width: parent.width
                readonly property real offset: feedBody.y + y - feed.contentY
                readonly property real edge: feed.height - lobby.host.miniSpace
                readonly property bool exposed: lobby.host.active && lobby.host.page === 0
                    && !lobby.host.opened && offset < edge && offset + height > 0
                Binding { target: lobby.host; property: "suggestionsVisible"; value: online.exposed }
                Item {
                    width: parent.width
                    height: 32
                    Heading { text: "YouTube Music" }
                    ActionButton {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: Shared.I18n.tr("Xem thêm", "More")
                        iconName: "go-next"
                        onClicked: lobby.host.selectPage(1)
                    }
                }
                Repeater {
                    model: lobby.host.discovery.loading ? 3 : Math.min(3, lobby.host.discovery.songs.length)
                    delegate: OnlineSong {
                        required property int index
                        width: online.width
                        host: lobby.host
                        order: index
                        song: lobby.host.discovery.songs[index] ?? null
                        exposed: online.exposed && online.offset + y < online.edge
                            && online.offset + y + height > 0
                    }
                }
                Button {
                    visible: lobby.host.discovery.failed
                    flat: true
                    palette.buttonText: "white"
                    text: Shared.I18n.tr("Không tải được. Thử lại", "Couldn’t load. Retry")
                    onClicked: lobby.host.discovery.retry()
                }
            }
            Heading { text: Shared.I18n.tr("Từ cộng đồng", "From the community") }
            Row {
                spacing: 10
                Repeater {
                    model: [2, 1]
                    delegate: Column {
                        id: sharedTrack
                        required property int modelData
                        width: (feedBody.width - 10) / 2
                        spacing: 4
                        Shared.RoundedImage {
                            width: parent.width
                            height: Math.min(width * 0.72, 184)
                            radius: 12
                            source: lobby.host.covers[sharedTrack.modelData]
                            sourceSize: Qt.size(480, 400)
                        }
                        LabelText { width: parent.width; text: lobby.host.tracks[sharedTrack.modelData]; font.bold: true }
                        LabelText {
                            width: parent.width
                            font.pixelSize: 12 * lobby.zoom
                            opacity: 0.55
                            text: lobby.people[sharedTrack.modelData]
                        }
                        TapHandler { onTapped: lobby.host.play(sharedTrack.modelData) }
                    }
                }
            }
            Column {
                visible: lobby.host.history.length > 0
                Heading { text: Shared.I18n.tr("Lịch sử", "History"); bottomPadding: 6 }
                Repeater {
                    model: lobby.host.history
                    delegate: Song { required property int modelData; track: modelData }
                }
            }
        }
    }

    // Blur just the strip under the title. Feather into the feed instead of
    // drawing the bevel and hard lower edge of a glass button.
    Item {
        id: titleBlur
        width: parent.width
        height: 90
        opacity: Math.min(1, feed.contentY / 58)
        visible: opacity > 0
        ShaderEffectSource {
            id: strip
            sourceItem: feed
            sourceRect: Qt.rect(0, 0, titleBlur.width, titleBlur.height)
            textureSize: Qt.size(Math.ceil(titleBlur.width / 2), 45)
            anchors.fill: parent
            visible: false
            live: titleBlur.visible
        }
        Rectangle { anchors.fill: parent; color: lobby.host.color }
        MultiEffect {
            anchors.fill: parent
            source: strip
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 0.9
            blurMax: 24
            brightness: -0.38
        }
        layer.enabled: visible
        layer.effect: ShaderEffect {
            property vector2d u_top: Qt.vector2d(0, 0)
            property vector2d u_bottom: Qt.vector2d(0, 0.55)
            property vector2d u_left: Qt.vector2d(0, 0)
            property vector2d u_right: Qt.vector2d(0, 0)
            fragmentShader: Qt.resolvedUrl("../../assets/shaders/cover_feather.frag.qsb")
        }
    }
    Image {
        x: lobby.inset
        y: 13
        source: "../../assets/icons/nutsty-outline-symbolic.svg"
        sourceSize: Qt.size(108, 108)
        width: 34
        height: 34
        visible: !lobby.collapsed
        Accessible.name: "Nutsty"
    }
    LabelText {
        visible: lobby.collapsed
        x: lobby.inset
        height: 60
        verticalAlignment: Text.AlignVCenter
        font.pixelSize: 24 * lobby.zoom
        font.bold: true
        text: Shared.I18n.tr("Trang chủ", "Home")
    }
    ActionButton {
        x: parent.width - lobby.inset - 40
        y: 6
        iconName: "folder-music"
        text: Shared.I18n.tr("Chọn nhạc trên máy", "Choose audio on device")
        onClicked: lobby.host.command("pick", 0)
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
                      : lobby.people[story.friendIndex]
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
