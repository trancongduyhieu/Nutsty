import QtQuick
import QtQuick.Controls

// What the center notch shows below its icon row for "Sắp phát" (issue #13), one of three modes:
// - "hint": a card is being dragged; where to drop it, or why it cannot go in
// - "receipt": something just went in; what, and an undo
// - "list": the songs waiting, in order; a row can be played now, removed (its rose button, Delete,
//   or dragged out of the notch), or dragged up and down to reorder
Item {
    id: root

    property string mode: ""
    property color accentColor: Theme.accent
    property var entries: []            // win.upNext: {key, track}
    property var coverOf: null          // track -> cover url
    // hint
    property bool hot: false
    property bool verdictOk: true
    property string verdictText: ""
    // receipt
    property string receiptText: ""
    property bool receiptLoading: false
    property bool canUndo: true
    property bool actionClears: false   // the button is "Bỏ hết" (Muted Rose), not "Hoàn tác"
    property string receiptCover: ""
    property string receiptTitle: ""    // the song or playlist that went in; "" when the text says it all
    property int receiptSerial: 0       // bumped by the host for every new receipt
    property int receiptMs: 4200        // how long a receipt stays; 0: until closed
    property bool liteMode: false

    signal undoRequested()
    signal removeRequested(string key)
    signal clearRequested()
    signal moveRequested(int from, int to)
    signal playRequested(string key)
    signal closeRequested()
    signal receiptExpired()
    signal shuffleRequested()
    signal unshuffleRequested()
    property bool canUnshuffle: false   // a shuffle just happened: the button offers it back for a moment
    // the rows' places before a shuffle (key -> index), so each new row can slide from where it was
    property var flipFrom: null
    function rememberPlaces() {
        var m = {};
        for (var i = 0; i < entries.length; i++) m[entries[i].key] = i;
        flipFrom = m;
        Qt.callLater(() => root.flipFrom = null);
    }

    readonly property color rose: Qt.rgba(244 / 255, 63 / 255, 94 / 255, 1)
    readonly property color accentLight: Qt.lighter(accentColor, 1.35)
    readonly property real rowH: 40
    readonly property int shownRows: Math.min(6, entries.length)

    readonly property real hintW: Math.max(230, hintRow.implicitWidth + 32)
    implicitWidth: mode === "hint" ? hintW
        : mode === "receipt" ? Math.min(440, receiptRow.implicitWidth + 32)
        : mode === "list" ? 380 : 0
    implicitHeight: mode === "hint" ? 34 : mode === "receipt" ? 44
        : mode === "list" ? 36 + Math.max(1, shownRows) * rowH + 6 : 0

    function shiftAgain() { upList.animShift = true; }
    function countText(n) { return n > 99 ? "99+" : String(n); }

    // the host keeps the receipt / list open while the pointer is on it, or a row is held: a held row
    // grabs the pointer, and the pane's hover drops then (even before it moves), so the list would
    // close under a reorder that takes more than a moment
    property bool rowHeld: false
    readonly property bool pointerInside: paneHover.hovered || rowHeld
    HoverHandler { id: paneHover }

    // ---- hint ----
    Row {
        id: hintRow
        visible: root.mode === "hint"
        anchors.horizontalCenter: parent.horizontalCenter
        y: 6
        spacing: 8
        AppIcon {
            anchors.verticalCenter: parent.verticalCenter
            source: root.verdictOk ? "../assets/icons/material/ms-add.svg" : "../assets/icons/material/ms-close.svg"
            iconSize: 16
            color: root.verdictOk ? "#ffffff" : Qt.lighter(root.rose, 1.25)
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: !root.verdictOk && root.hot ? root.verdictText
                : root.hot ? (root.verdictText || I18n.tr("Thả để thêm vào Sắp phát", "Drop to add to Up next"))
                : I18n.tr("Kéo lên đây", "Bring it here")
            color: "#ffffff"
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            width: Math.min(implicitWidth, 360)
        }
    }

    // ---- receipt ----
    // What went in (its cover and name), what happened, and an undo whose fill drains for as long as
    // the undo is still offered. The pointer on the notch holds the drain. Each new receipt walks in:
    // the cover first (it is what the notch just swallowed), then the words, then the button.
    Item {
        id: receiptPane
        visible: root.mode === "receipt"
        anchors.horizontalCenter: parent.horizontalCenter
        y: 4
        width: receiptRow.implicitWidth
        height: 34

        property real inCover: 1
        property real inText: 1
        property real inBtn: 1
        // 1 -> 0 while the receipt stays; at 0 the host closes it
        property real remain: 1

        Row {
            id: receiptRow
            height: parent.height
            spacing: 10

            Item {
                width: 28; height: 28
                visible: root.receiptCover !== "" || root.receiptLoading
                anchors.verticalCenter: parent.verticalCenter
                RoundedImage {
                    anchors.fill: parent
                    visible: !root.receiptLoading
                    radius: 7
                    source: root.receiptCover
                    sourceSize: Qt.size(56, 56)
                    fallbackIcon: "../assets/icons/material/ms-queue_music.svg"
                    opacity: receiptPane.inCover
                    scale: 0.55 + 0.45 * receiptPane.inCover
                    transform: Translate { y: -10 * (1 - receiptPane.inCover) }
                }
                CircularSpinner {
                    anchors.centerIn: parent
                    visible: root.receiptLoading
                    running: visible
                    color: root.accentLight
                    size: 16
                    strokeWidth: 2
                }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                opacity: receiptPane.inText
                transform: Translate { x: -8 * (1 - receiptPane.inText) }
                Text {
                    visible: root.receiptTitle !== ""
                    text: root.receiptTitle
                    width: Math.min(implicitWidth, 240)
                    elide: Text.ElideRight
                    color: "#ffffff"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
                Text {
                    text: root.receiptText
                    width: Math.min(implicitWidth, root.receiptTitle !== "" ? 240 : 290)
                    elide: Text.ElideRight
                    color: root.receiptTitle !== "" ? Qt.rgba(root.accentLight.r, root.accentLight.g, root.accentLight.b, 0.9) : "#ffffff"
                    font.family: Theme.fontFamily
                    font.pixelSize: root.receiptTitle !== "" ? 11 : 13
                    font.weight: root.receiptTitle !== "" ? Font.Medium : Font.DemiBold
                }
            }
            Item {
                id: undoBtn
                visible: root.canUndo && !root.receiptLoading
                anchors.verticalCenter: parent.verticalCenter
                width: undoLbl.implicitWidth + 26
                height: 28
                opacity: receiptPane.inBtn
                readonly property color tone: root.actionClears ? root.rose : root.accentColor
                scale: undoArea.pressed ? 0.95 : 1
                Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                Accessible.role: Accessible.Button
                Accessible.name: undoLbl.text

                Rectangle {
                    id: undoBase
                    anchors.fill: parent
                    radius: height / 2
                    color: Qt.rgba(undoBtn.tone.r, undoBtn.tone.g, undoBtn.tone.b, undoArea.containsMouse ? 0.26 : 0.12)
                    border.width: 1
                    border.color: Qt.rgba(undoBtn.tone.r, undoBtn.tone.g, undoBtn.tone.b, 0.35)
                    Behavior on color { ColorAnimation { duration: 120 } }
                }
                // the time left to undo: the pill's own shape, filled, cut by a window that narrows
                // from the right. The fill never changes shape, so it stays inside the outline.
                Item {
                    x: 1; y: 1
                    height: parent.height - 2
                    width: Math.round((parent.width - 2) * receiptPane.remain)
                    clip: true
                    Rectangle {
                        width: undoBtn.width - 2
                        height: parent.height
                        radius: height / 2
                        color: Qt.rgba(undoBtn.tone.r, undoBtn.tone.g, undoBtn.tone.b, 0.32)
                    }
                }
                Text {
                    id: undoLbl
                    anchors.centerIn: parent
                    text: root.actionClears ? I18n.tr("Bỏ hết", "Clear all") : I18n.tr("Hoàn tác", "Undo")
                    color: root.actionClears ? Qt.lighter(root.rose, 1.35) : "#ffffff"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                MouseArea {
                    id: undoArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.undoRequested()
                }
            }
        }

        SequentialAnimation {
            id: enterAnim
            ParallelAnimation {
                NumberAnimation { target: receiptPane; property: "inCover"; from: 0; to: 1; duration: 320; easing.type: Easing.OutQuint }
                SequentialAnimation {
                    PauseAnimation { duration: 50 }
                    NumberAnimation { target: receiptPane; property: "inText"; from: 0; to: 1; duration: 260; easing.type: Easing.OutQuint }
                }
                SequentialAnimation {
                    PauseAnimation { duration: 110 }
                    NumberAnimation { target: receiptPane; property: "inBtn"; from: 0; to: 1; duration: 220; easing.type: Easing.OutQuint }
                }
            }
        }
        NumberAnimation {
            id: drainAnim
            target: receiptPane
            property: "remain"
            from: 1
            to: 0
            duration: Math.max(1, root.receiptMs)
            paused: running && root.pointerInside
            onFinished: if (receiptPane.remain <= 0.0001) root.receiptExpired()
        }
    }
    // a new receipt (the host bumps the serial): walk in again and refill the time
    onReceiptSerialChanged: {
        drainAnim.stop();
        receiptPane.remain = 1;
        if (liteMode) { receiptPane.inCover = 1; receiptPane.inText = 1; receiptPane.inBtn = 1; }
        else enterAnim.restart();
        if (!receiptLoading && receiptMs > 0) drainAnim.start();
    }
    onReceiptLoadingChanged: if (!receiptLoading && mode === "receipt" && !drainAnim.running) drainAnim.start()

    // ---- list ----
    Item {
        id: listPane
        visible: root.mode === "list"
        anchors.fill: parent
        focus: visible
        // the keyboard row is marked only once the keyboard is used, not on every opening
        property bool kbd: false
        onVisibleChanged: kbd = false
        Keys.onPressed: event => { if (event.key !== Qt.Key_Escape) kbd = true; event.accepted = false; }
        Keys.onEscapePressed: root.closeRequested()
        Keys.onUpPressed: upList.currentIndex = Math.max(0, upList.currentIndex - 1)
        Keys.onDownPressed: upList.currentIndex = Math.min(root.entries.length - 1, upList.currentIndex + 1)
        Keys.onDeletePressed: {
            var e = root.entries[upList.currentIndex];
            if (e) root.removeRequested(e.key);
        }
        Keys.onReturnPressed: {
            var e = root.entries[upList.currentIndex];
            if (e) root.playRequested(e.key);
        }

        // header: title and how many, a quiet "Bỏ hết" that turns rose under the pointer, a hairline
        Row {
            x: 16
            y: 9
            spacing: 6
            Text {
                id: upTitle
                text: I18n.tr("Sắp phát", "Up next")
                color: "#ffffff"
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            Text {
                visible: root.entries.length > 0
                anchors.baseline: upTitle.baseline
                text: root.countText(root.entries.length)
                color: Qt.rgba(root.accentLight.r, root.accentLight.g, root.accentLight.b, 0.85)
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
                font.features: { "tnum": 1 }
            }
        }
        // "Trộn": a new order for the songs waiting; for a few seconds after, it offers the old one back
        Rectangle {
            id: shuffleBtn
            visible: root.entries.length > 1
            anchors.right: clearBtn.left
            anchors.rightMargin: 4
            y: 5
            width: shuffleRow.implicitWidth + 18
            height: 24
            radius: 12
            color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b,
                           shuffleArea.containsMouse ? 0.28 : root.canUnshuffle ? 0.2 : 0.12)
            Behavior on color { ColorAnimation { duration: 120 } }
            scale: shuffleArea.pressed ? 0.95 : 1
            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
            Accessible.role: Accessible.Button
            Accessible.name: shuffleLbl.text
            Row {
                id: shuffleRow
                anchors.centerIn: parent
                spacing: 5
                AppIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !root.canUnshuffle
                    source: "../assets/icons/material/ms-shuffle.svg"
                    iconSize: 13
                    color: root.accentLight
                }
                Text {
                    id: shuffleLbl
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.canUnshuffle ? I18n.tr("Hoàn tác", "Undo") : I18n.tr("Trộn", "Shuffle")
                    color: "#ffffff"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
            }
            MouseArea {
                id: shuffleArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.rememberPlaces();
                    if (root.canUnshuffle) root.unshuffleRequested(); else root.shuffleRequested();
                }
            }
            ToolTip.visible: shuffleArea.containsMouse && !root.canUnshuffle
            ToolTip.text: I18n.tr("Xáo thứ tự các bài đang chờ", "Shuffle the songs waiting")
            ToolTip.delay: 500
        }
        Rectangle {
            id: clearBtn
            visible: root.entries.length > 1
            anchors.right: parent.right
            anchors.rightMargin: 10
            y: 5
            width: clearLbl.implicitWidth + 18
            height: 24
            radius: 12
            color: Qt.rgba(244 / 255, 63 / 255, 94 / 255, clearArea.containsMouse ? 0.18 : 0)
            Behavior on color { ColorAnimation { duration: 120 } }
            Accessible.role: Accessible.Button
            Accessible.name: clearLbl.text
            Text {
                id: clearLbl
                anchors.centerIn: parent
                text: I18n.tr("Bỏ hết", "Clear all")
                color: clearArea.containsMouse ? Qt.lighter(root.rose, 1.3) : Qt.rgba(1, 1, 1, 0.55)
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.DemiBold
                Behavior on color { ColorAnimation { duration: 120 } }
            }
            MouseArea {
                id: clearArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.clearRequested()
            }
        }
        Rectangle {
            x: 14; y: 33
            width: parent.width - 28; height: 1
            color: Qt.rgba(1, 1, 1, 0.07)
        }
        Text {
            visible: root.entries.length === 0
            x: 16; y: 34 + 12
            text: I18n.tr("Chưa có bài nào. Kéo một bài lên tai thỏ để thêm.", "Nothing yet. Drag a song up to the notch to add it.")
            color: Qt.rgba(1, 1, 1, 0.6)
            font.family: Theme.fontFamily
            font.pixelSize: 12
        }

        ListView {
            id: upList
            x: 6; y: 36
            width: parent.width - 12
            height: Math.max(1, root.shownRows) * root.rowH
            clip: true
            interactive: contentHeight > height && dragFrom < 0
            boundsBehavior: Flickable.StopAtBounds
            model: root.entries
            currentIndex: 0
            // reorder / drag-out state
            property int dragFrom: -1
            property real dragDy: 0
            property bool animShift: true       // off for the instant the model reorders under the rows
            // the drag in list coordinates: where it was pressed (with the scroll at that moment) and
            // where the pointer is now, so the row stays under the pointer while the list scrolls
            property real pressContentY: 0
            property real pointerY: 0
            function follow() { dragDy = pointerY + contentY - pressContentY; }
            // the row being dragged is never culled while the list scrolls under it (up next caps at 100)
            cacheBuffer: root.rowH * 100
            // near the top or bottom edge the list scrolls on its own, faster the closer the pointer;
            // well past the bottom is the drop-out zone, where it stops
            readonly property real edgeZone: 30
            readonly property real scrollPush: {
                if (dragFrom < 0 || contentHeight <= height) return 0;
                if (pointerY < edgeZone) return -Math.min(1, (edgeZone - pointerY) / edgeZone);
                if (pointerY > height - edgeZone && pointerY < height + 18) return Math.min(1, (pointerY - height + edgeZone) / edgeZone);
                return 0;
            }
            FrameAnimation {
                running: upList.scrollPush !== 0
                onTriggered: {
                    var maxY = Math.max(0, upList.contentHeight - upList.height);
                    var v = 90 + 520 * Math.abs(upList.scrollPush);       // px/s
                    var y = upList.contentY + Math.sign(upList.scrollPush) * v * Math.min(0.05, frameTime);
                    upList.contentY = Math.max(0, Math.min(maxY, y));
                    upList.follow();
                }
            }
            readonly property int dropAt: dragFrom < 0 ? -1
                : Math.max(0, Math.min(root.entries.length - 1, dragFrom + Math.round(dragDy / root.rowH)))
            readonly property bool dragOut: dragFrom >= 0 && (dragDy + (dragFrom + 0.5) * root.rowH - contentY > height + 26)

            delegate: Item {
                id: row
                required property var modelData
                required property int index
                width: upList.width
                height: root.rowH
                readonly property bool dragged: upList.dragFrom === index
                readonly property bool lit: rowH2.hovered || upList.currentIndex === index && listPane.activeFocus && listPane.kbd
                z: dragged ? 10 : 0
                // the rows between where the dragged one was and where it would land step aside
                readonly property real gap: {
                    var f = upList.dragFrom, t = upList.dropAt;
                    if (f < 0 || dragged || upList.dragOut) return 0;
                    if (f < t && index > f && index <= t) return -root.rowH;
                    if (f > t && index >= t && index < f) return root.rowH;
                    return 0;
                }
                property real shift: gap
                // after a shuffle the row slides from its old place to its new one
                property real flip: 0
                NumberAnimation on flip { id: flipAnim; running: false; to: 0; duration: 420; easing.type: Easing.OutCubic }
                Component.onCompleted: {
                    var m = root.flipFrom;
                    if (!m || root.liteMode || m[row.modelData.key] === undefined || m[row.modelData.key] === row.index) return;
                    flip = (m[row.modelData.key] - row.index) * root.rowH;
                    flipAnim.start();
                }
                Behavior on shift { enabled: upList.animShift && !root.liteMode; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                // the dragged row itself stays put, invisible but still holding the pointer; the lifted
                // copy above the list (liftedRow) is what moves, since the list hides rows whose own
                // place has scrolled out of view
                opacity: dragged ? 0 : 1
                transform: Translate { y: row.dragged ? 0 : row.shift + row.flip }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 2
                    radius: 10
                    // the lifted row is opaque so the rows it passes over do not show through it
                    color: row.dragged && upList.dragOut ? Qt.tint(Qt.darker(root.rose, 3.2), Qt.rgba(244 / 255, 63 / 255, 94 / 255, 0.25))
                        : row.dragged ? Qt.tint(Qt.darker(root.accentColor, 3.2), Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.3))
                        : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, row.lit ? 0.16 : 0)
                    Behavior on color { ColorAnimation { duration: 120 } }
                }
                HoverHandler { id: rowH2 }

                RoundedImage {
                    id: rowCover
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30; height: 30
                    radius: 6
                    source: root.coverOf ? (root.coverOf(row.modelData.track) || "") : ""
                    sourceSize: Qt.size(60, 60)
                    initialsText: row.modelData.track.title || row.modelData.track.name || ""
                    // under the pointer the cover says what a click does: play it now
                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: Qt.rgba(0, 0, 0, 0.5)
                        opacity: row.lit && !row.dragged ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        AppIcon {
                            anchors.centerIn: parent
                            source: "../assets/icons/material/ms-play_arrow-fill.svg"
                            iconSize: 16
                            color: "#ffffff"
                        }
                    }
                }
                Column {
                    anchors.left: rowCover.right
                    anchors.leftMargin: 10
                    anchors.right: rmBtn.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        width: parent.width
                        text: row.modelData.track.title || row.modelData.track.name || ""
                        color: "#ffffff"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: row.dragged && upList.dragOut ? I18n.tr("Thả để bỏ khỏi Sắp phát", "Drop to remove from Up next")
                            : (row.modelData.track.artist || "")
                        visible: text !== ""
                        color: row.dragged && upList.dragOut ? Qt.lighter(root.rose, 1.3) : Qt.rgba(1, 1, 1, 0.55)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }
                // press and drag anywhere on the row: reorder, or out of the notch to remove
                MouseArea {
                    anchors.fill: parent
                    anchors.rightMargin: 40
                    cursorShape: upList.dragFrom >= 0 ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                    preventStealing: true
                    property real py: 0
                    property bool moved: false
                    // in list coordinates: the row itself moves with the drag, so its own would feed back
                    function listY(mouse) { return mapToItem(upList, mouse.x, mouse.y).y; }
                    // the model reorders under a held row (a shuffle, a song ending): never leave it held
                    Component.onDestruction: if (pressed) root.rowHeld = false
                    onPressed: mouse => {
                        root.rowHeld = true;
                        py = listY(mouse); moved = false; upList.currentIndex = row.index;
                        upList.pressContentY = py + upList.contentY;
                    }
                    onPositionChanged: mouse => {
                        var y = listY(mouse);
                        upList.pointerY = y;
                        if (!moved && Math.abs(y - py) > 6) { moved = true; upList.animShift = true; upList.dragFrom = row.index; }
                        if (moved) upList.follow();
                    }
                    onReleased: {
                        root.rowHeld = false;
                        if (!moved) return;
                        // everything read up front: emitting reorders the model, which destroys this row
                        var host = root, key = row.modelData.key;
                        var from = upList.dragFrom, to = upList.dropAt, out = upList.dragOut;
                        upList.animShift = false;
                        upList.dragFrom = -1; upList.dragDy = 0;
                        Qt.callLater(host.shiftAgain);
                        if (out) host.removeRequested(key);
                        else if (to !== from) host.moveRequested(from, to);
                    }
                    onCanceled: { root.rowHeld = false; upList.dragFrom = -1; upList.dragDy = 0; }
                    onClicked: if (!moved) root.playRequested(row.modelData.key)
                }
                // remove: only on the row under the pointer (or keyboard focus); Muted Rose when aimed at
                Rectangle {
                    id: rmBtn
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26; height: 26; radius: 13
                    color: Qt.rgba(244 / 255, 63 / 255, 94 / 255, rmArea.containsMouse ? 0.2 : 0)
                    opacity: row.lit || rmArea.containsMouse ? 1 : 0
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    Accessible.role: Accessible.Button
                    Accessible.name: I18n.tr("Bỏ khỏi Sắp phát", "Remove from Up next")
                    AppIcon {
                        anchors.centerIn: parent
                        source: "../assets/icons/material/ms-close.svg"
                        iconSize: 15
                        color: rmArea.containsMouse ? Qt.lighter(root.rose, 1.3) : Qt.rgba(1, 1, 1, 0.6)
                    }
                    MouseArea {
                        id: rmArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.removeRequested(row.modelData.key)
                    }
                    ToolTip.visible: rmArea.containsMouse
                    ToolTip.text: I18n.tr("Bỏ khỏi Sắp phát", "Remove from Up next")
                    ToolTip.delay: 500
                }
            }

        }

        // the row being dragged, drawn above the list where the pointer holds it
        Item {
            id: liftedRow
            readonly property var entry: upList.dragFrom >= 0 ? root.entries[upList.dragFrom] : null
            visible: entry !== null && entry !== undefined
            x: upList.x
            width: upList.width
            height: root.rowH
            y: upList.y + upList.dragFrom * root.rowH + upList.dragDy - upList.contentY
            z: 20
            readonly property color tone: upList.dragOut ? root.rose : root.accentColor
            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 10
                color: Qt.tint(Qt.darker(liftedRow.tone, 3.2), Qt.rgba(liftedRow.tone.r, liftedRow.tone.g, liftedRow.tone.b, upList.dragOut ? 0.25 : 0.3))
                border.width: 1
                border.color: Qt.rgba(liftedRow.tone.r, liftedRow.tone.g, liftedRow.tone.b, 0.45)
                Behavior on color { ColorAnimation { duration: 120 } }
            }
            RoundedImage {
                id: liftedCover
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 30; height: 30
                radius: 6
                source: liftedRow.entry && root.coverOf ? (root.coverOf(liftedRow.entry.track) || "") : ""
                sourceSize: Qt.size(60, 60)
                initialsText: liftedRow.entry ? (liftedRow.entry.track.title || liftedRow.entry.track.name || "") : ""
            }
            Column {
                anchors.left: liftedCover.right
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.rightMargin: 40
                anchors.verticalCenter: parent.verticalCenter
                Text {
                    width: parent.width
                    text: liftedRow.entry ? (liftedRow.entry.track.title || liftedRow.entry.track.name || "") : ""
                    color: "#ffffff"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: upList.dragOut ? I18n.tr("Thả để bỏ khỏi Sắp phát", "Drop to remove from Up next")
                        : liftedRow.entry ? (liftedRow.entry.track.artist || "") : ""
                    visible: text !== ""
                    color: upList.dragOut ? Qt.lighter(root.rose, 1.3) : Qt.rgba(1, 1, 1, 0.55)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }
        }
    }
}
