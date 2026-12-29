import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import "../../components" as Shared

Item {
    id: sheet
    required property Window host
    readonly property var now: host.now
    readonly property real travel: height - host.bottomInset - 86
    readonly property real available: height - host.topInset - host.bottomInset
    readonly property real size: Math.max(96, Math.min(width - 48, 420,
        available - 310 - details.height - Math.max(14, available * 0.035)))
    readonly property real miniY: height - host.bottomInset - 82
    property real progress: 0
    property real origin: 0
    property bool edgeActive: false
    property bool committing: false
    readonly property bool canControl: host.ready && !drag.active && !edgeActive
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
        host.opened = open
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
        target: host
        function onOpenedChanged() {
            if (!sheet.committing && !drag.active && !sheet.edgeActive)
                sheet.settleTo(host.opened, 0)
        }
    }
    Connections {
        target: player
        function onBack(phase, amount) {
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
        color: "#191c28"
        border.color: Qt.rgba(1, 1, 1, 0.16)
        border.width: sheet.progress < 1 ? 1 : 0
        clip: true
        Image {
            id: ambientArt
            width: 96
            height: 96
            source: host.cover
            sourceSize: Qt.size(96, 96)
            fillMode: Image.PreserveAspectCrop
            visible: false
        }
        MultiEffect {
            anchors.fill: parent
            source: ambientArt
            blurEnabled: true
            blur: 1
            blurMax: 32
            autoPaddingEnabled: false
            opacity: sheet.progress * (sheet.now.playing ? 0.32 : 0.17)
            visible: opacity > 0
        }
    }

    // The cover is a single item throughout the gesture. Its decoded size stays fixed.
    Shared.RoundedImage {
        id: art
        width: sheet.mix(48, sheet.size)
        height: width
        x: sheet.mix(26, (sheet.width - sheet.size) / 2)
        y: sheet.mix(sheet.miniY + 12, host.topInset + 70)
        source: host.cover
        sourceSize: Qt.size(800, 800)
        radius: sheet.mix(6, 22)
        borderColor: Qt.rgba(1, 1, 1, 0.15)
        borderWidth: 1
    }

    Item {
        id: grip
        x: 14
        width: sheet.width - 28
        y: sheet.mix(sheet.miniY, host.topInset)
        height: sheet.mix(72, seek.y - host.topInset)
        enabled: !sheet.edgeActive
        TapHandler {
            onTapped: if (!host.opened) host.opened = true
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
                        : (host.opened ? pulled >= -36 : pulled > 36)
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
        width: sheet.width - 174
        opacity: Math.max(0, 1 - sheet.progress * 3)
        visible: opacity > 0
        spacing: 3
        Text {
            width: parent.width
            text: host.currentTitle
            elide: Text.ElideRight
            color: "white"
            font.family: "Inter"
            font.weight: Font.DemiBold
            font.pixelSize: 16 * host.textScale
        }
        Text {
            width: parent.width
            text: host.artist
            elide: Text.ElideRight
            color: "#c0c3d0"
            font.family: "Inter"
            font.pixelSize: 13 * host.textScale
        }
    }
    ActionButton {
        x: sheet.width - 74
        y: sheet.miniY + 12
        fill: host.accent
        tint: "#14100a"
        opacity: Math.max(0, 1 - sheet.progress * 3)
        visible: opacity > 0
        enabled: sheet.canControl
        iconName: sheet.now.playing ? "media-playback-pause" : "media-playback-start"
        text: sheet.now.playing ? Shared.I18n.tr("Tạm dừng", "Pause") : Shared.I18n.tr("Phát", "Play")
        onClicked: player.command("toggle", 0)
    }

    Item {
        id: expanded
        anchors.fill: parent
        opacity: Math.max(0, (sheet.progress - 0.72) / 0.28)
        visible: opacity > 0
        enabled: sheet.canControl && host.opened
        ActionButton {
            x: 14
            y: art.y - 64
            opacity: 1
            iconName: "go-down"
            text: Shared.I18n.tr("Thu nhỏ", "Minimize")
            onClicked: host.opened = false
        }
        Text {
            y: art.y - 50
            anchors.horizontalCenter: parent.horizontalCenter
            text: Shared.I18n.tr("Đang phát", "Now playing")
            font.family: "Inter"
            font.weight: Font.DemiBold
            font.pixelSize: 16 * host.textScale
            color: "white"
        }
        Column {
            id: details
            y: art.y + art.height + Math.max(14, sheet.available * 0.035)
            x: 26
            width: parent.width - 52
            spacing: 5
            Text {
                width: parent.width
                text: host.currentTitle
                font.family: /[^\x00-\x7f]/.test(text) ? "Noto Serif" : "Instrument Serif"
                font.pixelSize: 39 * host.textScale
                color: "white"
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                text: host.artist
                font.family: "Inter"
                font.pixelSize: 16 * host.textScale
                color: "#d3d6e2"
                elide: Text.ElideRight
            }
            Text {
                visible: !!sheet.now.error
                text: Shared.I18n.tr("Không phát được bài này", "Unable to play this track")
                font.family: "Inter"
                color: "#fda4af"
            }
        }

        Slider {
            id: seek
            x: 24
            width: parent.width - 48
            height: 48
            y: controls.y - 105
            to: Math.max(1, sheet.now.duration || 0)
            value: sheet.now.position || 0
            enabled: sheet.now.duration > 0
            Accessible.name: Shared.I18n.tr("Vị trí phát", "Playback position")
            onPressedChanged: if (!pressed) player.command("seek", Math.round(value))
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
                    color: host.accent
                }
            }
            handle: Rectangle {
                x: seek.leftPadding + seek.visualPosition * (seek.availableWidth - width)
                y: (seek.height - height) / 2
                width: 12
                height: 12
                radius: 6
                color: host.accent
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
                font.pixelSize: 13 * host.textScale
                color: "#d3d6e2"
            }
            Text {
                width: parent.width / 2
                horizontalAlignment: Text.AlignRight
                text: sheet.time(sheet.now.duration || 0)
                font.family: "Inter"
                font.pixelSize: 13 * host.textScale
                color: "#d3d6e2"
            }
        }
        Row {
            id: controls
            anchors.horizontalCenter: parent.horizontalCenter
            y: sheet.height - host.bottomInset - 118
            spacing: 36
            ActionButton {
                anchors.verticalCenter: parent.verticalCenter
                iconName: "media-skip-backward"
                text: Shared.I18n.tr("Bài trước", "Previous")
                glyph: 26
                enabled: sheet.now.index > 0 || sheet.now.position > 0
                onClicked: player.command("previous", 0)
            }
            ActionButton {
                width: 72
                height: 72
                opacity: 1
                fill: host.accent
                tint: "#14100a"
                glyph: 30
                iconName: sheet.now.playing ? "media-playback-pause" : "media-playback-start"
                text: sheet.now.playing ? Shared.I18n.tr("Tạm dừng", "Pause") : Shared.I18n.tr("Phát", "Play")
                onClicked: player.command("toggle", 0)
            }
            ActionButton {
                anchors.verticalCenter: parent.verticalCenter
                iconName: "media-skip-forward"
                text: Shared.I18n.tr("Bài tiếp", "Next")
                glyph: 26
                enabled: sheet.now.index >= 0 && sheet.now.index < host.tracks.length - 1
                onClicked: player.command("next", 0)
            }
        }
    }
}
