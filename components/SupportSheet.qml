import QtQuick
import QtQuick.Effects
import "."

// "Buy Nutsty a milk tea" sheet. The shell decides when to show it (after enough listening time)
// and stores the answer; this file only draws the two pages (ask, bank QR) and emits intents.
// Layout: copy on the left, a honey panel on the right where she stands whole, her bottom crop sitting
// on the panel's bottom edge and the offered cup reaching out of the panel toward the copy.
Item {
    id: root
    anchors.fill: parent
    enabled: isOpen || closingGuard
    visible: opacity > 0 || closingGuard
    opacity: isOpen ? 1 : 0
    z: 9998
    focus: isOpen
    Keys.onEscapePressed: root.dismiss()
    // Enter takes the page's main action: open the QR, then "Done"
    Keys.onReturnPressed: root.primaryAction()
    Keys.onEnterPressed: root.primaryAction()
    function primaryAction() {
        if (page === "ask") { page = "qr"; qrShown(); }
        else { donatedRequested(); closeModal(); }
    }

    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    property bool isOpen: false
    property bool closingGuard: false
    property color accentColor: (typeof win !== "undefined" && win.accentColor) ? win.accentColor : Theme.accent
    property Item backgroundSourceItem: null
    property bool liteMode: (typeof win !== "undefined") ? !!win.liteMode : false
    readonly property int motion: liteMode ? 0 : 1
    // "ask" | "qr"
    property string page: "ask"
    readonly property color honey: "#deb06c"
    readonly property color ink: "#FFF4DC"

    signal laterRequested()      // "Later" / Esc / backdrop: ask again much later
    signal donatedRequested()    // "Done, thanks": never ask again
    signal starRequested()       // open the GitHub page
    signal qrShown()

    function openModal() {
        closeTimer.stop();
        closingGuard = false;
        page = "ask";
        isOpen = true;
        entrance.restart();
        forceActiveFocus();
    }

    function closeModal() {
        if (!isOpen && !closingGuard) return;
        isOpen = false;
        closingGuard = true;
        closeTimer.restart();
    }

    function dismiss() {
        if (!isOpen) return;
        root.laterRequested();
        closeModal();
    }

    Timer { id: closeTimer; interval: 200; onTriggered: root.closingGuard = false }

    FontLoader { id: serifFont; source: "../assets/fonts/InstrumentSerif-Italic.ttf" }
    readonly property string serifFamily: serifFont.status === FontLoader.Ready && serifFont.name !== "" ? serifFont.name : "Instrument Serif"
    // Titles: Fraunces italic (variable, ships in assets/fonts with full Vietnamese), one face for both
    // languages. Instrument Serif stays on the band's wordmark only: it has no Vietnamese glyphs.
    FontLoader { id: titleFont; source: "../assets/fonts/Fraunces-Italic.ttf" }
    readonly property string titleFamily: titleFont.status === FontLoader.Ready && titleFont.name !== "" ? titleFont.name : "Fraunces"
    // secondary copy: the title's cream at 72%, so the two read as one warm voice instead of cold grey
    readonly property color inkSoft: Qt.rgba(1.0, 0.957, 0.863, 0.72)

    // Mascot entrance: rise 34px + fade, 640ms, no bounce, no idle loop
    property real rise: 0
    property real heroOpacity: 1
    ParallelAnimation {
        id: entrance
        NumberAnimation { target: root; property: "rise"; from: 34 * root.motion; to: 0; duration: 640 * root.motion; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.22, 1, 0.36, 1, 1, 1] }
        NumberAnimation { target: root; property: "heroOpacity"; from: root.liteMode ? 1 : 0; to: 1; duration: 640 * root.motion; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.22, 1, 0.36, 1, 1, 1] }
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.58)
        MouseArea { anchors.fill: parent; onClicked: root.dismiss() }
    }

    LiquidGlass {
        id: dialog
        readonly property int pad: 32
        width: Math.min(664, parent.width - 32)
        // one height for both pages, so she never jumps when the QR comes in
        height: Math.min(472, parent.height - 48)
        anchors.centerIn: parent
        radius: 20
        displacement: 22.0
        aberration: 0.03
        bevelWidth: 26.0
        tintColor: Qt.rgba(0.04, 0.05, 0.08, 0.92)
        backgroundSourceItem: root.backgroundSourceItem
        isFlowActive: (typeof win !== "undefined" && win.isPlaying && win.currentTrack !== null)
        clip: true
        z: 2

        scale: root.isOpen ? 1.0 : 0.97
        Behavior on scale { NumberAnimation { duration: 240 * root.motion; easing.type: Easing.OutCubic } }

        Rectangle { anchors.fill: parent; radius: dialog.radius; color: Qt.rgba(0.04, 0.05, 0.08, 0.88); z: 1 }
        Rectangle {
            anchors.fill: parent; radius: dialog.radius; color: "transparent"
            border.color: Qt.rgba(255, 255, 255, 0.18); border.width: 1; z: 20
        }
        MouseArea { anchors.fill: parent; z: 2; onClicked: mouse => { mouse.accepted = true; } }

        // Honey panel with the wordmark drifting in opposite rows (inset 6px: radius 20 - 6 = 14)
        Item {
            id: panel
            z: 3
            width: 236
            x: dialog.width - width - 6
            y: 6
            height: dialog.height - 12

            Item {
                id: panelContent
                anchors.fill: parent
                visible: false
                layer.enabled: true
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.lighter(root.honey, 1.08) }
                        GradientStop { position: 1.0; color: Qt.darker(root.honey, 1.14) }
                    }
                }
                Column {
                    y: -10
                    spacing: -16
                    Repeater {
                        model: Math.ceil(panel.height / 62) + 1
                        delegate: Item {
                            id: rowItem
                            required property int index
                            width: panel.width
                            height: 78
                            readonly property real unit: unitText.implicitWidth
                            property real drift: 0
                            NumberAnimation on drift {
                                from: 0; to: 1
                                duration: 24000 + (rowItem.index % 3) * 5000
                                loops: Animation.Infinite
                                running: root.isOpen && !root.liteMode
                            }
                            Text {
                                id: unitText
                                visible: false
                                text: "Nutsty · "
                                font.family: root.serifFamily; font.pixelSize: 64
                            }
                            Row {
                                x: (rowItem.index % 2 === 0 ? -rowItem.drift : rowItem.drift - 1) * rowItem.unit - rowItem.index * 37
                                Repeater {
                                    model: 4
                                    Text {
                                        text: "Nutsty · "
                                        color: Qt.rgba(0.35, 0.2, 0.06, 0.14)
                                        font.family: root.serifFamily; font.pixelSize: 64
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Rectangle { id: panelMask; anchors.fill: parent; radius: 14; visible: false; layer.enabled: true }
            MultiEffect {
                anchors.fill: parent
                source: panelContent
                maskEnabled: true
                maskSource: panelMask
                autoPaddingEnabled: false
            }
        }

        // Her whole figure. The image's bottom crop runs 16px past the panel's bottom edge and is clipped
        // there, so leaning (rotating around her feet) never lifts the cut edge into view.
        // Hovering the milk-tea button makes her lean in with the cup.
        Item {
            id: heroClip
            z: 4
            width: dialog.width
            height: panel.y + panel.height
            clip: true
        Image {
            id: hero
            readonly property int sink: 16
            height: panel.height - 34 + sink
            width: height * 560 / 989
            x: panel.x - 30
            y: panel.y + panel.height - height + sink + root.rise
            source: "../assets/mascot/support-milktea.png"
            sourceSize.width: 560
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            smooth: true
            mipmap: true
            opacity: status === Image.Ready ? root.heroOpacity : 0
            transformOrigin: Item.Bottom
            rotation: -3.5 * lean
            property real lean: (root.page === "ask" && teaBtn.hovered) ? 1 : 0
            Behavior on lean { NumberAnimation { duration: 380 * root.motion; easing.type: Easing.OutBack; easing.overshoot: 1.6 } }
        }
        }

        // Left column: the copy and actions of the current page
        Item {
            id: copyArea
            z: 5
            x: dialog.pad
            width: panel.x - 30 - 24 - dialog.pad
            height: root.page === "qr" ? qrPage.implicitHeight : askPage.implicitHeight
            anchors.verticalCenter: parent.verticalCenter

            // Ask page
            Column {
                id: askPage
                width: parent.width
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0
                opacity: root.page === "ask" ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 200 * root.motion; easing.type: Easing.OutCubic } }

                // hand-broken lines, as the maintainer set them
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    lineHeight: 1.0
                    text: I18n.tr("Mời Nutsty ly trà\nsữa nhé?", "Buy Nutsty\na milk tea?")
                    color: root.ink
                    font.family: root.titleFamily
                    font.italic: true
                    font.weight: 560
                    font.variableAxes: ({ "wght": 560, "opsz": 72 })
                    font.pixelSize: 38
                    font.letterSpacing: -0.3
                }
                Item { width: 1; height: 16 }
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    lineHeight: 1.25
                    text: I18n.tr("Nutsty miễn phí và sẽ luôn miễn phí. Nếu app làm ngày của bạn vui hơn một chút, một ly trà sữa sẽ giúp mình có thêm sức làm tiếp.",
                                  "Nutsty is free and always will be. If it makes your day a little better, a milk tea keeps me going.")
                    color: root.inkSoft
                    font.family: Theme.fontFamily; font.pixelSize: 14
                }
                Item { width: 1; height: 28 }

                Row {
                    width: parent.width
                    spacing: 10
                    SheetButton {
                        id: teaBtn
                        width: (parent.width - parent.spacing) / 2
                        label: I18n.tr("Mời một ly", "Buy one")
                        onClicked: root.primaryAction()
                    }
                    SheetButton {
                        width: (parent.width - parent.spacing) / 2
                        icon: "../assets/icons/starred-symbolic.svg"
                        label: I18n.tr("Tặng sao GitHub", "Star on GitHub")
                        onClicked: root.starRequested()
                    }
                }
                Item { width: 1; height: 18 }
                SheetLink {
                    anchors.horizontalCenter: parent.horizontalCenter
                    label: I18n.tr("Nuh uh không phải lúc này!", "Nuh uh, not right now!")
                    tint: root.inkSoft
                    onClicked: root.dismiss()
                }
            }

            // QR page
            Column {
                id: qrPage
                width: parent.width
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0
                opacity: root.page === "qr" ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 240 * root.motion; easing.type: Easing.OutCubic } }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: I18n.tr("Cảm ơn bạn nhiều nha!", "Thank you so much!")
                    color: root.ink
                    wrapMode: Text.WordWrap
                    font.family: root.titleFamily
                    font.italic: true
                    font.weight: 560
                    font.variableAxes: ({ "wght": 560, "opsz": 72 })
                    font.pixelSize: 30
                }
                Item { width: 1; height: 14 }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(parent.width, 190)
                    height: width * 634 / 560 + 12
                    radius: 12
                    color: "white"
                    Image {
                        anchors.fill: parent
                        anchors.margins: 6
                        source: qrPage.visible ? "../assets/support/bank-qr.png" : ""
                        sourceSize.width: 560
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        smooth: true
                        mipmap: true
                    }
                }
                Item { width: 1; height: 12 }
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    lineHeight: 1.15
                    horizontalAlignment: Text.AlignHCenter
                    text: I18n.tr("Quét bằng app ngân hàng bất kỳ (VietQR). Bao nhiêu cũng được, một ly là vui rồi.",
                                  "Scan with any Vietnamese banking app (VietQR). Any amount is lovely, one cup is plenty.")
                    color: root.inkSoft
                    font.family: Theme.fontFamily; font.pixelSize: 13
                }
                Item { width: 1; height: 20 }
                Item {
                    width: parent.width
                    height: 44
                    SheetLink {
                        id: backLink
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "../assets/icons/go-previous-symbolic.svg"
                        label: I18n.tr("Quay lại", "Back")
                        tint: root.inkSoft
                        onClicked: root.page = "ask"
                    }
                    SheetButton {
                        anchors.right: parent.right
                        width: parent.width - backLink.width - 20
                        label: I18n.tr("Xong, cảm ơn nha!", "Done, thanks!")
                        onClicked: root.primaryAction()
                    }
                }
            }
        }
    }

    component SheetButton: Rectangle {
        id: btn
        property string label: ""
        property string icon: ""
        readonly property bool hovered: btnHover.hovered
        signal clicked()
        height: 44
        radius: 12
        readonly property color ac: root.accentColor
        color: btnHover.hovered ? Qt.tint(ac, Qt.rgba(1, 1, 1, 0.15)) : ac
        Behavior on color { ColorAnimation { duration: 120 } }
        scale: btnTap.pressed ? 0.98 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        HoverHandler { id: btnHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: btnTap; onTapped: btn.clicked() }
        Row {
            anchors.centerIn: parent
            spacing: 7
            AppIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: btn.icon !== ""
                source: btn.icon
                iconSize: 15
                color: "#14100a"
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, btn.width - 24 - (btn.icon !== "" ? 22 : 0))
                elide: Text.ElideRight
                text: btn.label
                color: "#14100a"
                font.family: Theme.fontFamily; font.pixelSize: 14; font.bold: true
            }
        }
    }

    // Quiet text action with an optional leading icon; brightens on hover
    component SheetLink: Item {
        id: link
        property string label: ""
        property string icon: ""
        property color tint: root.accentColor
        signal clicked()
        implicitWidth: linkRow.implicitWidth
        implicitHeight: 22
        width: implicitWidth
        height: implicitHeight
        Row {
            id: linkRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            AppIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: link.icon !== ""
                source: link.icon
                iconSize: 14
                color: linkText.color
            }
            Text {
                id: linkText
                anchors.verticalCenter: parent.verticalCenter
                text: link.label
                color: linkHover.hovered ? Qt.lighter(link.tint, 1.25) : link.tint
                Behavior on color { ColorAnimation { duration: 120 } }
                font.family: Theme.fontFamily; font.pixelSize: 13; font.bold: true
            }
        }
        HoverHandler { id: linkHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: link.clicked() }
    }
}
