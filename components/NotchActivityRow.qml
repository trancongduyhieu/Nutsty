import QtQuick
import "."
import "notification_kinds.js" as Kinds

// What the center notch shows under its row while an activity is up (notch_activity.js):
// a toast (icon + message), a track peek (cover + title + artist) or an action card
// (friend suggestion, listen invite, resume: eyebrow, cover, title, subtitle, buttons). TopHeaderBar sizes the
// notch from implicitWidth / implicitHeight and clips this row to the notch as it grows.
Item {
    id: root

    property var activity: null
    property color accentColor: Theme.accent
    property real maxWidth: 440

    signal holdChanged(bool hold)
    signal activated()
    signal actionTriggered(string actionId)
    signal idleImpact(real force)
    // the idle gag's letters may leave the notch for a moment (the owner lifts its clip)
    readonly property bool overflowing: type === "idle" && idleGag.overflowing

    readonly property string type: activity ? activity.type : ""
    readonly property var payload: activity ? activity.payload : ({})
    readonly property bool isError: type === "toast" && Kinds.isError(payload.kind)
    readonly property color tone: isError ? Qt.rgba(244 / 255, 63 / 255, 94 / 255, 1) : accentColor

    implicitWidth: type === "action" ? Math.min(maxWidth, 400)
        : type === "idle" ? Math.min(maxWidth, idleGag.implicitWidth)
        : Math.min(maxWidth, (type === "peek" ? peekRow.implicitWidth : toastRow.implicitWidth) + 24)
    implicitHeight: type === "action" ? actionCol.implicitHeight + 18
        : type === "idle" ? idleGag.implicitHeight
        : (type === "peek" ? 46 : Math.max(40, toastLabel.implicitHeight + 18))
    readonly property real accentLuma: 0.299 * accentColor.r + 0.587 * accentColor.g + 0.114 * accentColor.b

    Accessible.role: Accessible.AlertMessage
    Accessible.name: type === "idle" ? "Nutsty" : type === "peek" ? I18n.tr("Đang phát: ", "Now playing: ") + (payload.title || "")
        : (type === "action" ? (payload.eyebrow || "") + " " + (payload.title || "") : (payload.message || ""))

    // the whole row: a click dismisses a toast or peek (cards answer through their buttons only)
    MouseArea {
        anchors.fill: parent
        enabled: root.type !== "action"
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }
    HoverHandler { onHoveredChanged: root.holdChanged(hovered) }

    // Toast: kind badge + message (two lines at most)
    Row {
        id: toastRow
        visible: root.type === "toast"
        anchors.centerIn: parent
        spacing: 10

        Rectangle {
            width: 26; height: 26; radius: 13
            anchors.verticalCenter: parent.verticalCenter
            color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.22)
            AppIcon {
                anchors.centerIn: parent
                source: Kinds.icon(root.payload.kind)
                iconSize: 14
                color: Qt.lighter(root.tone, 1.3)
            }
        }

        Text {
            id: toastLabel
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.maxWidth - 24 - 36)
            text: root.payload.message || ""
            color: "#ffffff"
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.Medium
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
    }

    // Peek: the new track, cover then title over artist. A track change while a peek is up
    // swaps the content in place like the Dynamic Island: the old cover shrinks and fades as the
    // new one blooms, the old text slides up and out while the new text rises in a beat later.
    // swapT runs 0 -> 1; a change mid-swap starts the next one from where the incoming layer is.
    property var peekOutPayload: ({})
    property real peekOutStart: 1      // how visible the outgoing layer was when it started leaving
    property real swapT: 1
    property var lastActivity: null
    NumberAnimation on swapT { id: swapAnim; running: false; from: 0; to: 1; duration: 360 }
    onActivityChanged: {
        var prev = root.lastActivity;
        root.lastActivity = root.activity;
        if (!prev || !root.activity || prev.type !== "peek" || root.activity.type !== "peek"
            || prev.token === root.activity.token) return;
        // the layer that was coming in becomes the one going out, at the strength it had reached
        root.peekOutStart = swapAnim.running ? root.inAmount(root.swapT) : 1;
        root.peekOutPayload = prev.payload || {};
        swapAnim.restart();
        root.peekSwapped();
    }
    signal peekSwapped()
    function clamp01(v) { return Math.min(1, Math.max(0, v)); }
    function easeOut(v) { var u = 1 - root.clamp01(v); return 1 - u * u * u; }
    // incoming text lags the cover by a short beat; the outgoing layer is gone by 60%
    function inAmount(t) { return root.easeOut(t / 0.85); }
    function textInAmount(t) { return root.easeOut((t - 0.15) / 0.85); }
    function outAmount(t) { return root.easeOut(t / 0.6); }

    // outgoing track (only while a swap runs)
    NotchPeekLayer {
        visible: root.type === "peek" && root.swapT < 1 && opacity > 0.001
        anchors.centerIn: parent
        info: root.peekOutPayload
        accentColor: root.accentColor
        maxTextWidth: root.maxWidth - 24 - 42 - 26
        readonly property real gone: root.outAmount(root.swapT)
        coverShow: root.peekOutStart * (1 - gone)
        coverFrom: 0.9
        textShow: root.peekOutStart * (1 - gone)
        textShift: -8 * gone
    }

    // current track
    NotchPeekLayer {
        id: peekRow
        visible: root.type === "peek"
        anchors.centerIn: parent
        info: root.payload
        accentColor: root.accentColor
        maxTextWidth: root.maxWidth - 24 - 42 - 26
        coverShow: root.inAmount(root.swapT)
        textShow: root.textInAmount(root.swapT)
        textShift: 8 * (1 - root.textInAmount(root.swapT))
    }

    // Idle easter egg (notch_idle.js): laid out across the whole notch width
    NotchIdleGag {
        id: idleGag
        visible: root.type === "idle"
        anchors.fill: parent
        gagId: root.type === "idle" ? (root.payload.gag || "") : ""
        token: root.activity && root.type === "idle" ? root.activity.token : 0
        accentColor: root.accentColor
        onImpact: force => root.idleImpact(force)
    }

    // Action card: who / what on top, the track in the middle, buttons below
    Column {
        id: actionCol
        visible: root.type === "action"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Row {
            width: parent.width
            spacing: 10

            RoundedImage {
                width: 40; height: 40
                radius: root.payload.round ? 20 : 8
                anchors.verticalCenter: parent.verticalCenter
                source: root.payload.cover || ""
                sourceSize: Qt.size(80, 80)
                initialsText: root.payload.title || ""
                fallbackIconColor: root.accentColor
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 50
                spacing: 1
                Text {
                    width: parent.width
                    text: root.payload.eyebrow || ""
                    visible: text !== ""
                    color: Qt.lighter(root.accentColor, 1.35)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: root.payload.title || ""
                    color: "#ffffff"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: root.payload.subtitle || ""
                    visible: text !== ""
                    color: Qt.rgba(1, 1, 1, 0.60)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }
        }

        Row {
            anchors.right: parent.right
            spacing: 6

            Repeater {
                model: root.type === "action" && root.payload.buttons ? root.payload.buttons : []

                delegate: Rectangle {
                    id: actBtn
                    required property var modelData
                    readonly property bool primary: !!modelData.primary
                    width: actLbl.implicitWidth + 24
                    height: 28
                    radius: 14
                    color: primary
                        ? (actH.hovered ? Qt.lighter(root.accentColor, 1.12) : root.accentColor)
                        : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, actH.hovered ? 0.26 : 0.14)
                    border.width: primary ? 0 : 1
                    border.color: Qt.rgba(1, 1, 1, 0.08)
                    scale: actArea.pressed ? 0.95 : 1.0
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    Accessible.role: Accessible.Button
                    Accessible.name: actLbl.text
                    HoverHandler { id: actH }

                    Text {
                        id: actLbl
                        anchors.centerIn: parent
                        text: actBtn.modelData.label || ""
                        color: actBtn.primary && root.accentLuma > 0.6 ? "#121214" : "#ffffff"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                    MouseArea {
                        id: actArea
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.actionTriggered(actBtn.modelData.id)
                    }
                }
            }
        }
    }
}
