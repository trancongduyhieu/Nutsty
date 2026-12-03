pragma Singleton
import QtQuick

// Dragging a song (or a playlist, an album, a library shortcut) up to the center notch puts it in
// "Sắp phát" (issue #13). One drag at a time, so its state lives here where the card that is held
// (NotchDragArea), the card's ghost (NotchDragGhost, over the whole window) and the notch
// (TopHeaderBar) can all reach it. Coordinates are in window space.
// The notch publishes where its mouth is; the shell answers `verdict` (can this go in?) and does the
// enqueueing when the ghost has been swallowed.
QtObject {
    id: drop

    // {kind: "track" | "tracks" | "playlist" | "album" | "library", item, image, title, libraryKind?}
    property var payload: null
    property bool dragging: false
    property bool flying: false         // the ghost is on its way in, or back to its card
    property bool swallowing: false     // flying into the mouth
    property real cursorX: 0
    property real cursorY: 0
    // where the held card was, to fly back to
    property real startX: 0
    property real startY: 0
    property Item source: null          // the card being dragged, dimmed while it is away

    // the mouth, kept current by the notch
    property real mouthX: 0
    property real mouthTop: 0
    property real mouthBottom: 0
    property real mouthHalfW: 0
    property bool notchAvailable: false

    // set by the shell: payload -> {ok: bool, reason: string}; `ok` false refuses the drop
    property var judge: null
    // held through the swallow too, so the notch's hint does not flip back the moment it is let go
    readonly property var verdict: (dragging || swallowing) && payload && judge ? judge(payload) : ({ ok: true, reason: "" })

    readonly property bool hot: dragging && notchAvailable
                                && Math.abs(cursorX - mouthX) < mouthHalfW + 70
                                && cursorY < mouthBottom + 80
    // 0..1 as the card comes near the mouth: the notch starts to part before it is in reach
    readonly property real near: dragging && notchAvailable
        ? Math.max(0, Math.min(1, 1 - (Math.hypot(cursorX - mouthX, cursorY - (mouthTop + mouthBottom) / 2) - 70) / 330)) : 0

    signal released(bool intoMouth)     // the ghost freezes where it is drawn and flies
    signal swallowed(var payload)       // the ghost is in: the shell enqueues
    signal refused(var payload, string reason)
    signal finished()

    function begin(p, src, x, y, sx, sy) {
        if (dragging || flying || !p) return false;
        payload = p; source = src;
        startX = sx; startY = sy;
        cursorX = x; cursorY = y;
        dragging = true;
        return true;
    }
    function move(x, y) { if (dragging) { cursorX = x; cursorY = y; } }
    function end() {
        if (!dragging) return;
        var into = hot;
        if (into && !verdict.ok) { refused(payload, verdict.reason); into = false; }
        swallowing = into;
        flying = true;
        released(into);       // the ghost reads the cursor before `dragging` drops
        dragging = false;
    }
    function cancel() {
        if (!dragging) return;
        swallowing = false;
        flying = true;
        released(false);
        dragging = false;
    }
    // the ghost's flight ended
    function landed(intoMouth) {
        var p = payload;
        flying = false;
        swallowing = false;
        if (intoMouth && p) swallowed(p);
        payload = null; source = null;
        finished();
    }
}
