import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import QtQuick.Effects
import "."

// Full-Card Velvet Atmosphere Friend Story Modal:
// - Continuous MultiEffect blur from the attached track cover (or friend's avatar when empty)
//   flowing top-to-bottom with zero hard horizontal split seam
// - Single author identity with two-tier jade presence ring matching FriendsPulseBar
// - Pure unmarred 88x88 cover art at rest; Play/Pause chip reveals gently on hover
// - Crisp 22px paired-quote typography + balanced Rule-8 social actions (Listen Along / Invite / Mixtape)
Item {
    id: root
    anchors.fill: parent
    z: 9999
    visible: opacity > 0.001
    opacity: isOpen ? 1.0 : 0.0
    enabled: isOpen
    focus: isOpen

    readonly property bool liteMode: typeof win !== "undefined" && win && Boolean(win.liteMode)

    Behavior on opacity {
        NumberAnimation { duration: root.liteMode ? 1 : 180; easing.type: Easing.OutCubic }
    }

    Keys.onEscapePressed: root.close()
    Keys.onLeftPressed: root.prevStory()
    Keys.onRightPressed: root.nextStory()

    property bool isOpen: false
    property var friendsNotes: []
    property int currentIndex: 0
    property color accentColor: (typeof win !== "undefined" && win.accentColor) ? win.accentColor : Theme.accent
    property Item backgroundSourceItem: null
    property bool canInvite: false
    property string myTrackTitle: ""

    signal listenAlongRequested(var friendData)
    signal inviteRequested(var friendData)
    signal giftMixtapeRequested(var friendData)
    signal playTrackRequested(var track)

    function resolveImageUrl(raw) {
        if (!raw) return "";
        var s = String(raw).trim();
        if (!s) return "";
        return (s.startsWith("/") && !s.startsWith("file://")) ? ("file://" + s) : s;
    }

    function validColor(c) {
        return c && String(c).trim() !== "" && String(c) !== "transparent" && String(c) !== "#00000000";
    }

    function escapeHtml(s) {
        return String(s || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    function parseNowPlaying(raw) {
        if (!raw) return null;
        if (typeof raw === "string") {
            var trimmed = raw.trim();
            if (trimmed.startsWith("{")) {
                try {
                    var parsed = JSON.parse(trimmed);
                    if (parsed && (parsed.title || parsed.name) && parsed.is_playing !== false) return parsed;
                } catch (_) {}
            }
            return trimmed.length > 0 ? { title: trimmed, name: trimmed, is_playing: true } : null;
        }
        if (typeof raw === "object") {
            if ((raw.title || raw.name) && raw.is_playing !== false) return raw;
        }
        return null;
    }

    readonly property var currentFriend: (friendsNotes && friendsNotes.length > currentIndex && currentIndex >= 0) ? friendsNotes[currentIndex] : null
    readonly property string friendName: currentFriend ? (currentFriend.user_name || currentFriend.name || I18n.tr("Bạn bè", "Friend")) : I18n.tr("Bạn bè", "Friend")
    readonly property string friendAvatar: currentFriend ? resolveImageUrl(currentFriend.avatar_url || currentFriend.avatar || "") : ""
    readonly property bool isFriendOnline: Boolean(currentFriend && currentFriend.is_online)
    readonly property var liveTrack: currentFriend ? parseNowPlaying(currentFriend.now_playing) : null
    readonly property bool isLiveActive: isFriendOnline && liveTrack !== null
    readonly property string liveTrackTitle: liveTrack ? String(liveTrack.title || liveTrack.name || "").trim() : ""

    readonly property string noteText: currentFriend ? String(currentFriend.note_text || "").trim() : ""
    readonly property var attachedTrack: (currentFriend && currentFriend.track && (currentFriend.track.title || currentFriend.track.name || currentFriend.track.id))
        ? currentFriend.track : null
    readonly property bool hasTrack: attachedTrack !== null
    readonly property bool hasNoteContent: noteText.length > 0 || hasTrack
    readonly property string trackTitle: attachedTrack ? String(attachedTrack.title || attachedTrack.name || "").trim() : ""
    readonly property string trackArtist: attachedTrack ? String(attachedTrack.artist || "").trim() : ""
    readonly property string attachedCover: {
        var srcTrk = attachedTrack || liveTrack;
        if (!srcTrk) return "";
        var cov = srcTrk.cover || srcTrk.image || srcTrk.thumbnail || srcTrk.artUrl || "";
        if (!cov && srcTrk.videoId) cov = "https://i.ytimg.com/vi/" + srcTrk.videoId + "/hqdefault.jpg";
        return resolveImageUrl(cov);
    }
    // Use album cover for atmosphere when available; fall back to friend's avatar so empty profiles stay warm
    readonly property string ambientImageUrl: attachedCover.length > 0 ? attachedCover : friendAvatar
    readonly property color heroAccent: {
        if (attachedTrack && validColor(attachedTrack.accent_color)) return attachedTrack.accent_color;
        if (liveTrack && validColor(liveTrack.accent_color)) return liveTrack.accent_color;
        if (currentFriend && validColor(currentFriend.accent_color)) return currentFriend.accent_color;
        return root.accentColor;
    }

    readonly property bool isThisTrackLoaded: {
        if (!attachedTrack || typeof win === "undefined" || !win.currentTrack) return false;
        var curId = String(win.currentTrack.videoId || win.currentTrack.id || "").replace(/^yt_/, "");
        var attId = String(attachedTrack.videoId || attachedTrack.id || "").replace(/^yt_/, "");
        if (curId && attId && curId === attId) return true;
        var curPath = String(win.currentTrack.path || win.currentTrack.file_path || "");
        var attPath = String(attachedTrack.path || attachedTrack.file_path || "");
        if (curPath && attPath && curPath === attPath) return true;
        var curTitle = String(win.currentTrack.title || win.currentTrack.name || "").trim().toLowerCase();
        var attTitle = String(attachedTrack.title || attachedTrack.name || "").trim().toLowerCase();
        return curTitle.length > 0 && curTitle === attTitle;
    }
    readonly property bool isThisTrackPlaying: isThisTrackLoaded && typeof win !== "undefined" && Boolean(win.isPlaying)

    function openWithIndex(idx) {
        if (friendsNotes && idx >= 0 && idx < friendsNotes.length) currentIndex = idx;
        else currentIndex = 0;
        isOpen = true;
    }

    function openWithFriend(friend) {
        if (!friendsNotes || friendsNotes.length === 0) {
            friendsNotes = friend ? [friend] : [];
            currentIndex = 0;
        } else {
            var found = -1;
            for (var i = 0; i < friendsNotes.length; i++) {
                if (friendsNotes[i].user_email === friend.user_email) {
                    found = i;
                    break;
                }
            }
            if (found >= 0) currentIndex = found;
            else {
                friendsNotes.push(friend);
                currentIndex = friendsNotes.length - 1;
            }
        }
        isOpen = true;
    }

    function close() { isOpen = false; }
    function nextStory() { if (currentIndex < friendsNotes.length - 1) currentIndex++; }
    function prevStory() { if (currentIndex > 0) currentIndex--; }

    function formatTimeAgo(isoStr) {
        if (!isoStr || isoStr === 0 || isoStr === "0") return "";
        try {
            var d = new Date(isoStr);
            if (isNaN(d.getTime())) return "";
            var diffSec = Math.floor((Date.now() - d.getTime()) / 1000);
            if (diffSec < 60) return I18n.tr("Vừa xong", "Just now");
            var diffMin = Math.floor(diffSec / 60);
            if (diffMin < 60) return diffMin + I18n.tr(" phút trước", "m ago");
            var diffHours = Math.floor(diffMin / 60);
            if (diffHours < 24) return diffHours + I18n.tr(" giờ trước", "h ago");
            return Math.floor(diffHours / 24) + I18n.tr(" ngày trước", "d ago");
        } catch (e) {
            return I18n.tr("Hôm nay", "Today");
        }
    }

    property bool inviteSent: false
    onCurrentFriendChanged: inviteSent = false

    // Shared two-tier jade presence avatar (matches FriendsPulseBar)
    component PresenceAvatar: Item {
        id: pav
        property real size: 34
        property bool online: false
        property bool listening: false
        property string src: ""
        property string initials: ""

        width: size
        height: size
        Layout.preferredWidth: size
        Layout.preferredHeight: size

        Rectangle {
            visible: pav.listening
            anchors.fill: parent
            anchors.margins: -3
            radius: (pav.size + 6) / 2
            color: "transparent"
            border.width: 2
            border.color: Qt.rgba(63 / 255, 208 / 255, 146 / 255, 0.16)
        }

        Rectangle {
            anchors.fill: parent
            radius: pav.size / 2
            color: "transparent"
            border.width: pav.online ? 1.5 : 1
            border.color: pav.listening
                ? "#3fd092"
                : (pav.online ? Qt.rgba(63 / 255, 208 / 255, 146 / 255, 0.76) : Qt.rgba(1, 1, 1, 0.22))
        }

        RoundedImage {
            anchors.fill: parent
            anchors.margins: 3
            radius: Math.max(4, (pav.size - 6) / 2)
            source: pav.src
            sourceSize: Qt.size(Math.round(pav.size * 2), Math.round(pav.size * 2))
            initialsText: pav.initials
            fallbackIcon: "../assets/icons/contact-new-symbolic.svg"
            fallbackIconColor: root.accentColor
        }
    }

    // Dismiss backdrop
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.58)

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    // Center row: Left arrow + Seamless Velvet Card + Right arrow
    Row {
        anchors.centerIn: parent
        spacing: 20

        NavArrowButton {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.friendsNotes && root.friendsNotes.length > 1
            direction: "left"
            accentColor: root.accentColor
            btnSize: 38
            iconSize: 15
            canScroll: root.currentIndex > 0
            onClicked: root.prevStory()
        }

        Item {
            id: dialogCard
            width: 408
            height: Math.max(196, Math.min(480, mainCol.implicitHeight + 42))
            z: 2

            readonly property real cardRadius: 20

            scale: root.isOpen ? 1.0 : 0.95
            Behavior on scale { NumberAnimation { duration: root.liteMode ? 1 : 200; easing.type: Easing.OutExpo } }
            Behavior on height { NumberAnimation { duration: root.liteMode ? 1 : 180; easing.type: Easing.OutExpo } }

            // Solid dark foundation
            Rectangle {
                anchors.fill: parent
                radius: dialogCard.cardRadius
                color: "#100e0d"
                z: 0
            }

            // Rounded corner mask — FBO allocated only while modal is visible (0 VRAM when closed)
            Item {
                id: cardCornerMask
                anchors.fill: parent
                visible: false
                layer.enabled: root.visible

                Rectangle {
                    anchors.fill: parent
                    radius: dialogCard.cardRadius
                    color: "#ffffff"
                }
            }

            // Seamless Full-Card Liquid Warp Cover / Avatar Atmosphere (0% idle GPU when paused/offline)
            Item {
                id: ambientSurface
                anchors.fill: parent
                z: 1
                layer.enabled: root.visible
                layer.smooth: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: cardCornerMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }

                LiquidWarpBackdrop {
                    anchors.fill: parent
                    source: root.ambientImageUrl
                    running: root.isOpen && root.visible && !root.liteMode && (root.isThisTrackPlaying || root.isLiveActive)
                    zoom: 1.85
                    darkScrim: 0.0
                    opacity: root.ambientImageUrl.length > 0 ? (root.hasNoteContent ? 0.30 : 0.22) : 0.0
                    Behavior on opacity { NumberAnimation { duration: root.liteMode ? 1 : 280; easing.type: Easing.OutQuad } }
                }

                Rectangle {
                    visible: root.ambientImageUrl.length === 0
                    anchors.fill: parent
                    color: Qt.rgba(root.heroAccent.r, root.heroAccent.g, root.heroAccent.b, 0.06)
                }

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(0.055, 0.052, 0.055, 0.54) }
                        GradientStop { position: 0.55; color: Qt.rgba(0.048, 0.046, 0.050, 0.76) }
                        GradientStop { position: 1.0; color: Qt.rgba(0.042, 0.040, 0.044, 0.89) }
                    }
                }
            }

            // Crisp 1px surface rim
            Rectangle {
                anchors.fill: parent
                radius: dialogCard.cardRadius
                color: "transparent"
                border.color: Qt.rgba(1, 1, 1, 0.14)
                border.width: 1
                z: 20
            }

            MouseArea {
                anchors.fill: parent
                z: 3
                onClicked: mouse => { mouse.accepted = true; }
            }

            ColumnLayout {
                id: mainCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                anchors.topMargin: 20
                spacing: 0
                z: 5

                // 1. Header Row: Single Author (when note exists) OR Quiet Kicker (when empty) + Frameless Close
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 11

                    PresenceAvatar {
                        visible: root.hasNoteContent
                        size: 34
                        online: root.isFriendOnline
                        listening: root.isLiveActive
                        src: root.friendAvatar
                        initials: root.friendName
                    }

                    ColumnLayout {
                        visible: root.hasNoteContent
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: root.friendName
                            color: "#ffffff"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: {
                                var ago = root.formatTimeAgo(root.currentFriend ? root.currentFriend.created_at : "");
                                if (root.isLiveActive) {
                                    return ago ? (ago + " · " + I18n.tr("Đang phát nhạc", "Listening now")) : I18n.tr("Đang phát nhạc", "Listening now");
                                }
                                if (root.isFriendOnline) {
                                    return ago ? (ago + " · " + I18n.tr("Trực tuyến", "Online")) : I18n.tr("Trực tuyến", "Online");
                                }
                                return ago || I18n.tr("Hôm nay", "Today");
                            }
                            color: root.isLiveActive ? "#3fd092" : Qt.rgba(1, 1, 1, 0.50)
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    Text {
                        visible: !root.hasNoteContent
                        Layout.fillWidth: true
                        text: I18n.tr("Hồ sơ bạn bè", "Friend profile")
                        color: Qt.rgba(1, 1, 1, 0.46)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }

                    Text {
                        visible: root.friendsNotes && root.friendsNotes.length > 1
                        text: (root.currentIndex + 1) + " / " + root.friendsNotes.length
                        color: Qt.rgba(1, 1, 1, 0.36)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }

                    Rectangle {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        radius: 14
                        color: closeHover.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                        Behavior on color { ColorAnimation { duration: root.liteMode ? 1 : 120 } }

                        HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.close() }

                        AppIcon {
                            anchors.centerIn: parent
                            source: "../assets/icons/window-close-symbolic.svg"
                            iconSize: 12
                            color: closeHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.56)
                        }
                    }
                }

                // 2A. Attached Track Jacket: pure 88x88 cover at rest, Play/Pause reveals gently on hover
                RowLayout {
                    visible: root.hasTrack
                    Layout.fillWidth: true
                    Layout.topMargin: 18
                    spacing: 15

                    Item {
                        Layout.preferredWidth: 88
                        Layout.preferredHeight: 88

                        HoverHandler { id: fCoverHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                if (!root.attachedTrack) return;
                                if (root.isThisTrackLoaded && typeof win !== "undefined") win.togglePlay();
                                else root.playTrackRequested(root.attachedTrack);
                            }
                        }

                        RoundedImage {
                            anchors.fill: parent
                            radius: 12
                            source: root.attachedCover
                            sourceSize: Qt.size(176, 176)
                            fillMode: Image.PreserveAspectCrop
                            autoCropBlackBars: true
                            asynchronous: true
                            borderColor: fCoverHover.hovered
                                ? Qt.rgba(1, 1, 1, 0.30)
                                : Qt.rgba(1, 1, 1, 0.14)
                            borderWidth: 1
                            fallbackIcon: "../assets/icons/media-optical-audio-symbolic.svg"
                            fallbackIconSize: 26
                            fallbackIconColor: root.heroAccent
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 12
                            color: Qt.rgba(0, 0, 0, 0.44)
                            opacity: fCoverHover.hovered ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: root.liteMode ? 1 : 150 } }

                            Rectangle {
                                width: 34
                                height: 34
                                radius: 10
                                anchors.centerIn: parent
                                color: root.heroAccent
                                scale: (!root.liteMode && fCoverHover.hovered) ? 1.0 : 0.86
                                Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutExpo } }

                                AppIcon {
                                    anchors.centerIn: parent
                                    source: root.isThisTrackPlaying
                                        ? "../assets/icons/media-playback-pause-symbolic.svg"
                                        : "../assets/icons/media-playback-start-symbolic.svg"
                                    iconSize: 13
                                    color: "#14100a"
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 4

                        Text {
                            Layout.fillWidth: true
                            text: root.trackTitle
                            color: root.isThisTrackPlaying ? root.heroAccent : "#ffffff"
                            font.family: Theme.fontFamily
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            lineHeight: 1.22
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            Behavior on color { ColorAnimation { duration: root.liteMode ? 1 : 180 } }
                        }

                        Text {
                            visible: root.trackArtist.length > 0
                            Layout.fillWidth: true
                            text: root.trackArtist
                            color: Qt.rgba(1, 1, 1, 0.60)
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }
                }

                // 2B. Compact Friend Identity Hero (when no note — single avatar on soft avatar-blurred velvet)
                RowLayout {
                    visible: !root.hasNoteContent
                    Layout.fillWidth: true
                    Layout.topMargin: 16
                    spacing: 14

                    PresenceAvatar {
                        size: 58
                        online: root.isFriendOnline
                        listening: root.isLiveActive
                        src: root.friendAvatar
                        initials: root.friendName
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            Layout.fillWidth: true
                            text: root.friendName
                            color: "#ffffff"
                            font.family: Theme.fontFamily
                            font.pixelSize: 18
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }

                        Row {
                            visible: root.isLiveActive && root.liveTrackTitle.length > 0
                            Layout.fillWidth: true
                            spacing: 6

                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 1.5
                                height: 9
                                Rectangle { width: 2; height: 5; radius: 1; anchors.bottom: parent.bottom; color: "#3fd092" }
                                Rectangle { width: 2; height: 9; radius: 1; anchors.bottom: parent.bottom; color: "#3fd092" }
                                Rectangle { width: 2; height: 4; radius: 1; anchors.bottom: parent.bottom; color: "#3fd092" }
                            }

                            Text {
                                width: Math.max(60, parent.width - 18)
                                text: I18n.tr("Đang nghe · ", "Listening · ") + root.liveTrackTitle
                                color: "#3fd092"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            visible: !(root.isLiveActive && root.liveTrackTitle.length > 0)
                            Layout.fillWidth: true
                            text: (root.isFriendOnline ? I18n.tr("Đang trực tuyến", "Online") : I18n.tr("Ngoại tuyến", "Offline"))
                                + " · " + I18n.tr("Chưa đăng ghi chú", "No note yet")
                            color: root.isFriendOnline ? Qt.rgba(63 / 255, 208 / 255, 146 / 255, 0.85) : Qt.rgba(1, 1, 1, 0.52)
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }
                }

                // 3. Emotional Centerpiece: Crisp 22px Paired-Quote Note
                Text {
                    visible: root.noteText.length > 0
                    Layout.fillWidth: true
                    Layout.topMargin: root.hasTrack ? 22 : 20
                    textFormat: Text.StyledText
                    text: "<font color='#66ffffff'>\u201C</font>" + root.escapeHtml(root.noteText) + "<font color='#66ffffff'>\u201D</font>"
                    color: "#ffffff"
                    font.family: Theme.fontFamily
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                    lineHeight: 1.30
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                }

                // Live listening indicator when friend ALSO has a note
                RowLayout {
                    visible: root.hasNoteContent && root.isLiveActive && root.liveTrackTitle.length > 0
                    Layout.fillWidth: true
                    Layout.topMargin: 14
                    spacing: 7

                    Row {
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 1.5
                        height: 9
                        Rectangle { width: 2; height: 5; radius: 1; anchors.bottom: parent.bottom; color: "#3fd092" }
                        Rectangle { width: 2; height: 9; radius: 1; anchors.bottom: parent.bottom; color: "#3fd092" }
                        Rectangle { width: 2; height: 4; radius: 1; anchors.bottom: parent.bottom; color: "#3fd092" }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: I18n.tr("Đang phát: ", "Listening now: ") + root.liveTrackTitle
                        color: "#3fd092"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                }

                // Warm contextual line when friend has no note
                Text {
                    visible: !root.hasNoteContent
                    Layout.fillWidth: true
                    Layout.topMargin: 16
                    textFormat: Text.StyledText
                    text: {
                        if (root.isLiveActive && root.liveTrackTitle.length > 0) {
                            return I18n.tr(
                                "Bấm <font color='#ffffff'><b>Nghe cùng ngay</b></font> để đồng bộ nhạc theo " + root.escapeHtml(root.friendName) + ", hoặc gửi tặng một cuộn băng 5–10 bài.",
                                "Tap <font color='#ffffff'><b>Listen along</b></font> to sync with " + root.escapeHtml(root.friendName) + ", or gift a 5–10 track mixtape."
                            );
                        }
                        if (root.canInvite && root.myTrackTitle.length > 0) {
                            return I18n.tr(
                                "Đang phát trên máy bạn: <font color='#ffffff'><b>" + root.escapeHtml(root.myTrackTitle) + "</b></font>. Mời " + root.escapeHtml(root.friendName) + " vào nghe chung hoặc thu tặng một cuộn băng.",
                                "Playing here: <font color='#ffffff'><b>" + root.escapeHtml(root.myTrackTitle) + "</b></font>. Invite " + root.escapeHtml(root.friendName) + " to listen along or gift a mixtape."
                            );
                        }
                        return I18n.tr(
                            "Chọn 5 đến 10 bài, viết kèm vài dòng tay để gửi tặng " + root.escapeHtml(root.friendName) + " một cuộn băng cát-xét.",
                            "Pick 5 to 10 songs with a short handwritten note to gift " + root.escapeHtml(root.friendName) + " a mixtape."
                        );
                    }
                    color: Qt.rgba(1, 1, 1, 0.58)
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    lineHeight: 1.42
                    wrapMode: Text.Wrap
                }

                // 4. Balanced Action Row (zero horizontal divider line, concentric inner accent badge)
                RowLayout {
                    visible: root.currentFriend !== null
                    Layout.fillWidth: true
                    Layout.topMargin: 22
                    spacing: 9

                    // Primary 1: Listen Along (solid accent — earned live social CTA)
                    Rectangle {
                        visible: root.isLiveActive
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        radius: 11
                        color: listenHover.hovered ? Qt.lighter(root.accentColor, 1.07) : root.accentColor
                        scale: (!root.liteMode && listenTap.pressed) ? 0.98 : 1.0
                        Behavior on color { ColorAnimation { duration: root.liteMode ? 1 : 120 } }
                        Behavior on scale { NumberAnimation { duration: root.liteMode ? 1 : 90; easing.type: Easing.OutCubic } }

                        HoverHandler { id: listenHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            id: listenTap
                            onTapped: {
                                var f = root.currentFriend;
                                root.close();
                                if (f) root.listenAlongRequested(f);
                            }
                        }

                        Row {
                            anchors.centerIn: parent
                            spacing: 7

                            AppIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                source: "../assets/icons/media-playback-start-symbolic.svg"
                                iconSize: 12
                                color: "#14100a"
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: I18n.tr("Nghe cùng ngay", "Listen along")
                                color: "#14100a"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                        }
                    }

                    // Primary 2: Invite to my track (concentric inner accent icon tile inside hairline frame)
                    Rectangle {
                        visible: !root.isLiveActive && root.canInvite
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        radius: 11
                        color: root.inviteSent
                            ? "transparent"
                            : (inviteHover.hovered ? Qt.rgba(root.heroAccent.r, root.heroAccent.g, root.heroAccent.b, 0.14) : "transparent")
                        border.width: 1
                        border.color: root.inviteSent
                            ? Qt.rgba(63 / 255, 208 / 255, 146 / 255, 0.55)
                            : (inviteHover.hovered
                                ? Qt.rgba(root.heroAccent.r, root.heroAccent.g, root.heroAccent.b, 0.54)
                                : Qt.rgba(1, 1, 1, 0.16))
                        scale: (!root.liteMode && !root.inviteSent && inviteTap.pressed) ? 0.98 : 1.0
                        Behavior on color { ColorAnimation { duration: root.liteMode ? 1 : 140 } }
                        Behavior on border.color { ColorAnimation { duration: root.liteMode ? 1 : 140 } }
                        Behavior on scale { NumberAnimation { duration: root.liteMode ? 1 : 90; easing.type: Easing.OutCubic } }

                        HoverHandler { id: inviteHover; cursorShape: root.inviteSent ? Qt.ArrowCursor : Qt.PointingHandCursor }
                        TapHandler {
                            id: inviteTap
                            enabled: !root.inviteSent
                            onTapped: {
                                root.inviteSent = true;
                                root.inviteRequested(root.currentFriend);
                            }
                        }

                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 7
                            spacing: 9

                            Rectangle {
                                width: 24
                                height: 24
                                radius: 7
                                anchors.verticalCenter: parent.verticalCenter
                                color: root.inviteSent ? "#3fd092" : root.heroAccent

                                AppIcon {
                                    anchors.centerIn: parent
                                    source: root.inviteSent
                                        ? "../assets/icons/emblem-ok-symbolic.svg"
                                        : "../assets/icons/system-users-symbolic.svg"
                                    iconSize: 12
                                    color: "#14100a"
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.inviteSent
                                    ? I18n.tr("Đã gửi lời mời", "Invitation sent")
                                    : I18n.tr("Mời nghe cùng", "Invite to listen")
                                color: root.inviteSent ? "#3fd092" : "#ffffff"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                        }
                    }

                    // Mixtape action: clean hairline secondary (or concentric badge when sole action)
                    Rectangle {
                        readonly property bool isSole: !root.isLiveActive && !root.canInvite
                        Layout.fillWidth: isSole
                        Layout.preferredWidth: isSole ? -1 : (mixRow.implicitWidth + 24)
                        Layout.preferredHeight: 38
                        radius: 11
                        color: mixHover.hovered ? Qt.rgba(root.heroAccent.r, root.heroAccent.g, root.heroAccent.b, 0.14) : "transparent"
                        border.width: 1
                        border.color: mixHover.hovered
                            ? Qt.rgba(root.heroAccent.r, root.heroAccent.g, root.heroAccent.b, 0.52)
                            : Qt.rgba(1, 1, 1, 0.16)
                        scale: (!root.liteMode && mixTap.pressed) ? 0.98 : 1.0
                        Behavior on color { ColorAnimation { duration: root.liteMode ? 1 : 140 } }
                        Behavior on border.color { ColorAnimation { duration: root.liteMode ? 1 : 140 } }
                        Behavior on scale { NumberAnimation { duration: root.liteMode ? 1 : 90; easing.type: Easing.OutCubic } }

                        HoverHandler { id: mixHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            id: mixTap
                            onTapped: {
                                var f = root.currentFriend;
                                root.close();
                                if (f) root.giftMixtapeRequested(f);
                            }
                        }

                        Row {
                            id: mixRow
                            anchors.centerIn: parent
                            spacing: 7

                            AppIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                source: "../assets/icons/mixtape-symbolic.svg"
                                iconSize: 15
                                color: mixHover.hovered ? root.heroAccent : Qt.rgba(1, 1, 1, 0.80)
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: parent.parent.isSole
                                    ? I18n.tr("Thu cuộn băng tặng " + root.friendName, "Record mixtape for " + root.friendName)
                                    : I18n.tr("Tặng băng", "Gift tape")
                                color: mixHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.88)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }
                        }
                    }
                }
            }
        }

        NavArrowButton {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.friendsNotes && root.friendsNotes.length > 1
            direction: "right"
            accentColor: root.accentColor
            btnSize: 38
            iconSize: 15
            canScroll: root.currentIndex < (root.friendsNotes ? root.friendsNotes.length - 1 : 0)
            onClicked: root.nextStory()
        }
    }
}
