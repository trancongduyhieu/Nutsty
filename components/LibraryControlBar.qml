import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "."

// One quiet row for the library timeline, read like a sentence:
//   [play] [shuffle]                 Xếp theo «ngày thêm» · «mới trước»   [search] [select]
// The underlined words are the controls: a click rolls each to its next value like a counter wheel.
// Search folds into its icon until it is needed (click or Ctrl+F).
Item {
    id: bar

    property color accentColor: Theme.accent
    property string sortKey: "recent"
    property bool sortDesc: true
    property string searchQuery: ""
    property string searchPlaceholder: ""
    property bool selectionMode: false

    signal playAllRequested()
    signal shuffleRequested()
    signal sortKeyRequested(string key)
    signal directionToggled()
    signal searchEdited(string text)
    signal selectionToggled()

    readonly property color ink: "#14100a"
    readonly property var keys: ["recent", "title", "artist", "duration"]
    readonly property bool searchOpen: searchInput.activeFocus || bar.searchQuery !== "" || searchInput.preeditText !== ""
    // Keep sort controls visible even with the Mochy panel open by dropping the "Xếp theo" prefix when tight
    readonly property bool compactSort: bar.width < 780 || (bar.searchOpen && bar.width < 920)
    readonly property bool hideSort: bar.searchOpen && bar.width < 560
    function accentA(a) { return Qt.rgba(bar.accentColor.r, bar.accentColor.g, bar.accentColor.b, a); }
    function keyLabel(k) {
        if (k === "title") return I18n.tr("tên bài", "title");
        if (k === "artist") return I18n.tr("nghệ sĩ", "artist");
        if (k === "duration") return I18n.tr("thời lượng", "length");
        return I18n.tr("ngày thêm", "date added");
    }
    function dirLabel() {
        if (bar.sortKey === "recent") return bar.sortDesc ? I18n.tr("mới trước", "newest first") : I18n.tr("cũ trước", "oldest first");
        if (bar.sortKey === "duration") return bar.sortDesc ? I18n.tr("dài trước", "longest first") : I18n.tr("ngắn trước", "shortest first");
        return bar.sortDesc ? "Z–A" : "A–Z";
    }
    function openSearch() { searchInput.forceActiveFocus(); }

    implicitHeight: 44

    // A word that rolls: the old value slides up and out while the new one rises in
    component RollingWord: Item {
        id: word
        property string text: ""
        signal clicked()
        implicitWidth: Math.max(cur.implicitWidth, 10)
        implicitHeight: 26
        clip: true
        Behavior on implicitWidth { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Accessible.role: Accessible.Button
        Accessible.name: word.text

        property string shown: ""
        Component.onCompleted: shown = text
        onTextChanged: {
            if (shown === "" || shown === text) { shown = text; return; }
            old.text = shown;
            shown = text;
            roll.restart();
        }
        Text {
            id: old
            y: 0
            opacity: 0
            font: cur.font
            color: cur.color
        }
        Text {
            id: cur
            text: word.shown
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: wordHover.hovered ? bar.accentColor : "#ffffff"
            anchors.verticalCenter: parent.verticalCenter
        }
        // Dotted underline says "this word is a control" without drawing a button
        Row {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 1
            spacing: 3
            opacity: wordHover.hovered ? 0.9 : 0.35
            Repeater {
                model: Math.max(1, Math.floor(cur.implicitWidth / 5))
                Rectangle { width: 2; height: 1; color: wordHover.hovered ? bar.accentColor : "#ffffff" }
            }
        }
        SequentialAnimation {
            id: roll
            ParallelAnimation {
                NumberAnimation { target: old; property: "y"; from: (word.height - old.implicitHeight) / 2; to: -old.implicitHeight; duration: 240; easing.type: Easing.OutCubic }
                NumberAnimation { target: old; property: "opacity"; from: 1; to: 0; duration: 200 }
                NumberAnimation { target: cur; property: "anchors.verticalCenterOffset"; from: 16; to: 0; duration: 300; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
            }
        }
        HoverHandler { id: wordHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: word.clicked() }
    }

    // Square icon button: hairline at rest, accent hairline + faint tint on hover, solid accent when on
    component IconButton: Rectangle {
        id: ib
        property string icon: ""
        property string tip: ""
        property bool on: false
        signal clicked()
        implicitWidth: 40
        implicitHeight: 40
        radius: 10
        color: ib.on ? bar.accentColor : (ibHover.hovered ? bar.accentA(0.12) : "transparent")
        border.width: 1
        border.color: ib.on ? bar.accentColor : (ibHover.hovered ? bar.accentA(0.45) : Qt.rgba(1, 1, 1, 0.16))
        Behavior on color { ColorAnimation { duration: 140 } }
        Behavior on border.color { ColorAnimation { duration: 140 } }
        Accessible.role: Accessible.Button
        Accessible.name: ib.tip
        AppIcon {
            anchors.centerIn: parent
            source: ib.icon
            iconSize: 16
            color: ib.on ? bar.ink : "#ffffff"
        }
        HoverHandler { id: ibHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: ib.clicked() }
        ToolTip.visible: ibHover.hovered && ib.tip !== ""
        ToolTip.delay: 450
        ToolTip.text: ib.tip
    }

    RowLayout {
        anchors.fill: parent
        spacing: 8

        // Play: the one solid shape on the row
        Rectangle {
            id: playBtn
            Layout.preferredWidth: playRow.implicitWidth + 32
            Layout.preferredHeight: 40
            radius: 10
            color: playHover.hovered ? Qt.lighter(bar.accentColor, 1.1) : bar.accentColor
            scale: playTap.pressed ? 0.96 : 1
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Accessible.role: Accessible.Button
            Accessible.name: playText.text
            Row {
                id: playRow
                anchors.centerIn: parent
                spacing: 8
                AppIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    source: "../assets/icons/media-playback-start-symbolic.svg"
                    iconSize: 15
                    color: bar.ink
                }
                Text {
                    id: playText
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.tr("Phát", "Play")
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.Bold
                    color: bar.ink
                }
            }
            HoverHandler { id: playHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { id: playTap; onTapped: bar.playAllRequested() }
        }
        IconButton {
            icon: "../assets/icons/media-playlist-shuffle-symbolic.svg"
            tip: I18n.tr("Phát ngẫu nhiên", "Shuffle play")
            onClicked: bar.shuffleRequested()
        }

        Item { Layout.fillWidth: true }

        // The sentence, framed like its neighbours so the row keeps one tone
        Rectangle {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredHeight: 40
            Layout.preferredWidth: sentence.implicitWidth + (bar.compactSort ? 22 : 28)
            visible: !bar.hideSort
            radius: 10
            color: "transparent"
            border.width: 1
            border.color: sentenceHover.hovered ? bar.accentA(0.45) : Qt.rgba(1, 1, 1, 0.16)
            Behavior on border.color { ColorAnimation { duration: 140 } }
            HoverHandler { id: sentenceHover }
        Row {
            id: sentence
            anchors.centerIn: parent
            spacing: 6
            AppIcon {
                anchors.verticalCenter: parent.verticalCenter
                source: "../assets/icons/view-sort-symbolic.svg"
                iconSize: 14
                color: "#ffffff"
            }
            Text {
                visible: !bar.compactSort
                anchors.verticalCenter: parent.verticalCenter
                text: I18n.tr("Xếp theo", "Sorted by")
                font.family: Theme.fontFamily
                font.pixelSize: 13
                color: Qt.rgba(1, 1, 1, 0.55)
            }
            RollingWord {
                anchors.verticalCenter: parent.verticalCenter
                text: bar.keyLabel(bar.sortKey)
                onClicked: {
                    var i = bar.keys.indexOf(bar.sortKey);
                    bar.sortKeyRequested(bar.keys[(i + 1) % bar.keys.length]);
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "·"
                font.pixelSize: 13
                color: Qt.rgba(1, 1, 1, 0.4)
            }
            RollingWord {
                anchors.verticalCenter: parent.verticalCenter
                text: bar.dirLabel()
                onClicked: bar.directionToggled()
            }
        }
        }

        // Search folds into its icon; it opens on click or Ctrl+F and closes when empty and blurred
        Rectangle {
            id: searchBox
            Layout.preferredHeight: 40
            Layout.preferredWidth: bar.searchOpen ? Math.min(280, Math.max(150, bar.width * (bar.compactSort ? 0.27 : 0.34))) : 40
            Behavior on Layout.preferredWidth { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            radius: 10
            color: !bar.searchOpen && searchHover.hovered ? bar.accentA(0.12) : "transparent"
            border.width: 1
            border.color: searchInput.activeFocus ? bar.accentA(0.6) : (searchHover.hovered ? bar.accentA(0.45) : Qt.rgba(1, 1, 1, 0.16))
            Behavior on border.color { ColorAnimation { duration: 140 } }
            clip: true
            HoverHandler { id: searchHover; cursorShape: bar.searchOpen ? Qt.IBeamCursor : Qt.PointingHandCursor }
            TapHandler { onTapped: searchInput.forceActiveFocus() }
            ToolTip.visible: !bar.searchOpen && searchHover.hovered
            ToolTip.delay: 450
            ToolTip.text: I18n.tr("Tìm (Ctrl+F)", "Search (Ctrl+F)")

            AppIcon {
                id: searchIcon
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                source: "../assets/icons/system-search-symbolic.svg"
                iconSize: 16
                color: searchInput.activeFocus ? bar.accentColor : "#ffffff"
            }
            TextInput {
                id: searchInput
                anchors.left: searchIcon.right
                anchors.leftMargin: 10
                anchors.right: clearBtn.visible ? clearBtn.left : parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                opacity: bar.searchOpen ? 1 : 0
                text: bar.searchQuery
                onTextEdited: bar.searchEdited(text)
                font.family: Theme.fontFamily
                font.pixelSize: 13
                color: Theme.textPrimary
                selectionColor: bar.accentA(0.45)
                selectedTextColor: "#ffffff"
                clip: true
                Keys.onEscapePressed: { bar.searchEdited(""); searchInput.focus = false; }
                Accessible.name: placeholder.text
                Text {
                    id: placeholder
                    anchors.verticalCenter: parent.verticalCenter
                    // preeditText: a word still being composed by the input method (Telex/VNI) is not in text yet
                    visible: searchInput.text === "" && searchInput.preeditText === ""
                    text: bar.searchPlaceholder
                    font: searchInput.font
                    color: Qt.rgba(1, 1, 1, 0.5)
                    elide: Text.ElideRight
                    width: parent.width
                }
            }
            Rectangle {
                id: clearBtn
                visible: bar.searchQuery !== ""
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 24; height: 24; radius: 6
                color: clearHover.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                AppIcon {
                    anchors.centerIn: parent
                    source: "../assets/icons/window-close-symbolic.svg"
                    iconSize: 11
                    color: "#ffffff"
                }
                HoverHandler { id: clearHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: bar.searchEdited("") }
            }
        }

        IconButton {
            icon: "../assets/icons/selection-mode-symbolic.svg"
            tip: bar.selectionMode ? I18n.tr("Xong", "Done") : I18n.tr("Chọn nhiều bài", "Select songs")
            on: bar.selectionMode
            onClicked: bar.selectionToggled()
        }
    }
}
