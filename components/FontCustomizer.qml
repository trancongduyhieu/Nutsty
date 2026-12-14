pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import "."

ColumnLayout {
    id: root

    property color accentColor: Theme.accent
    spacing: 10
    property string historyUrl: ""
    property var tracks: []
    property var request: null
    property bool failed: false
    property bool importing: false
    property bool importFailed: false
    property string importRole: "global"

    // The profile endpoint already sorts newest first and groups stream/cache duplicates.
    function refreshHistory() {
        cancelHistory();
        tracks = [];
        failed = !historyUrl;
        if (!historyUrl) return;
        const xhr = new XMLHttpRequest();
        request = xhr;
        xhr.open("GET", historyUrl, true);
        xhr.onreadystatechange = function() {
            if (xhr !== root.request || xhr.readyState !== XMLHttpRequest.DONE) return;
            root.request = null;
            try {
                const data = JSON.parse(xhr.responseText);
                if (xhr.status === 200 && data.success && Array.isArray(data.profile.recent)) {
                    root.tracks = data.profile.recent.slice(0, 3);
                    return;
                }
            } catch (error) {}
            root.failed = true;
        };
        xhr.send();
    }
    function cancelHistory() {
        const previous = request;
        request = null;
        if (previous) previous.abort();
    }
    Component.onDestruction: cancelHistory()
    onHistoryUrlChanged: refreshHistory()
    Timer {
        running: root.request !== null
        interval: 6000
        onTriggered: {
            root.cancelHistory();
            root.failed = true;
        }
    }
    signal importRequested(string roleKey, string url)
    Connections {
        target: AppFonts
        function onImportFinished(success) {
            root.importing = false;
            root.importFailed = !success;
        }
    }
    FileDialog {
        id: dialog
        title: I18n.tr("Nhập phông chữ", "Import font")
        nameFilters: [I18n.tr("Phông chữ", "Fonts") + " (*.ttf *.otf *.TTF *.OTF)"]
        onAccepted: {
            root.importing = true;
            root.importRequested(root.importRole, selectedFile.toString());
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Text {
            Layout.fillWidth: true
            text: I18n.tr("Phông chữ", "Fonts")
            font.family: "Inter"
            font.pixelSize: 19
            font.weight: Font.Bold
            color: Theme.textPrimary
        }
        Button {
            id: add
            text: I18n.tr("Nhập phông", "Import font")
            enabled: !root.importing
            onClicked: {
                root.importRole = "global";
                dialog.open();
            }
            ToolTip.visible: hovered || visualFocus
            ToolTip.text: I18n.tr("Nhập và dùng làm phông chung", "Import and use as the global font")
            background: Rectangle {
                radius: 9
                color: "transparent"
                border.color: add.hovered || add.visualFocus ? root.accentColor : Qt.rgba(1,1,1,0.16)
            }
            contentItem: Row {
                spacing: 5
                AppIcon {
                    source: "../assets/icons/material/ms-add.svg"
                    color: root.accentColor
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: add.text
                    color: Theme.textPrimary
                    font.family: "Inter"
                    font.pixelSize: 13
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }
    Text {
        visible: root.importFailed
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: I18n.tr("Không thể nhập phông. Hãy chọn tệp TTF hoặc OTF hợp lệ tối đa 16 MB.",
                      "Could not import font. Choose a valid TTF or OTF up to 16 MB.")
        color: "#ffa0a8"
        font.pixelSize: 13
    }
    FontPreview {
        Layout.fillWidth: true
        tracks: root.tracks
        loading: root.request !== null
        failed: root.failed
        accentColor: root.accentColor
    }
    Repeater {
        model: ["global", "heading", "subheading"]
        delegate: FontRoleCard {
            required property string modelData
            Layout.fillWidth: true
            roleKey: modelData
            label: roleKey === "global" ? I18n.tr("Phông chung", "Global font")
                 : roleKey === "heading" ? I18n.tr("Tiêu đề", "Heading") : I18n.tr("Tiêu đề phụ", "Subheading")
            accentColor: root.accentColor
            enabled: !root.importing
            onImportRequested: {
                root.importRole = roleKey;
                dialog.open();
            }
        }
    }
}
