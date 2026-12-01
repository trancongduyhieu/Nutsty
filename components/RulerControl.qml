import QtQuick
import QtQuick.Layouts
import "."

// Label, tick ruler and a "- value +" stepper (Liner's RulerControl + StepperRow).
// Clicking the value returns to `neutral` when one is set.
ColumnLayout {
    id: root

    property string label: ""
    property real value: 0
    property real from: 0
    property real to: 1
    property real stepSize: 0.1
    property var neutral: undefined
    property string valueText: ""
    property color accentColor: Theme.accent
    signal moved(real value)

    readonly property bool hasNeutral: root.neutral !== undefined && root.neutral !== null
    readonly property bool atNeutral: root.hasNeutral && Math.abs(root.value - root.neutral) < 1e-6

    spacing: 6

    function shift(delta) {
        var next = Math.min(root.to, Math.max(root.from, Number((root.value + delta).toFixed(3))));
        if (Math.abs(next - root.value) > 1e-6) root.moved(next);
    }

    Text {
        Layout.fillWidth: true
        text: root.label
        font.family: Theme.fontFamily
        font.pixelSize: 13
        font.weight: Font.Medium
        color: "#ffffff"
        elide: Text.ElideRight
    }

    TickRuler {
        Layout.fillWidth: true
        Layout.preferredHeight: 40
        value: root.value
        from: root.from
        to: root.to
        stepSize: root.stepSize
        accentColor: root.accentColor
        accessibleName: root.label
        valueText: root.valueText
        onMoved: v => root.moved(v)
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 0

        StepButton {
            iconSource: "../assets/icons/material/ms-remove.svg"
            accessibleName: I18n.tr("Giảm", "Decrease")
            enabled: root.value > root.from + 1e-6
            accentColor: root.accentColor
            onClicked: root.shift(-root.stepSize)
        }

        Item { Layout.fillWidth: true }

        Rectangle {
            id: valuePill
            Layout.preferredHeight: 28
            Layout.preferredWidth: Math.max(64, valueLbl.implicitWidth + 20)
            radius: 6
            readonly property bool canReset: root.hasNeutral && !root.atNeutral
            color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b,
                           valueH.hovered && canReset ? 0.22 : 0.11)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, valueH.hovered && canReset ? 0.18 : 0.07)
            Behavior on color { ColorAnimation { duration: 120 } }
            HoverHandler { id: valueH }

            Text {
                id: valueLbl
                anchors.centerIn: parent
                text: root.valueText
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                color: "#ffffff"
            }

            MouseArea {
                anchors.fill: parent
                enabled: valuePill.canReset
                cursorShape: valuePill.canReset ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.moved(root.neutral)
            }
        }

        Item { Layout.fillWidth: true }

        StepButton {
            iconSource: "../assets/icons/material/ms-add.svg"
            accessibleName: I18n.tr("Tăng", "Increase")
            enabled: root.value < root.to - 1e-6
            accentColor: root.accentColor
            onClicked: root.shift(root.stepSize)
        }
    }
}
