pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import "../../components" as Shared

Item {
    id: sheet
    required property var host
    readonly property var now: sheet.host.now
    readonly property real travel: Math.max(1, miniY)
    readonly property real available: height - sheet.host.topInset - sheet.host.bottomInset
    readonly property real miniY: height - sheet.host.bottomInset - sheet.host.navHeight - 78
    readonly property real artBottom: sheet.host.topInset + Math.max(60, available * 0.63)
    readonly property real panelHeight: Math.min(available * 0.55, 336)
    readonly property real controlsY: Math.min(height - sheet.host.bottomInset - 136, sheet.host.topInset + available * 0.825 - 34)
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
        id: background
        x: sheet.mix(14, 0)
        y: sheet.mix(sheet.miniY, 0)
        width: sheet.width - 2 * x
        height: sheet.mix(72, sheet.height)
        radius: 18 * (1 - sheet.progress)
        color: "#101325"
        border.color: Qt.rgba(1, 1, 1, 0.16)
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
            radius: background.radius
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
            opacity: sheet.mix(0.36, 0.28)
            visible: opacity > 0
        }
    }

    // The cover is a single item throughout the gesture. Its decoded size stays fixed.
    Shared.RoundedImage {
        id: art
        width: sheet.mix(48, sheet.width)
        height: sheet.mix(48, sheet.artBottom)
        x: sheet.mix(26, 0)
        y: sheet.mix(sheet.miniY + 12, 0)
        source: sheet.host.cover
        sourceSize: Qt.size(800, 800)
        radius: sheet.mix(6, 0)
        borderColor: Qt.rgba(1, 1, 1, 0.15)
        borderWidth: sheet.progress < 1 ? 1 : 0
        autoCropBlackBars: false
        fallbackIcon: Qt.resolvedUrl("../../assets/icons/audio-only-symbolic.svg")
        fallbackIconSize: sheet.mix(23, 80)
        layer.enabled: sheet.progress > 0.4 && !sheet.host.local
        layer.effect: ShaderEffect {
            property vector2d u_left: Qt.vector2d(0, 0)
            property vector2d u_right: Qt.vector2d(0, 0)
            property vector2d u_top: Qt.vector2d(0, 0)
            property vector2d u_bottom: Qt.vector2d(0, 0.43 * (sheet.progress - 0.4) / 0.6)
            fragmentShader: Qt.resolvedUrl("../../assets/shaders/cover_feather.frag.qsb")
        }
    }

    Item {
        id: grip
        x: 14
        width: sheet.width - 28
        y: sheet.mix(sheet.miniY, sheet.host.topInset)
        height: sheet.mix(72, seek.y - sheet.host.topInset)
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
        x: 86
        y: sheet.miniY + (72 - height) / 2
        width: sheet.width - 218
        opacity: Math.max(0, 1 - sheet.progress * 3)
        visible: opacity > 0
        spacing: 3
        Text {
            width: parent.width
            text: sheet.host.currentTitle
            elide: Text.ElideRight
            color: "white"
            font.family: "Inter"
            font.weight: Font.DemiBold
            font.pixelSize: Math.min(16 * sheet.host.textScale, parent.width / 5.35)
        }
        Text {
            width: parent.width
            text: sheet.host.artist
            elide: Text.ElideRight
            color: "#c0c3d0"
            font.family: "Inter"
            font.pixelSize: Math.min(13 * sheet.host.textScale, parent.width / 6.2)
        }
    }
    ActionButton {
        x: sheet.width - 122
        y: sheet.miniY + 12
        opacity: Math.max(0, 1 - sheet.progress * 3)
        visible: opacity > 0
        enabled: sheet.canControl
        iconName: sheet.now.playing ? "media-playback-pause" : "media-playback-start"
        text: sheet.now.playing ? Shared.I18n.tr("Tạm dừng", "Pause") : Shared.I18n.tr("Phát", "Play")
        onClicked: sheet.host.command("toggle", 0)
    }

    ActionButton {
        x: sheet.width - 74
        y: sheet.miniY + 12
        visible: sheet.progress < 0.33
        enabled: sheet.canControl && sheet.now.index >= 0 && sheet.now.index < sheet.host.tracks.length - 1
        iconName: "media-skip-forward"
        text: Shared.I18n.tr("Bài tiếp", "Next")
        onClicked: sheet.host.command("next", 0)
    }

    Item {
        id: expanded
        anchors.fill: parent
        opacity: Math.max(0, (sheet.progress - 0.72) / 0.28)
        visible: opacity > 0
        enabled: sheet.canControl && sheet.host.opened && !sheet.host.queueOpen
        Button {
            anchors.horizontalCenter: parent.horizontalCenter
            y: sheet.host.topInset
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
            x: 24
            width: parent.width - 48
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
                    font.pixelSize: Math.min(23 * sheet.host.textScale, 28)
                    color: "white"
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: sheet.now.error ? Shared.I18n.tr("Không phát được bài này", "Unable to play this track") : sheet.host.artist
                    font.family: "Inter"
                    font.pixelSize: Math.min(15 * sheet.host.textScale, 19)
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
            x: 24
            width: parent.width - 48
            height: 48
            y: Math.min(sheet.artBottom - 8, controls.y - 77)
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
                height: 4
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
                width: 12
                height: 12
                radius: 6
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
            x: 29
            y: seek.y + 38
            width: parent.width - 58
            Text {
                width: parent.width / 2
                text: sheet.time(seek.value)
                font.family: "Inter"
                font.pixelSize: 13 * sheet.host.textScale
                color: "#d3d6e2"
            }
            Text {
                width: parent.width / 2
                horizontalAlignment: Text.AlignRight
                text: sheet.time(sheet.now.duration || 0)
                font.family: "Inter"
                font.pixelSize: 13 * sheet.host.textScale
                color: "#d3d6e2"
            }
        }
        Row {
            id: controls
            anchors.horizontalCenter: parent.horizontalCenter
            y: sheet.controlsY
            spacing: Math.min(40, sheet.width * 0.09)
            ActionButton {
                anchors.verticalCenter: parent.verticalCenter
                iconName: "media-skip-backward"
                text: Shared.I18n.tr("Bài trước", "Previous")
                glyph: 33
                enabled: sheet.now.index > 0 || sheet.now.position > 0
                onClicked: sheet.host.command("previous", 0)
            }
            ActionButton {
                width: 72
                height: 72
                opacity: 1
                glyph: 40
                iconName: sheet.now.playing ? "media-playback-pause" : "media-playback-start"
                text: sheet.now.playing ? Shared.I18n.tr("Tạm dừng", "Pause") : Shared.I18n.tr("Phát", "Play")
                onClicked: sheet.host.command("toggle", 0)
            }
            ActionButton {
                anchors.verticalCenter: parent.verticalCenter
                iconName: "media-skip-forward"
                text: Shared.I18n.tr("Bài tiếp", "Next")
                glyph: 33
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
            width: parent.width - 36
            x: 18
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
                    font.pixelSize: Math.min(15 * sheet.host.textScale, 19)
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
