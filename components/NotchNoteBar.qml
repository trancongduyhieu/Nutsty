import QtQuick
import QtQuick.Layouts
import "."

// The center notch's row while writing a 24-hour note: your face, the line itself, the song that
// goes with it, and Post. Picking another song hands the row to the notch search (TopHeaderBar).
Item {
    id: root

    property color accentColor: Theme.accent
    property string avatar: ""
    property string userName: ""
    property var track: null            // the song attached to the note, or null
    property int maxLength: 60
    property string text: ""            // the line as typed, input method text included

    signal postRequested()
    signal pickSongRequested()
    signal clearSongRequested()
    signal closeRequested()

    readonly property string clean: text.replace(/[\r\n]+/g, " ").trim()
    readonly property bool tooLong: clean.length > maxLength
    readonly property bool canPost: !tooLong && (clean.length > 0 || track !== null)

    function focusInput() { input.forceActiveFocus(); input.cursorPosition = input.text.length; }
    function blurInput() { input.focus = false; }
    function setText(t) { input.text = t; root.text = t; }

    readonly property color hair: Qt.rgba(1, 1, 1, 0.07)
    function tint(a) { return Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, a); }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        spacing: 10

        RoundedImage {
            Layout.preferredWidth: 22
            Layout.preferredHeight: 22
            radius: 11
            source: root.avatar
            initialsText: root.userName
            initialsBackground: root.tint(0.26)
            sourceSize: Qt.size(64, 64)
            borderWidth: 1
            borderColor: root.tint(0.45)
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
                selectionColor: root.tint(0.5)
                selectedTextColor: "#ffffff"
                font.family: Theme.fontFamily
                font.pixelSize: 15
                font.weight: Font.Medium
                clip: true
                // displayText carries what the input method is still composing (Telex), so the
                // counter and Post follow every key
                onDisplayTextChanged: root.text = displayText
                Keys.onEscapePressed: root.closeRequested()
                Keys.onReturnPressed: if (root.canPost) root.postRequested()
                Keys.onEnterPressed: if (root.canPost) root.postRequested()
            }
            Text {
                anchors.fill: input
                verticalAlignment: Text.AlignVCenter
                visible: input.displayText.length === 0
                text: I18n.tr("Đang nghĩ gì? Bạn bè thấy trong 24 giờ", "What's on your mind? Friends see it for 24 hours")
                color: "#ffffff"
                opacity: 0.5
                font.family: Theme.fontFamily
                font.pixelSize: 15
                elide: Text.ElideRight
            }
        }

        // the count only shows near the limit; over it, it turns rose and Post waits
        Text {
            visible: root.clean.length >= root.maxLength - 12
            text: root.tooLong ? "-" + (root.clean.length - root.maxLength) : String(root.maxLength - root.clean.length)
            color: root.tooLong ? "#fb7185" : "#ffffff"
            opacity: root.tooLong ? 1 : 0.55
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }

        // the song: tap to pick another, the cross sends the note without one
        Rectangle {
            id: chip
            Layout.preferredHeight: 24
            Layout.preferredWidth: Math.min(180, chipRow.implicitWidth + 12)
            radius: 7
            // no fill of its own (honey over black reads muddy): a hairline on the notch's black,
            // tinted only while hovered, like the search's source pill
            color: chipHover.hovered ? root.tint(0.14) : "transparent"
            border.width: 1
            border.color: chipHover.hovered ? root.tint(0.45) : Qt.rgba(1, 1, 1, 0.16)
            Behavior on color { ColorAnimation { duration: 140 } }
            HoverHandler { id: chipHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.pickSongRequested() }
            Row {
                id: chipRow
                x: root.track ? 3 : 7
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                RoundedImage {
                    visible: root.track !== null
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18; height: 18
                    radius: 4
                    source: root.track ? (root.track.image || root.track.cover || root.track.thumbnail || "") : ""
                    initialsText: root.track ? (root.track.title || "") : ""
                    sourceSize: Qt.size(48, 48)
                }
                AppIcon {
                    visible: root.track === null
                    anchors.verticalCenter: parent.verticalCenter
                    source: "../assets/icons/material/ms-music_note.svg"
                    iconSize: 14
                    color: root.accentColor
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, 120)
                    text: root.track ? (root.track.title || root.track.name || "") : I18n.tr("Thêm bài hát", "Add a song")
                    color: "#ffffff"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Item {
                    visible: root.track !== null
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16; height: 16
                    HoverHandler { id: dropHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.clearSongRequested() }
                    AppIcon {
                        anchors.centerIn: parent
                        source: "../assets/icons/material/ms-close.svg"
                        iconSize: 12
                        color: "#ffffff"
                        opacity: dropHover.hovered ? 1 : 0.6
                    }
                }
            }
        }

        Rectangle {
            Layout.preferredHeight: 24
            Layout.preferredWidth: postLabel.implicitWidth + 22
            radius: 7
            opacity: root.canPost ? 1 : 0.45
            color: root.canPost ? (postHover.hovered ? Qt.lighter(root.accentColor, 1.08) : root.accentColor) : root.tint(0.22)
            Behavior on color { ColorAnimation { duration: 140 } }
            HoverHandler { id: postHover; cursorShape: root.canPost ? Qt.PointingHandCursor : Qt.ArrowCursor }
            TapHandler { enabled: root.canPost; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.postRequested() }
            Text {
                id: postLabel
                anchors.centerIn: parent
                text: I18n.tr("Đăng", "Post")
                color: root.canPost ? "#14100a" : "#ffffff"
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Bold
            }
        }
    }
}
