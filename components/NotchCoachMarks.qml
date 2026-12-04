import QtQuick
import QtQuick.Shapes
import QtQuick.Effects

// First-run notch tour, drawn over the real app right after the welcome card lands. A small bubble hangs
// under the notch's mouth (NotchDrop speaks window coordinates) and teaches three things, each finished by
// doing it for real: drop a song on the notch, open Up next, press Ctrl+K. Steps done early count. The bubble
// steps aside while the notch is busy (a drag, the Up next list, search). A step that cannot be done offers
// "Skip this step" after a while. Lite mode: no breathing lip, no pop between steps.
Item {
    id: root
    anchors.fill: parent

    property bool liteMode: false
    property var header: null                 // TopHeaderBar: upListOpen, searchOpen
    property point origin: Qt.point(0, 0)     // this layer's offset inside the window

    property bool active: false
    property var done: [false, false, false]
    readonly property int step: done[0] ? (done[1] ? (done[2] ? 3 : 2) : 1) : 0
    property int shownStep: 0
    property bool stuck: false
    property bool playing: false              // something is on: a drop lines up behind it instead of playing
    readonly property bool hasUpNext: !!(header && header.upNextEntries && header.upNextEntries.length > 0)

    // The line follows what the notch will really do. With nothing playing, the first song dropped plays at
    // once and Up next stays empty, so step 2 first asks for one more song before pointing at the covers.
    readonly property string targetText: step === 0
        ? (playing ? I18n.tr("Kéo một bài hay playlist lên tai thỏ để phát ngay sau bài này.",
                             "Drag a song or playlist up to the notch to play it next.")
                   : I18n.tr("Kéo một bài hay playlist lên tai thỏ để phát ngay.",
                             "Drag a song or playlist up to the notch to play it."))
        : step === 1
          ? (hasUpNext ? I18n.tr("Bấm vào chồng bìa <font color=\"#deb06c\"><b>Sắp phát</b></font> trên tai thỏ để xem. Giữ và kéo một bài để đổi thứ tự.",
                                 "Click the <font color=\"#deb06c\"><b>Up next</b></font> covers on the notch to see what's coming. Hold and drag a song to reorder.")
                       : I18n.tr("Bài đó đang phát rồi. Kéo thêm một bài nữa lên tai thỏ, nó sẽ xếp vào <font color=\"#deb06c\"><b>Sắp phát</b></font>.",
                                 "That one is playing now. Drag one more song up to the notch and it lines up in <font color=\"#deb06c\"><b>Up next</b></font>."))
          : I18n.tr("Nhấn <font color=\"#deb06c\"><b>Ctrl+K</b></font> để tìm bài ngay trong tai thỏ.",
                    "Press <font color=\"#deb06c\"><b>Ctrl+K</b></font> to search right inside the notch.")
    property string shownText: ""
    onTargetTextChanged: {
        if (!active || step >= 3) return;
        if (liteMode || !bubble.visible) { shownStep = step; shownText = targetText; }
        else swap.restart();
    }

    signal finished(bool completed)

    function start() {
        done = [false, false, false];
        shownStep = 0;
        stuck = false;
        startDelay.restart();
    }
    function skip() {
        if (!active && !startDelay.running) return;
        startDelay.stop();
        active = false;
        finished(false);
    }
    function mark(i) {
        if (!active || done[i]) return;
        var d = done.slice();
        d[i] = true;
        done = d;
    }
    function skipStep() { mark(step); }

    onStepChanged: {
        if (!active) return;
        stuck = false;
        stuckTimer.restart();
        if (step >= 3) {
            active = false;
            finished(true);
            return;
        }
    }

    Timer {
        id: startDelay
        interval: 600
        onTriggered: { root.shownStep = root.step; root.shownText = root.targetText; root.active = true; stuckTimer.restart(); }
    }
    Timer {
        id: stuckTimer
        interval: 20000
        running: false
        onTriggered: root.stuck = true
    }

    Connections {
        target: NotchDrop
        function onSwallowed(payload) { root.mark(0); }
    }
    Connections {
        target: root.header
        ignoreUnknownSignals: true
        function onUpListOpenChanged() { if (root.header.upListOpen) root.mark(1); }
        function onSearchOpenChanged() { if (root.header.searchOpen) root.mark(2); }
    }

    // steps aside while the notch itself is doing something
    readonly property bool busy: NotchDrop.dragging || NotchDrop.flying
                                 || (header && (header.upListOpen || header.searchOpen))
    readonly property bool present: active && NotchDrop.notchAvailable && !busy
    readonly property real mx: NotchDrop.mouthX - origin.x
    readonly property real my: NotchDrop.mouthBottom - origin.y

    // the breathing lip under the notch: where to look
    Item {
        id: lip
        visible: !root.liteMode && opacity > 0.01
        width: Math.max(40, NotchDrop.mouthHalfW * 1.2)
        height: 10
        x: root.mx - width / 2
        y: root.my + 1
        property real breath: 0.5
        property real fade: root.present ? 1 : 0
        Behavior on fade { NumberAnimation { duration: 260 } }
        opacity: fade * breath
        SequentialAnimation on breath {
            running: root.present && !root.liteMode
            loops: Animation.Infinite
            NumberAnimation { to: 1; duration: 1100; easing.type: Easing.InOutSine }
            NumberAnimation { to: 0.35; duration: 1100; easing.type: Easing.InOutSine }
        }
        // soft halo, then the bright line
        Rectangle {
            anchors.centerIn: parent
            width: parent.width + 24; height: 10; radius: 5
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.5; color: Qt.rgba(222 / 255, 176 / 255, 108 / 255, 0.28) }
                GradientStop { position: 1; color: "transparent" }
            }
        }
        Rectangle {
            anchors.centerIn: parent
            width: parent.width; height: 2.5; radius: 1.25
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.5; color: Theme.accentGreenHover }
                GradientStop { position: 1; color: "transparent" }
            }
        }
    }

    Item {
        id: bubble
        readonly property real arrowH: 8
        width: card.width
        height: card.height + arrowH
        x: Math.max(12, Math.min(root.width - width - 12, root.mx - width / 2))
        y: root.my + 14 + (root.present ? 0 : -6)
        opacity: root.present ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

        // arrow pointing up at the mouth, kept over the mouth when the bubble is clamped to an edge
        Shape {
            id: arrow
            width: 18; height: bubble.arrowH + 1
            x: Math.max(16, Math.min(bubble.width - 16 - width, root.mx - bubble.x - width / 2))
            y: 0
            z: 1
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: card.color
                strokeColor: card.border.color
                strokeWidth: 1
                joinStyle: ShapePath.RoundJoin
                startX: 0; startY: bubble.arrowH + 1
                PathLine { x: 9; y: 0.5 }
                PathLine { x: 18; y: bubble.arrowH + 1 }
            }
        }
        // hides the card's hairline under the arrow's base
        Rectangle {
            z: 2
            x: arrow.x + 1.5; y: bubble.arrowH
            width: arrow.width - 3; height: 2
            color: card.color
        }

        Rectangle {
            id: card
            y: bubble.arrowH
            width: 320
            height: body.height + 28
            radius: 14
            color: Qt.rgba(0.11, 0.085, 0.045, 0.96)
            border.width: 1
            border.color: Qt.rgba(222 / 255, 176 / 255, 108 / 255, 0.38)
            layer.enabled: !root.liteMode
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Qt.rgba(0, 0, 0, 0.55)
                shadowBlur: 0.7
                shadowVerticalOffset: 6
            }

            Column {
                id: body
                x: 16; y: 14
                width: parent.width - 32
                spacing: 9

                Item {
                    width: parent.width
                    height: 16
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5
                        Repeater {
                            model: 3
                            Rectangle {
                                width: index === root.shownStep ? 16 : 6
                                height: 6
                                radius: 3
                                color: index <= root.shownStep ? Theme.accentGreen : Qt.rgba(1, 0.96, 0.88, 0.22)
                                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                                Behavior on color { ColorAnimation { duration: 240 } }
                            }
                        }
                    }
                    Text {
                        id: skipAll
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: I18n.tr("Bỏ qua", "Skip")
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: skipAllArea.containsMouse ? Theme.accentGreenHover : Qt.rgba(1, 0.96, 0.88, 0.55)
                        Behavior on color { ColorAnimation { duration: 140 } }
                        MouseArea {
                            id: skipAllArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.skip()
                        }
                    }
                }

                Item {
                    id: msgBox
                    width: parent.width
                    height: msg.implicitHeight
                    transformOrigin: Item.Top
                    Text {
                        id: msg
                        width: parent.width
                        wrapMode: Text.WordWrap
                        textFormat: Text.StyledText
                        lineHeight: 1.18
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        color: "#F6EEDF"
                        linkColor: Theme.accentGreen
                        text: root.shownText
                    }
                }

                Text {
                    visible: root.stuck
                    text: I18n.tr("Bỏ qua bước này", "Skip this step")
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    font.underline: skipStepArea.containsMouse
                    color: Theme.accentGreen
                    MouseArea {
                        id: skipStepArea
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.skipStep()
                    }
                }
            }
        }
    }

    // between steps the line folds away and the next one pops in
    SequentialAnimation {
        id: swap
        ParallelAnimation {
            NumberAnimation { target: msgBox; property: "opacity"; to: 0; duration: 120; easing.type: Easing.InCubic }
            NumberAnimation { target: msgBox; property: "scale"; to: 0.94; duration: 120; easing.type: Easing.InCubic }
        }
        ScriptAction { script: { root.shownStep = root.step; root.shownText = root.targetText; } }
        ParallelAnimation {
            NumberAnimation { target: msgBox; property: "opacity"; to: 1; duration: 220; easing.type: Easing.OutCubic }
            NumberAnimation { target: msgBox; property: "scale"; to: 1; duration: 320; easing.type: Easing.OutBack }
        }
    }
}
