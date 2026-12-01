import QtQuick
import QtQuick.Layouts
import "."

// The floating shortcuts panel: "?" or Ctrl+/ anywhere, or Settings > Shortcuts. Same glass card
// as What's New; Esc, the close button or a click outside closes it.
Item {
    id: root
    anchors.fill: parent
    enabled: isOpen || closingGuard
    visible: opacity > 0 || closingGuard
    opacity: isOpen ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    property bool isOpen: false
    property bool closingGuard: false
    property color accentColor: Theme.accent
    property Item backgroundSourceItem: null
    property bool flowActive: false

    function openModal() {
        closeTimer.stop();
        closingGuard = false;
        flick.contentY = 0;
        isOpen = true;
    }
    function closeModal() {
        if (!isOpen && !closingGuard) return;
        isOpen = false;
        closingGuard = true;
        closeTimer.restart();
    }
    function toggle() { isOpen ? closeModal() : openModal(); }

    Timer { id: closeTimer; interval: 200; onTriggered: root.closingGuard = false }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.58)
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: root.closeModal() }
    }

    LiquidGlass {
        id: dialog
        readonly property bool wide: root.width >= 900
        width: Math.min(wide ? 820 : 460, root.width - 32)
        height: Math.min(header.height + list.implicitHeight + 24 * 2 + 16, root.height - 48)
        anchors.centerIn: parent
        radius: 20
        displacement: 22.0
        aberration: 0.03
        bevelWidth: 26.0
        tintColor: Qt.rgba(0.04, 0.05, 0.08, 0.92)
        backgroundSourceItem: root.backgroundSourceItem
        isFlowActive: root.flowActive
        clip: true
        scale: root.isOpen ? 1.0 : 0.94
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

        Rectangle { anchors.fill: parent; radius: dialog.radius; color: Qt.rgba(0.04, 0.05, 0.08, 0.88); z: 1 }
        Rectangle {
            anchors.fill: parent; radius: dialog.radius; color: "transparent"; z: 20
            border.color: Qt.rgba(255, 255, 255, 0.18); border.width: 1
        }
        MouseArea { anchors.fill: parent; z: 2; acceptedButtons: Qt.AllButtons }

        Item {
            id: header
            z: 5
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 24 }
            height: 52

            Column {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Text {
                    text: I18n.tr("Phím tắt", "Keyboard shortcuts")
                    font.family: Theme.fontFamily
                    font.pixelSize: 20
                    font.bold: true
                    color: Theme.textPrimary
                }
                Text {
                    text: I18n.tr("Bấm ? bất cứ lúc nào để mở bảng này", "Press ? anytime to open this panel")
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Theme.textSecondary
                }
            }

            Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 32; height: 32; radius: 16
                color: closeHover.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.24)
                                          : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.12)
                border.width: 1
                border.color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.32)
                Behavior on color { ColorAnimation { duration: 120 } }
                HoverHandler { id: closeHover }
                AppIcon {
                    anchors.centerIn: parent
                    source: "../assets/icons/window-close-symbolic.svg"
                    iconSize: 12
                    color: closeHover.hovered ? "#ffffff" : Theme.textSecondary
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.closeModal() }
            }
        }

        Flickable {
            id: flick
            z: 5
            anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: parent.bottom
                      leftMargin: 24; rightMargin: 24; topMargin: 16; bottomMargin: 24 }
            contentHeight: list.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            ShortcutList {
                id: list
                width: flick.width
                accentColor: root.accentColor
                columns: dialog.wide ? 2 : 1
                columnGap: 40
            }
        }
    }
}
