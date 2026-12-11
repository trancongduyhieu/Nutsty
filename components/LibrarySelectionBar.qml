import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "."

// Selection mode for the library timeline, in the same language as LibraryControlBar:
//   [×]  12 bài đã chọn  [Chọn tất cả]                 [+ Tạo danh sách phát] [trash]
// No outer frame (no box in a box). The count rolls up as songs are ticked and down as they are dropped.
Item {
    id: bar

    property color accentColor: Theme.accent
    property int selectedCount: 0
    property int totalCount: 0
    property string mode: "tracks" // "favorites" | "tracks"
    property bool liteMode: typeof win !== "undefined" && win && Boolean(win.liteMode)

    signal closeRequested()
    signal selectAllRequested()
    signal clearRequested()
    signal createPlaylistRequested()
    signal deleteRequested()

    readonly property color ink: "#14100a"
    readonly property bool allSelected: totalCount > 0 && selectedCount >= totalCount
    readonly property bool hasSelection: selectedCount > 0
    function accentA(a) { return Qt.rgba(bar.accentColor.r, bar.accentColor.g, bar.accentColor.b, a); }

    implicitHeight: 44

    component IconButton: Rectangle {
        id: ib
        property string icon: ""
        property string tip: ""
        property bool danger: false
        signal clicked()
        implicitWidth: 40
        implicitHeight: 40
        radius: 10
        opacity: enabled ? 1 : 0.35
        scale: (!bar.liteMode && ibTap.pressed && ib.enabled) ? 0.92 : 1.0
        Behavior on opacity { NumberAnimation { duration: bar.liteMode ? 1 : 140 } }
        Behavior on scale { NumberAnimation { duration: bar.liteMode ? 1 : 100; easing.type: Easing.OutCubic } }
        // Danger keeps the Muted Rose pair from AGENTS.md rule 8
        color: ib.danger ? (ibHover.hovered && ib.enabled ? Qt.rgba(0.937, 0.267, 0.267, 0.24) : Qt.rgba(0.957, 0.247, 0.369, 0.12))
                         : (ibHover.hovered && ib.enabled ? bar.accentA(0.12) : "transparent")
        border.width: 1
        border.color: ib.danger ? (ibHover.hovered && ib.enabled ? Qt.rgba(0.937, 0.267, 0.267, 0.48) : Qt.rgba(0.957, 0.247, 0.369, 0.26))
                                : (ibHover.hovered && ib.enabled ? bar.accentA(0.45) : Qt.rgba(1, 1, 1, 0.16))
        Behavior on color { ColorAnimation { duration: bar.liteMode ? 1 : 140 } }
        Behavior on border.color { ColorAnimation { duration: bar.liteMode ? 1 : 140 } }
        Accessible.role: Accessible.Button
        Accessible.name: ib.tip
        AppIcon {
            anchors.centerIn: parent
            source: ib.icon
            iconSize: 15
            color: ib.danger ? (ibHover.hovered && ib.enabled ? "#ffe4e6" : "#fda4af") : "#ffffff"
        }
        HoverHandler { id: ibHover; enabled: ib.enabled; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: ibTap; enabled: ib.enabled; onTapped: ib.clicked() }
        ToolTip.visible: ibHover.hovered && ib.enabled && ib.tip !== ""
        ToolTip.delay: 350
        ToolTip.text: ib.tip
    }

    RowLayout {
        anchors.fill: parent
        spacing: 8

        IconButton {
            icon: "../assets/icons/window-close-symbolic.svg"
            tip: I18n.tr("Thoát chọn nhiều (Esc)", "Stop selecting (Esc)")
            onClicked: bar.closeRequested()
        }

        // Rolling count: the number climbs in from below when it grows and drops in from above when it shrinks
        Item {
            id: counter
            Layout.leftMargin: 8
            Layout.preferredWidth: countText.implicitWidth
            Layout.preferredHeight: 40
            clip: true
            property int shown: bar.selectedCount
            property int previous: 0
            Behavior on Layout.preferredWidth { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Connections {
                target: bar
                function onSelectedCountChanged() {
                    var up = bar.selectedCount > counter.shown;
                    oldText.text = String(counter.shown);
                    counter.shown = bar.selectedCount;
                    if (!bar.liteMode) {
                        roll.dir = up ? 1 : -1;
                        roll.restart();
                    }
                }
            }
            Text {
                id: oldText
                opacity: 0
                font: countText.font
                color: countText.color
            }
            Text {
                id: countText
                anchors.verticalCenter: parent.verticalCenter
                text: String(counter.shown)
                font.family: Theme.fontFamily
                font.pixelSize: 22
                font.weight: Font.Bold
                font.features: { "tnum": 1 }
                color: bar.hasSelection ? bar.accentColor : Qt.rgba(1, 1, 1, 0.45)
                Behavior on color { ColorAnimation { duration: 160 } }
            }
            ParallelAnimation {
                id: roll
                property int dir: 1
                NumberAnimation { target: countText; property: "anchors.verticalCenterOffset"; from: 18 * roll.dir; to: 0; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.3 }
                NumberAnimation { target: oldText; property: "y"; from: (counter.height - oldText.implicitHeight) / 2; to: (counter.height - oldText.implicitHeight) / 2 - 22 * roll.dir; duration: 240; easing.type: Easing.OutCubic }
                NumberAnimation { target: oldText; property: "opacity"; from: 1; to: 0; duration: 200 }
            }
        }
        Text {
            Layout.alignment: Qt.AlignVCenter
            text: bar.hasSelection ? I18n.tr("bài đã chọn", bar.selectedCount === 1 ? "song selected" : "songs selected")
                                   : I18n.tr("Chạm vào bài để chọn", "Tap songs to select")
            font.family: Theme.fontFamily
            font.pixelSize: 13
            color: Qt.rgba(1, 1, 1, 0.62)
        }

        // One toggle instead of "Chọn tất cả" + "Bỏ chọn": it flips with the state
        Rectangle {
            Layout.leftMargin: 10
            Layout.preferredHeight: 40
            Layout.preferredWidth: toggleRow.implicitWidth + 28
            radius: 10
            color: toggleHover.hovered ? bar.accentA(0.12) : "transparent"
            border.width: 1
            border.color: toggleHover.hovered ? bar.accentA(0.45) : Qt.rgba(1, 1, 1, 0.16)
            Behavior on border.color { ColorAnimation { duration: 140 } }
            Accessible.role: Accessible.Button
            Accessible.name: toggleText.text
            Row {
                id: toggleRow
                anchors.centerIn: parent
                spacing: 8
                // Tri-state box: empty, partial bar, full tick
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16; height: 16; radius: 4
                    color: bar.hasSelection ? bar.accentColor : "transparent"
                    border.width: bar.hasSelection ? 0 : 1.5
                    border.color: Qt.rgba(1, 1, 1, 0.5)
                    Behavior on color { ColorAnimation { duration: 140 } }
                    AppIcon {
                        anchors.centerIn: parent
                        visible: bar.allSelected
                        source: "../assets/icons/emblem-ok-symbolic.svg"
                        iconSize: 11
                        color: bar.ink
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        visible: bar.hasSelection && !bar.allSelected
                        width: 8; height: 2; radius: 1
                        color: bar.ink
                    }
                }
                Text {
                    id: toggleText
                    anchors.verticalCenter: parent.verticalCenter
                    text: bar.allSelected ? I18n.tr("Bỏ chọn tất cả", "Deselect all") : I18n.tr("Chọn tất cả", "Select all")
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: "#ffffff"
                }
            }
            HoverHandler { id: toggleHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: bar.allSelected ? bar.clearRequested() : bar.selectAllRequested() }
        }

        Item { Layout.fillWidth: true }

        // Primary action: the one solid shape, as Play is on the control row
        Rectangle {
            id: createBtn
            enabled: bar.hasSelection
            opacity: enabled ? 1 : 0.35
            Behavior on opacity { NumberAnimation { duration: 160 } }
            Layout.preferredHeight: 40
            Layout.preferredWidth: createRow.implicitWidth + 32
            radius: 10
            color: createHover.hovered ? Qt.lighter(bar.accentColor, 1.1) : bar.accentColor
            scale: createTap.pressed ? 0.96 : 1
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Accessible.role: Accessible.Button
            Accessible.name: createText.text
            Row {
                id: createRow
                anchors.centerIn: parent
                spacing: 8
                AppIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    source: "../assets/icons/list-add-symbolic.svg"
                    iconSize: 15
                    color: bar.ink
                }
                Text {
                    id: createText
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.tr("Tạo danh sách phát", "New playlist")
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.Bold
                    color: bar.ink
                }
            }
            HoverHandler { id: createHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { id: createTap; onTapped: bar.createPlaylistRequested() }
        }
        IconButton {
            enabled: bar.hasSelection
            danger: true
            icon: "../assets/icons/user-trash-symbolic.svg"
            tip: bar.mode === "favorites"
                 ? (I18n.tr("Bỏ thích ", "Remove ") + bar.selectedCount + I18n.tr(" bài", bar.selectedCount === 1 ? " song" : " songs"))
                 : (I18n.tr("Xóa ", "Delete ") + bar.selectedCount + I18n.tr(" bài đã tải", bar.selectedCount === 1 ? " downloaded song" : " downloaded songs"))
            onClicked: bar.deleteRequested()
        }
    }
}
