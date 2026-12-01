pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "."
import "speed_pitch_engine.js" as SpeedPitch

// Speed, pitch and reverb (Liner's SpeedPitchPicker) for the sound tab of MochySidePanel.
// Holds no state of its own: `fx` comes from win, every change goes out as a full new state.
Item {
    id: root

    property var fx: SpeedPitch.normalize(null)
    property color accentColor: Theme.accent
    property real topInset: 0
    property real bottomInset: 0
    signal fxUpdated(var next)

    readonly property var safe: SpeedPitch.normalize(root.fx)

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.topMargin: root.topInset
        anchors.bottomMargin: root.bottomInset
        contentWidth: width
        contentHeight: body.implicitHeight + 8 + 14
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        ColumnLayout {
            id: body
            x: 16
            y: 8
            width: flick.width - 32
            spacing: 14

            // Speed presets (x0.8 .. x1.35)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                radius: 8
                color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.08)

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 2
                    spacing: 2

                    Repeater {
                        model: SpeedPitch.SPEED_PRESETS

                        delegate: Rectangle {
                            id: pill
                            required property var modelData
                            readonly property bool selected: SpeedPitch.isPresetActive(root.safe.playbackRate, modelData.value)
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 6
                            color: selected
                                ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.26)
                                : (pillH.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.12) : "transparent")
                            Behavior on color { ColorAnimation { duration: 140 } }
                            HoverHandler { id: pillH }
                            Accessible.role: Accessible.Button
                            Accessible.name: I18n.tr(pill.modelData.vi, pill.modelData.en)

                            Text {
                                anchors.centerIn: parent
                                text: pill.modelData.label
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                font.features: { "tnum": 1 }
                                color: pill.selected ? "#ffffff" : Qt.rgba(1, 1, 1, pillH.hovered ? 0.82 : 0.56)
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.fxUpdated(SpeedPitch.withRate(root.safe, pill.modelData.value))
                            }
                        }
                    }
                }
            }

            RulerControl {
                Layout.fillWidth: true
                label: I18n.tr("Tốc độ", "Speed")
                value: root.safe.playbackRate
                from: SpeedPitch.SPEED_MIN
                to: SpeedPitch.SPEED_MAX
                stepSize: SpeedPitch.SPEED_STEP
                neutral: 1
                valueText: SpeedPitch.formatRate(root.safe.playbackRate)
                accentColor: root.accentColor
                onMoved: v => root.fxUpdated(SpeedPitch.withRate(root.safe, v))
            }

            RulerControl {
                Layout.fillWidth: true
                label: I18n.tr("Cao độ", "Pitch")
                value: root.safe.pitchSemitones
                from: SpeedPitch.PITCH_MIN
                to: SpeedPitch.PITCH_MAX
                stepSize: SpeedPitch.PITCH_STEP
                neutral: 0
                valueText: SpeedPitch.formatPitch(root.safe.pitchSemitones)
                accentColor: root.accentColor
                onMoved: v => root.fxUpdated(SpeedPitch.withPitch(root.safe, v))
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                spacing: 12

                OptionToggleRow {
                    Layout.fillWidth: true
                    title: I18n.tr("Liên kết tốc độ với cao độ", "Link speed to pitch")
                    hint: root.safe.isPitchLinked
                        ? I18n.tr("Kiểu đĩa than, băng cát-xét: nhanh thì cao, chậm thì trầm", "Vinyl & tape style: speed alters pitch")
                        : I18n.tr("Khóa tông: đổi tốc độ mà giọng vẫn giữ nguyên", "Key lock: speed changes, pitch stays put")
                    checked: root.safe.isPitchLinked
                    accentColor: root.accentColor
                    onToggled: root.fxUpdated(SpeedPitch.withLinked(root.safe, !root.safe.isPitchLinked))
                }

                OptionToggleRow {
                    Layout.fillWidth: true
                    title: I18n.tr("Giữ khi chuyển bài", "Keep across tracks")
                    hint: I18n.tr("Bài tiếp theo vẫn giữ tốc độ và cao độ này", "Keeps settings active for upcoming tracks")
                    checked: root.safe.keepSpeedAcrossTracks
                    accentColor: root.accentColor
                    onToggled: {
                        var next = SpeedPitch.normalize(root.safe);
                        next.keepSpeedAcrossTracks = !next.keepSpeedAcrossTracks;
                        root.fxUpdated(next);
                    }
                }

                OptionToggleRow {
                    Layout.fillWidth: true
                    title: I18n.tr("Vang", "Reverb")
                    titleIcon: "../assets/icons/material/ms-sparkle.svg"
                    hint: I18n.tr("Không gian rộng, âm vang lan tỏa", "Atmospheric space & ambient depth")
                    checked: root.safe.isReverbEnabled
                    accentColor: root.accentColor
                    onToggled: root.fxUpdated(SpeedPitch.withReverbEnabled(root.safe, !root.safe.isReverbEnabled))
                }

                // Reverb amount, revealed under its toggle
                Item {
                    id: reverbReveal
                    Layout.fillWidth: true
                    readonly property bool open: root.safe.isReverbEnabled
                    Layout.preferredHeight: open ? reverbRuler.implicitHeight + 12 : 0
                    opacity: open ? 1.0 : 0.0
                    clip: true
                    visible: Layout.preferredHeight > 0.5
                    Behavior on Layout.preferredHeight { NumberAnimation { duration: 200; easing.type: Easing.OutQuint } }
                    Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutQuint } }

                    RulerControl {
                        id: reverbRuler
                        y: 12
                        width: parent.width
                        label: I18n.tr("Độ vang", "Reverb amount")
                        value: root.safe.reverbLevel
                        from: SpeedPitch.REVERB_MIN
                        to: SpeedPitch.REVERB_MAX
                        stepSize: SpeedPitch.REVERB_STEP
                        valueText: SpeedPitch.formatPercent(root.safe.reverbLevel)
                        accentColor: root.accentColor
                        onMoved: v => root.fxUpdated(SpeedPitch.withReverbLevel(root.safe, v))
                    }
                }
            }
        }
    }
}
