import QtQuick
import QtQuick.Layouts
import "."

// Sound tab of MochySidePanel: a two-way switch between the 10-band equalizer and
// speed / pitch / reverb. Both panels stay alive so each keeps its own scroll and state.
Item {
    id: root

    property string subTab: "eq" // "eq" | "speed"
    property color accentColor: Theme.accent
    property bool showHeader: false
    property real topInset: 0
    property real bottomInset: 0
    property real sideInset: 8
    property bool active: false

    property bool eqEnabled: false
    property var eqGains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    property var eqCustomPresets: []
    property bool bitPerfectActive: false
    property var fx: ({})

    signal closeRequested()
    signal eqEnabledToggled(bool enabled)
    signal eqGainsUpdated(var gains)
    signal eqSavePresetRequested(string name)
    signal eqDeletePresetRequested(string presetId)
    signal fxUpdated(var next)

    readonly property string title: root.subTab === "speed" ? I18n.tr("Tốc độ và cao độ", "Speed and pitch") : I18n.tr("Bộ chỉnh âm", "Equalizer")

    // Style 1 header (MochySidePanel hides its card header there)
    Item {
        id: header
        visible: root.showHeader
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.showHeader ? 52 : 0
        z: 10

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.right: closeBtn.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: root.title
            font.family: Theme.fontFamily
            font.pixelSize: 16
            font.weight: Font.DemiBold
            color: "#ffffff"
            elide: Text.ElideRight
        }

        Item {
            id: closeBtn
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 32; height: 32
            HoverHandler { id: closeH }
            Rectangle {
                anchors.fill: parent
                radius: 8
                color: closeH.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.22) : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }
            }
            AppIcon {
                anchors.centerIn: parent
                source: "../assets/icons/material/ms-close.svg"
                iconSize: 18
                color: "#ffffff"
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closeRequested()
            }
        }
    }

    // Equalizer | Speed switch
    Rectangle {
        id: switcher
        anchors.top: root.showHeader ? header.bottom : parent.top
        anchors.topMargin: root.showHeader ? 6 : (root.topInset + 8)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        height: 32
        radius: 8
        color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.08)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.07)

        // Sliding selection
        Rectangle {
            x: 2 + (root.subTab === "speed" ? (switcher.width - 4) / 2 : 0)
            y: 2
            width: (switcher.width - 4) / 2
            height: switcher.height - 4
            radius: 6
            color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.26)
            Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutQuint } }
        }

        Row {
            anchors.fill: parent
            anchors.margins: 2

            Repeater {
                model: [
                    { id: "eq", icon: "../assets/icons/material/ms-graphic_eq.svg", label: I18n.tr("Bộ chỉnh âm", "Equalizer") },
                    { id: "speed", icon: "../assets/icons/material/ms-tune.svg", label: I18n.tr("Tốc độ", "Speed") }
                ]

                delegate: Item {
                    id: seg
                    required property var modelData
                    readonly property bool selected: root.subTab === modelData.id
                    width: (switcher.width - 4) / 2
                    height: switcher.height - 4
                    HoverHandler { id: segH }
                    Accessible.role: Accessible.PageTab
                    Accessible.name: seg.modelData.label

                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        AppIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            source: seg.modelData.icon
                            iconSize: 14
                            color: seg.selected ? "#ffffff" : Qt.rgba(1, 1, 1, segH.hovered ? 0.80 : 0.55)
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: seg.modelData.label
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: seg.selected ? "#ffffff" : Qt.rgba(1, 1, 1, segH.hovered ? 0.80 : 0.55)
                            Behavior on color { ColorAnimation { duration: 140 } }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.subTab = seg.modelData.id
                    }
                }
            }
        }
    }

    Item {
        id: pages
        anchors.top: switcher.bottom
        anchors.topMargin: 6
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        EqualizerPanel {
            anchors.fill: parent
            visible: opacity > 0.01
            opacity: root.subTab === "eq" ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            eqEnabled: root.eqEnabled
            eqGains: root.eqGains
            eqCustomPresets: root.eqCustomPresets
            accentColor: root.accentColor
            active: root.active && root.subTab === "eq"
            bitPerfectActive: root.bitPerfectActive
            showHeader: false
            topInset: 0
            bottomInset: root.bottomInset
            sideInset: root.sideInset
            onEqEnabledToggled: enabled => root.eqEnabledToggled(enabled)
            onEqGainsUpdated: gains => root.eqGainsUpdated(gains)
            onEqSavePresetRequested: name => root.eqSavePresetRequested(name)
            onEqDeletePresetRequested: presetId => root.eqDeletePresetRequested(presetId)
        }

        SpeedPitchPanel {
            anchors.fill: parent
            visible: opacity > 0.01
            opacity: root.subTab === "speed" ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            fx: root.fx
            accentColor: root.accentColor
            topInset: 0
            bottomInset: root.bottomInset
            onFxUpdated: next => root.fxUpdated(next)
        }
    }
}
