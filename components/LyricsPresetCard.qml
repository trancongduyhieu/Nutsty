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
    implicitHeight: strip.y + strip.height + 10
    readonly property bool narrow: width < 470
    Text {
        text: I18n.tr("Kiểu hiển thị", "Display style")
        font.family: Theme.fontFamily
        font.pixelSize: 14
        font.bold: true
        color: Theme.textPrimary
    }
    Rectangle {
        x: strip.width + 9
        y: strip.y
        width: 1
        height: strip.height
        color: Qt.rgba(1,1,1,0.16)
    }

    LyricsPresetPreview {
        id: preview
        x: strip.width + 20
        y: strip.y
        width: parent.width - x
        height: strip.height - (customizeBtn.visible ? 38 : 24)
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

    Text {
        anchors.left: preview.left
        anchors.right: customizeBtn.visible ? customizeBtn.left : preview.right
        anchors.rightMargin: 6
        anchors.verticalCenter: customizeBtn.verticalCenter
        text: root.meta.id === 2 ? I18n.tr("5 dòng · Làm mờ các câu xung quanh", "5 lines · Surrounding lines fade")
                                 : I18n.tr(root.meta.subtitleVi, root.meta.subtitleEn)
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: Theme.textSecondary
        elide: Text.ElideRight
    }

    Button {
        id: customizeBtn
        visible: root.selectedId === 8 && root.meta.id === 8
        anchors.right: parent.right
        y: preview.y + preview.height + (strip.height - preview.height - height) / 2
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
        y: 25
        width: Math.min(170, Math.max(132, parent.width * 0.28))
        Repeater {
            id: samples
            model: LyricsPresets.list
            delegate: AbstractButton {
                id: sample
                required property int index
                required property var modelData
                readonly property bool chosen: root.selectedId === modelData.id
                width: strip.width
                height: 26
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
                Keys.onEscapePressed: root.audition = 0
                onClicked: root.picked(modelData.id)

                background: Rectangle {
                    radius: 6
                    color: sample.hovered ? Qt.rgba(root.accentColor.r,root.accentColor.g,root.accentColor.b,0.10) : "transparent"
                    border.color: sample.visualFocus ? Theme.textPrimary : sample.chosen ? root.accentColor : "transparent"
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
                        color: Theme.textPrimary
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
