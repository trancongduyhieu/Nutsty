pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "."

Popup {
    id: root

    property color accentColor: Theme.accent
    readonly property bool compact: height < 830
    property string historyUrl: ""
    property var tracks: []
    property var request: null
    property bool failed: false
    readonly property bool pinned: height >= 570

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
    onAboutToShow: {
        roleFlickable.contentY = 0;
        refreshHistory();
    }
    onHistoryUrlChanged: if (visible) refreshHistory()
    Timer {
        running: root.request !== null
        interval: 6000
        onTriggered: {
            root.cancelHistory();
            root.failed = true;
        }
    }
    signal importRequested(string roleKey, string url)
    function chooseFont(roleKey) {
        picker.roleKey = roleKey;
        picker.open();
    }
    FontPicker {
        id: picker
        accentColor: root.accentColor
        onImportRequested: (role, url) => root.importRequested(role, url)
    }
    onClosed: {
        picker.close();
        cancelHistory();
        tracks = [];
    }
    Component {
        id: preview
        FontPreview {
            tracks: root.tracks
            loading: root.request !== null
            failed: root.failed
        }
    }
    Overlay.modal: Rectangle { color: Qt.rgba(0,0,0,0.62) }

    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: parent ? Math.round((parent.height - height) / 2) : 0
    width: parent ? Math.min(480, parent.width - 32) : 480
    height: parent ? Math.min(tracks.length || request ? 844 : 680, parent.height - 30) : 640
    padding: compact ? 16 : 20

    background: Rectangle {
        color: "#0b0b0e"
        radius: 24
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.1)
    }

    contentItem: ColumnLayout {
        spacing: root.compact ? 8 : 12

        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 36
            Layout.preferredHeight: 4
            radius: 2
            color: Qt.rgba(1, 1, 1, 0.28)
        }

        Loader {
            Layout.fillWidth: true
            visible: active
            active: root.visible && root.pinned
            sourceComponent: preview
        }

        Flickable {
            id: roleFlickable
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 100
            clip: true
            contentWidth: width
            contentHeight: roleColumn.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
            }

            ColumnLayout {
                id: roleColumn
                width: roleFlickable.width
                spacing: root.compact ? 8 : 12

                Loader {
                    Layout.fillWidth: true
                    visible: active
                    active: root.visible && !root.pinned
                    sourceComponent: preview
                }

                FontRoleCard {
                    compact: root.compact
                    accentColor: root.accentColor
                    Layout.fillWidth: true
                    roleKey: "heading"
                    label: I18n.tr("Tiêu đề", "Heading")
                    onChoose: root.chooseFont(roleKey)
                }

                FontRoleCard {
                    compact: root.compact
                    accentColor: root.accentColor
                    Layout.fillWidth: true
                    roleKey: "subheading"
                    label: I18n.tr("Tiêu đề phụ", "Subheading")
                    onChoose: root.chooseFont(roleKey)
                }

                FontRoleCard {
                    compact: root.compact
                    accentColor: root.accentColor
                    Layout.fillWidth: true
                    roleKey: "global"
                    label: I18n.tr("Phông chữ chung", "Global font")
                    onChoose: root.chooseFont(roleKey)
                }
            }
        }

        Button {
            id: doneButton
            Layout.fillWidth: true
            Layout.preferredHeight: root.compact ? 42 : 48
            text: I18n.tr("Xong", "Done")
            onClicked: root.close()

            background: Rectangle {
                radius: 24
                color: doneButton.pressed ? "#d4d4d8" : "#ffffff"
            }

            contentItem: Text {
                text: doneButton.text
                font.family: Theme.fontFamily
                font.pixelSize: 15
                font.weight: Font.DemiBold
                color: "#0b0b0e"
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
}
