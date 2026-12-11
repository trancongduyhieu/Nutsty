import QtQuick
import "../../../components"

// Single app pieces for the cinematic trailer, each alone on a transparent window.
// preset 1: the Nutsty blank tape, reels turning. preset 2: the 24-hour note card, typed in.
Item {
    id: root
    property real zoom: 1
    property int preset: 1
    property string lang: "vi"
    property real t: 0
    property color backdrop: "transparent"
    property string fakeAppDir: ""
    readonly property color accentColor: "#deb06c"
    readonly property bool vi: lang === "vi"
    readonly property size base: preset === 1 ? Qt.size(320, 215) : Qt.size(900, 700)
    width: base.width * zoom
    height: base.height * zoom

    Item {
        width: root.base.width
        height: root.base.height
        scale: root.zoom
        transformOrigin: Item.TopLeft

        MixtapeCassetteArt {
            visible: root.preset === 1
            x: 16; y: 12
            frac: 0.2 + Math.min(1, root.t / 6) * 0.25
            spin: root.t * 140
        }

        Loader {
            active: root.preset === 2
            anchors.fill: parent
            sourceComponent: PostNoteModal {
                id: note
                anchors.fill: parent
                accentColor: root.accentColor
                userName: "Minh Anh"
                userAvatar: Qt.resolvedUrl("user-avatar.png").toString()
                currentTrack: ({ title: root.vi ? "Phố Đêm" : "City Lights", artist: "Minh Anh, Bảo Ngọc",
                                 thumbnail: Qt.resolvedUrl("demo-cover.jpg").toString(), videoId: "demo" })
                resolvedCover: Qt.resolvedUrl("demo-cover.jpg").toString()
                Component.onCompleted: openModal()
                readonly property string full: root.vi ? "Bài này nghe lúc 2 giờ sáng là hết sảy" : "This one hits different at 2 a.m."
                property var input: null
                function findInput(item) {
                    if (item.hasOwnProperty("preeditText") && item.hasOwnProperty("cursorPosition")) return item;
                    for (var i = 0; i < item.children.length; i++) {
                        var hit = findInput(item.children[i]);
                        if (hit) return hit;
                    }
                    return null;
                }
                Connections {
                    target: root
                    function onTChanged() {
                        if (!note.input) note.input = note.findInput(note);
                        if (!note.input) return;
                        var n = Math.max(0, Math.min(note.full.length, Math.floor((root.t - 0.6) * 16)));
                        var s = note.full.substring(0, n);
                        if (note.input.text !== s) { note.input.text = s; note.input.cursorPosition = s.length; }
                    }
                }
            }
        }
    }
}
