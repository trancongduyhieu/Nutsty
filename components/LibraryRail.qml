import QtQuick
import QtQuick.Layouts
import "."

// Left column of the library: Favorites / Downloaded, the user's playlists, and a jump rail
// for the timeline groups (months when sorted by date, letters when sorted by name or artist).
Item {
    id: rail

    property color accentColor: Theme.accent
    property string activeTab: "favorites"
    property string activePlaylistId: ""   // set on a playlist's own page
    property int favoritesCount: 0
    property int downloadedCount: 0
    property int savedCount: 0
    property var playlists: []
    property var jumpEntries: []        // [{ key, label: { vi, en }, index }]
    property bool jumpByLetter: false
    property string activeJumpKey: ""
    property bool liteMode: typeof win !== "undefined" && win && Boolean(win.liteMode)

    signal tabRequested(string key)
    signal playlistRequested(var playlist)
    signal createPlaylistRequested()
    signal jumpRequested(int index)

    readonly property color ink: "#14100a"
    readonly property color hairline: Qt.rgba(1, 1, 1, 0.16)
    function accentA(a) { return Qt.rgba(rail.accentColor.r, rail.accentColor.g, rail.accentColor.b, a); }

    // Sliding hairline ring tracks whichever nav row is active, giving spatial continuity across tabs
    readonly property Item activeNavItem: {
        if (rail.activeTab === "favorites") return navFavorites;
        if (rail.activeTab === "tracks") return navDownloaded;
        if (rail.activeTab === "playlists") return navPlaylists;
        if (rail.activePlaylistId !== "") {
            for (var i = 0; i < playlistRailRepeater.count; i++) {
                var it = playlistRailRepeater.itemAt(i);
                if (it && it.active) return it;
            }
        }
        return null;
    }

    // Divider between the rail and the list
    Rectangle {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 1
        color: Qt.rgba(1, 1, 1, 0.08)
    }

    component GroupLabel: Text {
        Layout.leftMargin: 10
        Layout.topMargin: 4
        font.family: Theme.fontFamily
        font.pixelSize: 11
        font.weight: Font.DemiBold
        font.letterSpacing: 1.4
        font.capitalization: Font.AllUppercase
        color: Qt.rgba(1, 1, 1, 0.45)
    }

    component RailItem: Rectangle {
        id: item
        property string label: ""
        property string count: ""
        property string icon: ""
        property url cover: ""
        property bool active: false
        property bool dimmed: false
        signal clicked()

        Layout.fillWidth: true
        Layout.preferredHeight: 44
        radius: 10
        color: !item.active && itemHover.hovered ? rail.accentA(0.10) : "transparent"
        border.width: 1
        border.color: (!item.active && itemHover.hovered) ? Qt.rgba(1, 1, 1, 0.18) : "transparent"
        scale: (!rail.liteMode && itemTap.pressed) ? 0.985 : 1.0
        Behavior on color { ColorAnimation { duration: rail.liteMode ? 1 : 130 } }
        Behavior on border.color { ColorAnimation { duration: rail.liteMode ? 1 : 130 } }
        Behavior on scale { NumberAnimation { duration: rail.liteMode ? 1 : 90; easing.type: Easing.OutCubic } }
        Accessible.role: Accessible.Button
        Accessible.name: item.label

        HoverHandler { id: itemHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: itemTap; onTapped: item.clicked() }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 12
            spacing: 12

            // Badge: solid accent when active, hairline when idle
            Rectangle {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: 8
                visible: item.cover.toString() === ""
                color: item.active ? rail.accentColor : "transparent"
                border.width: item.active ? 0 : 1
                border.color: rail.hairline
                Behavior on color { ColorAnimation { duration: rail.liteMode ? 1 : 150 } }
                AppIcon {
                    anchors.centerIn: parent
                    source: item.icon
                    iconSize: 15
                    color: item.active ? rail.ink : (item.dimmed ? Qt.rgba(1, 1, 1, 0.5) : Theme.textSecondary)
                }
            }
            Item {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                visible: item.cover.toString() !== ""
                RoundedImage {
                    anchors.fill: parent
                    radius: 6
                    source: item.cover
                    sourceSize: Qt.size(56, 56)
                    fallbackIcon: "../assets/icons/material/ms-library_music-fill.svg"
                    fallbackIconSize: 14
                    fallbackIconColor: rail.accentColor
                }
                Rectangle { anchors.fill: parent; radius: 6; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.12) }
            }
            Text {
                Layout.fillWidth: true
                text: item.label
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: 14
                font.weight: item.active ? Font.DemiBold : Font.Medium
                color: item.active || itemHover.hovered ? Theme.textPrimary : (item.dimmed ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(1, 1, 1, 0.78))
            }
            Text {
                visible: item.count !== ""
                text: item.count
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.features: { "tnum": 1 }
                color: Qt.rgba(1, 1, 1, 0.45)
            }
        }
    }

    Flickable {
        id: railFlick
        anchors.fill: parent
        anchors.rightMargin: 16
        contentHeight: railCol.implicitHeight + 12
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        // Shared sliding hairline frame for the active destination
        Rectangle {
            id: activeIndicator
            z: 0
            visible: rail.activeNavItem !== null
            x: 0
            y: rail.activeNavItem ? rail.activeNavItem.y : 0
            width: railCol.width
            height: rail.activeNavItem ? rail.activeNavItem.height : 44
            radius: 10
            color: "transparent"
            border.width: 1
            border.color: rail.accentA(0.45)
            Behavior on y {
                enabled: !rail.liteMode && activeIndicator.visible
                NumberAnimation { duration: 190; easing.type: Easing.OutExpo }
            }
            Behavior on border.color { ColorAnimation { duration: rail.liteMode ? 1 : 140 } }
        }

        ColumnLayout {
            id: railCol
            z: 1
            width: railFlick.width
            spacing: 2

            GroupLabel { text: I18n.tr("Thư viện", "Library"); Layout.bottomMargin: 6 }
            RailItem {
                id: navFavorites
                label: I18n.tr("Yêu thích", "Favorites")
                count: String(rail.favoritesCount)
                icon: "../assets/icons/material/ms-favorite-fill.svg"
                active: rail.activeTab === "favorites"
                onClicked: rail.tabRequested("favorites")
            }
            RailItem {
                id: navDownloaded
                label: I18n.tr("Đã tải", "Downloaded")
                count: String(rail.downloadedCount)
                icon: "../assets/icons/material/ms-download.svg"
                active: rail.activeTab === "tracks"
                onClicked: rail.tabRequested("tracks")
            }

            GroupLabel { text: I18n.tr("Danh sách phát", "Playlists"); Layout.topMargin: 22; Layout.bottomMargin: 6 }
            RailItem {
                id: navPlaylists
                label: I18n.tr("Tất cả danh sách", "All playlists")
                count: String((rail.playlists ? rail.playlists.length : 0) + rail.savedCount)
                icon: "../assets/icons/material/ms-library_music-fill.svg"
                active: rail.activeTab === "playlists"
                onClicked: rail.tabRequested("playlists")
            }
            Repeater {
                id: playlistRailRepeater
                model: rail.playlists ? rail.playlists.slice(0, 8) : []
                RailItem {
                    required property var modelData
                    label: modelData.title || modelData.name || I18n.tr("Danh sách phát", "Playlist")
                    count: String(modelData.trackCount || (modelData.tracks ? modelData.tracks.length : 0))
                    active: rail.activePlaylistId !== "" && (modelData.id || modelData.playlistId) === rail.activePlaylistId
                    cover: {
                        var img = modelData.cover || modelData.thumbnail || modelData.image || "";
                        if (!img && modelData.tracks && modelData.tracks.length > 0) {
                            var t = modelData.tracks[0];
                            img = t.image || t.cover || (t.videoId ? "https://i.ytimg.com/vi/" + t.videoId + "/hqdefault.jpg" : "");
                        }
                        return (img && img.startsWith("/")) ? "file://" + img : img;
                    }
                    onClicked: rail.playlistRequested(modelData)
                }
            }
            RailItem {
                label: I18n.tr("Tạo danh sách mới", "New playlist")
                icon: "../assets/icons/list-add-symbolic.svg"
                dimmed: true
                onClicked: rail.createPlaylistRequested()
            }

            // Jump rail: where the list is, and a click away from any other group
            GroupLabel {
                visible: rail.jumpEntries.length > 1
                text: rail.jumpByLetter ? I18n.tr("Chữ cái", "Letters") : I18n.tr("Mốc thời gian", "Timeline")
                Layout.topMargin: 26
                Layout.bottomMargin: 8
            }

            // Months: a vertical line with a square marker on the group in view
            Item {
                visible: !rail.jumpByLetter && rail.jumpEntries.length > 1
                Layout.fillWidth: true
                Layout.leftMargin: 10
                Layout.preferredHeight: dateCol.implicitHeight
                Rectangle { x: 4; y: 6; width: 1; height: Math.max(0, parent.height - 12); color: Qt.rgba(1, 1, 1, 0.14) }
                Column {
                    id: dateCol
                    width: parent.width
                    Repeater {
                        model: rail.jumpByLetter ? [] : rail.jumpEntries
                        Item {
                            id: dateEntry
                            required property var modelData
                            readonly property bool active: rail.activeJumpKey === modelData.key
                            width: dateCol.width
                            height: 30
                            Rectangle {
                                x: dateEntry.active ? 0 : 2; anchors.verticalCenter: parent.verticalCenter
                                width: dateEntry.active ? 9 : 5; height: width; radius: 2
                                color: dateEntry.active ? rail.accentColor : Qt.rgba(1, 1, 1, 0.3)
                                Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            }
                            Text {
                                x: 22; anchors.verticalCenter: parent.verticalCenter
                                text: I18n.tr(dateEntry.modelData.label.vi, dateEntry.modelData.label.en)
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: dateEntry.active ? Font.DemiBold : Font.Normal
                                color: dateEntry.active ? rail.accentColor : (dateHover.hovered ? Theme.textPrimary : Qt.rgba(1, 1, 1, 0.55))
                            }
                            HoverHandler { id: dateHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: rail.jumpRequested(dateEntry.modelData.index) }
                        }
                    }
                }
            }

            // Letters: a compact grid of cells, the one in view filled with the accent
            Flow {
                visible: rail.jumpByLetter && rail.jumpEntries.length > 1
                Layout.fillWidth: true
                Layout.leftMargin: 6
                spacing: 2
                Repeater {
                    model: rail.jumpByLetter ? rail.jumpEntries : []
                    Rectangle {
                        id: letterCell
                        required property var modelData
                        readonly property bool active: rail.activeJumpKey === modelData.key
                        width: 28; height: 28; radius: 6
                        color: active ? rail.accentColor : "transparent"
                        border.width: !active && letterHover.hovered ? 1 : 0
                        border.color: rail.accentA(0.45)
                        Text {
                            anchors.centerIn: parent
                            text: letterCell.modelData.label.vi
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: letterCell.active ? rail.ink : Qt.rgba(1, 1, 1, 0.6)
                        }
                        HoverHandler { id: letterHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: rail.jumpRequested(letterCell.modelData.index) }
                    }
                }
            }
        }
    }
}
