import QtQuick

// A card's MouseArea that can also lift the card up to the notch (NotchDrop). A plain click still
// arrives as `tapped`; a press held 250 ms, or moved more than 10 px, lifts it instead, and the click
// is dropped. Right click is passed through as `tapped` with the right button.
MouseArea {
    id: area

    // what the card is, for the notch: see NotchDrop.payload. Null: an ordinary MouseArea.
    property var dragPayload: null
    // the part of the card the ghost is made from (its cover), for the start position
    property Item ghostAnchor: parent
    // false where a long press already means something (a list's selection mode): only a drag lifts
    property bool liftOnHold: true

    signal tapped(var mouse)

    hoverEnabled: true
    preventStealing: true
    cursorShape: NotchDrop.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    pressAndHoldInterval: 250

    property real pressX: 0
    property real pressY: 0
    property bool armed: false
    property bool lifted: false        // this press lifted the card (stays set until the next press)
    property bool live: false          // the lift is still under the pointer

    function lift(mx, my) {
        if (lifted || !armed || !dragPayload || NotchDrop.flying) return;
        var c = ghostAnchor.mapToItem(null, ghostAnchor.width / 2, ghostAnchor.height / 2);
        var p = area.mapToItem(null, mx, my);
        lifted = NotchDrop.begin(dragPayload, ghostAnchor, p.x, p.y, c.x, c.y);
        live = lifted;
    }

    onPressed: mouse => {
        pressX = mouse.x; pressY = mouse.y;
        armed = mouse.button === Qt.LeftButton && dragPayload !== null;
        lifted = false;
    }
    onPressAndHold: mouse => { if (liftOnHold) lift(mouse.x, mouse.y); }
    onPositionChanged: mouse => {
        if (!pressed) return;
        if (!lifted && armed && Math.hypot(mouse.x - pressX, mouse.y - pressY) > 10) lift(mouse.x, mouse.y);
        if (live) {
            var p = area.mapToItem(null, mouse.x, mouse.y);
            NotchDrop.move(p.x, p.y);
        }
    }
    onReleased: mouse => {
        armed = false;
        if (live) { live = false; NotchDrop.end(); }
    }
    onClicked: mouse => {
        if (lifted) return;
        area.tapped(mouse);
    }
    onCanceled: {
        armed = false;
        if (live) { live = false; NotchDrop.cancel(); }
    }
}
