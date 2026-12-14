import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Effects
import "."
import "cover_art.js" as CoverArt

// Settings > Appearance > App icon. A preview stage shows the icon as it will sit on a dark and a
// light taskbar; the right column picks a logo or a mascot, and for a mascot its background:
// none (a cut-out sticker), the artwork's own, a preset, or any colour from the OKLCH sliders
// Mochy's cover maker uses. The choice string is "<id>", "<mood>@<rrggbb>" or "<mood>@none".
ColumnLayout {
    id: root
    property string selection: "default"
    property string customSource: ""
    property bool busy: false
    property bool failed: false
    property color accentColor: Theme.accent
    signal selected(string choice)

    readonly property string mood: selection.split("@")[0]
    readonly property string chosenTint: selection.split("@")[1] || ""
    readonly property var logos: [
        { id: "default", label: I18n.tr("Mặc định", "Default") },
        { id: "gold", label: I18n.tr("Viền vàng", "Gold") },
        { id: "mono", label: I18n.tr("Đơn sắc", "Mono") },
        { id: "pixel", label: I18n.tr("Điểm ảnh", "Pixel") },
        { id: "glass", label: I18n.tr("Kính lỏng", "Liquid glass") }
    ]
    readonly property var mascots: [
        { id: "honey", label: I18n.tr("Mật ong", "Honey") },
        { id: "midnight", label: I18n.tr("Đêm tím", "Midnight") },
        { id: "paper", label: I18n.tr("Giấy kem", "Cream") },
        { id: "sleepy", label: I18n.tr("Buồn ngủ", "Sleepy") },
        { id: "surprised", label: I18n.tr("Giật mình", "Startled") },
        { id: "laughing", label: I18n.tr("Cười lớn", "Laughing") }
    ]
    readonly property var presets: [
        { hex: "deb06c", label: I18n.tr("Vàng mật ong", "Honey gold") },
        { hex: "f4e6d2", label: I18n.tr("Kem nhạt", "Soft cream") },
        { hex: "eaa18b", label: I18n.tr("Hồng đào", "Peach") },
        { hex: "a5c8a8", label: I18n.tr("Xanh bạc hà", "Mint") },
        { hex: "93addc", label: I18n.tr("Xanh lam", "Blue") },
        { hex: "a892c8", label: I18n.tr("Tím hoa cà", "Lilac") },
        { hex: "2c2346", label: I18n.tr("Tím đêm", "Midnight violet") }
    ]
    readonly property bool mascotSelected: mascots.some(option => option.id === mood)
    readonly property var selectedOption: logos.concat(mascots).find(option => option.id === mood) || logos[0]
    readonly property bool customTint: /^[0-9a-f]{6}$/.test(chosenTint) && !presets.some(p => p.hex === chosenTint)

    // The custom colour editor: a draft the preview follows until "Apply" saves it
    property bool editing: false
    property string draft: "c98f5a"
    readonly property var draftLch: CoverArt.hexToOklch("#" + draft)
    onSelectionChanged: if (!mascotSelected) editing = false

    // What the stage shows: the draft while editing, otherwise the saved choice
    readonly property string shownTint: editing ? draft : chosenTint

    function bundledArt(choice) {
        return choice === "default" ? Qt.resolvedUrl("../assets/icons/nutsty.png")
             : Qt.resolvedUrl("../assets/app-icons/" + choice + ".png");
    }
    function portrait(choice) { return Qt.resolvedUrl("../assets/app-icons/portraits/" + choice + ".png"); }
    function tintLabel(tint) {
        if (tint === "none") return I18n.tr("Không màu", "No colour");
        if (!tint) return I18n.tr("Màu gốc", "Original");
        const preset = presets.find(p => p.hex === tint);
        return preset ? preset.label : "#" + tint.toUpperCase();
    }
    function pick(choice) {
        if (choice !== selection || failed) root.selected(choice);
    }
    function openEditor() {
        if (/^[0-9a-f]{6}$/.test(chosenTint)) draft = chosenTint;
        editing = true;
    }
    function setDraft(l, c, h) {
        draft = CoverArt.oklchToHex(l, c, h).replace("#", "").toLowerCase();
    }

    spacing: 10

    // Title left, what is in use right: the tiles below carry no captions, so this line names them
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Text {
            text: I18n.tr("Biểu tượng ứng dụng", "App icon")
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: Theme.textPrimary
        }
        Item { Layout.fillWidth: true }
        Text {
            Layout.maximumWidth: root.width * 0.55
            elide: Text.ElideRight
            text: root.busy ? I18n.tr("Đang áp dụng…", "Applying…")
                : root.selectedOption.label + (root.mascotSelected ? "  ·  " + root.tintLabel(root.shownTint) : "")
                  + (root.editing ? "  ·  " + I18n.tr("xem thử", "preview") : "")
            font.family: Theme.fontFamily
            font.pixelSize: 12
            color: root.editing ? root.accentColor : Theme.textSecondary
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 16

        // The icon, then as it reads on a dark and a light taskbar
        Column {
            Layout.alignment: Qt.AlignTop
            spacing: 6

            IconArt {
                size: 72
                choice: root.mood
                tint: root.shownTint
            }

            Row {
                spacing: 4
                Repeater {
                    model: ["#0e0e10", "#f3f3f3"]
                    delegate: Rectangle {
                        required property string modelData
                        width: 34; height: 26
                        radius: 6
                        color: modelData
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.10)
                        IconArt {
                            anchors.centerIn: parent
                            size: 18
                            choice: root.mood
                            tint: root.shownTint
                        }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: 10

            // Logos, a hairline, then the mascots: one row, names on hover
            Flow {
                Layout.fillWidth: true
                spacing: 3

                Repeater {
                    model: root.visible ? root.logos : []
                    delegate: ChoiceTile { choice: modelData.id; label: modelData.label }
                }
                Item {
                    width: 9; height: 38
                    Rectangle {
                        anchors.centerIn: parent
                        width: 1; height: 22
                        color: Qt.rgba(1, 1, 1, 0.16)
                    }
                }
                Repeater {
                    model: root.visible ? root.mascots : []
                    // a mascot keeps the background you picked when you switch faces
                    delegate: ChoiceTile {
                        choice: modelData.id
                        label: modelData.label
                        tint: root.mascotSelected ? root.chosenTint : ""
                    }
                }
            }

            Flow {
                Layout.fillWidth: true
                visible: root.mascotSelected
                spacing: 6

                Text {
                    height: 26
                    rightPadding: 4
                    verticalAlignment: Text.AlignVCenter
                    text: I18n.tr("Màu nền", "Background")
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Theme.textSecondary
                }
                Swatch {
                    kind: "none"
                    label: I18n.tr("Không màu", "No colour")
                    chosen: !root.editing && root.chosenTint === "none"
                    onPicked: { root.editing = false; root.pick(root.mood + "@none"); }
                }
                Swatch {
                    kind: "original"
                    label: I18n.tr("Màu gốc", "Original")
                    chosen: !root.editing && root.chosenTint === ""
                    onPicked: { root.editing = false; root.pick(root.mood); }
                }
                Repeater {
                    model: root.visible && root.mascotSelected ? root.presets : []
                    delegate: Swatch {
                        required property var modelData
                        kind: "color"
                        hex: modelData.hex
                        label: modelData.label
                        chosen: !root.editing && root.chosenTint === modelData.hex
                        onPicked: { root.editing = false; root.pick(root.mood + "@" + modelData.hex); }
                    }
                }
                Swatch {
                    kind: "custom"
                    hex: root.editing ? root.draft : (root.customTint ? root.chosenTint : "")
                    label: I18n.tr("Tự chọn màu", "Pick any colour")
                    chosen: root.editing || root.customTint
                    onPicked: root.editing ? (root.editing = false) : root.openEditor()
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
                        onMoved: root.setDraft(root.draftLch.l, Math.max(root.draftLch.c, 0.02), value)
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
                                if (/^[0-9a-f]{6}$/.test(v)) root.draft = v;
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

    Text {
        visible: root.failed
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: I18n.tr("Chưa lưu được biểu tượng. Hãy thử lại.", "Couldn't save the icon. Try again.")
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: "#fda4af"
    }

    // ---- Pieces --------------------------------------------------------------------------------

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

    // A logo or mascot: the art alone, a ring when chosen, its name on hover (the header names the choice)
    component ChoiceTile: AbstractButton {
        id: tile
        property string choice
        property string label
        property string tint: ""
        readonly property bool chosen: root.mood === choice
        width: 38
        height: 38
        enabled: !root.busy
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        Accessible.role: Accessible.RadioButton
        Accessible.name: label
        Accessible.checkable: true
        Accessible.checked: chosen
        onClicked: root.pick(tint && tint !== "" ? choice + "@" + tint : choice)

        Rectangle {
            anchors.fill: parent
            radius: 10
            color: "transparent"
            border.width: tile.chosen || tile.visualFocus ? 2 : 1
            border.color: tile.visualFocus ? Theme.textPrimary
                        : tile.chosen ? root.accentColor
                        : tile.hovered ? Qt.rgba(1, 1, 1, 0.28) : "transparent"
            Behavior on border.color { ColorAnimation { duration: 140 } }
        }

        IconArt {
            anchors.centerIn: parent
            size: 30
            choice: tile.choice
            tint: tile.tint
            scale: tile.pressed ? 0.92 : (tile.hovered && !tile.chosen ? 1.08 : 1.0)
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        }

        PickerTip {
            visible: tile.hovered || tile.visualFocus
            text: tile.label
        }
    }

    // A background swatch: none (checkerboard), the artwork's own colours, a colour, or the
    // custom colour wheel. Chosen draws a ring outside it, as Mochy's cover tiles do.
    component Swatch: AbstractButton {
        id: sw
        property string kind: "color"
        property string hex: ""
        property string label: ""
        property bool chosen: false
        signal picked()
        width: 26; height: 26
        enabled: !root.busy
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        Accessible.role: Accessible.RadioButton
        Accessible.name: label
        Accessible.checkable: true
        Accessible.checked: chosen
        onClicked: sw.picked()

        Rectangle {
            x: -3; y: -3
            width: sw.width + 6; height: sw.height + 6
            radius: 9
            color: "transparent"
            border.width: 2
            border.color: sw.visualFocus ? Theme.textPrimary
                        : sw.chosen ? root.accentColor
                        : sw.hovered ? Qt.rgba(1, 1, 1, 0.28) : "transparent"
            Behavior on border.color { ColorAnimation { duration: 140 } }
        }

        Canvas {
            id: face
            anchors.fill: parent
            property string kind: sw.kind
            property string hex: sw.hex
            onKindChanged: requestPaint()
            onHexChanged: requestPaint()
            onWidthChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                const w = width, h = height, r = 6;
                ctx.reset();
                ctx.beginPath();
                ctx.roundedRect(0.5, 0.5, w - 1, h - 1, r, r);
                ctx.closePath();
                ctx.save();
                ctx.clip();
                if (kind === "none") {
                    // the universal sign for "transparent": a light and dark checkerboard
                    const cell = 5;
                    for (let y = 0; y < h; y += cell)
                        for (let x = 0; x < w; x += cell) {
                            ctx.fillStyle = ((x + y) / cell) % 2 === 0 ? "#d9d9dc" : "#8e8e94";
                            ctx.fillRect(x, y, cell, cell);
                        }
                } else if (kind === "custom" && !hex) {
                    // no custom colour yet: a hue wheel says "any colour"
                    const g = ctx.createConicalGradient(w / 2, h / 2, 0);
                    for (let i = 0; i <= 6; i++)
                        g.addColorStop(i / 6, Qt.hsla(i / 6, 0.62, 0.62, 1));
                    ctx.fillStyle = g;
                    ctx.fillRect(0, 0, w, h);
                } else if (kind === "color" || kind === "custom") {
                    ctx.fillStyle = "#" + hex;
                    ctx.fillRect(0, 0, w, h);
                }
                ctx.restore();
                ctx.lineWidth = 1;
                ctx.strokeStyle = "rgba(255,255,255,0.16)";
                ctx.stroke();
            }
        }

        // the artwork's own background, shown by the artwork itself
        Image {
            anchors.fill: parent
            anchors.margins: 1
            visible: sw.kind === "original"
            sourceSize: Qt.size(60, 60)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            source: sw.kind === "original" ? root.bundledArt(root.mood) : ""
        }

        // a custom colour already picked keeps a small pen so it still reads as "edit"
        AppIcon {
            anchors.centerIn: parent
            visible: sw.kind === "custom"
            iconSize: 14
            source: sw.hex ? "../assets/icons/material/ms-tune.svg" : "../assets/icons/material/ms-add.svg"
            color: !sw.hex || CoverArt.hexToOklch("#" + sw.hex).l > 0.62 ? "#14100a" : "#ffffff"
        }

        PickerTip {
            visible: sw.hovered || sw.visualFocus
            text: sw.label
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
}
