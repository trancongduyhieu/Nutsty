pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Dialogs
import "."

Popup {
    id: picker
    property color accentColor: Theme.accent
    property string roleKey: "global"
    property bool failed: false
    property bool importing: false
    signal importRequested(string roleKey, string url)
    readonly property var options: (roleKey === "global" ? [] : [""]).concat(AppFonts.builtins, AppFonts.files)
    modal: true
    focus: true
    padding: 18
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(396, parent ? parent.width - 40 : 396)
    height: Math.min(parent ? parent.height - 40 : 540, 164 + options.length * 54 + (failed ? 48 : 0))
    onOpened: {
        failed = false;
        list.currentIndex = options.indexOf(AppFonts.selected(roleKey));
        list.forceActiveFocus();
    }
    Connections {
        target: AppFonts
        function onImportFinished(success) {
            picker.importing = false;
            picker.failed = !success;
            if (success) picker.close();
        }
    }
    FileDialog {
        id: dialog
        title: I18n.tr("Nhập phông chữ", "Import font")
        nameFilters: [I18n.tr("Phông chữ", "Fonts") + " (*.ttf *.otf *.TTF *.OTF)"]
        onAccepted: {
            picker.importing = true;
            picker.importRequested(picker.roleKey, selectedFile.toString());
        }
    }
    background: Rectangle {
        radius: 22
        color: "#101015"
        border.color: Qt.rgba(1, 1, 1, 0.16)
    }
    contentItem: ColumnLayout {
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: 18
                font.bold: true
                text: picker.roleKey === "heading" ? I18n.tr("Tiêu đề", "Heading")
                    : picker.roleKey === "subheading" ? I18n.tr("Tiêu đề phụ", "Subheading")
                    : I18n.tr("Phông chữ chung", "Global font")
            }
            Button {
                id: closeBtn
                Accessible.name: I18n.tr("Đóng", "Close")
                onClicked: picker.close()
                background: Rectangle { color: "transparent"; radius: 14; border.width: closeBtn.visualFocus ? 1 : 0; border.color: Theme.textPrimary }
                contentItem: AppIcon { source: "../assets/icons/material/ms-close.svg"; color: Theme.textPrimary }
            }
        }
        Button {
            id: importBtn
            enabled: !picker.importing
            Layout.fillWidth: true
            Layout.preferredHeight: 46
            text: I18n.tr("Nhập phông chữ", "Import font")
            onClicked: dialog.open()
            background: Rectangle {
                radius: 12
                color: "transparent"
                border.color: importBtn.visualFocus || importBtn.hovered ? Theme.textPrimary : Qt.rgba(1,1,1,0.2)
            }
            contentItem: Text {
                text: importBtn.text + "  ·  TTF / OTF"
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: 14
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
        Text {
            visible: picker.failed
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: I18n.tr("Không thể nhập phông. Hãy chọn tệp TTF hoặc OTF hợp lệ tối đa 16 MB.",
                          "Could not import font. Choose a valid TTF or OTF up to 16 MB.")
            color: "#ffa0a8"
            font.pixelSize: 13
        }
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: picker.options
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            Keys.onReturnPressed: if (currentItem && currentItem.enabled) (currentItem as Button).click()
            delegate: Button {
                id: option
                required property string modelData
                readonly property bool selected: AppFonts.selected(picker.roleKey) === modelData
                readonly property bool custom: AppFonts.files.includes(modelData)
                readonly property string family: custom ? AppFonts.loaded[modelData] || "" : modelData
                width: list.width
                height: 54
                enabled: !picker.importing && (!custom || !!family)
                text: !modelData ? I18n.tr("Theo phông chung", "Same as global")
                     : family || I18n.tr("Phông không khả dụng", "Font unavailable")
                onClicked: {
                    AppFonts.choose(picker.roleKey, modelData);
                    picker.close();
                }
                background: Rectangle {
                    color: "transparent"
                    radius: 10
                    border.color: Qt.rgba(1,1,1,0.25)
                    border.width: option.hovered || option.visualFocus || (list.activeFocus && option.ListView.isCurrentItem) ? 1 : 0
                }
                contentItem: RowLayout {
                    Text {
                        Layout.fillWidth: true
                        font.family: option.family || Theme.fontFamily
                        font.pixelSize: 17
                        text: option.text
                        color: option.enabled ? Theme.textPrimary : Theme.textSecondary
                        elide: Text.ElideRight
                    }
                    Text {
                        visible: !!option.modelData
                        font.pixelSize: 11
                        text: option.custom ? I18n.tr("Đã nhập", "Imported") : I18n.tr("Có sẵn", "Built in")
                        color: Theme.textSecondary
                    }
                    AppIcon {
                        visible: option.selected
                        source: "../assets/icons/material/ms-check.svg"
                        color: picker.accentColor
                    }
                }
            }
        }
    }
}
