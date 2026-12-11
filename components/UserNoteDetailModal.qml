import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import QtQuick.Effects
import QtQuick.Shapes
import "."

// Full-Card Velvet Atmosphere Note Modal:
// - Continuous MultiEffect cover blur flowing top-to-bottom (zero hard horizontal seam)
// - Pure unmarred 88x88 album art at rest; Play/Pause chip reveals gently on hover
// - Breathing 22px paired-quote typography as the clear visual hero (no redundant 24h progress bar)
// - Quiet hairline "Thay ghi chú" + 2-tap confirm Muted-Rose "Xóa"
Item {
    id: root
    anchors.fill: parent
    z: 10007
    visible: opacity > 0.001
    opacity: isOpen ? 1.0 : 0.0
    enabled: isOpen
    focus: isOpen

    readonly property bool liteMode: typeof win !== "undefined" && win && Boolean(win.liteMode)

    Behavior on opacity {
        NumberAnimation { duration: root.liteMode ? 1 : 180; easing.type: Easing.OutCubic }
    }

    Keys.onEscapePressed: root.closeModal()

    property bool isOpen: false
    property var noteData: null
    property string userAvatar: ""
    property string userName: ""
    property color accentColor: (typeof win !== "undefined" && win.accentColor) ? win.accentColor : Theme.accent
    property bool isTrackPlaying: false
    property Item backgroundSourceItem: null
    property bool confirmDeletePending: false
    property real deleteConfirmProgress: 1.0

    signal closeRequested()
    signal changeNoteRequested()
    signal deleteNoteRequested()
    signal playTrackRequested(var track)

    function openModal(data) {
        root.confirmDeletePending = false;
        deleteConfirmReset.stop();
        deleteCountdownAnim.stop();
        root.noteData = data;
        root.isOpen = true;
    }

    function closeModal() {
        root.confirmDeletePending = false;
        deleteConfirmReset.stop();
        deleteCountdownAnim.stop();
        root.isOpen = false;
        root.closeRequested();
    }

    Timer {
        id: deleteConfirmReset
        interval: 3200
        repeat: false
        onTriggered: root.confirmDeletePending = false
    }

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

    function formatExpiryText(isoStr) {
        if (!isoStr) return I18n.tr("Còn 24 giờ", "24h left");
        try {
            var d = new Date(isoStr);
            var diffMs = d.getTime() - Date.now();
            if (isNaN(diffMs)) return I18n.tr("Còn 24 giờ", "24h left");
            if (diffMs <= 0) return I18n.tr("Đã hết hạn", "Expired");
            var diffHours = Math.floor(diffMs / (1000 * 60 * 60));
            var diffMins = Math.floor((diffMs % (1000 * 60 * 60)) / (1000 * 60));
            if (diffHours > 0) return I18n.tr("Còn " + diffHours + " giờ", diffHours + "h left");
            return I18n.tr("Còn " + Math.max(1, diffMins) + " phút", Math.max(1, diffMins) + "m left");
        } catch (e) {
            return I18n.tr("Còn 24 giờ", "24h left");
        }
    }

    function formatTimeAgo(isoStr) {
        if (!isoStr) return I18n.tr("Vừa xong", "Just now");
        try {
            var d = new Date(isoStr);
            if (isNaN(d.getTime())) return I18n.tr("Vừa xong", "Just now");
            var diffSec = Math.floor((Date.now() - d.getTime()) / 1000);
            if (diffSec < 60) return I18n.tr("Vừa xong", "Just now");
            var diffMin = Math.floor(diffSec / 60);
            if (diffMin < 60) return diffMin + I18n.tr(" phút trước", "m ago");
            var diffHours = Math.floor(diffMin / 60);
            if (diffHours < 24) return diffHours + I18n.tr(" giờ trước", "h ago");
            return Math.floor(diffHours / 24) + I18n.tr(" ngày trước", "d ago");
        } catch (e) {
            return I18n.tr("Vừa xong", "Just now");
        }
    }

    readonly property string displayNoteText: root.noteData ? String(root.noteData.note_text || "").trim() : ""
    readonly property var attachedTrack: (root.noteData && root.noteData.track && (root.noteData.track.title || root.noteData.track.name || root.noteData.track.id))
        ? root.noteData.track : null
    readonly property bool hasTrack: attachedTrack !== null
    readonly property string trackTitle: attachedTrack ? String(attachedTrack.title || attachedTrack.name || "").trim() : ""
    readonly property string trackArtist: attachedTrack ? String(attachedTrack.artist || "").trim() : ""
    readonly property string attachedCover: {
        if (!attachedTrack) return "";
        var cov = attachedTrack.cover || attachedTrack.image || attachedTrack.thumbnail || attachedTrack.artUrl || "";
        if (!cov && attachedTrack.videoId) cov = "https://i.ytimg.com/vi/" + attachedTrack.videoId + "/hqdefault.jpg";
        return resolveImageUrl(cov);
    }
    readonly property string ambientImageUrl: attachedCover.length > 0 ? attachedCover : resolveImageUrl(root.userAvatar)
    readonly property color heroAccent: {
        if (attachedTrack && validColor(attachedTrack.accent_color)) return attachedTrack.accent_color;
        if (root.noteData && validColor(root.noteData.accent_color)) return root.noteData.accent_color;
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
    readonly property bool isThisTrackPlaying: isThisTrackLoaded && root.isTrackPlaying

    // Backdrop dismiss scrim
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.58)

        MouseArea {
            anchors.fill: parent
            onClicked: root.closeModal()
        }
    }

    // Main floating card: single seamless velvet-blurred surface (no hard split seam)
    Item {
        id: dialogCard
        width: 408
        height: Math.max(196, Math.min(460, mainCol.implicitHeight + 42))
        anchors.centerIn: parent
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

        // Seamless Full-Card Liquid Warp Cover Atmosphere (static cached frame when idle -> 0% idle GPU)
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
                running: root.isOpen && root.visible && !root.liteMode && root.isThisTrackPlaying
                zoom: 1.85
                darkScrim: 0.0
                opacity: root.ambientImageUrl.length > 0 ? 0.30 : 0.0
                Behavior on opacity { NumberAnimation { duration: root.liteMode ? 1 : 280; easing.type: Easing.OutQuad } }
            }

            // Fallback soft tint if neither cover nor avatar is available
            Rectangle {
                visible: root.ambientImageUrl.length === 0
                anchors.fill: parent
                color: Qt.rgba(root.heroAccent.r, root.heroAccent.g, root.heroAccent.b, 0.06)
            }

            // Smoked-obsidian veil: restrained atmospheric tint (never oversaturated neon plastic)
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

        // Prevent click-through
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

            // 1. Single Author Header + Quiet Frameless Close
            RowLayout {
                Layout.fillWidth: true
                spacing: 11

                Item {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34

                    Rectangle {
                        anchors.fill: parent
                        radius: 17
                        color: "transparent"
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.22)
                    }

                    RoundedImage {
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: 15
                        source: root.resolveImageUrl(root.userAvatar)
                        sourceSize: Qt.size(68, 68)
                        initialsText: root.userName || "U"
                        fallbackIcon: "../assets/icons/contact-new-symbolic.svg"
                        fallbackIconColor: root.accentColor
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: root.userName || I18n.tr("Bạn", "You")
                        color: "#ffffff"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.formatTimeAgo(root.noteData ? root.noteData.created_at : "")
                            + " · " + root.formatExpiryText(root.noteData ? (root.noteData.expires_at || "") : "")
                        color: Qt.rgba(1, 1, 1, 0.50)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }

                // Frameless quiet close icon (no boxy outline at rest)
                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 14
                    color: closeHover.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                    Behavior on color { ColorAnimation { duration: root.liteMode ? 1 : 120 } }

                    HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.closeModal() }

                    AppIcon {
                        anchors.centerIn: parent
                        source: "../assets/icons/window-close-symbolic.svg"
                        iconSize: 12
                        color: closeHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.56)
                    }
                }
            }

            // 2. Attached Track Jacket: pure unmarred 88x88 cover at rest, Play/Pause reveals gently on hover
            RowLayout {
                visible: root.hasTrack
                Layout.fillWidth: true
                Layout.topMargin: 18
                spacing: 15

                Item {
                    Layout.preferredWidth: 88
                    Layout.preferredHeight: 88

                    HoverHandler { id: coverHover; cursorShape: Qt.PointingHandCursor }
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
                        borderColor: coverHover.hovered
                            ? Qt.rgba(1, 1, 1, 0.30)
                            : Qt.rgba(1, 1, 1, 0.14)
                        borderWidth: 1
                        fallbackIcon: "../assets/icons/media-optical-audio-symbolic.svg"
                        fallbackIconSize: 26
                        fallbackIconColor: root.heroAccent
                    }

                    // Hover-only translucent play/pause veil — cover art stays 100% pure at rest
                    Rectangle {
                        anchors.fill: parent
                        radius: 12
                        color: Qt.rgba(0, 0, 0, 0.44)
                        opacity: coverHover.hovered ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: root.liteMode ? 1 : 150 } }

                        Rectangle {
                            width: 34
                            height: 34
                            radius: 10
                            anchors.centerIn: parent
                            color: root.heroAccent
                            scale: (!root.liteMode && coverHover.hovered) ? 1.0 : 0.86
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

            // 3. Emotional Centerpiece: Crisp 22px Paired-Quote Note with Breathing Room
            Text {
                visible: root.displayNoteText.length > 0
                Layout.fillWidth: true
                Layout.topMargin: root.hasTrack ? 22 : 20
                textFormat: Text.StyledText
                text: "<font color='#66ffffff'>\u201C</font>" + root.escapeHtml(root.displayNoteText) + "<font color='#66ffffff'>\u201D</font>"
                color: "#ffffff"
                font.family: Theme.fontFamily
                font.pixelSize: 22
                font.weight: Font.DemiBold
                lineHeight: 1.30
                wrapMode: Text.Wrap
                maximumLineCount: 4
                elide: Text.ElideRight
            }

            // 4. Delightful Action Footer (zero horizontal divider line):
            // - Left: concentric inner accent badge (24x24, r=7) inside hairline frame (r=11), '+' rotates 90deg on hover
            // - Right: compact 38x38 Muted-Rose trash icon that morphs horizontally into "Xác nhận xóa?" with a draining 3.2s countdown bar
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 22
                spacing: 10

                Rectangle {
                    Layout.preferredHeight: 38
                    Layout.preferredWidth: changeRow.implicitWidth + 20
                    radius: 11
                    color: changeHover.hovered ? Qt.rgba(root.heroAccent.r, root.heroAccent.g, root.heroAccent.b, 0.14) : "transparent"
                    border.width: 1
                    border.color: changeHover.hovered
                        ? Qt.rgba(root.heroAccent.r, root.heroAccent.g, root.heroAccent.b, 0.52)
                        : Qt.rgba(1, 1, 1, 0.16)
                    scale: (!root.liteMode && changeTap.pressed) ? 0.97 : 1.0
                    Behavior on color { ColorAnimation { duration: root.liteMode ? 1 : 140 } }
                    Behavior on border.color { ColorAnimation { duration: root.liteMode ? 1 : 140 } }
                    Behavior on scale { NumberAnimation { duration: root.liteMode ? 1 : 90; easing.type: Easing.OutCubic } }

                    HoverHandler { id: changeHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        id: changeTap
                        onTapped: {
                            root.closeModal();
                            root.changeNoteRequested();
                        }
                    }

                    Row {
                        id: changeRow
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 7
                        spacing: 9

                        // Concentric solid accent icon tile (R_in = 11 - 4 = 7px, Rule 8 compliant)
                        Rectangle {
                            width: 24
                            height: 24
                            radius: 7
                            anchors.verticalCenter: parent.verticalCenter
                            color: root.heroAccent
                            scale: (!root.liteMode && changeHover.hovered) ? 1.05 : 1.0
                            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutExpo } }

                            AppIcon {
                                anchors.centerIn: parent
                                source: "../assets/icons/list-add-symbolic.svg"
                                iconSize: 12
                                color: "#14100a"
                                rotation: (!root.liteMode && changeHover.hovered) ? 90 : 0
                                Behavior on rotation { NumberAnimation { duration: 220; easing.type: Easing.OutExpo } }
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.tr("Thay ghi chú", "Change note")
                            color: changeHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.90)
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                // Morphing Muted-Rose Delete Control (38x38 icon -> smoothly expands on first tap with live countdown hairline)
                Rectangle {
                    id: deleteBtn
                    Layout.preferredHeight: 38
                    Layout.preferredWidth: root.confirmDeletePending ? (deleteConfirmText.implicitWidth + 48) : 38
                    radius: 11
                    clip: true
                    color: root.confirmDeletePending
                        ? Qt.rgba(244 / 255, 63 / 255, 94 / 255, 0.22)
                        : (deleteHover.hovered ? Qt.rgba(244 / 255, 63 / 255, 94 / 255, 0.18) : Qt.rgba(244 / 255, 63 / 255, 94 / 255, 0.12))
                    border.width: 1
                    border.color: root.confirmDeletePending
                        ? Qt.rgba(244 / 255, 63 / 255, 94 / 255, 0.16)
                        : (deleteHover.hovered ? Qt.rgba(244 / 255, 63 / 255, 94 / 255, 0.38) : Qt.rgba(244 / 255, 63 / 255, 94 / 255, 0.20))
                    scale: (!root.liteMode && deleteTap.pressed) ? 0.96 : 1.0
                    Behavior on Layout.preferredWidth { NumberAnimation { duration: root.liteMode ? 1 : 220; easing.type: Easing.OutExpo } }
                    Behavior on color { ColorAnimation { duration: root.liteMode ? 1 : 140 } }
                    Behavior on border.color { ColorAnimation { duration: root.liteMode ? 1 : 140 } }
                    Behavior on scale { NumberAnimation { duration: root.liteMode ? 1 : 90; easing.type: Easing.OutCubic } }

                    HoverHandler { id: deleteHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        id: deleteTap
                        onTapped: {
                            if (!root.confirmDeletePending) {
                                root.confirmDeletePending = true;
                                root.deleteConfirmProgress = 1.0;
                                deleteCountdownAnim.restart();
                                deleteConfirmReset.restart();
                            } else {
                                deleteCountdownAnim.stop();
                                root.closeModal();
                                root.deleteNoteRequested();
                            }
                        }
                    }

                    ToolTip.visible: deleteHover.hovered && !root.confirmDeletePending
                    ToolTip.delay: 300
                    ToolTip.text: I18n.tr("Xóa ghi chú", "Delete note")

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        spacing: 7

                        AppIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            source: "../assets/icons/user-trash-symbolic.svg"
                            iconSize: 14
                            color: root.confirmDeletePending ? "#fda4af" : "#fb7185"
                        }

                        Text {
                            id: deleteConfirmText
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.tr("Xác nhận xóa?", "Confirm delete?")
                            color: "#fda4af"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            opacity: root.confirmDeletePending ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: root.liteMode ? 1 : 140 } }
                        }
                    }

                    // Rounded-rect perimeter countdown border wrapping the button smoothly (100% -> 0%)
                    Shape {
                        id: deleteBorderProgress
                        visible: root.confirmDeletePending && root.deleteConfirmProgress > 0.005
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        z: 6

                        readonly property real pad: 0.75
                        readonly property real sw: 1.5
                        readonly property real bw: Math.max(4, width - pad * 2)
                        readonly property real bh: Math.max(4, height - pad * 2)
                        readonly property real br: Math.min(10.25, bw / 2, bh / 2)
                        readonly property real perimeter: 2 * (bw - 2 * br) + 2 * (bh - 2 * br) + 2 * Math.PI * br
                        readonly property real totalUnits: Math.max(1, perimeter / sw)
                        readonly property real drawnUnits: Math.max(0.01, totalUnits * Math.max(0, Math.min(1, root.deleteConfirmProgress)))

                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: "#fb7185"
                            strokeWidth: deleteBorderProgress.sw
                            capStyle: ShapePath.RoundCap
                            joinStyle: ShapePath.RoundJoin
                            strokeStyle: ShapePath.DashLine
                            dashPattern: [deleteBorderProgress.drawnUnits, deleteBorderProgress.totalUnits + 6]
                            dashOffset: 0

                            startX: deleteBorderProgress.pad + deleteBorderProgress.bw / 2
                            startY: deleteBorderProgress.pad

                            PathLine { x: deleteBorderProgress.pad + deleteBorderProgress.bw - deleteBorderProgress.br; y: deleteBorderProgress.pad }
                            PathArc { x: deleteBorderProgress.pad + deleteBorderProgress.bw; y: deleteBorderProgress.pad + deleteBorderProgress.br; radiusX: deleteBorderProgress.br; radiusY: deleteBorderProgress.br }
                            PathLine { x: deleteBorderProgress.pad + deleteBorderProgress.bw; y: deleteBorderProgress.pad + deleteBorderProgress.bh - deleteBorderProgress.br }
                            PathArc { x: deleteBorderProgress.pad + deleteBorderProgress.bw - deleteBorderProgress.br; y: deleteBorderProgress.pad + deleteBorderProgress.bh; radiusX: deleteBorderProgress.br; radiusY: deleteBorderProgress.br }
                            PathLine { x: deleteBorderProgress.pad + deleteBorderProgress.br; y: deleteBorderProgress.pad + deleteBorderProgress.bh }
                            PathArc { x: deleteBorderProgress.pad; y: deleteBorderProgress.pad + deleteBorderProgress.bh - deleteBorderProgress.br; radiusX: deleteBorderProgress.br; radiusY: deleteBorderProgress.br }
                            PathLine { x: deleteBorderProgress.pad; y: deleteBorderProgress.pad + deleteBorderProgress.br }
                            PathArc { x: deleteBorderProgress.pad + deleteBorderProgress.br; y: deleteBorderProgress.pad; radiusX: deleteBorderProgress.br; radiusY: deleteBorderProgress.br }
                            PathLine { x: deleteBorderProgress.pad + deleteBorderProgress.bw / 2; y: deleteBorderProgress.pad }
                        }
                    }

                    NumberAnimation {
                        id: deleteCountdownAnim
                        target: root
                        property: "deleteConfirmProgress"
                        from: 1.0
                        to: 0.0
                        duration: 3200
                        easing.type: Easing.Linear
                    }
                }
            }
        }
    }
}
