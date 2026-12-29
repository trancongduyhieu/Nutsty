pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "../../components" as Shared

Window {
    id: root
    width: 394
    height: 853
    visible: true
    color: "#0b0c10"
    title: "Nutsty"

    required property var bridge
    readonly property var now: bridge.playback
    readonly property var tracks: ["Blue Hour", "Salt Air", "Last Light"]
    readonly property var covers: [Qt.resolvedUrl("cover.jpg"), Qt.resolvedUrl("salt-air.jpg"),
                                  Qt.resolvedUrl("last-light.jpg")]
    readonly property color accent: Shared.Theme.accent
    readonly property real topInset: bridge.screen.top ?? 0
    readonly property real bottomInset: bridge.screen.bottom ?? 0
    readonly property real textScale: Math.min(1.5, bridge.screen.fontScale ?? 1)
    readonly property bool ready: now.index !== undefined
    readonly property bool local: now.index === -1
    readonly property string currentTitle: now.title || (local ? Shared.I18n.tr("Tệp âm thanh", "Audio file") : tracks[0])
    readonly property string artist: now.artist || (local ? Shared.I18n.tr("Trên thiết bị", "On device") : "Nutsty")
    readonly property url cover: local ? "" : covers[now.index ?? 0]
    readonly property bool compact: height - topInset - bottomInset < 490
    readonly property int navHeight: compact ? 52 : 72
    readonly property int miniHeight: 64
    readonly property int miniSpace: miniHeight + 12
    readonly property var tabs: [
        { name: Shared.I18n.tr("Sảnh", "Home"), icon: "go-home" },
        { name: Shared.I18n.tr("Tìm kiếm", "Search"), icon: "system-search" },
        { name: Shared.I18n.tr("Tin nhắn", "Messages"), icon: "chat-message-new" },
        { name: Shared.I18n.tr("Thư viện", "Library"), icon: "folder-music" }
    ]
    property int page: 0
    property bool opened: false
    property bool queueOpen: false
    readonly property bool canGoBack: opened || page !== 0

    FontLoader { source: "../../assets/fonts/Inter-Regular.ttf" }
    FontLoader { source: "../../assets/fonts/Inter-SemiBold.ttf" }
    FontLoader { source: "../../assets/fonts/Inter-Bold.ttf" }
    FontLoader { source: "../../assets/fonts/InstrumentSerif-Regular.ttf" }
    Component.onCompleted: Shared.I18n.locale = Qt.locale().name.startsWith("en") ? "en" : "vi"

    function command(action, value) {
        bridge.command(action, value)
    }

    function play(index) {
        if (!ready) return
        queueOpen = false
        if (index !== now.index || !now.playing)
            bridge.command("track", index)
        opened = true
    }

    function goBack() {
        if (queueOpen) queueOpen = false
        else if (opened) opened = false
        else page = 0
    }

    Shortcut { sequence: "Back"; enabled: root.canGoBack; onActivated: root.goBack() }
    Shortcut { sequence: "Escape"; enabled: root.canGoBack; onActivated: root.goBack() }
    onCanGoBackChanged: bridge.command("back", canGoBack ? 1 : 0)
    onOpenedChanged: {
        if (!opened) queueOpen = false
        else content.forceActiveFocus()
    }

    Item {
        id: content
        anchors.fill: parent
        anchors.topMargin: root.topInset
        anchors.bottomMargin: root.bottomInset + root.navHeight
        enabled: !root.opened
        visible: sheet.progress < 1
        opacity: 1 - sheet.progress * 0.55
        clip: true

        // The glass samples only this layer. Keep the player and the navigation outside it.
        Rectangle {
            anchors.fill: parent
            color: root.color
        }
        Image {
            anchors.bottom: parent.bottom
            width: parent.width
            height: Math.min(parent.height, root.miniSpace * 2)
            source: root.cover
            sourceSize.width: 144
            fillMode: Image.PreserveAspectCrop
            clip: true
            opacity: 0.26
            visible: sheet.progress < 0.3
            layer.enabled: visible
            layer.effect: ShaderEffect {
                property vector2d u_top: Qt.vector2d(0, 0.52)
                property vector2d u_bottom: Qt.vector2d(0, 0.1)
                property vector2d u_left: Qt.vector2d(0, 0)
                property vector2d u_right: Qt.vector2d(0, 0)
                fragmentShader: Qt.resolvedUrl("../../assets/shaders/cover_feather.frag.qsb")
            }
        }
        Lobby {
            anchors.fill: parent
            host: root
            visible: root.page === 0
        }
        TrackList {
            anchors.fill: parent
            host: root
            visible: root.page === 1 || root.page === 3
            searching: root.page === 1
        }
        Column {
            visible: root.page === 2
            x: 22
            width: parent.width - 44
            spacing: 18
            Text {
                text: root.tabs[2].name
                font.family: "Inter"
                font.bold: true
                font.pixelSize: 26 * root.textScale
                color: "white"
            }
            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                font.family: "Inter"
                font.pixelSize: 15 * root.textScale
                text: Shared.I18n.tr("Chưa có tin nhắn. Bạn có thể thử nghe nhạc trong phòng mẫu ở Sảnh.",
                                     "No messages yet. Try the sample listening room on Home.")
                color: "#c8ccda"
            }
            Button {
                id: returnHome
                text: Shared.I18n.tr("Mở Sảnh", "Open Home")
                onClicked: root.page = 0
                height: 48
                contentItem: Text {
                    text: returnHome.text
                    color: root.accent
                    font.family: "Inter"
                    font.pixelSize: 15 * root.textScale
                }
                background: Rectangle {
                    color: "transparent"
                    border.color: Qt.rgba(1, 1, 1, 0.16)
                    radius: 24
                }
            }
        }
    }

    Row {
        width: parent.width
        height: root.navHeight
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.bottomInset
        visible: sheet.progress < 1
        enabled: !root.opened
        Repeater {
            model: root.tabs
            delegate: Button {
                id: tab
                required property int index
                required property var modelData
                readonly property color ink: root.page === index ? root.accent : "white"
                width: root.width / root.tabs.length
                height: root.navHeight
                text: modelData.name
                Accessible.name: text
                background: null
                onClicked: {
                    content.forceActiveFocus()
                    root.page = index
                }
                contentItem: Column {
                    spacing: 5
                    Shared.AppIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        source: Qt.resolvedUrl("../../assets/icons/" + tab.modelData.icon + "-symbolic.svg")
                        color: tab.ink
                        iconSize: 23
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: tab.text
                        color: tab.ink
                        font.family: "Inter"
                        font.pixelSize: Math.min(12 * root.textScale, root.width / 25)
                    }
                }
            }
        }
    }

    PlayerSheet {
        id: sheet
        anchors.fill: parent
        host: root
        backdrop: content
    }
}
