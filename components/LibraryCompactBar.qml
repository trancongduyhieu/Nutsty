import QtQuick
import QtQuick.Layouts
import "."

// Compact top switcher used across Library (Favorites / Downloaded / Playlists) and PlaylistDetailView
// whenever the left LibraryRail folds away (e.g. Mochy side panel open, width < 900).
// Matches LibraryControlBar and MochySidePanel geometry: 10px outer radius, 7px concentric active pill,
// transparent resting track with 1px hairline (no capsule, no muddy accent wash).
Rectangle {
    id: switcher

    property color accentColor: Theme.accent
    property string activeTab: ""        // "favorites" | "tracks" | "playlists" | "" (inside a playlist detail)
    property bool compactLabels: false   // true when very narrow (< 620px)
    property bool liteMode: typeof win !== "undefined" && win && Boolean(win.liteMode)

    signal tabRequested(string key)

    readonly property color ink: "#14100a"
    readonly property var tabs: [
        { key: "favorites", vi: "Yêu thích", en: "Favorites", shortVi: "Thích", shortEn: "Liked", icon: "../assets/icons/material/ms-favorite-fill.svg" },
        { key: "tracks", vi: "Đã tải", en: "Downloaded", shortVi: "Đã tải", shortEn: "Saved", icon: "../assets/icons/material/ms-download.svg" },
        { key: "playlists", vi: "Danh sách", en: "Playlists", shortVi: "DS phát", shortEn: "Lists", icon: "../assets/icons/material/ms-library_music-fill.svg" }
    ]

    implicitWidth: tabRow.implicitWidth + 6
    implicitHeight: 36
    radius: 10
    color: "transparent"
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.14)
    clip: true

    property bool _ready: false
    Component.onCompleted: Qt.callLater(() => { switcher._ready = true; })

    // Crisp sliding concentric active fill (R_inner = 10 - 3 = 7), matching LibraryRail's OutExpo motion
    Rectangle {
        id: activePill
        readonly property Item target: {
            var idx = -1;
            for (var i = 0; i < switcher.tabs.length; i++) {
                if (switcher.tabs[i].key === switcher.activeTab) { idx = i; break; }
            }
            return (idx >= 0 && tabRepeater.count === switcher.tabs.length) ? tabRepeater.itemAt(idx) : null;
        }
        visible: target !== null
        x: tabRow.x + (target ? target.x : 0)
        y: 3
        width: target ? target.width : 0
        height: 30
        radius: 7
        color: switcher.accentColor
        Behavior on x {
            enabled: switcher._ready && !switcher.liteMode && activePill.visible
            NumberAnimation { duration: 180; easing.type: Easing.OutExpo }
        }
        Behavior on width {
            enabled: switcher._ready && !switcher.liteMode && activePill.visible
            NumberAnimation { duration: 180; easing.type: Easing.OutExpo }
        }
    }

    Row {
        id: tabRow
        anchors.centerIn: parent
        spacing: 2

        Repeater {
            id: tabRepeater
            model: switcher.tabs

            delegate: Rectangle {
                id: tabBtn
                required property var modelData
                readonly property bool active: switcher.activeTab === modelData.key
                width: btnRow.implicitWidth + (switcher.compactLabels ? 16 : 22)
                height: 30
                radius: 7
                color: !tabBtn.active && tabHover.hovered
                       ? Qt.rgba(switcher.accentColor.r, switcher.accentColor.g, switcher.accentColor.b, 0.12)
                       : "transparent"
                Behavior on color { ColorAnimation { duration: switcher.liteMode ? 1 : 130 } }
                Accessible.role: Accessible.PageTab
                Accessible.name: btnLabel.text

                HoverHandler { id: tabHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: switcher.tabRequested(tabBtn.modelData.key) }

                Row {
                    id: btnRow
                    anchors.centerIn: parent
                    spacing: 6

                    AppIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        source: tabBtn.modelData.icon
                        iconSize: 14
                        color: tabBtn.active ? switcher.ink : (tabHover.hovered ? "#ffffff" : Theme.textSecondary)
                    }

                    Text {
                        id: btnLabel
                        anchors.verticalCenter: parent.verticalCenter
                        text: switcher.compactLabels
                              ? I18n.tr(tabBtn.modelData.shortVi, tabBtn.modelData.shortEn)
                              : I18n.tr(tabBtn.modelData.vi, tabBtn.modelData.en)
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: tabBtn.active ? Font.DemiBold : Font.Medium
                        color: tabBtn.active ? switcher.ink : (tabHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.72))
                        Behavior on color { ColorAnimation { duration: switcher.liteMode ? 1 : 130 } }
                    }
                }
            }
        }
    }
}
