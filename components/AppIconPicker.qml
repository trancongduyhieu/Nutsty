import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Effects
import "."
import "cover_art.js" as CoverArt

ColumnLayout {
    id: root
    property string selection: "default"
    property string customSource: ""
    property bool busy: false
    property bool failed: false
    property color accentColor: Theme.accent
    signal selected(string choice)

    readonly property bool wide: width >= 520
    readonly property string mood: selection.split("@")[0]
    readonly property string chosenTint: selection.split("@")[1] || ""
    readonly property var logos: [
        { id: "default", label: I18n.tr("Mặc định", "Default") },
        { id: "gold", label: I18n.tr("Viền vàng", "Gold") },
        { id: "mono", label: I18n.tr("Đơn sắc", "Mono") },
        { id: "pixel", label: I18n.tr("Điểm ảnh", "Pixel") },
        { id: "glass", label: I18n.tr("Kính lỏng", "Glass") },
        { id: "clay", label: I18n.tr("Đất nặn", "Clay") }
    ]
    readonly property var mascots: [
        { id: "honey", label: I18n.tr("Mật ong", "Honey") },
        { id: "midnight", label: I18n.tr("Đêm tím", "Midnight") },
        { id: "paper", label: I18n.tr("Giấy kem", "Cream") },
        { id: "sleepy", label: I18n.tr("Buồn ngủ", "Sleepy") },
        { id: "surprised", label: I18n.tr("Giật mình", "Startled") },
        { id: "laughing", label: I18n.tr("Cười lớn", "Laughing") }
    ]
    readonly property var colors: [
        { hex: "", label: I18n.tr("Màu gốc", "Original") },
        { hex: "none", label: I18n.tr("Không màu", "No colour") },
        { hex: "deb06c", label: I18n.tr("Vàng mật ong", "Honey gold") },
        { hex: "f4e6d2", label: I18n.tr("Kem nhạt", "Soft cream") },
        { hex: "eaa18b", label: I18n.tr("Hồng đào", "Peach") },
        { hex: "a5c8a8", label: I18n.tr("Xanh bạc hà", "Mint") },
        { hex: "93addc", label: I18n.tr("Xanh lam", "Blue") },
        { hex: "a892c8", label: I18n.tr("Tím hoa cà", "Lilac") },
        { hex: "2c2346", label: I18n.tr("Tím than", "Deep violet") }
    ]
    readonly property bool mascotSelected: mascots.some(option => option.id === mood)
    readonly property var selectedOption: logos.concat(mascots).find(option => option.id === mood) || logos[0]
    readonly property bool customTint: /^[0-9a-f]{6}$/.test(chosenTint) && !colors.some(option => option.hex === chosenTint)

    // Custom colour: a draft the preview follows until "Use this colour" saves it
    property bool editing: false
    // Keep the exact slider coordinates even when multiple colours clip to the same HEX.
    property var draftLch: CoverArt.hexToOklch("#c98f5a")
    readonly property string draft: CoverArt.oklchToHex(draftLch.l, draftLch.c, draftLch.h).slice(1).toLowerCase()
    readonly property string shownTint: editing ? draft : chosenTint
    onSelectionChanged: if (!mascotSelected) editing = false

    function pick(choice) {
        if (choice !== selection || failed) root.selected(choice);
    }
    function portrait(choice) { return Qt.resolvedUrl("../assets/app-icons/portraits/" + choice + ".png"); }
    function openEditor() {
        draftLch = CoverArt.hexToOklch("#" + (/^[0-9a-f]{6}$/.test(chosenTint) ? chosenTint : "c98f5a"));
        editing = true;
    }
    function setDraft(l, c, h) {
        draftLch = { l: l, c: c, h: h };
    }
    function tintLabel(tint) {
        const known = colors.find(option => option.hex === tint);
        return known ? known.label : "#" + tint.toUpperCase();
    }

    function bundledArt(choice) {
        return choice === "default" ? Qt.resolvedUrl("../assets/icons/nutsty.png")
             : Qt.resolvedUrl("../assets/app-icons/" + choice + ".png");
    }

    spacing: 12

    Text {
        text: I18n.tr("Biểu tượng ứng dụng", "App icon")
        font.family: Theme.fontFamily
        font.pixelSize: 13
        font.bold: true
        color: Theme.textPrimary
    }

    GridLayout {
        Layout.fillWidth: true
        columns: root.wide ? 2 : 1
        columnSpacing: 18
        rowSpacing: 12

        ColumnLayout {
            Layout.fillWidth: !root.wide
            Layout.preferredWidth: root.wide ? 118 : -1
            Layout.alignment: Qt.AlignTop
            spacing: 6

            IconArt {
                Layout.alignment: Qt.AlignHCenter
                size: root.wide ? 96 : 72
                choice: root.mood
                tint: root.mascotSelected ? root.shownTint : ""
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.selectedOption.label
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.bold: true
                color: Theme.textPrimary
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.busy ? I18n.tr("Đang áp dụng…", "Applying…")
                    : root.editing ? I18n.tr("Đang xem thử", "Previewing")
                    : I18n.tr("Đang dùng", "In use")
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: Theme.textSecondary
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 10

            IconStrip {
                Layout.fillWidth: true
                title: I18n.tr("Biểu trưng Nutsty", "Nutsty logo")
                options: root.logos
            }

            IconStrip {
                Layout.fillWidth: true
                title: I18n.tr("Linh vật", "Mascot")
                options: root.mascots
            }

            ColumnLayout {
                Layout.fillWidth: true
                visible: root.mascotSelected
                spacing: 4

                Text {
                    text: I18n.tr("Màu nền linh vật", "Mascot background")
                          + (root.shownTint ? " · " + root.tintLabel(root.shownTint) : "")
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Theme.textSecondary
                }

                Flow {
                    Layout.fillWidth: true
                    Layout.preferredHeight: implicitHeight
                    spacing: 4

                    Repeater {
                        model: root.visible && root.mascotSelected ? root.colors : []

                        delegate: Button {
                            id: swatch
                            required property var modelData
                            readonly property bool original: !modelData.hex
                            readonly property bool clear: modelData.hex === "none"
                            readonly property bool selected: !root.editing && modelData.hex === root.chosenTint
                            width: original ? 62 : 32
                            height: 34
                            text: original ? modelData.label : ""
                            enabled: !root.busy
                            hoverEnabled: true
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: modelData.label
                            Accessible.checkable: true
                            Accessible.checked: selected
                            onClicked: {
                                root.editing = false;
                                if (!selected || root.failed)
                                    root.selected(root.mood + (original ? "" : "@" + modelData.hex));
                            }

                            PickerTip {
                                visible: !swatch.original && (swatch.hovered || swatch.visualFocus)
                                text: swatch.modelData.label
                            }

                            background: Rectangle {
                                radius: 7
                                color: "transparent"
                                border.width: 1
                                border.color: swatch.visualFocus ? Theme.textPrimary : swatch.selected ? root.accentColor
                                            : swatch.hovered ? Qt.rgba(1, 1, 1, 0.35) : Qt.rgba(1, 1, 1, 0.16)
                            }

                            contentItem: Item {
                                Text {
                                    anchors.centerIn: parent
                                    visible: swatch.original
                                    text: swatch.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    color: swatch.selected ? root.accentColor : Theme.textPrimary
                                }
                                Rectangle {
                                    anchors.centerIn: parent
                                    visible: !swatch.original && !swatch.clear
                                    width: 20; height: 20
                                    radius: 4
                                    color: swatch.original || swatch.clear ? "transparent" : "#" + swatch.modelData.hex
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, 0.14)
                                }
                                // "no colour": the checkerboard everyone reads as transparent
                                Canvas {
                                    anchors.centerIn: parent
                                    visible: swatch.clear
                                    width: 20; height: 20
                                    onPaint: {
                                        const ctx = getContext("2d");
                                        ctx.reset();
                                        ctx.beginPath();
                                        ctx.roundedRect(0, 0, width, height, 4, 4);
                                        ctx.clip();
                                        for (let y = 0; y < height; y += 5)
                                            for (let x = 0; x < width; x += 5) {
                                                ctx.fillStyle = ((x + y) / 5) % 2 === 0 ? "#d9d9dc" : "#8e8e94";
                                                ctx.fillRect(x, y, 5, 5);
                                            }
                                    }
                                }
                            }
                        }
                    }

                    // Any colour: a hue wheel until one is picked, then that colour with a pen
                    Button {
                        id: customSwatch
                        readonly property string hex: root.editing ? root.draft : (root.customTint ? root.chosenTint : "")
                        width: 32
                        height: 34
                        enabled: !root.busy
                        hoverEnabled: true
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: I18n.tr("Tự chọn màu", "Pick any colour")
                        Accessible.checkable: true
                        Accessible.checked: root.editing || root.customTint
                        onClicked: root.editing ? (root.editing = false) : root.openEditor()

                        PickerTip {
                            visible: customSwatch.hovered || customSwatch.visualFocus
                            text: I18n.tr("Tự chọn màu", "Pick any colour")
                        }

                        background: Rectangle {
                            radius: 7
                            color: "transparent"
                            border.width: 1
                            border.color: customSwatch.visualFocus ? Theme.textPrimary
                                        : root.editing || root.customTint ? root.accentColor
                                        : customSwatch.hovered ? Qt.rgba(1, 1, 1, 0.35) : Qt.rgba(1, 1, 1, 0.16)
                        }

                        contentItem: Item {
                            Canvas {
                                id: wheel
                                anchors.centerIn: parent
                                width: 20; height: 20
                                property string hex: customSwatch.hex
                                onHexChanged: requestPaint()
                                onPaint: {
                                    const ctx = getContext("2d");
                                    ctx.reset();
                                    ctx.beginPath();
                                    ctx.roundedRect(0, 0, width, height, 4, 4);
                                    ctx.clip();
                                    if (hex) {
                                        ctx.fillStyle = "#" + hex;
                                    } else {
                                        const g = ctx.createConicalGradient(width / 2, height / 2, 0);
                                        for (let i = 0; i <= 6; i++) g.addColorStop(i / 6, Qt.hsla(i / 6, 0.62, 0.62, 1));
                                        ctx.fillStyle = g;
                                    }
                                    ctx.fillRect(0, 0, width, height);
                                }
                            }
                            AppIcon {
                                anchors.centerIn: parent
                                iconSize: 12
                                source: customSwatch.hex ? "../assets/icons/material/ms-tune.svg" : "../assets/icons/material/ms-add.svg"
                                color: !customSwatch.hex || CoverArt.hexToOklch("#" + customSwatch.hex).l > 0.62 ? "#14100a" : "#ffffff"
                            }
                        }
                    }
                }

                // The custom colour editor, Mochy's three OKLCH sliders plus a colour code
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 12
                    visible: root.editing
                    spacing: 8

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 3
                        columnSpacing: 12
                        rowSpacing: 6

                        SliderLabel { text: I18n.tr("Sắc màu", "Hue") }
                        ColorSlider {
                            from: 0; to: 360
                            value: root.draftLch.h
                            stops: [0, 1, 2, 3, 4, 5, 6].map(i => CoverArt.oklchToHex(Math.max(root.draftLch.l, 0.6),
                                                                                      Math.max(root.draftLch.c, 0.12), i * 60))
                            onMoved: root.setDraft(root.draftLch.l, root.draftLch.c, value)
                        }
                        SliderValue { text: Math.round(root.draftLch.h) + "°" }

                        SliderLabel { text: I18n.tr("Độ đậm", "Saturation") }
                        ColorSlider {
                            from: 0; to: 0.32
                            value: root.draftLch.c
                            stops: [0, 1, 2, 3, 4, 5, 6].map(i => CoverArt.oklchToHex(root.draftLch.l, 0.32 * i / 6, root.draftLch.h))
                            onMoved: root.setDraft(root.draftLch.l, value, root.draftLch.h)
                        }
                        SliderValue { text: Math.round(root.draftLch.c / 0.32 * 100) + "%" }

                        SliderLabel { text: I18n.tr("Độ sáng", "Lightness") }
                        ColorSlider {
                            from: 0.12; to: 0.97
                            value: root.draftLch.l
                            stops: [0, 1, 2, 3, 4, 5, 6].map(i => CoverArt.oklchToHex(0.12 + 0.85 * i / 6, root.draftLch.c, root.draftLch.h))
                            onMoved: root.setDraft(value, root.draftLch.c, root.draftLch.h)
                        }
                        SliderValue { text: Math.round(root.draftLch.l * 100) + "%" }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 104
                            Layout.preferredHeight: 32
                            radius: 8
                            color: "transparent"
                            border.width: 1
                            border.color: hexInput.activeFocus ? root.accentColor : Qt.rgba(1, 1, 1, 0.16)

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: "#"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                color: Theme.textSecondary
                            }
                            TextField {
                                id: hexInput
                                anchors.fill: parent
                                anchors.leftMargin: 22
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                background: null
                                color: Theme.textPrimary
                                selectionColor: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45)
                                selectedTextColor: "#14100a"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.features: { "tnum": 1 }
                                font.capitalization: Font.AllUppercase
                                maximumLength: 7
                                selectByMouse: true
                                Accessible.name: I18n.tr("Mã màu", "Colour code")
                                text: root.draft
                                onEditingFinished: {
                                    const v = text.trim().replace("#", "").toLowerCase();
                                    if (v !== root.draft && /^[0-9a-f]{6}$/.test(v))
                                        root.draftLch = CoverArt.hexToOklch("#" + v);
                                    text = Qt.binding(() => root.draft);
                                }
                            }
                        }

                        Item { Layout.fillWidth: true }

                        PickerAction {
                            label: I18n.tr("Hủy", "Cancel")
                            onClicked: root.editing = false
                        }
                        PickerAction {
                            label: I18n.tr("Áp dụng màu", "Use this colour")
                            primary: true
                            enabled: !root.busy
                            onClicked: {
                                const tint = root.draft;
                                root.editing = false;
                                root.pick(root.mood + "@" + tint);
                            }
                        }
                    }
                }
            }
        }
    }

    component IconStrip: ColumnLayout {
        id: strip
        property string title
        property var options
        spacing: 4

        Text {
            text: strip.title
            font.family: Theme.fontFamily
            font.pixelSize: 11
            color: Theme.textSecondary
        }

        // Both strips share one column count, so logos and mascots line up in the same columns
        GridLayout {
            id: grid
            readonly property int slots: Math.max(root.logos.length, root.mascots.length)
            Layout.fillWidth: true
            columnSpacing: 4
            rowSpacing: 4
            columns: width >= slots * 64 + (slots - 1) * columnSpacing ? slots : 3

            Repeater {
                model: root.visible ? strip.options : []

                delegate: Button {
                    id: tile
                    required property var modelData
                    readonly property bool selected: root.mood === modelData.id
                    readonly property bool mascot: root.mascots.some(option => option.id === modelData.id)
                    text: modelData.label
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 61
                    padding: 2
                    enabled: !root.busy
                    hoverEnabled: true
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: text
                    Accessible.checkable: true
                    Accessible.checked: selected
                    // A mascot keeps the background already chosen, so trying faces does not reset it
                    onClicked: {
                        root.editing = false;
                        if (!selected || root.failed)
                            root.selected(selected ? root.selection
                                : modelData.id + (mascot && root.chosenTint ? "@" + root.chosenTint : ""));
                    }

                    PickerTip {
                        visible: tile.hovered && tileLabel.truncated
                        text: tile.text
                    }

                    background: Rectangle {
                        radius: 8
                        color: "transparent"
                        border.width: 1
                        border.color: tile.visualFocus ? Theme.textPrimary : tile.selected ? root.accentColor
                                      : tile.hovered ? Qt.rgba(1, 1, 1, 0.22) : "transparent"
                    }

                    contentItem: Column {
                        spacing: 3

                        // Mascots wear the background in use (or the one being previewed)
                        IconArt {
                            anchors.horizontalCenter: parent.horizontalCenter
                            size: 36
                            choice: tile.modelData.id
                            tint: tile.mascot ? root.shownTint : ""
                        }

                        Text {
                            id: tileLabel
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: tile.text
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            color: tile.selected ? root.accentColor : Theme.textPrimary
                        }
                    }
                }
            }

            // Empty cells keep a shorter strip on the same columns as the longer one
            Repeater {
                model: grid.columns === grid.slots ? grid.slots - strip.options.length : 0
                delegate: Item { Layout.fillWidth: true; Layout.preferredWidth: 1 }
            }
        }
    }

    // The icon as the platform will draw it. Mascots with a background colour are composed here
    // the way backend/app_icons.py composes the file: the portrait on a rounded tile, masked.
    component IconArt: Item {
        id: art
        property real size: 48
        property string choice: "default"
        property string tint: ""
        readonly property bool mascot: root.mascots.some(option => option.id === choice)
        readonly property bool composed: mascot && tint !== ""
        readonly property bool clear: tint === "none"
        // 12 px margin and 104 px corner on the backend's 512 px canvas
        readonly property real inset: size * 12 / 512
        implicitWidth: size
        implicitHeight: size
        width: size
        height: size

        Image {
            anchors.fill: parent
            visible: !art.composed
            sourceSize: Qt.size(art.size * 2, art.size * 2)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            source: art.composed ? "" : (art.choice === root.mood && !root.editing && root.customSource
                                         && root.chosenTint === art.tint ? root.customSource : root.bundledArt(art.choice))
        }

        Rectangle {
            id: tileMask
            anchors.fill: parent
            anchors.margins: art.inset
            radius: art.size * 104 / 512
            visible: false
            layer.enabled: true
        }

        Item {
            anchors.fill: parent
            visible: art.composed
            layer.enabled: art.composed && !art.clear
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: tileMask
                autoPaddingEnabled: false
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: art.inset
                radius: art.size * 104 / 512
                visible: !art.clear
                color: art.composed && !art.clear ? "#" + art.tint : "transparent"
            }
            Image {
                anchors.fill: parent
                anchors.margins: art.clear ? 0 : art.inset
                sourceSize: Qt.size(art.size * 2, art.size * 2)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                source: art.composed ? root.portrait(art.choice) : ""
            }
        }
    }

    component ColorSlider: Slider {
        id: cs
        property var stops: []
        Layout.fillWidth: true
        implicitHeight: 22
        background: Rectangle {
            x: cs.leftPadding
            y: cs.topPadding + cs.availableHeight / 2 - height / 2
            width: cs.availableWidth
            height: 8
            radius: 4
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: cs.stops[0] || "black" }
                GradientStop { position: 1 / 6; color: cs.stops[1] || "black" }
                GradientStop { position: 2 / 6; color: cs.stops[2] || "black" }
                GradientStop { position: 3 / 6; color: cs.stops[3] || "black" }
                GradientStop { position: 4 / 6; color: cs.stops[4] || "black" }
                GradientStop { position: 5 / 6; color: cs.stops[5] || "black" }
                GradientStop { position: 1.0; color: cs.stops[6] || "black" }
            }
        }
        handle: Rectangle {
            x: cs.leftPadding + cs.visualPosition * (cs.availableWidth - width)
            y: cs.topPadding + cs.availableHeight / 2 - height / 2
            width: 16; height: 16; radius: 8
            color: "#ffffff"
            border.color: Qt.rgba(0, 0, 0, 0.35)
            border.width: 1
            scale: cs.pressed ? 1.15 : 1.0
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }
    }

    component SliderLabel: Text {
        Layout.preferredWidth: 72
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: Theme.textSecondary
    }

    component SliderValue: Text {
        Layout.preferredWidth: 36
        horizontalAlignment: Text.AlignRight
        font.family: Theme.fontFamily
        font.pixelSize: 11
        font.features: { "tnum": 1 }
        color: Theme.textPrimary
    }

    // Apply is the one solid accent button (dark glyph on accent); Cancel is a ghost
    component PickerAction: AbstractButton {
        id: btn
        property string label
        property bool primary: false
        implicitWidth: btnText.implicitWidth + 28
        implicitHeight: 32
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        Accessible.role: Accessible.Button
        Accessible.name: label
        opacity: enabled ? 1 : 0.5

        background: Rectangle {
            radius: 8
            color: btn.primary ? (btn.pressed ? Qt.darker(root.accentColor, 1.12) : root.accentColor)
                 : btn.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.12) : "transparent"
            border.width: btn.primary ? 0 : 1
            border.color: btn.visualFocus ? Theme.textPrimary
                        : btn.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45)
                        : Qt.rgba(1, 1, 1, 0.16)
        }
        contentItem: Text {
            id: btnText
            text: btn.label
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: btn.primary ? "#14100a" : Theme.textPrimary
        }
    }

    component PickerTip: ToolTip {
        id: tip
        delay: 420
        padding: 7
        contentItem: Text {
            text: tip.text
            font.family: Theme.fontFamily
            font.pixelSize: 11
            color: Theme.textPrimary
        }
        background: Rectangle {
            radius: 6
            color: Qt.rgba(0.06 + root.accentColor.r * 0.08, 0.06 + root.accentColor.g * 0.08,
                           0.08 + root.accentColor.b * 0.12, 0.96)
            border.color: Qt.rgba(1, 1, 1, 0.16)
        }
    }

    Text {
        visible: root.failed
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: I18n.tr("Chưa lưu được biểu tượng. Hãy thử lại.", "Couldn't save the icon. Try again.")
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: "#fda4af"
    }
}
