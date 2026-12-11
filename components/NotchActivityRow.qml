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
    property bool liteMode: false

    signal holdChanged(bool hold)
    signal activated()
    signal actionTriggered(string actionId)
    signal idleImpact(real force)
    signal gachaRequested()          // the invite's button
    signal gachaWon(var track)
    signal gachaFinished()
    property var coverOf: null
    readonly property alias gachaItem: gacha   // its reel drives the notch's colour wash
    // a friend's peek: its button, and where the friend's face lands (TopHeaderBar flies it there)
    signal friendAction(string actionId)
    property bool friendArmed: true
    readonly property Item friendFaceTarget: type === "friend" ? friendRow.faceTarget : null
    // the idle gag's letters may leave the notch for a moment (the owner lifts its clip)
    readonly property bool overflowing: type === "idle" && idleGag.overflowing

    readonly property string type: activity ? activity.type : ""
    readonly property var payload: activity ? activity.payload : ({})
    readonly property bool isError: type === "toast" && Kinds.isError(payload.kind)
    readonly property color tone: isError ? Qt.rgba(244 / 255, 63 / 255, 94 / 255, 1) : accentColor

    implicitWidth: type === "action" || type === "friend" ? Math.min(maxWidth, 400)
        : type === "idle" ? Math.min(maxWidth, idleGag.implicitWidth)
        : type === "gacha" ? Math.min(maxWidth, gacha.implicitWidth)
        : Math.min(maxWidth, (type === "peek" ? peekRow.implicitWidth : toastRow.implicitWidth) + 24)
    implicitHeight: type === "action" ? actionCol.implicitHeight + 18
        : type === "idle" ? idleGag.implicitHeight
        : type === "gacha" ? gacha.implicitHeight
        : type === "friend" ? friendRow.implicitHeight
        : (type === "peek" ? 46 : Math.max(40, toastRow.label.implicitHeight + 18))
    readonly property real accentLuma: 0.299 * accentColor.r + 0.587 * accentColor.g + 0.114 * accentColor.b

    Accessible.role: Accessible.AlertMessage
    Accessible.name: type === "idle" ? "Nutsty" : type === "friend" ? (payload.who || "") + " " + (payload.kind === "note" ? (payload.note || "") : (payload.title || "")) : type === "peek" ? I18n.tr("Đang phát: ", "Now playing: ") + (payload.title || "")
        : (type === "action" ? (payload.eyebrow || "") + " " + (payload.title || "") : (payload.message || ""))

    // the whole row: a click dismisses a toast or peek (cards answer through their buttons only)
    MouseArea {
        anchors.fill: parent
        enabled: root.type !== "action" && root.type !== "gacha"
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }
    HoverHandler { onHoveredChanged: root.holdChanged(hovered) }

    // Swapping in place, like the Dynamic Island: when a toast or peek replaces another (Liked,
    // then Unliked; a new track; a toast after a peek) the old content leaves while the new one
    // arrives. The old cover / badge shrinks and fades as the new one blooms, the old text slides
    // up and out while the new text rises in a beat later. Two toasts of the same kind keep their
    // badge still and swap only the words. swapT runs 0 -> 1; a change mid-swap starts the next
    // one from where the incoming layer had got to.
    property string outType: ""
    property var outPayload: ({})
    property real outStart: 1      // how visible the outgoing layer was when it started leaving
    property bool keepBadge: false
    property real swapT: 1
    property var lastActivity: null
    // a fresh peek (the notch was closed, or showed something that does not swap) arrives on its own:
    // the cover drops in and blooms, the words rise a beat after. Slower than a swap, it is the
    // moment the next song turns up.
    property bool entering: false
    NumberAnimation on swapT { id: swapAnim; running: false; from: 0; to: 1; duration: root.entering ? 640 : 480 }
    function swaps(t) { return t === "toast" || t === "peek" || t === "friend"; }
    onActivityChanged: {
        var prev = root.lastActivity;
        root.lastActivity = root.activity;
        if (root.activity && root.activity.type === "peek" && !root.liteMode && (!prev || !root.swaps(prev.type))) {
            root.entering = true;
            root.outType = "";
            root.outStart = 0;
            swapAnim.restart();
            return;
        }
        root.entering = false;
        if (!prev || !root.activity || !root.swaps(prev.type) || !root.swaps(root.activity.type)
            || prev.token === root.activity.token) return;
        // the same toast again just restarts its timer: nothing to swap
        if (prev.type === "toast" && root.activity.type === "toast"
            && (prev.payload || {}).message === (root.activity.payload || {}).message
            && (prev.payload || {}).kind === (root.activity.payload || {}).kind) return;
        root.outStart = swapAnim.running ? root.inAmount(root.swapT) : 1;
        root.outType = prev.type;
        root.outPayload = prev.payload || {};
        root.keepBadge = prev.type === "toast" && root.activity.type === "toast"
            && Kinds.icon((prev.payload || {}).kind) === Kinds.icon((root.activity.payload || {}).kind)
            && Kinds.isError((prev.payload || {}).kind) === Kinds.isError((root.activity.payload || {}).kind);
        swapAnim.restart();
        root.contentSwapped();
    }
    signal contentSwapped()
    function clamp01(v) { return Math.min(1, Math.max(0, v)); }
    function easeOut(v) { var u = 1 - root.clamp01(v); return 1 - u * u * u; }
    // incoming text lags the cover by a short beat; the outgoing layer is gone by 60%
    function inAmount(t) { return root.easeOut(t / 0.85); }
    function textInAmount(t) { return root.easeOut((t - 0.15) / 0.85); }
    function outAmount(t) { return root.easeOut(t / 0.6); }
    // a toast's words are one line where the next one lands: the old words are gone by 40% and
    // the new ones start at 30%, so the two lines barely overlap
    function toastOutAmount(t) { return root.easeOut(t / 0.4); }
    function toastInAmount(t) { return root.easeOut((t - 0.3) / 0.7); }
    readonly property bool swapping: swapT < 1
    readonly property real outGone: outAmount(swapT)

    // outgoing toast (only while a swap runs)
    NotchToastLayer {
        visible: root.swapping && root.outType === "toast" && opacity > 0.001
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        info: root.outPayload
        accentColor: root.accentColor
        maxWidth: root.maxWidth
        readonly property real wordsGone: root.toastOutAmount(root.swapT)
        badgeShow: root.keepBadge ? 0 : root.outStart * (1 - root.outGone)
        badgeFrom: 0.8
        textShow: root.outStart * (1 - wordsGone)
        textShift: -10 * wordsGone
    }

    // current toast
    NotchToastLayer {
        id: toastRow
        visible: root.type === "toast"
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        info: root.payload
        accentColor: root.accentColor
        maxWidth: root.maxWidth
        readonly property real wordsIn: root.outType === "toast" ? root.toastInAmount(root.swapT) : root.textInAmount(root.swapT)
        badgeShow: root.keepBadge ? 1 : root.inAmount(root.swapT)
        textShow: wordsIn
        textShift: 10 * (1 - wordsIn)
    }

    // outgoing track (only while a swap runs)
    NotchPeekLayer {
        visible: root.swapping && root.outType === "peek" && opacity > 0.001
        anchors.centerIn: parent
        info: root.outPayload
        accentColor: root.accentColor
        maxTextWidth: root.maxWidth - 24 - 42 - 26
        coverShow: root.outStart * (1 - root.outGone)
        coverFrom: 0.9
        textShow: root.outStart * (1 - root.outGone)
        textShift: -8 * root.outGone
        liteMode: root.liteMode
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
        coverFrom: root.entering ? 0.62 : 0.82
        coverDrop: root.entering ? 10 : 0
        textShow: root.textInAmount(root.swapT)
        textShift: (root.entering ? 12 : 8) * (1 - root.textInAmount(root.swapT))
        live: true
        liteMode: root.liteMode
    }

    // outgoing friend peek (only while a swap runs): its words leave, its cover stays solid
    // under the incoming one so the swap never dips through to the notch's black
    NotchFriendPeekLayer {
        visible: root.swapping && root.outType === "friend" && opacity > 0.001
        anchors.fill: parent
        info: root.outPayload
        accentColor: root.accentColor
        armed: false
        show: root.outStart * (1 - root.outGone)
        coverShow: root.type === "friend" && !!root.payload.cover && root.payload.kind !== "note" ? root.outStart : show
        textShift: -9 * root.outGone
    }

    // current friend peek
    NotchFriendPeekLayer {
        id: friendRow
        visible: root.type === "friend"
        anchors.fill: parent
        info: root.type === "friend" ? root.payload : ({})
        accentColor: root.accentColor
        armed: root.friendArmed
        show: root.outType === "friend" && root.swapping ? root.textInAmount(root.swapT) : 1
        coverShow: root.outType === "friend" && root.swapping ? root.inAmount(root.swapT) : 1
        textShift: root.outType === "friend" && root.swapping ? 9 * (1 - root.textInAmount(root.swapT)) : 0
        onAction: actionId => root.friendAction(actionId)
    }

    // Idle easter egg (notch_idle.js): laid out across the whole notch width
    NotchIdleGag {
        id: idleGag
        visible: root.type === "idle"
        anchors.fill: parent
        gagId: root.type === "idle" ? (root.payload.gag || "") : ""
        token: root.activity && root.type === "idle" ? root.activity.token : 0
        accentColor: root.accentColor
        liteMode: root.liteMode
        gachaLine: root.type === "idle" ? (root.payload.line || "") : ""
        gachaCovers: root.type === "idle" ? (root.payload.covers || []) : []
        quickStart: root.type === "idle" && !!root.payload.quick
        onImpact: force => root.idleImpact(force)
        onGachaRequested: root.gachaRequested()
    }

    // a song roll (gacha_logic.js): the reel, laid out at its own size
    NotchGacha {
        id: gacha
        visible: root.type === "gacha"
        width: parent.width
        height: implicitHeight
        anchors.horizontalCenter: parent.horizontalCenter
        candidates: root.type === "gacha" ? (root.payload.candidates || []) : []
        coverOf: root.coverOf
        liteMode: root.liteMode
        accentColor: root.accentColor
        token: root.activity && root.type === "gacha" ? root.activity.token : 0
        onWon: track => root.gachaWon(track)
        onFinished: root.gachaFinished()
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
                        : "transparent"   // secondary: a hairline on the notch's black, not a muddy tint
                    border.width: primary ? 0 : 1
                    border.color: actH.hovered ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55) : Qt.rgba(1, 1, 1, 0.18)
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
