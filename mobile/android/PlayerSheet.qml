pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import "../../components" as Shared

Item {
    id: sheet
    required property var host
    required property Item backdrop
    readonly property var now: sheet.host.now
    readonly property real travel: Math.max(1, miniY)
    readonly property real available: height - sheet.host.topInset - sheet.host.bottomInset
    readonly property real miniY: height - host.bottomInset - host.navHeight - host.miniHeight - 6
    readonly property bool wide: available < 490 && width > height
    readonly property real sectionWidth: wide ? width * 0.55 : width
    readonly property real sectionLeft: width - sectionWidth
    readonly property real coverTop: host.topInset + 48
    readonly property real coverSpace: details.y - coverTop - 18
    readonly property real coverSize: wide ? Math.min(sectionLeft * 0.75, available - 60)
                                           : Math.max(64, Math.min(width * 0.76, coverSpace, 340))
    readonly property real miniOpacity: Math.max(0, 1 - progress * 3)
    readonly property real panelHeight: Math.min(available * 0.55, 336)
    readonly property real controlsY: Math.min(height - host.bottomInset - 142, host.topInset + available * 0.81 - 36)
    property real progress: 0
    property real origin: 0
    property bool edgeActive: false
    property bool committing: false
    readonly property bool canControl: sheet.host.ready && !drag.active && !edgeActive
    // Mochy PLAYER, critically damped. The 460 ms period is not the settling time.
    readonly property real naturalFrequency: 2 * Math.PI / 0.46
    property real frequency: naturalFrequency
    property real destination: 0
    property real displacement: 0
    property real initialSpeed: 0
    property real elapsed: 0

    function mix(a, b) {
        return a + (b - a) * progress
    }
    function time(ms) {
        const sec = Math.floor(Math.max(0, ms) / 1000)
        return Math.floor(sec / 60) + ":" + String(sec % 60).padStart(2, "0")
    }
    function settleTo(open, speed) {
        settle.stop()
        committing = true
        sheet.host.opened = open
        committing = false
        destination = open ? 1 : 0
        displacement = progress - destination
        const distance = Math.abs(displacement) * travel
        if (distance <= 0.05) {
            progress = destination
            return
        }
        initialSpeed = speed / travel
        const toward = open ? speed : -speed
        frequency = Math.min(42, Math.max(naturalFrequency, distance > 0.5 ? toward / distance : 0))
        elapsed = 0
        settle.duration = Math.ceil(1000 * 9.24 / frequency)
        settle.to = settle.duration / 1000
        settle.restart()
    }

    onElapsedChanged: {
        const decay = Math.exp(-frequency * elapsed)
        const offset = (displacement + (initialSpeed + frequency * displacement) * elapsed) * decay
        progress = Math.max(0, Math.min(1, destination + offset))
        if (Math.abs(offset) * travel <= 0.05) {
            settle.stop()
            progress = destination
        }
    }
    NumberAnimation {
        id: settle
        target: sheet
        property: "elapsed"
        from: 0
        easing.type: Easing.Linear
        onFinished: sheet.progress = sheet.destination
    }
    Connections {
        target: sheet.host
        function onOpenedChanged() {
            if (!sheet.committing && !drag.active && !sheet.edgeActive)
                sheet.settleTo(sheet.host.opened, 0)
        }
    }
    Connections {
        target: sheet.host.bridge
        function onBack(phase, amount) {
            if (sheet.host.queueOpen || !sheet.host.opened) {
                if (phase === 3) sheet.host.goBack()
                return
            }
            if (phase === 0) {
                settle.stop()
                sheet.edgeActive = true
                sheet.origin = sheet.progress
            } else if (phase === 1 && sheet.edgeActive) {
                sheet.progress = sheet.origin * (1 - amount)
            } else if (phase >= 2) {
                sheet.edgeActive = false
                sheet.settleTo(phase === 2, 0)
            }
        }
    }

    Rectangle {
        id: playerSurface
        x: sheet.mix(14, 0)
        y: sheet.mix(sheet.miniY, 0)
        width: sheet.width - 2 * x
        height: sheet.mix(sheet.host.miniHeight, sheet.height)
        radius: 20 * (1 - sheet.progress)
        opacity: Math.min(1, sheet.progress * 3)
        color: "#101325"
        border.color: Qt.rgba(1, 1, 1, 0.1)
        border.width: sheet.progress < 1 ? 1 : 0
        clip: true
        Image {
            id: ambientArt
            width: 96
            height: 96
            source: sheet.host.cover
            sourceSize: Qt.size(96, 96)
            fillMode: Image.PreserveAspectCrop
            visible: false
        }
        Rectangle {
            id: backdropMask
            anchors.fill: parent
            radius: playerSurface.radius
            visible: false
            layer.enabled: sheet.progress < 1
        }
        MultiEffect {
            anchors.fill: parent
            source: ambientArt
            maskEnabled: sheet.progress < 1
            maskSource: backdropMask
            blurEnabled: true
            blur: 1
            blurMax: 32
            autoPaddingEnabled: false
            opacity: sheet.mix(0.36, 0.22)
            visible: opacity > 0
        }
    }

    Shared.LiquidGlass {
        x: 14
        y: sheet.miniY
        width: sheet.width - 2 * x
        height: sheet.host.miniHeight
        opacity: sheet.miniOpacity
        visible: opacity > 0
        backgroundSourceItem: sheet.backdrop
        radius: 20
        frost: 30
        displacement: 6
        bevelWidth: 9
        aberration: 0.01
        colorBleed: 0.84
        opaque: true
        tintColor: Qt.rgba(0.07, 0.08, 0.11, 0.78)
        Rectangle {
            anchors.fill: parent
            radius: 20
            color: Qt.rgba(0.035, 0.04, 0.06, 0.2)
            border.color: Qt.rgba(1, 1, 1, 0.08)
            border.width: 1
        }
    }

    // Keep one decoded cover and interpolate its geometry through the gesture.
    Shared.RoundedImage {
        id: art
        width: sheet.mix(44, sheet.coverSize)
        height: width
        x: sheet.mix(24, ((sheet.wide ? sheet.sectionLeft : sheet.width) - sheet.coverSize) / 2)
        y: sheet.mix(sheet.miniY + 10, sheet.wide
            ? sheet.host.topInset + (sheet.available - sheet.coverSize) / 2
            : sheet.coverTop + Math.max(0, (sheet.coverSpace - sheet.coverSize) / 2))
        source: sheet.host.cover
        sourceSize: Qt.size(800, 800)
        radius: sheet.mix(10, 22)
        borderColor: Qt.rgba(1, 1, 1, 0.12)
        borderWidth: 1
        autoCropBlackBars: false
        fallbackIcon: Qt.resolvedUrl("../../assets/icons/audio-only-symbolic.svg")
        fallbackIconSize: sheet.mix(23, 80)
    }

    Item {
        id: grip
        x: 14
        width: sheet.width - 28
        y: sheet.mix(sheet.miniY, sheet.host.topInset)
        height: sheet.mix(sheet.host.miniHeight, seek.y - sheet.host.topInset)
        enabled: !sheet.edgeActive && !sheet.host.queueOpen
        TapHandler {
            onTapped: if (!sheet.host.opened) sheet.host.opened = true
            onDoubleTapped: if (sheet.host.opened) sheet.host.command("like", 1)
        }
        DragHandler {
            target: null
            enabled: sheet.host.opened && !sheet.host.local
            yAxis.enabled: false
            onActiveChanged: {
                if (active || Math.abs(activeTranslation.x) < 44) return
                const next = sheet.now.index + (activeTranslation.x < 0 ? 1 : -1)
                if (next >= 0 && next < sheet.host.tracks.length) sheet.host.play(next)
            }
        }
        DragHandler {
            id: drag
            target: null
            xAxis.enabled: false
            onActiveChanged: {
                if (active) {
                    settle.stop()
                    sheet.origin = sheet.progress
                } else if (!sheet.edgeActive) {
                    const speed = -centroid.velocity.y
                    const pulled = -activeTranslation.y
                    const open = Math.abs(speed) > 300 ? speed > 0
                        : (sheet.host.opened ? pulled >= -36 : pulled > 36)
                    sheet.settleTo(open, speed)
                }
            }
            onActiveTranslationChanged: {
                if (active)
                    sheet.progress = Math.max(0, Math.min(1, sheet.origin - activeTranslation.y / sheet.travel))
            }
        }
    }

    Column {
        x: 80
        y: sheet.miniY + (sheet.host.miniHeight - height) / 2
        width: sheet.width - (sheet.width >= 360 ? 258 : 204)
        opacity: sheet.miniOpacity
        visible: opacity > 0
        spacing: 3
        Text {
            width: parent.width
            text: sheet.host.currentTitle
            elide: Text.ElideRight
            color: "white"
            font.family: "Inter"
            font.weight: Font.DemiBold
            font.pixelSize: Math.min(15 * sheet.host.textScale, 18, parent.width / 5.35)
        }
        Text {
            width: parent.width
            text: sheet.host.artist
            elide: Text.ElideRight
            color: "#c0c3d0"
            font.family: "Inter"
            font.pixelSize: Math.min(13 * sheet.host.textScale, 15, parent.width / 6.2)
        }
    }
    ActionButton {
        id: miniLike
        x: sheet.width - 170
        y: sheet.miniY + 8
        visible: sheet.width >= 360 && sheet.miniOpacity > 0
        opacity: sheet.miniOpacity
        enabled: sheet.canControl
        glyph: 22
        iconName: sheet.now.liked ? "emblem-favorite" : "favorite-border"
        tint: sheet.now.liked ? sheet.host.accent : "white"
        text: sheet.now.liked ? Shared.I18n.tr("Bỏ yêu thích", "Unlike") : Shared.I18n.tr("Yêu thích", "Like")
        onClicked: sheet.host.command("like", sheet.now.liked ? 0 : 1)
    }
    ActionButton {
        x: sheet.width - 122
        y: sheet.miniY + 8
        opacity: sheet.miniOpacity
        visible: opacity > 0
        enabled: sheet.canControl
        iconName: sheet.now.playing ? "media-playback-pause" : "media-playback-start"
        text: sheet.now.playing ? Shared.I18n.tr("Tạm dừng", "Pause") : Shared.I18n.tr("Phát", "Play")
        onClicked: sheet.host.command("toggle", 0)
    }

    ActionButton {
        x: sheet.width - 74
        y: sheet.miniY + 8
        opacity: sheet.miniOpacity
        visible: opacity > 0
        enabled: sheet.canControl && sheet.now.index >= 0 && sheet.now.index < sheet.host.tracks.length - 1
        iconName: "media-skip-forward"
        text: Shared.I18n.tr("Bài tiếp", "Next")
        onClicked: sheet.host.command("next", 0)
    }

    Item {
        id: expanded
        width: parent.width
        height: parent.height
        y: playerSurface.y * 0.4
        opacity: Math.max(0, (sheet.progress - 0.56) / 0.44)
        visible: opacity > 0
        enabled: sheet.canControl && sheet.host.opened && !sheet.host.queueOpen
        Button {
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(sheet.host.topInset, playerSurface.y - expanded.y + 4)
            width: 96
            height: 48
            text: Shared.I18n.tr("Thu nhỏ", "Minimize")
            onClicked: sheet.host.opened = false
            background: null
            contentItem: Rectangle {
                implicitWidth: 56
                implicitHeight: 4
                radius: 2
                color: "white"
            }
            leftPadding: 20
            rightPadding: 20
            topPadding: 22
            bottomPadding: 22
        }

        Row {
            id: details
            x: sheet.sectionLeft + 28
            width: sheet.sectionWidth - 56
            y: seek.y - height - 8
            spacing: 6
            Column {
                width: parent.width - 108
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                Text {
                    width: parent.width
                    text: sheet.host.currentTitle
                    font.family: "Inter"
                    font.bold: true
                    font.letterSpacing: -0.6
                    font.pixelSize: Math.min(21 * sheet.host.textScale, 25)
                    color: "white"
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: sheet.now.error ? Shared.I18n.tr("Không phát được bài này", "Unable to play this track") : sheet.host.artist
                    font.family: "Inter"
                    font.pixelSize: Math.min(14 * sheet.host.textScale, 17)
                    color: sheet.now.error ? "#fda4af" : "#f0f1fa"
                    elide: Text.ElideRight
                }
            }
            ActionButton {
                anchors.verticalCenter: parent.verticalCenter
                iconName: sheet.now.liked ? "emblem-favorite" : "favorite-border"
                tint: sheet.now.liked ? sheet.host.accent : "white"
                text: sheet.now.liked ? Shared.I18n.tr("Bỏ yêu thích", "Unlike") : Shared.I18n.tr("Yêu thích", "Like")
                onClicked: sheet.host.command("like", sheet.now.liked ? 0 : 1)
            }
            ActionButton {
                anchors.verticalCenter: parent.verticalCenter
                iconName: "go-up"
                text: Shared.I18n.tr("Hàng đợi", "Queue")
                onClicked: sheet.host.queueOpen = true
            }
        }

        Slider {
            id: seek
            x: sheet.sectionLeft + 24
            width: sheet.sectionWidth - 48
            height: 48
            y: Math.min(sheet.host.topInset + sheet.available * 0.65, controls.y - 78)
            to: Math.max(1, sheet.now.duration || 0)
            Binding on value {
                when: !seek.pressed
                value: sheet.now.position || 0
            }
            enabled: sheet.now.duration > 0
            Accessible.name: Shared.I18n.tr("Vị trí phát", "Playback position")
            onMoved: preview.position = value
            onPressedChanged: {
                if (!pressed) sheet.host.command("seek", Math.round(preview.position))
                else preview.position = value
            }
            background: Rectangle {
                x: seek.leftPadding
                y: (seek.height - height) / 2
                width: seek.availableWidth
                height: 3
                color: Qt.rgba(1, 1, 1, 0.22)
                radius: 2
                Rectangle {
                    width: parent.width * seek.visualPosition
                    height: parent.height
                    radius: 2
                    color: seek.pressed ? sheet.host.accent : "white"
                }
            }
            handle: Rectangle {
                x: seek.leftPadding + seek.visualPosition * (seek.availableWidth - width)
                y: (seek.height - height) / 2
                width: 10
                height: 10
                radius: 5
                color: seek.pressed ? sheet.host.accent : "white"
            }
        }
        Rectangle {
            id: preview
            property real position: 0
            visible: seek.pressed
            anchors.horizontalCenter: parent.horizontalCenter
            y: details.y - 58
            width: 86
            height: 42
            radius: 21
            color: "#111522"
            border.color: Qt.alpha(sheet.host.accent, 0.5)
            Text {
                anchors.centerIn: parent
                text: sheet.time(preview.position)
                font.family: "Inter"
                font.pixelSize: 17
                color: sheet.host.accent
            }
        }
        Row {
            x: sheet.sectionLeft + 29
            y: seek.y + 38
            width: sheet.sectionWidth - 58
            Text {
                width: parent.width / 2
                text: sheet.time(seek.value)
                font.family: "Inter"
                font.pixelSize: Math.min(13 * sheet.host.textScale, 15)
                color: "#d3d6e2"
            }
            Text {
                width: parent.width / 2
                horizontalAlignment: Text.AlignRight
                text: sheet.time(sheet.now.duration || 0)
                font.family: "Inter"
                font.pixelSize: Math.min(13 * sheet.host.textScale, 15)
                color: "#d3d6e2"
            }
        }
        Row {
            id: controls
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: sheet.sectionLeft / 2
            y: sheet.controlsY
            spacing: Math.min(40, sheet.width * 0.09)
            ActionButton {
                anchors.verticalCenter: parent.verticalCenter
                iconName: "media-skip-backward"
                text: Shared.I18n.tr("Bài trước", "Previous")
                glyph: 29
                enabled: sheet.now.index > 0 || sheet.now.position > 0
                onClicked: sheet.host.command("previous", 0)
            }
            ActionButton {
                width: 72
                height: 72
                opacity: 1
                glyph: 36
                iconName: sheet.now.playing ? "media-playback-pause" : "media-playback-start"
                text: sheet.now.playing ? Shared.I18n.tr("Tạm dừng", "Pause") : Shared.I18n.tr("Phát", "Play")
                onClicked: sheet.host.command("toggle", 0)
            }
            ActionButton {
                anchors.verticalCenter: parent.verticalCenter
                iconName: "media-skip-forward"
                text: Shared.I18n.tr("Bài tiếp", "Next")
                glyph: 29
                enabled: sheet.now.index >= 0 && sheet.now.index < sheet.host.tracks.length - 1
                onClicked: sheet.host.command("next", 0)
            }
        }
    }

    Item {
        anchors.fill: parent
        visible: sheet.host.opened && sheet.progress > 0.95
        enabled: sheet.canControl
        Rectangle {
            anchors.fill: parent
            visible: sheet.host.queueOpen
            color: Qt.rgba(0, 0, 0, 0.46)
            TapHandler { onTapped: sheet.host.queueOpen = false }
        }
        Rectangle {
            id: panel
            width: sheet.sectionWidth - 36
            x: sheet.sectionLeft + 18
            y: sheet.host.queueOpen ? sheet.height - sheet.host.bottomInset - height
                               : sheet.height - sheet.host.bottomInset - 68
            height: sheet.panelHeight
            radius: 24
            color: "#151625"
            border.color: Qt.rgba(1, 1, 1, 0.14)
            clip: true
            Behavior on y {
                NumberAnimation {
                    duration: sheet.host.queueOpen ? 450 : 280
                    easing.type: Easing.OutCubic
                }
            }
            Button {
                id: handle
                width: parent.width
                height: 62
                background: null
                text: sheet.host.queueOpen ? Shared.I18n.tr("Hàng đợi", "Queue")
                    : sheet.now.index >= 0 && sheet.now.index < sheet.host.tracks.length - 1
                      ? Shared.I18n.tr("Tiếp theo", "Up next") + " · " + sheet.host.tracks[sheet.now.index + 1]
                      : Shared.I18n.tr("Hàng đợi", "Queue")
                onClicked: sheet.host.queueOpen = !sheet.host.queueOpen
                contentItem: Text {
                    text: handle.text
                    color: "white"
                    font.family: "Inter"
                    font.pixelSize: Math.min(14 * sheet.host.textScale, 17)
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                }
                leftPadding: 20
                topPadding: 16
                Rectangle {
                    y: 12
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 38
                    height: 3
                    radius: 2
                    color: "#aab1c4"
                }
            }
            TrackList {
                anchors.top: handle.bottom
                anchors.bottom: parent.bottom
                width: parent.width
                host: sheet.host
                searching: false
                inQueue: true
                visible: sheet.host.queueOpen || panel.y < sheet.height - sheet.host.bottomInset - 70
                enabled: sheet.host.queueOpen
            }
        }
    }
}
