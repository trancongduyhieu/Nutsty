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
    readonly property real topInset: Qt.platform.os === "android" ? contentItem.SafeArea.margins.top : (bridge.screen.top ?? 0)
    readonly property real bottomInset: Qt.platform.os === "android" ? contentItem.SafeArea.margins.bottom : (bridge.screen.bottom ?? 0)
    readonly property real textScale: Math.min(1.5, bridge.screen.fontScale ?? 1)
    readonly property bool ready: now.index !== undefined
    readonly property bool local: now.index === -1
    readonly property string currentTitle: now.title || (local ? Shared.I18n.tr("Tệp âm thanh", "Audio file") : tracks[0])
    readonly property string artist: now.artist || (local ? Shared.I18n.tr("Trên thiết bị", "On device") : "Nutsty")
    readonly property url cover: local ? "" : covers[now.index ?? 0]
    readonly property bool compact: height - topInset - bottomInset < 490
    readonly property int navHeight: compact ? 54 : 64
    readonly property int miniHeight: 64
    readonly property int miniSpace: miniHeight + navHeight + 14
    readonly property var tabs: [
        { name: Shared.I18n.tr("Sảnh", "Home"), icon: "go-home" },
        { name: Shared.I18n.tr("Tìm kiếm", "Search"), icon: "system-search" },
        { name: Shared.I18n.tr("Thư viện", "Library"), icon: "folder-music" },
        { name: Shared.I18n.tr("Tin nhắn", "Messages"), icon: "chat-message-new" }
    ]
    property int serial: 0
    readonly property alias discovery: suggestions
    property bool suggestionsVisible: false
    SongResults {
        id: suggestions
        host: root
        query: "Nhạc Việt thịnh hành"
        wanted: root.active && !root.opened && (root.suggestionsVisible || root.page === 1)
    }
    CatalogRequest {
        id: link
        host: root
        onFinished: data => { if (!data) launchError.open() }
    }
    function openMusic(id) {
        if (!link.pending) link.send("open", id)
    }
    Dialog {
        id: launchError
        parent: Overlay.overlay
        anchors.centerIn: parent
        title: Shared.I18n.tr("Không mở được YouTube Music", "Could not open YouTube Music")
        standardButtons: Dialog.Ok
    }

    property alias page: pages.currentIndex
    function selectPage(index) {
        pages.contentItem.cancelFlick()
        pages.setCurrentIndex(index)
    }
    property var history: []
    onNowChanged: {
        if (now.playing && now.index >= 0 && history[0] !== now.index)
            history = [now.index, ...history.filter(i => i !== now.index)]
    }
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
        else selectPage(0)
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
        anchors.bottomMargin: root.bottomInset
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
            width: parent.width
            height: 132
            source: root.covers[1]
            sourceSize.width: 10
            fillMode: Image.PreserveAspectCrop
            verticalAlignment: Image.AlignBottom
            clip: true
            opacity: 0.38 * lobby.glow
            layer.enabled: opacity > 0
            layer.effect: ShaderEffect {
                property vector2d u_top: Qt.vector2d(0, 0.27)
                property vector2d u_bottom: Qt.vector2d(0, 0.87)
                property vector2d u_left: Qt.vector2d(0, 0)
                property vector2d u_right: Qt.vector2d(0, 0)
                fragmentShader: Qt.resolvedUrl("../../assets/shaders/cover_feather.frag.qsb")
            }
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
        SwipeView {
            id: pages
            anchors.fill: parent
            interactive: !root.opened && sheet.progress === 0
            onCurrentIndexChanged: content.forceActiveFocus()

            Lobby { id: lobby; host: root }
            MusicSearch { host: root }
            TrackList { host: root }
            Item {
                Column {
                    y: 16
                    x: 22
                    width: parent.width - 44
                    spacing: 18
                    Text {
                        text: root.tabs[3].name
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
                        onClicked: root.selectPage(0)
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
        }
        // Dim text peeking through the gap between the two floating controls.
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: root.miniSpace + 36
            color: root.color
            opacity: 0.64
            layer.enabled: true
            layer.textureSize: Qt.size(8, 128)
            layer.effect: ShaderEffect {
                property vector2d u_top: Qt.vector2d(0, 0.38)
                property vector2d u_bottom: Qt.vector2d(0, 0)
                property vector2d u_left: Qt.vector2d(0, 0)
                property vector2d u_right: Qt.vector2d(0, 0)
                fragmentShader: Qt.resolvedUrl("../../assets/shaders/cover_feather.frag.qsb")
            }
        }
    }

    Navigation {
        host: root
        backdrop: content
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.bottomInset + 4
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - 28, 520)
        height: root.navHeight - 6
        opacity: sheet.miniOpacity
        visible: opacity > 0
        enabled: !root.opened
    }

    PlayerSheet {
        id: sheet
        anchors.fill: parent
        host: root
        backdrop: content
    }
}
