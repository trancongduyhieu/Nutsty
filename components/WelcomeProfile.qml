import QtQuick
import QtQuick.Dialogs
import QtCore

// Onboarding step after the mascot hello: the listener card is printed while you watch.
// The real card sits on the left, tilting toward the pointer; whatever you type is stamped onto it
// letter by letter, and clicking its photo picks a picture. "Print my card" swings a foil light
// across it, then the card glides to where the card screen holds it and that screen takes over
// without a cut.
Item {
    id: root
    anchors.fill: parent

    property bool liteMode: false
    // what we already know: the cloud or Google name, and the Google photo if signed in
    property string suggestedName: ""
    property string googleAvatar: ""
    property string cardNumber: "NTY-0000-0000"
    property double joinedAt: 0
    // where the card screen holds its card (centre, width, tilt), so the hand-off lands exactly there
    property real handX: width / 2
    property real handY: height / 2
    property real handWidth: 420
    property real handRotation: -8

    // "google" | "photo" | "initials"
    property string avatarChoice: "initials"
    property string pickedPhoto: ""
    readonly property string labelSource: avatarChoice === "google" ? googleAvatar
                                        : avatarChoice === "photo" ? pickedPhoto : ""
    // what shows on the card, IME composition included so Vietnamese input appears as it is typed
    readonly property string shownName: nameInput.text + nameInput.preeditText
    // Vietnamese IMEs keep the word being typed as preedit until it is committed, so the name is
    // what the card shows (text + preedit), not just the committed text
    readonly property string typedName: root.shownName.trim()

    // name and picture chosen; avatar is "" for the Google photo, "none" for the initial, else a file URL
    signal chosen(string name, string avatar)
    // the card sits where the card screen holds its own: switch over now
    signal handedOver()

    property real t: 0
    // 0..1 along the glide to the card screen's spot
    property real glide: 0
    readonly property bool printing: printAnim.running
    property bool done: false

    function show() {
        printAnim.stop();
        root.glide = 0;
        root.done = false;
        root.pickedPhoto = "";
        root.avatarChoice = root.googleAvatar ? "google" : "initials";
        nameInput.text = root.suggestedName;
        root.t = root.liteMode ? 10 : 0;
        card.aimTilt(0, 0, true);
        nameInput.forceActiveFocus();
        nameInput.cursorPosition = nameInput.text.length;
    }

    function finish(apply) {
        if (root.printing || root.done) return;
        // settle the word still being composed, so the field matches the card from here on
        var name = root.typedName;
        if (nameInput.preeditText) Qt.inputMethod.commit();
        // skipping keeps the old name; with none yet the card screen calls you Guest, so glide in as Guest
        if (!apply) nameInput.text = root.suggestedName || I18n.tr("Khách", "Guest");
        if (apply) {
            if (!name) return;
            root.chosen(name, root.avatarChoice === "google" ? ""
                                      : root.avatarChoice === "photo" ? root.pickedPhoto : "none");
        }
        nameInput.focus = false;
        if (root.liteMode) {
            root.glide = 1;
            root.done = true;
            root.handedOver();
            return;
        }
        printAnim.restart();
    }

    function clamp(v, a, b) { return Math.max(a, Math.min(b, v)); }
    function ease(v) { var x = clamp(v, 0, 1), u = 1 - x; return 1 - u * u * u * u; }
    function phase(start, dur) { return clamp((root.t - start) / dur, 0, 1); }
    function mix(a, b, k) { return a + (b - a) * k; }

    FrameAnimation {
        running: root.visible && !root.done
        onTriggered: root.t += Math.min(frameTime, 0.05)
    }

    // print: the foil light runs across as the card swings, then it glides to the card screen's spot
    SequentialAnimation {
        id: printAnim
        ScriptAction { script: card.aimTilt(4, -26, false) }
        PauseAnimation { duration: 170 }
        ScriptAction { script: card.aimTilt(-3, 26, false) }
        PauseAnimation { duration: 300 }
        ScriptAction { script: card.aimTilt(0, 0, true) }
        NumberAnimation { target: root; property: "glide"; from: 0; to: 1; duration: 620; easing.type: Easing.InOutCubic }
        ScriptAction { script: { root.done = true; root.handedOver(); } }
    }

    FileDialog {
        id: photoDialog
        title: I18n.tr("Chọn ảnh đại diện", "Choose your picture")
        fileMode: FileDialog.OpenFile
        nameFilters: [I18n.tr("Ảnh (*.png *.jpg *.jpeg *.webp *.gif *.bmp)", "Images (*.png *.jpg *.jpeg *.webp *.gif *.bmp)")]
        currentFolder: StandardPaths.writableLocation(StandardPaths.PicturesLocation)
        onAccepted: {
            root.pickedPhoto = String(selectedFile);
            root.avatarChoice = "photo";
            nameInput.forceActiveFocus();
        }
        onRejected: nameInput.forceActiveFocus()
    }

    // swallow clicks so the card screen underneath doesn't fly off early; a click anywhere keeps typing
    MouseArea {
        anchors.fill: parent
        enabled: !root.done
        onClicked: nameInput.forceActiveFocus()
        onWheel: wheel => wheel.accepted = true
    }

    // the whole page steers the card's tilt, not just the card itself
    HoverHandler {
        enabled: !root.liteMode && !root.printing && !root.done
        onPointChanged: {
            var nx = point.position.x / Math.max(1, root.width) - 0.5;
            var ny = point.position.y / Math.max(1, root.height) - 0.5;
            card.aimTilt(-ny * 16, nx * 22, false);
        }
        onHoveredChanged: if (!hovered) card.aimTilt(0, 0, true)
    }

    // typing lands here; the field itself never shows, the card is the field
    TextInput {
        id: nameInput
        x: -10000
        width: 10
        maximumLength: 32
        Keys.onReturnPressed: root.finish(true)
        Keys.onEnterPressed: root.finish(true)
        Keys.onEscapePressed: root.finish(false)
    }

    readonly property real side: Math.max(28, width * 0.065)
    readonly property real restWidth: clamp(width * 0.42, 300, 540)
    readonly property real restX: Math.max(side, width * 0.29 - restWidth / 2) + restWidth / 2
    readonly property real restY: height * 0.5

    Canvas {
        anchors.fill: parent
        opacity: root.ease(root.phase(0, 0.8)) * (1 - root.glide)
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d");
            ctx.reset();
            var cx = root.restX, cy = root.restY;
            var g = ctx.createRadialGradient(cx, cy, 0, cx, cy, Math.max(width, height) * 0.5);
            g.addColorStop(0, "rgba(222, 176, 108, 0.26)");
            g.addColorStop(0.5, "rgba(164, 114, 50, 0.08)");
            g.addColorStop(1, "rgba(164, 114, 50, 0)");
            ctx.fillStyle = g;
            ctx.fillRect(0, 0, width, height);
        }
    }

    // the card in its resting spot on the left; on print it glides to the card screen's spot
    Item {
        id: cardHolder
        readonly property real p: root.ease(root.phase(0.05, 0.7))
        readonly property real g: root.glide
        width: root.mix(root.restWidth, root.handWidth, g)
        height: width / 1.89
        x: root.mix(root.restX, root.handX, g) - width / 2 - (1 - p) * 60
        y: root.mix(root.restY, root.handY, g) - height / 2
        rotation: root.mix(-3, root.handRotation, g)
        opacity: p
        // rises in on its back edge, like a card sliding out of a printer
        transform: Rotation {
            origin.x: cardHolder.width / 2; origin.y: cardHolder.height
            axis { x: 1; y: 0; z: 0 }
            angle: (1 - cardHolder.p) * 38
        }

        ListenerCard {
            id: card
            anchors.fill: parent
            userName: root.shownName
            avatarUrl: root.labelSource
            joinedAt: root.joinedAt
            cardNumber: root.cardNumber
            liteMode: root.liteMode
            interactive: false
            stampLetters: true
            caretVisible: nameInput.activeFocus && !root.printing && !root.done
            namePlaceholder: I18n.tr("Tên bạn nè", "Your name")
            photoEditable: !root.printing && !root.done
        }

        // the photo is the one tap target on the card
        MouseArea {
            readonly property point at: card.photoItem ? card.photoItem.mapToItem(cardHolder, 0, 0) : Qt.point(0, 0)
            x: at.x
            y: at.y
            width: card.photoItem ? card.photoItem.width : 0
            height: width
            enabled: !root.printing && !root.done
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: photoDialog.open()
        }
    }

    Column {
        id: copy
        readonly property real startX: root.restX + root.restWidth / 2 + root.side * 0.9
        x: startX + root.glide * 80
        width: Math.min(460, root.width - startX - root.side)
        anchors.verticalCenter: parent.verticalCenter
        opacity: 1 - root.clamp(root.glide * 2.5, 0, 1)

        Text {
            id: ask
            readonly property real p: root.ease(root.phase(0.35, 0.5))
            width: parent.width
            wrapMode: Text.WordWrap
            text: I18n.tr("Khoan, bạn là ai đã?", "Wait, who are you?")
            color: "#FFF4DC"
            font.family: Theme.fontFamily
            font.pixelSize: root.clamp(root.width * 0.036, 30, 46)
            font.weight: Font.Bold
            font.letterSpacing: -0.8
            lineHeight: 1.05
            opacity: p
            transform: Translate { y: (1 - ask.p) * 16 }
        }

        Item { width: 1; height: 12 }

        Column {
            id: rest
            readonly property real p: root.ease(root.phase(0.55, 0.6))
            width: parent.width
            opacity: p
            transform: Translate { y: (1 - rest.p) * 14 }

            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                lineHeight: 1.3
                text: I18n.tr("Gõ tên đi, chữ nào in thẳng lên thẻ chữ đó. Bạn bè thấy tên này mỗi lần nghe cùng.",
                              "Just type: every letter prints straight onto your card. Friends see this name whenever you listen along.")
                color: Qt.rgba(1, 0.94, 0.84, 0.66)
                font.family: Theme.fontFamily
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }

            Item { width: 1; height: 28 }

            Text {
                text: I18n.tr("Ảnh trên thẻ", "Picture on the card")
                color: Qt.rgba(1, 0.94, 0.84, 0.45)
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Bold
            }

            Item { width: 1; height: 10 }

            Flow {
                width: parent.width
                spacing: 8
                Repeater {
                    model: [
                        { key: "google", label: I18n.tr("Ảnh Google", "Google photo") },
                        { key: "photo", label: I18n.tr("Chọn từ máy", "From your files") },
                        { key: "initials", label: I18n.tr("Chữ cái đầu", "Your initial") }
                    ]
                    Rectangle {
                        id: chip
                        readonly property bool selected: root.avatarChoice === modelData.key
                        visible: modelData.key !== "google" || root.googleAvatar !== ""
                        width: chipText.implicitWidth + 28
                        height: 36
                        radius: 10
                        color: selected ? Qt.rgba(0.87, 0.69, 0.42, 0.18)
                                        : (chipArea.containsMouse ? Qt.rgba(0.87, 0.69, 0.42, 0.08) : "transparent")
                        border.width: 1
                        border.color: selected ? Theme.accentGreen : Qt.rgba(1, 0.94, 0.84, 0.16)
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Text {
                            id: chipText
                            anchors.centerIn: parent
                            text: modelData.label
                            color: chip.selected ? Theme.accentGreen : Qt.rgba(1, 0.94, 0.84, 0.72)
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.Bold
                        }
                        MouseArea {
                            id: chipArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.key === "photo") { photoDialog.open(); return; }
                                root.avatarChoice = modelData.key;
                                nameInput.forceActiveFocus();
                            }
                        }
                    }
                }
            }

            Item { width: 1; height: 34 }

            Row {
                spacing: 22
                HoneySlabButton {
                    text: I18n.tr("In thẻ cho tui", "Print my card")
                    enabled: root.typedName !== ""
                    onClicked: root.finish(true)
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.tr("Để sau", "Skip for now")
                    color: skipArea.containsMouse ? "#FFF4DC" : Qt.rgba(1, 0.94, 0.84, 0.5)
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.Bold
                    font.underline: skipArea.containsMouse
                    MouseArea {
                        id: skipArea
                        anchors.fill: parent
                        anchors.margins: -8
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.finish(false)
                    }
                }
            }

            Item { width: 1; height: 12 }

            Text {
                text: I18n.tr("Enter để in, Esc để bỏ qua", "Enter to print, Esc to skip")
                color: Qt.rgba(1, 0.94, 0.84, 0.36)
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
        }
    }
}
