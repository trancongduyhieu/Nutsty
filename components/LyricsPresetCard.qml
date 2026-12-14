pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Controls.Basic
import "."

Item {
    id: root
    property bool running: false
    property bool isDemo: false

    property color accentColor: Theme.accent
    property string wallpaperSource: ""
    property string magicFontFamily: "Instrument Serif"

    property var activeLyrics: []
    property real currentTime: 0.0
    property bool isPlaying: false
    property var currentTrack: null
    property bool lyricsRomanizationEnabled: true
    property var kineticOptions: ({})
    property color colHighlight: "#deb06c"
    property color colActiveText: "#f8fafc"
    property color colDeadText: "#f1f5f9"
    property color colShadowDir: "#a6020305"
    property color colShadowAmb: "#66000000"
    property bool isLightArea: false

    signal picked(int presetId)
    signal customize()

    property int selectedId: LyricsPresets.fallbackId
    property int audition: 0
    readonly property var meta: LyricsPresets.get(audition || selectedId)
    onRunningChanged: if (!running) audition = 0
    implicitHeight: styleButton.y + styleButton.height + (expanded ? strip.height + 8 : 0)
    readonly property bool narrow: width < 470
    property bool expanded: false
    onExpandedChanged: if (!expanded) audition = 0
    onVisibleChanged: if (!visible) expanded = false

    LyricsPresetPreview {
        id: preview
        width: parent.width
        height: Math.min(216, width * 0.34)
        radius: 10
        layer.enabled: root.running
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: mask
        }
        meta: root.meta
        loaded: root.running
        live: root.running
        isDemo: root.isDemo
        showSet: root.meta.id === 8
        accentColor: root.accentColor
        wallpaperSource: root.wallpaperSource
        magicFontFamily: root.magicFontFamily
        activeLyrics: root.activeLyrics
        currentTime: root.currentTime
        isPlaying: root.isPlaying
        currentTrack: root.currentTrack
        lyricsRomanizationEnabled: root.lyricsRomanizationEnabled
        kineticOptions: root.kineticOptions
        colHighlight: root.colHighlight
        colActiveText: root.colActiveText
        colDeadText: root.colDeadText
        colShadowDir: root.colShadowDir
        colShadowAmb: root.colShadowAmb
        isLightArea: root.isLightArea
    }
    Rectangle {
        id: mask
        width: preview.width
        height: preview.height
        radius: preview.radius
        visible: false
        layer.enabled: true
    }

    AbstractButton {
        id: styleButton
        y: preview.height + 12
        width: parent.width - (customizeBtn.visible ? customizeBtn.width + 16 : 0)
        height: 38
        text: I18n.tr("Kiểu hiển thị", "Display style")
        Accessible.name: text + " " + currentStyle.text
        onClicked: root.expanded = !root.expanded
        Keys.onReturnPressed: clicked()
        Keys.onEscapePressed: root.expanded = false
        contentItem: Item {
            Text {
                id: label
                anchors.verticalCenter: parent.verticalCenter
                text: styleButton.text
                font.family: Theme.fontFamily
                font.pixelSize: 14
                font.bold: true
                color: Theme.textPrimary
            }
            Text {
                id: currentStyle
                anchors.left: label.right
                anchors.leftMargin: 12
                anchors.right: arrow.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
                readonly property var preset: LyricsPresets.get(root.selectedId)
                text: I18n.tr(preset.titleVi, preset.titleEn).replace(/^.*?: /, "")
                font.family: Theme.fontFamily
                font.pixelSize: 13
                color: styleButton.visualFocus || styleButton.hovered ? root.accentColor : Theme.textPrimary
            }
            AppIcon {
                id: arrow
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                source: "../assets/icons/go-down-symbolic.svg"
                iconSize: 12
                color: currentStyle.color
                rotation: root.expanded ? 180 : 0
                Behavior on rotation { NumberAnimation { duration: 160 } }
            }
        }
    }

    Button {
        id: customizeBtn
        visible: root.selectedId === 8
        anchors.right: parent.right
        anchors.verticalCenter: styleButton.verticalCenter
        text: I18n.tr("Tùy chỉnh", "Customize")
        font.family: Theme.fontFamily
        font.pixelSize: 12
        padding: 8
        palette.buttonText: Theme.textPrimary
        background: Rectangle {
            radius: 8
            color: "transparent"
            border.color: customizeBtn.hovered || customizeBtn.visualFocus ? root.accentColor : Qt.rgba(1,1,1,0.16)
        }
        onClicked: root.customize()
    }

    Column {
        id: strip
        visible: root.expanded
        y: styleButton.y + styleButton.height + 6
        width: parent.width
        Repeater {
            id: samples
            model: LyricsPresets.list
            delegate: AbstractButton {
                id: sample
                required property int index
                required property var modelData
                readonly property bool chosen: root.selectedId === modelData.id
                width: strip.width
                height: 32
                hoverEnabled: true
                focusPolicy: Qt.StrongFocus
                Accessible.name: I18n.tr(modelData.titleVi, modelData.titleEn)
                Accessible.role: Accessible.RadioButton
                Accessible.checked: chosen
                onHoveredChanged: {
                    if (hovered) root.audition = modelData.id
                    else if (root.audition === modelData.id) root.audition = 0
                }
                onVisualFocusChanged: {
                    if (visualFocus) root.audition = modelData.id
                    else if (!hovered && root.audition === modelData.id) root.audition = 0
                }
                Keys.onUpPressed: samples.itemAt(Math.max(0,index-1)).forceActiveFocus(Qt.BacktabFocusReason)
                Keys.onDownPressed: samples.itemAt(Math.min(samples.count-1,index+1)).forceActiveFocus(Qt.TabFocusReason)
                Keys.onReturnPressed: clicked()
                Keys.onEnterPressed: clicked()
                Keys.onEscapePressed: {
                    root.expanded = false
                    styleButton.forceActiveFocus()
                }
                onClicked: {
                    root.picked(modelData.id)
                    root.expanded = false
                    styleButton.forceActiveFocus()
                }

                background: Rectangle {
                    radius: 6
                    color: sample.hovered ? Qt.rgba(root.accentColor.r,root.accentColor.g,root.accentColor.b,0.10) : "transparent"
                    border.color: sample.visualFocus ? Theme.textPrimary : "transparent"
                }
                contentItem: Item {
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.right: parent.right
                        anchors.rightMargin: sample.chosen ? 22 : 4
                        anchors.verticalCenter: parent.verticalCenter
                        text: sample.modelData.id === 4 ? I18n.tr("Chữ chuyển động", "Motion type")
                            : sample.modelData.id === 6 ? I18n.tr("Biến hóa", "Variations")
                            : I18n.tr(sample.modelData.titleVi, sample.modelData.titleEn).replace(/^.*?: /, "")
                        font.family: Theme.fontFamily
                        font.pixelSize: root.narrow ? 11 : 12
                        font.weight: sample.chosen ? Font.DemiBold : Font.Normal
                        color: sample.chosen ? root.accentColor : Theme.textPrimary
                        elide: Text.ElideRight
                    }
                    AppIcon {
                        visible: sample.chosen
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        source: "../assets/icons/emblem-ok-symbolic.svg"
                        iconSize: 12
                        color: root.accentColor
                    }
                }
            }
        }
    }
}
