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
    property bool expanded: false
    property bool animateSample: true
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
    onHistoryUrlChanged: if (expanded) refreshHistory()
    onVisibleChanged: if (!visible) expanded = false
    onExpandedChanged: {
        if (expanded) refreshHistory();
        else cancelHistory();
    }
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

    AppearanceHeader {
        title: I18n.tr("Tùy chỉnh phông chữ", "Customize fonts")
        subtitle: Theme.fontFamily
        expanded: root.expanded
        accentColor: root.accentColor
        onClicked: root.expanded = !root.expanded
        preview: Item {
            id: specimen
            clip: true
            property int step: 0
            property real elapsed: 410
            NumberAnimation on elapsed {
                id: swap
                running: false
                from: 0
                to: 410
                duration: 410
            }
            readonly property var looks: [
                [Theme.fontFamily, Font.Bold, false], ["Lora", Font.Bold, true],
                ["monospace", Font.Normal, false], ["Be Vietnam Pro", Font.Light, false],
                ["Patrick Hand", Font.Normal, false], ["Nunito", Font.Bold, false]
            ]
            Timer {
                interval: 1000
                repeat: true
                running: specimen.visible && root.animateSample && !root.expanded
                         && !!specimen.Window.window && specimen.Window.window.visible
                onTriggered: {
                    specimen.step = (specimen.step + 1) % specimen.looks.length;
                    swap.restart();
                }
                onRunningChanged: if (!running) {
                    swap.stop();
                    specimen.elapsed = 410;
                }
            }
            Repeater {
                model: 2
                delegate: Text {
                    id: sample
                    required property int index
                    readonly property bool current: specimen.step % 2 === index
                    property var look: specimen.looks[0]
                    onCurrentChanged: if (current) look = specimen.looks[specimen.step]
                    width: specimen.width
                    height: specimen.height
                    text: I18n.tr("Aa", "Aa")
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    font.family: look[0]
                    font.weight: look[1]
                    font.italic: look[2]
                    font.pixelSize: 38
                    font.letterSpacing: -1.4
                    color: Theme.textPrimary
                    // Incoming and outgoing letters share one clock, including the blur.
                    readonly property real phase: current ? Math.max(0, (specimen.elapsed - 90) / 320)
                                                          : Math.min(1, specimen.elapsed / 240)
                    readonly property real distance: current ? Math.pow(1 - phase, 3) : phase * phase
                    opacity: Math.pow(1 - distance, 1.5)
                    y: (current ? 1 : -1) * height * 0.38 * distance
                    layer.enabled: swap.running && opacity > 0 && opacity < 1
                                   && GraphicsInfo.api !== GraphicsInfo.Software
                    layer.effect: ShaderEffect {
                        property variant source
                        readonly property real trail: (sample.current ? Math.pow(1 - sample.phase, 2)
                                                                    : sample.phase) * 0.22
                        fragmentShader: Qt.resolvedUrl("../assets/shaders/font_motion.frag.qsb")
                    }
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: root.expanded
        spacing: 10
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
        RowLayout {
            Layout.fillWidth: true
            Item { Layout.fillWidth: true }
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
    }
}
