import QtQuick
import QtQuick.Layouts
import "."
import "notch_search.js" as NS

// The center notch's row while searching: the source pill (opens NotchSourceMenu), the query
// field and a clear button. State lives in NotchSearchResults (ctl).
Item {
    id: root

    property Item ctl: null
    property color accentColor: Theme.accent
    property bool menuOpen: false
    property bool showBack: false       // picking a song for a note: a way back to the note
    signal backRequested()
    readonly property Item sourcePill: pill

    signal closeRequested()
    signal sourceMenuRequested()

    function focusInput() { input.forceActiveFocus(); input.selectAll(); }
    function blurInput() { input.focus = false; }

    Connections {
        target: root.ctl
        function onQueryChanged() {
            if (input.preeditText === "" && input.text !== root.ctl.query) input.text = root.ctl.query;
        }
    }

    readonly property var src: ctl ? NS.sourceOf(ctl.source) : NS.SOURCES[0]

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 6
        anchors.rightMargin: 6
        spacing: 8

        Rectangle {
            visible: root.showBack
            Layout.preferredWidth: 24
            Layout.preferredHeight: 24
            radius: 7
            color: backHover.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.22) : "transparent"
            Behavior on color { ColorAnimation { duration: 140 } }
            HoverHandler { id: backHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.backRequested() }
            AppIcon {
                anchors.centerIn: parent
                source: "../assets/icons/go-previous-symbolic.svg"
                iconSize: 14
                color: "#ffffff"
                opacity: backHover.hovered ? 1 : 0.75
            }
        }

        Rectangle {
            id: pill
            Layout.preferredHeight: 26
            Layout.preferredWidth: pillRow.implicitWidth + 18
            radius: 13
            // no capsule of its own: it sits on the notch's black like the nav icons, and only
            // tints while hovered or while its list is open
            // tints over black read muddy: a hairline while its list is open, honey on hover
            color: "transparent"
            border.width: 1
            border.color: pillHover.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45)
                : root.menuOpen ? Qt.rgba(1, 1, 1, 0.16) : "transparent"
            Behavior on Layout.preferredWidth { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            HoverHandler { id: pillHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.sourceMenuRequested() }
            Row {
                id: pillRow
                anchors.verticalCenter: parent.verticalCenter
                x: 6
                spacing: 6
                SourceMark { anchors.verticalCenter: parent.verticalCenter; source: root.src }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.ctl ? root.ctl.sourceLabel(root.ctl.source) : ""
                    color: "#ffffff"
                    font.pixelSize: 12; font.weight: Font.DemiBold
                }
                AppIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    source: "../assets/icons/material/ms-expand_more.svg"
                    iconSize: 14
                    color: "#ffffff"
                    opacity: 0.75
                    rotation: root.menuOpen ? 180 : 0
                    Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                }
            }
        }

        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 14
            Layout.leftMargin: -2
            color: "#ffffff"
            opacity: 0.16
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            TextInput {
                id: input
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                color: "#ffffff"
                selectionColor: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.5)
                selectedTextColor: "#ffffff"
                font.pixelSize: 14
                clip: true
                // no binding to ctl.query: writing text back mid-composition throws away what the
                // input method is building (Telex), so outside changes come in through Connections
                Component.onCompleted: text = root.ctl ? root.ctl.query : ""
                // displayText also holds what the input method is still composing (Telex "e"
                // waits for its tone mark), so the search follows every key, not just committed text
                onDisplayTextChanged: if (root.ctl && activeFocus && root.ctl.query !== displayText) root.ctl.query = displayText
                Keys.onEscapePressed: root.closeRequested()
                Keys.onReturnPressed: if (root.ctl) root.ctl.runNow()
                Keys.onEnterPressed: if (root.ctl) root.ctl.runNow()
            }
            Text {
                anchors.fill: input
                verticalAlignment: Text.AlignVCenter
                visible: input.displayText.length === 0
                text: root.ctl && root.ctl.source === "local"
                      ? I18n.tr("Tìm bài đã tải về", "Search your downloads")
                      : I18n.tr("Tìm bài hát, nghệ sĩ", "Search songs, artists")
                color: "#ffffff"
                opacity: 0.45
                font.pixelSize: 14
                elide: Text.ElideRight
            }
        }

        Rectangle {
            Layout.preferredWidth: 22
            Layout.preferredHeight: 22
            radius: 11
            visible: input.displayText.length > 0
            color: clearHover.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.22) : "transparent"
            HoverHandler { id: clearHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: { input.clear(); if (root.ctl) root.ctl.clear(); input.forceActiveFocus(); } }
            AppIcon {
                anchors.centerIn: parent
                source: "../assets/icons/material/ms-close.svg"
                iconSize: 14
                color: "#ffffff"
                opacity: clearHover.hovered ? 1 : 0.7
            }
        }
    }
}
