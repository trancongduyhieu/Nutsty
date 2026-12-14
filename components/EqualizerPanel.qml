pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "."
import "equalizer_engine.js" as EqEngine

// 10-band graphic equalizer panel modeled after Liner's EqualizerPicker,
// arranged top-down for MochySidePanel using Nutsty's borrowed accentColor.
Item {
    id: root

    property bool eqEnabled: false
    property var eqGains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    property var eqCustomPresets: []
    property color accentColor: Theme.accent
    property bool active: false
    property bool bitPerfectActive: false
    property bool showHeader: false
    property real topInset: 0
    property real bottomInset: 0
    property real sideInset: 8

    signal closeRequested()
    signal eqEnabledToggled(bool enabled)
    signal eqGainsUpdated(var gains)
    signal eqSavePresetRequested(string name)
    signal eqDeletePresetRequested(string presetId)

    readonly property var safeGains: EqEngine.normalizeEqGains(root.eqGains)
    readonly property var safeCustomPresets: EqEngine.normalizeEqCustomPresets(root.eqCustomPresets)
    readonly property bool isFlat: EqEngine.isEqFlat(root.safeGains)
    readonly property var activePreset: EqEngine.findEqPreset(root.safeGains)
    readonly property var activeCustomPreset: root.activePreset ? null : EqEngine.findEqCustomPreset(root.safeCustomPresets, root.safeGains)

    property string currentCategory: {
        if (root.activeCustomPreset) return "custom";
        if (root.activePreset) return root.activePreset.category;
        return "enhance";
    }
    property bool isNaming: false
    property int draggingBand: -1 // band whose thumb is held, drives EqLightning
    property bool categoryPickedManually: false

    // Keep category synced to an externally loaded preset until the user picks a tab themselves
    onActivePresetChanged: {
        if (!root.categoryPickedManually && root.activePreset) {
            root.currentCategory = root.activePreset.category;
        }
    }
    onActiveCustomPresetChanged: {
        if (!root.categoryPickedManually && root.activeCustomPreset) {
            root.currentCategory = "custom";
        }
    }

    function applyGains(nextGains) {
        var norm = EqEngine.normalizeEqGains(nextGains);
        root.eqGainsUpdated(norm);
        if (!root.eqEnabled) {
            root.eqEnabledToggled(true);
        }
    }

    function setBand(index, db) {
        var copy = root.safeGains.slice();
        var clamped = EqEngine.clampEqGain(db);
        if (Math.abs(copy[index] - clamped) < 0.01 && root.eqEnabled) return;
        copy[index] = clamped;
        root.applyGains(copy);
    }

    function commitCustomName() {
        var pre = presetNameInput.preeditText ? String(presetNameInput.preeditText) : "";
        var trimmed = (presetNameInput.text + pre).trim();
        if (trimmed) {
            root.eqSavePresetRequested(trimmed.slice(0, EqEngine.EQ_PRESET_NAME_MAX));
        }
        presetNameInput.text = "";
        root.isNaming = false;
    }

    readonly property string statusSummary: {
        if (!root.eqEnabled) {
            return I18n.tr("Đang tắt", "Bypassed");
        }
        if (root.bitPerfectActive) {
            return I18n.tr("Đang bật • Xử lý trước khi xuất DAC", "Active • DSP before DAC output");
        }
        if (root.activePreset) {
            return I18n.tr(root.activePreset.vi, root.activePreset.en) + ": " + I18n.tr(root.activePreset.viHint, root.activePreset.enHint);
        }
        if (root.activeCustomPreset) {
            return root.activeCustomPreset.name;
        }
        if (root.isFlat) {
            return I18n.tr("Phẳng (0 dB)", "Flat (0 dB)");
        }
        return I18n.tr("Tùy chỉnh", "Custom");
    }

    // Optional Style 1 header when MochySidePanel hides cardHeader
    Item {
        id: eqHeader
        visible: root.showHeader
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.showHeader ? 52 : 0
        z: 10

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            text: I18n.tr("Bộ chỉnh âm", "Equalizer")
            font.family: Theme.fontFamily
            font.pixelSize: 16
            font.weight: Font.DemiBold
            color: "#ffffff"
        }

        Item {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 32; height: 32
            HoverHandler { id: hdrCloseH }
            Rectangle {
                anchors.fill: parent
                radius: 8
                color: hdrCloseH.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.22) : "transparent"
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

    ColumnLayout {
        id: bodyCol
        anchors.top: root.showHeader ? eqHeader.bottom : parent.top
        anchors.topMargin: root.showHeader ? 6 : (root.topInset + 8)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.bottomInset + 14
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 0

        // 1. Top toggle row (Liner OptionToggle anatomy)
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("Tinh chỉnh âm thanh theo từng dải tần", "Shape the sound band by band")
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: "#ffffff"
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: root.statusSummary
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Qt.rgba(1, 1, 1, 0.48)
                    elide: Text.ElideRight
                }
            }

            // Quiet Reset text action (only when any band != 0)
            Item {
                visible: !root.isFlat
                Layout.preferredWidth: resetLbl.implicitWidth + 8
                Layout.preferredHeight: 24
                HoverHandler { id: resetH }

                Text {
                    id: resetLbl
                    anchors.centerIn: parent
                    text: I18n.tr("Đặt lại", "Reset")
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: resetH.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.58)
                    Behavior on color { ColorAnimation { duration: 120 } }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.eqGainsUpdated(EqEngine.FLAT_EQ.slice())
                }
            }

            SpotifySwitch {
                checked: root.eqEnabled
                accentColor: root.accentColor
                onToggled: root.eqEnabledToggled(!root.eqEnabled)
            }
        }

        // 2. Category Segmented Tabs + Preset Grid (Liner exact order)
        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: 16
            spacing: 8

            // 4-tab segmented bar (accent-tinted glass, zero dead grey)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: 8
                color: "transparent"   // segmented track: hairline, no muddy tint
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.16)

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 2
                    spacing: 2

                    Repeater {
                        model: [
                            { id: "enhance", label: I18n.tr("Tinh chỉnh", "Enhance") },
                            { id: "genre",   label: I18n.tr("Thể loại", "Genres") },
                            { id: "accent",  label: I18n.tr("Điểm nhấn", "Accents") },
                            { id: "custom",  label: I18n.tr("Của tôi", "Mine") }
                        ]

                        delegate: Rectangle {
                            id: catTab
                            required property var modelData
                            readonly property bool selected: root.currentCategory === modelData.id
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 6
                            // solid accent pick with a dark label; a 0.24 tint over black reads muddy
                            color: selected ? root.accentColor
                                : (catH.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.10) : "transparent")
                            Behavior on color { ColorAnimation { duration: 140 } }
                            HoverHandler { id: catH }

                            Text {
                                anchors.centerIn: parent
                                text: catTab.modelData.label
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: catTab.selected ? "#14100a" : Qt.rgba(1, 1, 1, catH.hovered ? 0.78 : 0.50)
                                elide: Text.ElideRight
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.categoryPickedManually = true;
                                    root.currentCategory = catTab.modelData.id;
                                    root.isNaming = false;
                                }
                            }
                        }
                    }
                }
            }

            // Built-in Presets (Enhance / Genres / Accents: 3x3 or 3x2 grid)
            GridLayout {
                visible: root.currentCategory !== "custom"
                Layout.fillWidth: true
                columns: 3
                columnSpacing: 6
                rowSpacing: 6

                Repeater {
                    model: root.currentCategory !== "custom" ? EqEngine.presetsForCategory(root.currentCategory) : []

                    delegate: Rectangle {
                        id: presetBtn
                        required property var modelData
                        readonly property bool isActive: root.eqEnabled && root.activePreset && root.activePreset.id === modelData.id
                        Layout.fillWidth: true
                        height: 28
                        radius: 6
                        // resting chips are hairlines, not a muddy accent tint; accent edge on hover
                        color: isActive ? root.accentColor : "transparent"
                        border.width: isActive ? 0 : 1
                        border.color: preH.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45) : Qt.rgba(1, 1, 1, 0.16)
                        Behavior on color { ColorAnimation { duration: 120 } }
                        HoverHandler { id: preH }

                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: I18n.tr(presetBtn.modelData.vi, presetBtn.modelData.en)
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: presetBtn.isActive ? "#121214" : (preH.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.80))
                            elide: Text.ElideRight
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.applyGains(presetBtn.modelData.gains)
                        }
                    }
                }
            }

            // Custom Presets ("Mine")
            ColumnLayout {
                visible: root.currentCategory === "custom"
                Layout.fillWidth: true
                spacing: 6

                GridLayout {
                    visible: root.safeCustomPresets.length > 0
                    Layout.fillWidth: true
                    columns: 3
                    columnSpacing: 6
                    rowSpacing: 6

                    Repeater {
                        model: root.currentCategory === "custom" ? root.safeCustomPresets : []

                        delegate: Item {
                            id: customWrap
                            required property var modelData
                            readonly property bool isActive: root.eqEnabled && root.activeCustomPreset && root.activeCustomPreset.id === modelData.id
                            Layout.fillWidth: true
                            height: 28

                            HoverHandler { id: custH }

                            Rectangle {
                                anchors.fill: parent
                                radius: 6
                                color: customWrap.isActive ? root.accentColor : "transparent"
                                border.width: customWrap.isActive ? 0 : 1
                                border.color: custH.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45) : Qt.rgba(1, 1, 1, 0.16)
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    anchors.fill: parent
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 6
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    text: customWrap.modelData.name
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: customWrap.isActive ? "#121214" : (custH.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.80))
                                    elide: Text.ElideRight
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.applyGains(customWrap.modelData.gains)
                                }
                            }

                            // Hover delete badge (Muted Rose per DESIGN.md)
                            Rectangle {
                                visible: opacity > 0.01
                                opacity: (custH.hovered || delH.hovered) ? 1.0 : 0.0
                                Behavior on opacity { NumberAnimation { duration: 120 } }
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.topMargin: -4
                                anchors.rightMargin: -4
                                width: 16
                                height: 16
                                radius: 8
                                z: 5
                                color: delH.hovered ? Qt.rgba(239 / 255, 68 / 255, 68 / 255, 0.95) : Qt.rgba(244 / 255, 63 / 255, 94 / 255, 0.88)
                                HoverHandler { id: delH }

                                AppIcon {
                                    anchors.centerIn: parent
                                    source: "../assets/icons/material/ms-close.svg"
                                    iconSize: 10
                                    color: "#ffe4e6"
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.eqDeletePresetRequested(customWrap.modelData.id)
                                }
                            }
                        }
                    }
                }

                // Inline preset naming form
                RowLayout {
                    visible: root.isNaming
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        radius: 6
                        color: "transparent"
                        border.color: presetNameInput.activeFocus ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45) : Qt.rgba(1, 1, 1, 0.16)
                        border.width: 1

                        TextInput {
                            id: presetNameInput
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            verticalAlignment: TextInput.AlignVCenter
                            color: "#ffffff"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            maximumLength: EqEngine.EQ_PRESET_NAME_MAX
                            clip: true
                            selectByMouse: true
                            onAccepted: root.commitCustomName()
                            Keys.onEscapePressed: {
                                presetNameInput.text = "";
                                root.isNaming = false;
                            }

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: I18n.tr("Tên cấu hình", "Preset name")
                                color: Qt.rgba(1, 1, 1, 0.42)
                                font: presetNameInput.font
                                visible: !presetNameInput.text && !presetNameInput.inputMethodComposing
                            }
                        }
                    }

                    Rectangle {
                        readonly property bool ready: presetNameInput.text.trim() !== "" || presetNameInput.inputMethodComposing
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 28
                        radius: 6
                        color: ready ? root.accentColor : "transparent"
                        border.width: ready ? 0 : 1
                        border.color: Qt.rgba(1, 1, 1, 0.16)
                        opacity: ready ? 1.0 : 0.45

                        AppIcon {
                            anchors.centerIn: parent
                            source: "../assets/icons/material/ms-check.svg"
                            iconSize: 14
                            color: parent.ready ? "#121214" : "#ffffff"
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: parent.ready
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.commitCustomName()
                        }
                    }
                }

                // "+ Save current" button
                Rectangle {
                    visible: !root.isNaming
                    readonly property bool canSaveMore: root.safeCustomPresets.length < EqEngine.EQ_MAX_CUSTOM_PRESETS
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    radius: 6
                    color: "transparent"   // secondary: hairline, accent edge on hover
                    border.color: saveBtnH.hovered && canSaveMore ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45) : Qt.rgba(1, 1, 1, 0.16)
                    border.width: 1
                    opacity: canSaveMore ? 1.0 : 0.45
                    HoverHandler { id: saveBtnH }

                    Row {
                        anchors.centerIn: parent
                        spacing: 5

                        AppIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            source: "../assets/icons/material/ms-add.svg"
                            iconSize: 13
                            color: "#ffffff"
                            visible: root.safeCustomPresets.length < EqEngine.EQ_MAX_CUSTOM_PRESETS
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.safeCustomPresets.length < EqEngine.EQ_MAX_CUSTOM_PRESETS
                                ? I18n.tr("Lưu cấu hình hiện tại", "Save current")
                                : I18n.tr("Đã đạt tối đa 12 cấu hình", "Preset limit reached")
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: "#ffffff"
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: parent.canSaveMore
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.isNaming = true;
                            Qt.callLater(function() { presetNameInput.forceActiveFocus(); });
                        }
                    }
                }

                Text {
                    visible: root.safeCustomPresets.length === 0 && !root.isNaming
                    Layout.fillWidth: true
                    text: I18n.tr("Chỉnh các dải tần bên dưới rồi lưu lại để dùng sau", "Tune the bands below and save the curve to reuse it later")
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Qt.rgba(1, 1, 1, 0.42)
                    wrapMode: Text.Wrap
                }
            }
        }

        // Breathing room so the 10 faders anchor cleanly toward the bottom of MochySidePanel
        Item {
            Layout.fillHeight: true
            Layout.minimumHeight: 16
        }

        // 3. 10-Band Vertical Faders (clean Liner proportions scaled to panel height)
        Item {
            id: bandsBox
            Layout.fillWidth: true
            Layout.preferredHeight: bandsRow.trackHeight + 44

            // Lightning between neighbouring thumbs while a band is dragged (below the thumbs)
            EqLightning {
                anchors.fill: parent
                dragIndex: root.draggingBand
                spacing: bandsRow.width / 10
                accentColor: root.accentColor
                strength: root.eqEnabled ? 1.0 : 0.42
                thumbs: {
                    var w = bandsRow.width / 10, th = bandsRow.trackHeight, out = [];
                    var span = EqEngine.EQ_MAX_DB - EqEngine.EQ_MIN_DB;
                    for (let i = 0; i < root.safeGains.length; i++) {
                        const r = (root.safeGains[i] - EqEngine.EQ_MIN_DB) / span;
                        // 14 px value label + 8 px spacing above the track, 10 px thumb
                        out.push({ x: (i + 0.5) * w, y: 22 + Math.max(0, Math.min(th - 10, th * (1 - r) - 5)) + 5 });
                    }
                    return out;
                }
            }

            Row {
                id: bandsRow
                anchors.fill: parent
                spacing: 0

                readonly property real trackHeight: Math.max(136, Math.min(216, Math.round(root.height * 0.30)))

                Repeater {
                    model: EqEngine.EQ_BANDS

                    delegate: ColumnLayout {
                        id: bandCol
                        required property int index
                        required property var modelData

                        readonly property real bandVal: root.safeGains[index] !== undefined ? root.safeGains[index] : 0
                        readonly property real ratio: (bandVal - EqEngine.EQ_MIN_DB) / (EqEngine.EQ_MAX_DB - EqEngine.EQ_MIN_DB)
                        readonly property real zeroRatio: (0 - EqEngine.EQ_MIN_DB) / (EqEngine.EQ_MAX_DB - EqEngine.EQ_MIN_DB)
                        readonly property real fillBottomRatio: Math.min(ratio, zeroRatio)
                        readonly property real fillHeightRatio: Math.abs(ratio - zeroRatio)

                        width: bandsRow.width / 10
                        spacing: 8

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredHeight: 14
                            text: EqEngine.formatEqDb(bandCol.bandVal)
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: Math.abs(bandCol.bandVal) > 0.01 ? "#ffffff" : Qt.rgba(1, 1, 1, 0.40)
                        }

                        Item {
                            id: trackBox
                            Layout.fillWidth: true
                            Layout.preferredHeight: bandsRow.trackHeight
                            opacity: root.eqEnabled ? 1.0 : 0.42
                            Behavior on opacity { NumberAnimation { duration: 150 } }

                            function updateFromY(localY) {
                                if (height <= 0) return;
                                var r = 1.0 - (localY / height);
                                var db = EqEngine.EQ_MIN_DB + r * (EqEngine.EQ_MAX_DB - EqEngine.EQ_MIN_DB);
                                root.setBand(bandCol.index, db);
                            }

                            // Rail
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: 4
                                radius: 2
                                color: Qt.rgba(1, 1, 1, 0.09)
                            }

                            // Fill from 0 dB center
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 4
                                radius: 2
                                color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.88)
                                y: trackBox.height * (1.0 - (bandCol.fillBottomRatio + bandCol.fillHeightRatio))
                                height: Math.max(0, trackBox.height * bandCol.fillHeightRatio)
                            }

                            // Thumb
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 15
                                height: 10
                                radius: 4
                                color: "#ffffff"
                                y: Math.max(0, Math.min(trackBox.height - height, trackBox.height * (1.0 - bandCol.ratio) - height / 2))
                                scale: (bandH.hovered || bandArea.pressed) ? 1.12 : 1.0
                                Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                            }

                            HoverHandler { id: bandH }

                            MouseArea {
                                id: bandArea
                                anchors.fill: parent
                                cursorShape: Qt.SizeVerCursor
                                preventStealing: true
                                onPressedChanged: {
                                    if (pressed) root.draggingBand = bandCol.index;
                                    else if (root.draggingBand === bandCol.index) root.draggingBand = -1;
                                }
                                onPressed: mouse => trackBox.updateFromY(mouse.y)
                                onPositionChanged: mouse => {
                                    if (pressed) trackBox.updateFromY(mouse.y);
                                }
                                onDoubleClicked: root.setBand(bandCol.index, 0)
                                onWheel: wheel => {
                                    wheel.accepted = true;
                                    var step = wheel.angleDelta.y > 0 ? 0.5 : -0.5;
                                    root.setBand(bandCol.index, bandCol.bandVal + step);
                                }
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: EqEngine.formatEqFrequency(bandCol.modelData)
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            color: Qt.rgba(1, 1, 1, 0.42)
                        }
                    }
                }
            }
        }
    }
}
